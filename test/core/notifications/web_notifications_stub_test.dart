import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/notifications/web_notifications_stub.dart';

void main() {
  test('non-web builds never report browser notifications', () {
    expect(webNotificationsSupported, isFalse);
  });
}
