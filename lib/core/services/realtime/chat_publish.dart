import 'dart:convert';

import 'package:centrifuge/centrifuge.dart' as centrifuge;
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';

/// Publishes an app-to-server event on the `chat:<chatUUID>` channel of the
/// chats the server subscribed the [client] to.
///
/// The client-level publish goes over the connection; the server validates
/// the chat, rewrites `userUUID` with the authenticated identity and rate
/// limits per connection. A not-connected [client], an unsubscribe in
/// between or a server rejection land in the log: publishing a chat event
/// is best effort (the next attempt re-applies the state).
Future<void> publishOnChat(
  centrifuge.Client? client,
  String chatUUID,
  Map<String, dynamic> data,
) async {
  if (client == null) {
    AppLog.warn(
      LogEvents.realtimePublish,
      message: 'publish skipped: not connected',
      data: <String, Object?>{'chatRef': chatUUID},
    );
    return;
  }
  try {
    await client.publish('chat:$chatUUID', utf8.encode(jsonEncode(data)));
  } catch (error) {
    AppLog.error(
      LogEvents.realtimePublish,
      message: 'publish failed',
      data: <String, Object?>{'chatRef': chatUUID},
      err: error,
    );
  }
}
