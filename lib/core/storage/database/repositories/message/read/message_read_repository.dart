import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_field_parser.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_repository_context.dart';

/// Stores the read-receipt watermarks.
class MessageReadRepository {
  final MessageRepositoryContext _repo;
  MessageReadRepository(this._repo);

  Future<bool> add(
    String chatUUID,
    int subID,
    dynamic messageID,
    String userUUID,
    String readAt,
  ) async {
    try {
      final id = MessageFieldParser.parseId(messageID);
      await _repo.db.execute(
        '''
        INSERT OR IGNORE INTO message_read (chatUUID, subID, messageID, userUUID, readAt)
        VALUES (?, ?, ?, ?, ?);
        ''',
        [chatUUID, subID, id, userUUID, readAt],
      );
      return true;
    } catch (e) {
      AppLog.warn(
        LogEvents.dbError,
        message: 'read tracking add failed',
        data: <String, Object?>{'op': 'add', 'table': 'reads'},
        err: e,
      );
      return false;
    }
  }

  /// Loads watermark, first unread id and unread count in one round trip.
  /// Throws when the read fails, so callers can tell an error from an empty
  /// read position.
  Future<({int firstUnreadId, int watermark, int unreadCount})> getReadPosition(
    String chatUUID,
    int subID,
    String localUserUUID,
  ) async {
    try {
      final rows = await _repo.db.rawQuery(
        '''
        WITH wm(value) AS (
          SELECT COALESCE(MAX(messageID), 0) FROM message_read
          WHERE chatUUID = ? AND subID = ? AND userUUID = ?
        ),
        unread AS (
          SELECT m.id FROM message m, wm
          WHERE m.chatUUID = ? AND m.subID = ? AND m.senderUUID != ?
            AND m.id > wm.value
        )
        SELECT
          (SELECT value FROM wm) AS watermark,
          COALESCE((SELECT MIN(id) FROM unread), 0) AS firstUnreadId,
          (SELECT COUNT(id) FROM unread) AS unreadCount;
        ''',
        [chatUUID, subID, localUserUUID, chatUUID, subID, localUserUUID],
      );
      final row = rows.first;
      return (
        watermark: (row['watermark'] as num?)?.toInt() ?? 0,
        firstUnreadId: (row['firstUnreadId'] as num?)?.toInt() ?? 0,
        unreadCount: (row['unreadCount'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      AppLog.warn(
        LogEvents.dbError,
        message: 'read position read failed',
        data: <String, Object?>{'op': 'read', 'table': 'reads'},
        err: e,
      );
      rethrow;
    }
  }
}
