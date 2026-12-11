import 'dart:async' show unawaited;

import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';

/// Resolves the publication target for a chat channel. Provided by the
/// connection manager, which owns the `chat:<uuid>` subscriptions.
typedef ChatPublisher = Future<void> Function(
  String chatUUID,
  Map<String, dynamic> data,
);

/// Handles sending events from the app to the realtime server.
/// Equivalent to `eventSender` in the TypeScript codebase.
class EventSender {
  EventSender._();
  static final EventSender instance = EventSender._();

  ChatPublisher? _publisher;

  void initialize(ChatPublisher publisher) {
    _publisher = publisher;
  }

  void reset() {
    _publisher = null;
  }

  /// Send a typing/recording activity indicator by publishing on the
  /// `chat:<chatUUID>` channel. The server validates the chat, rewrites
  /// `userUUID` with the authenticated identity and rate limits per
  /// connection (error 111 `too many requests` on excess).
  void activity(String chatUUID, String action) {
    final publisher = _publisher;
    if (publisher == null) {
      AppLog.debug(
        LogEvents.realtimePublish,
        message: 'activity skipped: not initialized',
        data: <String, Object?>{'chatRef': chatUUID, 'action': action},
      );
      return;
    }
    final watch = Stopwatch()..start();
    unawaited(
      // Fall through on publish errors: activity indicators are best effort.
      publisher(chatUUID, {'chatUUID': chatUUID, 'action': action})
          .then((_) {
            AppLog.debug(
              LogEvents.realtimePublish,
              message: 'activity published',
              data: <String, Object?>{
                'event': 'activity',
                'chatRef': chatUUID,
                'action': action,
                'durationMs': watch.elapsedMilliseconds,
              },
            );
          })
          .catchError((Object error) {
            AppLog.warn(
              LogEvents.realtimePublish,
              message: 'activity publish failed',
              data: <String, Object?>{'chatRef': chatUUID, 'action': action},
              err: error,
            );
          }),
    );
  }
}

final eventSender = EventSender.instance;
