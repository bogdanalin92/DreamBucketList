import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_links.dart';
import '../services/ad_service.dart';

const privacyScreenSummary =
    'Your dreams are stored on this phone. Dreams you share are copied to Google Firebase so people with your share code can see them, including their photos if you allow cloud photos in your profile. Ads are provided by Google AdMob based on your consent choice where required.';

/// Opens the privacy policy in the external browser; never throws.
/// [launcher] is injectable for tests.
Future<void> openPrivacyPolicy(
  BuildContext context, {
  Future<bool> Function(Uri url)? launcher,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final launch =
      launcher ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication);
  var opened = false;
  try {
    opened = await launch(Uri.parse(privacyPolicyUrl));
  } catch (_) {}
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          "Couldn't open the privacy policy. Visit $privacyPolicyUrl",
        ),
      ),
    );
  }
}

class PrivacyPolicyTile extends StatelessWidget {
  const PrivacyPolicyTile({super.key, this.launcher});

  final Future<bool> Function(Uri url)? launcher;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.policy_outlined),
        title: const Text('Privacy policy'),
        trailing: const Icon(Icons.open_in_new),
        onTap: () => openPrivacyPolicy(context, launcher: launcher),
      ),
    );
  }
}

/// Consent line for sign-up; wraps freely and links to the policy.
class PrivacyPolicyConsentText extends StatefulWidget {
  const PrivacyPolicyConsentText({super.key, this.launcher});

  final Future<bool> Function(Uri url)? launcher;

  @override
  State<PrivacyPolicyConsentText> createState() =>
      _PrivacyPolicyConsentTextState();
}

class _PrivacyPolicyConsentTextState extends State<PrivacyPolicyConsentText> {
  late final TapGestureRecognizer _tap =
      TapGestureRecognizer()
        ..onTap = () => openPrivacyPolicy(context, launcher: widget.launcher);

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: 'By creating an account you agree to the ',
        children: [
          TextSpan(
            text: 'Privacy Policy',
            recognizer: _tap,
            semanticsLabel: 'Privacy Policy, opens in browser',
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.underline,
            ),
          ),
        ],
      ),
      textAlign: TextAlign.center,
      style: theme.textTheme.bodyMedium,
    );
  }
}

/// Opens the UMP privacy options form; shown only where one is required.
class AdPrivacyChoicesTile extends StatelessWidget {
  const AdPrivacyChoicesTile({super.key});

  @override
  Widget build(BuildContext context) {
    final adService = context.read<AdService>();
    return FutureBuilder<bool>(
      future: adService.privacyOptionsRequired(),
      builder: (context, snapshot) {
        if (snapshot.data != true) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.ads_click_outlined),
              title: const Text('Ad privacy choices'),
              onTap: adService.showPrivacyOptions,
            ),
          ),
        );
      },
    );
  }
}

class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key, this.policyLauncher});

  final Future<bool> Function(Uri url)? policyLauncher;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Security'), elevation: 0),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AdPrivacyChoicesTile(),
              PrivacyPolicyTile(launcher: policyLauncher),
              const SizedBox(height: 16),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text(
                    privacyScreenSummary,
                    style: TextStyle(fontSize: 14, height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
