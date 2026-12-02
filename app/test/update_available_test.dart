import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wina/config/store_version.dart';
import 'package:wina/view/widget/update_available_prompt.dart';

class _DiskAssetLoader extends AssetLoader {
  const _DiskAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      json.decode(File('$path/fr-FR.json').readAsStringSync())
          as Map<String, dynamic>;
}

Future<void> _pump(
  WidgetTester tester,
  Future<StoreRelease?> Function() lookup,
) async {
  tester.view.physicalSize = const Size(1194, 834);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const <Locale>[Locale('fr', 'FR')],
      startLocale: const Locale('fr', 'FR'),
      path: 'assets/translations',
      assetLoader: const _DiskAssetLoader(),
      saveLocale: false,
      child: ScreenUtilInit(
        designSize: const Size(1194, 834),
        builder:
            (BuildContext context, _) => MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              home: Scaffold(
                body: UpdateAvailablePrompt(
                  lookup: lookup,
                  child: const Text('accueil'),
                ),
              ),
            ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => UpdateAvailablePrompt.asked = false);

  group('isNewer', () {
    test('compare les versions chiffre par chiffre', () {
      expect(StoreVersion.isNewer('1.0.2', '1.0.1'), isTrue);
      expect(StoreVersion.isNewer('1.0.10', '1.0.2'), isTrue);
      expect(StoreVersion.isNewer('1.1', '1.0.9'), isTrue);
      expect(StoreVersion.isNewer('2.0.0', '1.9.9'), isTrue);
    });

    test('égale, plus ancienne ou illisible : pas plus récente', () {
      expect(StoreVersion.isNewer('1.0.2', '1.0.2'), isFalse);
      expect(StoreVersion.isNewer('1.0', '1.0.0'), isFalse);
      expect(StoreVersion.isNewer('1.0.1', '1.0.2'), isFalse);
      expect(StoreVersion.isNewer('abc', '1.0.2'), isFalse);
      expect(StoreVersion.isNewer('1.0.2', ''), isFalse);
    });
  });

  group('parseApple', () {
    test('lit la version et le lien', () {
      final StoreRelease? r = StoreVersion.parseApple(
        '{"resultCount":1,"results":[{"version":"1.0.2",'
        '"trackViewUrl":"https://apps.apple.com/fr/app/id1"}]}',
      );
      expect(r?.version, '1.0.2');
      expect(r?.url, 'https://apps.apple.com/fr/app/id1');
    });

    test('app absente ou réponse invalide : null', () {
      expect(StoreVersion.parseApple('{"resultCount":0,"results":[]}'), isNull);
      expect(StoreVersion.parseApple('pas du json'), isNull);
      expect(
        StoreVersion.parseApple('{"resultCount":1,"results":[{}]}'),
        isNull,
      );
    });
  });

  group('carte « mise à jour »', () {
    testWidgets('version plus récente : carte avec Plus tard, rien de bloqué', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        () async => const StoreRelease(version: '9.9.9', url: 'https://x.test'),
      );

      expect(
        find.text('Votre application doit être mise à jour.'),
        findsOneWidget,
      );
      expect(find.text('Mettre à jour'), findsOneWidget);
      await tester.tap(find.text('Plus tard'));
      await tester.pumpAndSettle();

      expect(
        find.text('Votre application doit être mise à jour.'),
        findsNothing,
      );
      expect(find.text('accueil'), findsOneWidget);
    });

    testWidgets('à jour ou store illisible : aucune carte', (
      WidgetTester tester,
    ) async {
      await _pump(tester, () async => null);

      expect(find.text('Mettre à jour'), findsNothing);
      expect(find.text('accueil'), findsOneWidget);
    });

    testWidgets('une seule fois par lancement', (WidgetTester tester) async {
      int calls = 0;
      Future<StoreRelease?> lookup() async {
        calls++;
        return null;
      }

      await _pump(tester, lookup);
      await _pump(tester, lookup);

      expect(calls, 1);
    });
  });
}
