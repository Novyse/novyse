import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/notifications/notification_bridge.dart';

/// The bridge is a named isolate port: registering a receiver in this isolate
/// and forwarding to the same name exercises the whole path without a second
/// isolate.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(NotificationBridge.unregister);

  test('forwards a message to the registered receiver', () async {
    final received = <Map<String, dynamic>>[];
    NotificationBridge.registerReceiver((message) async {
      received.add(message);
    });

    final forwarded = NotificationBridge.forwardMessage({
      'messageId': 'm1',
      'chatUUID': 'c1',
    });

    expect(forwarded, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(received, hasLength(1));
    expect(received.single['messageId'], 'm1');
    expect(received.single['chatUUID'], 'c1');
  });

  test('a second registration keeps the first receiver', () async {
    final first = <Map<String, dynamic>>[];
    final second = <Map<String, dynamic>>[];
    NotificationBridge.registerReceiver((message) async => first.add(message));
    NotificationBridge.registerReceiver((message) async => second.add(message));

    NotificationBridge.forwardMessage({'id': 1});
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(first, hasLength(1));
    expect(second, isEmpty);
  });

  test('carries the notification flag used by the notification manager', () {
    expect(NotificationBridge.viaNotificationKey, 'viaNotification');
  });

  test('unregister stops forwarding', () async {
    final received = <Map<String, dynamic>>[];
    NotificationBridge.registerReceiver(
      (message) async => received.add(message),
    );
    NotificationBridge.unregister();

    expect(NotificationBridge.forwardMessage({'id': 1}), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(received, isEmpty);
  });

  test('forwarding without a receiver reports failure', () {
    NotificationBridge.unregister();

    expect(NotificationBridge.forwardMessage({'id': 1}), isFalse);
  });
}
