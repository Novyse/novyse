import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/themes/scrollbar_tokens.dart';
import 'package:pdfrx/pdfrx.dart';

/// Scrollbar on the right edge of the PDF, styled with [AppScrollbarTokens]
/// like every other scrollbar in the app. Hidden when the whole document fits
/// in the view.
class PdfScrollbar extends StatelessWidget {
  const PdfScrollbar({super.key, required this.controller});

  final PdfViewerController controller;

  static const double _touchWidth = 28;

  /// Visual gap between the bar and the edge of the view.
  static const double _edgeGap = 2;

  double _thumbLength() {
    if (!controller.isReady) return AppScrollbarTokens.minThumbLength;
    final documentHeight =
        controller.documentSize.height +
        (controller.params.boundaryMargin?.vertical ?? 0);
    return math.max(
      AppScrollbarTokens.minThumbLength,
      controller.viewSize.height *
          controller.visibleRect.height /
          documentHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PdfViewerScrollThumb(
      controller: controller,
      thumbSize: Size(_touchWidth, _thumbLength()),
      // The gap from the edge is inside the touch target: an outer margin
      // would let the pointer drag the page instead of the scrollbar there.
      margin: 0,
      thumbBuilder: (context, size, pageNumber, controller) => Container(
        color: Colors.transparent,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: _edgeGap),
        child: Container(
          width: AppScrollbarTokens.thickness,
          height: size.height,
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.5),
            borderRadius: const BorderRadius.all(AppScrollbarTokens.radius),
          ),
        ),
      ),
    );
  }
}
