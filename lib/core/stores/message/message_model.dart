import 'package:flutter/foundation.dart';
import 'package:novyse/core/storage/database/repositories/message/helpers/message_field_parser.dart';

/// Immutable model representing a Chat message.
@immutable
class MessageModel {
  final dynamic id;
  final String chatUUID;
  final int subID;
  final String userUUID;
  final DateTime createdAt;
  final bool edited;
  final bool pinned;
  final bool favorited;
  final String? content;
  final List<dynamic> replyTos;
  final List<Map<String, dynamic>> reactions;
  final List<dynamic> reads;
  final List<Map<String, dynamic>> files;
  final String status;
  final String type;
  final String? systemAction;

  const MessageModel({
    required this.id,
    required this.chatUUID,
    this.subID = 0,
    required this.userUUID,
    required this.createdAt,
    this.edited = false,
    this.pinned = false,
    this.favorited = false,
    this.content,
    this.replyTos = const [],
    this.reactions = const [],
    this.reads = const [],
    this.files = const [],
    this.status = 'sent',
    this.type = 'message',
    this.systemAction,
  });

  bool get isPending => status == 'PENDING_SEND';

  bool get isSystem => type == 'system';

  factory MessageModel.fromMap(Map<String, dynamic> map) {
    return MessageModel(
      id: map['id'] ?? map['messageID'] ?? 0,
      chatUUID: MessageFieldParser.parseChatUUID(map) ?? '',
      subID: MessageFieldParser.parseSubID(map['subID']),
      userUUID: MessageFieldParser.parseSenderUUID(map) ?? '',
      createdAt: MessageFieldParser.parseCreatedAtDateTime(
        map['created_at'] ?? map['createdAt'],
      ),
      edited: MessageFieldParser.isEdited(map),
      pinned: MessageFieldParser.isPinned(map),
      favorited: MessageFieldParser.isFavorited(map),
      content: (map['content'])?.toString(),
      replyTos: map['replyTos'] is List ? (map['replyTos'] as List) : const [],
      reactions: MessageFieldParser.parseMapList(map['reactions']),
      reads: MessageFieldParser.parseMapList(map['reads']),
      files: MessageFieldParser.parseMapList(map['files']),
      status: (map['status'] ?? 'sent').toString(),
      type: (map['type'] ?? 'message').toString(),
      systemAction: (map['system_action'] ?? map['systemAction'])?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'messageID': id,
      'chatUUID': chatUUID,
      'subID': subID,
      'userUUID': userUUID,
      'senderUUID': userUUID,
      'created_at': createdAt.toUtc().toIso8601String(),
      'edited': edited,
      'pinned': pinned,
      'favorited': favorited,
      'content': content,
      'replyTos': replyTos,
      'reactions': reactions,
      'reads': reads,
      'files': files,
      'status': status,
      'type': type,
      if (systemAction != null) 'system_action': systemAction,
    };
  }

  MessageModel copyWith({
    dynamic id,
    String? chatUUID,
    int? subID,
    String? userUUID,
    DateTime? createdAt,
    bool? edited,
    bool? pinned,
    bool? favorited,
    String? content,
    List<dynamic>? replyTos,
    List<Map<String, dynamic>>? reactions,
    List<dynamic>? reads,
    List<Map<String, dynamic>>? files,
    String? status,
    String? type,
    String? systemAction,
  }) {
    return MessageModel(
      id: id ?? this.id,
      chatUUID: chatUUID ?? this.chatUUID,
      subID: subID ?? this.subID,
      userUUID: userUUID ?? this.userUUID,
      createdAt: createdAt ?? this.createdAt,
      edited: edited ?? this.edited,
      pinned: pinned ?? this.pinned,
      favorited: favorited ?? this.favorited,
      content: content ?? this.content,
      replyTos: replyTos ?? this.replyTos,
      reactions: reactions ?? this.reactions,
      reads: reads ?? this.reads,
      files: files ?? this.files,
      status: status ?? this.status,
      type: type ?? this.type,
      systemAction: systemAction ?? this.systemAction,
    );
  }
}
