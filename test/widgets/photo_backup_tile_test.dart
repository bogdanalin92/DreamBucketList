import 'package:bucketlist/services/preferences_service.dart';
import 'package:bucketlist/widgets/photo_backup_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late PreferencesService prefs;
  var changes = 0;

  Future<void> pump(WidgetTester tester, {required bool legacy}) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await PreferencesService.getInstance();
    await prefs.setPhotoConsent(legacy);
    await prefs.setPhotoBackupConsent(false);
    changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PhotoBackupTile(onChanged: () => changes++)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('legacy consent shows ON with helper and action', (tester) async {
    await pump(tester, legacy: true);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    expect(
      find.text('Only photos of shared dreams are backed up.'),
      findsOneWidget,
    );
    expect(find.text('Include private dreams'), findsOneWidget);
  });

  testWidgets('switching off clears both keys', (tester) async {
    await pump(tester, legacy: true);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(prefs.getPhotoConsent(), isFalse);
    expect(prefs.getPhotoBackupConsent(), isFalse);
    expect(changes, 1);
    expect(find.text('Include private dreams'), findsNothing);
  });

  testWidgets('Include private dreams confirms then sets backup consent', (
    tester,
  ) async {
    await pump(tester, legacy: true);
    await tester.tap(find.text('Include private dreams'));
    await tester.pumpAndSettle();
    expect(find.text('Back up photos?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Back up photos'));
    await tester.pumpAndSettle();
    expect(prefs.getPhotoBackupConsent(), isTrue);
    expect(find.text('Include private dreams'), findsNothing);
  });

  testWidgets('turning on from off needs the dialog; cancel changes nothing', (
    tester,
  ) async {
    await pump(tester, legacy: false);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(prefs.getPhotoBackupConsent(), isFalse);
    expect(changes, 0);
  });
}
