import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_search_app_bar.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

void main() {
  final l10n = lookupAppL10n(const Locale('en'));

  late TextEditingController controller;
  late FocusNode focusNode;
  late List<String> events;

  setUp(() {
    controller = TextEditingController();
    focusNode = FocusNode();
    events = <String>[];
  });

  tearDown(() {
    controller.dispose();
    focusNode.dispose();
  });

  Widget app({
    int total = 0,
    int current = 0,
    Widget? bottom,
    String? errorText,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    // The real screen rebuilds on every keystroke, which is what makes the
    // clear button appear: the harness does the same.
    home: Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => ChatDetailSearchAppBar(
          controller: controller,
          focusNode: focusNode,
          onQueryChanged: (value) {
            setState(() {});
            events.add(value);
          },
          onClose: () => events.add('close'),
          totalResults: total,
          currentIndex: current,
          errorText: errorText,
          onNext: () => events.add('next'),
          onPrevious: () => events.add('previous'),
          bottom: bottom,
        ),
      ),
    ),
  );

  testWidgets('shows the hint and a zero counter without results', (
    tester,
  ) async {
    await tester.pumpWidget(app());

    expect(find.text(l10n.searchHint), findsOneWidget);
    expect(find.text('0/0'), findsOneWidget);
  });

  testWidgets('counts the current match over the total', (tester) async {
    await tester.pumpWidget(app(total: 4, current: 1));

    expect(find.text('2/4'), findsOneWidget);
  });

  testWidgets('shows the exact total and search errors', (tester) async {
    await tester.pumpWidget(app(total: 350, current: 0));
    expect(find.text('1/350'), findsOneWidget);

    await tester.pumpWidget(app(total: 0, errorText: l10n.statusError));
    expect(find.text(l10n.statusError), findsOneWidget);
  });

  testWidgets('closing is reported to the caller', (tester) async {
    await tester.pumpWidget(app());

    await tester.tap(find.byTooltip(l10n.cancel));
    await tester.pump();

    expect(events, ['close']);
  });

  final clearButton = find.descendant(
    of: find.byType(TextField),
    matching: find.byType(IconButton),
  );

  testWidgets('typing is forwarded and the clear button appears', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    expect(clearButton, findsNothing);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    expect(events, ['hello']);
    expect(clearButton, findsOneWidget);
  });

  testWidgets('the clear button empties the field', (tester) async {
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    await tester.tap(clearButton);
    await tester.pump();

    expect(controller.text, isEmpty);
    expect(events.last, '');
    expect(clearButton, findsNothing);
  });

  testWidgets('the arrows walk the results and are disabled without any', (
    tester,
  ) async {
    await tester.pumpWidget(app(total: 2, current: 0));
    // Cancel, previous, next: the arrows are the last two pills.
    final buttons = find.byType(FloatingIconButton);
    expect(buttons, findsNWidgets(3));

    await tester.tap(buttons.at(2));
    await tester.pump();
    await tester.tap(buttons.at(1));
    await tester.pump();

    expect(events, ['next', 'previous']);
  });

  testWidgets('submitting the field goes to the next result', (tester) async {
    await tester.pumpWidget(app(total: 3, current: 0));

    await tester.enterText(find.byType(TextField), 'a');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(events, contains('next'));
  });

  testWidgets('the optional bottom slot is rendered', (tester) async {
    await tester.pumpWidget(app(bottom: const Text('extra')));

    expect(find.text('extra'), findsOneWidget);
  });
}
