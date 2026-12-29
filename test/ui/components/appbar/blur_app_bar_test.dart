import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/appbar/blur_app_bar.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(body: child),
    );

void main() {
  test('preferred size grows with the bottom bar', () {
    expect(const BlurAppBar().preferredSize.height, kToolbarHeight);
    const withBottom = BlurAppBar(bottom: _FakeBottom(48));
    expect(withBottom.preferredSize.height, kToolbarHeight + 48);
  });

  testWidgets('renders title, leading and actions', (tester) async {
    await tester.pumpWidget(
      _app(
        const BlurAppBar(
          title: Text('Hello'),
          leading: Icon(Icons.arrow_back),
          actions: [Icon(Icons.search)],
        ),
      ),
    );
    expect(find.text('Hello'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
  });

  testWidgets('blur layer follows the scrolledUnder listenable', (
    tester,
  ) async {
    final notifier = ValueNotifier<bool>(false);
    addTearDown(notifier.dispose);
    await tester.pumpWidget(
      _app(BlurAppBar(scrolledUnder: notifier, title: const Text('T'))),
    );
    expect(find.byType(BackdropFilter), findsNothing);

    notifier.value = true;
    await tester.pump();
    expect(find.byType(BackdropFilter), findsOneWidget);

    notifier.value = false;
    await tester.pump();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('dark theme uses the light overlay style', (tester) async {
    await tester.pumpWidget(
      _app(const BlurAppBar(title: Text('T')), brightness: Brightness.dark),
    );
    final bar = tester.widget<AppBar>(find.byType(AppBar));
    expect(bar.systemOverlayStyle, SystemUiOverlayStyle.light);
  });
}

class _FakeBottom extends StatelessWidget implements PreferredSizeWidget {
  const _FakeBottom(this.height);
  final double height;
  @override
  Size get preferredSize => Size.fromHeight(height);
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
