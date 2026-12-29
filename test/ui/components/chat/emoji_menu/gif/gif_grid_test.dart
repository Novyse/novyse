import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_grid.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_models.dart';

void main() {
  Widget app(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('the section header shows its title', (tester) async {
    await tester.pumpWidget(app(const GifSectionHeader(title: 'Recents')));

    expect(find.text('Recents'), findsOneWidget);
  });

  testWidgets('a card is tappable and wires the callback', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      app(
        GifCard(
          gif: const GifItem(
            id: 'g1',
            url: 'https://cdn.example/g1.gif',
            previewUrl: 'https://cdn.example/g1.gif',
            width: 200,
            height: 100,
          ),
          onTap: () => taps++,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(GifCard));
    expect(taps, 1);
  });

  testWidgets('the aspect ratio is clamped to the card bounds', (tester) async {
    Future<double?> ratioFor(double width, double height) async {
      await tester.pumpWidget(
        app(
          GifCard(
            gif: GifItem(
              id: 'g',
              url: 'https://cdn.example/g.gif',
              previewUrl: 'https://cdn.example/g.gif',
              width: width,
              height: height,
            ),
            onTap: () {},
          ),
        ),
      );
      await tester.pump();

      final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio));
      return aspect.aspectRatio;
    }

    expect(await ratioFor(200, 100), 2.0);
    expect(await ratioFor(10, 1000), 0.6);
    expect(await ratioFor(1000, 100), 2.5);
  });

  testWidgets('a gif without dimensions falls back to a square', (tester) async {
    await tester.pumpWidget(
      app(
        GifCard(
          gif: const GifItem(
            id: 'g',
            url: 'https://cdn.example/g.gif',
            previewUrl: 'https://cdn.example/g.gif',
          ),
          onTap: () {},
        ),
      ),
    );
    await tester.pump();

    final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(aspect.aspectRatio, 1.0);
  });
}
