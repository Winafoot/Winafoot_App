import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skeleton/controller/user_controller.dart';

bool restore({
  required bool local,
  required bool server,
  AuthorizationStatus system = AuthorizationStatus.notDetermined,
}) =>
    UserController.shouldRestorePush(
      localAuthorized: local,
      serverEnabled: server,
      systemStatus: system,
    );

void main() {
  group('shouldRestorePush (connexion)', () {
    test('réglage local conservé et compte activé : on remet', () {
      expect(restore(local: true, server: true), isTrue);
    });

    test('réglage local perdu (déconnexion, réinstallation) mais permission système accordée : on remet', () {
      expect(restore(local: false, server: true, system: AuthorizationStatus.authorized), isTrue);
      expect(restore(local: false, server: true, system: AuthorizationStatus.provisional), isTrue);
    });

    test('réglage local perdu et permission système refusée ou inconnue : on laisse désactivé', () {
      expect(restore(local: false, server: true, system: AuthorizationStatus.denied), isFalse);
      expect(restore(local: false, server: true), isFalse);
    });

    test('un compte désactivé n\'est jamais réactivé, même avec la permission système', () {
      expect(restore(local: false, server: false, system: AuthorizationStatus.authorized), isFalse);
      expect(restore(local: true, server: false), isFalse);
    });
  });
}
