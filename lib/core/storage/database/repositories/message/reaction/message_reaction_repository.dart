import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_field_parser.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_repository_context.dart';

/// Repository for adding and removing emoji reactions on messages.
class MessageReactionRepository {
  final MessageRepositoryContext _repo;
  MessageReactionRepository(this._repo);

  /// Adds a reaction to a message.
  Future<bool> add(
    String chatUUID,
    int subID,
    dynamic messageID,
    String emoji,
    String at,
    String userUUID,
  ) async {
    try {
      final id = MessageFieldParser.parseId(messageID);
      await _repo.db.execute(
        '''
        INSERT OR IGNORE INTO reaction_message (chatUUID, subID, messageID, userUUID, reaction, at)
        VALUES (?, ?, ?, ?, ?, ?);
        ''',
        [chatUUID, subID, id, userUUID, emoji, at],
      );
      return true;
    } catch (e) {
      AppLog.warn(LogEvents.dbError, message: 'reaction add failed', data: <String, Object?>{'op': 'add', 'table': 'reactions'}, err: e);
      return false;
    }
  }

  /// Removes a user's reaction from a message.
  Future<bool> remove(
    String chatUUID,
    int subID,
    dynamic messageID,
    String emoji,
    String userUUID,
  ) async {
    try {
      final id = MessageFieldParser.parseId(messageID);
      await _repo.db.execute(
        '''
        DELETE FROM reaction_message
        WHERE chatUUID = ? AND subID = ? AND messageID = ? AND userUUID = ? AND reaction = ?;
        ''',
        [chatUUID, subID, id, userUUID, emoji],
      );
      return true;
    } catch (e) {
      AppLog.warn(LogEvents.dbError, message: 'reaction remove failed', data: <String, Object?>{'op': 'remove', 'table': 'reactions'}, err: e);
      return false;
    }
  }
}
