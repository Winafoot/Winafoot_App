import 'package:flutter_test/flutter_test.dart';
import 'package:wina/utils/app_phone.dart';

void main() {
  group('AppPhone.normalize', () {
    test('accepte les écritures françaises courantes', () {
      for (final String s in <String>[
        '06 12 34 56 78',
        '06.12.34.56.78',
        '06-12-34-56-78',
        '0612345678',
        '+33 6 12 34 56 78',
        '0033612345678',
        '+33 (0)6 12 34 56 78',
      ]) {
        expect(AppPhone.normalize(s), '+33612345678', reason: s);
      }
    });

    test('accepte l’exemple affiché de chaque pays', () {
      for (final PhoneCountry c in PhoneCountry.values) {
        expect(AppPhone.normalize(c.example, c), startsWith(c.dialCode), reason: c.label);
      }
    });

    test('garde le 0 qui fait partie du numéro', () {
      expect(AppPhone.normalize('06 612 34 56', PhoneCountry.cg), '+242066123456');
      expect(AppPhone.normalize('07 07 12 34 56', PhoneCountry.ci), '+2250707123456');
    });

    test('l’indicatif saisi l’emporte sur le pays choisi', () {
      expect(AppPhone.normalize('+242 06 612 34 56'), '+242066123456');
    });

    test('refuse un pays non ouvert ou un numéro illisible', () {
      expect(AppPhone.normalize('+32 470 12 34 56'), isNull);
      expect(AppPhone.normalize('+1 202 555 0143'), isNull);
      expect(AppPhone.normalize('06 12 34 56'), isNull);
      expect(AppPhone.normalize('abc'), isNull);
      expect(AppPhone.normalize(''), isNull);
    });
  });

  test('AppPhone.display', () {
    expect(AppPhone.display('+33612345678'), '06 12 34 56 78');
    expect(AppPhone.display('+242066123456'), startsWith('+242 06'));
    expect(AppPhone.display('+32470123456'), '+32470123456');
    expect(AppPhone.display(''), '');
  });
}
