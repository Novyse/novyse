import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/message_send_handler.dart';

final l10n = lookupAppL10n(const Locale('en'));

MessageModel _message({String content = 'hello'}) => MessageModel(
  id: 9,
  chatUUID: 'chat-1',
  subID: 0,
  userUUID: 'me',
  content: content,
  createdAt: DateTime(2026, 1, 1),
);

late MessageSendHandler _handler;
late ProviderContainer _container;

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              _handler = MessageSendHandler(
                ref: ref,
                context: context,
                chatUUID: 'chat-1',
              );
              return const SizedBox();
            },
          ),
        ),
      ),
    ),
  );
  _container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold)),
  );
}

void main() {
  testWidgets('an empty draft sends nothing', (tester) async {
    await _pump(tester);

    await _handler.handleSendMessage();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('invalid files block the send', (tester) async {
    await _pump(tester);
    final draft = _container.read(chatDraftProvider('chat-1').notifier);
    draft.setFiles([
      {'name': 'good.txt'},
    ]);
    draft.setInvalidFiles([
      {'name': 'bad.exe'},
    ]);
    await tester.pump();

    await _handler.handleSendMessage();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('editing without a target is ignored', (tester) async {
    await _pump(tester);

    await _handler.handleEditMessage();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('editing with invalid files is blocked', (tester) async {
    await _pump(tester);
    final draft = _container.read(chatDraftProvider('chat-1').notifier);
    draft.setEditingMessage(_message());
    draft.setInvalidFiles([
      {'name': 'bad.exe'},
    ]);
    await tester.pump();

    await _handler.handleEditMessage();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('an empty edit is refused', (tester) async {
    await _pump(tester);
    final draft = _container.read(chatDraftProvider('chat-1').notifier);
    draft.setEditingMessage(_message());
    await tester.pump();

    await _handler.handleEditMessage();
    await tester.pump();

    expect(find.text(l10n.messageCannotBeEmpty), findsOneWidget);
  });
}
