import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/action_menu/message_action_menu.dart';
import 'package:novyse/ui/components/chat/message/action_menu/reaction_menu.dart';

import '../../../../../helpers/fake_gateway.dart';
final l10n = lookupAppL10n(const Locale('en'));

class _FakeUserNotifier extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState(localUserUUID: 'user-xyz');
}

MessageModel _message({bool pinned = false, bool favorited = false}) =>
    MessageModel(
      id: 123,
      chatUUID: 'chat-abc',
      subID: 0,
      userUUID: 'user-xyz',
      createdAt: DateTime.now(),
      content: 'Hello World Novyse',
      type: 'message',
      pinned: pinned,
      favorited: favorited,
    );

Future<ProviderContainer> _openMenu(
  WidgetTester tester, {
  String? selectedText,
  MessageModel? message,
  ProviderContainer? container,
}) async {
  final effective = container ??
      ProviderContainer(
        overrides: [userStoreProvider.overrideWith(_FakeUserNotifier.new)],
      );
  if (container == null) addTearDown(effective.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: effective,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (hostContext) => Center(
              child: ElevatedButton(
                onPressed: () => MessageActionMenu.show(
                  context: hostContext,
                  position: const Offset(100, 100),
                  message: message ?? _message(),
                  selectedText: selectedText,
                ),
                child: const Text('open menu'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open menu'));
  await tester.pumpAndSettle();
  return effective;
}

Future<void> _reopen(WidgetTester tester) async {
  await tester.tap(find.text('open menu'));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  testWidgets('copy and copy selected write to the clipboard', (tester) async {
    final copied = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await _openMenu(tester, selectedText: 'World');
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(copied, ['Hello World Novyse']);

    await _reopen(tester);
    await tester.tap(find.text('Copy selected'));
    await tester.pumpAndSettle();

    expect(copied, ['Hello World Novyse', 'World']);
  });

  testWidgets('edit fills the draft and select toggles selection', (
    tester,
  ) async {
    final container = await _openMenu(tester);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    var draft = container.read(chatDraftProvider('chat-abc'));
    expect(draft.editingMessage?.id, 123);

    await _reopen(tester);
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();

    draft = container.read(chatDraftProvider('chat-abc'));
    expect(draft.selectedMessages.map((m) => m.id), [123]);
  });

  testWidgets('pin and favorite survive an offline gateway', (tester) async {
    setApiGatewayForTesting(FakeGateway.offline());

    await _openMenu(tester);
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await _reopen(tester);
    await tester.tap(find.text('Favorite'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('share handles a missing share platform', (tester) async {
    await _openMenu(tester);
    await tester.tap(find.text('Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
  });

  testWidgets('reaction callbacks toggle the reaction and expansion', (
    tester,
  ) async {
    setApiGatewayForTesting(FakeGateway.offline());
    await _openMenu(tester);

    final reaction = tester.widget<ReactionMenu>(find.byType(ReactionMenu));
    reaction.onExpandChanged?.call(true);
    await tester.pump();
    expect(tester.takeException(), isNull);

    reaction.onSelectEmoji('👍');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
