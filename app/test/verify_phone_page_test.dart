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

    test('traduit les erreurs de vérification de l’app sur iOS', () {
      expect(VerifyPhonePage.messageFor('web-context-cancelled'), contains('interrompue'));
      expect(VerifyPhonePage.messageFor('captcha-check-failed'), contains('vérifiée'));
      expect(VerifyPhonePage.messageFor('missing-client-identifier'), contains('vérifiée'));
    });

    test('donne un message neutre pour une erreur inconnue', () {
      expect(VerifyPhonePage.messageFor('quelque-chose'), contains('Réessayez'));
      expect(VerifyPhonePage.messageFor('quelque-chose'), contains('(code : quelque-chose)'));
      expect(VerifyPhonePage.messageFor(''), isNot(contains('code :')));
      expect(VerifyPhonePage.messageFor(''), contains('Réessayez'));
    });
  });
}
