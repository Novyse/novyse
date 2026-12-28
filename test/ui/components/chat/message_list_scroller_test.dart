import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/active_chat_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/ui/components/chat/message_list_scroller.dart';

class _StubMessages extends MessageListNotifier {
  static MessageListState seed = const MessageListState();
  static int fetches = 0;

  @override
  MessageListState build(({String chatUUID, int subID}) arg) => seed;

  @override
  Future<void> init({int limit = 50}) async {}

  @override
  Future<void> loadMore({int limit = 50}) async {}

  @override
  Future<MessageModel?> fetchMessageById(dynamic messageId) async {
    fetches++;
    return null;
  }
}

class _Scroller extends ConsumerStatefulWidget {
  const _Scroller({this.highlight});

  final dynamic highlight;

  @override
  ConsumerState<_Scroller> createState() => _ScrollerState();
}

class _ScrollerState extends ConsumerState<_Scroller> with MessageListScroller {
  final _contexts = <String, BuildContext>{};
  final _controller = ScrollController();

  @override
  String get chatUUID => 'chat-1';

  @override
  int get subID => 0;

  @override
  dynamic get highlightedMessageId => widget.highlight;

  @override
  Map<String, BuildContext> get itemContexts => _contexts;

  @override
  ScrollController get effectiveController => _controller;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      chatMessagesProvider((chatUUID: chatUUID, subID: subID)),
    );
    return Scaffold(
      body: ListView(
        controller: _controller,
        children: [
          for (final message in state.messages)
            Builder(
              key: ValueKey('row-${message.id}'),
              builder: (ctx) {
                _contexts[message.id.toString()] = ctx;
                return SizedBox(
                  height: 60,
                  child: Text('msg-${message.id}'),
                );
              },
            ),
        ],
      ),
    );
  }
}

MessageModel _message(int id) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: 'u2',
  content: 'message $id',
  createdAt: DateTime(2026, 1, 2, 10).add(Duration(minutes: id)),
);

Future<_ScrollerState> _pump(
  WidgetTester tester, {
  MessageListState? state,
  dynamic highlight,
}) async {
  _StubMessages.seed =
      state ??
      MessageListState(
        historyLoaded: true,
        messages: [for (var i = 40; i >= 1; i--) _message(i)],
      );
  _StubMessages.fetches = 0;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [chatMessagesProvider.overrideWith(_StubMessages.new)],
      child: MaterialApp(home: _Scroller(highlight: highlight)),
    ),
  );
  await tester.pump();
  return tester.state<_ScrollerState>(find.byType(_Scroller));
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(_Scroller)));

void main() {
  testWidgets('scrollToHighlighted is a no-op without a target', (
    tester,
  ) async {
    final state = await _pump(tester);

    state.scrollToHighlighted();
    await tester.pump();

    expect(state.jumpHighlightedMessageId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrollToHighlighted reaches a displayed message', (
    tester,
  ) async {
    final state = await _pump(tester, highlight: 2);

    state.scrollToHighlighted();
    await tester.pumpAndSettle();

    expect(state.jumpHighlightedMessageId, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('handleScrollTarget fetches, highlights and clears the target', (
    tester,
  ) async {
    final state = await _pump(tester);
    final container = _container(tester);
    container.read(activeChatProvider.notifier).setScrollToMessageID('3');

    await state.handleScrollTarget('3', rangeStart: 1, rangeEnd: 4);
    await tester.pump();

    expect(_StubMessages.fetches, 1);
    expect(state.jumpHighlightedMessageId, '3');
    expect(state.jumpRangeStart, 1);
    expect(state.jumpRangeEnd, 4);
    expect(container.read(activeChatProvider).scrollToMessageID, isNull);

    await tester.pump(const Duration(milliseconds: 2100));

    expect(state.jumpHighlightedMessageId, isNull);
    expect(state.jumpRangeStart, isNull);
    expect(state.jumpRangeEnd, isNull);
  });

  testWidgets('handleScrollTarget works without a range', (tester) async {
    final state = await _pump(tester);

    await state.handleScrollTarget('5');
    await tester.pump();

    expect(state.jumpHighlightedMessageId, '5');
    expect(state.jumpRangeStart, isNull);
    expect(state.jumpRangeEnd, isNull);

    await tester.pump(const Duration(milliseconds: 2100));
  });

  testWidgets('dispose cancels the highlight timer', (tester) async {
    final state = await _pump(tester);
    await state.handleScrollTarget('5');
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 2100));

    expect(tester.takeException(), isNull);
  });
}
