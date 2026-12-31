import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/storage/file/file_uri.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../models/viewer_file.dart';
import '../../widgets/file_viewer_unavailable.dart';
import 'pdf_scrollbar.dart';
import 'pdf_viewer_controls.dart';

/// Displays a PDF as a continuous column of pages, with a draggable scrollbar,
/// a page counter and zoom buttons.
class PdfFileViewer extends StatefulWidget {
  const PdfFileViewer({super.key, required this.file});

  final ViewerFile file;

  @override
  State<PdfFileViewer> createState() => _PdfFileViewerState();
}

class _PdfFileViewerState extends State<PdfFileViewer> {
  static const double _maxInitialZoom = 1.5;

  static const double _bottomMargin = 100;

  final PdfViewerController _controller = PdfViewerController();
  int? _page;
  int? _pageCount;

  static double _initialZoom(
    PdfDocument document,
    PdfViewerController controller,
    double fitZoom,
    double coverZoom,
  ) => math.min(
    controller.viewSize.width / controller.documentSize.width,
    _maxInitialZoom,
  );

  void _onReady(PdfDocument document, PdfViewerController controller) {
    if (!mounted) return;
    setState(() {
      _page = controller.pageNumber ?? 1;
      _pageCount = document.pages.length;
    });
  }

  void _onPageChanged(int? page) {
    if (mounted && page != null) setState(() => _page = page);
  }

  List<Widget> _buildOverlays(
    BuildContext context,
    Size size,
    PdfViewerHandleLinkTap handleLinkTap,
  ) => [PdfScrollbar(controller: _controller)];

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final pageCount = _pageCount;
    final params = PdfViewerParams(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      boundaryMargin: const EdgeInsets.only(bottom: _bottomMargin),
      sizeDelegateProvider: const PdfViewerSizeDelegateProviderLegacy(
        calculateInitialZoom: _initialZoom,
      ),
      onViewerReady: _onReady,
      onPageChanged: _onPageChanged,
      viewerOverlayBuilder: _buildOverlays,
      loadingBannerBuilder: (_, _, _) =>
          const Center(child: CircularProgressIndicator()),
      errorBannerBuilder: (_, _, _, _) => const FileViewerUnavailable(),
    );
    final uri = widget.file.uri;

    return SafeArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          kIsWeb
              ? PdfViewer.uri(
                  Uri.parse(uri),
                  controller: _controller,
                  params: params,
                )
              : PdfViewer.file(
                  filePathFromUri(uri),
                  controller: _controller,
                  params: params,
                ),
          if (page != null && pageCount != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Center(
                child: PdfViewerControls(
                  controller: _controller,
                  page: page,
                  pageCount: pageCount,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
