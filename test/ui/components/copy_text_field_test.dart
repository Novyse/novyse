import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/copy_text_field.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clipboard = <String>[];

  setUp(() {
    clipboard.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('shows the value and copies it', (tester) async {
    await tester.pumpWidget(
      _app(
        const CopyTextField(
          value: 'secret-value',
          copyTooltip: 'Copy',
          copiedTooltip: 'Copied',
          copiedDuration: Duration(milliseconds: 10),
        ),
      ),
    );

    expect(find.text('secret-value'), findsOneWidget);
    expect(find.byTooltip('Copy'), findsOneWidget);

    await tester.tap(find.byType(IconButton));
    await tester.pump();

    expect(clipboard, ['secret-value']);
    expect(find.byTooltip('Copied'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byTooltip('Copy'), findsOneWidget);
  });

  testWidgets('resets the copied state when the value changes', (tester) async {
    Widget build(String value) => _app(
      CopyTextField(
        value: value,
        copyTooltip: 'Copy',
        copiedTooltip: 'Copied',
        copiedDuration: const Duration(seconds: 10),
      ),
    );

    await tester.pumpWidget(build('one'));
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byTooltip('Copied'), findsOneWidget);

    await tester.pumpWidget(build('two'));
    expect(find.byTooltip('Copy'), findsOneWidget);
    expect(find.text('two'), findsOneWidget);
  });
}
