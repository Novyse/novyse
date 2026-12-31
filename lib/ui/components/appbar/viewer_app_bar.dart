import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/effects/progressive_opacity_background.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Floating glass app bar shared by the fullscreen viewers (media and files),
/// so they always look the same: back pill, title pill and actions pill.
class ViewerAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ViewerAppBar({super.key, this.title, this.actions = const []});

  /// The title pill is hidden when null.
  final String? title;

  /// Buttons of the trailing pill, usually [FloatingIconButton]s.
  final List<Widget> actions;

  static const double _topPadding = 12;
  static const double _fadeHeight = 4;

  @override
  Size get preferredSize => const Size.fromHeight(
    _topPadding + FloatingConsts.barOuterSize + _fadeHeight,
  );

  @override
  Widget build(BuildContext context) {
    final title = this.title;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).colorScheme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ProgressiveOpacityBackground(
        fadeHeight: _fadeHeight,
        padding: const EdgeInsets.fromLTRB(12, _topPadding, 12, 0),
        child: Row(
          children: [
            FloatingPill(
              padding: FloatingConsts.iconPillPadding,
              child: FloatingIconButton(
                icon: const AppHugeIcon(
                  icon: HugeIcons.strokeRoundedArrowLeft01,
                ),
                tooltip: AppLocalizations.of(context)?.back ?? 'Back',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            const SizedBox(width: FloatingConsts.pillSpacing),
            Expanded(
              child: title == null
                  ? const SizedBox.shrink()
                  : _TitlePill(title: title),
            ),
            const SizedBox(width: FloatingConsts.pillSpacing),
            if (actions.isEmpty)
              // Balances the back pill so the title stays centered.
              const SizedBox(width: FloatingConsts.iconPillOuterSize)
            else
              FloatingPill(
                padding: FloatingConsts.iconPillPadding,
                child: Row(mainAxisSize: MainAxisSize.min, children: actions),
              ),
          ],
        ),
      ),
    );
  }
}

class _TitlePill extends StatelessWidget {
  const _TitlePill({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return FloatingPill(
      radius: FloatingConsts.centralRadius,
      padding: FloatingConsts.centralTitlePadding,
      child: SizedBox(
        height: FloatingConsts.centralMinHeight,
        child: Center(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: FloatingConsts.titleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
