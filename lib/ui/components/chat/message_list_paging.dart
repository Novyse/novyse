part of 'message_list.dart';

/// Scroll pagination, unread/latest controls and reading position.
mixin _MessageListPaging on ConsumerState<MessageList> {
  String get chatUUID;
  int get subID;
  bool get anchoring;
  set anchoring(bool value);
  ScrollController get effectiveController;
  Future<void> markVisibleAsRead(String chatUUID, int subID);
  void dismissUnreadDivider();

  bool _showScrollToBottom = false;
  bool _scrollToBottomSyncScheduled = false;
  bool _newerLoadArmed = false;
  int _listEpoch = 0;
  int? _lastOlderCheckCount;

  void _resetPaging() {
    anchoring = false;
    _showScrollToBottom = false;
    _newerLoadArmed = false;
    _listEpoch++;
    _lastOlderCheckCount = null;
  }

  double _clampedPixels(ScrollPosition position) =>
      position.pixels.clamp(position.minScrollExtent, position.maxScrollExtent);

  bool get _isNearBottom {
    final controller = effectiveController;
    if (!controller.hasClients) return true;
    return _clampedPixels(controller.position) <=
        ref.read(messageLoadingConfigProvider).nearBottomPixels;
  }

  bool get _shouldShowScrollToBottom {
    final controller = effectiveController;
    if (!controller.hasClients) return false;
    return _clampedPixels(controller.position) >
        ref.read(messageLoadingConfigProvider).scrollToBottomThreshold;
  }

  void _updateScrollToBottom() {
    if (!mounted) return;
    final shouldShow = _shouldShowScrollToBottom;
    if (_showScrollToBottom == shouldShow) return;
    setState(() => _showScrollToBottom = shouldShow);
  }

  void _scheduleScrollToBottomSync() {
    if (_scrollToBottomSyncScheduled) return;
    _scrollToBottomSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottomSyncScheduled = false;
      _updateScrollToBottom();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _animateToBottom() {
    final epoch = _listEpoch;
    final chat = chatUUID;
    final sub = subID;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _listEpoch || chatUUID != chat || subID != sub) {
        return;
      }
      final controller = effectiveController;
      if (!controller.hasClients) return;
      final target = controller.position.minScrollExtent;
      if ((controller.position.pixels - target).abs() < 0.5) return;
      unawaited(
        controller.animateTo(
          target,
          duration: ref.read(messageLoadingConfigProvider).bottomScrollDuration,
          curve: Curves.easeOut,
        ),
      );
    });
  }

  Future<void> _loadNewerPreservingPosition() async {
    final epoch = _listEpoch;
    final chat = chatUUID;
    final sub = subID;
    final provider = chatMessagesProvider((chatUUID: chat, subID: sub));
    final notifier = ref.read(provider.notifier);
    final controller = effectiveController;
    final hasPosition = controller.hasClients;
    final oldPixels = hasPosition ? controller.position.pixels : null;
    final oldMax = hasPosition ? controller.position.maxScrollExtent : null;

    await notifier.loadNewer();
    if (!mounted ||
        oldPixels == null ||
        oldMax == null ||
        epoch != _listEpoch ||
        chatUUID != chat ||
        subID != sub) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _listEpoch || chatUUID != chat || subID != sub) {
        return;
      }
      final c = effectiveController;
      if (!c.hasClients) return;
      final delta = c.position.maxScrollExtent - oldMax;
      if (delta <= 0) return;
      final target = (oldPixels + delta).clamp(
        c.position.minScrollExtent,
        c.position.maxScrollExtent,
      );
      c.jumpTo(target);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _goToLatest() async {
    final epoch = _listEpoch;
    final chat = chatUUID;
    final sub = subID;
    final provider = chatMessagesProvider((chatUUID: chat, subID: sub));
    final notifier = ref.read(provider.notifier);
    anchoring = true;
    if (ref.read(provider).hasNewer) {
      await notifier.jumpToLatest();
    }
    if (!mounted || epoch != _listEpoch || chatUUID != chat || subID != sub) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _listEpoch || chatUUID != chat || subID != sub) {
        return;
      }
      final controller = effectiveController;
      if (controller.hasClients) {
        controller.jumpTo(controller.position.minScrollExtent);
      }
      anchoring = false;
      _updateScrollToBottom();
      unawaited(markVisibleAsRead(chat, sub));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _checkOlderEdge({ScrollMetrics? metrics, MessageListState? state}) {
    final chat = chatUUID;
    final sub = subID;
    final provider = chatMessagesProvider((chatUUID: chat, subID: sub));
    final MessageListState snapshot = state ?? ref.read(provider);
    if (!snapshot.hasMore ||
        snapshot.olderStatus != MessageEdgeStatus.idle ||
        snapshot.messages.isEmpty) {
      return;
    }
    final controller = effectiveController;
    if (!controller.hasClients) return;
    final position = metrics ?? controller.position;
    final config = ref.read(messageLoadingConfigProvider);
    if (position.pixels < position.maxScrollExtent - config.prefetchPixels) {
      return;
    }
    unawaited(ref.read(provider.notifier).loadOlder());
  }

  void _scheduleOlderEdgeCheck(int messageCount) {
    if (_lastOlderCheckCount == messageCount) return;
    _lastOlderCheckCount = messageCount;
    final epoch = _listEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _listEpoch) return;
      _updateScrollToBottom();
      _checkOlderEdge();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _handleScrollPagination(ScrollNotification notification) {
    final provider = chatMessagesProvider((
      chatUUID: widget.chatUUID,
      subID: widget.subID,
    ));
    final state = ref.read(provider);
    _scheduleScrollToBottomSync();

    if (notification is ScrollUpdateNotification &&
        (notification.dragDetails != null ||
            notification.scrollDelta != null)) {
      _newerLoadArmed = true;
    } else if (notification is UserScrollNotification) {
      _newerLoadArmed = true;
    }

    if (notification is! ScrollUpdateNotification &&
        notification is! ScrollEndNotification) {
      return;
    }

    _checkOlderEdge(metrics: notification.metrics, state: state);

    final config = ref.read(messageLoadingConfigProvider);
    if (state.hasNewer &&
        state.newerStatus == MessageEdgeStatus.idle &&
        _newerLoadArmed &&
        !anchoring &&
        notification.metrics.pixels <= config.prefetchPixels) {
      _newerLoadArmed = false;
      unawaited(_loadNewerPreservingPosition());
    }
  }

  void _listenToMessageEvents() {
    final chat = widget.chatUUID;
    final sub = widget.subID;
    final epoch = _listEpoch;
    final provider = chatMessagesProvider((chatUUID: chat, subID: sub));

    ref.listen<int>(provider.select((state) => state.newMessageVersion), (
      previous,
      next,
    ) {
      if (next == previous) return;
      if (!mounted || epoch != _listEpoch) return;
      final newest = ref.read(provider).messages.firstOrNull;
      final local = ref.read(userStoreProvider.select((s) => s.localUserUUID));
      final wasNearBottom = _isNearBottom;
      final isOwn =
          local.isNotEmpty && newest != null && newest.userUUID == local;
      if (isOwn) {
        dismissUnreadDivider();
        _animateToBottom();
      } else if (!wasNearBottom) {
        final controller = effectiveController;
        final oldPixels = controller.hasClients
            ? controller.position.pixels
            : null;
        final oldMax = controller.hasClients
            ? controller.position.maxScrollExtent
            : null;
        if (oldPixels != null && oldMax != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                epoch != _listEpoch ||
                chatUUID != chat ||
                subID != sub) {
              return;
            }
            final c = effectiveController;
            if (!c.hasClients) return;
            final delta = c.position.maxScrollExtent - oldMax;
            if (delta <= 0) return;
            final target = (oldPixels + delta).clamp(
              c.position.minScrollExtent,
              c.position.maxScrollExtent,
            );
            c.jumpTo(target);
          });
          WidgetsBinding.instance.scheduleFrame();
        }
      } else {
        _animateToBottom();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            epoch != _listEpoch ||
            chatUUID != chat ||
            subID != sub) {
          return;
        }
        unawaited(markVisibleAsRead(chat, sub));
      });
      WidgetsBinding.instance.scheduleFrame();
    });

    ref.listen<String?>(
      provider.select(
        (state) =>
            state.messages.isEmpty ? null : state.messages.first.id.toString(),
      ),
      (previous, next) {
        if (next == null || next == previous) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              epoch != _listEpoch ||
              chatUUID != chat ||
              subID != sub) {
            return;
          }
          unawaited(markVisibleAsRead(chat, sub));
          _updateScrollToBottom();
          _checkOlderEdge();
        });
        WidgetsBinding.instance.scheduleFrame();
      },
    );
  }
}
