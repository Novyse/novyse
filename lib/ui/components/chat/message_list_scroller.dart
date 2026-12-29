import 'dart:async' show Timer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';

/// Highlight and jump-to-message scrolling for the message list.
mixin MessageListScroller<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  String get chatUUID;
  int get subID;
  dynamic get highlightedMessageId;
  Map<String, BuildContext> get itemContexts;
  bool get anchoring;
  set anchoring(bool value);
  ScrollController get effectiveController;

  int _scrollToken = 0;
  int _targetRequest = 0;
  int _scrollAttempts = 0;
  String? _pendingScrollId;
  int? _pendingScrollIndex;
  bool _didJumpEstimate = false;

  dynamic _jumpHighlightedMessageId;
  int? _jumpRangeStart;
  int? _jumpRangeEnd;
  Timer? _jumpHighlightTimer;

  @override
  void dispose() {
    _jumpHighlightTimer?.cancel();
    super.dispose();
  }

  /// Cancels pending jumps and clears the highlight, e.g. on chat switch.
  void resetScrollTarget() {
    _targetRequest++;
    _scrollToken++;
    _scrollAttempts = 0;
    _pendingScrollId = null;
    _pendingScrollIndex = null;
    _didJumpEstimate = false;
    _jumpHighlightTimer?.cancel();
    _jumpHighlightTimer = null;
    _jumpHighlightedMessageId = null;
    _jumpRangeStart = null;
    _jumpRangeEnd = null;
    anchoring = false;
  }

  /// Loads the target around the anchor, scrolls to it and highlights it.
  Future<void> handleScrollTarget(
    String id, {
    int? rangeStart,
    int? rangeEnd,
  }) async {
    final request = ++_targetRequest;
    final chat = chatUUID;
    final sub = subID;
    final provider = chatMessagesProvider((chatUUID: chat, subID: sub));
    final notifier = ref.read(provider.notifier);
    final wasLoaded = ref
        .read(provider)
        .messages
        .any((m) => m.id.toString() == id);
    anchoring = true;
    final jumped = await notifier.jumpTo(id);
    if (!mounted ||
        request != _targetRequest ||
        chatUUID != chat ||
        subID != sub) {
      return;
    }
    ref.read(activeChatProvider.notifier).clearScrollTarget();
    if (!jumped) {
      anchoring = false;
      return;
    }
    if (!wasLoaded) {
      // Fresh around-window: reset to the bottom edge so the anchor row is
      // built, then scroll to it.
      final controller = effectiveController;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            request != _targetRequest ||
            chatUUID != chat ||
            subID != sub) {
          return;
        }
        if (controller.hasClients) {
          controller.jumpTo(controller.position.minScrollExtent);
        }
        _jumpToMessage(id, rangeStart: rangeStart, rangeEnd: rangeEnd);
      });
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    _jumpToMessage(id, rangeStart: rangeStart, rangeEnd: rangeEnd);
  }

  void _jumpToMessage(dynamic messageId, {int? rangeStart, int? rangeEnd}) {
    _jumpHighlightTimer?.cancel();
    setState(() {
      _jumpHighlightedMessageId = messageId;
      _jumpRangeStart = rangeStart;
      _jumpRangeEnd = rangeEnd;
    });
    anchoring = true;
    _startScrollTo(messageId.toString());

    final duration = ref.read(messageLoadingConfigProvider).highlightDuration;
    _jumpHighlightTimer = Timer(duration, () {
      if (!mounted) return;
      anchoring = false;
      setState(() {
        _jumpHighlightedMessageId = null;
        _jumpRangeStart = null;
        _jumpRangeEnd = null;
      });
    });
  }

  /// Scrolls to a message highlighted by the parent widget.
  void scrollToHighlighted() {
    if (highlightedMessageId == null) return;
    _startScrollTo(highlightedMessageId.toString());
  }

  void _startScrollTo(String targetId) {
    final token = ++_scrollToken;
    _scrollAttempts = 0;
    _pendingScrollId = targetId;
    _pendingScrollIndex = ref
        .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)))
        .messages
        .indexWhere((m) => m.id.toString() == targetId);
    _didJumpEstimate = false;
    _attemptScrollTo(targetId, token);
  }

  void _attemptScrollTo(String targetId, int token) {
    if (!mounted || token != _scrollToken) return;
    final itemContext = itemContexts[targetId];
    if (itemContext != null && itemContext.mounted) {
      try {
        final duration = ref
            .read(messageLoadingConfigProvider)
            .jumpScrollDuration;
        Scrollable.ensureVisible(
          itemContext,
          duration: duration,
          curve: Curves.easeInOut,
          alignment: 0.5,
        ).whenComplete(() {
          if (mounted && token == _scrollToken) anchoring = false;
        });
        return;
      } catch (_) {
        // Fall through to a bounded post-frame retry.
      }
    }

    final index = _pendingScrollIndex;
    final maxAttempts = index != null && index >= 0 ? 8 : 6;
    if (_scrollAttempts >= maxAttempts) {
      anchoring = false;
      return;
    }
    _scrollAttempts++;

    // A loaded target far away is not built by the lazy list yet. Jump once
    // near its estimated offset; ensureVisible finishes the job next frame.
    if (!_didJumpEstimate && index != null && index >= 0) {
      _didJumpEstimate = true;
      final controller = effectiveController;
      if (controller.hasClients) {
        final position = controller.position;
        final messages = ref
            .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)))
            .messages;
        if (messages.isNotEmpty) {
          final estimated = position.maxScrollExtent * index / messages.length;
          controller.jumpTo(
            estimated.clamp(position.minScrollExtent, position.maxScrollExtent),
          );
        }
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (targetId != _pendingScrollId) return;
      if (token == _scrollToken) _attemptScrollTo(targetId, token);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Highlight state read by the item builder. Null when inactive.
  dynamic get jumpHighlightedMessageId => _jumpHighlightedMessageId;
  int? get jumpRangeStart => _jumpRangeStart;
  int? get jumpRangeEnd => _jumpRangeEnd;
}
