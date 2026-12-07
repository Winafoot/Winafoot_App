import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:skeleton/skeleton.dart';
import 'package:wina/config/maintenance_gate.dart';
import 'package:wina/config/theme.dart';
import 'package:wina/utils/fr_phone.dart';
import 'package:wina/view/widget/check_profil_form.dart';

/// Faut-il demander son numéro à ce compte ?
///
/// Oui seulement pour la fiche d'un coach (ni adjoint, ni équipe liée) sans aucun numéro, jamais sollicitée, et pas
/// toute neuve : à l'inscription, l'écran de vérification par SMS vient déjà de le demander.
bool shouldAskPhone({
  required Map<String, dynamic>? profile,
  required bool alreadyAsked,
  required Duration accountAge,
  Duration minAccountAge = const Duration(days: 2),
}) {
  if (profile == null || alreadyAsked || accountAge < minAccountAge) return false;
  if (profile['assistantOf'] != null || profile['ownerUid'] != null) return false;
  bool filled(Object? v) => v is String && v.trim().isNotEmpty;
  return !filled(profile['phone']) && !filled(profile['verifiedPhone']);
}

/// Demande unique, par compte et par appareil, du numéro de téléphone (facultatif) aux comptes qui n'en ont pas.
/// Le numéro est enregistré tel quel dans `users/{uid}.phone`, sans SMS : le back-office l'affiche « Non vérifié ».
class PhoneInvitePrompt extends StatefulWidget {
  const PhoneInvitePrompt({super.key, required this.child});

  final Widget child;

  /// Vrai dès que la question a été posée : une seule fois par lancement.
  @visibleForTesting
  static bool asked = false;

  static String flagKey(String uid) => 'phone_invite_shown_$uid';

  @override
  State<PhoneInvitePrompt> createState() => _PhoneInvitePromptState();
}

class _PhoneInvitePromptState extends State<PhoneInvitePrompt> {
  @override
  void initState() {
    super.initState();
    if (PhoneInvitePrompt.asked || kDebugMode) return;
    PhoneInvitePrompt.asked = true;
    // Après la carte de mise à jour et l'invitation aux notifications : si l'une est affichée, on repassera.
    unawaited(Future<void>.delayed(const Duration(seconds: 10), _check));
  }

  bool get _busyElsewhere => !mounted || MaintenanceGate.blocksNavigation || ModalRoute.of(context)?.isCurrent == false;

  Future<void> _check() async {
    if (_busyElsewhere) return;
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final bool done = await LocalConfigController.getData<bool>(PhoneInvitePrompt.flagKey(user.uid)) ?? false;
      if (done) return;
      final DocumentReference<Map<String, dynamic>> ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
      final DateTime? created = user.metadata.creationTime;
      final bool show = shouldAskPhone(
        profile: (await ref.get()).data(),
        alreadyAsked: done,
        accountAge: created == null ? const Duration(days: 365) : DateTime.now().difference(created),
      );
      if (!show || _busyElsewhere) return;
      await LocalConfigController.setData(PhoneInvitePrompt.flagKey(user.uid), boolValue: true);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierColor: AppColor.scrim,
        barrierDismissible: false,
        builder: (_) => PhoneCollectDialog(onSave: (String phone) => ref.update(<String, dynamic>{'phone': phone})),
      );
    } catch (e, st) {
      developer.log('demande du numéro impossible', name: 'PhoneInvite', error: e, stackTrace: st);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Saisie facultative du numéro : « Enregistrer » ou « Plus tard ».
class PhoneCollectDialog extends StatefulWidget {
  const PhoneCollectDialog({super.key, required this.onSave});

  /// Reçoit le numéro au format +33…
  final Future<void> Function(String phone) onSave;

  @override
  State<PhoneCollectDialog> createState() => _PhoneCollectDialogState();
}

class _PhoneCollectDialogState extends State<PhoneCollectDialog> {
  final TextEditingController _phone = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final String? e164 = FrPhone.normalize(_phone.text);
    if (e164 == null) {
      setState(() => _error = 'app.phone-invite.invalide'.tr());
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(e164);
      if (mounted) Navigator.of(context).pop();
    } catch (e, st) {
      developer.log('enregistrement du numéro impossible', name: 'PhoneInvite', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'app.phone-invite.echec'.tr();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColor.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'app.phone-invite.titre'.tr(),
                textAlign: TextAlign.center,
                style: AppThemeStyle.semiBStyle(18, AppColor.primaryLabels),
              ),
              const SizedBox(height: 12),
              Text(
                'app.phone-invite.message'.tr(),
                textAlign: TextAlign.center,
                style: AppThemeStyle.regularStyle(14, AppColor.secondaryLabels),
              ),
              const SizedBox(height: 16),
              CpTextField(
                controller: _phone,
                hint: 'Ex. 06 12 34 56 78',
                keyboardType: TextInputType.phone,
                autofillHints: const <String>[AutofillHints.telephoneNumber],
                error: _error != null,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(_error!, style: AppThemeStyle.regularStyle(12, Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 16),
              CpButton(label: 'app.phone-invite.bouton'.tr(), onTap: _save),
              const SizedBox(height: 8),
              CpButton(label: 'app.phone-invite.plus-tard'.tr(), soft: true, onTap: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ),
    );
  }
}
