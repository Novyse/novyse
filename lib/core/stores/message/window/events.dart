part of '../../message_store.dart';

/// Realtime event handling and new-message reducer for the window.
mixin _MessageWindowEvents on _MessageWindowBase, _MessageWindowLoading {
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

  void onNewMessage(Map<String, dynamic> raw) {
    final newMsg = MessageModel.fromMap(raw);
    final tempId = raw['tempId']?.toString();
    _lookupCache.remove(newMsg.id.toString());
    if (tempId != null) _lookupCache.remove(tempId);

    final index = state.messages.indexWhere(
      (m) =>
          m.id.toString() == newMsg.id.toString() ||
          (tempId != null && tempId.isNotEmpty && m.id.toString() == tempId),
    );

    if (index != -1) {
      final list = List<MessageModel>.from(state.messages);
      final previousFirstId = index == 0 ? list[index].id.toString() : null;
      list[index] = newMsg;
      final replacedFirst =
          previousFirstId != null && previousFirstId != newMsg.id.toString();
      state = state.copyWith(
        messages: list,
        newMessageVersion: replacedFirst
            ? state.newMessageVersion + 1
            : state.newMessageVersion,
      );
      return;
    }

    // Old window: the latest jump fetches the newest page.
    if (state.hasNewer) {
      if (newMsg.userUUID.isNotEmpty && newMsg.userUUID == _readUserUUID) {
        unawaited(_jumpToLatestAfterOwnMessage());
        return;
      }
      final id = int.tryParse(newMsg.id.toString());
      if (_readUserUUID.isNotEmpty &&
          newMsg.userUUID.isNotEmpty &&
          id != null &&
          id > _lastMarkedId) {
        state = state.copyWith(
          unreadCount: state.unreadCount + 1,
          firstUnreadId: _minUnreadId(state.firstUnreadId, id),
        );
      }
      return;
    }

    state = state.copyWith(
      messages: [newMsg, ...state.messages],
      newMessageVersion: state.newMessageVersion + 1,
    );
  }

  Future<void> _jumpToLatestAfterOwnMessage() async {
    final gen = _generation;
    final ok = await jumpToLatest();
    if (!ok || _generation != gen + 1) return;
    state = state.copyWith(newMessageVersion: state.newMessageVersion + 1);
  }

  int? _minUnreadId(int? current, int id) =>
      current == null || id < current ? id : current;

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
    _lookupCache.remove(messageID);
    if (updated != null) {
      final empty = updated.isEmpty && !state.hasMore;
      state = state.copyWith(
        messages: updated,
        initialPhase: empty ? MessageLoadPhase.empty : null,
      );
    }
    if (action == 'delete') {
      _onMessageDeleted(messageID);
    }
  }

  void _onMessageDeleted(String deletedId) {
    final wasAnchor = state.anchorId?.toString() == deletedId;
    if (wasAnchor) {
      state = state.copyWith(anchorId: null);
    }

    if (_readUserUUID.isEmpty) return;
    unawaited(_refreshReadPosition());
  }

  Future<void> _refreshReadPosition() async {
    final epoch = _readEpoch;
    final seq = ++_readStateSeq;
    try {
      final pos = await _db.message.read.getReadPosition(
        arg.chatUUID,
        arg.subID,
        _readUserUUID,
      );
      if (epoch != _readEpoch || seq != _readStateSeq) return;
      state = state.copyWith(
        firstUnreadId: pos.firstUnreadId > 0 ? pos.firstUnreadId : null,
        unreadCount: pos.unreadCount,
      );
    } catch (e) {
      AppLog.warn(
        LogEvents.chatLoad,
        message: 'read position refresh failed',
        data: <String, Object?>{'chatUUID': arg.chatUUID},
        err: e,
      );
    }
  }

  void dismissUnreadDivider() {
    if (state.firstUnreadId == null) return;
    state = state.copyWith(firstUnreadId: null);
  }
}
