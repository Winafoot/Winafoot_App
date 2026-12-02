import 'dart:developer' as developer;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wina/config/maintenance_gate.dart';
import 'package:wina/config/store_version.dart';
import 'package:wina/config/theme.dart';
import 'package:wina/view/widget/confirm_dialog.dart';

/// Propose la mise à jour une fois par lancement de l'app, dès qu'une version plus récente est en ligne sur le
/// store : carte « Votre application doit être mise à jour. » avec « Mettre à jour » et « Plus tard ». Rien n'est
/// bloqué : « Plus tard » ferme la carte, qui revient au prochain lancement tant que l'app n'est pas à jour.
/// Le blocage reste réservé à l'écran de mise à jour forcée (`minBuild`).
class UpdateAvailablePrompt extends StatefulWidget {
  const UpdateAvailablePrompt({super.key, required this.child, this.lookup});

  final Widget child;

  /// Interrogation du store ; par défaut le vrai store, remplaçable dans les tests.
  final Future<StoreRelease?> Function()? lookup;

  /// Vrai dès que la question a été posée : une seule fois par lancement.
  @visibleForTesting
  static bool asked = false;

  @override
  State<UpdateAvailablePrompt> createState() => _UpdateAvailablePromptState();
}

class _UpdateAvailablePromptState extends State<UpdateAvailablePrompt> {
  @override
  void initState() {
    super.initState();
    // Pas en debug : la version du store n'a aucun rapport avec un build de développement.
    final bool injected = widget.lookup != null;
    if (UpdateAvailablePrompt.asked || (kDebugMode && !injected)) return;
    UpdateAvailablePrompt.asked = true;
    _check();
  }

  Future<void> _check() async {
    final StoreRelease? release =
        await (widget.lookup ?? StoreVersion.newerRelease)();
    if (release == null || !mounted || MaintenanceGate.blocksNavigation) {
      return;
    }
    await showDialog<void>(
      context: context,
      barrierColor: AppColor.scrim,
      builder:
          (BuildContext ctx) => AppConfirmDialog(
            title: 'app.update-required-page.titre'.tr(),
            message: 'app.update-required-page.message'.tr(),
            primaryLabel: 'app.update-required-page.bouton'.tr(),
            onPrimary: () {
              Navigator.of(ctx).pop();
              _openStore(release.url);
            },
            secondaryLabel: 'app.update-required-page.plus-tard'.tr(),
            onSecondary: () => Navigator.of(ctx).pop(),
          ),
    );
  }

  Future<void> _openStore(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e, st) {
      developer.log(
        'Ouverture du store impossible',
        name: 'UpdateAvailable',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
