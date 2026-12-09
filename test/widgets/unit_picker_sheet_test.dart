import 'package:bucketlist/widgets/amount_field.dart';
import 'package:bucketlist/widgets/unit_picker_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the picker on [initial], runs [steps], confirms, returns the result.
Future<String?> pick(
  WidgetTester tester,
  String initial, [
  Future<void> Function()? steps,
]) async {
  String? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder:
            (context) => TextButton(
              onPressed:
                  () async =>
                      result = await showUnitPickerSheet(
                        context,
                        initialUnit: initial,
                      ),
              child: const Text('open'),
            ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await steps?.call();
  await tester.tap(find.text('Confirm'));
  await tester.pumpAndSettle();
  return result;
}

/// Scrolls the [index]th wheel by [rows] (positive = down the list).
Future<void> spin(WidgetTester tester, int index, int rows) async {
  await tester.drag(
    find.byType(CupertinoPicker).at(index),
    Offset(0, -44.0 * rows),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('confirms the initial currency unchanged', (tester) async {
    expect(await pick(tester, 'RON'), 'RON');
  });

  testWidgets('a count unit opens on its kind with no currency wheel', (
    tester,
  ) async {
    expect(
      await pick(tester, 'days', () async {
        expect(find.text('Whole numbers'), findsOneWidget);
      }),
      'days',
    );
  });

  testWidgets('an unlisted currency survives Confirm and a kind round trip', (
    tester,
  ) async {
    expect(await pick(tester, 'TRY'), 'TRY');
    final result = await pick(tester, 'TRY', () async {
      await spin(tester, 0, 1); // Money -> Items
      await spin(tester, 0, -1); // back to Money
    });
    expect(result, 'TRY');
  });

  testWidgets('spinning the kind wheel picks items', (tester) async {
    expect(await pick(tester, 'EUR', () => spin(tester, 0, 1)), 'items');
  });

  testWidgets('the currency survives a trip to Items and back', (tester) async {
    final result = await pick(tester, 'EUR', () async {
      await spin(tester, 1, 2); // EUR -> USD -> RON
      await spin(tester, 0, 1); // Money -> Items
      await spin(tester, 0, -1); // back to Money
    });
    expect(result, 'RON');
  });

  test('AmountField.textOf drops .0 and parse rejects non-finite input', () {
    expect(AmountField.textOf(5.0), '5');
    expect(AmountField.textOf(12.5), '12.5');
    expect(AmountField.textOf(null), '');
    expect(AmountField.parse('Infinity'), isNull);
    expect(AmountField.parse('NaN'), isNull);
    expect(AmountField.parse(' 7 '), 7);
  });

  testWidgets('a whole-number count can be edited after loading', (
    tester,
  ) async {
    final controller = TextEditingController(text: AmountField.textOf(5.0));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmountField(
            controller: controller,
            unit: 'items',
            onUnitChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '${controller.text}1');
    expect(controller.text, '51');
  });

  testWidgets('switching the amount to days drops the cents', (tester) async {
    final controller = TextEditingController(text: '12.50');
    String? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmountField(
            controller: controller,
            unit: 'EUR',
            onUnitChanged: (u) => changed = u,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    await spin(tester, 0, 2); // Money -> Days
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(changed, 'days');
    expect(controller.text, '12');
  });
}
