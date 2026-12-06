/**
 * Abonne tous les appareils connus au sujet commun d'annonce de version (app_updates_all).
 *
 *   npm --prefix functions run subscribe-update-topics -- --dry-run
 *   npm --prefix functions run subscribe-update-topics
 *
 * Rattrape les appareils des versions qui ne s'abonnaient pas eux-mêmes. Idempotent : un jeton déjà traité
 * (`updatesTopicToken`) est ignoré. --dry-run affiche les totaux sans rien abonner ni écrire.
 *
 * ATTENTION : la gestion des sujets FCM refuse les identifiants d'utilisateur (authentication-error). Ce script ne
 * fonctionne qu'avec un compte de service ; en pratique, c'est la fonction planifiée checkStoreUpdates qui fait ce travail.
 *
 * Nécessite des identifiants applicatifs par défaut :
 *   gcloud auth application-default login
 */
import * as admin from "firebase-admin";
import { realSyncDeps, syncTopicSubscriptions } from "../src/triggers/app_update/sync_topic_subscriptions";

async function main(): Promise<void> {
  const dryRun = process.argv.slice(2).includes("--dry-run");
  admin.initializeApp({ projectId: "wina-c4c4a" });

  const deps = realSyncDeps();
  if (dryRun) {
    deps.subscribe = async (tokens) => new Set(tokens);
    deps.unsubscribe = async (tokens) => new Set(tokens);
    deps.markSynced = async () => undefined;
    deps.clearSynced = async () => undefined;
  }

  const report = await syncTopicSubscriptions(deps);
  console.log(
    `${report.examined} jeton(s) examiné(s), ${report.alreadySynced} déjà traité(s).\n` +
      `${dryRun ? "[dry-run] à abonner" : "Abonnés"} : ${report.subscribed}. ${dryRun ? "À désabonner" : "Désabonnés"} : ${report.unsubscribed}. Échecs : ${report.failed}.`,
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
