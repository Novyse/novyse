import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_permission_helpers.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/active_chat_store.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/core/stores/chat_list_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/ui/components/chat/message/action_menu/message_action_menu.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message_list_date_format.dart';
import 'package:novyse/ui/components/chat/message_list_entries.dart';
import 'package:novyse/ui/components/chat/message_list_item.dart';
import 'package:novyse/ui/components/chat/message_list_scroller.dart';
import 'package:novyse/ui/components/chat/message_read_tracker.dart';
import 'package:novyse/ui/components/chat/row_context_registry.dart';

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

  /// Spazio interno in basso alla lista (dentro lo scrollable) così
  /// l'ultimo messaggio può risalire sopra la bottombar flottante,
  /// ma scorrendo i messaggi passano comunque sotto (overlay, non push).
  /// Aggiornato dalla pagina via misura della bottombar (altezza variabile).
  final double bottomInset;

  @override
  ConsumerState<MessageList> createState() => _MessageListState();
}

class _MessageListState extends ConsumerState<MessageList>
    with MessageReadTracker, MessageListScroller {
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
      resetUnreadAnchor();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initChat();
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
    ref
        .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)).notifier)
        .init()
        .then((_) => anchorToFirstUnread(chatUUID, subID));
  }

  void _clearEntriesCache() {
    _entries = MessageListEntries.empty;
    _entriesMessages = null;
    _entriesUnreadId = null;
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

    ref.listen<(String?, int?, int?)>(
      activeChatProvider.select(
        (s) => (s.scrollToMessageID, s.scrollToRangeStart, s.scrollToRangeEnd),
      ),
      (previous, next) {
        final id = next.$1;
        if (id != null && id.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              handleScrollTarget(id, rangeStart: next.$2, rangeEnd: next.$3);
            }
          });
        }
      },
    );

    final messagesState = ref.watch(
      chatMessagesProvider((chatUUID: chatUUID, subID: subID)),
    );
    final messages = messagesState.messages;
    // A new newest-message only triggers a visibility pass: it is marked
    // solely when actually displayed (e.g. user at the bottom), never blindly.
    ref.listen<String?>(
      chatMessagesProvider((chatUUID: chatUUID, subID: subID)).select(
        (state) =>
            state.messages.isEmpty ? null : state.messages.first.id.toString(),
      ),
      (previous, next) {
        if (next != null && next != previous) {
          // Sending a message dismisses the unread divider
          final local = ref.read(
            userStoreProvider.select((s) => s.localUserUUID),
          );
          final newest = ref
              .read(chatMessagesProvider((chatUUID: chatUUID, subID: subID)))
              .messages
              .firstOrNull;
          if (local.isNotEmpty && newest != null && newest.userUUID == local) {
            dismissUnreadDivider();
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) markVisibleAsRead(chatUUID, subID);
          });
        }
      },
    );
    if (messagesState.loading && messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );

    // Only the selection list matters for rows: watching the whole draft
    // rebuilds the list on every keystroke in the composer.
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

    // Entries are memoized: rebuilds caused by header height, selection
    // or local state reuse the flat list instead of rescanning messages.
    if (!identical(_entriesMessages, messages) ||
        _entriesUnreadId != firstUnreadId) {
      _entries = buildMessageListEntries(messages, firstUnreadId);
      _entriesMessages = messages;
      _entriesUnreadId = firstUnreadId;
    }
    final items = _entries.items;

    // Top inset mirrors SubList / ChatCallPage: measured floating header
    // height (+ 12 breathing room), with a safe fallback before measure.
    final fallbackTop = MediaQuery.paddingOf(context).top + kToolbarHeight + 8;
    final measuredTop =
        ref.watch(activeChatProvider.select((s) => s.headerHeight)) + 12;
    final topInset = measuredTop > fallbackTop ? measuredTop : fallbackTop;

    return NotificationListener<ScrollNotification>(
      onNotification: onScrollNotification,
      child: ListView.builder(
        key: listKey,
        controller: effectiveController,
        reverse: true,
        padding: EdgeInsets.fromLTRB(12, topInset, 12, widget.bottomInset),
        itemCount: items.length,
        findChildIndexCallback: (key) => _entries.indexByKey[key],
        itemBuilder: (context, index) {
          final entry = items[index];
          switch (entry) {
            case MessageListUnreadEntry():
              return KeyedSubtree(
                key: entry.key,
                child: KeyedSubtree(
                  key: unreadDividerKey,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: MessageSystem(
                      type: 'separator-with-lines',
                      data: context.l10n.unreadMessages,
                    ),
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
                  padding: const EdgeInsets.symmetric(vertical: 6),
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
        getUser: (uuid) => ref.read(userStoreProvider).users[uuid],
      ),
    );
  }
}
