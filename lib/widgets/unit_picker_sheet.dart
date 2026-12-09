import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../constants/units.dart';
import '../services/preferences_service.dart';

/// Opens the unit picker: money in a currency, items or days. Returns the
/// chosen unit, or null when the sheet is dismissed.
Future<String?> showUnitPickerSheet(
  BuildContext context, {
  required String initialUnit,
}) => showModalBottomSheet<String>(
  context: context,
  useSafeArea: true,
  builder: (_) => UnitPicker(initialUnit: initialUnit),
);

class UnitPicker extends StatefulWidget {
  final String initialUnit;

  const UnitPicker({super.key, required this.initialUnit});

  @override
  State<UnitPicker> createState() => _UnitPickerState();
}

class _UnitPickerState extends State<UnitPicker> {
  static const _kinds = ['Money', 'Items', 'Days'];
  static const _kindUnits = [null, unitItems, unitDays];

  late int _kind;
  late int _currency;
  // Until the wheel moves, Confirm keeps the initial code, even one this
  // version does not list (a newer app may have saved it).
  bool _currencyMoved = false;
  late final FixedExtentScrollController _kindController;
  late final FixedExtentScrollController _currencyController;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUnit;
    _kind = initial == unitItems ? 1 : (initial == unitDays ? 2 : 0);
    final code =
        isCurrencyCode(initial) ? initial : PreferencesService.defaultCurrency;
    _currency = supportedCurrencies.indexWhere((c) => c.code == code);
    if (_currency < 0) _currency = 0;
    _kindController = FixedExtentScrollController(initialItem: _kind);
    _currencyController = FixedExtentScrollController(initialItem: _currency);
  }

  @override
  void dispose() {
    _kindController.dispose();
    _currencyController.dispose();
    super.dispose();
  }

  String get _unit {
    final kindUnit = _kindUnits[_kind];
    if (kindUnit != null) return kindUnit;
    if (!_currencyMoved && isCurrencyCode(widget.initialUnit)) {
      return widget.initialUnit;
    }
    return supportedCurrencies[_currency].code;
  }

  Widget _row(String text, TextStyle? style) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, style: style, maxLines: 1),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Count it in', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Kind of amount',
                    child: CupertinoPicker(
                      scrollController: _kindController,
                      itemExtent: 44,
                      onSelectedItemChanged: (i) => setState(() => _kind = i),
                      children: [for (final k in _kinds) _row(k, style)],
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  // Kept alive while hidden, so the wheel and _currency
                  // still agree after switching to Items and back.
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(
                        offstage: _kind != 0,
                        child: Semantics(
                          label: 'Currency',
                          child: CupertinoPicker(
                            scrollController: _currencyController,
                            itemExtent: 44,
                            onSelectedItemChanged: (i) {
                              _currency = i;
                              _currencyMoved = true;
                            },
                            children: [
                              for (final c in supportedCurrencies)
                                _row('${c.code}  ${c.name}', style),
                            ],
                          ),
                        ),
                      ),
                      if (_kind != 0)
                        Center(
                          child: Text(
                            'Whole numbers',
                            style: style?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, _unit),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }
}
