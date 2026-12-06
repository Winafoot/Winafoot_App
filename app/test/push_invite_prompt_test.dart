import 'package:flutter_test/flutter_test.dart';
import 'package:wina/view/widget/push_invite_prompt.dart';

bool invite({
  bool? enabled = false,
  bool already = false,
  Duration age = const Duration(days: 30),
}) => shouldInvitePush(
  pushEnabled: enabled,
  alreadyInvited: already,
  accountAge: age,
);

void main() {
  group('shouldInvitePush', () {
    test('compte ancien, notifications désactivées, jamais invité : on invite', () {
      expect(invite(), isTrue);
    });

    test('notifications déjà activées : pas d\'invitation', () {
      expect(invite(enabled: true), isFalse);
    });

    test('réglages pas encore chargés (null) : pas d\'invitation', () {
      expect(invite(enabled: null), isFalse);
    });

    test('déjà invité : jamais deux fois', () {
      expect(invite(already: true), isFalse);
    });

    test('compte tout neuf (vient de voir l\'écran de permissions) : pas d\'invitation', () {
      expect(invite(age: const Duration(hours: 3)), isFalse);
      expect(invite(age: const Duration(days: 2)), isTrue);
    });
  });
}
