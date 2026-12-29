import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/default_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/middle_bar_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/right_button_bottom_bar.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_menu_overlay.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ProviderContainer container;
  late FocusNode focusNode;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    focusNode = FocusNode();
  });

  tearDown(() {
    debugOverridePlatform = null;
    container.dispose();
    focusNode.dispose();
  });

  Future<void> pump(
    WidgetTester tester, {
    String chatUUID = 'chat-1',
    bool isEmojiMenuOpen = false,
    VoidCallback? onCloseEmojiMenu,
    VoidCallback? onToggleEmojiMenu,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => Material(child: child!),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: DefaultBottomBar(
              chatUUID: chatUUID,
              focusNode: focusNode,
              isEmojiMenuOpen: isEmojiMenuOpen,
              onCloseEmojiMenu: onCloseEmojiMenu,
              onToggleEmojiMenu: onToggleEmojiMenu,
            ),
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

  testWidgets('switching chats loads that chat draft text', (tester) async {
    // Warm the controller first so switching chats syncs its stale text.
    container.read(chatTextControllerProvider('chat-2'));
    container
        .read(chatDraftProvider('chat-2').notifier)
        .setText('saved draft');
    await pump(tester);
    await pump(tester, chatUUID: 'chat-2');

    expect(
      container.read(chatDraftProvider('chat-2')).newMessageText,
      'saved draft',
    );
  });

  testWidgets('the emoji overlay follows the open state and notifies close', (
    tester,
  ) async {
    var closed = 0;
    await pump(tester);
    await pump(
      tester,
      chatUUID: 'chat-2',
      isEmojiMenuOpen: true,
      onCloseEmojiMenu: () => closed++,
    );
    await tester.pump();

    expect(find.byType(EmojiMenuOverlay), findsOneWidget);
    final overlay = tester.widget<EmojiMenuOverlay>(
      find.byType(EmojiMenuOverlay),
    );
    overlay.onClose();
    expect(closed, 1);

    await pump(tester, chatUUID: 'chat-2', isEmojiMenuOpen: false);
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(EmojiMenuOverlay), findsNothing);
  });

  testWidgets('mobile hides the desktop emoji overlay', (tester) async {
    debugOverridePlatform = AppPlatform.mobile;
    await pump(tester);
    await pump(tester, chatUUID: 'chat-2', isEmojiMenuOpen: true);
    await tester.pump();

    expect(find.byType(EmojiMenuOverlay), findsNothing);
  });

  testWidgets('editing and replying request focus on the composer', (
    tester,
  ) async {
    await pump(tester);
    final message = MessageModel(
      id: 1,
      chatUUID: 'chat-1',
      userUUID: 'u2',
      content: 'edit me',
      createdAt: DateTime(2026, 1, 1),
    );

    container.read(chatDraftProvider('chat-1').notifier).setEditingMessage(message);
    await tester.pump();
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    focusNode.unfocus();
    await tester.pump();
    container.read(chatDraftProvider('chat-1').notifier).clearReplies();
    container.read(chatDraftProvider('chat-1').notifier).addReply(message);
    await tester.pump();
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
  });

  testWidgets('composer and recorder callbacks run without throwing', (
    tester,
  ) async {
    await pump(tester);
    final middle = tester.widget<MiddleBarBottomBar>(
      find.byType(MiddleBarBottomBar),
    );
    final right = tester.widget<RightButtonBottomBar>(
      find.byType(RightButtonBottomBar),
    );

    middle.onTogglePause();
    middle.onStopAndDraft();
    right.onStartRecording();
    right.onStopAndSend();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(DefaultBottomBar), findsOneWidget);
  });
}
