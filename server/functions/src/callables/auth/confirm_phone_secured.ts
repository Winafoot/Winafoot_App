import { auth, firestore } from "firebase-admin";
import { HttpsError } from "../../runtime/firebase";
import type { AuthedCaller } from "../../runtime/v2_authed";

/**
 * Numéros acceptés, au format international : France (+33 puis 9 chiffres) et Afrique francophone (Sénégal, Mali,
 * Guinée, Côte d'Ivoire, Burkina Faso, Niger, Togo, Bénin, Tchad, Cameroun, Gabon, Congo, RD Congo). Le détail du
 * format national n'est pas revérifié : le numéro a déjà reçu le SMS. Même liste que l'app (`PhoneCountry`) et que
 * la règle « SMS region policy » de Firebase Authentication.
 */
export const ALLOWED_E164 = /^\+(33[1-9]\d{8}|(221|223|224|225|226|227|228|229|235|237|241|242|243)\d{7,10})$/;

export interface ConfirmPhoneResult {
  phone: string;
}

/**
 * confirmPhone : callable authentifié, appelé par l'app juste après avoir rattaché un numéro au compte
 * (SMS reçu et saisi, `linkWithCredential`).
 *
 * Le numéro ne vient JAMAIS du client : il est lu sur le compte Firebase Auth, que seule la vérification
 * du SMS peut renseigner. Il est copié dans la fiche `users/{uid}` : `verifiedPhone` (champ hors liste blanche
 * des règles Firestore, donc impossible à écrire pour le client : le back-office peut s'y fier) et `phone`, que le
 * client peut encore modifier et qui ne prouve rien. Un compte sans numéro, ou avec un numéro d'un autre pays, est
 * refusé. Idempotent.
 */
export default async (_data: unknown, caller: AuthedCaller): Promise<ConfirmPhoneResult> => {
  const account = await auth().getUser(caller.uid);
  const phone = account.phoneNumber;
  if (phone == null || !ALLOWED_E164.test(phone)) {
    throw new HttpsError("failed-precondition", "Aucun numéro accepté et vérifié sur ce compte.");
  }

  await firestore().collection("users").doc(caller.uid).set({ phone, verifiedPhone: phone }, { merge: true });
  return { phone };
};
