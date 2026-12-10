import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';

Widget host(Widget child) => ProviderScope(
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('MessageBase', () {
    testWidgets('renders a text message', (tester) async {
      final msg = MessageModel(
        id: 1,
        chatUUID: 'c',
        userUUID: 'u',
        createdAt: DateTime(2024),
        content: 'hello world',
      );
      await tester.pumpWidget(host(MessageBase(message: msg)));
      await tester.pumpAndSettle();
      expect(find.text('hello world'), findsOneWidget);
    });

    testWidgets('renders a system message', (tester) async {
      final msg = MessageModel(
        id: 2,
        chatUUID: 'c',
        userUUID: 'u',
        createdAt: DateTime(2024),
        type: 'system',
        systemAction: 'CHAT_CREATED',
        content: 'chat created',
      );
      await tester.pumpWidget(host(MessageBase(message: msg)));
      await tester.pumpAndSettle();
      expect(find.byType(MessageBase), findsOneWidget);
    });

    testWidgets('renders selected in selection mode', (tester) async {
      final msg = MessageModel(
        id: 3,
        chatUUID: 'c',
        userUUID: 'u',
        createdAt: DateTime(2024),
        content: 'sel',
      );
      await tester.pumpWidget(
        host(
          MessageBase(
            message: msg,
            isSelected: true,
            isSelectionMode: true,
            onSelectionToggle: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('sel'), findsOneWidget);
    });
  });
}
