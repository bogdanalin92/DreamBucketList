import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/cloud_image_service.dart';
import '../services/local_image_service.dart';

class ImagePickerHelper {
  /// Checks and requests permission to access camera
  static Future<bool> _requestCameraPermission(BuildContext context) async {
    var status = await Permission.camera.status;

    if (status.isGranted) {
      return true;
    }

    if (status.isDenied) {
      status = await Permission.camera.request();
      if (status.isGranted) {
        return true;
      }
    }

    if (status.isPermanentlyDenied) {
      if (context.mounted) {
        final shouldOpenSettings = await _showPermissionDialog(
          context,
          'Camera Access Required',
          'This app needs access to your camera to take photos. Please enable it in app settings.',
        );

        if (shouldOpenSettings) {
          await openAppSettings();
          return await Permission.camera.status.isGranted;
        }
      }
    }

    return false;
  }

  /// Shows permission dialog with options to open settings or cancel
  static Future<bool> _showPermissionDialog(
    BuildContext context,
    String title,
    String message,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Open Settings'),
              ),
            ],
          ),
    );

    return result ?? false;
  }

  /// Shows a dialog to choose between camera and gallery
  static Future<ImageSource?> _showImageSourceDialog(
    BuildContext context,
  ) async {
    return await showDialog<ImageSource>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Choose Image Source'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.photo_library),
                  title: const Text('Gallery'),
                  onTap: () => Navigator.of(context).pop(ImageSource.gallery),
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt),
                  title: const Text('Camera'),
                  onTap: () => Navigator.of(context).pop(ImageSource.camera),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Picks an image from gallery or camera and stores it on the device.
  /// Images of shareable items are uploaded later during sync (see
  /// CloudImageService). Returns the local path of the image.
  ///
  /// With [warnIfTooLarge] (a backed-up dream), tells the user when the photo
  /// is over the cloud limit and will stay on this device.
  static Future<String?> pickImage(
    BuildContext context, {
    bool warnIfTooLarge = false,
  }) async {
    try {
      // Show dialog to choose image source
      final imageSource = await _showImageSourceDialog(context);
      if (imageSource == null) {
        return null; // User canceled the dialog
      }

      // The gallery uses the Android Photo Picker, which needs no permission.
      if (imageSource == ImageSource.camera &&
          !await _requestCameraPermission(context)) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Permission to access camera was denied'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return null;
      }

      // Select image from gallery or camera
      final ImagePicker picker = ImagePicker();
      final XFile? pickedFile = await picker.pickImage(
        source: imageSource,
        // Small enough to fit a Firestore document when the item is shared
        imageQuality: 70,
        maxWidth: 1024,
        maxHeight: 1024,
      );

      if (pickedFile == null) {
        // User canceled the picker
        return null;
      }

      // Show loading dialog
      if (context.mounted) {
        _showLoadingDialog(context);
      }

      try {
        // Create a File object from the XFile and verify it exists
        final File imageFile = File(pickedFile.path);
        if (!await imageFile.exists()) {
          throw Exception('Selected image file does not exist');
        }

        // Verify the file size
        final fileSize = await imageFile.length();
        if (fileSize == 0) {
          throw Exception('Selected image file is empty');
        }

        final String result = await LocalImageService().saveLocalImage(
          imageFile,
        );

        // Dismiss the loading dialog
        if (context.mounted) {
          Navigator.of(context).pop();
          if (warnIfTooLarge && fileSize > CloudImageService.maxBytes) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Photo is too large to back up; it stays on this device.',
                ),
              ),
            );
          }
        }

        return result;
      } catch (e) {
        // Dismiss the loading dialog if it's showing
        if (context.mounted) {
          if (Navigator.canPop(context)) {
            Navigator.of(context).pop();
          }

          // Show error
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error processing image: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return null;
      }
    } catch (e) {
      // Dismiss the loading dialog if it's showing
      if (context.mounted) {
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }

        // Show error
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error processing image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return null;
    }
  }

  /// Shows a loading dialog while the image is being processed
  static void _showLoadingDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: Colors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                CircularProgressIndicator(),
                SizedBox(height: 20),
                Text('Processing image...'),
              ],
            ),
          ),
        );
      },
    );
  }
}
