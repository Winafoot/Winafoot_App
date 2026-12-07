import { onCall } from "firebase-functions/v2/https";
import { ALGOLIA_ENABLED } from "../config/algolia";
import { APP_CHECK } from "../config/app_check";
import { ADMIN_MAX_INSTANCES, LIMITS, PUBLIC_MAX_INSTANCES } from "../config/rate_limits";
import { ALGOLIA_SEARCH_SECRET_PARAMS, APPSTORE_SECRET_PARAMS, GOOGLEPLAY_SECRET_PARAMS, MAILER_SECRET_PARAMS } from "../config/secrets";
import { callableAdapter } from "../runtime/v2";
import { limitedAuthedCallableAdapter, limitedPublicCallableAdapter } from "../runtime/v2_limited";
import { adminCallableAdapter } from "../runtime/v2_admin";

// Chaque callable ci-dessous reprend l'un de ces quatre objets d'options : APP_CHECK s'y propage (config/app_check.ts).
const PUBLIC = { ...APP_CHECK, maxInstances: PUBLIC_MAX_INSTANCES };
// Exception temporaire : App Check n'est pas exigé. L'app envoie aujourd'hui des jetons invalides (surtout iOS), et le
// reste de la production les accepte déjà. À retirer quand les jetons de l'app seront valides.
const NO_APP_CHECK = { ...PUBLIC, enforceAppCheck: false };
const PUBLIC_MAILER = { ...APP_CHECK, maxInstances: PUBLIC_MAX_INSTANCES, secrets: MAILER_SECRET_PARAMS };

/// Authentification (paquet kosmos_auth de l'app) ///
// Public : « Mot de passe oublié » l'appelle avant connexion et exige `true`. Réponse constante,
// sans lecture ni coût : pas de limite de débit, seulement le plafond d'instances.
export const emailIsAlreadyUsed = onCall(PUBLIC, callableAdapter("callables/auth/email_is_already_used_secured"));
// Le paquet kosmos_auth appelle aussi phoneIsAlreadyUsed (liaison d'un téléphone) : même contrat que emailIsAlreadyUsed.
export const phoneIsAlreadyUsed = onCall(PUBLIC, callableAdapter("callables/auth/phone_is_already_used_secured"));

// Authentifié : uid issu du jeton, et la fiche doit porter l'adresse du compte Auth de l'appelant.
export const sendEmailVerification = onCall(
  PUBLIC_MAILER,
  limitedAuthedCallableAdapter("callables/auth/send_email_verification_secured", { scope: "verification", perUid: LIMITS.verificationUid }),
);
// Public (appelé avant connexion) : même réponse que l'adresse ait un compte ou non.
// Limité par IP ici, et par compte dans le handler (une adresse inconnue ne crée aucun compteur).
export const sendResetPassword = onCall(
  PUBLIC_MAILER,
  limitedPublicCallableAdapter("callables/auth/send_reset_password_secured", { scope: "reset-password", perIp: LIMITS.resetPasswordIp }),
);

// Authentifié : échange le code à 6 chiffres reçu par sendEmailVerification contre la vérification de l'adresse.
export const verifyEmailCode = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/auth/verify_email_code_secured", { scope: "verify-code", perUid: LIMITS.verifyCodeUid }),
);
// Authentifié : copie dans la fiche le numéro de téléphone que le SMS vient de vérifier (lu sur le compte Auth, jamais
// envoyé par le client) et pose `verifiedPhone`.
export const confirmPhone = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/auth/confirm_phone_secured", { scope: "confirm-phone", perUid: LIMITS.confirmPhoneUid }),
);
// Public (avant connexion) : échange le code reçu par sendResetPassword contre un nouveau mot de passe.
// Même réponse pour un compte inconnu et pour un mauvais code ; limité par IP ici, et par code (5 essais).
export const confirmPasswordReset = onCall(
  PUBLIC,
  limitedPublicCallableAdapter("callables/auth/confirm_password_reset_secured", { scope: "confirm-reset", perIp: LIMITS.confirmResetIp }),
);

// Public (avant connexion) : inscription d'un coach depuis l'app. Limité par IP ; crée le compte Auth et ses
// fiches avec l'Admin SDK (les règles Firestore interdisent la création côté client).
export const registerCoach = onCall(
  PUBLIC,
  limitedPublicCallableAdapter("callables/auth/register_coach", { scope: "register-coach", perIp: LIMITS.registerIp }),
);

// Authentifié : première connexion Google / Apple. Crée la fiche coach du compte de l'appelant (les règles
// Firestore interdisent au client de la créer) ; idempotent, et refuse un compte sans fournisseur Google / Apple.
export const completeSocialSignup = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/auth/complete_social_signup_secured", { scope: "social-signup", perUid: LIMITS.socialSignupUid }),
);

// Authentifié : suppression du propre compte de l'appelant (ou admin) uniquement.
export const deleteAccount = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/auth/delete_account_secured", { scope: "delete-account", perUid: LIMITS.deleteAccountUid }),
);

/// Notifications ///
// Authentifié : l'expéditeur est l'appelant (senderId issu du jeton), le destinataire aussi.
export const addNotification = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/notifications/add_notification_secured", { scope: "add-notification", perUid: LIMITS.addNotificationUid }),
);

/// Effectif Wina ///
// Authentifié : le plafond d'effectif est appliqué ICI (Admin SDK, transaction, nombre réel de joueurs).
// Les règles Firestore réservent la création et la suppression des joueurs à ces deux callables.
export const createPlayer = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/players/create_player", { scope: "create-player", perUid: LIMITS.createPlayerUid }),
);
export const deletePlayer = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/players/delete_player", { scope: "delete-player", perUid: LIMITS.deletePlayerUid }),
);

/// Abonnements : équipes liées (un compte par équipe, rattaché au compte propriétaire) ///
// Authentifié : le quota d'équipes vient de l'abonnement lu côté serveur, jamais du client.
export const createLinkedTeam = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/billing/create_linked_team", { scope: "create-linked-team", perUid: LIMITS.createLinkedTeamUid }),
);
// Authentifié : seul le propriétaire du compte lié visé (ownerUid de sa fiche) peut redéfinir son mot de passe.
export const resetLinkedTeamPassword = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/billing/reset_linked_team_password", { scope: "reset-linked-team-password", perUid: LIMITS.resetLinkedTeamPasswordUid }),
);

// Adjoint du coach (compte qui voit le match en cours et y saisit des statistiques) : créé, réinitialisé et supprimé par le coach seul.
export const createAssistant = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/billing/create_assistant", { scope: "create-assistant", perUid: LIMITS.assistantUid }),
);
export const resetAssistantPassword = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/billing/reset_assistant_password", { scope: "reset-assistant-password", perUid: LIMITS.assistantUid }),
);
export const deleteAssistant = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/billing/delete_assistant", { scope: "delete-assistant", perUid: LIMITS.assistantUid }),
);

// Authentifié : simule un achat pour l'appelant. Refusé tant que TEST_PURCHASES_ENABLED n'est pas "true" sur la
// fonction (projet de test uniquement, jamais en production).
export const grantTestSubscription = onCall(
  PUBLIC,
  limitedAuthedCallableAdapter("callables/billing/grant_test_subscription", { scope: "grant-test-subscription", perUid: LIMITS.grantTestSubscriptionUid }),
);

// Authentifié : valide un code promo Google Play (collection promo_codes, fermée aux clients) et renvoie le tag de
// l'offre à acheter. Réservé au compte principal sans abonnement ; l'usage est compté par le webhook RevenueCat.
export const redeemPromoCode = onCall(
  NO_APP_CHECK,
  limitedAuthedCallableAdapter("callables/billing/redeem_promo_code", { scope: "redeem-promo-code", perUid: LIMITS.redeemPromoCodeUid }),
);

/// Recherche Algolia ///
// Authentifié : la clé sécurisée est restreinte aux enregistrements de l'appelant (uid issu du jeton, payload ignoré).
// Lie le SEUL secret de recherche (clé parente) ; la clé d'écriture n'est jamais liée ici.
// Tant que ALGOLIA_ENABLED est false : aucun secret lié, le handler répond failed-precondition.
export const getSearchKey = onCall(
  { ...PUBLIC, secrets: ALGOLIA_ENABLED ? ALGOLIA_SEARCH_SECRET_PARAMS : [] },
  limitedAuthedCallableAdapter("callables/search/get_search_key", { scope: "search-key", perUid: LIMITS.searchKeyUid }),
);

/** Back-office Wina — endpoints administrateur (adaptateur authentifiant) */
const ADMIN = { ...APP_CHECK, maxInstances: ADMIN_MAX_INSTANCES };
const ADMIN_MAILER = { ...APP_CHECK, maxInstances: ADMIN_MAX_INSTANCES, secrets: MAILER_SECRET_PARAMS };
const ADMIN_APPSTORE = { ...APP_CHECK, maxInstances: ADMIN_MAX_INSTANCES, secrets: APPSTORE_SECRET_PARAMS };
const ADMIN_GOOGLEPLAY = { ...APP_CHECK, maxInstances: ADMIN_MAX_INSTANCES, secrets: GOOGLEPLAY_SECRET_PARAMS };
const ADMIN_STORES = { ...APP_CHECK, maxInstances: ADMIN_MAX_INSTANCES, secrets: [...APPSTORE_SECRET_PARAMS, ...GOOGLEPLAY_SECRET_PARAMS] };
// Mot de passe choisi par l'administrateur : createCoach n'envoie aucun e-mail.
export const createCoach = onCall(ADMIN, adminCallableAdapter("callables/admin/create_coach"));
export const resendInvite = onCall(ADMIN_MAILER, adminCallableAdapter("callables/admin/resend_invite"));
export const setCoachDisabled = onCall(ADMIN, adminCallableAdapter("callables/admin/set_coach_disabled"));
export const deleteCoach = onCall(ADMIN, adminCallableAdapter("callables/admin/delete_coach"));
// Colonne « Dernière connexion » de la vue « Coachs » : lue dans Firebase Auth, lecture seule.
export const listLastSignIns = onCall(ADMIN, adminCallableAdapter("callables/admin/list_last_sign_ins"));
// Abonnement offert (comptes de test) : attribué ou retiré à la main, sans passer par les stores.
export const setCoachSubscription = onCall(ADMIN, adminCallableAdapter("callables/admin/set_coach_subscription"));
// Codes d'offre Apple (réduction sur le premier mois) créés et relus via l'API App Store Connect.
export const createAppleOfferCode = onCall(ADMIN_APPSTORE, adminCallableAdapter("callables/admin/create_apple_offer_code"));
export const getAppleOfferCodeValues = onCall(ADMIN_APPSTORE, adminCallableAdapter("callables/admin/get_apple_offer_code_values"));
export const listAppleSubscriptions = onCall(ADMIN_APPSTORE, adminCallableAdapter("callables/admin/list_apple_subscriptions"));

// Comptes administrateurs (vue « Administrateurs » du back-office) : mêmes adaptateur et options que ci-dessus.
export const listAdmins = onCall(ADMIN, adminCallableAdapter("callables/admin/list_admins"));
export const createAdmin = onCall(ADMIN_MAILER, adminCallableAdapter("callables/admin/create_admin"));
export const updateAdmin = onCall(ADMIN_MAILER, adminCallableAdapter("callables/admin/update_admin"));
export const deleteAdmin = onCall(ADMIN, adminCallableAdapter("callables/admin/delete_admin"));

// Tableau de bord et consultation des données de l'app : lecture seule, Admin SDK (les règles Firestore ferment
// ces collections aux administrateurs côté client).
export const getAdminStats = onCall(ADMIN, adminCallableAdapter("callables/admin/get_admin_stats"));
// Téléchargements Apple (App Store Connect) et Google Play (rapports de la Play Console) : les deux jeux de secrets.
export const getDownloadStats = onCall(ADMIN_STORES, adminCallableAdapter("callables/admin/get_download_stats"));
export const getCoachData = onCall(ADMIN, adminCallableAdapter("callables/admin/get_coach_data"));
export const listReports = onCall(ADMIN, adminCallableAdapter("callables/admin/list_reports"));
// Vue « Équipes » et « Statistiques » : activité par compte (comptages), bilan d'une équipe (journalisé) et activité hebdomadaire.
export const getTeamActivity = onCall(ADMIN, adminCallableAdapter("callables/admin/get_team_activity"));
export const getTeamStats = onCall(ADMIN, adminCallableAdapter("callables/admin/get_team_stats"));
export const getUsageStats = onCall(ADMIN, adminCallableAdapter("callables/admin/get_usage_stats"));
// Équipe liée dont le compte principal a disparu : refusée si le propriétaire existe encore, sinon supprimée comme un coach.
export const deleteOrphanTeam = onCall(ADMIN, adminCallableAdapter("callables/admin/delete_orphan_team"));
// Notes internes sur un coach (collection admin_notes, fermée aux clients) et niveau des clients par catégorie (agrégats anonymes).
export const getCoachNote = onCall(ADMIN, adminCallableAdapter("callables/admin/get_coach_note"));
export const setCoachNote = onCall(ADMIN, adminCallableAdapter("callables/admin/set_coach_note"));
export const getPlayerBenchmarks = onCall(ADMIN, adminCallableAdapter("callables/admin/get_player_benchmarks"));
// Vue « Joueurs » : tous les joueurs avec leurs totaux (bornée et journalisée).
export const getAllPlayers = onCall(ADMIN, adminCallableAdapter("callables/admin/get_all_players"));
// Modification de la configuration de l'app (champs de la liste blanche de _app_config.ts), journalisée.
export const updateAppConfig = onCall(ADMIN, adminCallableAdapter("callables/admin/update_app_config"));
// Suivi des codes promo : offres, lots de codes et dates limites lus dans App Store Connect (mêmes secrets que la création).
export const listAppleOffers = onCall(ADMIN_APPSTORE, adminCallableAdapter("callables/admin/list_apple_offers"));
// Apple ne supprime pas une offre : elle est désactivée (définitif).
export const deactivateAppleOffer = onCall(ADMIN_APPSTORE, adminCallableAdapter("callables/admin/deactivate_apple_offer"));
// Codes promo Google Play : créés et suivis ici (l'API Google n'en propose pas), validés par redeemPromoCode.
export const listPromoCodes = onCall(ADMIN, adminCallableAdapter("callables/admin/list_promo_codes"));
export const savePromoCode = onCall(ADMIN, adminCallableAdapter("callables/admin/save_promo_code"));
export const deletePromoCode = onCall(ADMIN, adminCallableAdapter("callables/admin/delete_promo_code"));
// Tags des offres d'abonnement lus dans la Play Console (API Google Play Developer, compte de service) : liste déroulante du formulaire.
export const listGoogleOfferTags = onCall(ADMIN_GOOGLEPLAY, adminCallableAdapter("callables/admin/list_google_offer_tags"));

// Messages aux coachs (notification interne et push) et mots de passe des comptes d'équipe liés, à la demande du propriétaire.
export const sendAdminNotification = onCall(ADMIN, adminCallableAdapter("callables/admin/send_notification"));
export const resetLinkedTeamPasswordByAdmin = onCall(ADMIN, adminCallableAdapter("callables/admin/reset_linked_team_password"));
