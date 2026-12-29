import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_model.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/chat/message/message_reply_previews.dart';

void main() {
  testWidgets('shows a placeholder while a missing reply is resolved', (
    tester,
  ) async {
    final completer = Completer<MessageModel?>();
    final message = MessageModel(
      id: 1,
      chatUUID: 'chat-1',
      userUUID: 'u2',
      content: 'reply',
      createdAt: DateTime(2026, 1, 1, 10),
      replyTos: const [
        {'chatUUID': 'chat-1', 'subID': 0, 'messageID': 99},
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: buildMessageReplyPreviews(
                context,
                message: message,
                getMessage: (_, _, _) => null,
                lookupMessage: (_, _, _) => completer.future,
                getUser: (_) => null,
                onReplyTap: null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('reply-preview-placeholder')),
      findsOneWidget,
    );
    expect(find.byType(MessageReply), findsNothing);

    completer.complete(
      MessageModel(
        id: 99,
        chatUUID: 'chat-1',
        userUUID: 'u2',
        content: 'quoted',
        createdAt: DateTime(2026, 1, 1, 9),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey('reply-preview-placeholder')),
      findsNothing,
    );
    expect(find.byType(MessageReply), findsOneWidget);
  });
}
