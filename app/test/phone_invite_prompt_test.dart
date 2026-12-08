import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wina/view/widget/phone_invite_prompt.dart';

void main() {
  group('shouldAskPhone', () {
    bool ask(Map<String, dynamic>? profile, {bool asked = false}) =>
        shouldAskPhone(profile: profile, alreadyAsked: asked);

    test('demande à un compte sans numéro', () {
      expect(ask(<String, dynamic>{}), isTrue);
      expect(ask(<String, dynamic>{'phone': ' '}), isTrue);
    });

    test('ne demande pas si un numéro existe déjà', () {
      expect(ask(<String, dynamic>{'phone': '+33612345678'}), isFalse);
      expect(ask(<String, dynamic>{'verifiedPhone': '+33612345678'}), isFalse);
    });

    test('ne demande ni à un adjoint, ni à une équipe liée, ni sans fiche', () {
      expect(ask(<String, dynamic>{'assistantOf': 'x'}), isFalse);
      expect(ask(<String, dynamic>{'ownerUid': 'x'}), isFalse);
      expect(ask(null), isFalse);
    });

    test('une seule fois', () {
      expect(ask(<String, dynamic>{}, asked: true), isFalse);
    });
  });

  testWidgets('enregistre le numéro normalisé, refuse un numéro invalide', (WidgetTester tester) async {
    final List<String> saved = <String>[];
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: PhoneCollectDialog(onSave: (String p) async => saved.add(p)))),
    );

    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('app.phone-invite.bouton'));
    await tester.pump();
    expect(saved, isEmpty);
    expect(find.text('app.phone-invite.invalide'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '06 12 34 56 78');
    await tester.tap(find.text('app.phone-invite.bouton'));
    await tester.pump();
    expect(saved, <String>['+33612345678']);
  });
}
