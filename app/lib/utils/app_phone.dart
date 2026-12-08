import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// Pays dont l'app accepte les numéros.
///
/// La même liste existe côté serveur (`confirmPhone`) et dans la règle « SMS region policy » de Firebase
/// Authentication : ajouter un pays aux trois endroits.
enum PhoneCountry {
  fr(IsoCode.FR, '🇫🇷', 'France', '+33', '06 12 34 56 78'),
  bj(IsoCode.BJ, '🇧🇯', 'Bénin', '+229', '01 90 01 12 34'),
  bf(IsoCode.BF, '🇧🇫', 'Burkina Faso', '+226', '70 12 34 56'),
  cm(IsoCode.CM, '🇨🇲', 'Cameroun', '+237', '6 71 23 45 67'),
  cg(IsoCode.CG, '🇨🇬', 'Congo', '+242', '06 612 34 56'),
  ci(IsoCode.CI, '🇨🇮', 'Côte d’Ivoire', '+225', '07 07 12 34 56'),
  ga(IsoCode.GA, '🇬🇦', 'Gabon', '+241', '06 03 12 34'),
  gn(IsoCode.GN, '🇬🇳', 'Guinée', '+224', '601 12 34 56'),
  ml(IsoCode.ML, '🇲🇱', 'Mali', '+223', '65 01 23 45'),
  ne(IsoCode.NE, '🇳🇪', 'Niger', '+227', '93 12 34 56'),
  cd(IsoCode.CD, '🇨🇩', 'RD Congo', '+243', '099 123 45 67'),
  sn(IsoCode.SN, '🇸🇳', 'Sénégal', '+221', '77 123 45 67'),
  td(IsoCode.TD, '🇹🇩', 'Tchad', '+235', '63 01 23 45'),
  tg(IsoCode.TG, '🇹🇬', 'Togo', '+228', '90 11 23 45');

  const PhoneCountry(this.iso, this.flag, this.label, this.dialCode, this.example);

  final IsoCode iso;
  final String flag;
  final String label;
  final String dialCode;
  final String example;
}

/// Numéros de téléphone : saisie libre → format international (E.164).
abstract final class AppPhone {
  /// Convertit la saisie du coach en `+…`, ou renvoie `null` si le numéro est invalide ou hors des pays acceptés.
  ///
  /// [country] sert à lire un numéro national ; un numéro saisi avec son indicatif (`+242…`) l'emporte.
  static String? normalize(String input, [PhoneCountry country = PhoneCountry.fr]) {
    final String text = input.trim();
    if (text.isEmpty) return null;
    try {
      final PhoneNumber number = PhoneNumber.parse(text, destinationCountry: country.iso);
      final bool accepted = PhoneCountry.values.any((PhoneCountry c) => c.iso == number.isoCode);
      return accepted && number.isValid() ? number.international : null;
    } on PhoneNumberException {
      return null;
    }
  }

  /// `+33612345678` → `06 12 34 56 78` ; un autre pays garde son indicatif ; tout autre texte est inchangé.
  static String display(String e164) {
    if (normalize(e164) != e164) return e164;
    final PhoneNumber number = PhoneNumber.parse(e164);
    final String national = number.format(format: PhoneNumberFormat.national);
    return number.isoCode == IsoCode.FR ? national : '+${number.countryCode} $national';
  }
}
