import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:wina/config/phone_scale.dart';
import 'package:wina/config/skeleton_config.dart' show kCloudRegion;
import 'package:wina/config/theme.dart';
import 'package:wina/utils/app_phone.dart';
import 'package:wina/view/widget/app_notif.dart';
import 'package:wina/view/widget/check_profil_form.dart';
import 'package:wina/view/widget/code_field.dart';
import 'package:wina/view/widget/phone_field.dart';

/// Confirmation du compte par SMS, à l'inscription : le coach choisit son pays, saisit son numéro, reçoit un code à 6 chiffres
/// et le saisit. Le numéro est alors rattaché à son compte (`linkWithCredential`) et le serveur le copie dans sa fiche
/// (callable `confirmPhone`).
///
/// Se ferme avec `true` quand le numéro est vérifié, `false` si le coach choisit « Plus tard » : l'app n'exige pas la
/// vérification, il peut la refaire plus tard.
class VerifyPhonePage extends StatefulWidget {
  const VerifyPhonePage({super.key});

  /// Message affiché pour un code d'erreur Firebase Authentication.
  @visibleForTesting
  static String messageFor(String code) {
    switch (code) {
      case 'invalid-phone-number':
        return 'Ce numéro n’est pas valide.';
      case 'invalid-verification-code':
        return 'Code incorrect. Vérifiez les 6 chiffres reçus par SMS.';
      case 'session-expired':
      case 'code-expired':
        return 'Ce code a expiré. Demandez-en un nouveau.';
      case 'credential-already-in-use':
      case 'phone-number-already-exists':
        return 'Ce numéro est déjà utilisé par un autre compte.';
      case 'provider-already-linked':
        return 'Un numéro est déjà rattaché à ce compte.';
      case 'too-many-requests':
        return 'Trop de tentatives. Réessayez dans un moment.';
      case 'quota-exceeded':
        return 'Envoi de SMS momentanément indisponible. Réessayez plus tard.';
      case 'operation-not-allowed':
        return 'La vérification par SMS n’est pas disponible pour ce numéro.';
      case 'web-context-cancelled':
      case 'web-context-canceled':
        return 'La vérification a été interrompue. Réessayez et laissez la page se terminer.';
      case 'captcha-check-failed':
      case 'missing-client-identifier':
      case 'app-not-authorized':
      case 'invalid-app-credential':
      case 'missing-app-credential':
        return 'L’application n’a pas pu être vérifiée. Réessayez dans un instant.';
      case 'network-request-failed':
        return 'Connexion impossible. Vérifiez votre réseau.';
      default:
        // Le code est ajouté pour qu'une erreur inconnue puisse être signalée telle quelle.
        return code.isEmpty
            ? 'Vérification impossible. Réessayez dans un instant.'
            : 'Vérification impossible. Réessayez dans un instant. (code : $code)';
    }
  }

  @override
  State<VerifyPhonePage> createState() => _VerifyPhonePageState();
}

class _VerifyPhonePageState extends State<VerifyPhonePage> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _code = TextEditingController();

  PhoneCountry _country = PhoneCountry.fr;

  /// Numéro au format +…, une fois le SMS demandé.
  String? _e164;
  String? _verificationId;
  int? _resendToken;
  bool _busy = false;
  bool _error = false;

  bool get _codeStep => _verificationId != null;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Demande l'envoi du SMS. Renvoie `true` si l'envoi est parti.
  Future<bool> _sendSms({bool resend = false}) async {
    final String? e164 = resend ? _e164 : AppPhone.normalize(_phone.text, _country);
    if (e164 == null) {
      setState(() => _error = true);
      showAppNotif(
        context,
        title: 'Numéro invalide',
        subTitle: 'Saisissez un numéro de mobile, par exemple ${_country.example}.',
        success: false,
      );
      return false;
    }
    if (!resend) setState(() => _busy = true);
    // `verifyPhoneNumber` rend la main dès que l'envoi est lancé : la réponse de Firebase (code envoyé ou refus)
    // arrive plus tard, dans les rappels. On attend donc l'un d'eux avant de conclure, sinon un refus n'est jamais vu.
    final Completer<String?> outcome = Completer<String?>();
    void finish(String? failure) {
      if (!outcome.isCompleted) outcome.complete(failure);
    }

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: e164,
        timeout: const Duration(seconds: 60),
        forceResendingToken: resend ? _resendToken : null,
        // Android : le SMS est lu automatiquement, le code n'a pas à être saisi.
        verificationCompleted: (PhoneAuthCredential credential) {
          finish(null);
          if (mounted) _link(credential);
        },
        verificationFailed: (FirebaseAuthException e) {
          developer.log(
            'verifyPhoneNumber refusé : ${e.code}',
            name: 'VerifyPhone',
            error: e,
          );
          finish(VerifyPhonePage.messageFor(e.code));
        },
        codeSent: (String verificationId, int? resendToken) {
          if (mounted) {
            setState(() {
              _e164 = e164;
              _verificationId = verificationId;
              _resendToken = resendToken;
              _error = false;
            });
          }
          finish(null);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          if (mounted && _verificationId != null) _verificationId = verificationId;
        },
      );
    } catch (e, st) {
      developer.log(
        'verifyPhoneNumber a échoué',
        name: 'VerifyPhone',
        error: e,
        stackTrace: st,
      );
      finish(VerifyPhonePage.messageFor(e is FirebaseAuthException ? e.code : ''));
    }
    final String? failure = await outcome.future.timeout(
      const Duration(seconds: 75),
      onTimeout: () => 'Aucune réponse de Firebase. Vérifiez votre connexion et réessayez.',
    );
    if (!mounted) return failure == null;
    setState(() => _busy = false);
    if (failure != null) {
      showAppNotif(
        context,
        title: 'Envoi impossible',
        subTitle: failure,
        success: false,
      );
      return false;
    }
    return true;
  }

  Future<void> _submitCode() async {
    if (_busy || _verificationId == null) return;
    final String code = _code.text.trim();
    if (code.length != kEmailCodeLength) {
      setState(() => _error = true);
      showAppNotif(
        context,
        title: 'Code incomplet',
        subTitle: 'Saisissez les $kEmailCodeLength chiffres reçus par SMS.',
        success: false,
      );
      return;
    }
    await _link(
      PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: code,
      ),
    );
  }

  /// Rattache le numéro au compte puis demande au serveur de le copier dans la fiche.
  Future<void> _link(PhoneAuthCredential credential) async {
    if (_busy && _verificationId == null) return;
    setState(() {
      _busy = true;
      _error = false;
    });
    String? failure;
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw FirebaseAuthException(code: 'no-current-user');
      await user.linkWithCredential(credential);
      // Le jeton doit porter le numéro avant l'appel au serveur.
      await user.getIdToken(true);
      await FirebaseFunctions.instanceFor(region: kCloudRegion)
          .httpsCallable('confirmPhone')
          .call<Object?>();
    } on FirebaseAuthException catch (e) {
      failure = VerifyPhonePage.messageFor(e.code);
    } on FirebaseFunctionsException catch (e, st) {
      developer.log(
        'confirmPhone refusé',
        name: 'VerifyPhone',
        error: e,
        stackTrace: st,
      );
      // Le numéro est bien rattaché au compte ; seule la copie dans la fiche a échoué.
      failure = 'Numéro vérifié, mais l’enregistrement a échoué. Réessayez.';
    } catch (e, st) {
      developer.log(
        'rattachement du numéro échoué',
        name: 'VerifyPhone',
        error: e,
        stackTrace: st,
      );
      failure = VerifyPhonePage.messageFor('');
    }
    if (!mounted) return;

    if (failure != null) {
      setState(() {
        _busy = false;
        _error = true;
      });
      showAppNotif(
        context,
        title: 'Vérification impossible',
        subTitle: failure,
        success: false,
      );
      return;
    }

    showAppNotif(
      context,
      title: 'Numéro confirmé',
      subTitle: 'Merci, votre numéro de téléphone est vérifié.',
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return CheckProfilScaffold(
      title: 'Vérifiez votre compte avec votre numéro de téléphone',
      portraitOnPhone: true,
      children: <Widget>[
        if (!_codeStep) ...<Widget>[
          Text(
            'Saisissez votre numéro de mobile : nous vous envoyons un code '
            'à 6 chiffres par SMS pour confirmer votre compte.',
            style: AppThemeStyle.regularStyle(cFs(13), AppColor.secondaryLabels),
          ),
          cSh(20),
          const CpLabel('Numéro de mobile'),
          cSh(8),
          PhoneField(
            country: _country,
            onCountryChanged: (PhoneCountry c) => setState(() {
              _country = c;
              _error = false;
            }),
            controller: _phone,
            error: _error,
            onChanged: (_) {
              if (_error) setState(() => _error = false);
            },
          ),
          cSh(18),
          CpButton(
            label: _busy ? 'Envoi…' : 'Recevoir le code',
            onTap: () async {
              if (_busy) return;
              await _sendSms();
            },
          ),
        ] else ...<Widget>[
          Text(
            'Nous avons envoyé un code à 6 chiffres au ${AppPhone.display(_e164!)}. '
            'Saisissez-le ci-dessous pour confirmer votre numéro.',
            style: AppThemeStyle.regularStyle(cFs(13), AppColor.secondaryLabels),
          ),
          cSh(20),
          const CpLabel('Code de vérification'),
          cSh(8),
          CpCodeField(
            controller: _code,
            error: _error,
            autofocus: true,
            onChanged: (_) {
              if (_error) setState(() => _error = false);
            },
            onCompleted: (_) => _submitCode(),
          ),
          cSh(6),
          ResendCodeLink(onResend: () => _sendSms(resend: true)),
          cSh(18),
          CpButton(
            label: _busy ? 'Vérification…' : 'Valider',
            onTap: _submitCode,
          ),
        ],
        cSh(10),
        CpButton(
          label: 'Plus tard',
          soft: true,
          onTap: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
