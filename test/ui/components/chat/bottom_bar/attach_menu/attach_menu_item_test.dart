import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/bottom_bar/attach_menu/attach_menu_item.dart';

Widget host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('AttachMenuAction', () {
    test('only media and file are enabled', () {
      for (final action in AttachMenuAction.values) {
        expect(
          action.enabled,
          action == AttachMenuAction.media || action == AttachMenuAction.file,
          reason: action.name,
        );
      }
    });

    test('every action has an icon and a localized label', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final it = lookupAppLocalizations(const Locale('it'));

      for (final action in AttachMenuAction.values) {
        expect(action.icon, isNotEmpty, reason: action.name);
        expect(action.label(l10n), isNotEmpty, reason: action.name);
        expect(action.label(it), isNotEmpty, reason: action.name);
      }
    });

    test('labels are distinct per action', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final labels = {
        for (final action in AttachMenuAction.values) action.label(l10n),
      };

      expect(labels, hasLength(AttachMenuAction.values.length));
      expect(labels, containsAll(['Media', 'File']));
    });
  });

  group('AttachMenuItem', () {
    testWidgets('renders the label and forwards taps when enabled', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          AttachMenuItem(
            action: AttachMenuAction.file,
            label: 'File',
            icon: AttachMenuAction.file.icon,
            enabled: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.text('File'), findsOneWidget);
      expect(find.byTooltip('File'), findsOneWidget);

      await tester.tap(find.text('File'));
      expect(taps, 1);
    });

    testWidgets('ignores taps when disabled', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          AttachMenuItem(
            action: AttachMenuAction.poll,
            label: 'Poll',
            icon: AttachMenuAction.poll.icon,
            enabled: false,
            onPressed: () => taps++,
          ),
        ),
      );

      final opacity = tester.widget<Opacity>(find.byType(Opacity));
      expect(opacity.opacity, 0.45);

      await tester.tap(find.text('Poll'));
      expect(taps, 0);
    });

    testWidgets('lays out vertically on the request', (tester) async {
      await tester.pumpWidget(
        host(
          AttachMenuItem(
            action: AttachMenuAction.media,
            label: 'Media',
            icon: HugeIcons.strokeRoundedAlbum01,
            enabled: true,
            onPressed: () {},
            axis: Axis.vertical,
          ),
        ),
      );

      expect(find.byType(Row), findsOneWidget);
      expect(find.byType(Column), findsNothing);
      expect(find.text('Media'), findsOneWidget);
    });

    testWidgets('lays out horizontally by default', (tester) async {
      await tester.pumpWidget(
        host(
          AttachMenuItem(
            action: AttachMenuAction.media,
            label: 'Media',
            icon: HugeIcons.strokeRoundedAlbum01,
            enabled: true,
            onPressed: () {},
          ),
        ),
      );

      expect(find.byType(Column), findsOneWidget);
    });
  });
}
