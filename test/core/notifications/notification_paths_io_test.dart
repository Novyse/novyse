import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/notifications/notification_paths_io.dart';
import 'package:novyse/core/storage/file/web_blob_url.dart';

void main() {
  test('notificationExecutableDir resolves to the executable parent', () {
    final dir = notificationExecutableDir();
    expect(dir, isNotNull);
    expect(dir, isNotEmpty);
    expect(dir, isNot(contains('novyse_test')));
  });

  test('web blob helpers are inert on non-web', () {
    expect(createWebBlobUrl([1, 2, 3]), isNull);
    expect(createWebBlobUrl(const [], 'text/plain'), isNull);
    revokeWebBlobUrl(null);
    revokeWebBlobUrl('blob:anything');
    openOrDownloadFileWeb('https://example.test/a.txt', 'a.txt');
  });
}
