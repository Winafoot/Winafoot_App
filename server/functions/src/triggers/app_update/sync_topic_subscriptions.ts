import { firestore, messaging } from "firebase-admin";
import { logger } from "../../runtime/firebase";
import { describeError } from "../../utils/describe_error";
import { TOPIC_ALL } from "./check_store_updates";

/**
 * Abonne côté serveur les appareils connus au sujet commun d'annonce de version (`app_updates_all`).
 *
 * Pourquoi : l'abonnement fait par l'app (notif_controller.dart) n'existe que depuis la 1.0.4 pour les appareils qui
 * avaient déjà activé les notifications ; les versions plus anciennes ne s'abonnaient jamais et ne recevaient donc
 * aucune annonce. Le serveur connaît leur jeton FCM (users/{uid}/metadata/metadata.fcmToken) : il les abonne lui-même.
 *
 * La plateforme d'un jeton n'est pas connue (l'API Instance ID refuse les jetons actuels) : tous vont au même sujet,
 * et c'est le message d'annonce qui ne montre quelque chose que sur la plateforme concernée (voir buildAnnouncement).
 *
 * Chaque jeton traité est mémorisé (`updatesTopicToken`) : les passages suivants ne s'occupent que des nouveaux jetons
 * ou jetons renouvelés. Quand `fcmToken` disparaît (notifications coupées, déconnexion), le jeton mémorisé est désabonné :
 * les anciennes versions de l'app ne savent pas quitter ce sujet.
 */

/** Limite FCM : 1000 jetons par appel d'abonnement. */
const TOPIC_CHUNK = 1000;
const BATCH_CHUNK = 400;

export interface MetadataEntry {
  /** Chemin du document `users/{uid}/metadata/metadata`. */
  path: string;
  /** Jeton actuel (vide si les notifications sont coupées). */
  token: string;
  /** Dernier jeton abonné par le serveur. */
  syncedToken?: string;
}

export interface SyncDeps {
  listEntries: () => Promise<MetadataEntry[]>;
  /** Renvoie les jetons réellement abonnés. */
  subscribe: (tokens: string[]) => Promise<Set<string>>;
  /** Renvoie les jetons qui n'ont plus à être désabonnés (désabonnés, ou périmés). */
  unsubscribe: (tokens: string[]) => Promise<Set<string>>;
  markSynced: (done: Array<{ path: string; token: string }>) => Promise<void>;
  clearSynced: (paths: string[]) => Promise<void>;
}

export interface SyncReport {
  examined: number;
  alreadySynced: number;
  subscribed: number;
  unsubscribed: number;
  failed: number;
}

function chunks<T>(items: T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

export async function syncTopicSubscriptions(deps: SyncDeps): Promise<SyncReport> {
  const entries = await deps.listEntries();
  const toSubscribe = entries.filter((e) => e.token !== "" && e.syncedToken !== e.token);
  const toUnsubscribe = entries.filter((e) => e.token === "" && e.syncedToken != null && e.syncedToken !== "");
  const report: SyncReport = {
    examined: entries.length,
    alreadySynced: entries.filter((e) => e.token !== "" && e.syncedToken === e.token).length,
    subscribed: 0,
    unsubscribed: 0,
    failed: 0,
  };

  for (const group of chunks(toSubscribe, TOPIC_CHUNK)) {
    const ok = await deps.subscribe(group.map((e) => e.token));
    const done = group.filter((e) => ok.has(e.token)).map((e) => ({ path: e.path, token: e.token }));
    report.subscribed += done.length;
    report.failed += group.length - done.length;
    if (done.length > 0) await deps.markSynced(done);
  }

  for (const group of chunks(toUnsubscribe, TOPIC_CHUNK)) {
    const ok = await deps.unsubscribe(group.map((e) => e.syncedToken as string));
    const done = group.filter((e) => ok.has(e.syncedToken as string));
    report.unsubscribed += done.length;
    report.failed += group.length - done.length;
    if (done.length > 0) await deps.clearSynced(done.map((e) => e.path));
  }
  return report;
}

const METADATA_PATH = /^users\/[^/]+\/metadata\/metadata$/;

/** Jeton mort : inutile de le désabonner, on cesse de le suivre. */
const DEAD_TOKEN_CODES = new Set(["messaging/registration-token-not-registered", "messaging/invalid-registration-token", "messaging/invalid-argument"]);

/** Dépendances réelles : Firestore et FCM. */
export function realSyncDeps(): SyncDeps {
  const db = firestore();

  return {
    listEntries: async () => {
      const snapshot = await db.collectionGroup("metadata").select("fcmToken", "updatesTopicToken").get();
      const entries: MetadataEntry[] = [];
      for (const doc of snapshot.docs) {
        if (!METADATA_PATH.test(doc.ref.path)) continue;
        const token = doc.get("fcmToken");
        const synced = doc.get("updatesTopicToken");
        const hasToken = typeof token === "string" && token !== "";
        const hasSynced = typeof synced === "string" && synced !== "";
        if (!hasToken && !hasSynced) continue;
        entries.push({ path: doc.ref.path, token: hasToken ? token : "", syncedToken: hasSynced ? synced : undefined });
      }
      return entries;
    },
    subscribe: async (tokens) => {
      const response = await messaging().subscribeToTopic(tokens, TOPIC_ALL);
      const failed = new Set(response.errors.map((e) => e.index));
      return new Set(tokens.filter((_, i) => !failed.has(i)));
    },
    unsubscribe: async (tokens) => {
      const response = await messaging().unsubscribeFromTopic(tokens, TOPIC_ALL);
      const retry = new Set(response.errors.filter((e) => !DEAD_TOKEN_CODES.has(e.error.code)).map((e) => e.index));
      return new Set(tokens.filter((_, i) => !retry.has(i)));
    },
    markSynced: async (done) => {
      for (const group of chunks(done, BATCH_CHUNK)) {
        const batch = db.batch();
        for (const d of group) batch.set(db.doc(d.path), { updatesTopicToken: d.token }, { merge: true });
        await batch.commit();
      }
    },
    clearSynced: async (paths) => {
      for (const group of chunks(paths, BATCH_CHUNK)) {
        const batch = db.batch();
        for (const path of group) batch.set(db.doc(path), { updatesTopicToken: firestore.FieldValue.delete() }, { merge: true });
        await batch.commit();
      }
    },
  };
}

/** Passage planifié : n'échoue jamais (l'annonce de version ne doit pas en dépendre). */
export async function syncTopicSubscriptionsHandler(): Promise<void> {
  try {
    const report = await syncTopicSubscriptions(realSyncDeps());
    if (report.subscribed + report.unsubscribed + report.failed > 0) {
      logger.info(`[syncTopicSubscriptions] abonnés=${report.subscribed} désabonnés=${report.unsubscribed} échecs=${report.failed}`);
    }
  } catch (e) {
    logger.warn(`[syncTopicSubscriptions] ignoré : ${describeError(e)}`);
  }
}
