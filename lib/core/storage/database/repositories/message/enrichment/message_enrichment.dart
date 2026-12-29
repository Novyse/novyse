import 'dart:convert';

import 'package:novyse/core/storage/database/repositories/message/helpers/message_field_parser.dart';
import 'package:sqflite/sqflite.dart';

/// Handles enriching raw message maps with associated records (reads, reactions,
/// replies, files, pinned/edited status, and favorite status).
class MessageEnrichment {
  final DatabaseExecutor Function() _getDb;

  MessageEnrichment(this._getDb);

  DatabaseExecutor get db => _getDb();

  /// Enriches a message map in-place with its related relational data.
  Future<void> addInfos(Map<String, dynamic> message) =>
      addInfosBatch([message]);

  /// Enriches messages in place with a fixed number of queries per
  /// conversation, instead of querying once per message.
  Future<void> addInfosBatch(List<Map<String, dynamic>> messages) async {
    if (messages.isEmpty) return;
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final message in messages) {
      final chatUUID = MessageFieldParser.parseChatUUID(message) ?? '';
      final subID = MessageFieldParser.parseSubID(message['subID']);
      groups.putIfAbsent('$chatUUID\u0000$subID', () => []).add(message);
    }
    for (final group in groups.values) {
      final batch = _MessageBatch(group);
      await _addReplyTos(batch);
      await _addRepliedFroms(batch);
      await _addReactions(batch);
      await _addReads(batch);
      await _addFiles(batch);
      await _addEditedAndPinned(batch);
      await _addFavorite(batch);
    }
  }

  /// Replies written by these messages.
  Future<void> _addReplyTos(_MessageBatch batch) async {
    if (!batch.hasConversation) return;
    final rows = await db.rawQuery('''
      SELECT messageID, replyTo_chatUUID, replyTo_subID, replyTo_messageID,
             replyTo_rangeStart, replyTo_rangeEnd
      FROM message_reply
      WHERE chatUUID = ? AND subID = ? AND messageID IN (${batch.placeholders});
      ''', batch.commonArgs);
    for (final row in rows) {
      final id = (row['messageID'] as num?)?.toInt() ?? 0;
      final target = batch.byId[id];
      if (target == null) continue;
      (target['replyTos'] as List<Map<String, dynamic>>).add({
        'chatUUID': row['replyTo_chatUUID'],
        'subID': row['replyTo_subID'],
        'messageID': row['replyTo_messageID'],
        'rangeStart': row['replyTo_rangeStart'],
        'rangeEnd': row['replyTo_rangeEnd'],
      });
    }
  }

  /// Replies pointing at these messages.
  Future<void> _addRepliedFroms(_MessageBatch batch) async {
    if (!batch.hasConversation) return;
    final rows = await db.rawQuery('''
      SELECT chatUUID, subID, messageID, replyTo_messageID
      FROM message_reply
      WHERE replyTo_chatUUID = ? AND replyTo_subID = ?
        AND replyTo_messageID IN (${batch.placeholders});
      ''', batch.commonArgs);
    for (final row in rows) {
      final id = (row['replyTo_messageID'] as num?)?.toInt() ?? 0;
      final target = batch.byId[id];
      if (target == null) continue;
      (target['repliedFroms'] as List<Map<String, dynamic>>).add({
        'chatUUID': row['chatUUID'],
        'subID': row['subID'],
        'messageID': row['messageID'],
      });
    }
  }

  /// Reactions grouped by emoji.
  Future<void> _addReactions(_MessageBatch batch) async {
    if (!batch.hasConversation) return;
    final rows = await db.rawQuery('''
      SELECT messageID, reaction, userUUID, at FROM reaction_message
      WHERE chatUUID = ? AND subID = ? AND messageID IN (${batch.placeholders});
      ''', batch.commonArgs);
    final byMessage = <int, Map<String, List<Map<String, dynamic>>>>{};
    for (final row in rows) {
      final id = (row['messageID'] as num?)?.toInt() ?? 0;
      final emoji = row['reaction'] as String? ?? '';
      byMessage.putIfAbsent(id, () => {}).putIfAbsent(emoji, () => []).add({
        'userUUID': row['userUUID'],
        'at': row['at'],
      });
    }
    for (final entry in byMessage.entries) {
      final target = batch.byId[entry.key];
      if (target == null) continue;
      final list = target['reactions'] as List<Map<String, dynamic>>;
      for (final emojiEntry in entry.value.entries) {
        list.add({
          'emoji': emojiEntry.key,
          'userUUIDs': emojiEntry.value.map((e) => e['userUUID']).toList(),
          'details': emojiEntry.value,
        });
      }
    }
  }

  /// Reads: for each message, all watermarks at or above its id, grouped by
  /// reader, excluding the sender.
  Future<void> _addReads(_MessageBatch batch) async {
    if (!batch.hasConversation) return;
    final minId = batch.ids.reduce((a, b) => a < b ? a : b);
    final readRows = await db.rawQuery(
      '''
      SELECT userUUID, messageID, readAt FROM message_read
      WHERE chatUUID = ? AND subID = ? AND messageID >= ?
      ORDER BY messageID ASC;
      ''',
      [batch.chatUUID, batch.subID, minId],
    );
    if (readRows.isEmpty) return;
    for (final message in batch.messages) {
      final id = MessageFieldParser.parseMessageId(message);
      final senderUUID = MessageFieldParser.parseSenderUUID(message) ?? '';
      final byUser = <String, Map<String, dynamic>>{};
      for (final row in readRows) {
        final readMessageId = (row['messageID'] as num?)?.toInt() ?? 0;
        if (readMessageId < id) continue;
        final userUUID = row['userUUID']?.toString() ?? '';
        if (userUUID.isEmpty || userUUID == senderUUID) continue;
        final readAt = row['readAt']?.toString();
        final existing = byUser[userUUID];
        if (existing == null) {
          byUser[userUUID] = {'userUUID': userUUID, 'readAt': readAt};
        } else if (readAt != null &&
            (existing['readAt'] == null ||
                readAt.compareTo(existing['readAt'].toString()) > 0)) {
          existing['readAt'] = readAt;
        }
      }
      message['reads'] = byUser.values.toList();
    }
  }

  /// Files attached to these messages.
  Future<void> _addFiles(_MessageBatch batch) async {
    if (!batch.hasConversation) return;
    final rows = await db.rawQuery('''
      SELECT mf.messageID AS _messageID, f.* FROM file f
      JOIN message_files mf ON f.uuid = mf.fileUUID
      WHERE mf.chatUUID = ? AND mf.subID = ? AND mf.messageID IN (${batch.placeholders});
      ''', batch.commonArgs);
    for (final row in rows) {
      final id = (row['_messageID'] as num?)?.toInt() ?? 0;
      final target = batch.byId[id];
      if (target == null) continue;
      final file = Map<String, dynamic>.from(row)..remove('_messageID');
      if (file['waveform'] is String) {
        try {
          file['waveform'] = jsonDecode(file['waveform'] as String);
        } catch (_) {}
      }
      (target['files'] as List<Map<String, dynamic>>).add(file);
    }
  }

  Future<void> _addEditedAndPinned(_MessageBatch batch) async {
    if (!batch.hasConversation) return;
    if (batch.needEdited.isNotEmpty) {
      final rows = await db.rawQuery(
        'SELECT messageID FROM edited_message WHERE chatUUID = ? AND subID = ? AND messageID IN (${batch.placeholders});',
        batch.commonArgs,
      );
      for (final row in rows) {
        final id = (row['messageID'] as num?)?.toInt() ?? 0;
        if (batch.needEdited.contains(id)) batch.byId[id]?['edited'] = true;
      }
    }
    if (batch.needPinned.isNotEmpty) {
      final rows = await db.rawQuery(
        'SELECT messageID FROM pinned_message WHERE chatUUID = ? AND subID = ? AND messageID IN (${batch.placeholders});',
        batch.commonArgs,
      );
      for (final row in rows) {
        final id = (row['messageID'] as num?)?.toInt() ?? 0;
        if (batch.needPinned.contains(id)) batch.byId[id]?['pinned'] = true;
      }
    }
  }

  Future<void> _addFavorite(_MessageBatch batch) async {
    if (!batch.hasConversation || batch.needFavorite.isEmpty) return;
    try {
      final rows = await db.rawQuery(
        'SELECT messageID FROM favorite_message WHERE chatUUID = ? AND subID = ? AND messageID IN (${batch.placeholders});',
        batch.commonArgs,
      );
      for (final row in rows) {
        final id = (row['messageID'] as num?)?.toInt() ?? 0;
        if (batch.needFavorite.contains(id)) {
          batch.byId[id]?['favorited'] = true;
        }
      }
    } catch (_) {
      // Favorite state is optional: keep the default false on failure.
    }
  }
}

/// Prepared maps and query arguments for one conversation group.
class _MessageBatch {
  _MessageBatch(this.messages) {
    chatUUID = MessageFieldParser.parseChatUUID(messages.first) ?? '';
    subID = MessageFieldParser.parseSubID(messages.first['subID']);
    for (final message in messages) {
      final id = MessageFieldParser.parseMessageId(message);
      byId[id] = message;
      message['replyTos'] = <Map<String, dynamic>>[];
      message['repliedFroms'] = <Map<String, dynamic>>[];
      message['reactions'] = <Map<String, dynamic>>[];
      message['reads'] = <Map<String, dynamic>>[];
      message['files'] = <Map<String, dynamic>>[];
      if (message['edited'] == null) {
        message['edited'] = false;
        needEdited.add(id);
      } else {
        message['edited'] = MessageFieldParser.isEdited(message);
      }
      if (message['pinned'] == null) {
        message['pinned'] = false;
        needPinned.add(id);
      } else {
        message['pinned'] = MessageFieldParser.isPinned(message);
      }
      if (message['favorited'] is bool) continue;
      message['favorited'] = false;
      needFavorite.add(id);
    }
    ids = byId.keys.toList();
    placeholders = List.filled(ids.length, '?').join(',');
    commonArgs = <Object?>[chatUUID, subID, ...ids];
  }

  final List<Map<String, dynamic>> messages;
  late final String chatUUID;
  late final int subID;
  final Map<int, Map<String, dynamic>> byId = {};
  final Set<int> needEdited = {};
  final Set<int> needPinned = {};
  final Set<int> needFavorite = {};
  late final List<int> ids;
  late final String placeholders;
  late final List<Object?> commonArgs;

  bool get hasConversation => chatUUID.isNotEmpty;
}
