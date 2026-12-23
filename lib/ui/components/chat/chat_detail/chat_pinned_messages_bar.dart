import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_format.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/active_chat_store.dart';
import 'package:novyse/core/stores/chat_list_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Interactive component displaying pinned messages within the chat sub-header bar.
/// Supports cycling between multiple pinned messages and jumping to target message.
class ChatPinnedMessagesBar extends ConsumerStatefulWidget {
  const ChatPinnedMessagesBar({super.key, required this.chatUUID});

  final String chatUUID;

  @override
  ConsumerState<ChatPinnedMessagesBar> createState() =>
      _ChatPinnedMessagesBarState();
}

class _ChatPinnedMessagesBarState extends ConsumerState<ChatPinnedMessagesBar> {
  int _currentIndex = 0;
  int _prevLength = 0;
  final Set<String> _requestedMessageIds = {};

  @override
  void didUpdateWidget(covariant ChatPinnedMessagesBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatUUID != widget.chatUUID) {
      _currentIndex = 0;
      _prevLength = 0;
      _requestedMessageIds.clear();
    }
  }

  void _handleNext(int length) {
    if (length <= 1) return;
    setState(() {
      _currentIndex = (_currentIndex + 1) % length;
    });
  }

  void _handlePrev(int length) {
    if (length <= 1) return;
    setState(() {
      _currentIndex = (_currentIndex - 1 + length) % length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider(widget.chatUUID));
    final selectedSub = ref.watch(
      activeChatProvider.select((s) => s.selectedSub),
    );
    final allPinned = chat?.pinnedMessages ?? const [];
    final pinnedMessages = chat?.type == 'FORUM'
        ? allPinned.where((p) => p['subID'] == selectedSub).toList()
        : allPinned;

    if (pinnedMessages.isEmpty) {
      return const SizedBox.shrink();
    }

    // Adjust index if list changed
    if (pinnedMessages.length > _prevLength) {
      _currentIndex = pinnedMessages.length - 1;
    } else if (pinnedMessages.length < _prevLength) {
      _currentIndex = _currentIndex.clamp(0, pinnedMessages.length - 1);
    }
    _prevLength = pinnedMessages.length;
    _currentIndex = _currentIndex.clamp(0, pinnedMessages.length - 1);

    final currentPin = pinnedMessages[_currentIndex];
    final subID = (currentPin['subID'] as int?) ?? 0;
    final messageID = currentPin['messageID'];
    final messageIdStr = messageID?.toString() ?? '';

    // Watch messages from Riverpod store
    final memoryMessages = ref.watch(
      chatMessagesProvider((chatUUID: widget.chatUUID, subID: subID))
          .select((s) => s.messages),
    );
    final inMemMsg = memoryMessages
        .where((m) => m.id.toString() == messageIdStr)
        .firstOrNull;

    // If message is not yet in the active Riverpod message list, request it through Riverpod store notifier
    if (inMemMsg == null && messageID != null) {
      final reqKey = '$subID-$messageIdStr';
      if (!_requestedMessageIds.contains(reqKey)) {
        _requestedMessageIds.add(reqKey);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref
                .read(
                  chatMessagesProvider((
                    chatUUID: widget.chatUUID,
                    subID: subID,
                  )).notifier,
                )
                .fetchMessageById(messageID);
          }
        });
      }
    }

    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;

    String contentText;
    if (inMemMsg != null) {
      final localUserUUID = ref.watch(
        userStoreProvider.select((s) => s.localUserUUID),
      );
      final users = <String, UserModel>{};
      if (inMemMsg.type == 'system') {
        final contentUuid = inMemMsg.content;
        if (contentUuid != null &&
            contentUuid.isNotEmpty &&
            contentUuid != localUserUUID) {
          final user = ref.watch(userProvider(contentUuid));
          if (user != null) users[contentUuid] = user;
        }
      }
      final formatted = formatMessage(
        inMemMsg,
        localUserUUID: localUserUUID,
        getUser: (uuid) => users[uuid]?.toMap(),
        l10n: l10n,
      );
      final text = formatted['content']?.toString().trim();
      contentText = (text != null && text.isNotEmpty)
          ? text
          : l10n.pinnedMessage;
    } else {
      contentText = '...';
    }

    final hasMultiple = pinnedMessages.length > 1;

    return SizedBox(
      height: FloatingConsts.barOuterSize,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(
          FloatingConsts.subHeaderInnerRadius,
        ),
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          borderRadius: BorderRadius.circular(
            FloatingConsts.subHeaderInnerRadius,
          ),
          onTap: () {
            ref
                .read(activeChatProvider.notifier)
                .jumpToMessage(messageIdStr, subID: subID);
          },
          child: Padding(
            padding: FloatingConsts.subHeaderInnerPadding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: FloatingConsts.barContentSize,
                  height: FloatingConsts.barContentSize,
                  child: Center(
                    child: AppHugeIcon(
                      icon: HugeIcons.strokeRoundedPin02,
                      size: FloatingConsts.barIconSize,
                      color: scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(
                  width: FloatingConsts.subHeaderContentGap,
                ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          l10n.pinnedMessage,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                        if (hasMultiple) ...[
                          const SizedBox(width: 6),
                          Text(
                            '${_currentIndex + 1} / ${pinnedMessages.length}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      contentText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurface.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasMultiple) ...[
                const SizedBox(
                  width: FloatingConsts.subHeaderActionsGap,
                ),
                FloatingIconButton(
                  icon: AppHugeIcon(
                    icon: HugeIcons.strokeRoundedArrowLeft02,
                    size: FloatingConsts.barIconSize,
                    color: scheme.onSurfaceVariant,
                  ),
                  onPressed: () => _handlePrev(pinnedMessages.length),
                ),
                FloatingIconButton(
                  icon: AppHugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight02,
                    size: FloatingConsts.barIconSize,
                    color: scheme.onSurfaceVariant,
                  ),
                  onPressed: () => _handleNext(pinnedMessages.length),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    );
  }
}
