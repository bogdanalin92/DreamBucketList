import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';
import 'local_image_service.dart';
import 'preferences_service.dart';

/// Stores images of shared items as Firestore documents, which is free on the
/// Spark plan and protected by Firestore rules (no third-party keys).
///
/// The Firestore item's `image` field holds a marker
/// `firestore-image:<itemId>/<version>`; the bytes live in `item_images/<itemId>`.
/// The owner's device keeps its local file path.
class CloudImageService {
  static const String _prefix = 'firestore-image:';
  static const String collection = 'item_images';

  /// Firestore documents are limited to 1 MiB; keep headroom for other fields.
  static const int maxBytes = 900 * 1024;

  static final CloudImageService _instance = CloudImageService._internal();
  factory CloudImageService() => _instance;
  CloudImageService._internal();

  final Map<String, Future<File>> _downloads = {};

  static bool isCloudImage(String? path) =>
      path != null && path.startsWith(_prefix);

  static String markerFor(String itemId, String version) =>
      '$_prefix$itemId/$version';

  static String itemIdOf(String marker) =>
      marker.substring(_prefix.length).split('/').first;

  /// Local image files have unique names, so the file name identifies the image.
  static String versionOf(String localPath) =>
      localPath.split('/').last.split('.').first;

  /// Picks the image to keep on this device when pulling [remote] from Firestore.
  /// The device's own file wins unless another device replaced the image.
  static String? mergeImage(String? local, String? remote) {
    if (!LocalImageService().isLocalPath(local)) return remote;
    final sameImage =
        isCloudImage(remote) && remote!.endsWith('/${versionOf(local!)}');
    return remote == null || sameImage ? local : remote;
  }

  /// Uploads [localPath] for [itemId] and returns its marker, or null when the
  /// user has not consented to cloud photos or the image cannot be shared.
  Future<String?> upload({
    required String itemId,
    required String userId,
    required String localPath,
  }) async {
    final prefs = await PreferencesService.getInstance();
    if (!prefs.getPhotoConsent()) return null;

    final file = File(localPath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) {
      debugPrint('Image too large to share; syncing item without it');
      return null;
    }

    await FirebaseFirestore.instance.collection(collection).doc(itemId).set({
      'userId': userId,
      'data': Blob(bytes),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return markerFor(itemId, versionOf(localPath));
  }

  /// Returns a cached file for [marker], downloading it once if needed.
  Future<File> resolve(String marker) {
    return _downloads[marker] ??= _download(marker).catchError((
      Object e,
      StackTrace st,
    ) {
      _downloads.remove(marker); // allow a retry, e.g. after going online
      Error.throwWithStackTrace(e, st);
    });
  }

  Future<File> _download(String marker) async {
    final dir = await getTemporaryDirectory();
    final name = marker.substring(_prefix.length).replaceAll('/', '_');
    final file = File('${dir.path}/cloud_images/$name.jpg');
    if (await file.exists()) return file;

    final doc =
        await FirebaseFirestore.instance
            .collection(collection)
            .doc(itemIdOf(marker))
            .get();
    final data = doc.data()?['data'];
    if (data is! Blob) throw StateError('Shared image not found');

    await file.parent.create(recursive: true);
    return file.writeAsBytes(data.bytes);
  }

  /// Copies the image behind [marker] into permanent local storage.
  Future<String> saveLocally(String marker) async =>
      LocalImageService().saveLocalImage(await resolve(marker));

  Future<void> delete(String itemId) =>
      FirebaseFirestore.instance.collection(collection).doc(itemId).delete();
}
