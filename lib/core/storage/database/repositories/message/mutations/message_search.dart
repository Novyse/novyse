import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:sqflite/sqflite.dart';

/// Handles searching messages by text content with optional chatUUID and subID filters.
class MessageSearch {
  final DatabaseExecutor Function() _getDb;

  MessageSearch(this._getDb);

  DatabaseExecutor get db => _getDb();

  ({List<String> conditions, List<dynamic> params}) _filters(
    String trimmed, {
    String? chatUUID,
    int? subID,
  }) {
    String pattern(String value) {
      final escaped = value
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      return '%$escaped%';
    }

    final patterns = <String>[
      pattern(trimmed),
      pattern(trimmed.toLowerCase()),
      pattern(trimmed.toUpperCase()),
    ];
    final conditions = <String>[
      'm.content IS NOT NULL',
      "(m.content LIKE ? ESCAPE '\\' OR m.content LIKE ? ESCAPE '\\' OR m.content LIKE ? ESCAPE '\\')",
      "m.type = 'message'",
    ];
    final params = <dynamic>[...patterns];

    if (chatUUID != null && chatUUID.isNotEmpty) {
      conditions.add('m.chatUUID = ?');
      params.add(chatUUID);
      if (subID != null) {
        conditions.add('m.subID = ?');
        params.add(subID);
      }
    }
    return (conditions: conditions, params: params);
  }

  /// Searches messages by content with optional chatUUID and subID filters.
  Future<List<Map<String, dynamic>>> search(
    String query, {
    String? chatUUID,
    int? subID,
    int limit = 50,
  }) async {
    try {
      final trimmed = query.trim();
      if (trimmed.isEmpty) return [];

      final filters = _filters(trimmed, chatUUID: chatUUID, subID: subID);
      final rows = await db.rawQuery(
        '''
        SELECT m.id, m.chatUUID, m.subID, m.senderUUID, m.content, m.type, m.created_at,
               u.name as sender_name, u.profilePictureUUID as profile_picture_uuid
        FROM message m
        LEFT JOIN user u ON m.senderUUID = u.uuid
        WHERE ${filters.conditions.join(' AND ')}
        ORDER BY julianday(m.created_at) DESC, m.id DESC
        LIMIT ?;
        ''',
        [...filters.params, limit],
      );

      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (e) {
      _logFailure(e);
      rethrow;
    }
  }

  /// Returns every matching message id, newest first, without a result cap.
  Future<List<String>> searchIds(
    String query, {
    String? chatUUID,
    int? subID,
  }) async {
    try {
      final trimmed = query.trim();
      if (trimmed.isEmpty) return [];

      final filters = _filters(trimmed, chatUUID: chatUUID, subID: subID);
      final rows = await db.rawQuery('''
        SELECT m.id
        FROM message m
        WHERE ${filters.conditions.join(' AND ')}
        ORDER BY julianday(m.created_at) DESC, m.id DESC;
        ''', filters.params);

      return [
        for (final row in rows)
          if (row['id'] != null) row['id'].toString(),
      ];
    } catch (e) {
      _logFailure(e);
      rethrow;
    }
  }

  void _logFailure(Object error) {
    AppLog.warn(
      LogEvents.dbError,
      message: 'message search failed',
      data: <String, Object?>{'op': 'search', 'table': 'messages'},
      err: error,
    );
  }
}
