import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Shared layout for every settings row (adapts the `production`
/// `SettingsRow.tsx` to Flutter, split per row type).
///
/// Renders an optional leading icon (35x35, radius 10, tinted background
/// like `production`), a title + optional subtitle column, and a [trailing]
/// slot owned by each concrete row (arrow, switch, value text, radio...).
class SettingsBaseRow extends StatelessWidget {
  final List<List<dynamic>>? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final String? errorText;

  /// Uses [ColorScheme.error] for icon and title instead of primary/onSurface.
  final bool danger;

  /// Greys out the title, the plain subtitle and the trailing slot, leaving
  /// [subtitleWidget] at full strength: the way out of a disabled row (a link
  /// to install what it needs) must still look alive.
  final bool dimmed;

  final VoidCallback? onTap;
  final Widget? trailing;

  const SettingsBaseRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.errorText,
    this.danger = false,
    this.dimmed = false,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final rowColor = danger ? colorScheme.error : colorScheme.primary;
    final rowIcon = icon;

    final Widget? leadingWidget =
        leading ??
        (rowIcon != null
            ? Container(
                width: 35,
                height: 35,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  color: rowColor.withValues(alpha: 0.08),
                ),
                alignment: Alignment.center,
                child: AppHugeIcon(icon: rowIcon, size: 20, color: rowColor),
              )
            : null);

    final subtitleText = subtitle;
    final dim = dimmed ? 0.5 : 1.0;

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 15),
      child: Row(
        children: [
          if (leadingWidget != null) ...[
            leadingWidget,
            const SizedBox(width: 15),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: dim,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 15,
                      color: danger ? colorScheme.error : colorScheme.onSurface,
                    ),
                  ),
                ),
                if (subtitleWidget != null) ...[
                  const SizedBox(height: 2),
                  subtitleWidget!,
                ] else if (subtitleText != null && subtitleText.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Opacity(
                    opacity: dim,
                    child: Text(
                      subtitleText,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                if (errorText != null && errorText!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    errorText!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            Opacity(opacity: dim, child: trailing!),
          ],
        ],
      ),
    );

    final tap = onTap;
    if (tap == null) return content;
    // Transparent material so the ink splash works even when the row is
    // used outside of a Card/SettingsSection.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: tap, child: content),
    );
  }
}

/// Square hit target so the ripple stays circular (compact IconButton was oval).
class SettingsClearButton extends StatelessWidget {
  const SettingsClearButton({super.key, required this.onPressed, this.tooltip});

  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
        ),
        tooltip: tooltip,
        icon: const AppHugeIcon(
          icon: HugeIcons.strokeRoundedCancel01,
          size: 18,
        ),
        onPressed: onPressed,
      ),
    );
  }
}
