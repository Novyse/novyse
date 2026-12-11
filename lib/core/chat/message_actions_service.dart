import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/services/api_gateway.dart';

class MessageActionsService {
  const MessageActionsService(this._gateway);

  final Gateway _gateway;

  /// Deletes one message. Returns true when the local copy was removed.
  Future<bool> delete({
    required String chatUUID,
    required int subID,
    required String messageID,
  }) async {
    try {
      final res = await _gateway.message.delete(chatUUID, subID, messageID);
      if (!res.success) {
        AppLog.warn(LogEvents.chatError, message: 'delete rejected', data: <String, Object?>{'messageID': messageID});
        return false;
      }
      await GlobalEventEmitter.instance.message.update(
        chatUUID,
        subID,
        messageID,
        'delete',
        res.chatEventID,
        {},
      );
      return true;
    } catch (e) {
      AppLog.error(LogEvents.chatError, message: 'delete failed', data: <String, Object?>{'messageID': messageID}, err: e);
      return false;
    }
  }
}

/// Riverpod provider for [MessageActionsService].
final messageActionsServiceProvider = Provider<MessageActionsService>(
  (ref) => MessageActionsService(apiGateway),
);
