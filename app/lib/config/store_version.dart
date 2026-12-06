import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:wina/billing/store_links.dart';

/// Version publiée sur le store et lien de sa fiche.
@immutable
class StoreRelease {
  const StoreRelease({required this.version, required this.url});

  /// Numéro de version publié (« 1.0.2 »). Vide quand le store ne le donne pas (Android) : seule compte alors
  /// le fait qu'une mise à jour existe.
  final String version;
  final String url;
}

/// Mise à jour proposée, SANS rien saisir dans Firestore : l'app demande au store quelle version est en ligne.
/// Seul ce que le store a réellement publié compte, jamais une version encore en validation.
///
/// - iOS : API publique d'Apple (`itunes.apple.com/lookup`).
/// - Android : API de mise à jour de Google Play (n'existe que pour une app installée depuis le Play Store).
///
/// Toute erreur (réseau, store muet, app hors store) renvoie `null` : jamais de carte à tort.
abstract final class StoreVersion {
  static const String bundleId = 'fr.winafoot.app';
  /// Fiche Google Play, assemblée à l'exécution : le binaire iOS ne doit contenir aucune adresse Google Play
  /// (App Store, guideline 2.3.10).
  static String get androidUrl => appListingUri(TargetPlatform.android)!.toString();

  /// Compare deux versions « x.y.z » numériquement : « 1.0.10 » > « 1.0.2 ». Une partie manquante vaut 0 ; une
  /// version illisible n'est jamais plus récente.
  static bool isNewer(String candidate, String installed) {
    List<int>? parse(String v) {
      final List<int> out = <int>[];
      for (final String p in v.trim().split('.')) {
        final int? n = int.tryParse(p);
        if (n == null) return null;
        out.add(n);
      }
      return out.isEmpty ? null : out;
    }

    final List<int>? a = parse(candidate);
    final List<int>? b = parse(installed);
    if (a == null || b == null) return false;
    final int len = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < len; i++) {
      final int x = i < a.length ? a[i] : 0;
      final int y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Corps de la réponse de l'API Apple → version et lien, ou `null`.
  static StoreRelease? parseApple(String body) {
    try {
      final Object? json = jsonDecode(body);
      if (json is! Map || json['resultCount'] is! int) return null;
      final Object? results = json['results'];
      if (results is! List || results.isEmpty) return null;
      final Object? first = results.first;
      if (first is! Map) return null;
      final Object? version = first['version'];
      final Object? url = first['trackViewUrl'];
      if (version is! String || url is! String) return null;
      return StoreRelease(version: version, url: url);
    } catch (_) {
      return null;
    }
  }

  /// Version en ligne plus récente que celle installée, ou `null` (à jour, ou impossible à savoir).
  static Future<StoreRelease?> newerRelease({
    TargetPlatform? platform,
    http.Client? client,
  }) async {
    try {
      switch (platform ?? defaultTargetPlatform) {
        case TargetPlatform.iOS:
          final PackageInfo info = await PackageInfo.fromPlatform();
          final http.Response r = await (client ?? http.Client())
              .get(
                Uri.parse(
                  'https://itunes.apple.com/lookup?bundleId=$bundleId&country=fr',
                ),
              )
              .timeout(const Duration(seconds: 8));
          if (r.statusCode != 200) return null;
          final StoreRelease? release = parseApple(r.body);
          if (release == null || !isNewer(release.version, info.version)) {
            return null;
          }
          return release;
        case TargetPlatform.android:
          final AppUpdateInfo info = await InAppUpdate.checkForUpdate();
          if (info.updateAvailability != UpdateAvailability.updateAvailable) {
            return null;
          }
          return StoreRelease(version: '', url: androidUrl);
        default:
          return null;
      }
    } catch (_) {
      return null;
    }
  }
}
