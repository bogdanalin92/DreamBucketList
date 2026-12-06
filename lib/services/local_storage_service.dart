import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/bucket_list_item.dart';
import 'interfaces/local_storage_service_interface.dart';

/// Implementation of local storage operations using SharedPreferences
///
/// This class handles persisting bucket list items to device storage using
/// SharedPreferences. It provides a consistent interface for local storage
/// operations and includes proper error handling and logging.
class LocalStorageService implements LocalStorageServiceInterface {
  static const String _bucketListKey = 'bucket_list_items';
  static const String _schemaVersionKey = 'storage_schema_version';
  static const int _currentSchemaVersion = 2;
  final SharedPreferences? _prefs;
  late final StreamController<List<BucketListItem>> _itemsController;
  bool _isInitialized = false;
  bool _isDisposed = false;
  List<BucketListItem>? _cachedItems;
  Future<void> _queue = Future<void>.value();

  /// Runs [op] after all earlier writes finish. The caller sees [op]'s error;
  /// the chain itself swallows it so one failure never blocks later writes.
  Future<T> _enqueue<T>(Future<T> Function() op) {
    final result = _queue.then((_) => op());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Create a new LocalStorageService with an optional SharedPreferences instance
  LocalStorageService([this._prefs]) {
    _itemsController = StreamController<List<BucketListItem>>.broadcast();
  }

  @override
  Future<void> initialize() async {
    if (_isInitialized || _isDisposed) return;

    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }

      _isInitialized = true;
      await _updateStream();
    } catch (e) {
      debugPrint('Error initializing LocalStorageService: ${e.runtimeType}');
      rethrow;
    }
  }

  Future<void> _updateStream() async {
    if (_isDisposed) return;

    try {
      final items = await getBucketListItems();
      if (!_isDisposed && !_itemsController.isClosed) {
        _cachedItems = items;
        _itemsController.add(items);
      }
    } catch (e) {
      debugPrint('Error updating stream: ${e.runtimeType}');
      if (!_isDisposed && !_itemsController.isClosed) {
        _itemsController.addError(e);
      }
    }
  }

  @override
  Future<List<BucketListItem>> getBucketListItems() async =>
      (await _readRaw()).where((item) => !item.isDeleted).toList();

  @override
  Future<List<BucketListItem>> getAllItemsIncludingDeleted() => _readRaw();

  /// Reads every stored item, tombstones included. All read-modify-write
  /// paths use this so they never erase a tombstone.
  Future<List<BucketListItem>> _readRaw() async {
    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }

      final String? itemsJson = _prefs.getString(_bucketListKey);
      if (itemsJson == null || itemsJson.isEmpty) {
        return [];
      }

      final List<dynamic> decodedItems = jsonDecode(itemsJson);
      return decodedItems
          .map((item) => BucketListItem.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('Error getting bucket list items: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<void> saveBucketListItems(List<BucketListItem> items) =>
      _enqueue(() => _writeAll(items));

  Future<void> _writeAll(List<BucketListItem> items) async {
    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }

      final encodedItems = items.map((item) => item.toJson()).toList();
      await _prefs.setString(_bucketListKey, jsonEncode(encodedItems));
      await _updateStream(); // Added explicit stream update
    } catch (e) {
      debugPrint('Error saving bucket list items: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<BucketListItem?> getBucketListItem(String id) async {
    try {
      final items = await getBucketListItems();
      return items.firstWhere((item) => item.id == id);
    } catch (e) {
      return null;
    }
  }

  @override
  Future<void> addBucketListItem(BucketListItem item) =>
      _enqueue(() => _add(item));

  Future<void> _add(BucketListItem item) async {
    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }

      final items = await _readRaw();
      if (items.any((existingItem) => existingItem.id == item.id)) {
        throw Exception('Item with ID ${item.id} already exists');
      }

      items.add(item);
      await _writeAll(items);
    } catch (e) {
      debugPrint('Error adding bucket list item: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<void> updateBucketListItem(BucketListItem updatedItem) =>
      _enqueue(() => _update(updatedItem));

  Future<void> _update(BucketListItem updatedItem) async {
    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }

      final items = await _readRaw();
      final index = items.indexWhere((item) => item.id == updatedItem.id);
      if (index == -1) {
        throw Exception('Item with ID ${updatedItem.id} not found');
      }

      items[index] = updatedItem;
      await _writeAll(items);
    } catch (e) {
      debugPrint('Error updating bucket list item: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<void> deleteBucketListItem(String id) => _enqueue(() => _delete(id));

  Future<void> _delete(String id) async {
    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }

      final items = await _readRaw();
      items.removeWhere((item) => item.id == id);
      //      await saveBucketListItems(items);
      await _prefs.setString(
        _bucketListKey,
        jsonEncode(items.map((i) => i.toJson()).toList()),
      );
      await _updateStream();
    } catch (e) {
      debugPrint('Error deleting bucket list item: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<void> clearBucketList() => _enqueue(_clear);

  Future<void> _clear() async {
    try {
      if (_prefs == null) {
        throw Exception('SharedPreferences not initialized');
      }
      await _prefs.remove(_bucketListKey);
      if (!_isDisposed && !_itemsController.isClosed) {
        _cachedItems = [];
        _itemsController.add([]);
      }
    } catch (e) {
      debugPrint('Error clearing bucket list: ${e.runtimeType}');
      rethrow;
    }
  }

  @override
  Future<void> detachAllItems() => _enqueue(
    () async => _writeAll([
      for (final item in await _readRaw())
        item.copyWith(
          userId: 'local',
          localOnly: true,
          shareable: false,
          isSyncedWithFirebase: false,
          hasRemoteCopy: false,
          removeFromBackup: false,
        ),
    ]),
  );

  @override
  Future<void> removeAccountItems() => _enqueue(
    () async => _writeAll([
      for (final item in await _readRaw())
        if (item.localOnly) item,
    ]),
  );

  @override
  Future<BucketListItem?> modifyItem(
    String id,
    BucketListItem? Function(BucketListItem current) change,
  ) => _enqueue(() async {
    final items = await _readRaw();
    final index = items.indexWhere((item) => item.id == id);
    if (index == -1) return null;
    final next = change(items[index]);
    if (identical(next, items[index])) return next;
    if (next == null) {
      items.removeAt(index);
    } else {
      items[index] = next;
    }
    await _writeAll(items);
    return next;
  });

  @override
  Future<bool> migrateIfNeeded({
    required String? currentUid,
    required bool currentIsAnonymous,
  }) => _enqueue(() async {
    if (_prefs == null) {
      throw Exception('SharedPreferences not initialized');
    }
    if ((_prefs.getInt(_schemaVersionKey) ?? 1) >= _currentSchemaVersion) {
      return false;
    }
    final noAccount = currentIsAnonymous || currentUid == null;
    await _writeAll([
      for (final item in await _readRaw())
        if (noAccount || item.userId != currentUid || item.localOnly)
          // Unshared: a later Back up must not publish it silently.
          item.copyWith(localOnly: true, userId: 'local', shareable: false)
        else
          // 1.0.1+13 may have uploaded it even if its last sync failed.
          item.copyWith(localOnly: false, hasRemoteCopy: true),
    ]);
    await _prefs.setInt(_schemaVersionKey, _currentSchemaVersion);
    return true;
  });

  /// Replays the cached list to every new listener, then follows changes.
  @override
  Stream<List<BucketListItem>> getBucketListStream() => Stream.multi((c) {
    final cached = _cachedItems;
    if (cached != null) {
      c.add(cached);
    } else {
      _updateStream();
    }
    final sub = _itemsController.stream.listen(c.add, onError: c.addError);
    c.onCancel = sub.cancel;
  });

  @override
  Future<List<BucketListItem>> getAllBucketListItems() async {
    return getBucketListItems();
  }

  /// Dispose of resources used by this service
  void dispose() {
    _isDisposed = true;
    _itemsController.close();
  }

  /// Factory method to create a new instance with initialized SharedPreferences
  static Future<LocalStorageService> create() async {
    final prefs = await SharedPreferences.getInstance();
    final service = LocalStorageService(prefs);
    await service.initialize();
    return service;
  }
}
