import 'package:novyse/core/stores/message/message_model.dart';

/// Pure handlers for realtime message update events.
///
/// Each handler returns the new message list, or `null` when nothing changed.
/// Keeping them pure avoids emitting a new state for duplicate/no-op events.

List<MessageModel>? applyMessageDelete(
  List<MessageModel> messages,
  String messageID,
) {
  final remaining = messages
      .where((m) => m.id.toString() != messageID)
      .toList();
  if (remaining.length == messages.length) return null;
  return remaining;
}

List<MessageModel>? applyMessageEdit(
  List<MessageModel> messages,
  String messageID,
  Map<String, dynamic> data,
) {
  var changed = false;
  final updated = messages.map((m) {
    if (m.id.toString() != messageID) return m;
    final newContent = (data['content'] ?? data['text']) as String?;
    var updatedFiles = List<Map<String, dynamic>>.from(m.files);

    if (data['files'] is List) {
      updatedFiles = (data['files'] as List)
          .whereType<Map>()
          .map((f) => Map<String, dynamic>.from(f))
          .toList();
    }

    changed = true;
    return m.copyWith(
      content: newContent,
      edited: true,
      files: updatedFiles,
    );
  }).toList();
  return changed ? updated : null;
}

List<MessageModel>? applyMessagePin(
  List<MessageModel> messages,
  String messageID,
  bool pinned,
) {
  var changed = false;
  final updated = messages.map((m) {
    if (m.id.toString() != messageID || m.pinned == pinned) return m;
    changed = true;
    return m.copyWith(pinned: pinned);
  }).toList();
  return changed ? updated : null;
}

List<MessageModel>? applyReactionAdd(
  List<MessageModel> messages,
  String messageID,
  Map<String, dynamic> data,
) {
  final emoji = data['reaction'] as String?;
  final userUUID = data['userUUID'] as String?;
  if (emoji == null || userUUID == null) return null;

  var changed = false;
  final updated = messages.map((m) {
    if (m.id.toString() != messageID) return m;

    final reactions = List<Map<String, dynamic>>.from(m.reactions);
    final idx = reactions.indexWhere((r) => r['emoji'] == emoji);

    if (idx >= 0) {
      final users = List<String>.from(reactions[idx]['userUUIDs'] ?? []);
      if (users.contains(userUUID)) return m;
      users.add(userUUID);
      reactions[idx] = {
        ...reactions[idx],
        'userUUIDs': users,
        'at': data['at'] ?? DateTime.now().toIso8601String(),
      };
    } else {
      reactions.add({
        'emoji': emoji,
        'userUUIDs': [userUUID],
        'at': data['at'] ?? DateTime.now().toIso8601String(),
      });
    }

    changed = true;
    return m.copyWith(reactions: reactions);
  }).toList();
  return changed ? updated : null;
}

List<MessageModel>? applyReactionRemove(
  List<MessageModel> messages,
  String messageID,
  Map<String, dynamic> data,
) {
  final emoji = data['reaction'] as String?;
  final userUUID = data['userUUID'] as String?;
  if (emoji == null || userUUID == null) return null;

  var changed = false;
  final updated = messages.map((m) {
    if (m.id.toString() != messageID) return m;

    final reactions = List<Map<String, dynamic>>.from(m.reactions);
    final idx = reactions.indexWhere((r) => r['emoji'] == emoji);
    if (idx < 0) return m;

    final currentUsers = List<String>.from(
      reactions[idx]['userUUIDs'] ?? [],
    );
    if (!currentUsers.contains(userUUID)) return m;
    final users = currentUsers.where((u) => u != userUUID).toList();

    if (users.isEmpty) {
      reactions.removeAt(idx);
    } else {
      reactions[idx] = {...reactions[idx], 'userUUIDs': users};
    }

    changed = true;
    return m.copyWith(reactions: reactions);
  }).toList();
  return changed ? updated : null;
}

List<MessageModel>? applyMessageFavorite(
  List<MessageModel> messages,
  String messageID,
  bool favorited,
) {
  var changed = false;
  final updated = messages.map((m) {
    if (m.id.toString() != messageID || m.favorited == favorited) return m;
    changed = true;
    return m.copyWith(favorited: favorited);
  }).toList();
  return changed ? updated : null;
}

List<MessageModel>? applyMessageRead(
  List<MessageModel> messages,
  String messageID,
  Map<String, dynamic> data,
) {
  final readUserUUID = (data['userUUID'] as String?)?.trim() ?? '';
  if (readUserUUID.isEmpty) return null;
  final readAt =
      (data['readAt'] as String?) ?? DateTime.now().toIso8601String();
  final targetId = int.tryParse(messageID) ?? -1;

  var changed = false;
  final updated = messages.map((m) {
    final mid = int.tryParse(m.id.toString());
    // Watermark: reading `targetId` implies reading everything before it.
    // The author's own messages never carry their own read.
    if (mid == null ||
        m.userUUID == readUserUUID ||
        (targetId >= 0 && mid > targetId)) {
      return m;
    }
    final reads = List<Map<String, dynamic>>.from(
      m.reads.whereType<Map>().map((r) => Map<String, dynamic>.from(r)),
    );
    final already = reads.any(
      (r) => (r['userUUID'] as String?) == readUserUUID,
    );
    if (already) return m;
    reads.add({'userUUID': readUserUUID, 'readAt': readAt});
    changed = true;
    return m.copyWith(reads: reads);
  }).toList();
  return changed ? updated : null;
}
