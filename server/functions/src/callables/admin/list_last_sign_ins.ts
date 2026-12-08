import { auth } from "firebase-admin";
import type { AdminCaller } from "../../runtime/v2_admin";
import { isoOrNull } from "./_admin_accounts";

export interface ListLastSignInsResult {
  /** uid → date ISO de la dernière connexion (null : jamais connecté). */
  lastSignIns: Record<string, string | null>;
  /** uid → méthodes de connexion du compte (`password`, `google.com`, `apple.com`). */
  providers: Record<string, string[]>;
}

/**
 * Dernière connexion et méthodes de connexion de chaque compte, lues dans Firebase Auth : la fiche
 * Firestore ne les porte pas. Le numéro vérifié par SMS (`phone`) n'est pas une méthode d'inscription. Lecture seule, rien n'est journalisé ; la vue « Coachs » joint par uid.
 */
export default async (_data: unknown, _caller: AdminCaller): Promise<ListLastSignInsResult> => {
  const lastSignIns: Record<string, string | null> = {};
  const providers: Record<string, string[]> = {};
  let pageToken: string | undefined;
  do {
    const page = await auth().listUsers(1000, pageToken);
    for (const user of page.users) {
      lastSignIns[user.uid] = isoOrNull(user.metadata.lastSignInTime);
      providers[user.uid] = user.providerData.map((p) => p.providerId).filter((id) => id !== "phone");
    }
    pageToken = page.pageToken;
  } while (pageToken != null);
  return { lastSignIns, providers };
};
