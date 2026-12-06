/// Numéros de téléphone français : saisie libre → format international (E.164).
abstract final class FrPhone {
  /// `+33612345678` : le seul format que Firebase et le serveur acceptent (`confirmPhone`).
  static final RegExp _e164 = RegExp(r'^\+33[1-9]\d{8}$');

  /// Convertit la saisie du coach en `+33…`, ou renvoie `null` si ce n'est pas un numéro français.
  ///
  /// Accepte `06 12 34 56 78`, `06.12.34.56.78`, `06-12-34-56-78`, `0612345678`, `+33 6 12 34 56 78`,
  /// `0033612345678` et `+33 (0)6 12 34 56 78`. Refuse les autres pays, les numéros trop courts ou trop longs.
  static String? normalize(String input) {
    // Espaces, points, tirets et parenthèses n'ont aucun sens : « (0) » après l'indicatif est le zéro à ignorer.
    String s = input.trim().replaceAll(RegExp(r'[\s.\-()]'), '');
    if (s.startsWith('+33')) {
      s = s.substring(3);
    } else if (s.startsWith('0033')) {
      s = s.substring(4);
    } else if (s.startsWith('0')) {
      s = s.substring(1);
    } else if (s.startsWith('+') || s.startsWith('00')) {
      return null; // autre pays
    }
    // « +33 0 6… » : zéro de trop après l'indicatif.
    if (s.length == 10 && s.startsWith('0')) s = s.substring(1);
    final String e164 = '+33$s';
    return _e164.hasMatch(e164) ? e164 : null;
  }

  /// `+33612345678` → `06 12 34 56 78` pour l'affichage ; texte inchangé s'il n'est pas un numéro français.
  static String display(String e164) {
    if (!_e164.hasMatch(e164)) return e164;
    final String d = '0${e164.substring(3)}';
    return '${d.substring(0, 2)} ${d.substring(2, 4)} ${d.substring(4, 6)} '
        '${d.substring(6, 8)} ${d.substring(8, 10)}';
  }
}
