import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/chat/message/message_attachments.dart';
import 'package:novyse/ui/components/chat/message/message_content_cache.dart';
import 'package:novyse/ui/components/chat/message/message_gif.dart';
import 'package:novyse/ui/components/chat/message/message_quick_actions.dart';
import 'package:novyse/ui/components/chat/message/message_reactions_row.dart';
import 'package:novyse/ui/components/chat/message/message_reply_previews.dart';
import 'package:novyse/ui/components/chat/message/message_row_gestures.dart';
import 'package:novyse/ui/components/chat/message/message_system_row.dart';
import 'package:novyse/ui/components/chat/message/message_text.dart';
import 'package:novyse/ui/components/chat/message/message_timestamp.dart';

/// One chat message bubble (or system row).
///
/// Attachments, replies, reactions and system rows live in their own files;
/// this widget only decides the bubble layout and wires gestures/colors.
class MessageBase extends ConsumerStatefulWidget {
  const MessageBase({
    super.key,
    required this.message,
    this.isSender = false,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.showAvatar = false,
    this.showSenderName = false,
    this.senderUser,
    this.onTap,
    this.onLongPress,
    this.onDoubleTap,
    this.onReply,
    this.onSelectionToggle,
    this.onOpenContextMenu,
    this.getMessage,
    this.lookupMessage,
    this.getUser,
    this.searchHighlight = '',
    this.isCurrentSearchMatch = false,
    this.onReplyTap,
    this.quoteHighlightRange,
  });

  final MessageModel message;
  final bool isSender;
  final bool isSelected;
  final bool isSelectionMode;
  final bool showAvatar;
  final bool showSenderName;
  final String searchHighlight;
  final bool isCurrentSearchMatch;
  final UserModel? senderUser;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onSelectionToggle;
  final void Function(Offset position, String? selectedText)? onOpenContextMenu;
  final void Function(MessageModel message, int? rangeStart, int? rangeEnd)?
  onReply;
  final void Function({
    required String chatUUID,
    required int subID,
    required int messageID,
    int? rangeStart,
    int? rangeEnd,
  })?
  onReplyTap;
  final TextRange? quoteHighlightRange;
  final MessageModel? Function(String chatUUID, int subID, int messageID)?
  getMessage;
  final ReplyMessageLookup? lookupMessage;
  final UserModel? Function(String uuid)? getUser;

  @override
  ConsumerState<MessageBase> createState() => _MessageBaseState();
}

class _MessageBaseState extends ConsumerState<MessageBase> {
  String? _selectedText;
  Offset _lastTapPosition = Offset.zero;
  final _content = MessageContentCache();

  MessageModel get message => widget.message;
  bool get isSender => widget.isSender;
  bool get isSelected => widget.isSelected;
  bool get isSelectionMode => widget.isSelectionMode;
  bool get showAvatar => widget.showAvatar;
  bool get showSenderName => widget.showSenderName;
  UserModel? get senderUser => widget.senderUser;
  String get searchHighlight => widget.searchHighlight;
  bool get isCurrentSearchMatch => widget.isCurrentSearchMatch;
  MessageModel? Function(String chatUUID, int subID, int messageID)?
  get getMessage => widget.getMessage;
  ReplyMessageLookup? get lookupMessage => widget.lookupMessage;
  UserModel? Function(String uuid)? get getUser => widget.getUser;

  Widget _buildSenderAvatar() {
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 2),
      child: Avatar(
        uuid: senderUser?.profilePictureUUID,
        name: senderUser?.name ?? '',
        seedKey: senderUser?.uuid ?? message.userUUID,
        size: 32,
      ),
    );
  }

  /// Quick actions are hover-only desktop UI: on mobile the overlay, its
  /// portal/controller and its composited layer are pure overhead per row.
  Widget _wrapQuickActions(Widget child) {
    if (currentPlatform == AppPlatform.mobile) return child;
    return MessageQuickActionsOverlay(
      enabled: !isSelectionMode,
      isSender: isSender,
      message: message,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (message.isSystem) {
      return MessageSystemRow(
        message: message,
        getUser: getUser,
        onOpenContextMenu: widget.onOpenContextMenu,
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxBubbleWidth = (screenWidth - 64).clamp(120.0, screenWidth * 0.6);

    final senderName = senderUser?.displayLabel ?? '';

    final hasBeenRead =
        isSender &&
        message.reads.any((r) {
          final uuid =
              ((r is Map ? (r['userUUID'] as String?) : r.toString()) ?? '')
                  .trim();
          return uuid.isNotEmpty && uuid != message.userUUID;
        });

    final files = _content.filesFor(message);
    final gifUrls = _content.gifsFor(message);
    final textWithoutGifs = _content.textWithoutGifs(message);

    final hasText = textWithoutGifs.isNotEmpty;
    final hasOnlyMedia = !hasText && files.isNotEmpty;
    final hasReactions = message.reactions.isNotEmpty;
    final hasReply = message.replyTos.isNotEmpty;

    final gestures = MessageRowGestures(
      isSelectionMode: isSelectionMode,
      onSelectionToggle: widget.onSelectionToggle,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onOpenContextMenu: widget.onOpenContextMenu,
    );

    return ColoredBox(
      color: isSelected
          ? colorScheme.primary.withValues(alpha: 0.3)
          : Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: SizedBox(
          width: double.infinity,
          child: Stack(
            children: [
              MessageRowBackground(
                gestures: gestures,
                onRecordPosition: (position) => _lastTapPosition = position,
                readPosition: () => _lastTapPosition,
                readSelectedText: () => _selectedText,
              ),
              Row(
                mainAxisSize: MainAxisSize.max,
                mainAxisAlignment: isSender
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!isSender && showAvatar) _buildSenderAvatar(),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                      child: _wrapQuickActions(
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTapDown: (details) =>
                                _lastTapPosition = details.globalPosition,
                            onSecondaryTapDown: (details) =>
                                _lastTapPosition = details.globalPosition,
                            onSecondaryTap: () => gestures.handleSecondaryTap(
                              position: _lastTapPosition,
                              selectedText: _selectedText,
                            ),
                            onTap: () => gestures.handleTap(
                              position: _lastTapPosition,
                              selectedText: _selectedText,
                            ),
                            onLongPress: gestures.handleLongPress,
                            onDoubleTap: widget.onDoubleTap,
                            borderRadius: BorderRadius.circular(AppRadius.bg),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isSender
                                    ? colorScheme.primary
                                    : colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(AppRadius.bg),
                                  topRight: const Radius.circular(AppRadius.bg),
                                  bottomLeft: Radius.circular(
                                    isSender ? AppRadius.bg : AppRadius.xsm,
                                  ),
                                  bottomRight: Radius.circular(
                                    isSender ? AppRadius.xsm : AppRadius.bg,
                                  ),
                                ),
                              ),
                              padding: hasOnlyMedia || hasReply
                                  ? const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    )
                                  : const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 8,
                                    ),
                              child: Column(
                                crossAxisAlignment: isSender
                                    ? CrossAxisAlignment.end
                                    : CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!isSender &&
                                      showSenderName &&
                                      senderName.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        senderName,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: colorScheme.primary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ...buildMessageReplyPreviews(
                                    context,
                                    message: message,
                                    getMessage: getMessage,
                                    lookupMessage: lookupMessage,
                                    getUser: getUser,
                                    isSender: isSender,
                                    onReplyTap: widget.onReplyTap,
                                  ),
                                  ...buildMessageAttachments(
                                    context,
                                    message,
                                    files,
                                  ),
                                  ...gifUrls.map((url) => MessageGif(url: url)),
                                  if (hasText)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: MessageText(
                                        content: textWithoutGifs,
                                        isSender: isSender,
                                        isSelected: isSelected,
                                        isSelectionMode: isSelectionMode,
                                        highlightQuery: searchHighlight,
                                        isCurrentMatch: isCurrentSearchMatch,
                                        quoteHighlightRange:
                                            widget.quoteHighlightRange,
                                        onSelectionChanged: (text) {
                                          _selectedText =
                                              (text != null &&
                                                  text.trim().isNotEmpty)
                                              ? text
                                              : null;
                                        },
                                        onOpenContextMenu: isSelectionMode
                                            ? null
                                            : (pos) {
                                                widget.onOpenContextMenu?.call(
                                                  pos,
                                                  _selectedText,
                                                );
                                              },
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: MessageTimestamp(
                                      createdAt: message.createdAt,
                                      isSender: isSender,
                                      hasBeenRead: hasBeenRead,
                                      isFavorited: message.favorited,
                                      isEdited: message.edited,
                                      isPinned: message.pinned,
                                      isPending: message.isPending,
                                      replyCount: message.replyTos.length,
                                      compact: true,
                                    ),
                                  ),
                                  if (hasReactions)
                                    MessageReactionsRow(
                                      message: message,
                                      getUser: getUser,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
