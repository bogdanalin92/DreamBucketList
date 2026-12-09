import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/units.dart';
import 'custom_text_form_field.dart';
import 'unit_picker_sheet.dart';

/// The optional amount of a dream with a pill that opens the unit picker.
/// Money allows cents; items and days are whole numbers.
class AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String unit;
  final ValueChanged<String> onUnitChanged;

  const AmountField({
    super.key,
    required this.controller,
    required this.unit,
    required this.onUnitChanged,
  });

  /// The typed amount, or null when the field is empty or not a number.
  static double? parse(String text) {
    final value = double.tryParse(text.trim());
    return value != null && value.isFinite ? value : null;
  }

  /// [value] as the field shows it: "5", not "5.0", so a whole-number
  /// filter for items and days still accepts edits.
  static String textOf(double? value) {
    if (value == null || !value.isFinite) return '';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  Future<void> _pickUnit(BuildContext context) async {
    final picked = await showUnitPickerSheet(context, initialUnit: unit);
    if (picked == null || picked == unit) return;
    // Counts are whole numbers: drop any cents typed for money.
    if (isCountUnit(picked) && controller.text.contains('.')) {
      controller.text = controller.text.split('.').first;
    }
    onUnitChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final count = isCountUnit(unit);
    final colors = Theme.of(context).colorScheme;
    return CustomTextFormField(
      controller: controller,
      labelText: 'Amount (optional)',
      prefixIcon: switch (unit) {
        unitItems => Icons.inventory_2_outlined,
        unitDays => Icons.calendar_today_outlined,
        _ => Icons.payments_outlined,
      },
      keyboardType:
          count
              ? TextInputType.number
              : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(count ? r'^\d{0,9}' : r'^\d{0,9}\.?\d{0,2}'),
        ),
      ],
      suffixIcon: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: TextButton.icon(
          onPressed: () => _pickUnit(context),
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.expand_more, size: 18),
          label: Text(unit, semanticsLabel: 'Unit $unit. Change unit'),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: StadiumBorder(side: BorderSide(color: colors.outline)),
          ),
        ),
      ),
    );
  }
}
