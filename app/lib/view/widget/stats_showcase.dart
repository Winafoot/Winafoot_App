import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:wina/config/theme.dart';
import 'package:wina/models/coach_profile.dart';
import 'package:wina/view/widget/check_profil_form.dart';

/// Présentation des bilans, affichée dans « Statistiques matchs » à un coach sans abonnement qui n'a encore joué
/// aucun match. Reproduit la maquette « 28 statistiques disponibles pour vous ! ».
///
/// Tout est un EXEMPLE figé (aucune donnée du coach), dessiné sur une planche de taille fixe puis mis à l'échelle
/// de l'écran : les proportions de la maquette sont les mêmes sur tablette et sur téléphone.
class StatsShowcase extends StatelessWidget {
  const StatsShowcase({super.key, this.bottomClearance = 0});

  /// Place à laisser en bas pour la barre de navigation.
  final double bottomClearance;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder:
          (BuildContext context, BoxConstraints c) => SingleChildScrollView(
            padding: EdgeInsets.only(bottom: bottomClearance),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, c.maxHeight - bottomClearance),
              ),
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: FittedBox(fit: BoxFit.fitWidth, child: _Board()),
                ),
              ),
            ),
          ),
    );
  }
}

const Color _frame = Color(0xFF102A17);
const Color _lime = Color(0xFFCBEF43);
const String _jerseyAsset = 'assets/images/shirt-yellow.png';
const double _row = 19;

TextStyle _style(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = AppColor.primaryLabels,
  double? spacing,
}) => TextStyle(
  fontFamily: AppThemeStyle.poppinsFont,
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: spacing,
  height: 1.2,
);

Widget _text(
  String value, {
  double size = 11,
  FontWeight weight = FontWeight.w400,
  Color color = AppColor.primaryLabels,
  TextAlign? align,
}) => Text(
  value,
  maxLines: 1,
  softWrap: false,
  overflow: TextOverflow.clip,
  textAlign: align,
  style: _style(size, weight: weight, color: color),
);

/// Planche de 1312 de large : titre puis les deux cadres côte à côte.
class _Board extends StatelessWidget {
  const _Board();

  @override
  Widget build(BuildContext context) {
    // La planche est mise à l'échelle d'un bloc : la taille de texte du système ne doit pas la déformer.
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: 1312,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(
                    text: 'app.statistiques-matchs.vitrine-nombre'.tr(),
                    style: const TextStyle(color: AppColor.primaryColor),
                  ),
                  const TextSpan(text: ' '),
                  TextSpan(text: 'app.statistiques-matchs.vitrine-suite'.tr()),
                ],
              ),
              style: _style(36, weight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            const Row(
              children: <Widget>[
                _Frame(
                  titleKey: 'app.statistiques-matchs.bilan-collectif',
                  child: _Collectif(),
                ),
                SizedBox(width: 16),
                _Frame(
                  titleKey: 'app.statistiques-matchs.bilan-individuel',
                  child: _Individuel(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Cadre vert foncé : titre espacé en citron, puis l'aperçu de l'écran.
class _Frame extends StatelessWidget {
  const _Frame({required this.titleKey, required this.child});

  final String titleKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 648,
      height: 426,
      padding: const EdgeInsets.fromLTRB(11, 0, 11, 11),
      decoration: BoxDecoration(
        color: _frame,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.only(left: 15),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  titleKey.tr().toUpperCase(),
                  maxLines: 1,
                  style: _style(
                    26,
                    weight: FontWeight.w700,
                    color: _lime,
                    spacing: 5,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 17),
              decoration: BoxDecoration(
                color: AppColor.background,
                borderRadius: BorderRadius.circular(18),
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Entête commune des deux aperçus : retour, icône, titre de l'écran et logo.
class _PreviewHeader extends StatelessWidget {
  const _PreviewHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 39,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColor.divider)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.arrow_circle_left,
            size: 19,
            color: AppColor.primaryLabels,
          ),
          const SizedBox(width: 18),
          const Icon(
            Icons.insert_chart,
            size: 22,
            color: AppColor.primaryColor,
          ),
          const SizedBox(width: 8),
          Expanded(child: _text(title, size: 15, weight: FontWeight.w600)),
          const WinaWordmark(size: 20, tappable: false),
        ],
      ),
    );
  }
}

Widget _exportLink() => Row(
  mainAxisSize: MainAxisSize.min,
  children: <Widget>[
    const Icon(Icons.download, size: 12, color: AppColor.primaryLabels),
    const SizedBox(width: 4),
    _text(
      'app.bilan-scaffold.exporter-pdf'.tr(),
      size: 10,
      weight: FontWeight.w600,
    ),
  ],
);

// ── Bilan collectif ──

typedef _Block = ({String title, List<(String, String)> rows});

const List<_Block> _leftBlocks = <_Block>[
  (
    title: 'Statistiques passes',
    rows: <(String, String)>[
      ('Passes réussies', '235'),
      ('Passes manquées', '79'),
      ('Total passes', '314'),
      ('Réussite de passes', '74,84 %'),
      ('Passes en profondeur', '1'),
    ],
  ),
  (
    title: 'Statistiques tirs',
    rows: <(String, String)>[
      ('Tirs cadrés', '1'),
      ('Tirs non cadrés', '3'),
      ('Total tirs', '4'),
    ],
  ),
  (
    title: 'Coups de pied arrêtés',
    rows: <(String, String)>[
      ('Penaltys obtenus', '0'),
      ('Penaltys subis', '0'),
    ],
  ),
];

const List<_Block> _rightBlocks = <_Block>[
  (
    title: "Statistiques d'efficacité",
    rows: <(String, String)>[('Récupérations de ballons', '64')],
  ),
  (
    title: 'Statistiques offensives',
    rows: <(String, String)>[
      ('Passes décisives', '0'),
      ('Buts marqués', '0'),
      ('Centres réussis', '2'),
      ('Centres manqués', '4'),
      ('Nombre de centres', '6'),
    ],
  ),
  (
    title: 'Fautes et sanctions',
    rows: <(String, String)>[
      ('Fautes commises', '13'),
      ('Fautes subies', '15'),
    ],
  ),
];

class _Collectif extends StatelessWidget {
  const _Collectif();

  Widget _column(List<_Block> blocks) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final _Block block in blocks) ...<Widget>[
        const SizedBox(height: 7),
        _text(block.title, weight: FontWeight.w700),
        const SizedBox(height: 3),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColor.surface,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: <Widget>[
              for (int i = 0; i < block.rows.length; i++)
                Container(
                  height: _row,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border:
                        i == 0
                            ? null
                            : const Border(
                              top: BorderSide(color: AppColor.divider),
                            ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: _text(block.rows[i].$1, size: 10)),
                      _text(
                        block.rows[i].$2,
                        size: 10,
                        weight: FontWeight.w700,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        _PreviewHeader('app.statistiques-matchs.vitrine-titre-collectif'.tr()),
        SizedBox(
          height: 29,
          child: Row(
            children: <Widget>[
              _text('WINA', size: 12, weight: FontWeight.w700),
              const SizedBox(width: 7),
              Expanded(
                child: _text(
                  'app.statistiques-matchs.vitrine-total-match'.tr(),
                  weight: FontWeight.w600,
                  color: AppColor.primaryColor,
                ),
              ),
              _exportLink(),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: _column(_leftBlocks)),
            const SizedBox(width: 14),
            Expanded(child: _column(_rightBlocks)),
          ],
        ),
      ],
    );
  }
}

// ── Bilan individuel ──

/// Joueur d'exemple : nom, pied fort, numéro, puis les cinq colonnes de passes.
typedef _Sample = (String, String, int, List<String>);

const List<(String, List<_Sample>)> _groups = <(String, List<_Sample>)>[
  (
    'Gardiens',
    <_Sample>[
      ('Said .', 'Droit', 1, <String>['32', '4', '36', '88,89 %', '0']),
    ],
  ),
  (
    'Défenseurs',
    <_Sample>[
      ('Olivier V', 'Droit', 2, <String>['13', '8', '21', '61,90 %', '1']),
      ('Samy .', 'Gauche', 4, <String>['43', '12', '55', '78,18 %', '0']),
      ('Enzo D', 'Droit', 5, <String>['33', '14', '47', '70,21 %', '0']),
      ('Ben .', 'Droit', 3, <String>['21', '7', '28', '75,00 %', '0']),
    ],
  ),
  (
    'Milieux',
    <_Sample>[
      ('Jilo .', 'Droit', 6, <String>['25', '6', '31', '80,65 %', '0']),
      ('Mathieu .', 'Gauche', 7, <String>['12', '3', '15', '80,00 %', '0']),
      ('Shaheen .', 'Droit', 8, <String>['9', '7', '16', '56,25 %', '0']),
    ],
  ),
  (
    'Attaquants',
    <_Sample>[
      ('Gael .', 'Droit', 10, <String>['15', '5', '20', '75,00 %', '0']),
      ('Carl .', 'Droit', 9, <String>['7', '2', '9', '77,78 %', '0']),
      ('Alvin .', 'Gauche', 11, <String>['7', '2', '9', '77,78 %', '0']),
    ],
  ),
];

/// Largeurs des colonnes : nom, pied fort, numéro, puis les statistiques.
const double _nameW = 66;
const double _footW = 60;
const double _numberW = 54;
const List<double> _statW = <double>[72, 72, 58, 86, 120];
const List<String> _statLabels = <String>[
  'Passes réussies',
  'Passes manquées',
  'Total passes',
  'Réussite de\npasses',
  'Passes en profondeur',
];

class _Individuel extends StatelessWidget {
  const _Individuel();

  Widget _cell(double width, Widget child) =>
      SizedBox(width: width, child: child);

  Widget _groupHeader(String label, {required bool withStats}) => Row(
    children: <Widget>[
      Container(
        height: withStats ? 29 : 19,
        padding: const EdgeInsets.only(left: 10),
        decoration: BoxDecoration(
          color: AppColor.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: <Widget>[
            _cell(_nameW, _text(label, size: 9.5, weight: FontWeight.w700)),
            _cell(
              _footW,
              _text('app.statistiques-matchs.pied-fort'.tr(), size: 9.5),
            ),
            _cell(
              _numberW - 10,
              _text('app.statistiques-matchs.numero'.tr(), size: 9.5),
            ),
          ],
        ),
      ),
      if (withStats)
        for (int i = 0; i < _statLabels.length; i++)
          _cell(
            _statW[i],
            Text(
              _statLabels[i],
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.clip,
              style: _style(9, color: AppColor.secondaryLabels),
            ),
          ),
    ],
  );

  Widget _playerRow(_Sample p) => Container(
    height: _row,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColor.divider)),
    ),
    child: Row(
      children: <Widget>[
        const SizedBox(width: 10),
        _cell(_nameW, _text(p.$1, size: 10, color: AppColor.rosterName)),
        _cell(_footW, _text(p.$2, size: 10)),
        _cell(
          _numberW - 10,
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox.square(
              dimension: 18,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Image.asset(_jerseyAsset),
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: _text(
                      '${p.$3}',
                      size: 7.5,
                      weight: FontWeight.w700,
                      color: numberColorForJerseyAsset(_jerseyAsset),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        for (int i = 0; i < p.$4.length; i++)
          _cell(_statW[i], _text(p.$4[i], size: 10, align: TextAlign.center)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _PreviewHeader('app.statistiques-matchs.bilan-individuel'.tr()),
        SizedBox(
          height: 29,
          child: Row(
            children: <Widget>[
              _cell(
                _nameW + _footW + _numberW,
                _text(
                  'app.statistiques-matchs.joueurs'.tr(),
                  weight: FontWeight.w700,
                ),
              ),
              Expanded(
                child: _text(
                  'app.statistiques-matchs.vitrine-statistiques'.tr(),
                  weight: FontWeight.w700,
                ),
              ),
              _exportLink(),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_circle_left,
                size: 14,
                color: AppColor.divider,
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_circle_right,
                size: 14,
                color: AppColor.primaryLabels,
              ),
            ],
          ),
        ),
        for (int g = 0; g < _groups.length; g++) ...<Widget>[
          if (g > 0) const SizedBox(height: 2),
          _groupHeader(_groups[g].$1, withStats: g == 0),
          for (final _Sample p in _groups[g].$2) _playerRow(p),
        ],
      ],
    );
  }
}
