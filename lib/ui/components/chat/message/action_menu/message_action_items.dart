import 'package:flutter/foundation.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:novyse/core/chat/chat_permission_helpers.dart';
import 'package:novyse/core/chat/permissions.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';

/// Action intent behind a menu entry, mapped to a method by the menu widget.
enum MessageMenuAction {
  reply,
  quoteAndReply,
  pin,
  favorite,
  copy,
  copySelected,
  download,
  edit,
  forward,
  share,
  select,
  delete,
}

/// A ready-to-render entry of the message action menu.
class MessageActionMenuItem {
  final String label;
  final List<List<dynamic>> icon;
  final VoidCallback? onTap;
  final bool isDanger;
  final bool enabled;

  const MessageActionMenuItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isDanger = false,
    this.enabled = true,
  });
}

/// Entry before callbacks are attached.
class MessageMenuEntry {
  const MessageMenuEntry({
    required this.action,
    required this.label,
    required this.icon,
    this.isDanger = false,
    this.enabled = true,
  });

  final MessageMenuAction action;
  final String label;
  final List<List<dynamic>> icon;
  final bool isDanger;
  final bool enabled;
}

/// Decides which actions are visible for [message] in [chat], in display order.
List<MessageMenuEntry> buildMessageMenuEntries({
  required AppLocalizations l10n,
  required MessageModel message,
  required ChatModel? chat,
  required String localUserUUID,
  required String? selectedText,
}) {
  if (message.isSystem) return const [];

  final hasSelectedText =
      selectedText != null && selectedText.trim().isNotEmpty;
  final hasFiles = message.files.isNotEmpty;
  final isMine = message.userUUID == localUserUUID;
  final isPinned = message.pinned;
  final isFavorited = message.favorited;

  final canReply = ChatPermissionHelpers.canUserSendMessage(
    chat,
    localUserUUID,
    subID: message.subID,
  );
  final canQuoteAndReply = canReply && hasSelectedText;
  final canPin = ChatPermissionHelpers.canUserPerform(
    chat,
    localUserUUID,
    ChatPermissions.pinMessage,
  );
  final canEdit = isMine && canReply;
  final canDelete = ChatPermissionHelpers.canUserDeleteMessage(
    chat: chat,
    localUserUUID: localUserUUID,
    targetUserUUID: message.userUUID,
  );

  return [
    if (canReply)
      MessageMenuEntry(
        action: MessageMenuAction.reply,
        label: l10n.reply,
        icon: HugeIcons.strokeRoundedArrowMoveUpLeft,
      ),
    if (canQuoteAndReply)
      MessageMenuEntry(
        action: MessageMenuAction.quoteAndReply,
        label: l10n.quoteAndReply,
        icon: HugeIcons.strokeRoundedArrowMoveUpLeft,
      ),
    if (canPin)
      MessageMenuEntry(
        action: MessageMenuAction.pin,
        label: isPinned ? l10n.unpin : l10n.pin,
        icon: isPinned
            ? HugeIcons.strokeRoundedPinOff
            : HugeIcons.strokeRoundedPin,
      ),
    MessageMenuEntry(
      action: MessageMenuAction.favorite,
      label: isFavorited ? l10n.unfavorite : l10n.favorite,
      icon: isFavorited
          ? HugeIcons.strokeRoundedStarOff
          : HugeIcons.strokeRoundedFavourite,
    ),
    MessageMenuEntry(
      action: MessageMenuAction.copy,
      label: l10n.copy,
      icon: HugeIcons.strokeRoundedCopy01,
    ),
    if (hasSelectedText)
      MessageMenuEntry(
        action: MessageMenuAction.copySelected,
        label: l10n.copySelected,
        icon: HugeIcons.strokeRoundedCopy01,
      ),
    if (hasFiles)
      MessageMenuEntry(
        action: MessageMenuAction.download,
        label: l10n.download,
        icon: HugeIcons.strokeRoundedDownload01,
      ),
    if (canEdit)
      MessageMenuEntry(
        action: MessageMenuAction.edit,
        label: l10n.edit,
        icon: HugeIcons.strokeRoundedEdit02,
      ),
    // Forward is a visible greyed-out placeholder, no action yet.
    MessageMenuEntry(
      action: MessageMenuAction.forward,
      label: l10n.forward,
      icon: HugeIcons.strokeRoundedLinkForward,
      enabled: false,
    ),
    MessageMenuEntry(
      action: MessageMenuAction.share,
      label: l10n.share,
      icon: HugeIcons.strokeRoundedShare08,
    ),
    MessageMenuEntry(
      action: MessageMenuAction.select,
      label: l10n.select,
      icon: HugeIcons.strokeRoundedCheckmarkCircle02,
    ),
    if (canDelete)
      MessageMenuEntry(
        action: MessageMenuAction.delete,
        label: l10n.delete,
        icon: HugeIcons.strokeRoundedDelete02,
        isDanger: true,
      ),
  ];
}
