import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/bucket_list_item.dart';
import '../services/interfaces/firebase_service_interface.dart';
import '../utils/theme.dart';
import '../viewmodels/bucket_list_view_model.dart';
import '../widgets/sign_in_to_share_prompt.dart';
import 'qr_scanner_screen.dart';
import 'shared_bucket_list_screen.dart';

/// QR modules: Ink indigo on the always-white card, in both themes.
const Color qrInk = Color(0xFF1F2350);

/// Dreams a friend with the share code can see: shared and backed up.
List<BucketListItem> sharedDreams(Iterable<BucketListItem> items) => [
  for (final i in items)
    if (i.shareable && !i.localOnly && !i.isDeleted) i,
];

/// "06 My share code": the QR friends scan, what it shows them, and the way
/// to open a friend's code.
class QRCodeScreen extends StatelessWidget {
  /// Test hooks; default to the signed-in Firebase user and the Firestore
  /// service of the friend's dreams screen.
  final User? Function()? currentUser;
  final FirebaseServiceInterface? firebaseService;
  const QRCodeScreen({super.key, this.currentUser, this.firebaseService});

  User? get _user =>
      currentUser != null ? currentUser!() : FirebaseAuth.instance.currentUser;

  Future<void> _scan(BuildContext context) async {
    final code = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const QRScannerScreen()));
    if (code == null || !context.mounted) return;
    if (code == _user?.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("That's your own share code.")),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => SharedBucketListScreen(
              shareCode: code,
              firebaseService: firebaseService,
            ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String code) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Share code copied. Anyone who has it can see your shared dreams.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final account = user != null && !user.isAnonymous;
    // Selected every build (not only for accounts): select must not be
    // called conditionally.
    final shared = context.select<BucketListViewModel, List<String>>(
      (vm) => [for (final i in sharedDreams(vm.allItems)) i.item],
    );
    final scan = OutlinedButton.icon(
      onPressed: () => _scan(context),
      icon: const Icon(Icons.qr_code_scanner),
      label: const Text('Scan a friend’s code'),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('My share code')),
      body:
          account
              ? QrShareContent(
                userId: user.uid,
                onCopy: () => _copy(context, user.uid),
                shared: shared,
                scanButton: scan,
              )
              : SafeArea(
                top: false,
                child: Column(
                  children: [
                    const Expanded(child: SignInToSharePrompt()),
                    Padding(padding: const EdgeInsets.all(16), child: scan),
                  ],
                ),
              ),
    );
  }
}

/// "3 dreams shared: Japan, Run a marathon and 1 more".
String sharedSummary(List<String> titles) {
  final n = titles.length;
  if (n == 0) return 'No dreams shared yet. Turn on Share on a dream.';
  final head = '$n ${n == 1 ? 'dream' : 'dreams'} shared';
  final shown = titles.take(2).join(', ');
  return n > 2 ? '$head: $shown and ${n - 2} more' : '$head: $shown';
}

/// Account content of [QRCodeScreen]. Scrolls so it stays usable on small
/// screens and large text, and clears the system navigation bar.
class QrShareContent extends StatelessWidget {
  const QrShareContent({
    super.key,
    required this.userId,
    required this.onCopy,
    this.shared = const [],
    this.scanButton,
  });

  final String userId;
  final VoidCallback onCopy;

  /// Titles of the dreams the code shows.
  final List<String> shared;
  final Widget? scanButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = DreamPalette.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Friends who scan this see the dreams you share. Nothing else.',
            style: theme.textTheme.bodyLarge?.copyWith(color: p.mutedInk),
          ),
          const SizedBox(height: 24),
          Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppTheme.sheetRadius),
                border: Border.all(color: p.mist),
              ),
              child: Semantics(
                label: 'Your share code as a QR code',
                child: QrImageView(
                  data: userId,
                  size: 220,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: qrInk,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: qrInk,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: onCopy,
              icon: const Icon(Icons.copy),
              label: const Text('Copy share code'),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            sharedSummary(shared),
            style: theme.textTheme.titleMedium,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          if (scanButton != null) ...[const SizedBox(height: 24), scanButton!],
        ],
      ),
    );
  }
}
