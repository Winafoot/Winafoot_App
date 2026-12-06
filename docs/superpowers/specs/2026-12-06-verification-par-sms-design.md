# Vérification du compte par SMS (inscription par e-mail)

Date : 2026-12-06. Statut : implémenté, non déployé.

## Objectif
L'inscription reste par e-mail et mot de passe ; la vérification du compte se fait par un code reçu par SMS
au lieu d'un code reçu par e-mail. Le numéro vérifié apparaît dans le back-office.

## Décisions
- **Vérifié par téléphone, e-mail non vérifié.** L'adresse n'est jamais déclarée vérifiée (`emailVerified` reste
  `false`). Aucune règle Firestore ne dépend de `email_verified` pour un coach : seule `isAdmin()` l'exige, et les
  comptes admin ne changent pas. La garde de l'app (`emailMustBeVerified`) est désactivée : la vérification reste
  facultative (« Plus tard »), comme avec l'e-mail.
- **France uniquement** (politique de régions SMS de Firebase + `FRENCH_E164` côté serveur et `FrPhone` côté app).
- **Comptes Apple et Google** : vérifiés par leur fournisseur, pas de SMS.
- **Comptes existants** : inchangés.

## Flux
1. `registerCoach` crée le compte (inchangé), l'app se connecte. Plus d'envoi de code par e-mail.
2. `VerifyPhonePage` : numéro → `FirebaseAuth.verifyPhoneNumber` → code à 6 chiffres → `linkWithCredential`.
3. L'app rafraîchit le jeton puis appelle le callable `confirmPhone`.
4. `confirmPhone` lit `phoneNumber` sur le compte Auth (jamais sur le client), refuse tout numéro non français,
   écrit `users/{uid}.verifiedPhone` (hors liste blanche des règles : le client ne peut pas l'écrire) et `phone`.
5. Back-office : colonne « Téléphone » (recherche incluse) et fiche avec badge Vérifié / Non vérifié. Le badge
   vient de `verifiedPhone` ; `phone`, modifiable par le coach, s'affiche « Non vérifié ».

## Hors périmètre
Changement de numéro après coup, relance des comptes existants, vérification des comptes admin, export.

## À faire dans les consoles (non automatisable ici)
Fournisseur Téléphone activé, politique de régions SMS = France, numéros de test (relecteurs des stores), clé APNs
(iOS), empreintes SHA-1/SHA-256 (Android), App Check recommandé.

## Tests
`app/test/fr_phone_test.dart`, `app/test/verify_phone_page_test.dart`, `server/functions/test/callables/confirm_phone_secured.test.ts`
(émulateurs requis : non exécuté ici), `server/functions/test/exports.test.ts`.
