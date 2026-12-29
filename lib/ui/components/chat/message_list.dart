import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_permission_helpers.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/action_menu/message_action_menu.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message_list_date_format.dart';
import 'package:novyse/ui/components/chat/message_list_entries.dart';
import 'package:novyse/ui/components/chat/message_list_item.dart';
import 'package:novyse/ui/components/chat/message_list_jump_chip.dart';
import 'package:novyse/ui/components/chat/message_list_scroller.dart';
import 'package:novyse/ui/components/chat/message_read_tracker.dart';
import 'package:novyse/ui/components/chat/row_context_registry.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

part 'message_list_paging.dart';

class MessageList extends ConsumerStatefulWidget {
  const MessageList({
    super.key,
    required this.chatUUID,
    this.subID = 0,
    this.scrollController,
    this.searchQuery = '',
    this.highlightedMessageId,
    this.bottomInset = 12,
  });

  final String chatUUID;
  final int subID;
  final ScrollController? scrollController;
  final String searchQuery;
  final dynamic highlightedMessageId;

  /// Spazio in basso dentro lo scrollable per la bottombar flottante.
  final double bottomInset;

  @override
  ConsumerState<MessageList> createState() => _MessageListState();
}

class _MessageListState extends ConsumerState<MessageList>
    with MessageReadTracker, MessageListScroller, _MessageListPaging {
  final _rowContexts = RowContextRegistry();
  late final ScrollController _internalController;

  MessageListEntries _entries = MessageListEntries.empty;
  List<MessageModel>? _entriesMessages;
  int? _entriesUnreadId;

  @override
  Map<String, BuildContext> get itemContexts => _rowContexts.contexts;

  @override
  ScrollController get effectiveController =>
      widget.scrollController ?? _internalController;

  @override
  String get chatUUID => widget.chatUUID;

  @override
  int get subID => widget.subID;

  @override
  dynamic get highlightedMessageId => widget.highlightedMessageId;

  @override
  void initState() {
    super.initState();
    _internalController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initChat();
      scrollToHighlighted();
      _consumePendingScrollTarget();
    });
  }

  @override
  void dispose() {
    _internalController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatUUID != widget.chatUUID ||
        oldWidget.subID != widget.subID) {
      _rowContexts.clear();
      _clearEntriesCache();
      resetScrollTarget();
      resetReadTracking();
      _resetPaging();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _initChat();
        _consumePendingScrollTarget();
      });
    } else if (oldWidget.highlightedMessageId?.toString() !=
        widget.highlightedMessageId?.toString()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) scrollToHighlighted();
      });
    }
  }

  void _initChat() {
    final chatUUID = widget.chatUUID;
    final subID = widget.subID;
    unawaited(
      ref
          .read(
            chatMessagesProvider((chatUUID: chatUUID, subID: subID)).notifier,
          )
          .init(),
    );
  }

  /// Consumes a jump target set before mount or chat switch.
  void _consumePendingScrollTarget() {
    final active = ref.read(activeChatProvider);
    final id = active.scrollToMessageID;
    if (id == null || id.isEmpty) return;
    if (active.selectedChatUUID != widget.chatUUID ||
        active.selectedSub != widget.subID) {
      return;
    }
    unawaited(
      handleScrollTarget(
        id,
        rangeStart: active.scrollToRangeStart,
        rangeEnd: active.scrollToRangeEnd,
      ),
    );
  }

  void _clearEntriesCache() {
    _entries = MessageListEntries.empty;
    _entriesMessages = null;
    _entriesUnreadId = null;
  }

  @override
  bool onScrollNotification(ScrollNotification notification) {
    final handled = super.onScrollNotification(notification);
    if (notification.depth == 0) {
      _handleScrollPagination(notification);
    }
    return handled;
  }

  void _openContextMenu(
    MessageModel msg,
    Offset position,
    String? selectedText,
  ) {
    MessageActionMenu.show(
      context: context,
      position: position,
      message: msg,
      selectedText: selectedText,
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatUUID = widget.chatUUID;
    final subID = widget.subID;
    final chat = ref.watch(chatProvider(chatUUID));

    ref.listen<(String?, int, String?, int?, int?)>(
      activeChatProvider.select(
        (s) => (
          s.selectedChatUUID,
          s.selectedSub,
          s.scrollToMessageID,
          s.scrollToRangeStart,
          s.scrollToRangeEnd,
        ),
      ),
      (previous, next) {
        final id = next.$3;
        if (id == null || id.isEmpty) return;
        if (next.$1 != chatUUID || next.$2 != subID) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            handleScrollTarget(id, rangeStart: next.$4, rangeEnd: next.$5);
          }
        });
        // A scroll target from a tap may not schedule a frame by itself.
        WidgetsBinding.instance.scheduleFrame();
      },
    );

    final provider = chatMessagesProvider((chatUUID: chatUUID, subID: subID));
    final messagesState = ref.watch(provider);
    final messages = messagesState.messages;
    _listenToMessageEvents();
    _scheduleOlderEdgeCheck(messages.length);

    if (messagesState.loading && messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (messagesState.initialPhase == MessageLoadPhase.error &&
        messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.statusError),
            const SizedBox(height: 8),
            TextButton(onPressed: _initChat, child: Text(context.l10n.retry)),
          ],
        ),
      );
    }

    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );

    final selectedMessages = ref.watch(
      chatDraftProvider(chatUUID).select((d) => d.selectedMessages),
    );
    final isSelectionMode = selectedMessages.isNotEmpty;

    final isDM = chat?.type == 'DM';
    final isGroup = chat != null && !isDM;
    final canReplyChat = ChatPermissionHelpers.canUserSendMessage(
      chat,
      localUserUUID,
      subID: subID,
    );

    final firstUnread = messagesState.firstUnreadId;
    if (!identical(_entriesMessages, messages) ||
        _entriesUnreadId != firstUnread) {
      _entries = buildMessageListEntries(messages, firstUnread);
      _entriesMessages = messages;
      _entriesUnreadId = firstUnread;
    }
    final items = _entries.items;

    final showOlderLoader =
        messages.isNotEmpty &&
        (messagesState.olderStatus == MessageEdgeStatus.loading ||
            messagesState.olderStatus == MessageEdgeStatus.error);
    final itemCount = items.length + (showOlderLoader ? 1 : 0);

    final fallbackTop =
        MediaQuery.paddingOf(context).top +
        kToolbarHeight +
        FloatingConsts.subHeaderActionsGap;
    final measuredTop =
        ref.watch(activeChatProvider.select((s) => s.headerHeight)) +
        FloatingConsts.pillSpacing;
    final topInset = measuredTop > fallbackTop ? measuredTop : fallbackTop;

    final unreadOutside = messagesState.hasUnreadOutsideWindow;
    final showScrollToBottom = messagesState.hasNewer || _showScrollToBottom;
    final showNewerLoading =
        messages.isNotEmpty &&
        messagesState.hasNewer &&
        messagesState.newerStatus == MessageEdgeStatus.loading;
    final showNewerError =
        messages.isNotEmpty &&
        messagesState.hasNewer &&
        messagesState.newerStatus == MessageEdgeStatus.error;

    return Stack(
      children: [
        Positioned.fill(
          child: NotificationListener<ScrollNotification>(
            onNotification: onScrollNotification,
            child: ListView.builder(
              key: listKey,
              controller: effectiveController,
              reverse: true,
              padding: EdgeInsets.fromLTRB(
                FloatingConsts.pillSpacing,
                topInset,
                FloatingConsts.pillSpacing,
                widget.bottomInset,
              ),
              itemCount: itemCount,
              findChildIndexCallback: (key) => _entries.indexByKey[key],
              itemBuilder: (context, index) {
                if (index >= items.length) {
                  if (messagesState.olderStatus == MessageEdgeStatus.error) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: FloatingConsts.subHeaderActionsGap,
                      ),
                      child: Center(
                        child: TextButton(
                          onPressed: () {
                            unawaited(ref.read(provider.notifier).loadOlder());
                          },
                          child: Text(context.l10n.retry),
                        ),
                      ),
                    );
                  }
                  return const Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: FloatingConsts.pillSpacing,
                    ),
                    child: Center(
                      child: SizedBox(
                        width: FloatingConsts.barIconSize,
                        height: FloatingConsts.barIconSize,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final entry = items[index];
                switch (entry) {
                  case MessageListUnreadEntry():
                    return KeyedSubtree(
                      key: entry.key,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: FloatingConsts.subHeaderContentGap / 2,
                        ),
                        child: MessageSystem(
                          type: 'separator-with-lines',
                          data: context.l10n.unreadMessages,
                        ),
                      ),
                    );
                  case MessageListDateEntry(date: final date):
                    final dateStr = formatMessageListDate(
                      date,
                      context.l10n.localeName,
                    );
                    return KeyedSubtree(
                      key: entry.key,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: FloatingConsts.subHeaderContentGap / 2,
                        ),
                        child: MessageSystem(
                          key: ValueKey(
                            'date_${date.year}_${date.month}_${date.day}',
                          ),
                          type: 'date',
                          data: dateStr,
                        ),
                      ),
                    );
                  case MessageListMessageEntry(message: final message):
                    return _buildMessageRow(
                      context,
                      message: message,
                      chatUUID: chatUUID,
                      localUserUUID: localUserUUID,
                      isGroup: isGroup,
                      isSelectionMode: isSelectionMode,
                      selectedMessages: selectedMessages,
                      canReplyChat: canReplyChat,
                      entryKey: entry.key,
                    );
                }
              },
            ),
          ),
        ),
        if (unreadOutside)
          Positioned(
            top: topInset + FloatingConsts.subHeaderActionsGap,
            left: 0,
            right: 0,
            child: Center(
              child: MessageListJumpChip(
                label: context.l10n.unreadMessagesCount(
                  messagesState.unreadCount,
                ),
                icon: HugeIcons.strokeRoundedArrowUp01,
                onTap: () {
                  final id = messagesState.firstUnreadId;
                  if (id != null) {
                    unawaited(handleScrollTarget(id.toString()));
                  }
                },
              ),
            ),
          ),
        if (showNewerLoading)
          Positioned(
            left: FloatingConsts.pillSpacing,
            bottom: widget.bottomInset - FloatingConsts.subHeaderActionsGap,
            child: const FloatingPill(
              padding: FloatingConsts.iconPillPadding,
              child: SizedBox(
                width: FloatingConsts.iconButtonSize,
                height: FloatingConsts.iconButtonSize,
                child: Center(
                  child: SizedBox(
                    width: FloatingConsts.barIconSize,
                    height: FloatingConsts.barIconSize,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            ),
          ),
        if (showNewerError)
          Positioned(
            left: FloatingConsts.pillSpacing,
            bottom: widget.bottomInset - FloatingConsts.subHeaderActionsGap,
            child: MessageListJumpChip(
              label: context.l10n.retry,
              onTap: () => unawaited(_loadNewerPreservingPosition()),
            ),
          ),
        if (showScrollToBottom)
          Positioned(
            right: FloatingConsts.pillSpacing,
            bottom: widget.bottomInset - FloatingConsts.subHeaderActionsGap,
            child: MessageListScrollToBottomButton(
              onTap: () => unawaited(_goToLatest()),
            ),
          ),
      ],
    );
  }

  Widget _buildMessageRow(
    BuildContext context, {
    required MessageModel message,
    required String chatUUID,
    required String localUserUUID,
    required bool isGroup,
    required bool isSelectionMode,
    required List<MessageModel> selectedMessages,
    required bool canReplyChat,
    required Key entryKey,
  }) {
    final isSender = message.userUUID == localUserUUID;
    final isSearchMatch =
        widget.highlightedMessageId != null &&
        message.id.toString() == widget.highlightedMessageId.toString();
    final isJumpMatch =
        jumpHighlightedMessageId != null &&
        message.id.toString() == jumpHighlightedMessageId.toString();
    final isCurrentMatch = isSearchMatch || isJumpMatch;

    final isMsgSelected =
        isCurrentMatch ||
        selectedMessages.any((m) => m.id.toString() == message.id.toString());

    final quoteHighlightRange =
        isJumpMatch && jumpRangeStart != null && jumpRangeEnd != null
        ? TextRange(start: jumpRangeStart!, end: jumpRangeEnd!)
        : null;

    return RowContextScope(
      key: entryKey,
      rowId: message.id.toString(),
      registry: _rowContexts,
      child: MessageListItem(
        message: message,
        isSender: isSender,
        isSelected: isMsgSelected,
        isSelectionMode: isSelectionMode,
        showAvatar: isGroup && !isSender,
        showSenderName: isGroup && !isSender,
        searchHighlight: widget.searchQuery,
        isCurrentSearchMatch: isCurrentMatch,
        quoteHighlightRange: quoteHighlightRange,
        canReply: canReplyChat,
        onReply: () {
          ref.read(chatDraftProvider(chatUUID).notifier).addReply(message);
        },
        onReplyTap:
            ({
              required String chatUUID,
              required int subID,
              required int messageID,
              int? rangeStart,
              int? rangeEnd,
            }) {
              if (chatUUID.isEmpty || chatUUID == widget.chatUUID) {
                ref
                    .read(activeChatProvider.notifier)
                    .jumpToMessage(
                      messageID,
                      subID: subID,
                      rangeStart: rangeStart,
                      rangeEnd: rangeEnd,
                    );
              }
            },
        onSelectionToggle: () {
          ref
              .read(chatDraftProvider(chatUUID).notifier)
              .toggleSelectMessage(message);
        },
        onOpenContextMenu: (position, selectedText) {
          _openContextMenu(message, position, selectedText);
        },
        getMessage: (lookupChatUUID, lookupSubID, lookupMessageID) {
          try {
            final state = ref.read(
              chatMessagesProvider((
                chatUUID: lookupChatUUID,
                subID: lookupSubID,
              )),
            );
            return state.messages.firstWhere(
              (m) => m.id == lookupMessageID,
              orElse: () => throw Exception('Message not found'),
            );
          } catch (_) {
            return null;
          }
        },
        lookupMessage: (lookupChatUUID, lookupSubID, lookupMessageID) async {
          try {
            final notifier = ref.read(
              chatMessagesProvider((
                chatUUID: lookupChatUUID,
                subID: lookupSubID,
              )).notifier,
            );
            return await notifier.fetchMessageById(lookupMessageID);
          } catch (_) {
            return null;
          }
        },
        getUser: (uuid) => ref.read(userStoreProvider).users[uuid],
      ),
    );
  }
}
