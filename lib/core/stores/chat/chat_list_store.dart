import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/events/global_event_emitter.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/user/user_store.dart';

/// Immutable model representing a Chat in the user's chat list.
@immutable
class ChatModel {
  final String uuid;
  final String name;
  final String type; // 'DM' | 'GROUP' | 'CHANNEL' | 'FORUM'
  final String? profilePictureUUID;
  final String? handle;
  final int unreadCount;
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> subs;
  final List<Map<String, dynamic>> roles;
  final List<Map<String, dynamic>> pinnedMessages;
  final Map<String, dynamic>? lastMessage;
  final int? pinPosition;
  final DateTime? createdAt;

  const ChatModel({
    required this.uuid,
    required this.name,
    this.type = 'DM',
    this.profilePictureUUID,
    this.handle,
    this.unreadCount = 0,
    this.members = const [],
    this.subs = const [],
    this.roles = const [],
    this.pinnedMessages = const [],
    this.lastMessage,
    this.pinPosition,
    this.createdAt,
  });

  bool get isPinned => pinPosition != null;

  factory ChatModel.fromMap(Map<String, dynamic> map) {
    List<Map<String, dynamic>> parseList(dynamic val) {
      if (val is List) {
        return val.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    }

    Map<String, dynamic>? resolveLastMessage() {
      if (map['lastMessage'] != null && map['lastMessage'] is Map) {
        return Map<String, dynamic>.from(map['lastMessage'] as Map);
      }

      Map<String, dynamic>? latest;
      DateTime? latestDate;

      void consider(dynamic raw) {
        if (raw is! Map) return;
        final message = Map<String, dynamic>.from(raw);
        final rawDate = message['createdAt'] ?? message['created_at'];
        final date = rawDate == null
            ? null
            : MessageFieldParser.parseCreatedAtDateTime(rawDate);
        if (latest == null ||
            (date != null &&
                (latestDate == null || date.isAfter(latestDate!)))) {
          latest = message;
          latestDate = date;
        }
      }

      if (map['messages'] is List) {
        for (final message in map['messages'] as List) {
          consider(message);
        }
      }
      if (map['subs'] is List) {
        for (final sub in map['subs'] as List) {
          if (sub is Map) consider(sub['lastMessage']);
        }
      }

      return latest;
    }

    return ChatModel(
      uuid: (map['uuid'] ?? map['chatUUID'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      type: (map['type'] ?? 'DM') as String,
      profilePictureUUID: map['profilePictureUUID'] as String?,
      handle: map['handle'] as String?,
      unreadCount: (map['unreadCount'] ?? 0) as int,
      members: parseList(map['members']),
      subs: parseList(map['subs']),
      roles: parseList(map['roles']),
      pinnedMessages: parseList(map['pinnedMessages']),
      lastMessage: resolveLastMessage(),
      pinPosition: map['pinPosition'] as int?,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString())
          : null,
    );
  }

  ChatModel copyWith({
    String? uuid,
    String? name,
    String? type,
    String? profilePictureUUID,
    String? handle,
    int? unreadCount,
    List<Map<String, dynamic>>? members,
    List<Map<String, dynamic>>? subs,
    List<Map<String, dynamic>>? roles,
    List<Map<String, dynamic>>? pinnedMessages,
    Map<String, dynamic>? lastMessage,
    bool clearLastMessage = false,
    int? pinPosition,
    bool clearPinPosition = false,
    DateTime? createdAt,
  }) {
    return ChatModel(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      type: type ?? this.type,
      profilePictureUUID: profilePictureUUID ?? this.profilePictureUUID,
      handle: handle ?? this.handle,
      unreadCount: unreadCount ?? this.unreadCount,
      members: members ?? this.members,
      subs: subs ?? this.subs,
      roles: roles ?? this.roles,
      pinnedMessages: pinnedMessages ?? this.pinnedMessages,
      lastMessage: clearLastMessage ? null : (lastMessage ?? this.lastMessage),
      pinPosition: clearPinPosition ? null : (pinPosition ?? this.pinPosition),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// State for the chat list store.
@immutable
class ChatListState {
  final List<ChatModel> chats;
  final List<Map<String, dynamic>> pinnedChats;
  final bool loading;

  const ChatListState({
    this.chats = const [],
    this.pinnedChats = const [],
    this.loading = false,
  });

  ChatListState copyWith({
    List<ChatModel>? chats,
    List<Map<String, dynamic>>? pinnedChats,
    bool? loading,
  }) {
    return ChatListState(
      chats: chats ?? this.chats,
      pinnedChats: pinnedChats ?? this.pinnedChats,
      loading: loading ?? this.loading,
    );
  }
}

/// Riverpod Notifier managing chat list metadata, unread counts, and realtime updates.
class ChatListNotifier extends Notifier<ChatListState> {
  final List<StreamSubscription> _subscriptions = [];
  final Map<String, int> _lastReadIdBySub = {};

  final Set<String> _consumedBadgeDecrements = {};

  @override
  ChatListState build() {
    ref.onDispose(() {
      for (final sub in _subscriptions) {
        sub.cancel();
      }
      _subscriptions.clear();
    });

    _setupEventListeners();
    return const ChatListState();
  }

  void _setupEventListeners() {
    final bus = ref.read(eventBusProvider);

    _subscriptions.add(
      bus.on<ChatNewEvent>().listen((event) {
        onNewChat(event.chat);
      }),
    );

    _subscriptions.add(
      bus.on<ChatUpdateEvent>().listen((event) {
        onChatUpdate(event.chatUUID, event.action, event.data);
      }),
    );

    _subscriptions.add(
      bus.on<ChatMemberJoinedEvent>().listen((event) {
        onMemberJoined(event.chatUUID, event.user);
      }),
    );

    _subscriptions.add(
      bus.on<ChatMemberLeftEvent>().listen((event) {
        onMemberLeft(event.chatUUID, event.user);
      }),
    );

    _subscriptions.add(
      bus.on<ChatMemberActivityEvent>().listen((event) {
        onMemberActivity(event.chatUUID, event.userUUID, event.action);
      }),
    );

    _subscriptions.add(
      bus.on<MessageNewEvent>().listen((event) {
        onNewMessage(event.message);
      }),
    );

    _subscriptions.add(
      bus.on<UserSettingChatUpdateEvent>().listen((event) {
        onUserChatSettingUpdate(event.chatUUID, event.action, event.data);
      }),
    );

    _subscriptions.add(
      bus.on<MessageUpdateEvent>().listen((event) {
        onMessageUpdate(
          event.chatUUID,
          event.subID,
          event.messageID,
          event.action,
          event.data,
        );
      }),
    );

    _subscriptions.add(
      bus.on<ChatBadgeDecrementEvent>().listen((event) {
        final key = '${event.chatUUID}/${event.subID}/${event.targetId}';
        if (!_consumedBadgeDecrements.add(key)) return;
        applyRead(event.chatUUID, event.subID, event.targetId, event.count);
      }),
    );

    _subscriptions.add(bus.on<FileDownloadedEvent>().listen(onFileDownloaded));
  }

  /// Initializes the chat list by loading all chats from SQLite.
  Future<void> init() async {
    state = state.copyWith(loading: true);

    try {
      final db = AppDatabase.instance;
      final localUserUUID = ref.read(userStoreProvider).localUserUUID;
      final rawChats = await db.chat.get.all(localUserUUID);

      final chats = rawChats.map((raw) => ChatModel.fromMap(raw)).toList();
      _sortChats(chats);

      state = state.copyWith(chats: chats, loading: false);
    } catch (e) {
      AppLog.error(LogEvents.chatLoad, message: 'chat list init failed', err: e);
      state = state.copyWith(loading: false);
    }
  }

  void onNewChat(Map<String, dynamic> rawChat) {
    final newChat = ChatModel.fromMap(rawChat);
    final exists = state.chats.any((c) => c.uuid == newChat.uuid);

    List<ChatModel> updated;
    if (exists) {
      updated = state.chats
          .map((c) => c.uuid == newChat.uuid ? newChat : c)
          .toList();
    } else {
      updated = [newChat, ...state.chats];
    }

    _sortChats(updated);
    state = state.copyWith(chats: updated);
  }

  void onChatUpdate(String chatUUID, String action, Map<String, dynamic> data) {
    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;

      switch (action) {
        case 'rename':
          if (chat.type == 'DM') return chat;
          return chat.copyWith(name: data['name'] as String? ?? chat.name);

        case 'picture':
          if (chat.type == 'DM') return chat;
          return chat.copyWith(
            profilePictureUUID: data['pictureUUID'] as String?,
          );

        case 'sub_create':
          final newSub = data['sub'] is Map
              ? Map<String, dynamic>.from(data['sub'] as Map)
              : Map<String, dynamic>.from(data);
          final subs = List<Map<String, dynamic>>.from(chat.subs);
          if (!subs.any((s) => s['id'] == newSub['id'])) {
            subs.add(newSub);
          }
          return chat.copyWith(subs: subs);

        case 'sub_rename':
          final targetSub = data['sub'] is Map
              ? Map<String, dynamic>.from(data['sub'] as Map)
              : Map<String, dynamic>.from(data);
          final subs = chat.subs.map((s) {
            if (s['id'] == targetSub['id']) {
              return {...s, 'name': targetSub['name']};
            }
            return s;
          }).toList();
          return chat.copyWith(subs: subs);

        case 'sub_delete':
          final subID = data['subID'] ?? data['id'];
          final subs = chat.subs.where((s) => s['id'] != subID).toList();
          return chat.copyWith(subs: subs);

        default:
          return chat;
      }
    }).toList();

    state = state.copyWith(chats: updated);
  }

  void onMemberJoined(String chatUUID, Map<String, dynamic> rawUser) {
    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;
      final userUUID = rawUser['uuid'] ?? rawUser['userUUID'];
      final members = List<Map<String, dynamic>>.from(chat.members);
      if (!members.any((m) => (m['uuid'] ?? m['userUUID']) == userUUID)) {
        members.add(rawUser);
      }
      return chat.copyWith(members: members);
    }).toList();

    state = state.copyWith(chats: updated);
  }

  void onMemberLeft(String chatUUID, Map<String, dynamic> rawUser) {
    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;
      final userUUID = rawUser['uuid'] ?? rawUser['userUUID'];
      final members = chat.members
          .where((m) => (m['uuid'] ?? m['userUUID']) != userUUID)
          .toList();
      return chat.copyWith(members: members);
    }).toList();

    state = state.copyWith(chats: updated);
  }

  void onMemberActivity(String chatUUID, String userUUID, String action) {
    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;
      final members = chat.members.map((member) {
        if ((member['uuid'] ?? member['userUUID']) == userUUID) {
          return {...member, 'action': action};
        }
        return member;
      }).toList();
      return chat.copyWith(members: members);
    }).toList();

    state = state.copyWith(chats: updated);
  }

  void onNewMessage(Map<String, dynamic> message) {
    final chatUUID = (message['chatUUID'] ?? '').toString();
    if (chatUUID.isEmpty) return;

    final localUserUUID = ref.read(userStoreProvider).localUserUUID;
    final senderUUID = (message['userUUID'] ?? message['senderUUID'])
        ?.toString();
    final isFromMe =
        senderUUID != null &&
        senderUUID.isNotEmpty &&
        senderUUID == localUserUUID;

    final msgId = MessageFieldParser.parseId(
      message['id'] ?? message['messageID'],
    );
    final subID = MessageFieldParser.parseSubID(message['subID']);
    final watermark = _lastReadIdBySub['$chatUUID/$subID'] ?? 0;

    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;
      final unread = !isFromMe && (msgId <= 0 || msgId > watermark)
          ? chat.unreadCount + 1
          : chat.unreadCount;
      return chat.copyWith(lastMessage: message, unreadCount: unread);
    }).toList();

    _sortChats(updated);
    state = state.copyWith(chats: updated);
  }

  /// Patches freshly-derived media metadata (duration, waveform, uri) into the
  /// in-memory `lastMessage` preview.
  void onFileDownloaded(FileDownloadedEvent event) {
    if (event.fileUUID.isEmpty) return;

    var updatedAny = false;
    final updated = state.chats.map((chat) {
      final lastMessage = chat.lastMessage;
      if (lastMessage == null) return chat;
      final files = lastMessage['files'];
      if (files is! List || files.isEmpty) return chat;

      var chatChanged = false;
      final mergedFiles = files.map((file) {
        if (file is! Map || file['uuid'] != event.fileUUID) return file;

        final updatedFile = Map<String, dynamic>.from(file);
        if (event.uri.isNotEmpty) {
          updatedFile['uri'] = event.uri;
        }
        if (event.waveform != null && event.waveform!.isNotEmpty) {
          updatedFile['waveform'] = List<double>.from(event.waveform!);
        }
        if (event.duration != null && event.duration! > 0) {
          updatedFile['duration'] = event.duration;
        }
        chatChanged = true;
        return updatedFile;
      }).toList();

      if (!chatChanged) return chat;
      updatedAny = true;
      return chat.copyWith(lastMessage: {...lastMessage, 'files': mergedFiles});
    }).toList();

    if (updatedAny) {
      state = state.copyWith(chats: updated);
    }
  }

  void markAsRead(String chatUUID) {
    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;
      return chat.copyWith(unreadCount: 0);
    }).toList();

    state = state.copyWith(chats: updated);
  }

  /// Applies an exact read: advances the watermark to [targetId] and scales
  /// the badge by [count] newly-read messages.
  void applyRead(String chatUUID, int subID, int targetId, int count) {
    final key = '$chatUUID/$subID';
    if (targetId > (_lastReadIdBySub[key] ?? 0)) {
      _lastReadIdBySub[key] = targetId;
    }
    if (count <= 0) return;
    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID || chat.unreadCount == 0) return chat;
      final next = chat.unreadCount - count;
      return chat.copyWith(unreadCount: next < 0 ? 0 : next);
    }).toList();

    state = state.copyWith(chats: updated);
  }

  /// Applies a pin/unpin update received from the API or the realtime channel.
  ///
  /// The positions are rewritten from the resulting order, so moving a chat
  /// already pinned, or receiving an event twice (optimistic update followed by
  /// the server confirmation), never shifts the other chats twice.
  void onUserChatSettingUpdate(
    String chatUUID,
    String action,
    Map<String, dynamic> data,
  ) {
    if (action != 'pin_add' && action != 'pin_remove') return;

    final order = _orderedPinUUIDs();

    if (action == 'pin_add') {
      final position = (data['position'] as num?)?.toInt() ?? 0;
      final currentIndex = order.indexOf(chatUUID);
      if (currentIndex == position) return;

      if (currentIndex >= 0) order.removeAt(currentIndex);
      final index = position < 0
          ? 0
          : (position > order.length ? order.length : position);
      order.insert(index, chatUUID);
    } else if (!order.remove(chatUUID)) {
      return;
    }

    _setPinOrder(order);
  }

  /// UUIDs of the pinned chats, in display order.
  List<String> _orderedPinUUIDs() {
    final pinned = <({String uuid, int position})>[
      for (final chat in state.chats)
        if (chat.pinPosition != null)
          (uuid: chat.uuid, position: chat.pinPosition!),
    ]..sort((a, b) => a.position.compareTo(b.position));
    return [for (final pin in pinned) pin.uuid];
  }

  /// Rewrites the pin positions from [order], the pinned chats in display
  /// order, so the list stays consistent after a local or remote change.
  void _setPinOrder(List<String> order) {
    final positions = {
      for (var index = 0; index < order.length; index++) order[index]: index,
    };

    final updated = List<ChatModel>.from(state.chats);
    for (var index = 0; index < updated.length; index++) {
      final chat = updated[index];
      final position = positions[chat.uuid];
      if (position == null) {
        if (chat.pinPosition != null) {
          updated[index] = chat.copyWith(clearPinPosition: true);
        }
      } else if (chat.pinPosition != position) {
        updated[index] = chat.copyWith(pinPosition: position);
      }
    }

    _sortChats(updated);
    state = state.copyWith(chats: updated);
  }

  /// Pins [chatUUIDs] at the top of the pinned list, preserving their order.
  ///
  /// The local state is updated before the request, so the list reacts
  /// immediately; the position confirmed by the server is applied afterwards.
  Future<void> pinChats(Iterable<String> chatUUIDs) async {
    final gateway = ref.read(apiGatewayProvider);
    final emitter = ref.read(globalEventEmitterProvider);
    var position = 0;

    for (final chatUUID in chatUUIDs) {
      final chat = state.chats
          .where((candidate) => candidate.uuid == chatUUID)
          .firstOrNull;
      if (chat == null || chat.isPinned) continue;

      await emitter.user.setting.chat.update(chatUUID, 'pin_add', null, {
        'position': position,
      });

      try {
        final response = await gateway.chat.pin.add(chatUUID, position);
        final confirmed = response.position;
        if (response.success && confirmed != null && confirmed != position) {
          await emitter.user.setting.chat.update(
            chatUUID,
            'pin_add',
            response.userEventID,
            {'position': confirmed},
          );
        }
      } catch (e) {
        AppLog.warn(LogEvents.chatLoad, message: 'pin failed', err: e);
      }

      position++;
    }
  }

  /// Moves a pinned chat to [position] in the pinned list.
  ///
  /// The new order is applied to the local state before the request, so the
  /// chat lands where it was dropped; the position confirmed by the server is
  /// applied afterwards, and the previous order is restored on failure.
  Future<void> movePinnedChat(String chatUUID, int position) async {
    final gateway = ref.read(apiGatewayProvider);
    final emitter = ref.read(globalEventEmitterProvider);

    final order = _orderedPinUUIDs();
    final oldIndex = order.indexOf(chatUUID);
    if (oldIndex < 0) return;

    final target = position < 0
        ? 0
        : (position > order.length - 1 ? order.length - 1 : position);
    if (target == oldIndex) return;

    final previous = List<String>.from(order);
    order.removeAt(oldIndex);
    order.insert(target, chatUUID);
    _setPinOrder(order);

    await emitter.user.setting.chat.update(chatUUID, 'pin_add', null, {
      'position': target,
    });

    try {
      final response = await gateway.chat.pin.add(chatUUID, target);
      final confirmed = response.position;
      if (response.success && confirmed != null && confirmed != target) {
        await emitter.user.setting.chat.update(
          chatUUID,
          'pin_add',
          response.userEventID,
          {'position': confirmed},
        );
      }
    } catch (e) {
      AppLog.warn(LogEvents.chatLoad, message: 'pin move failed', err: e);
      _setPinOrder(previous);
      await emitter.user.setting.chat.update(chatUUID, 'pin_add', null, {
        'position': oldIndex,
      });
    }
  }

  /// Unpins [chatUUIDs], updating the local state before the request.
  Future<void> unpinChats(Iterable<String> chatUUIDs) async {
    final gateway = ref.read(apiGatewayProvider);
    final emitter = ref.read(globalEventEmitterProvider);

    for (final chatUUID in chatUUIDs) {
      final chat = state.chats
          .where((candidate) => candidate.uuid == chatUUID)
          .firstOrNull;
      if (chat == null || !chat.isPinned) continue;

      await emitter.user.setting.chat.update(
        chatUUID,
        'pin_remove',
        null,
        <String, dynamic>{},
      );

      try {
        await gateway.chat.pin.remove(chatUUID);
      } catch (e) {
        AppLog.warn(LogEvents.chatLoad, message: 'unpin failed', err: e);
      }
    }
  }

  void onMessageUpdate(
    String chatUUID,
    int subID,
    String messageID,
    String action,
    Map<String, dynamic> data,
  ) {
    final msgId = int.tryParse(messageID);
    if (msgId == null) return;

    switch (action) {
      case 'pin_add':
        final updated = state.chats.map((chat) {
          if (chat.uuid != chatUUID) return chat;
          final list = List<Map<String, dynamic>>.from(chat.pinnedMessages);
          final exists = list.any(
            (p) => p['subID'] == subID && p['messageID'] == msgId,
          );
          if (!exists) {
            list.add({
              'chatUUID': chatUUID,
              'subID': subID,
              'messageID': msgId,
              'pinnedAt': data['pinnedAt'],
              'pinnedByUUID': data['userUUID'],
            });
          }
          return chat.copyWith(pinnedMessages: list);
        }).toList();

        state = state.copyWith(chats: updated);
        break;
      case 'pin_remove':
        final updated = state.chats.map((chat) {
          if (chat.uuid != chatUUID) return chat;
          final list = chat.pinnedMessages.where((p) {
            return !(p['subID'] == subID && p['messageID'] == msgId);
          }).toList();
          return chat.copyWith(pinnedMessages: list);
        }).toList();

        state = state.copyWith(chats: updated);
        break;
      case 'read':
        final readerUUID = (data['userUUID'] as String?)?.trim() ?? '';
        final localUserUUID = ref.read(userStoreProvider).localUserUUID;
        if (readerUUID.isEmpty || readerUUID != localUserUUID) break;
        final key = '$chatUUID/$subID';
        if (msgId > (_lastReadIdBySub[key] ?? 0)) {
          _lastReadIdBySub[key] = msgId;
        }
        break;
      case 'delete':
        unawaited(_applyDeletedMessage(chatUUID, subID, msgId));
        break;
    }
  }

  /// Replaces the chat preview (and re-sorts the list) when the message shown
  /// as last message is deleted, without waiting for a reload from SQLite.
  Future<void> _applyDeletedMessage(
    String chatUUID,
    int subID,
    int messageId,
  ) async {
    final chat = state.chats.where((c) => c.uuid == chatUUID).firstOrNull;
    if (chat == null ||
        !_isPreviewMessage(chat.lastMessage, subID, messageId)) {
      return;
    }

    Map<String, dynamic>? fallback;
    try {
      final rows = await ref.read(databaseProvider).message.last.get(chatUUID);
      fallback = rows.isNotEmpty ? rows.first : null;
    } catch (e) {
      AppLog.warn(LogEvents.chatLoad, message: 'delete preview failed', err: e);
      return;
    }

    // A newer message may have arrived while the fallback was being read: only
    // apply it when the preview still is the deleted message.
    final current = state.chats.where((c) => c.uuid == chatUUID).firstOrNull;
    if (current == null) return;
    if (!_isPreviewMessage(current.lastMessage, subID, messageId)) return;

    final updated = state.chats.map((chat) {
      if (chat.uuid != chatUUID) return chat;
      return chat.copyWith(
        lastMessage: fallback,
        clearLastMessage: fallback == null,
      );
    }).toList();

    _sortChats(updated);
    state = state.copyWith(chats: updated);
  }

  bool _isPreviewMessage(
    Map<String, dynamic>? preview,
    int subID,
    int messageId,
  ) {
    if (preview == null) return false;
    if (MessageFieldParser.parseSubID(preview['subID']) != subID) return false;
    final previewId = MessageFieldParser.parseId(
      preview['id'] ?? preview['messageID'],
    );
    return previewId == messageId;
  }

  void _sortChats(List<ChatModel> list) {
    final sortKeys = <ChatModel, int>{
      for (final chat in list)
        chat: _getMessageTime(chat.lastMessage).millisecondsSinceEpoch,
    };

    list.sort((a, b) {
      // Pinned chats first, sorted by pinPosition ascending
      if (a.isPinned && b.isPinned) {
        return (a.pinPosition ?? 0).compareTo(b.pinPosition ?? 0);
      }
      if (a.isPinned) return -1;
      if (b.isPinned) return 1;

      // Otherwise sort by last message timestamp descending
      return sortKeys[b]!.compareTo(sortKeys[a]!);
    });
  }

  DateTime _getMessageTime(Map<String, dynamic>? msg) {
    if (msg == null) return DateTime.fromMillisecondsSinceEpoch(0);
    final val = msg['createdAt'] ?? msg['created_at'];
    if (val != null) {
      return MessageFieldParser.parseCreatedAtDateTime(val);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  void clear() {
    _lastReadIdBySub.clear();
    _consumedBadgeDecrements.clear();
    state = const ChatListState();
  }
}

/// Provider for global [ChatListNotifier].
final chatListProvider = NotifierProvider<ChatListNotifier, ChatListState>(
  ChatListNotifier.new,
);

/// Granular Family Provider returning a single [ChatModel] by UUID.
/// Any widget watching `chatProvider(uuid)` will ONLY rebuild when THAT chat changes.
final chatProvider = Provider.family<ChatModel?, String>((ref, chatUUID) {
  final chats = ref.watch(chatListProvider.select((s) => s.chats));
  for (final chat in chats) {
    if (chat.uuid == chatUUID) return chat;
  }
  return null;
});
