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

  /// Must match the `item_images` limit in firestore.rules.
  static const int maxBytes = 716800;

  static final CloudImageService _instance = CloudImageService._internal();
  factory CloudImageService() => _instance;
  CloudImageService._internal() : _firestore = null;

  /// Uses [firestore] instead of the default instance (tests, injected services).
  CloudImageService.using(FirebaseFirestore firestore) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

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

  DocumentReference<Map<String, dynamic>> imageRef(String itemId) =>
      _db.collection(collection).doc(itemId);

  /// Photos upload only with the backup consent. The legacy consent was given
  /// when private photos always stayed on the device, so it covers shared
  /// items only.
  static bool mayUpload(PreferencesService prefs, {required bool shareable}) =>
      prefs.getPhotoBackupConsent() || (prefs.getPhotoConsent() && shareable);

  /// Uploads [localPath] for [itemId] and returns its marker, or null when the
  /// photo must not (or cannot) be in the cloud: no consent, missing file or
  /// over [maxBytes]. An unchanged photo is not uploaded again.
  Future<String?> upload({
    required String itemId,
    required String userId,
    required String localPath,
    required bool shareable,
  }) async {
    final prefs = await PreferencesService.getInstance();
    if (!mayUpload(prefs, shareable: shareable)) return null;

    final version = versionOf(localPath);
    if (prefs.getUploadedImageVersion(itemId) == version) {
      return markerFor(itemId, version);
    }

    final file = File(localPath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) {
      debugPrint('Image too large to back up; syncing item without it');
      return null;
    }

    await imageRef(itemId).set({
      'userId': userId,
      'data': Blob(bytes),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await prefs.setUploadedImageVersion(itemId, version);
    return markerFor(itemId, version);
  }

  /// This device uploaded a photo for [itemId] that may still be in the cloud.
  Future<bool> hasUploaded(String itemId) async =>
      (await PreferencesService.getInstance()).getUploadedImageVersion(
        itemId,
      ) !=
      null;

  /// Call after the image document was deleted, so a later upload is not skipped.
  Future<void> forgetUploaded(String itemId) async =>
      (await PreferencesService.getInstance()).setUploadedImageVersion(
        itemId,
        null,
      );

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

  Future<Directory> _cacheDir() async =>
      Directory('${(await getTemporaryDirectory()).path}/cloud_images');

  /// Deletes every cached cloud photo.
  Future<void> clearCache() async {
    _downloads.clear();
    final dir = await _cacheDir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<File> _download(String marker) async {
    final name = marker.substring(_prefix.length).replaceAll('/', '_');
    final file = File('${(await _cacheDir()).path}/$name.jpg');
    if (await file.exists()) return file;

    final doc = await imageRef(itemIdOf(marker)).get();
    final data = doc.data()?['data'];
    if (data is! Blob) throw StateError('Shared image not found');

    await file.parent.create(recursive: true);
    return file.writeAsBytes(data.bytes);
  }

  /// Copies the image behind [marker] into permanent local storage.
  Future<String> saveLocally(String marker) async =>
      LocalImageService().saveLocalImage(await resolve(marker));
}
