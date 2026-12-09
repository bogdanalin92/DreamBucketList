import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/utils/theme.dart';
import 'package:bucketlist/widgets/dream_horizon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BucketListItem _item(String id, {bool complete = false}) =>
    BucketListItem(id: id, userId: 'u', item: 'Dream $id', complete: complete);

Widget _wrap(Widget child) =>
    MaterialApp(theme: AppTheme.lightTheme, home: Scaffold(body: child));

void main() {
  group('horizonDots', () {
    test('reached dots sit above the line, open ones below', () {
      final dots = horizonDots([
        ('a', true),
        ('b', false),
        ('c', true),
        ('d', false),
      ]);
      expect(dots, hasLength(4));
      for (final d in dots) {
        expect(d.x, inInclusiveRange(0, 1));
        if (d.reached) {
          expect(d.y, lessThan(horizonLine));
        } else {
          expect(d.y, greaterThan(horizonLine));
        }
      }
    });

    test('a dream keeps its spot whatever the list order', () {
      final first = horizonDots([('a', false), ('b', false)]);
      final second = horizonDots([('b', false), ('a', false)]);
      expect(second[1].x, first[0].x);
      expect(second[1].y, first[0].y);
    });

    test('draws at most $maxDotsPerGroup dots per group', () {
      final dots = horizonDots([
        for (var i = 0; i < 100; i++) ('r$i', true),
        for (var i = 0; i < 100; i++) ('o$i', false),
      ]);
      expect(dots.where((d) => d.reached), hasLength(maxDotsPerGroup));
      expect(dots.where((d) => !d.reached), hasLength(maxDotsPerGroup));
    });
  });

  testWidgets('announces how many dreams are reached', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        DreamHorizon(
          items: [
            _item('1', complete: true),
            _item('2'),
            _item('3'),
            for (var i = 0; i < 60; i++) _item('x$i', complete: true),
          ],
        ),
      ),
    );
    // The full count, not the capped number of dots.
    expect(find.bySemanticsLabel('61 of 63 dreams reached'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('renders an empty horizon without errors', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(const DreamHorizon(items: [])));
    expect(find.bySemanticsLabel('0 of 0 dreams reached'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('decorative horizon is hidden from screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(const DreamHorizon.decorative()));
    expect(find.bySemanticsLabel(RegExp('dreams reached')), findsNothing);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
