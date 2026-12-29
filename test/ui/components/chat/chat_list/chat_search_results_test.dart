import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/ui/components/chat/chat_list/chat_search_results.dart';
import 'package:novyse/ui/components/chat/chat_list_item.dart';

Widget host(Widget sliver) => ProviderScope(
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: CustomScrollView(slivers: [sliver]),
    ),
  ),
);

ChatSearchResults results({
  List<ChatModel> localChats = const [],
  List<ChatModel> remoteChats = const [],
  List<Map<String, dynamic>> matchedMessages = const [],
  bool messagesLoading = false,
  bool remoteLoading = false,
}) {
  return ChatSearchResults(
    localChats: localChats,
    remoteChats: remoteChats,
    matchedMessages: matchedMessages,
    messagesLoading: messagesLoading,
    remoteLoading: remoteLoading,
    query: 'ada',
    selectedChatUUID: null,
    onOpenChat: (_) {},
    onOpenMessage: (_) {},
  );
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('shows the empty state when nothing matches', (tester) async {
    await tester.pumpWidget(host(results()));

    expect(find.text(l10n.searchNoResults), findsOneWidget);
    expect(find.text(l10n.searchChats.toUpperCase()), findsOneWidget);
    expect(find.text(l10n.searchGlobalChats.toUpperCase()), findsNothing);
    expect(find.text(l10n.searchMessages.toUpperCase()), findsNothing);
  });

  testWidgets('lists the local chats', (tester) async {
    await tester.pumpWidget(
      host(
        results(
          localChats: const [
            ChatModel(uuid: 'c1', name: 'Ada team', type: 'GROUP'),
            ChatModel(uuid: 'c2', name: 'Bob', type: 'DM'),
          ],
        ),
      ),
    );

    expect(find.text(l10n.searchNoResults), findsNothing);
    expect(find.byType(ChatListItem), findsNWidgets(2));
  });

  testWidgets('shows the global spinner while remote chats load', (
    tester,
  ) async {
    await tester.pumpWidget(host(results(remoteLoading: true)));

    expect(find.text(l10n.searchGlobalChats.toUpperCase()), findsOneWidget);
    // One spinner in the header, one in the body.
    expect(find.byType(CircularProgressIndicator), findsNWidgets(2));
  });

  testWidgets('lists remote chats without a spinner once loaded', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        results(
          remoteChats: const [ChatModel(uuid: 'r1', name: 'Remote')],
        ),
      ),
    );

    expect(find.text(l10n.searchGlobalChats.toUpperCase()), findsOneWidget);
    expect(find.byType(ChatListItem), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows the message spinner while messages load', (tester) async {
    await tester.pumpWidget(host(results(messagesLoading: true)));

    expect(find.text(l10n.searchMessages.toUpperCase()), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('lists the matched messages', (tester) async {
    await tester.pumpWidget(
      host(
        results(
          matchedMessages: const [
            {
              'id': 1,
              'chatUUID': 'c1',
              'subID': 0,
              'senderUUID': 'u1',
              'content': 'ada here',
              'created_at': '2026-01-01T10:00:00.000Z',
            },
          ],
        ),
      ),
    );

    expect(find.text(l10n.searchMessages.toUpperCase()), findsOneWidget);
    // The chat and the sender both fall back to the unknown label.
    expect(find.text(l10n.chatUnknown), findsWidgets);
  });
}
