import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../utils/qr_scanner_util.dart';
import '../utils/share_code.dart';
import '../utils/theme.dart';

/// Reads a friend's share code from the camera, a photo, or typing, and pops
/// it once it passes [isValidShareCode]. The camera is optional: if it is
/// denied, the other two still work.
class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({super.key});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen>
    with WidgetsBindingObserver {
  // One controller for the screen's lifetime. MobileScanner only observes the
  // app lifecycle for controllers it creates itself, so this screen does it.
  final MobileScannerController controller = MobileScannerController();
  final _codeController = TextEditingController();
  final _qrScannerUtil = QRScannerUtil();
  bool _hasScanned = false;
  bool _readingPhoto = false;
  DateTime? _lastRejectedAt;
  bool _isFlashOn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!controller.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.resumed:
        final v = controller.value;
        if (!v.isRunning && !v.isStarting) unawaited(_start());
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
        unawaited(controller.stop());
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _start() async {
    try {
      await controller.start();
    } catch (_) {
      // Already starting or camera unavailable; the preview shows its own error.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    _codeController.dispose();
    _qrScannerUtil.close();
    super.dispose();
  }

  /// Pops [raw] if it is a share code, else says why and returns false.
  bool _accept(String? raw) {
    if (_hasScanned) return true;
    if (raw != null && isValidShareCode(raw)) {
      _hasScanned = true;
      Navigator.of(context).pop(raw.trim());
      return true;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(invalidShareCodeMessage)));
    return false;
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasScanned) return;
    final values = [
      for (final b in capture.barcodes)
        if (b.rawValue != null) b.rawValue!,
    ];
    final code = values.where(isValidShareCode).firstOrNull;
    if (code != null) {
      _accept(code);
      return;
    }
    // Throttle: the camera reports the same bad code on every frame.
    final now = DateTime.now();
    if (values.isNotEmpty &&
        (_lastRejectedAt == null ||
            now.difference(_lastRejectedAt!) > const Duration(seconds: 3))) {
      _lastRejectedAt = now;
      _accept(null);
    }
  }

  Future<void> _pickPhoto() async {
    setState(() => _readingPhoto = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );
      if (image == null || !mounted) return;
      final code = await _qrScannerUtil.scanQRFromImage(File(image.path));
      if (!mounted) return;
      if (code == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No QR code found in that photo.')),
        );
        return;
      }
      _accept(code);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't read that photo.")),
        );
      }
    } finally {
      if (mounted) setState(() => _readingPhoto = false);
    }
  }

  Future<void> _toggleFlash() async {
    try {
      await controller.toggleTorch();
      setState(() => _isFlashOn = !_isFlashOn);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The flash is not available.')),
        );
      }
    }
  }

  /// The lifecycle observer does not restart a camera without permission
  /// (the permission dialog itself pauses and resumes the app), so after
  /// allowing it in Settings the user retries here.
  Widget _cameraError(BuildContext context, MobileScannerException error) {
    final theme = Theme.of(context);
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, size: 40),
              const SizedBox(height: 12),
              Text(
                denied
                    ? 'DreamBucket has no access to the camera. Allow it in '
                        'your phone settings, or use a photo or the code below.'
                    : "The camera isn't available. Use a photo or the code "
                        'below.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              if (denied) ...[
                const SizedBox(height: 12),
                TextButton(onPressed: _start, child: const Text('Try again')),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Scan a friend's code"),
        actions: [
          IconButton(
            tooltip: _isFlashOn ? 'Turn flash off' : 'Turn flash on',
            icon: Icon(_isFlashOn ? Icons.flash_on : Icons.flash_off),
            onPressed: _toggleFlash,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        // The camera stays behind the controls, which scroll when the
        // keyboard leaves little room; the camera is never rebuilt.
        child: LayoutBuilder(
          builder:
              (context, box) => Stack(
                children: [
                  Positioned.fill(
                    child: MobileScanner(
                      controller: controller,
                      onDetect: _onDetect,
                      errorBuilder: _cameraError,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: box.maxHeight),
                      child: Material(
                        color: DreamPalette.of(context).canvas,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: _controls(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
        ),
      ),
    );
  }

  Widget _controls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: _readingPhoto ? null : _pickPhoto,
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Pick from photos'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _codeController,
        textInputAction: TextInputAction.go,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Or type a share code',
          suffixIcon: IconButton(
            tooltip: 'Open',
            icon: const Icon(Icons.arrow_forward),
            onPressed: () => _accept(_codeController.text),
          ),
        ),
        onSubmitted: _accept,
      ),
    ],
  );
}
