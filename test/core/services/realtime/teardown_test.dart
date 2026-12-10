import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime/event_sender.dart';
import 'package:novyse/core/services/realtime/teardown.dart';

void main() {
  test('teardownClient with no client cancels and clears listeners', () async {
    final controller = StreamController<int>.broadcast();
    var received = 0;
    // teardownClient owns the cancel; the ignore covers the linter only.
    // ignore: cancel_subscriptions
    final sub = controller.stream.listen((_) => received++);
    final listeners = <StreamSubscription<dynamic>>[sub];

    teardownClient(null, listeners);
    controller.add(1);
    await Future<void>.delayed(Duration.zero);

    expect(listeners, isEmpty);
    expect(received, 0);
    await controller.close();
  });

  test('teardownClient disables the event sender', () async {
    var published = 0;
    eventSender.initialize((_, _) async => published++);

    teardownClient(null, <StreamSubscription<dynamic>>[]);
    eventSender.activity('chat-1', 'typing');
    await Future<void>.delayed(Duration.zero);

    expect(published, 0);
  });
}
