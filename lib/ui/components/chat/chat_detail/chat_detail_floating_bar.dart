import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_app_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_search_app_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_selected_header.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_selection_actions.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_sub_header.dart';
import 'package:novyse/ui/components/chat/chat_list_item.dart';

/// Chooses the floating bar shown above the message list:
/// selection header, search header, or normal chat header.
class ChatDetailFloatingBar extends ConsumerWidget {
  const ChatDetailFloatingBar({
    super.key,
    required this.chatUUID,
    required this.chat,
    required this.metadata,
    required this.subtitleText,
    required this.selectedMessages,
    required this.searching,
    required this.showVocal,
    required this.showSearch,
    required this.showViewToggle,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchTotal,
    required this.searchIndex,
    this.searchError,
    required this.onSearchQueryChanged,
    required this.onCloseSearch,
    required this.onNextResult,
    required this.onPreviousResult,
    required this.onBack,
    required this.onOpenSearch,
    required this.onToggleView,
    required this.onOpenOverview,
  });

  final String chatUUID;
  final ChatModel chat;
  final ResolvedChatMetadata metadata;
  final String subtitleText;
  final List<MessageModel> selectedMessages;
  final bool searching;
  final bool showVocal;
  final bool showSearch;
  final bool showViewToggle;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final int searchTotal;
  final int searchIndex;
  final String? searchError;
  final ValueChanged<String> onSearchQueryChanged;
  final VoidCallback onCloseSearch;
  final VoidCallback onNextResult;
  final VoidCallback onPreviousResult;
  final VoidCallback onBack;
  final VoidCallback onOpenSearch;
  final VoidCallback onToggleView;
  final VoidCallback onOpenOverview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (selectedMessages.isNotEmpty) {
      return ChatSelectedHeader(
        selectedCount: selectedMessages.length,
        onClose: () {
          ref
              .read(chatDraftProvider(chatUUID).notifier)
              .clearSelectedMessages();
        },
        onReply: () => replyToSelectedMessages(ref, chatUUID, selectedMessages),
        onShare: () =>
            shareSelectedMessages(context, ref, chatUUID, selectedMessages),
        onDelete: () =>
            unawaited(deleteSelectedMessages(ref, chatUUID, selectedMessages)),
        bottom: ChatSubHeader(chatUUID: chatUUID, showAuxBars: false),
      );
    }

    if (searching) {
      return ChatDetailSearchAppBar(
        controller: searchController,
        focusNode: searchFocusNode,
        onQueryChanged: onSearchQueryChanged,
        onClose: onCloseSearch,
        totalResults: searchTotal,
        currentIndex: searchIndex,
        errorText: searchError,
        onNext: onNextResult,
        onPrevious: onPreviousResult,
        bottom: ChatSubHeader(chatUUID: chatUUID, showAuxBars: false),
      );
    }

    return ChatDetailAppBar(
      title: metadata.name,
      subtitle: subtitleText,
      subtitleHighlighted: chat.type == 'DM' && metadata.isOnline,
      avatarUuid: metadata.profilePictureUUID,
      seedKey: metadata.avatarSeed,
      isOnline: metadata.isOnline,
      isSavedMessages: metadata.isSavedMessages,
      chatType: chat.type,
      showVocal: showVocal,
      showSearch: showSearch,
      showViewToggle: showViewToggle,
      onBack: onBack,
      onOpenSearch: onOpenSearch,
      onToggleView: onToggleView,
      onOpenOverview: onOpenOverview,
      bottom: ChatSubHeader(chatUUID: chatUUID),
    );
  }
}
