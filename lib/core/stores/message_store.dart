import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/message_list_state.dart';
import 'package:novyse/core/stores/message_model.dart';
import 'package:novyse/core/stores/message_update_handlers.dart';

export 'package:novyse/core/stores/message_list_state.dart';
export 'package:novyse/core/stores/message_model.dart';

/// Family Notifier holding the cached, paginated messages for a
/// (chatUUID, subID) pair.
class MessageListNotifier
    extends FamilyNotifier<MessageListState, ({String chatUUID, int subID})> {
  final List<StreamSubscription> _subscriptions = [];
  bool _isInitInProgress = false;
  List<MessageModel>? _indexedMessages;
  Map<String, MessageModel> _messageIndex = const {};

  /// O(1) lookup of a loaded message by id, cached for the current list.
  MessageModel? messageById(dynamic messageId) {
    final list = state.messages;
    if (!identical(_indexedMessages, list)) {
      _indexedMessages = list;
      final index = <String, MessageModel>{};
      for (final message in list) {
        index[message.id.toString()] = message;
      }
      _messageIndex = index;
    }
    return _messageIndex[messageId.toString()];
  }

  @override
  MessageListState build(({String chatUUID, int subID}) arg) {
    ref.onDispose(() {
      for (final sub in _subscriptions) {
        sub.cancel();
      }
      _subscriptions.clear();
    });

    _setupEventListeners();
    return const MessageListState();
  }

  void _setupEventListeners() {
    final bus = ref.read(eventBusProvider);

    _subscriptions.add(
      bus.on<MessageNewEvent>().listen((event) {
        final msg = event.message;
        if (msg['chatUUID'] == arg.chatUUID &&
            (msg['subID'] ?? 0) == arg.subID) {
          onNewMessage(msg);
        }
      }),
    );

    _subscriptions.add(bus.on<FileDownloadedEvent>().listen(onFileDownloaded));

    _subscriptions.add(
      bus.on<MessageFailedEvent>().listen((event) {
        onMessageFailed(event.tempId, event.error);
      }),
    );

    _subscriptions.add(
      bus.on<MessageUpdateEvent>().listen((event) {
        if (event.chatUUID == arg.chatUUID && event.subID == arg.subID) {
          onMessageUpdate(event.messageID, event.action, event.data);
        }
      }),
    );

    _subscriptions.add(
      bus.on<FavoriteMessageUpdateEvent>().listen((event) {
        if (event.chatUUID == arg.chatUUID && event.subID == arg.subID) {
          onMessageUpdate(event.messageID, event.action, event.data);
        }
      }),
    );
  }

  /// Initial load of messages for this channel from SQLite.
  Future<void> init({int limit = 50}) async {
    if (_isInitInProgress || state.historyLoaded) return;
    _isInitInProgress = true;
    state = state.copyWith(loading: true);

    try {
      final db = AppDatabase.instance;
      final rawMessages = await db.message.get.by.sub(
        arg.chatUUID,
        arg.subID,
        limit: limit,
      );

      final list = rawMessages.reversed
          .map((raw) => MessageModel.fromMap(raw))
          .toList();

      state = state.copyWith(
        messages: list,
        loading: false,
        hasMore: rawMessages.length >= limit,
        historyLoaded: true,
      );
    } catch (e) {
      AppLog.error(
        LogEvents.chatLoad,
        message: 'message store init failed',
        data: <String, Object?>{'chatUUID': arg.chatUUID},
        err: e,
      );
      state = state.copyWith(loading: false);
    } finally {
      _isInitInProgress = false;
    }
  }

  /// Loads older messages before the oldest current message.
  Future<void> loadMore({int limit = 50}) async {
    if (state.loading || !state.hasMore || state.messages.isEmpty) return;

    state = state.copyWith(loading: true);

    try {
      final oldestTime = state.messages.last.createdAt
          .toUtc()
          .toIso8601String();
      final db = AppDatabase.instance;
      final rawOlder = await db.message.get.by.sub(
        arg.chatUUID,
        arg.subID,
        limit: limit,
        beforeTime: oldestTime,
      );

      final older = rawOlder.map((raw) => MessageModel.fromMap(raw)).toList();

      state = state.copyWith(
        messages: [...state.messages, ...older],
        loading: false,
        hasMore: older.length >= limit,
      );
    } catch (e) {
      AppLog.warn(LogEvents.chatLoad, message: 'load more failed', err: e);
      state = state.copyWith(loading: false);
    }
  }

  /// Fetches a message by its ID: checks in-memory cache first, then SQLite.
  /// If retrieved from SQLite, it is added to the in-memory list so it can
  /// be scrolled to and rendered.
  Future<MessageModel?> fetchMessageById(dynamic messageId) async {
    final idStr = messageId.toString();
    final inMemory = messageById(idStr);
    if (inMemory != null) {
      return inMemory;
    }

    try {
      final db = AppDatabase.instance;
      final raw = await db.message.get.by.id(
        arg.chatUUID,
        arg.subID,
        messageId,
      );
      if (raw != null) {
        final model = MessageModel.fromMap(raw);
        if (messageById(idStr) == null) {
          state = state.copyWith(messages: [...state.messages, model]);
        }
        return model;
      }
    } catch (e) {
      AppLog.warn(
        LogEvents.chatLoad,
        message: 'message fetch failed',
        data: <String, Object?>{'messageID': messageId},
        err: e,
      );
    }
    return null;
  }

  void onNewMessage(Map<String, dynamic> raw) {
    final newMsg = MessageModel.fromMap(raw);
    final tempId = raw['tempId']?.toString();

    final index = state.messages.indexWhere(
      (m) =>
          m.id.toString() == newMsg.id.toString() ||
          (tempId != null && tempId.isNotEmpty && m.id.toString() == tempId),
    );

    if (index != -1) {
      final list = List<MessageModel>.from(state.messages);
      list[index] = newMsg;
      state = state.copyWith(messages: list);
    } else {
      state = state.copyWith(messages: [newMsg, ...state.messages]);
    }
  }

  void onFileDownloaded(FileDownloadedEvent event) {
    if (event.fileUUID.isEmpty || state.messages.isEmpty) return;

    var updatedAny = false;
    final messages = state.messages.map((message) {
      if (message.files.isEmpty) return message;

      var messageChanged = false;
      final files = message.files.map((file) {
        if (file['uuid'] != event.fileUUID) return file;

        final updated = Map<String, dynamic>.from(file);
        if (event.uri.isNotEmpty) {
          updated['uri'] = event.uri;
        }
        if (event.waveform != null && event.waveform!.isNotEmpty) {
          updated['waveform'] = List<double>.from(event.waveform!);
        }
        if (event.duration != null && event.duration! > 0) {
          updated['duration'] = event.duration;
        }
        messageChanged = true;
        return updated;
      }).toList();

      if (!messageChanged) return message;
      updatedAny = true;
      return message.copyWith(files: files);
    }).toList();

    if (updatedAny) {
      state = state.copyWith(messages: messages);
    }
  }

  void onMessageFailed(String tempId, String? error) {
    var changed = false;
    final updated = state.messages.map((m) {
      if (m.id.toString() == tempId && m.status != 'failed') {
        changed = true;
        return m.copyWith(status: 'failed');
      }
      return m;
    }).toList();
    if (changed) {
      state = state.copyWith(messages: updated);
    }
  }

  void onMessageUpdate(
    String messageID,
    String action,
    Map<String, dynamic> data,
  ) {
    final messages = state.messages;
    final updated = switch (action) {
      'delete' => applyMessageDelete(messages, messageID),
      'edit' => applyMessageEdit(messages, messageID, data),
      'pin_add' => applyMessagePin(messages, messageID, true),
      'pin_remove' => applyMessagePin(messages, messageID, false),
      'reaction_add' => applyReactionAdd(messages, messageID, data),
      'reaction_remove' => applyReactionRemove(messages, messageID, data),
      'favorite_add' => applyMessageFavorite(messages, messageID, true),
      'favorite_remove' => applyMessageFavorite(messages, messageID, false),
      'read' => applyMessageRead(messages, messageID, data),
      _ => null,
    };
    if (updated != null) {
      state = state.copyWith(messages: updated);
    }
  }

  void clear() {
    state = const MessageListState();
  }
}

/// Family provider that returns paginated messages for a specific
/// (chatUUID, subID).
final chatMessagesProvider =
    NotifierProvider.family<
      MessageListNotifier,
      MessageListState,
      ({String chatUUID, int subID})
    >(MessageListNotifier.new);
