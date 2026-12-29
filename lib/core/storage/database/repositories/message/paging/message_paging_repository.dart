import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_field_parser.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_repository_context.dart';

/// Paginated message reads ordered by `(created_at, id)` with `limit + 1`
/// edge detection.
class MessagePagingRepository {
  final MessageRepositoryContext _repo;
  MessagePagingRepository(this._repo);

  static const _selectColumns = '''
    SELECT m.*, u.name as sender_name, u.profilePictureUUID as profile_picture_uuid
    FROM message m
    LEFT JOIN user u ON m.senderUUID = u.uuid
  ''';

  // Normalize ISO strings and epoch values with julianday().
  static const _createdAtJd = '''CASE
    WHEN typeof(m.created_at) IN ('integer', 'real') AND m.created_at > 1000000000000
      THEN julianday(m.created_at / 1000.0, 'unixepoch')
    WHEN typeof(m.created_at) IN ('integer', 'real')
      THEN julianday(m.created_at, 'unixepoch')
    ELSE julianday(m.created_at)
  END''';

  /// Most recent page of the conversation, oldest-first.
  Future<MessagePage> latest(
    String chatUUID,
    int subID, {
    int limit = 50,
  }) async {
    try {
      final rows = await _repo.db.rawQuery(
        '''
        $_selectColumns
        WHERE m.chatUUID = ? AND m.subID = ?
        ORDER BY $_createdAtJd DESC, m.id DESC
        LIMIT ?;
        ''',
        [chatUUID, subID, limit + 1],
      );
      final hasOlder = rows.length > limit;
      final pageRows = rows.take(limit).toList();
      final chronological = pageRows.reversed.toList();
      final messages = await _enrich(chronological);
      return MessagePage(
        messages: messages,
        olderCursor: chronological.isEmpty
            ? null
            : _cursorOf(chronological.first),
        newerCursor: chronological.isEmpty
            ? null
            : _cursorOf(chronological.last),
        hasOlder: hasOlder,
        hasNewer: false,
      );
    } catch (e) {
      _logFailure('load latest failed', chatUUID, subID, e);
      rethrow;
    }
  }

  /// Page of messages older than [before], oldest-first.
  Future<MessagePage> before(
    String chatUUID,
    int subID, {
    required MessageCursor before,
    int limit = 50,
  }) async {
    try {
      final rows = await _repo.db.rawQuery(
        '''
        $_selectColumns
        WHERE m.chatUUID = ? AND m.subID = ?
          AND ($_createdAtJd < julianday(?)
            OR ($_createdAtJd = julianday(?) AND m.id < ?))
        ORDER BY $_createdAtJd DESC, m.id DESC
        LIMIT ?;
        ''',
        [
          chatUUID,
          subID,
          before.createdAt,
          before.createdAt,
          before.id,
          limit + 1,
        ],
      );
      final hasOlder = rows.length > limit;
      final pageRows = rows.take(limit).toList();
      final chronological = pageRows.reversed.toList();
      final messages = await _enrich(chronological);
      return MessagePage(
        messages: messages,
        olderCursor: chronological.isEmpty
            ? null
            : _cursorOf(chronological.first),
        newerCursor: chronological.isEmpty
            ? null
            : _cursorOf(chronological.last),
        hasOlder: hasOlder,
        hasNewer: true,
      );
    } catch (e) {
      _logFailure('load older failed', chatUUID, subID, e);
      rethrow;
    }
  }

  /// Page of messages newer than [after], oldest-first.
  Future<MessagePage> after(
    String chatUUID,
    int subID, {
    required MessageCursor after,
    int limit = 50,
  }) async {
    try {
      final rows = await _repo.db.rawQuery(
        '''
        $_selectColumns
        WHERE m.chatUUID = ? AND m.subID = ?
          AND ($_createdAtJd > julianday(?)
            OR ($_createdAtJd = julianday(?) AND m.id > ?))
        ORDER BY $_createdAtJd ASC, m.id ASC
        LIMIT ?;
        ''',
        [
          chatUUID,
          subID,
          after.createdAt,
          after.createdAt,
          after.id,
          limit + 1,
        ],
      );
      final hasNewer = rows.length > limit;
      final pageRows = rows.take(limit).toList();
      final messages = await _enrich(pageRows);
      return MessagePage(
        messages: messages,
        olderCursor: pageRows.isEmpty ? null : _cursorOf(pageRows.first),
        newerCursor: pageRows.isEmpty ? null : _cursorOf(pageRows.last),
        hasOlder: true,
        hasNewer: hasNewer,
      );
    } catch (e) {
      _logFailure('load newer failed', chatUUID, subID, e);
      rethrow;
    }
  }

  /// Contiguous window around [messageId]: up to [before] messages before it
  /// and up to [after] messages after it, with the anchor included.
  Future<MessagePage> around(
    String chatUUID,
    int subID, {
    required dynamic messageId,
    int before = 20,
    int after = 4,
  }) async {
    try {
      final id = MessageFieldParser.parseId(messageId);
      final anchorRows = await _repo.db.rawQuery(
        '''
        SELECT m.id, m.created_at
        FROM message m
        WHERE m.chatUUID = ? AND m.subID = ? AND m.id = ?
        LIMIT 1;
        ''',
        [chatUUID, subID, id],
      );
      if (anchorRows.isEmpty) return MessagePage.empty;

      final anchor = _cursorOf(anchorRows.first);
      final olderLimit = before + 1; // anchor + up to before older messages
      final olderRows = await _repo.db.rawQuery(
        '''
        $_selectColumns
        WHERE m.chatUUID = ? AND m.subID = ?
          AND ($_createdAtJd < julianday(?)
            OR ($_createdAtJd = julianday(?) AND m.id <= ?))
        ORDER BY $_createdAtJd DESC, m.id DESC
        LIMIT ?;
        ''',
        [
          chatUUID,
          subID,
          anchor.createdAt,
          anchor.createdAt,
          anchor.id,
          olderLimit + 1,
        ],
      );
      final hasOlder = olderRows.length > olderLimit;
      final olderPage = olderRows.take(olderLimit).toList();

      final newerRows = await _repo.db.rawQuery(
        '''
        $_selectColumns
        WHERE m.chatUUID = ? AND m.subID = ?
          AND ($_createdAtJd > julianday(?)
            OR ($_createdAtJd = julianday(?) AND m.id > ?))
        ORDER BY $_createdAtJd ASC, m.id ASC
        LIMIT ?;
        ''',
        [
          chatUUID,
          subID,
          anchor.createdAt,
          anchor.createdAt,
          anchor.id,
          after + 1,
        ],
      );
      final hasNewer = newerRows.length > after;
      final newerPage = newerRows.take(after).toList();

      final chronological = [...olderPage.reversed, ...newerPage];
      final messages = await _enrich(chronological);
      return MessagePage(
        messages: messages,
        olderCursor: chronological.isEmpty
            ? null
            : _cursorOf(chronological.first),
        newerCursor: chronological.isEmpty
            ? null
            : _cursorOf(chronological.last),
        hasOlder: hasOlder,
        hasNewer: hasNewer,
      );
    } catch (e) {
      _logFailure('load around failed', chatUUID, subID, e);
      rethrow;
    }
  }

  MessageCursor _cursorOf(Map<String, dynamic> row) {
    return MessageCursor(
      createdAt: _normalizedCreatedAt(row['created_at']),
      id: MessageFieldParser.parseId(row['id']),
    );
  }

  /// Normalizes cursor values for julianday().
  String _normalizedCreatedAt(dynamic raw) {
    if (raw is DateTime) return raw.toUtc().toIso8601String();
    if (raw is num) return _epochToIso(raw);
    final text = raw?.toString().trim() ?? '';
    final asNumber = num.tryParse(text);
    return asNumber == null ? text : _epochToIso(asNumber);
  }

  String _epochToIso(num value) {
    final number = value.toInt();
    final ms = value > 1000000000000 ? number : number * 1000;
    return DateTime.fromMillisecondsSinceEpoch(
      ms,
      isUtc: true,
    ).toIso8601String();
  }

  Future<List<Map<String, dynamic>>> _enrich(
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return const [];
    final copies = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    await _repo.addInfosBatch(copies);
    return copies;
  }

  void _logFailure(String message, String chatUUID, int subID, Object error) {
    AppLog.warn(
      LogEvents.dbError,
      message: message,
      data: <String, Object?>{'chatUUID': chatUUID, 'subID': subID},
      err: error,
    );
  }
}
