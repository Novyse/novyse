import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:pdfrx/pdfrx.dart';

/// Floating glass pill with the page counter and the zoom buttons.
///
/// Build it only once the viewer of [controller] is ready.
class PdfViewerControls extends StatelessWidget {
  const PdfViewerControls({
    super.key,
    required this.controller,
    required this.page,
    required this.pageCount,
  });

  final PdfViewerController controller;
  final int page;
  final int pageCount;

  static const double _zoomStep = 1.25;

  /// Tolerance when comparing zoom levels, which come from a matrix.
  static const double _epsilon = 0.001;

  void _zoomBy(double factor) {
    if (!controller.isReady) return;
    final zoom = (controller.currentZoom * factor).clamp(
      controller.minScale,
      controller.maxScale,
    );
    controller.setZoom(controller.centerPosition, zoom);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return FloatingPill(
      padding: FloatingConsts.iconPillPadding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '$page / $pageCount',
              style: FloatingConsts.titleStyle.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          // Follows every zoom change, pinch and mouse wheel included.
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final ready = controller.isReady;
              final canZoomOut =
                  ready &&
                  controller.currentZoom > controller.minScale + _epsilon;
              final canZoomIn =
                  ready &&
                  controller.currentZoom < controller.maxScale - _epsilon;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ZoomButton(
                    icon: HugeIcons.strokeRoundedSearchMinus,
                    tooltip: l10n?.zoomOut ?? 'Zoom out',
                    onPressed: canZoomOut ? () => _zoomBy(1 / _zoomStep) : null,
                  ),
                  _ZoomButton(
                    icon: HugeIcons.strokeRoundedSearchAdd,
                    tooltip: l10n?.zoomIn ?? 'Zoom in',
                    onPressed: canZoomIn ? () => _zoomBy(_zoomStep) : null,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final List<List<dynamic>> icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return FloatingIconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: AppHugeIcon(
        icon: icon,
        color: onPressed == null ? color.withValues(alpha: 0.38) : color,
      ),
    );
  }
}
