import 'package:flutter_test/flutter_test.dart';
import 'package:wina/view/page/verify_phone_page.dart';

void main() {
  group('VerifyPhonePage.messageFor', () {
    test('traduit les erreurs courantes de Firebase', () {
      expect(VerifyPhonePage.messageFor('invalid-phone-number'), contains('pas valide'));
      expect(VerifyPhonePage.messageFor('invalid-verification-code'), contains('Code incorrect'));
      expect(VerifyPhonePage.messageFor('credential-already-in-use'), contains('déjà utilisé'));
      expect(VerifyPhonePage.messageFor('too-many-requests'), contains('Trop de tentatives'));
      expect(VerifyPhonePage.messageFor('operation-not-allowed'), contains('pas disponible'));
    });

    test('donne un message neutre pour une erreur inconnue', () {
      expect(VerifyPhonePage.messageFor('quelque-chose'), contains('Réessayez'));
      expect(VerifyPhonePage.messageFor(''), contains('Réessayez'));
    });
  });
}
