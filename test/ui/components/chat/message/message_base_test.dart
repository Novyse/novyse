import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/message/message_base.dart';
import 'package:novyse/ui/components/chat/message/message_row_gestures.dart';
import 'package:novyse/ui/components/chat/message/message_system.dart';
import 'package:novyse/ui/components/chat/message/message_text.dart';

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

  testWidgets('system message forwards taps and renders reactions', (
    tester,
  ) async {
    Offset? menuPosition;
    final msg = MessageModel(
      id: 4,
      chatUUID: 'c',
      userUUID: 'u',
      createdAt: DateTime(2024),
      type: 'system',
      systemAction: 'CHAT_CREATED',
      content: 'chat created',
      reactions: const [
        {'emoji': '👍', 'userUUIDs': ['u']},
      ],
    );
    await tester.pumpWidget(
      host(
        MessageBase(
          message: msg,
          onOpenContextMenu: (pos, _) => menuPosition = pos,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final system = tester.widget<MessageSystem>(find.byType(MessageSystem));
    system.onOpenContextMenu!(const Offset(4, 8));
    await tester.pump();
    expect(menuPosition, const Offset(4, 8));
    expect(find.text('👍'), findsOneWidget);
  });

  testWidgets('row background and message text callbacks are wired', (
    tester,
  ) async {
    Offset? menuPosition;
    String? menuSelection;
    final msg = MessageModel(
      id: 5,
      chatUUID: 'c',
      userUUID: 'u',
      createdAt: DateTime(2024),
      content: 'hello world',
    );
    await tester.pumpWidget(
      host(
        MessageBase(
          message: msg,
          onOpenContextMenu: (position, selectedText) {
            menuPosition = position;
            menuSelection = selectedText;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final background = tester.widget<MessageRowBackground>(
      find.byType(MessageRowBackground),
    );
    background.onRecordPosition(const Offset(12, 34));
    expect(background.readPosition(), const Offset(12, 34));
    expect(background.readSelectedText(), isNull);

    final text = tester.widget<MessageText>(find.byType(MessageText));
    text.onSelectionChanged!(' picked text ');
    await tester.pump();
    expect(background.readSelectedText(), ' picked text ');
    text.onOpenContextMenu!(const Offset(9, 7));
    await tester.pump();
    expect(menuPosition, const Offset(9, 7));
    expect(menuSelection, ' picked text ');

    text.onSelectionChanged!(null);
    await tester.pump();
    expect(background.readSelectedText(), isNull);
  });
}
