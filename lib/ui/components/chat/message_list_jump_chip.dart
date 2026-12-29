import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Floating down-arrow shown while the list is away from the newest edge.
class MessageListScrollToBottomButton extends StatelessWidget {
  const MessageListScrollToBottomButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return FloatingPill(
      padding: FloatingConsts.iconPillPadding,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(FloatingConsts.pillRadius),
          child: SizedBox(
            width: FloatingConsts.iconButtonSize,
            height: FloatingConsts.iconButtonSize,
            child: Center(
              child: AppHugeIcon(
                icon: HugeIcons.strokeRoundedArrowDown01,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating pill that jumps to unread messages or retries a page load.
class MessageListJumpChip extends StatelessWidget {
  const MessageListJumpChip({
    super.key,
    required this.label,
    this.icon,
    required this.onTap,
  });

  final String label;
  final List<List<dynamic>>? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return FloatingPill(
      padding: const EdgeInsets.symmetric(
        horizontal: FloatingConsts.pillSpacing,
        vertical: FloatingConsts.barInset,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(FloatingConsts.pillRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: FloatingConsts.barContentSize,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  AppHugeIcon(
                    icon: icon!,
                    size: FloatingConsts.barIconSize,
                    color: colorScheme.onSurface,
                  ),
                  const SizedBox(width: FloatingConsts.barInset * 2),
                ],
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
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
