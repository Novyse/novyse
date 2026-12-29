import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/chat/message_read_service.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_list_state.dart';
import 'package:novyse/core/stores/message/message_model.dart';
import 'package:novyse/core/stores/message/message_update_handlers.dart';
import 'package:novyse/core/stores/message/window/merge.dart';
import 'package:novyse/core/stores/user/user_store.dart';

export 'package:novyse/core/stores/message/message_list_state.dart';
export 'package:novyse/core/stores/message/message_model.dart';

part 'window/loading.dart';part 'window/events.dart';part 'window/read.dart';
/// Shared state of [MessageListNotifier]; parts: `window/loading.dart`,
/// `window/events.dart`, `window/read.dart`.
mixin _MessageWindowBase
    on FamilyNotifier<MessageListState, ({String chatUUID, int subID})> {
  final List<StreamSubscription> _subscriptions = [];
  bool _isInitInProgress = false;
  bool _replacingWindow = false;
  List<MessageModel>? _indexedMessages;
  Map<String, MessageModel> _messageIndex = const {};

  MessageCursor? _olderCursor;
  MessageCursor? _newerCursor;
  int _generation = 0;
  int _readEpoch = 0;
  int _readStateSeq = 0;
  int _lastMarkedId = 0;
  String _readUserUUID = '';
  bool _readInFlight = false;
  int? _pendingReadTarget;
  final Map<String, MessageModel> _lookupCache = {};

  AppDatabase get _db => ref.read(databaseProvider);
  MessageLoadingConfig get _config => ref.read(messageLoadingConfigProvider);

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

  /// Database pages are chronological (oldest-first); the window keeps
  /// messages newest-first for the reversed ListView.
  List<MessageModel> _newestFirst(MessagePage page) =>
      page.messages.reversed.map(MessageModel.fromMap).toList();
}

/// Holds one contiguous newest-first window for a (chatUUID, subID) pair.
class MessageListNotifier
    extends FamilyNotifier<MessageListState, ({String chatUUID, int subID})>
    with
        _MessageWindowBase,
        _MessageWindowLoading,
        _MessageWindowEvents,
        _MessageWindowRead {
  @override
  MessageListState build(({String chatUUID, int subID}) arg) {
    ref.onDispose(() {
      _generation++;
      _readEpoch++;
      for (final sub in _subscriptions) {
        sub.cancel();
      }
      _subscriptions.clear();
    });

    _setupEventListeners();
    return const MessageListState();
  }

  void clear() {
    _generation++;
    _readEpoch++;
    _readStateSeq++;
    _isInitInProgress = false;
    _replacingWindow = false;
    _readInFlight = false;
    _olderCursor = null;
    _newerCursor = null;
    _lastMarkedId = 0;
    _pendingReadTarget = null;
    _lookupCache.clear();
    state = const MessageListState();
  }
}

/// Provides the message window for a (chatUUID, subID) pair.
final chatMessagesProvider =
    NotifierProvider.family<
      MessageListNotifier,
      MessageListState,
      ({String chatUUID, int subID})
    >(MessageListNotifier.new);

/// Standalone lookup of one message without changing the window.
final messageLookupProvider = FutureProvider.autoDispose
    .family<MessageModel?, ({String chatUUID, int subID, String messageID})>((
      ref,
      key,
    ) async {
      final db = ref.watch(databaseProvider);
      final raw = await db.message.get.by.id(
        key.chatUUID,
        key.subID,
        key.messageID,
      );
      return raw == null ? null : MessageModel.fromMap(raw);
    });
