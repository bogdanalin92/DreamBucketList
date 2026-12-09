import 'package:flutter/foundation.dart';

class BucketListItem {
  final String userId;
  final String id;
  final String item;
  final double? price;
  final String? image;
  final String? details;
  final bool complete;
  final bool shareable;
  final bool isDeleted;
  final DateTime? lastModified;
  final bool isSyncedWithFirebase;
  final List<String> tags; // New field for storing tags
  // When the dream was reached; null for open dreams and legacy reached ones.
  final DateTime? completedAt;
  // What [price] counts: a unit code ('EUR'), 'items' or 'days'.
  // null means money in the user's default unit (dreams before units).
  final String? unit;
  // Local-only flags: never written to Firestore.
  final bool localOnly;
  final bool hasRemoteCopy;
  final bool removeFromBackup;

  BucketListItem({
    required this.userId,
    required this.id,
    required this.item,
    this.price,
    this.image,
    this.details,
    this.complete = false,
    this.shareable = false,
    this.isDeleted = false,
    this.lastModified,
    this.isSyncedWithFirebase = false,
    this.tags = const [], // Default to empty list
    this.completedAt,
    this.unit,
    this.localOnly = false,
    this.hasRemoteCopy = false,
    this.removeFromBackup = false,
  }) {
    if (userId.isEmpty) {
      throw ArgumentError('userId cannot be empty');
    }
  }

  BucketListItem copyWith({
    String? userId,
    String? id,
    String? item,
    double? price,
    String? image,
    String? details,
    bool? complete,
    bool? shareable,
    bool? isDeleted,
    DateTime? lastModified,
    bool? isSyncedWithFirebase,
    List<String>? tags,
    bool? localOnly,
    bool? hasRemoteCopy,
    bool? removeFromBackup,
    bool clearImage = false,
    bool clearPrice = false,
    bool clearDetails = false,
    DateTime? completedAt,
    String? unit,
    bool clearCompletedAt = false,
    bool clearUnit = false,
  }) {
    return BucketListItem(
      userId: userId ?? this.userId,
      id: id ?? this.id,
      item: item ?? this.item,
      price: clearPrice ? null : (price ?? this.price),
      image: clearImage ? null : (image ?? this.image),
      details: clearDetails ? null : (details ?? this.details),
      complete: complete ?? this.complete,
      shareable: shareable ?? this.shareable,
      isDeleted: isDeleted ?? this.isDeleted,
      lastModified: lastModified ?? this.lastModified,
      isSyncedWithFirebase: isSyncedWithFirebase ?? this.isSyncedWithFirebase,
      tags: tags ?? this.tags,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      unit: clearUnit ? null : (unit ?? this.unit),
      localOnly: localOnly ?? this.localOnly,
      hasRemoteCopy: hasRemoteCopy ?? this.hasRemoteCopy,
      removeFromBackup: removeFromBackup ?? this.removeFromBackup,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'id': id,
      'item': item,
      'price': price,
      'image': image,
      'details': details,
      'complete': complete,
      'shareable': shareable,
      'isDeleted': isDeleted,
      'lastModified': lastModified?.toIso8601String(),
      'isSyncedWithFirebase': isSyncedWithFirebase,
      'tags': tags, // Add tags to JSON output
      'completedAt': completedAt?.toIso8601String(),
      'unit': unit,
      'localOnly': localOnly,
      'hasRemoteCopy': hasRemoteCopy,
      'removeFromBackup': removeFromBackup,
    };
  }

  factory BucketListItem.fromJson(Map<String, dynamic> json) {
    // Items without an owner are device-only legacy data.
    final userId = json['userId'] as String? ?? '';
    final legacy = userId.isEmpty;

    return BucketListItem(
      userId: legacy ? 'legacy-local' : userId,
      id: json['id'] as String,
      item: json['item'] as String,
      price: json['price'] as double?,
      image: json['image'] as String?,
      details: json['details'] as String?,
      complete: json['complete'] as bool? ?? false,
      shareable: json['shareable'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
      lastModified:
          json['lastModified'] != null
              ? DateTime.parse(json['lastModified'] as String)
              : null,
      isSyncedWithFirebase: json['isSyncedWithFirebase'] as bool? ?? false,
      tags: json['tags'] != null ? List<String>.from(json['tags']) : const [],
      completedAt:
          json['completedAt'] != null
              ? DateTime.parse(json['completedAt'] as String)
              : null,
      unit: json['unit'] as String?,
      localOnly: legacy || (json['localOnly'] as bool? ?? false),
      hasRemoteCopy: json['hasRemoteCopy'] as bool? ?? false,
      removeFromBackup: json['removeFromBackup'] as bool? ?? false,
    );
  }

  /// True when nothing the user sees or sync tracks differs from [other].
  bool hasSameContent(BucketListItem other) =>
      id == other.id &&
      item == other.item &&
      price == other.price &&
      complete == other.complete &&
      details == other.details &&
      shareable == other.shareable &&
      localOnly == other.localOnly &&
      isSyncedWithFirebase == other.isSyncedWithFirebase &&
      image == other.image &&
      unit == other.unit &&
      // Same instant, whether stored as UTC or local time.
      (completedAt == null
          ? other.completedAt == null
          : other.completedAt != null &&
              completedAt!.isAtSameMomentAs(other.completedAt!)) &&
      listEquals(tags, other.tags);

  /// Sets [complete] and stamps or clears [completedAt] when it changes.
  /// Use this for user actions only; sync copies both fields as they are.
  BucketListItem withCompletion(bool complete, {DateTime? now}) {
    if (complete == this.complete) return this;
    return complete
        ? copyWith(complete: true, completedAt: now ?? DateTime.now().toUtc())
        : copyWith(complete: false, clearCompletedAt: true);
  }
}
