import 'package:flutter_test/flutter_test.dart';
import 'package:bucketlist/services/cloud_image_service.dart';

void main() {
  const local = '/data/app/bucket_list_images/abc-123.jpg';

  group('CloudImageService markers', () {
    test('builds and parses markers', () {
      final marker = CloudImageService.markerFor('item1', 'abc-123');
      expect(CloudImageService.isCloudImage(marker), isTrue);
      expect(CloudImageService.itemIdOf(marker), 'item1');
      expect(CloudImageService.versionOf(local), 'abc-123');
    });

    test('other paths are not cloud images', () {
      expect(CloudImageService.isCloudImage(null), isFalse);
      expect(CloudImageService.isCloudImage(local), isFalse);
      expect(
        CloudImageService.isCloudImage('https://i.imgur.com/x.jpg'),
        isFalse,
      );
    });
  });

  group('CloudImageService.mergeImage', () {
    test('keeps the device file when the cloud copy is the same image', () {
      final remote = CloudImageService.markerFor('item1', 'abc-123');
      expect(CloudImageService.mergeImage(local, remote), local);
    });

    test('keeps the device file when the cloud has no image', () {
      expect(CloudImageService.mergeImage(local, null), local);
    });

    test('takes the cloud image when another device replaced it', () {
      final remote = CloudImageService.markerFor('item1', 'other-456');
      expect(CloudImageService.mergeImage(local, remote), remote);
    });

    test('takes the remote value when the device has no local file', () {
      final remote = CloudImageService.markerFor('item1', 'abc-123');
      expect(CloudImageService.mergeImage(null, remote), remote);
      expect(CloudImageService.mergeImage(null, null), isNull);
    });

    test('a short non-marker remote does not throw', () {
      expect(CloudImageService.mergeImage(local, 'x'), 'x');
    });
  });
}
