import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../utils/share_code.dart';

class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({super.key});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen> {
  // One controller for the screen's lifetime. MobileScanner (useAppLifecycleState
  // defaults to true) already stops/starts it on inactive/resumed.
  final MobileScannerController controller = MobileScannerController();
  bool _hasScanned = false;
  DateTime? _lastRejectedAt;
  bool _isFlashOn = false;
  bool _isFrontCamera = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasScanned) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      if (isValidShareCode(raw)) {
        _hasScanned = true;
        Navigator.of(context).pop(raw.trim());
        return;
      }
    }
    // Throttle: the camera reports the same bad code on every frame.
    final now = DateTime.now();
    if (capture.barcodes.any((b) => b.rawValue != null) &&
        (_lastRejectedAt == null ||
            now.difference(_lastRejectedAt!) > const Duration(seconds: 3))) {
      _lastRejectedAt = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(invalidShareCodeMessage)));
    }
  }

  Future<void> _toggleFlash() async {
    try {
      await controller.toggleTorch();
      setState(() {
        _isFlashOn = !_isFlashOn;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Unable to control flash. Please check camera permissions.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _switchCamera() async {
    try {
      await controller.switchCamera();
      setState(() {
        _isFrontCamera = !_isFrontCamera;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to switch camera.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan QR Code'),
        actions: [
          IconButton(
            icon: Icon(_isFlashOn ? Icons.flash_on : Icons.flash_off),
            onPressed: _toggleFlash,
          ),
          IconButton(
            icon: Icon(_isFrontCamera ? Icons.camera_front : Icons.camera_rear),
            onPressed: _switchCamera,
          ),
        ],
      ),
      body: MobileScanner(controller: controller, onDetect: _onDetect),
    );
  }
}
