import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/responsiveOverlay/responsive_overlay.dart';

/// Mounts a page with a button that opens [show] and returns the value the
/// overlay pops with, so both the chrome and the result can be asserted.
Future<void> openOverlay(
  WidgetTester tester,
  Future<void> Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('OverlayDialog', () {
    testWidgets('shows title, subtitle and body', (tester) async {
      await openOverlay(
        tester,
        (context) => OverlayDialog.show<void>(
          context,
          title: 'Delete chat',
          subtitle: 'This cannot be undone',
          child: const Text('body'),
        ),
      );

      expect(find.byType(OverlayDialog), findsOneWidget);
      expect(find.text('Delete chat'), findsOneWidget);
      expect(find.text('This cannot be undone'), findsOneWidget);
      expect(find.text('body'), findsOneWidget);
      // Scrollable bodies are wrapped in a scroll view.
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });

    testWidgets('pops with the value chosen by the body', (tester) async {
      String? result;
      await openOverlay(tester, (context) async {
        result = await OverlayDialog.show<String>(
          context,
          title: 'Pick',
          child: Builder(
            builder: (inner) => TextButton(
              onPressed: () => Navigator.of(inner).pop('picked'),
              child: const Text('confirm'),
            ),
          ),
        );
      });

      await tester.tap(find.text('confirm'));
      await tester.pumpAndSettle();

      expect(result, 'picked');
      expect(find.byType(OverlayDialog), findsNothing);
    });

    testWidgets('does not scroll a non-scrollable dialog', (tester) async {
      await openOverlay(
        tester,
        (context) => OverlayDialog.show<void>(
          context,
          title: 'Fixed',
          scrollable: false,
          child: const Text('body'),
        ),
      );

      expect(find.byType(SingleChildScrollView), findsNothing);
    });
  });

  group('OverlayBottomSheet', () {
    testWidgets('shows title and body in a sheet', (tester) async {
      await openOverlay(
        tester,
        (context) => OverlayBottomSheet.show<void>(
          context,
          title: 'Filters',
          subtitle: 'Pick one',
          child: const Text('sheet body'),
        ),
      );

      expect(find.byType(OverlayBottomSheet), findsOneWidget);
      expect(find.text('Filters'), findsOneWidget);
      expect(find.text('Pick one'), findsOneWidget);
      expect(find.text('sheet body'), findsOneWidget);
      // The sheet has no close button of its own.
      expect(find.byIcon(Icons.close), findsNothing);
    });
  });

  group('ResponsiveOverlay', () {
    testWidgets('modal mode always uses a dialog', (tester) async {
      await openOverlay(
        tester,
        (context) => ResponsiveOverlay.show<void>(
          context: context,
          title: 'Modal',
          mode: ResponsiveOverlayMode.modal,
          child: const Text('body'),
        ),
      );

      expect(find.byType(OverlayDialog), findsOneWidget);
      expect(find.byType(OverlayBottomSheet), findsNothing);
    });

    testWidgets('bottomsheet mode always uses a sheet', (tester) async {
      await openOverlay(
        tester,
        (context) => ResponsiveOverlay.show<void>(
          context: context,
          title: 'Sheet',
          mode: ResponsiveOverlayMode.bottomsheet,
          child: const Text('body'),
        ),
      );

      expect(find.byType(OverlayBottomSheet), findsOneWidget);
      expect(find.byType(OverlayDialog), findsNothing);
    });

    testWidgets('dynamic mode picks the dialog on the test platform', (
      tester,
    ) async {
      await openOverlay(
        tester,
        (context) => ResponsiveOverlay.show<void>(
          context: context,
          title: 'Dynamic',
          child: const Text('body'),
        ),
      );

      // `flutter test` runs as a desktop platform, never as mobile.
      expect(find.byType(OverlayDialog), findsOneWidget);
    });
  });

  group('showOverlayConfirm', () {
    testWidgets('confirms and returns true', (tester) async {
      bool? confirmed;
      await openOverlay(tester, (context) async {
        confirmed = await showOverlayConfirm(
          context,
          title: 'Delete',
          message: 'This deletes the chat.',
          confirmLabel: 'Delete',
          cancelLabel: 'Cancel',
          isDanger: true,
        );
      });

      expect(find.text('This deletes the chat.'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(confirmed, isTrue);
    });

    testWidgets('cancels and returns false', (tester) async {
      bool? confirmed;
      await openOverlay(tester, (context) async {
        confirmed = await showOverlayConfirm(
          context,
          title: 'Delete',
          confirmLabel: 'Delete',
        );
      });

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(confirmed, isFalse);
    });

    testWidgets('uses a custom cancel label and hides an empty message', (
      tester,
    ) async {
      await openOverlay(
        tester,
        (context) => showOverlayConfirm(
          context,
          title: 'Leave',
          message: '',
          confirmLabel: 'Leave',
          cancelLabel: 'Stay',
        ),
      );

      expect(find.text('Stay'), findsOneWidget);
      expect(find.text(''), findsNothing);
    });
  });
}
