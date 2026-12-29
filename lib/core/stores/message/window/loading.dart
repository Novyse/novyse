part of '../../message_store.dart';

/// Page loading and jumps for the message window.
mixin _MessageWindowLoading on _MessageWindowBase {
  /// Initial load: latest page plus the read position, in parallel.
  Future<void> init({int? limit}) async {
    if (_isInitInProgress || state.historyLoaded) return;
    _isInitInProgress = true;
    final gen = ++_generation;
    state = state.copyWith(
      loading: true,
      initialPhase: MessageLoadPhase.loading,
    );

    final userUUID = ref.read(userStoreProvider).localUserUUID;
    _readUserUUID = userUUID;
    final pageSize = limit ?? _config.pageSize;

    try {
      final db = _db;
      final pageFuture = db.message.paging.latest(
        arg.chatUUID,
        arg.subID,
        limit: pageSize,
      );
      final readFuture = _loadReadPosition(userUUID);
      final page = await pageFuture;
      final read = await readFuture;
      if (gen != _generation) return;

      final messages = _newestFirst(page);
      _olderCursor = page.olderCursor;
      _newerCursor = page.newerCursor;
      _lastMarkedId = read.watermark;

      state = state.copyWith(
        messages: messages,
        loading: false,
        hasMore: page.hasOlder,
        hasNewer: false,
        historyLoaded: true,
        initialPhase: messages.isEmpty
            ? MessageLoadPhase.empty
            : MessageLoadPhase.ready,
        olderStatus: MessageEdgeStatus.idle,
        newerStatus: MessageEdgeStatus.idle,
        firstUnreadId: read.firstUnreadId > 0 ? read.firstUnreadId : null,
        unreadCount: read.unreadCount,
        anchorId: null,
      );
    } catch (e) {
      if (gen != _generation) return;
      AppLog.error(
        LogEvents.chatLoad,
        message: 'message store init failed',
        data: <String, Object?>{'chatUUID': arg.chatUUID},
        err: e,
      );
      state = state.copyWith(
        loading: false,
        initialPhase: MessageLoadPhase.error,
      );
    } finally {
      _isInitInProgress = false;
    }
  }

  Future<({int firstUnreadId, int watermark, int unreadCount})>
  _loadReadPosition(String userUUID) async {
    if (userUUID.isEmpty) {
      return (watermark: 0, firstUnreadId: 0, unreadCount: 0);
    }
    try {
      return await _db.message.read.getReadPosition(
        arg.chatUUID,
        arg.subID,
        userUUID,
      );
    } catch (e) {
      AppLog.warn(
        LogEvents.chatLoad,
        message: 'read position load failed',
        data: <String, Object?>{'chatUUID': arg.chatUUID},
        err: e,
      );
      return (watermark: 0, firstUnreadId: 0, unreadCount: 0);
    }
  }

  /// Loads one page older than the current oldest message.
  Future<void> loadOlder({int? limit}) async {
    final cursor = _olderCursor;
    if (_replacingWindow ||
        state.olderStatus == MessageEdgeStatus.loading ||
        !state.hasMore ||
        cursor == null) {
      return;
    }
    final gen = _generation;
    state = state.copyWith(
      loading: true,
      olderStatus: MessageEdgeStatus.loading,
    );
    try {
      final page = await _db.message.paging.before(
        arg.chatUUID,
        arg.subID,
        before: cursor,
        limit: limit ?? _config.pageSize,
      );
      if (gen != _generation) return;

      _olderCursor = page.olderCursor ?? _olderCursor;
      final merged = appendOlderPage(state.messages, _newestFirst(page));
      state = state.copyWith(
        messages: merged,
        loading: false,
        hasMore: page.hasOlder,
        olderStatus: MessageEdgeStatus.idle,
        initialPhase: merged.isEmpty
            ? MessageLoadPhase.empty
            : MessageLoadPhase.ready,
      );
    } catch (e) {
      if (gen != _generation) return;
      AppLog.warn(LogEvents.chatLoad, message: 'load older failed', err: e);
      state = state.copyWith(
        loading: false,
        olderStatus: MessageEdgeStatus.error,
      );
    }
  }

  /// Legacy name for [loadOlder].
  Future<void> loadMore({int? limit}) => loadOlder(limit: limit);

  /// Loads one page newer than the current newest message (after `jumpTo`).
  Future<void> loadNewer({int? limit}) async {
    final cursor = _newerCursor;
    if (_replacingWindow ||
        state.newerStatus == MessageEdgeStatus.loading ||
        !state.hasNewer ||
        state.messages.isEmpty ||
        cursor == null) {
      return;
    }
    final gen = _generation;
    state = state.copyWith(
      loading: true,
      newerStatus: MessageEdgeStatus.loading,
    );
    try {
      final page = await _db.message.paging.after(
        arg.chatUUID,
        arg.subID,
        after: cursor,
        limit: limit ?? _config.pageSize,
      );
      if (gen != _generation) return;

      _newerCursor = page.newerCursor ?? _newerCursor;
      state = state.copyWith(
        messages: prependNewerPage(state.messages, _newestFirst(page)),
        loading: false,
        hasNewer: page.hasNewer,
        newerStatus: MessageEdgeStatus.idle,
      );
    } catch (e) {
      if (gen != _generation) return;
      AppLog.warn(LogEvents.chatLoad, message: 'load newer failed', err: e);
      state = state.copyWith(
        loading: false,
        newerStatus: MessageEdgeStatus.error,
      );
    }
  }

  /// Replaces the window with a contiguous page around [messageId].
  Future<bool> jumpTo(dynamic messageId) async {
    if (messageById(messageId) != null) return true;
    final gen = ++_generation;
    _replacingWindow = true;
    final config = _config;
    state = state.copyWith(
      loading: true,
      olderStatus: MessageEdgeStatus.idle,
      newerStatus: MessageEdgeStatus.idle,
    );
    try {
      final page = await _db.message.paging.around(
        arg.chatUUID,
        arg.subID,
        messageId: messageId,
        before: config.aroundBefore,
        after: config.aroundAfter,
      );
      if (gen != _generation) return false;
      if (page.messages.isEmpty) {
        state = state.copyWith(loading: false);
        return false;
      }
      _olderCursor = page.olderCursor;
      _newerCursor = page.newerCursor;
      state = state.copyWith(
        messages: _newestFirst(page),
        loading: false,
        hasMore: page.hasOlder,
        hasNewer: page.hasNewer,
        historyLoaded: true,
        initialPhase: MessageLoadPhase.ready,
        olderStatus: MessageEdgeStatus.idle,
        newerStatus: MessageEdgeStatus.idle,
        anchorId: messageId,
      );
      return true;
    } catch (e) {
      if (gen != _generation) return false;
      AppLog.warn(
        LogEvents.chatLoad,
        message: 'jump to message failed',
        err: e,
      );
      state = state.copyWith(loading: false);
      return false;
    } finally {
      if (gen == _generation) _replacingWindow = false;
    }
  }

  /// Replaces the window with the latest page.
  Future<bool> jumpToLatest({int? limit}) async {
    final gen = ++_generation;
    _replacingWindow = true;
    state = state.copyWith(
      loading: true,
      olderStatus: MessageEdgeStatus.idle,
      newerStatus: MessageEdgeStatus.idle,
    );
    try {
      final page = await _db.message.paging.latest(
        arg.chatUUID,
        arg.subID,
        limit: limit ?? _config.pageSize,
      );
      if (gen != _generation) return false;
      final messages = _newestFirst(page);
      _olderCursor = page.olderCursor;
      _newerCursor = page.newerCursor;
      state = state.copyWith(
        messages: messages,
        loading: false,
        hasMore: page.hasOlder,
        hasNewer: false,
        historyLoaded: true,
        initialPhase: messages.isEmpty
            ? MessageLoadPhase.empty
            : MessageLoadPhase.ready,
        olderStatus: MessageEdgeStatus.idle,
        newerStatus: MessageEdgeStatus.idle,
        anchorId: null,
      );
      return true;
    } catch (e) {
      if (gen != _generation) return false;
      AppLog.warn(LogEvents.chatLoad, message: 'jump to latest failed', err: e);
      state = state.copyWith(loading: false);
      return false;
    } finally {
      if (gen == _generation) _replacingWindow = false;
    }
  }

  /// Looks up a message without changing the loaded window.
  Future<MessageModel?> fetchMessageById(dynamic messageId) async {
    final key = messageId.toString();
    final inMemory = messageById(key) ?? _lookupCache[key];
    if (inMemory != null) return inMemory;
    try {
      final raw = await _db.message.get.by.id(
        arg.chatUUID,
        arg.subID,
        messageId,
      );
      if (raw == null) return null;
      final message = MessageModel.fromMap(raw);
      if (_lookupCache.length >= 200) {
        _lookupCache.remove(_lookupCache.keys.first);
      }
      _lookupCache[key] = message;
      return message;
    } catch (e) {
      AppLog.warn(
        LogEvents.chatLoad,
        message: 'message fetch failed',
        data: <String, Object?>{'messageID': messageId},
        err: e,
      );
      return null;
    }
  }
}
