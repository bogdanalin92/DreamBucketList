import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

/// Service to handle local image storage and retrieval
class LocalImageService {
  static final LocalImageService _instance = LocalImageService._internal();

  factory LocalImageService() {
    return _instance;
  }

  LocalImageService._internal();

  Future<String> _imagesPath() async =>
      '${(await getApplicationDocumentsDirectory()).path}/bucket_list_images';

  /// Saves an image file to local storage and returns the local path
  Future<String> saveLocalImage(File imageFile) async {
    if (kIsWeb) {
      throw UnsupportedError('Local image saving not supported on web');
    }

    try {
      final String imagesDir = await _imagesPath();

      // Create the directory if it doesn't exist
      final directory = Directory(imagesDir);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }

      // Generate a unique filename
      final String fileName = '${const Uuid().v4()}.jpg';
      final String localPath = '$imagesDir/$fileName';

      // Copy the file to our app's documents directory
      final File localFile = await imageFile.copy(localPath);

      return localFile.path;
    } catch (e) {
      throw Exception('Failed to save local image: $e');
    }
  }

  /// Checks if the path is a local file path
  bool isLocalPath(String? path) {
    if (path == null || path.isEmpty) return false;
    return path.startsWith('/') && !path.startsWith('http');
  }

  /// Deletes a local image file
  Future<void> deleteLocalImage(String localPath) async {
    if (!isLocalPath(localPath)) return;

    try {
      final file = File(localPath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error deleting local image: ${e.runtimeType}');
    }
  }

  /// Deletes every stored photo (the user chose to wipe this device).
  Future<void> deleteAllLocalImages() async {
    if (kIsWeb) return;
    final dir = Directory(await _imagesPath());
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
