import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:skeleton/skeleton.dart';
import 'package:wina/config/maintenance_gate.dart';
import 'package:wina/config/theme.dart';
import 'package:wina/utils/app_phone.dart';
import 'package:wina/view/widget/check_profil_form.dart';
import 'package:wina/view/widget/phone_field.dart';

/// Faut-il demander son numéro à ce compte ?
///
/// Oui seulement pour la fiche d'un coach (ni adjoint, ni équipe liée) sans aucun numéro et jamais sollicitée,
/// quel que soit l'âge du compte.
bool shouldAskPhone({required Map<String, dynamic>? profile, required bool alreadyAsked}) {
  if (profile == null || alreadyAsked) return false;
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
      final bool show = shouldAskPhone(profile: (await ref.get()).data(), alreadyAsked: done);
      if (!show || _busyElsewhere) return;
      // Le drapeau n'est posé qu'une fois la fenêtre vue et fermée : posé avant, un écran quitté entre-temps ou une
      // fermeture de l'app ferait disparaître la demande pour de bon sans qu'elle ait été affichée.
      await showDialog<void>(
        context: context,
        barrierColor: AppColor.scrim,
        barrierDismissible: false,
        builder: (_) => PhoneCollectDialog(onSave: (String phone) => ref.update(<String, dynamic>{'phone': phone})),
      );
      await LocalConfigController.setData(PhoneInvitePrompt.flagKey(user.uid), boolValue: true);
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

  /// Reçoit le numéro au format +…
  final Future<void> Function(String phone) onSave;

  @override
  State<PhoneCollectDialog> createState() => _PhoneCollectDialogState();
}

class _PhoneCollectDialogState extends State<PhoneCollectDialog> {
  final TextEditingController _phone = TextEditingController();
  PhoneCountry _country = PhoneCountry.fr;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final String? e164 = AppPhone.normalize(_phone.text, _country);
    if (e164 == null) {
      setState(() => _error = 'app.phone-invite.invalide'.tr(namedArgs: <String, String>{'exemple': _country.example}));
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
              PhoneField(
                country: _country,
                onCountryChanged: (PhoneCountry c) => setState(() {
                  _country = c;
                  _error = null;
                }),
                controller: _phone,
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
