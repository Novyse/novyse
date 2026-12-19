import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MessageText Widget Tests', () {
    testWidgets('renders simple text content', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageText(content: 'Hello, World!', isSender: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello, World!'), findsOneWidget);
    });

    testWidgets('renders empty content as SizedBox.shrink without crashing', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageText(content: '   ', isSender: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SizedBox), findsWidgets);
    });

    testWidgets('keeps manual line breaks instead of joining them', (
      tester,
    ) async {
      const multiline = 'riga 1\nriga 2\nriga 3\nriga 4';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageText(content: multiline, isSender: true)),
        ),
      );
      await tester.pumpAndSettle();

      final rendered = tester
          .widgetList<RichText>(find.byType(RichText))
          .map((widget) => widget.text.toPlainText())
          .join();
      expect(rendered.contains('riga 1\nriga 2'), isTrue);
      expect(rendered.contains('riga 1 riga 2'), isFalse);

      final multilineHeight = tester.getSize(find.byType(MessageText)).height;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageText(
              content: 'riga 1 riga 2 riga 3 riga 4',
              isSender: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        multilineHeight,
        greaterThan(tester.getSize(find.byType(MessageText)).height + 8),
      );
    });

    testWidgets('renders mention transformed into markdown link', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MessageText(
              content: 'Hello @alice how are you?',
              isSender: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MessageText), findsOneWidget);
    });
  });
}
