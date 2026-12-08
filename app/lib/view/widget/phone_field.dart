import 'package:flutter/material.dart';
import 'package:wina/config/phone_scale.dart';
import 'package:wina/utils/app_phone.dart';
import 'package:wina/view/widget/check_profil_form.dart';

/// Choix du pays puis saisie du numéro.
class PhoneField extends StatelessWidget {
  const PhoneField({
    super.key,
    required this.country,
    required this.onCountryChanged,
    required this.controller,
    this.onChanged,
    this.error = false,
  });

  final PhoneCountry country;
  final ValueChanged<PhoneCountry> onCountryChanged;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CpDropdown<PhoneCountry>(
          value: country,
          values: PhoneCountry.values,
          labelOf: (PhoneCountry c) => '${c.flag}  ${c.label} (${c.dialCode})',
          onChanged: onCountryChanged,
        ),
        cSh(8),
        CpTextField(
          controller: controller,
          hint: 'Ex. ${country.example}',
          keyboardType: TextInputType.phone,
          autofillHints: const <String>[AutofillHints.telephoneNumber],
          error: error,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
