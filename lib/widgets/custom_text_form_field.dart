import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A labelled text field in the Horizon input style (from the theme). The
/// label floats above the text, so a filled field still says what it is.
///
/// Used by: AddBucketListScreen, AmountField
class CustomTextFormField extends StatelessWidget {
  final TextEditingController? controller;
  final String labelText;
  final IconData? prefixIcon;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLines;
  final bool alignLabelWithHint;
  final Widget? suffixIcon;
  final int? maxLength;

  const CustomTextFormField({
    super.key,
    this.controller,
    required this.labelText,
    this.prefixIcon,
    this.validator,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
    this.alignLabelWithHint = false,
    this.suffixIcon,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    decoration: InputDecoration(
      labelText: labelText,
      prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20),
      suffixIcon: suffixIcon,
      alignLabelWithHint: alignLabelWithHint,
    ),
    validator: validator,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    maxLines: maxLines,
    maxLength: maxLength,
  );
}
