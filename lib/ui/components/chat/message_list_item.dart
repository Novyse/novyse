import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';
import 'package:novyse/ui/components/chat/message/message_reply_previews.dart';
import 'package:novyse/ui/components/chat/message/swipe_to_reply.dart';

/// A single row of the message list: swipe-to-reply wrapping the bubble.
/// The sender user is watched per row, so presence/profile updates rebuild
/// only the rows of that user, not the whole list.
class MessageListItem extends ConsumerWidget {
  const MessageListItem({
    super.key,
    required this.message,
    required this.isSender,
    required this.isSelected,
    required this.isSelectionMode,
    required this.showAvatar,
    required this.showSenderName,
    required this.searchHighlight,
    required this.isCurrentSearchMatch,
    required this.quoteHighlightRange,
    required this.canReply,
    required this.onReply,
    required this.onReplyTap,
    required this.onSelectionToggle,
    required this.onOpenContextMenu,
    required this.getMessage,
    required this.lookupMessage,
    required this.getUser,
  });

  final MessageModel message;
  final bool isSender;
  final bool isSelected;
  final bool isSelectionMode;
  final bool showAvatar;
  final bool showSenderName;
  final String searchHighlight;
  final bool isCurrentSearchMatch;
  final TextRange? quoteHighlightRange;
  final bool canReply;
  final VoidCallback onReply;
  final void Function({
    required String chatUUID,
    required int subID,
    required int messageID,
    int? rangeStart,
    int? rangeEnd,
  })?
  onReplyTap;
  final VoidCallback? onSelectionToggle;
  final void Function(Offset position, String? selectedText)? onOpenContextMenu;
  final MessageModel? Function(String chatUUID, int subID, int messageID)?
  getMessage;
  final ReplyMessageLookup? lookupMessage;
  final UserModel? Function(String uuid)? getUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final senderUser = ref.watch(userProvider(message.userUUID));
    return SizedBox(
      width: double.infinity,
      child: SwipeToReply(
        enabled: !isSelectionMode && message.type != 'system' && canReply,
        onReply: onReply,
        child: MessageBase(
          message: message,
          isSender: isSender,
          isSelected: isSelected,
          isSelectionMode: isSelectionMode,
          showAvatar: showAvatar,
          showSenderName: showSenderName,
          senderUser: senderUser,
          searchHighlight: searchHighlight,
          isCurrentSearchMatch: isCurrentSearchMatch,
          quoteHighlightRange: quoteHighlightRange,
          onReplyTap: onReplyTap,
          onSelectionToggle: onSelectionToggle,
          onOpenContextMenu: onOpenContextMenu,
          getMessage: getMessage,
          lookupMessage: lookupMessage,
          getUser: getUser,
        ),
      ),
    );
  }
}
