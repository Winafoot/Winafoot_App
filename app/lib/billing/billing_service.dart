import 'package:flutter/foundation.dart'
    show debugPrint, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
// Le SDK expose sa propre classe `PurchaseResult` : on la masque pour garder notre enum.
import 'package:purchases_flutter/purchases_flutter.dart' hide PurchaseResult;
import 'package:wina/billing/offers.dart';
import 'package:wina/billing/plan.dart';

enum PurchaseResult { purchased, cancelled }

/// Échec d'un achat ou d'une restauration (message lisible par l'utilisateur).
class BillingException implements Exception {
  const BillingException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Les achats ne sont pas configurés (clés RevenueCat absentes du build) ou pas disponibles.
class BillingUnavailable implements Exception {
  const BillingUnavailable();
  @override
  String toString() => 'Achats indisponibles';
}

/// Frontière unique avec le SDK d'achat : le reste de l'app ne connaît pas `purchases_flutter`.
abstract class BillingService {
  bool get isAvailable;

  /// Rattache les achats à l'uid Firebase du PROPRIÉTAIRE (c'est l'`app_user_id` du webhook).
  Future<void> logIn(String uid);

  Future<List<PlanOffer>> loadOffers();

  /// [replacingProductId] : abonnement en cours que le nouveau remplace (changement de formule) ;
  /// [deferred] : le changement prend effet au prochain renouvellement (rétrogradation) au lieu d'être immédiat ;
  /// [promoTag] : Android, tag de l'offre Google Play débloquée par un code promo validé (voir [PromoCodeRepository]).
  Future<PurchaseResult> purchase(
    String productId, {
    String? replacingProductId,
    bool deferred = false,
    String? promoTag,
  });

  /// `true` si un abonnement a été retrouvé.
  Future<bool> restore();

  /// Ouvre la saisie d'un code promo (offre de réduction ou d'introduction). iOS : feuille système d'Apple ;
  /// Android : pas de feuille dans l'app, l'écran d'échange du Play Store est ouvert par l'appelant.
  Future<void> presentCodeRedemption();
}

/// Implémentation RevenueCat. Clés publiques injectées au build :
/// `--dart-define=RC_IOS_KEY=appl_…` et `--dart-define=RC_ANDROID_KEY=goog_…`.
class RevenueCatBillingService implements BillingService {
  RevenueCatBillingService();

  static const String _iosKey = String.fromEnvironment('RC_IOS_KEY');
  static const String _androidKey = String.fromEnvironment('RC_ANDROID_KEY');

  bool _configured = false;

  String get _key =>
      defaultTargetPlatform == TargetPlatform.iOS ? _iosKey : _androidKey;

  @override
  bool get isAvailable => _key.isNotEmpty;

  Future<void> _ensureConfigured() async {
    if (!isAvailable) throw const BillingUnavailable();
    if (_configured) return;
    await Purchases.configure(PurchasesConfiguration(_key));
    _configured = true;
  }

  @override
  Future<void> logIn(String uid) async {
    if (!isAvailable) return;
    await _ensureConfigured();
    await Purchases.logIn(uid);
  }

  Package? _package(Offerings offerings, String productId) {
    for (final Package p
        in offerings.current?.availablePackages ?? const <Package>[]) {
      if (p.storeProduct.identifier == productId) return p;
    }
    return null;
  }

  @override
  Future<List<PlanOffer>> loadOffers() async {
    await _ensureConfigured();
    final Offerings offerings = await Purchases.getOfferings();
    final List<Package> packages =
        offerings.current?.availablePackages ?? const <Package>[];
    final List<PlanOffer> out = <PlanOffer>[];
    // TEMP diagnostic : à retirer une fois le problème d'offres résolu.
    debugPrint(
      '[offers] current=${offerings.current?.identifier} '
      'all=${offerings.all.keys.toList()} '
      'packages=${packages.map((Package p) => '${p.identifier}->${p.storeProduct.identifier}').toList()}',
    );
    for (final Package p in packages) {
      final StoreProduct product = p.storeProduct;
      final PlanProduct? plan = PlanProduct.parse(product.identifier);
      if (plan == null) {
        debugPrint('[offers] ignoré (motif) : ${product.identifier}');
        continue;
      }
      // Android : prix de la phase d'introduction de chaque offre à tag (codes promo). Absent sur iOS.
      final Map<String, String> promoPrices = <String, String>{};
      for (final SubscriptionOption o
          in product.subscriptionOptions ?? const <SubscriptionOption>[]) {
        final PricingPhase? phase = o.introPhase;
        if (phase == null) continue;
        for (final String tag in o.tags) {
          promoPrices[tag] = phase.price.formatted;
        }
      }
      out.add(
        PlanOffer(
          productId: product.identifier,
          teams: plan.teams,
          period: plan.period,
          price: product.price,
          currencyCode: product.currencyCode,
          priceString: product.priceString,
          promoPrices: promoPrices,
        ),
      );
    }
    return out;
  }

  @override
  Future<PurchaseResult> purchase(
    String productId, {
    String? replacingProductId,
    bool deferred = false,
    String? promoTag,
  }) async {
    await _ensureConfigured();
    final Package? package = _package(
      await Purchases.getOfferings(),
      productId,
    );
    if (package == null)
      throw const BillingException(
        'Cette formule n\'est pas disponible pour le moment.',
      );
    final StoreProductChangeInfo? changeInfo =
        replacingProductId == null
            ? null
            : StoreProductChangeInfo(
              replacingProductId,
              replacementMode:
                  deferred
                      ? StoreReplacementMode.deferred
                      : StoreReplacementMode.chargeProratedPrice,
            );
    // Code promo Google : l'offre à acheter est celle qui porte le tag du code. Sans elle, on n'achète SURTOUT PAS
    // au plein tarif en silence : le client croirait avoir sa remise.
    SubscriptionOption? promoOption;
    if (promoTag != null && defaultTargetPlatform == TargetPlatform.android) {
      for (final SubscriptionOption o
          in package.storeProduct.subscriptionOptions ??
              const <SubscriptionOption>[]) {
        if (o.tags.contains(promoTag)) {
          promoOption = o;
          break;
        }
      }
      if (promoOption == null)
        throw const BillingException(
          "Cette offre n'est pas disponible pour cette formule.",
        );
    }
    // Android sans code promo : on achète EXPLICITEMENT le plan de base. Avec `PurchaseParams.package`, RevenueCat
    // choisit seul l'essai gratuit / l'offre d'introduction la moins chère, et applique alors à tout le monde
    // une offre Play (ex. « 1er mois à prix réduit ») sans qu'aucun code n'ait été saisi.
    SubscriptionOption? basePlanOption;
    if (promoOption == null && defaultTargetPlatform == TargetPlatform.android) {
      for (final SubscriptionOption o
          in package.storeProduct.subscriptionOptions ??
              const <SubscriptionOption>[]) {
        if (o.isBasePlan) {
          basePlanOption = o;
          break;
        }
      }
    }
    final SubscriptionOption? chosenOption = promoOption ?? basePlanOption;
    try {
      // Changement de formule : sur Android, remplace l'abonnement en cours (immédiat avec prorata pour une
      // formule supérieure, au renouvellement pour une inférieure). iOS gère le changement dans le groupe.
      await Purchases.purchase(
        chosenOption != null
            ? PurchaseParams.subscriptionOption(
              chosenOption,
              productChangeInfo: changeInfo,
            )
            : PurchaseParams.package(package, productChangeInfo: changeInfo),
      );
      return PurchaseResult.purchased;
    } on PlatformException catch (e) {
      final PurchasesErrorCode code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError)
        return PurchaseResult.cancelled;
      throw BillingException(e.message ?? 'L\'achat a échoué.');
    }
  }

  @override
  Future<bool> restore() async {
    await _ensureConfigured();
    try {
      final CustomerInfo info = await Purchases.restorePurchases();
      return info.entitlements.active.isNotEmpty;
    } on PlatformException catch (e) {
      throw BillingException(e.message ?? 'La restauration a échoué.');
    }
  }

  @override
  Future<void> presentCodeRedemption() async {
    await _ensureConfigured();
    try {
      await Purchases.presentCodeRedemptionSheet();
    } on PlatformException catch (e) {
      throw BillingException(e.message ?? 'La saisie du code a échoué.');
    }
  }
}
