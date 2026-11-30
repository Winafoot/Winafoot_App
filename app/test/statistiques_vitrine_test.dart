import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:wina/billing/access_info.dart';
import 'package:wina/models/coach_profile.dart';
import 'package:wina/models/game_match.dart';
import 'package:wina/models/player.dart';
import 'package:wina/providers/auth_providers.dart';
import 'package:wina/providers/billing_providers.dart';
import 'package:wina/providers/coach_providers.dart';
import 'package:wina/providers/match_providers.dart';
import 'package:wina/providers/notification_providers.dart';
import 'package:wina/providers/player_providers.dart';
import 'package:wina/view/page/statistiques_matchs_screen.dart';
import 'package:wina/view/widget/stats_showcase.dart';

class _DiskAssetLoader extends AssetLoader {
  const _DiskAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      json.decode(File('$path/fr-FR.json').readAsStringSync())
          as Map<String, dynamic>;
}

Future<void> _pump(
  WidgetTester tester, {
  required bool enforced,
  required AccessInfo access,
  Size size = const Size(1194, 834),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        paywallEnforcedProvider.overrideWith((ref) => Stream.value(enforced)),
        accessInfoProvider.overrideWith((ref) => Stream.value(access)),
        authUidProvider.overrideWith((ref) => Stream<String?>.value(null)),
        coachProfileProvider.overrideWith(
          (ref) => Stream<CoachProfile>.value(const CoachProfile()),
        ),
        playersStreamProvider.overrideWith(
          (ref) => Stream<List<Player>>.value(const <Player>[]),
        ),
        finishedMatchesProvider.overrideWith(
          (ref) => Stream<List<GameMatch>>.value(const <GameMatch>[]),
        ),
        unreadNotificationCountProvider.overrideWith((ref) => 0),
      ],
      child: EasyLocalization(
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
                home: const Scaffold(body: StatistiquesMatchsScreen()),
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const String empty = 'Aucun match joué pour le moment.';

  testWidgets('sans abonnement ni match : la présentation des bilans', (
    WidgetTester tester,
  ) async {
    await _pump(tester, enforced: true, access: const AccessInfo());

    expect(find.byType(StatsShowcase), findsOneWidget);
    expect(find.text('BILAN COLLECTIF'), findsOneWidget);
    expect(find.text('BILAN INDIVIDUEL'), findsOneWidget);
    expect(find.text(empty), findsNothing);
  });

  testWidgets('taille téléphone : s\'affiche sans débordement', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      enforced: true,
      access: const AccessInfo(),
      size: const Size(844, 390),
    );

    expect(find.byType(StatsShowcase), findsOneWidget);
  });

  testWidgets('abonné sans match : état vide habituel', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      enforced: true,
      access: AccessInfo(
        active: true,
        until: DateTime.now().add(const Duration(days: 30)),
      ),
    );

    expect(find.byType(StatsShowcase), findsNothing);
    expect(find.text(empty), findsOneWidget);
  });

  testWidgets('paiement non exigé : état vide habituel', (
    WidgetTester tester,
  ) async {
    await _pump(tester, enforced: false, access: const AccessInfo());

    expect(find.byType(StatsShowcase), findsNothing);
    expect(find.text(empty), findsOneWidget);
  });
}
