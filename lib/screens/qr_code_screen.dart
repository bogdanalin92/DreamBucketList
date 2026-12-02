import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../widgets/sign_in_to_share_prompt.dart';

class QRCodeScreen extends StatefulWidget {
  /// Test hook; defaults to the signed-in Firebase user.
  final User? Function()? currentUser;
  const QRCodeScreen({super.key, this.currentUser});

  @override
  State<QRCodeScreen> createState() => _QRCodeScreenState();
}

class _QRCodeScreenState extends State<QRCodeScreen> {
  String? _userId;
  bool _isAnonymous = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _getUserId();
  }

  Future<void> _getUserId() async {
    final user =
        widget.currentUser != null
            ? widget.currentUser!()
            : FirebaseAuth.instance.currentUser;
    if (user != null && !user.isAnonymous) {
      setState(() {
        _userId = user.uid;
        _isLoading = false;
      });
    } else {
      setState(() {
        _isAnonymous = user?.isAnonymous ?? false;
        _isLoading = false;
      });
    }
  }

  Future<void> _copyIdToClipboard() async {
    if (_userId != null) {
      await Clipboard.setData(ClipboardData(text: _userId!));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User ID copied to clipboard')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My QR Code')),
      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _isAnonymous
              ? const SignInToSharePrompt()
              : _userId == null
              ? const Center(
                child: Text(
                  'You need to be signed in to share your bucket list.',
                  textAlign: TextAlign.center,
                ),
              )
              : QrShareContent(userId: _userId!, onCopy: _copyIdToClipboard),
    );
  }
}

/// Success-state content of [QRCodeScreen]. Scrolls so it stays usable on small
/// screens and large text, and clears the system navigation bar.
class QrShareContent extends StatelessWidget {
  const QrShareContent({super.key, required this.userId, required this.onCopy});

  final String userId;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder:
          (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              32,
              32,
              32,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight -
                        64 -
                        MediaQuery.paddingOf(context).bottom)
                    .clamp(0.0, double.infinity),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Share this QR code with friends to let them see your shared bucket list items',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 32),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            spreadRadius: 1,
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: userId,
                        version: QrVersions.auto,
                        size: 200,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.surfaceVariant,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                userId,
                                style: TextStyle(
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.copy),
                            onPressed: onCopy,
                            tooltip: 'Copy User ID',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }
}
