import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wina/view/page/check_profil_step1_screen.dart';

void main() {
  Future<NavigatorState> open(WidgetTester tester, {required bool editMode}) async {
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const SizedBox()));
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => CheckProfilStep1Screen(editMode: editMode)),
    );
    await tester.pumpAndSettle();
    return nav.currentState!;
  }

  testWidgets('à l’inscription, le retour ne ferme pas la finalisation', (WidgetTester tester) async {
    final NavigatorState nav = await open(tester, editMode: false);
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(CheckProfilStep1Screen), findsOneWidget);
  });

  testWidgets('en modification, le retour fonctionne', (WidgetTester tester) async {
    final NavigatorState nav = await open(tester, editMode: true);
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(CheckProfilStep1Screen), findsNothing);
  });
}
