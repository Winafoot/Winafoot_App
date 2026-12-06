import 'package:flutter_test/flutter_test.dart';
import 'package:wina/utils/fr_phone.dart';

void main() {
  group('FrPhone.normalize', () {
    test('accepte les écritures françaises courantes', () {
      for (final String s in <String>[
        '06 12 34 56 78',
        '06.12.34.56.78',
        '06-12-34-56-78',
        '0612345678',
        ' 0612345678 ',
        '+33 6 12 34 56 78',
        '+33612345678',
        '0033612345678',
        '+33 (0)6 12 34 56 78',
        '+33 0 6 12 34 56 78',
      ]) {
        expect(FrPhone.normalize(s), '+33612345678', reason: s);
      }
    });

    test('accepte un fixe', () {
      expect(FrPhone.normalize('01 45 67 89 01'), '+33145678901');
    });

    test('refuse un autre pays', () {
      expect(FrPhone.normalize('+32 470 12 34 56'), isNull);
      expect(FrPhone.normalize('0032470123456'), isNull);
      expect(FrPhone.normalize('+1 202 555 0143'), isNull);
    });

    test('refuse un numéro trop court, trop long ou illisible', () {
      expect(FrPhone.normalize('06 12 34 56'), isNull);
      expect(FrPhone.normalize('06 12 34 56 78 9'), isNull);
      expect(FrPhone.normalize('abc'), isNull);
      expect(FrPhone.normalize(''), isNull);
      expect(FrPhone.normalize('00 00 00 00 00'), isNull);
    });
  });

  group('FrPhone.display', () {
    test('formate un numéro français par paires', () {
      expect(FrPhone.display('+33612345678'), '06 12 34 56 78');
    });

    test('laisse un autre texte inchangé', () {
      expect(FrPhone.display('+32470123456'), '+32470123456');
      expect(FrPhone.display(''), '');
    });
  });
}
