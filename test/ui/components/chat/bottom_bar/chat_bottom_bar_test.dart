import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:keyboard_controller/keyboard_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/queue/queue_manager.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/ui/components/chat/bottom_bar/actions/files_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_ime_panel.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/left_button_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/middle_bar_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/default/right_button_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/no_write_bottom_bar.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/speech_indicator.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/voice_recorder_controller.dart';
import 'package:novyse/ui/components/chat/chat_drop_zone.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/waveform/waveform_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await AppDatabase.instance.initialize(inMemory: true);
  });

  tearDown(() async {
    await AppDatabase.instance.clear();
  });

  group('ChatBottomBar and Components Tests', () {
    testWidgets(
      'Renders normal bottom bar with +, text input and Mic icon when empty',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: localizationsDelegates,
              supportedLocales: supportedLocales,
              locale: Locale('en'),
              home: Scaffold(
                body: Column(
                  children: [
                    Spacer(),
                    ChatBottomBar(chatUUID: 'chat-test-1'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LeftButtonBottomBar), findsOneWidget);
        expect(find.byType(MiddleBarBottomBar), findsOneWidget);
        expect(find.byType(RightButtonBottomBar), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);

        // Verify mic icon is shown on RightButton when input is empty
        final micIcon = find.byWidgetPredicate(
          (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedMic02,
        );
        expect(micIcon, findsOneWidget);

        // Verify + icon is shown on LeftButton
        final plusIcon = find.byWidgetPredicate(
          (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedPlus,
        );
        expect(plusIcon, findsWidgets);
      },
    );

    testWidgets('Right button switches to Send icon when text is entered', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Hello Novyse');
      await tester.pump();

      // Right button now displays Sent icon
      final sendIcon = find.byWidgetPredicate(
        (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedSent,
      );
      expect(sendIcon, findsOneWidget);
    });

    testWidgets('Emoji button stays at the bottom when the composer grows', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        List.filled(6, 'a line of message text').join('\n'),
      );
      await tester.pump();

      final fieldRect = tester.getRect(find.byType(TextField));
      final buttonRect = tester.getRect(
        find.descendant(
          of: find.byType(MiddleBarBottomBar),
          matching: find.byType(FloatingIconButton),
        ),
      );

      expect(fieldRect.height, greaterThan(buttonRect.height + 8));
      expect(buttonRect.bottom, closeTo(fieldRect.bottom, 1));
      expect(buttonRect.left, greaterThanOrEqualTo(fieldRect.right - 1));
      expect(
        (fieldRect.center.dy - buttonRect.center.dy).abs(),
        greaterThan(8),
      );
    });

    testWidgets('Right button switches to Send icon when draft has files', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Seed draft with a file
      container.read(chatDraftProvider('chat-test-1').notifier).setFiles([
        {'name': 'image.png', 'size': 1024 * 1024, 'mimeType': 'image/png'},
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // FilesBar is rendered
      expect(find.byType(FilesBar), findsOneWidget);
      expect(find.text('1 file'), findsOneWidget);
      expect(find.text('image.png'), findsOneWidget);

      // Right button displays Send icon even with empty text
      final sendIcon = find.byWidgetPredicate(
        (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedSent,
      );
      expect(sendIcon, findsOneWidget);
    });

    testWidgets('FilesBar removes individual file and clears all files', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(chatDraftProvider('chat-test-1').notifier).setFiles([
        {'name': 'first.jpg', 'size': 500000, 'mimeType': 'image/jpeg'},
        {'name': 'second.pdf', 'size': 800000, 'mimeType': 'application/pdf'},
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: ChatBottomBar(chatUUID: 'chat-test-1'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 files'), findsOneWidget);
      expect(find.text('first.jpg'), findsOneWidget);
      expect(find.text('second.pdf'), findsOneWidget);

      // Tap remove on the second chip
      await tester.tap(find.byKey(const Key('remove_file_1')));
      await tester.pumpAndSettle();

      expect(find.text('1 file'), findsOneWidget);
      expect(find.text('first.jpg'), findsOneWidget);
      expect(find.text('second.pdf'), findsNothing);

      // Tap clear all on header
      await tester.tap(find.byKey(const Key('clear_all_files')));
      await tester.pumpAndSettle();

      expect(find.text('first.jpg'), findsNothing);
    });

    testWidgets('Voice recording state shows SpeechIndicator and duration', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Trigger recording state manually in provider
      container
          .read(voiceRecorderProvider('chat-test-1').notifier)
          .state = const VoiceRecorderState(
        isRecording: true,
        isPaused: false,
        duration: Duration(seconds: 5, milliseconds: 320),
        amplitude: -18.5,
        waveform: [0.2, 0.5, 0.9, 0.6, 0.3],
      );
      await tester.pump();

      expect(find.byType(SpeechIndicator), findsOneWidget);
      expect(find.byType(WaveformView), findsOneWidget);
      expect(
        tester.widget<WaveformView>(find.byType(WaveformView)).fit,
        isFalse,
      );
      expect(find.text('0:05.320'), findsOneWidget);

      // Right button shows Sent icon to stop & send
      final sendIcon = find.byWidgetPredicate(
        (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedSent,
      );
      expect(sendIcon, findsOneWidget);
    });

    testWidgets('Voice recording uses compact timer on narrow screens', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      container
          .read(voiceRecorderProvider('chat-test-1').notifier)
          .state = const VoiceRecorderState(
        isRecording: true,
        isPaused: false,
        duration: Duration(seconds: 5, milliseconds: 320),
        amplitude: -18.5,
        waveform: [0.2, 0.5, 0.9, 0.6, 0.3],
      );
      await tester.pump();

      final waveformRect = tester.getRect(find.byType(SpeechIndicator));
      final durationRect = tester.getRect(find.text('0:05'));

      expect(find.text('0:05.320'), findsNothing);
      expect(waveformRect.top, lessThan(durationRect.bottom));
      expect(
        (waveformRect.center.dy - durationRect.center.dy).abs(),
        lessThan(8),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Sending text message with files delegates to queue and clears draft',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Seed draft
        container.read(chatDraftProvider('chat-test-1').notifier).setFiles([
          {'name': 'attachment.png', 'size': 1024, 'mimeType': 'image/png'},
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: localizationsDelegates,
              supportedLocales: supportedLocales,
              locale: Locale('en'),
              home: Scaffold(
                body: Column(
                  children: [
                    Spacer(),
                    ChatBottomBar(chatUUID: 'chat-test-1'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField),
          'Message with attachment',
        );
        await tester.pump();

        // Tap send button
        final sendBtn = find.byType(RightButtonBottomBar);
        await tester.tap(sendBtn);
        await tester.pump(const Duration(milliseconds: 100));

        // Verify draft state was cleared
        final draftState = container.read(chatDraftProvider('chat-test-1'));
        expect(draftState.newMessageText, isEmpty);
        expect(draftState.files, isEmpty);
      },
    );

    testWidgets('Left button cancel button cancels voice recording', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Set recording state
      container
          .read(voiceRecorderProvider('chat-test-1').notifier)
          .state = const VoiceRecorderState(
        isRecording: true,
        isPaused: false,
        duration: Duration(seconds: 2),
      );
      await tester.pump();

      // Tap left cancel button
      await tester.tap(find.byType(LeftButtonBottomBar));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Recording state should be reset
      final recState = container.read(voiceRecorderProvider('chat-test-1'));
      expect(recState.isRecording, isFalse);
    });

    testWidgets('Middle bar pause/resume and draft actions', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Set recording state
      container
          .read(voiceRecorderProvider('chat-test-1').notifier)
          .state = const VoiceRecorderState(
        isRecording: true,
        isPaused: false,
        duration: Duration(seconds: 4),
      );
      await tester.pump();

      // Verify pause icon tooltip
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(find.byTooltip('Add to draft'), findsOneWidget);

      // Toggle pause state
      container
          .read(voiceRecorderProvider('chat-test-1').notifier)
          .state = const VoiceRecorderState(
        isRecording: true,
        isPaused: true,
        duration: Duration(seconds: 4),
      );
      await tester.pump();

      expect(find.byTooltip('Resume'), findsOneWidget);
    });

    testWidgets('ChatDropZone wraps children correctly', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: ChatDropZone(
                chatUUID: 'chat-test-1',
                child: Text('Chat Content Area'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ChatDropZone), findsOneWidget);
      expect(find.text('Chat Content Area'), findsOneWidget);
    });

    testWidgets(
      'Keyboard inserted content (sticker/GIF) sends directly to queue',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: localizationsDelegates,
              supportedLocales: supportedLocales,
              locale: Locale('en'),
              home: Scaffold(
                body: Column(
                  children: [
                    Spacer(),
                    ChatBottomBar(chatUUID: 'chat-test-1'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final textField = tester.widget<TextField>(find.byType(TextField));
        expect(textField.contentInsertionConfiguration, isNotNull);
        expect(
          textField.contentInsertionConfiguration!.allowedMimeTypes,
          contains('image/png'),
        );

        // Simulate content insertion (pasting a sticker/image)
        final dummyBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
        final content = KeyboardInsertedContent(
          mimeType: 'image/png',
          uri: 'content://media/external/images/media/123',
          data: dummyBytes,
        );

        textField.contentInsertionConfiguration!.onContentInserted(content);
        await tester.pumpAndSettle();

        // Draft must remain empty (sent directly to chat queue)
        final draftState = container.read(chatDraftProvider('chat-test-1'));
        expect(draftState.files.isEmpty, isTrue);

        final queueManager = container.read(queueManagerProvider);
        final p = queueManager.getProcessor('chat-test-1');
        expect(p, isNotNull);
      },
    );

    testWidgets('ChatDropZone contains DropTarget for entire chat view', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: ChatDropZone(
                chatUUID: 'chat-test-drop',
                child: Column(
                  children: [
                    Spacer(),
                    ChatBottomBar(chatUUID: 'chat-test-drop'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dropZone = find.byType(ChatDropZone);
      expect(dropZone, findsOneWidget);

      final dropRegionInDropZone = find.descendant(
        of: dropZone,
        matching: find.byType(DropRegion),
      );
      expect(dropRegionInDropZone, findsOneWidget);
    });

    testWidgets('Single-line composer is 48 tall like the side buttons', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: Column(
                children: [
                  Spacer(),
                  ChatBottomBar(chatUUID: 'chat-test-1'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      double pillHeight(Widget pillWidget) {
        final element = find.byWidget(pillWidget).evaluate().single;
        return (element.renderObject! as RenderBox).size.height;
      }

      final middle = find.byType(MiddleBarBottomBar).evaluate().single.widget;
      final left = find.byType(LeftButtonBottomBar).evaluate().single.widget;
      final right = find.byType(RightButtonBottomBar).evaluate().single.widget;

      // Composer pill...
      final composerPill = find
          .descendant(
            of: find.byWidget(middle),
            matching: find.byType(FloatingPill),
          )
          .evaluate()
          .single
          .widget;
      expect(pillHeight(composerPill), moreOrLessEquals(48.0, epsilon: 0.5));

      // ...same height as the side button pills.
      for (final side in [left, right]) {
        final sidePill = find
            .descendant(
              of: find.byWidget(side),
              matching: find.byType(FloatingPill),
            )
            .evaluate()
            .single
            .widget;
        expect(pillHeight(sidePill), moreOrLessEquals(48.0, epsilon: 0.5));
      }
    });
  });

  group('ChatBottomBar desktop state', () {
    Future<ChatBottomBarState> pumpBar(
      WidgetTester tester, {
      bool readOnly = false,
      List<bool>? events,
    }) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: const Locale('en'),
            builder: (context, child) => Material(child: child!),
            home: Scaffold(
              body: Column(
                children: [
                  const Spacer(),
                  ChatBottomBar(
                    chatUUID: 'chat-test-1',
                    readOnly: readOnly,
                    onEmojiOpenChanged: events?.add,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.state<ChatBottomBarState>(find.byType(ChatBottomBar));
    }

    testWidgets('the emoji button toggles the desktop panel', (tester) async {
      final events = <bool>[];
      final state = await pumpBar(tester, events: events);
      expect(state.isEmojiOpen, isFalse);

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedSmile,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.isEmojiOpen, isTrue);
      expect(events, [true]);

      await state.hideAccessoryPanel(animated: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(state.isEmojiOpen, isFalse);
      expect(events, [true, false]);
    });

    testWidgets('read only shows the no-write bar', (tester) async {
      await pumpBar(tester, readOnly: true);

      expect(find.byType(NoWriteBottomBar), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('tapping the overlay scrim closes the desktop panel', (
      tester,
    ) async {
      final events = <bool>[];
      final state = await pumpBar(tester, events: events);

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedSmile,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.isEmojiOpen, isTrue);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(state.isEmojiOpen, isFalse);
      expect(events, [true, false]);
    });

    testWidgets('pressing the keyboard icon closes the panel and refocuses', (
      tester,
    ) async {
      final events = <bool>[];
      final state = await pumpBar(tester, events: events);

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedSmile,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedKeyboard,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(state.isEmojiOpen, isFalse);
      expect(events, [true, false]);
    });

    testWidgets('mobile hosts the IME panel and hides its accessory panel', (
      tester,
    ) async {
      debugOverridePlatform = AppPlatform.mobile;
      addTearDown(() => debugOverridePlatform = null);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final events = <bool>[];
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: localizationsDelegates,
            supportedLocales: supportedLocales,
            locale: const Locale('en'),
            builder: (context, child) => KeyboardScope(
              child: Material(child: child!),
            ),
            home: Scaffold(
              body: ChatBottomBar(
                chatUUID: 'chat-test-1',
                onEmojiOpenChanged: events.add,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final state = tester.state<ChatBottomBarState>(
        find.byType(ChatBottomBar),
      );

      expect(find.byType(ChatImePanel), findsOneWidget);

      await state.hideAccessoryPanel(animated: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(state.isEmojiOpen, isFalse);
    });
  });
}
