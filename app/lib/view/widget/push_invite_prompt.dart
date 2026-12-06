import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:skeleton/skeleton.dart';
import 'package:wina/config/maintenance_gate.dart';
import 'package:wina/config/theme.dart';
import 'package:wina/view/widget/confirm_dialog.dart';

/// Faut-il inviter ce compte à activer les notifications ?
///
/// Oui seulement si le compte a les notifications **désactivées** (`false` explicite : un compte dont les réglages ne
/// sont pas encore chargés n'est pas invité), qu'il n'a jamais reçu l'invitation, et qu'il n'est pas tout neuf (il vient
/// de voir l'écran de permissions : le relancer aussitôt serait de l'harcèlement).
bool shouldInvitePush({
  required bool? pushEnabled,
  required bool alreadyInvited,
  required Duration accountAge,
  Duration minAccountAge = const Duration(days: 2),
}) {
  if (pushEnabled != false) return false;
  if (alreadyInvited) return false;
  return accountAge >= minAccountAge;
}

/// Invitation unique, par compte et par appareil, à activer les notifications : rattrape les comptes dont les
/// notifications ont été coupées (refus à l'inscription, déconnexion d'une ancienne version, nouveau téléphone) et qui
/// n'ont jamais pensé à rouvrir les réglages. Rien n'est activé sans l'action de l'utilisateur ; « Plus tard » ferme
/// pour de bon, l'interrupteur des réglages reste disponible.
class PushInvitePrompt extends ConsumerStatefulWidget {
  const PushInvitePrompt({super.key, required this.child});

  final Widget child;

  /// Vrai dès que la question a été posée : une seule fois par lancement.
  @visibleForTesting
  static bool asked = false;

  static String flagKey(String uid) => 'push_invite_shown_$uid';

  @override
  ConsumerState<PushInvitePrompt> createState() => _PushInvitePromptState();
}

class _PushInvitePromptState extends ConsumerState<PushInvitePrompt> {
  @override
  void initState() {
    super.initState();
    if (PushInvitePrompt.asked || kDebugMode) return;
    PushInvitePrompt.asked = true;
    // Laisse d'abord passer la carte de mise à jour et le chargement des réglages du compte.
    unawaited(Future<void>.delayed(const Duration(seconds: 6), _check));
  }

  Future<void> _check() async {
    if (!mounted || MaintenanceGate.blocksNavigation) return;
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    // Un autre dialogue (mise à jour) est déjà affiché : on repasse au prochain lancement.
    if (ModalRoute.of(context)?.isCurrent == false) return;

    final bool invited =
        await LocalConfigController.getData<bool>(
          PushInvitePrompt.flagKey(user.uid),
        ) ??
        false;
    final DateTime? created = user.metadata.creationTime;
    final bool show = shouldInvitePush(
      pushEnabled: ref.read(userProvider).metadata?.enablePushNotification,
      alreadyInvited: invited,
      accountAge:
          created == null
              ? const Duration(days: 365)
              : DateTime.now().difference(created),
    );
    if (!show || !mounted) return;

    await LocalConfigController.setData(
      PushInvitePrompt.flagKey(user.uid),
      boolValue: true,
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierColor: AppColor.scrim,
      builder:
          (BuildContext ctx) => AppConfirmDialog(
            title: 'app.push-invite.titre'.tr(),
            message: 'app.push-invite.message'.tr(),
            primaryLabel: 'app.push-invite.bouton'.tr(),
            onPrimary: () {
              Navigator.of(ctx).pop();
              unawaited(_enable(user.uid));
            },
            secondaryLabel: 'app.push-invite.plus-tard'.tr(),
            onSecondary: () => Navigator.of(ctx).pop(),
          ),
    );
  }

  Future<void> _enable(String uid) async {
    try {
      final NotificationSettings settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      // Refus déjà enregistré par le système : la fenêtre ne s'affichera plus, seuls les Réglages du téléphone peuvent
      // l'accorder.
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        if (mounted) {
          await SettingsController.permissionToRedirectToSettings(
            context,
            'notification',
          );
        }
        return;
      }
      if (!mounted) return;
      await NotifPermissionController.setPushNotificationPermission(
        context,
        ref,
        true,
        uid,
      );
    } catch (e) {
      debugPrint('PushInvitePrompt: activation impossible : $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
