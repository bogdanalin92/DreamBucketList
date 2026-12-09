import '../models/bucket_list_item.dart';
import '../utils/stable_hash.dart';

const List<String> dreamPlaceholders = [
  'assets/images/ph1.webp',
  'assets/images/ph2.webp',
  'assets/images/ph3.webp',
  'assets/images/ph4.webp',
  'assets/images/ph5.webp',
  'assets/images/ph6.webp',
];

/// The dream's photo, or a placeholder picked from its ID. The pick is for
/// display only and is never saved, so the same dream always shows the same
/// placeholder and its stored data does not change.
String dreamImageOf(BucketListItem item) {
  final image = item.image;
  if (image != null && image.isNotEmpty) return image;
  return dreamPlaceholders[stableHash(item.id) % dreamPlaceholders.length];
}
