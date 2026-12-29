import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_format.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Metadata resolved for displaying a chat header / list item.
class ResolvedChatMetadata {
  final String name;
  final String? profilePictureUUID;
  final bool isOnline;
  final bool isSavedMessages;
  final String? otherUserUUID;
  final String? avatarSeed;

  const ResolvedChatMetadata({
    required this.name,
    this.profilePictureUUID,
    this.isOnline = false,
    this.isSavedMessages = false,
    this.otherUserUUID,
    required this.avatarSeed,
  });
}

/// UUID of the other DM participant, or null when the chat is not a DM or
/// has no other member (Saved Messages).
String? resolveDmPeerUuid(ChatModel chat, String localUserUUID) {
  if (chat.type != 'DM') return null;
  for (final member in chat.members) {
    final uuid = (member['uuid'] ?? member['userUUID']) as String?;
    if (uuid != null && uuid != localUserUUID) return uuid;
  }
  return null;
}

/// Resolves chat display name, avatar, and online status according to the application rules.
ResolvedChatMetadata resolveChatMetadata({
  required ChatModel chat,
  required String localUserUUID,
  required Map<String, UserModel> users,
  required AppLocalizations l10n,
}) {
  if (chat.type == 'DM') {
    final otherMembers = chat.members.where((m) {
      final uuid = (m['uuid'] ?? m['userUUID']) as String?;
      return uuid != null && uuid != localUserUUID;
    }).toList();

    // Only the local user in the DM -> "Saved Messages"
    if (chat.members.length <= 1 || otherMembers.isEmpty) {
      return ResolvedChatMetadata(
        name: l10n.savedMessages,
        profilePictureUUID: null,
        isOnline: false,
        isSavedMessages: true,
        otherUserUUID: localUserUUID,
        avatarSeed: localUserUUID,
      );
    }

    // Direct message with another participant
    final otherUUID =
        (otherMembers.first['uuid'] ?? otherMembers.first['userUUID'])
            as String?;
    final otherUser = otherUUID != null ? users[otherUUID] : null;
    final otherDisplay = otherUser?.displayName.trim() ?? '';
    final otherHandle = otherUser?.handle ?? '';

    final displayName = otherDisplay.isNotEmpty
        ? otherDisplay
        : (otherHandle.isNotEmpty
              ? '@$otherHandle'
              : (chat.name.trim().isNotEmpty ? chat.name.trim() : l10n.user));

    return ResolvedChatMetadata(
      name: displayName,
      profilePictureUUID: otherUser?.profilePictureUUID,
      isOnline: otherUser?.isOnline == true,
      isSavedMessages: false,
      otherUserUUID: otherUUID,
      avatarSeed: otherUUID,
    );
  }

  // GROUP / CHANNEL / FORUM
  final displayName = chat.name.trim().isNotEmpty
      ? chat.name.trim()
      : (chat.handle?.isNotEmpty == true
            ? '@${chat.handle}'
            : switch (chat.type) {
                'CHANNEL' => l10n.createChatChannel,
                'FORUM' => l10n.createChatForum,
                _ => l10n.createChatGroup,
              });

  return ResolvedChatMetadata(
    name: displayName,
    profilePictureUUID: chat.profilePictureUUID,
    isOnline: false,
    isSavedMessages: false,
    avatarSeed: chat.uuid,
  );
}

/// Chat List Item component connected to Riverpod stores and message formatting.
class ChatListItem extends ConsumerWidget {
  final ChatModel chat;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool selectionSelected;
  final ValueChanged<TapUpDetails>? onSecondaryTapUp;
  final Widget? trailing;

  const ChatListItem({
    super.key,
    required this.chat,
    this.isSelected = false,
    this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selectionSelected = false,
    this.onSecondaryTapUp,
    this.trailing,
  });

  List<List<dynamic>>? get _chatTypeIcon {
    switch (chat.type) {
      case 'GROUP':
        return HugeIcons.strokeRoundedChat01;
      case 'CHANNEL':
        return HugeIcons.strokeRoundedMegaphone01;
      case 'FORUM':
        return HugeIcons.strokeRoundedDocumentAttachment;
      default:
        return null;
    }
  }

  String _formatChatTime(ChatModel chat, AppLocalizations l10n) {
    final msg = chat.lastMessage;
    final rawTime = msg?['createdAt'] ?? msg?['created_at'] ?? chat.createdAt;
    if (rawTime == null) return '';
    final dt = formatDateTime(rawTime);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDate = DateTime(dt.year, dt.month, dt.day);

    if (messageDate == today) {
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } else if (messageDate == today.subtract(const Duration(days: 1))) {
      return l10n.msgFormatYesterday;
    } else if (now.difference(dt).inDays < 7) {
      return DateFormat.E(l10n.localeName).format(dt);
    } else {
      return DateFormat.Md(l10n.localeName).format(dt);
    }
  }

  /// Users this row needs to show: the DM peer, the last message sender (for
  /// the group prefix) and the user named by a system message.
  static Set<String> _neededUserUuids(ChatModel chat, String localUserUUID) {
    final uuids = <String>{};
    final peerUuid = resolveDmPeerUuid(chat, localUserUUID);
    if (peerUuid != null) uuids.add(peerUuid);

    final lastMessage = chat.lastMessage;
    if (lastMessage != null) {
      final senderUuid =
          (lastMessage['userUUID'] ?? lastMessage['senderUUID'])?.toString();
      if (senderUuid != null &&
          senderUuid.isNotEmpty &&
          senderUuid != localUserUUID) {
        uuids.add(senderUuid);
      }
      if (lastMessage['type'] == 'system') {
        final contentUuid = lastMessage['content']?.toString();
        if (contentUuid != null &&
            contentUuid.isNotEmpty &&
            contentUuid != localUserUUID) {
          uuids.add(contentUuid);
        }
      }
    }
    return uuids;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );
    final users = <String, UserModel>{};
    for (final uuid in _neededUserUuids(chat, localUserUUID)) {
      final user = ref.watch(userProvider(uuid));
      if (user != null) users[uuid] = user;
    }

    // Resolve draft state for this chat
    final draft = ref.watch(chatDraftProvider(chat.uuid));

    // Resolve chat name, avatar and online status
    final metadata = resolveChatMetadata(
      chat: chat,
      localUserUUID: localUserUUID,
      users: users,
      l10n: l10n,
    );

    // Format last message content and sender prefix
    final formattedMessageData = _formatMessageContent(
      chat: chat,
      draft: draft,
      localUserUUID: localUserUUID,
      users: users,
      l10n: l10n,
    );

    final lastMsg = chat.lastMessage;
    final lastMsgStatus = lastMsg?['status']?.toString();
    final isPendingLastMessage = lastMsgStatus == 'PENDING_SEND';

    final timeStr = _formatChatTime(chat, l10n);

    final effectiveSelected = selectionMode ? selectionSelected : isSelected;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTapUp: onSecondaryTapUp,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          decoration: BoxDecoration(
            color: effectiveSelected
                ? Theme.of(context).colorScheme.primaryContainer
                      .withValues(alpha: 0.28)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Avatar(
                    uuid: metadata.profilePictureUUID,
                    name: metadata.name,
                    seedKey: metadata.avatarSeed,
                    size: 48,
                    isOnline: metadata.isOnline,
                    isSavedMessages: metadata.isSavedMessages,
                    type: chat.type,
                  ),
                  if (selectionMode && selectionSelected)
                    Positioned(
                      left: -4,
                      bottom: -4,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.surface,
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),

              // Title and Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top Row: Chat Name + Time / Clock
                    Row(
                      children: [
                        if (_chatTypeIcon != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: AppHugeIcon(
                              icon: _chatTypeIcon!,
                              size: 15,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            metadata.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isPendingLastMessage &&
                            !formattedMessageData.isDraft)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: AppHugeIcon(
                              icon: HugeIcons.strokeRoundedClock01,
                              size: 14,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          )
                        else if (timeStr.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              timeStr,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),

                    // Bottom Row: Subtitle + Badges (Pin / Unread)
                    Row(
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                if (formattedMessageData.prefix.isNotEmpty)
                                  TextSpan(
                                    text:
                                        formattedMessageData.prefix.endsWith(
                                          ' ',
                                        )
                                        ? formattedMessageData.prefix
                                        : '${formattedMessageData.prefix} ',
                                    style: TextStyle(
                                      color: formattedMessageData.isDraft
                                          ? AppColors.danger
                                          : Theme.of(context)
                                                .colorScheme
                                                .primary,
                                      fontWeight: formattedMessageData.isDraft
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                TextSpan(
                                  text: formattedMessageData.content.replaceAll(
                                    '\n',
                                    ' ',
                                  ),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: formattedMessageData.isDraft
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                            : Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                        fontSize: 13,
                                      ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (chat.isPinned)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: AppHugeIcon(
                              icon: HugeIcons.strokeRoundedPin02,
                              size: 15,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        if (chat.unreadCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${chat.unreadCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }

  ({String prefix, String content, bool isDraft}) _formatMessageContent({
    required ChatModel chat,
    required ChatDraftState draft,
    required String localUserUUID,
    required Map<String, UserModel> users,
    required AppLocalizations l10n,
  }) {
    if (draft.newMessageText.trim().isNotEmpty || draft.files.isNotEmpty) {
      final draftMessage = formatMessage(
        {
          'type': 'DRAFT',
          'content': draft.newMessageText,
          'files': draft.files,
        },
        localUserUUID: localUserUUID,
        getUser: (uuid) => users[uuid]?.toMap(),
        l10n: l10n,
      );
      return (
        prefix: '${l10n.chatDraft}: ',
        content: draftMessage['content']?.toString() ?? '',
        isDraft: true,
      );
    }

    final lastMsg = chat.lastMessage;
    if (lastMsg == null) {
      return (prefix: '', content: '', isDraft: false);
    }

    // Format last message content via message_format.dart
    final formatted = formatMessage(
      lastMsg,
      localUserUUID: localUserUUID,
      getUser: (uuid) => users[uuid]?.toMap(),
      l10n: l10n,
    );

    final rawContent = formatted['content']?.toString() ?? '';
    final msgType = lastMsg['type'] as String?;
    final senderUUID = (lastMsg['userUUID'] ?? lastMsg['senderUUID'])
        ?.toString();

    String prefix = '';
    if (msgType == 'system') {
      prefix = '';
    } else if (senderUUID == localUserUUID) {
      prefix = '${l10n.chatYou}: ';
    } else if (senderUUID != null && chat.type != 'DM') {
      final senderUser = users[senderUUID];
      final senderDisplay = senderUser?.displayName.trim() ?? '';
      final senderHandle = senderUser?.handle ?? '';
      final senderName = senderDisplay.isNotEmpty
          ? senderDisplay
          : (senderHandle.isNotEmpty ? '@$senderHandle' : l10n.chatUnknown);
      prefix = '$senderName: ';
    }

    return (prefix: prefix, content: rawContent, isDraft: false);
  }
}
