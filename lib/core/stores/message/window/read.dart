part of '../../message_store.dart';

/// Read watermark queue for the message window.
mixin _MessageWindowRead on _MessageWindowBase {
  /// Advances the read watermark to [maxVisibleId], coalescing pending
  /// targets while one request is in flight.
  Future<void> markVisibleUpTo({
    required int maxVisibleId,
    required String localUserUUID,
    bool Function()? isStillActive,
  }) async {
    if (maxVisibleId <= _lastMarkedId) return;
    _readUserUUID = localUserUUID;

    if (_readInFlight) {
      final pending = _pendingReadTarget;
      if (pending == null || maxVisibleId > pending) {
        _pendingReadTarget = maxVisibleId;
      }
      return;
    }

    _readInFlight = true;
    // Only clear/dispose start a new read epoch.
    final epoch = _readEpoch;
    var target = maxVisibleId;
    try {
      while (true) {
        final ok = await MessageReadService.instance.markUpTo(
          chatUUID: arg.chatUUID,
          subID: arg.subID,
          localUserUUID: localUserUUID,
          messageID: target,
          isStillActive: isStillActive,
        );
        if (epoch != _readEpoch) break;
        if (!ok) {
          final pending = _pendingReadTarget;
          if (pending != null &&
              pending > target &&
              (isStillActive == null || isStillActive())) {
            _pendingReadTarget = null;
            target = pending;
            continue;
          }
          break;
        }

        final previousUnread = state.unreadCount;
        var newly = _countNewlyMarked(localUserUUID, _lastMarkedId, target);
        var nextFirstUnread = state.firstUnreadId;
        var nextUnread = (previousUnread - newly).clamp(0, previousUnread);
        try {
          final position = await _db.message.read.getReadPosition(
            arg.chatUUID,
            arg.subID,
            localUserUUID,
          );
          if (epoch != _readEpoch) break;
          nextFirstUnread = position.firstUnreadId > 0
              ? position.firstUnreadId
              : null;
          nextUnread = position.unreadCount;
          newly = previousUnread - position.unreadCount;
          if (newly < 0) newly = 0;
        } catch (e) {
          AppLog.warn(
            LogEvents.chatLoad,
            message: 'read position refresh failed',
            data: <String, Object?>{'chatUUID': arg.chatUUID},
            err: e,
          );
        }
        _lastMarkedId = target;
        _readStateSeq++;
        state = state.copyWith(
          firstUnreadId: nextFirstUnread,
          unreadCount: nextUnread,
        );
        ref
            .read(chatListProvider.notifier)
            .applyRead(arg.chatUUID, arg.subID, target, newly);

        final pending = _pendingReadTarget;
        _pendingReadTarget = null;
        if (pending == null || pending <= target) break;
        if (isStillActive != null && !isStillActive()) break;
        target = pending;
      }
    } finally {
      _readInFlight = false;
      _pendingReadTarget = null;
    }
  }

  int _countNewlyMarked(String localUserUUID, int prevId, int targetId) {
    var count = 0;
    for (final m in state.messages) {
      if (m.userUUID == localUserUUID) continue;
      final id = int.tryParse(m.id.toString()) ?? 0;
      if (id > prevId && id <= targetId) count++;
    }
    return count;
  }
}
