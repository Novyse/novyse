import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/huge_icon.dart';

class MessageTimestamp extends StatelessWidget {
  // Building a DateFormat is much more expensive than formatting with it.
  static final DateFormat _timeFormat = DateFormat('HH:mm');

  const MessageTimestamp({
    super.key,
    required this.createdAt,
    this.isSender = false,
    this.hasBeenRead = false,
    this.isFavorited = false,
    this.isEdited = false,
    this.isPinned = false,
    this.isPending = false,
    this.replyCount = 0,
    this.compact = false,
  });

  final DateTime createdAt;
  final bool isSender;
  final bool hasBeenRead;
  final bool isFavorited;
  final bool isEdited;
  final bool isPinned;
  final bool isPending;
  final int replyCount;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = context.l10n;

    final textColor = isSender
        ? colorScheme.onPrimary.withValues(alpha: 0.75)
        : colorScheme.onSurfaceVariant.withValues(alpha: 0.75);

    final timeStr = _timeFormat.format(createdAt.toLocal());

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: isSender ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (replyCount > 0) ...[
            AppHugeIcon(
              icon: HugeIcons.strokeRoundedArrowMoveUpLeft,
              size: 13,
              color: textColor,
            ),
            const SizedBox(width: 2),
            Text(
              '$replyCount',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (isPinned) ...[
            AppHugeIcon(
              icon: HugeIcons.strokeRoundedPin02,
              size: 12,
              color: textColor,
            ),
            const SizedBox(width: 4),
          ],
          if (isFavorited) ...[
            AppHugeIcon(
              icon: HugeIcons.strokeRoundedFavourite,
              size: 12,
              color: textColor,
            ),
            const SizedBox(width: 4),
          ],
          if (isEdited) ...[
            AppHugeIcon(
              icon: HugeIcons.strokeRoundedEdit02,
              size: 11,
              color: textColor,
            ),
            const SizedBox(width: 2),
            Text(l10n.edited, style: TextStyle(fontSize: 10, color: textColor)),
            const SizedBox(width: 4),
          ],
          if (isPending) ...[
            AppHugeIcon(
              icon: HugeIcons.strokeRoundedClock01,
              size: 13,
              color: textColor,
            ),
          ] else ...[
            Text(
              timeStr,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
            if (isSender) ...[
              const SizedBox(width: 4),
              AppHugeIcon(
                icon: hasBeenRead
                    ? HugeIcons.strokeRoundedTickDouble01
                    : HugeIcons.strokeRoundedTick01,
                size: 14,
                color: textColor,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
