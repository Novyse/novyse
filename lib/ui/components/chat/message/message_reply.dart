import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_validation.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Background color of a quoted-reply card, always lighter than its bubble.
Color messageReplyBackgroundColor(
  BuildContext context, {
  required bool isSender,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final base = isSender
      ? colorScheme.primary
      : colorScheme.surfaceContainerHighest;
  if (isSender) {
    return Color.alphaBlend(
      colorScheme.onPrimary.withValues(alpha: 0.14),
      base,
    );
  }
  final overlay = isDark ? colorScheme.onSurface : colorScheme.surfaceBright;
  return Color.alphaBlend(
    overlay.withValues(alpha: isDark ? 0.10 : 0.45),
    base,
  );
}

/// Displays a reply preview (quoted message) inside a message bubble.
class MessageReply extends StatelessWidget {
  const MessageReply({
    super.key,
    required this.senderName,
    required this.message,
    this.chatUUID,
    this.messageID,
    this.rangeStart,
    this.rangeEnd,
    this.isSender = false,
    this.onTap,
  });

  final String senderName;
  final MessageModel message;
  final String? chatUUID;
  final int? messageID;
  final int? rangeStart;
  final int? rangeEnd;
  final bool isSender;
  final VoidCallback? onTap;

  bool get _isQuote => rangeStart != null && rangeEnd != null;

  String get _displayText =>
      quoteRangeText(message.content ?? '', rangeStart, rangeEnd);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final background = messageReplyBackgroundColor(context, isSender: isSender);
    final senderColor = isSender ? colorScheme.onPrimary : colorScheme.primary;
    final previewColor = isSender
        ? colorScheme.onPrimary
        : (isDark ? colorScheme.onSurface : colorScheme.onSurfaceVariant);
    final accentColor = isSender ? colorScheme.onPrimary : colorScheme.primary;

    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Container(
          constraints: const BoxConstraints(minWidth: 220),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          clipBehavior: Clip.hardEdge,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: accentColor),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                senderName,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: senderColor,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_isQuote)
                              AppHugeIcon(
                                icon: HugeIcons.strokeRoundedArrowMoveUpLeft,
                                size: 14,
                                color: previewColor,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _displayText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: previewColor,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
