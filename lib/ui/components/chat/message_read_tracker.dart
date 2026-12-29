import 'dart:async' show Timer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

/// Visibility tracking for read receipts.
///
/// This mixin only measures which incoming rows are on screen and checks
/// that this list is the active visible chat. Watermark, in-flight requests,
/// badge updates and persistence live in `MessageListNotifier`.
mixin MessageReadTracker<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String get chatUUID;
  int get subID;
  Map<String, BuildContext> get itemContexts;

  /// True while a jump/scroll target is still being positioned; read marking
  /// is suppressed until the list settles there.
  bool anchoring = false;

  Timer? _visibleMarkTimer;
  final GlobalKey _listKey = GlobalKey();

  /// Key of the list itself, used to measure the viewport.
  GlobalKey get listKey => _listKey;

  /// Oldest unread message id from the window state, if any.
  int? get firstUnreadId => ref
      .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)))
      .firstUnreadId;

  @override
  void dispose() {
    _visibleMarkTimer?.cancel();
    super.dispose();
  }

  /// Cancels a pending read pass after a chat or sub change.
  void resetReadTracking() {
    _visibleMarkTimer?.cancel();
    _visibleMarkTimer = null;
  }

  /// Schedules a visibility pass when scrolling settles.
  bool onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollEndNotification) {
      _visibleMarkTimer?.cancel();
      final debounce = ref.read(messageLoadingConfigProvider).readDebounce;
      _visibleMarkTimer = Timer(debounce, () {
        if (mounted) markVisibleAsRead(chatUUID, subID);
      });
    }
    return false;
  }

  /// Greatest incoming message id currently displayed on screen.
  /// Only the mounted rows are inspected (typically the viewport plus cache),
  /// never the whole loaded history; partially visible items count as shown.
  int _maxVisibleIncomingId(String localUserUUID) {
    final listBox = _listKey.currentContext?.findRenderObject() as RenderBox?;
    if (listBox == null || !listBox.attached) return 0;
    final viewHeight = listBox.size.height;
    if (viewHeight <= 0) return 0;
    final notifier = ref.read(
      chatMessagesProvider((chatUUID: chatUUID, subID: subID)).notifier,
    );
    var maxId = 0;
    for (final entry in itemContexts.entries) {
      final id = int.tryParse(entry.key) ?? 0;
      if (id <= maxId) continue;
      final m = notifier.messageById(entry.key);
      if (m == null || m.userUUID == localUserUUID) continue;
      final itemContext = entry.value;
      if (!itemContext.mounted) continue;
      try {
        final box = itemContext.findRenderObject() as RenderBox?;
        if (box == null || !box.attached) continue;
        final top = box.localToGlobal(Offset.zero, ancestor: listBox).dy;
        if (top < viewHeight && top + box.size.height > 0) maxId = id;
      } catch (_) {
        continue;
      }
    }
    return maxId;
  }

  /// Whether this list is the currently visible chat view.
  bool _isVisibleChat(String chatUUID, int subID) {
    if (!mounted || this.chatUUID != chatUUID || this.subID != subID) {
      return false;
    }
    // A stacked route or a background app must never mark anything as read.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }
    final activeChat = ref.read(activeChatProvider);
    return activeChat.selectedChatUUID == chatUUID &&
        activeChat.selectedSub == subID;
  }

  void dismissUnreadDivider() {
    ref
        .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)).notifier)
        .dismissUnreadDivider();
  }

  /// Marks exactly what is on screen: advances the watermark to the greatest
  /// visible incoming message, never to messages the user hasn't seen.
  /// Suppressed while the jump/highlight scroll is still landing.
  Future<void> markVisibleAsRead(String chatUUID, int subID) async {
    if (anchoring) return;
    if (!_isVisibleChat(chatUUID, subID)) return;
    final localUserUUID = ref.read(
      userStoreProvider.select((s) => s.localUserUUID),
    );
    if (localUserUUID.isEmpty) return;
    final maxVisible = _maxVisibleIncomingId(localUserUUID);
    if (maxVisible <= 0) return;
    await ref
        .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)).notifier)
        .markVisibleUpTo(
          maxVisibleId: maxVisible,
          localUserUUID: localUserUUID,
          isStillActive: () => _isVisibleChat(chatUUID, subID),
        );
  }
}
