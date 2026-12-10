import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('FloatingPill', () {
    testWidgets('enforces the 48 outer box for short content', (tester) async {
      await tester.pumpWidget(
        host(
          const FloatingPill(
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );

      final size = tester.getSize(find.byType(FloatingPill));
      expect(size.width, FloatingConsts.barOuterSize);
      expect(size.height, FloatingConsts.barOuterSize);
    });

    testWidgets('shrink-wraps when the minimum is disabled', (tester) async {
      await tester.pumpWidget(
        host(
          const FloatingPill(
            enforceMinSize: false,
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );

      final size = tester.getSize(find.byType(FloatingPill));
      expect(size.width, 10);
      expect(size.height, 10);
    });

    testWidgets('applies the custom radius and padding', (tester) async {
      await tester.pumpWidget(
        host(
          const FloatingPill(
            radius: 12,
            padding: EdgeInsets.all(6),
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );

      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(clip.borderRadius, BorderRadius.circular(12));
      final container = tester.widget<Container>(find.byType(Container).last);
      expect(container.padding, const EdgeInsets.all(6));
    });
  });

  group('FloatingIconButton', () {
    testWidgets('fills the pill content with a 44 box', (tester) async {
      await tester.pumpWidget(
        host(
          FloatingIconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: () {},
          ),
        ),
      );

      final size = tester.getSize(find.byType(IconButton));
      expect(size, const Size(FloatingConsts.iconButtonSize, FloatingConsts.iconButtonSize));
      expect(size.width, 44);
      expect(find.byTooltip('Close'), findsOneWidget);
    });

    testWidgets('forwards taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          FloatingIconButton(
            icon: const Icon(Icons.close),
            onPressed: () => taps++,
          ),
        ),
      );

      await tester.tap(find.byType(IconButton));
      expect(taps, 1);
    });
  });

  group('FloatingConsts', () {
    test('keeps the derived metrics consistent', () {
      expect(
        FloatingConsts.iconButtonSize,
        FloatingConsts.barOuterSize - FloatingConsts.barInset * 2,
      );
      expect(
        FloatingConsts.subHeaderInnerPadding,
        const EdgeInsets.all(2),
      );
      expect(FloatingConsts.searchFieldHeight, FloatingConsts.barContentSize);
    });

    test('subtitle style highlights the primary color', () {
      final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);

      expect(
        FloatingConsts.subtitleStyle(scheme, highlighted: true).color,
        scheme.primary,
      );
      expect(
        FloatingConsts.subtitleStyle(scheme).color,
        scheme.onSurfaceVariant,
      );
    });
  });
}
