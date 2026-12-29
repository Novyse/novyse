import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/actions/reply_bar.dart';

class _Users extends UserNotifier {
  _Users(this.seed);

  final UserStoreState seed;

  @override
  UserStoreState build() => seed;
}

MessageModel _message({
  dynamic id = 1,
  String userUUID = 'u1',
  String? content = 'the original text',
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  userUUID: userUUID,
  createdAt: DateTime(2026, 1, 1),
  content: content,
);

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        userStoreProvider.overrideWith(
          () => _Users(
            const UserStoreState(
              localUserUUID: 'me',
              users: {'u1': UserModel(uuid: 'u1', name: 'Alice')},
            ),
          ),
        ),
      ],
    );
  });

  tearDown(() => container.dispose());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ReplyBar(chatUUID: 'chat-1')),
        ),
      ),
    );
    await tester.pump();
  }

  ChatDraftNotifier draft() => container.read(chatDraftProvider('chat-1').notifier);

  testWidgets('renders nothing without a reply', (tester) async {
    await pump(tester);

    expect(find.byType(Row), findsNothing);
  });

  testWidgets('shows the sender name and the quoted text', (tester) async {
    draft().addReply(_message());

    await pump(tester);

    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('the original text'), findsOneWidget);
  });

  testWidgets('falls back to the uuid for an unknown sender', (tester) async {
    draft().addReply(_message(userUUID: 'ghost'));

    await pump(tester);

    expect(find.text('ghost'), findsOneWidget);
  });

  testWidgets('a quote slice narrows the text', (tester) async {
    draft().addReply(
      _message(content: 'the original text'),
      rangeStart: 4,
      rangeEnd: 12,
    );

    await pump(tester);

    expect(find.text('original'), findsOneWidget);
    expect(find.text('the original text'), findsNothing);
  });

  testWidgets('out-of-range quote offsets are clamped', (tester) async {
    draft().addReply(
      _message(content: 'ab'),
      rangeStart: -5,
      rangeEnd: 99,
    );

    await pump(tester);

    expect(find.text('ab'), findsOneWidget);
  });

  testWidgets('a quote with no content shows an empty line', (tester) async {
    draft().addReply(_message(content: null), rangeStart: 0, rangeEnd: 3);

    await pump(tester);

    expect(find.text(''), findsOneWidget);
  });

  testWidgets('every reply gets its own row', (tester) async {
    draft().addReply(_message(id: 1, content: 'first'));
    draft().addReply(_message(id: 2, userUUID: 'u2', content: 'second'));

    await pump(tester);

    expect(find.text('first'), findsOneWidget);
    // The unknown second sender falls back to its uuid.
    expect(find.text('u2'), findsOneWidget);
  });

  testWidgets('the cancel button drops that reply', (tester) async {
    draft().addReply(_message(id: 7));

    await pump(tester);
    expect(container.read(chatDraftProvider('chat-1')).replyingTo, hasLength(1));

    await tester.tap(find.byType(InkWell).last);
    await tester.pump();

    expect(container.read(chatDraftProvider('chat-1')).replyingTo, isEmpty);
  });
}
