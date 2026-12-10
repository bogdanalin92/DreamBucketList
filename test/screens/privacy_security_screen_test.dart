import 'package:bucketlist/constants/app_links.dart';
import 'package:bucketlist/screens/privacy_security_screen.dart';
import 'package:bucketlist/services/ad_service.dart';
import 'package:bucketlist/widgets/photo_backup_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _NoConsent implements ConsentGateway {
  @override
  Future<void> gatherConsent() async {}
  @override
  Future<bool> canRequestAds() async => false;
  @override
  Future<bool> privacyOptionsRequired() async => false;
  @override
  Future<void> showPrivacyOptions() async {}
}

Widget _app(
  Future<bool> Function(Uri) launcher, {
  VoidCallback? onPhotoBackupChanged,
}) => Provider<AdService>.value(
  value: AdService(consent: _NoConsent(), initializeAds: () async {}),
  child: MaterialApp(
    home: PrivacySecurityScreen(
      policyLauncher: launcher,
      onPhotoBackupChanged: onPhotoBackupChanged,
    ),
  ),
);

void main() {
  testWidgets('renders policy tile and truthful copy', (tester) async {
    await tester.pumpWidget(_app((_) async => true));
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text(privacyScreenSummary), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('accounts get the photo backup switch here', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      _app((_) async => true, onPhotoBackupChanged: () {}),
    );
    await tester.pump();
    expect(find.text('Privacy and data'), findsOneWidget);
    expect(find.byType(PhotoBackupTile), findsOneWidget);
  });

  testWidgets('tap launches the policy url', (tester) async {
    Uri? opened;
    await tester.pumpWidget(
      _app((u) async {
        opened = u;
        return true;
      }),
    );
    await tester.tap(find.text('Privacy policy'));
    await tester.pump();
    expect(opened.toString(), privacyPolicyUrl);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('launcher returning false shows snackbar with url', (
    tester,
  ) async {
    await tester.pumpWidget(_app((_) async => false));
    await tester.tap(find.text('Privacy policy'));
    await tester.pump();
    expect(find.textContaining(privacyPolicyUrl), findsOneWidget);
  });

  testWidgets('launcher throwing shows snackbar and does not throw', (
    tester,
  ) async {
    await tester.pumpWidget(_app((_) async => throw Exception('no browser')));
    await tester.tap(find.text('Privacy policy'));
    await tester.pump();
    expect(find.textContaining(privacyPolicyUrl), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
