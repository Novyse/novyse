import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/file_viewer/file_viewer.dart';
import 'package:novyse/ui/components/file_viewer/models/viewer_file.dart';
import 'package:novyse/ui/components/file_viewer/viewers/pdf/pdf_file_viewer.dart';
import 'package:novyse/ui/components/file_viewer/viewers/pdf/pdf_scrollbar.dart';
import 'package:novyse/ui/components/file_viewer/viewers/pdf/pdf_viewer_controls.dart';
import 'package:pdfrx/pdfrx.dart';

/// Minimal valid PDF with [pages] blank A4 pages.
String _blankPdf(int pages) {
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Count $pages /Kids '
        '[${[for (var i = 0; i < pages; i++) '${i + 3} 0 R'].join(' ')}] >>',
    for (var i = 0; i < pages; i++)
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] >>',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final (i, object) in objects.indexed) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n$object\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return out.toString();
}

void main() {
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await pdfrxInitialize();
  });

  setUp(() => dir = Directory.systemTemp.createTempSync('pdf_viewer_test'));
  tearDown(() {
    // PDFium may still hold the file for a moment on Windows.
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Left to the system temp cleanup.
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester,
    String content, {
    Size size = const Size(400, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final file = File('${dir.path}/doc.pdf')..writeAsStringSync(content);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: FileViewer(
            file: ViewerFile(
              uri: file.uri.toString(),
              name: 'doc.pdf',
              mimeType: 'application/pdf',
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  }

  PdfViewerController controllerOf(WidgetTester tester) => tester
      .widget<PdfViewerControls>(find.byType(PdfViewerControls))
      .controller;

  testWidgets('shows the page counter and fits the page width', (tester) async {
    await open(tester, _blankPdf(5));

    expect(find.byType(PdfFileViewer), findsOneWidget);
    expect(find.text('1 / 5'), findsOneWidget);
    final controller = controllerOf(tester);
    expect(
      controller.currentZoom,
      closeTo(400 / controller.documentSize.width, 0.01),
    );
    await close(tester);
  });

  testWidgets('a single page is not cropped on a phone', (tester) async {
    await open(tester, _blankPdf(1));

    expect(find.text('1 / 1'), findsOneWidget);
    final controller = controllerOf(tester);
    expect(
      controller.documentSize.width * controller.currentZoom,
      lessThanOrEqualTo(400.5),
    );
    await close(tester);
  });

  testWidgets('the zoom buttons change the zoom', (tester) async {
    await open(tester, _blankPdf(5));
    final controller = controllerOf(tester);
    final initial = controller.currentZoom;

    await tester.tap(find.byTooltip('Zoom in'));
    await settle(tester);
    expect(controller.currentZoom, closeTo(initial * 1.25, 0.01));

    await tester.tap(find.byTooltip('Zoom out'));
    await settle(tester);
    expect(controller.currentZoom, closeTo(initial, 0.01));
    await close(tester);
  });

  testWidgets('dragging the scrollbar to the end reaches the last page', (
    tester,
  ) async {
    await open(tester, _blankPdf(5));

    final thumb = find.descendant(
      of: find.byType(PdfScrollbar),
      matching: find.byType(GestureDetector),
    );
    await tester.drag(thumb, const Offset(0, 800));
    await settle(tester);

    expect(find.text('5 / 5'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the scrollbar can be dragged from the very edge of the view', (
    tester,
  ) async {
    await open(tester, _blankPdf(5));

    final thumb = find.descendant(
      of: find.byType(PdfScrollbar),
      matching: find.byType(GestureDetector),
    );
    // Last pixel column of the 400px wide view.
    await tester.dragFrom(
      Offset(399.5, tester.getCenter(thumb).dy),
      const Offset(0, 800),
    );
    await settle(tester);

    expect(find.text('5 / 5'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a corrupted file shows the unavailable message', (tester) async {
    await open(tester, 'not a pdf');

    expect(find.text('Unable to preview this file'), findsOneWidget);
    expect(find.byType(PdfViewerControls), findsNothing);
    await close(tester);
  });
}
