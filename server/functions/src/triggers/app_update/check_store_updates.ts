import { firestore, messaging } from "firebase-admin";
import { GOOGLE_PLAY_PACKAGE, productionVersionCode } from "../../billing/google_play";
import { logger } from "../../runtime/firebase";
import { describeError } from "../../utils/describe_error";

/**
 * Annonce automatique d'une nouvelle version : toutes les 3 heures, on demande aux deux stores ce qui est RÉELLEMENT
 * en ligne, et quand cela change on envoie une notification push au sujet de la plateforme. Aucune saisie à faire.
 *
 * - iOS : API publique d'Apple (version publiée).
 * - Android : API Google Play Developer, piste « production », versions terminées (un déploiement progressif en
 *   cours n'est pas annoncé : tous les utilisateurs ne peuvent pas encore la télécharger).
 *
 * Le premier passage ne fait qu'enregistrer l'état (jamais d'envoi au déploiement). Un store illisible est ignoré
 * jusqu'au passage suivant, sans bloquer l'autre.
 */
export const BUNDLE_ID = "fr.winafoot.app";
export const STATE_DOC = "app_state/store_versions";
export const TOPIC_IOS = "app_updates_ios";
export const TOPIC_ANDROID = "app_updates_android";
/** Sujet commun : appareils abonnés par le serveur (plateforme inconnue), voir sync_topic_subscriptions.ts. */
export const TOPIC_ALL = "app_updates_all";

export type Platform = "ios" | "android";

/** Dernières versions connues, telles qu'enregistrées dans STATE_DOC. */
export interface StoreVersions {
  ios?: string;
  android?: number;
}

/** « 1.0.10 » > « 1.0.2 » ; partie manquante = 0 ; version illisible : jamais plus récente. */
export function isNewerVersion(candidate: string, installed: string): boolean {
  const parse = (v: string): number[] | undefined => {
    const parts = v.trim().split(".").map((p) => (/^\d+$/.test(p) ? Number(p) : NaN));
    return parts.length === 0 || parts.some(Number.isNaN) ? undefined : parts;
  };
  const a = parse(candidate);
  const b = parse(installed);
  if (a == null || b == null) return false;
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const x = a[i] ?? 0;
    const y = b[i] ?? 0;
    if (x !== y) return x > y;
  }
  return false;
}

/** Version publiée lue dans la réponse de l'API de recherche Apple. */
export function parseAppleVersion(body: unknown): string | undefined {
  const results = (body as { results?: unknown })?.results;
  if (!Array.isArray(results) || results.length === 0) return undefined;
  const version = (results[0] as { version?: unknown })?.version;
  return typeof version === "string" && version.trim() !== "" ? version.trim() : undefined;
}

/** Plus grand code de version d'une piste Google Play, parmi les versions terminées. */
export function pickProductionVersionCode(track: unknown): number | undefined {
  const releases = (track as { releases?: unknown })?.releases;
  if (!Array.isArray(releases)) return undefined;
  const codes = releases
    .filter((r: any) => r?.status === "completed")
    .flatMap((r: any) => (Array.isArray(r.versionCodes) ? r.versionCodes : []))
    .map((c: unknown) => Number(c))
    .filter((n: number) => Number.isInteger(n) && n > 0);
  return codes.length === 0 ? undefined : Math.max(...codes);
}

export interface CheckDeps {
  fetchIos: () => Promise<string | undefined>;
  fetchAndroid: () => Promise<number | undefined>;
  readState: () => Promise<StoreVersions>;
  writeState: (patch: StoreVersions) => Promise<void>;
  notify: (platform: Platform) => Promise<void>;
}

/** Un passage de vérification. Renvoie les plateformes annoncées. */
export async function runStoreUpdateCheck(deps: CheckDeps): Promise<Platform[]> {
  const state = await deps.readState();
  const announced: Platform[] = [];

  try {
    const live = await deps.fetchIos();
    // Le cache d'Apple peut resservir l'ancienne version juste après une publication : on n'enregistre jamais un
    // numéro inférieur, sinon la nouvelle version serait annoncée une seconde fois au passage suivant.
    if (live != null && (state.ios == null || isNewerVersion(live, state.ios))) {
      if (state.ios != null) {
        await deps.notify("ios");
        announced.push("ios");
      }
      await deps.writeState({ ios: live });
    }
  } catch (e) {
    logger.warn(`[checkStoreUpdates] iOS ignoré : ${describeError(e)}`);
  }

  try {
    const live = await deps.fetchAndroid();
    if (live != null && live !== state.android) {
      if (state.android != null && live > state.android) {
        await deps.notify("android");
        announced.push("android");
      }
      await deps.writeState({ android: live });
    }
  } catch (e) {
    logger.warn(`[checkStoreUpdates] Android ignoré : ${describeError(e)}`);
  }

  return announced;
}

async function fetchIosVersion(): Promise<string | undefined> {
  const response = await fetch(`https://itunes.apple.com/lookup?bundleId=${BUNDLE_ID}&country=fr`, { signal: AbortSignal.timeout(15_000) });
  if (!response.ok) throw new Error(`Apple a répondu ${response.status}`);
  return parseAppleVersion(await response.json());
}

const ANNOUNCE_TITLE = "Wina";
const ANNOUNCE_BODY = "Une nouvelle version est disponible. Mettez votre application à jour.";
const ANNOUNCE_DATA = { type: "app_update", route: "app_update" };

/**
 * Message d'annonce pour une plateforme. Il vise le sujet de la plateforme (appareils abonnés par l'app) OU le sujet
 * commun (appareils abonnés par le serveur, plateforme inconnue) : une condition ne livre qu'une fois par appareil.
 * Le contenu visible n'existe que pour la plateforme annoncée (bloc `apns` ou bloc `android`, ni `notification` ni
 * `data` au niveau racine) : l'autre plateforme, même abonnée au sujet commun, ne reçoit rien à afficher.
 */
export function buildAnnouncement(platform: Platform): messaging.Message {
  const own = platform === "ios" ? TOPIC_IOS : TOPIC_ANDROID;
  const condition = `'${own}' in topics || '${TOPIC_ALL}' in topics`;
  if (platform === "ios") {
    return {
      condition,
      apns: { headers: { "apns-priority": "10" }, payload: { aps: { alert: { title: ANNOUNCE_TITLE, body: ANNOUNCE_BODY } }, ...ANNOUNCE_DATA } },
    };
  }
  return {
    condition,
    android: { priority: "high", notification: { title: ANNOUNCE_TITLE, body: ANNOUNCE_BODY }, data: ANNOUNCE_DATA },
  };
}

async function notifyTopic(platform: Platform): Promise<void> {
  await messaging().send(buildAnnouncement(platform));
}

/** Passage réel : stores, Firestore et FCM. */
export async function checkStoreUpdatesHandler(): Promise<void> {
  const ref = firestore().doc(STATE_DOC);
  const announced = await runStoreUpdateCheck({
    fetchIos: fetchIosVersion,
    fetchAndroid: () => productionVersionCode(GOOGLE_PLAY_PACKAGE),
    readState: async () => ((await ref.get()).data() as StoreVersions | undefined) ?? {},
    writeState: async (patch) => {
      await ref.set(patch, { merge: true });
    },
    notify: notifyTopic,
  });
  if (announced.length > 0) logger.info(`[checkStoreUpdates] nouvelle version annoncée : ${announced.join(", ")}`);
}
