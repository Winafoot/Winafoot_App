import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wina/billing/store_links.dart';
import 'package:wina/config/app_update.dart';
import 'package:wina/config/store_version.dart';

void main() {
  group('appListingUri', () {
    test('iOS : fiche de l\'App Store de l\'app', () {
      final Uri uri = appListingUri(TargetPlatform.iOS)!;
      expect(uri.host, 'apps.apple.com');
      expect(uri.path, endsWith('/id$kAppStoreId'));
    });

    test('Android : fiche Google Play du paquet', () {
      final Uri uri = appListingUri(TargetPlatform.android)!;
      expect(uri.scheme, 'https');
      expect(uri.host, 'play.google.com');
      expect(uri.path, '/store/apps/details');
      expect(uri.queryParameters, <String, String>{'id': kAndroidPackage});
    });

    test('hors iOS et Android : pas de lien', () {
      expect(appListingUri(TargetPlatform.windows), isNull);
    });

    test('le lien Android de la carte de mise à jour est le même', () {
      expect(StoreVersion.androidUrl, appListingUri(TargetPlatform.android).toString());
    });
  });

  group('AppUpdate.storeUrlOrDefault', () {
    test('le lien renseigné dans Firestore l\'emporte', () {
      final Map<String, dynamic> metadata = <String, dynamic>{
        'storeUrl': <String, dynamic>{'ios': 'https://exemple.test/ios'},
      };
      expect(
        AppUpdate.storeUrlOrDefault(metadata, 'ios', TargetPlatform.iOS),
        'https://exemple.test/ios',
      );
    });

    test('sans lien dans Firestore : la fiche du store de la plateforme', () {
      expect(
        AppUpdate.storeUrlOrDefault(null, 'ios', TargetPlatform.iOS),
        appListingUri(TargetPlatform.iOS).toString(),
      );
      expect(
        AppUpdate.storeUrlOrDefault(<String, dynamic>{}, 'android', TargetPlatform.android),
        appListingUri(TargetPlatform.android).toString(),
      );
    });

    test('hors iOS et Android et sans lien : rien', () {
      expect(AppUpdate.storeUrlOrDefault(null, null, TargetPlatform.windows), isNull);
    });
  });
}
