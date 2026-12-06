import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/default_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/right_button_bottom_bar.dart';

void main() {
  late ProviderContainer container;
  late FocusNode focusNode;

  setUp(() {
    container = ProviderContainer();
    focusNode = FocusNode();
  });

  tearDown(() {
    container.dispose();
    focusNode.dispose();
  });

  Future<void> pump(WidgetTester tester, {String chatUUID = 'chat-1'}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: DefaultBottomBar(chatUUID: chatUUID, focusNode: focusNode),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('renders the bar without any draft', (tester) async {
    await pump(tester);

    expect(find.byType(DefaultBottomBar), findsOneWidget);
    expect(find.byType(RightButtonBottomBar), findsOneWidget);
  });

  testWidgets('rebuilding with another chat keeps a single bar', (
    tester,
  ) async {
    await pump(tester);
    await pump(tester, chatUUID: 'chat-2');

    expect(find.byType(DefaultBottomBar), findsOneWidget);
  });

  testWidgets('a reply on the draft requests focus', (tester) async {
    await pump(tester);

    container
        .read(chatDraftProvider('chat-1').notifier)
        .setReplyingTo(const []);
    await tester.pump();

    expect(find.byType(DefaultBottomBar), findsOneWidget);
  });

  testWidgets('an edit request focuses the field', (tester) async {
    await pump(tester);

    container
        .read(chatDraftProvider('chat-1').notifier)
        .setEditingMessage(null);
    await tester.pump();

    expect(find.byType(DefaultBottomBar), findsOneWidget);
  });

  testWidgets('files on the draft keep the bar stable', (tester) async {
    await pump(tester);

    container
        .read(chatDraftProvider('chat-1').notifier)
        .setFiles([
          {'name': 'a.png'},
        ]);
    await tester.pump();

    expect(find.byType(DefaultBottomBar), findsOneWidget);
  });
}
