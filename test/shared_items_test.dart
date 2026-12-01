import 'package:flutter_test/flutter_test.dart';
import 'package:bucketlist/models/bucket_list_item.dart';
import 'package:bucketlist/services/firebase_service_impl.dart';

void main() {
  BucketListItem item(
    String id, {
    String userId = 'owner',
    bool shareable = true,
    bool isDeleted = false,
    int day = 1,
  }) => BucketListItem(
    id: id,
    userId: userId,
    item: id,
    shareable: shareable,
    isDeleted: isDeleted,
    lastModified: DateTime(2026, 1, day),
  );

  test('keeps only shared, live items of the owner, newest first', () {
    final visible = FirebaseServiceImpl.visibleSharedItems([
      item('old', day: 1),
      item('new', day: 5),
      item('private', shareable: false),
      item('deleted', isDeleted: true),
      item('other', userId: 'someone-else'),
    ], 'owner');

    expect(visible.map((i) => i.id), ['new', 'old']);
  });

  test('empty share list gives no items', () {
    expect(FirebaseServiceImpl.visibleSharedItems([], 'owner'), isEmpty);
  });
}
