import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

import '../../../helpers/fake_gateway.dart';
class _FakeUsers extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState(localUserUUID: 'me');
}

ProviderContainer _container() {
  final c = ProviderContainer(
    overrides: [userStoreProvider.overrideWith(_FakeUsers.new)],
  );
  addTearDown(c.dispose);
  return c;
}

void _seed(ProviderContainer c, List<Map<String, dynamic>> chats) {
  for (final chat in chats) {
    c.read(chatListProvider.notifier).onNewChat(chat);
  }
}

ActiveChatState _state(ProviderContainer c) => c.read(activeChatProvider);

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  test('starts without an active chat', () {
    final c = _container();

    expect(_state(c).hasActiveChat, isFalse);
    expect(c.read(activeChatDataProvider), isNull);
    expect(c.read(activeChatDraftProvider), isA<ChatDraftState>());
  });

  test('selecting a chat restores the per-chat draft view and sub', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    c.read(chatDraftProvider('c1').notifier)
      ..setContentView('vocal')
      ..setSelectedSub(3);

    c.read(activeChatProvider.notifier).setSelectedChatUUID('c1');

    expect(_state(c).selectedChatUUID, 'c1');
    expect(_state(c).selectedSub, 3);
    expect(_state(c).contentView, 'vocal');
    expect(_state(c).hasActiveChat, isTrue);
  });

  test('selecting the same chat twice is a no-op', () {
    final c = _container();
    final notifier = c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1', subOverride: 2);

    final before = _state(c);
    notifier.setSelectedChatUUID('c1');

    expect(identical(_state(c), before), isTrue);
    expect(_state(c).selectedSub, 2);
  });

  test('a sub override wins over the stored sub', () {
    final c = _container();
    c.read(chatDraftProvider('c1').notifier).setSelectedSub(4);

    c.read(activeChatProvider.notifier)
        .setSelectedChatUUID('c1', subOverride: 1);

    expect(_state(c).selectedSub, 1);
  });

  test('clearing the chat drops the remote data', () {
    final c = _container();
    final notifier = c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1');

    notifier.setSelectedChatUUID(null);

    expect(_state(c).selectedChatUUID, isNull);
    expect(_state(c).hasActiveChat, isFalse);
  });

  test('a null or empty handle clears the selection', () async {
    final c = _container();
    final notifier = c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1');

    await notifier.setSelectedHandle(null);
    expect(_state(c).hasActiveChat, isFalse);

    notifier.setSelectedChatUUID('c1');
    await notifier.setSelectedHandle('');
    expect(_state(c).hasActiveChat, isFalse);
  });

  test('a handle matching a local chat selects it', () async {
    final c = _container();
    _seed(c, [
      {'uuid': 'team', 'name': 'Team', 'type': 'GROUP', 'handle': 'TheTeam'},
    ]);

    await c.read(activeChatProvider.notifier).setSelectedHandle('theteam');

    expect(_state(c).selectedChatUUID, 'team');
  });

  test('a DM partner handle selects the conversation', () async {
    final c = _container();
    _seed(c, [
      {
        'uuid': 'dm',
        'name': 'DM',
        'type': 'DM',
        'members': [
          {'uuid': 'other', 'handle': 'Bob'},
        ],
      },
    ]);

    await c.read(activeChatProvider.notifier).setSelectedHandle('bob');

    expect(_state(c).selectedChatUUID, 'dm');
  });

  test('repeating the same handle is a no-op', () async {
    final c = _container();
    final notifier = c.read(activeChatProvider.notifier);
    _seed(c, [
      {'uuid': 'team', 'name': 'Team', 'type': 'GROUP', 'handle': 'team'},
    ]);
    await notifier.setSelectedHandle('team');

    await notifier.setSelectedHandle('TEAM');

    expect(_state(c).selectedChatUUID, 'team');
  });

  test('an unknown handle fetches the remote chat', () async {
    final c = _container();
    setApiGatewayForTesting(
      FakeGateway.always({
        'uuid': 'remote',
        'name': 'Bob',
        'type': 'USER',
        'handle': 'bob',
      }),
    );

    await c.read(activeChatProvider.notifier).setSelectedHandle('bob');

    expect(_state(c).selectedHandle, 'bob');
    expect(_state(c).selectedChatUUID, isNull);
    expect(_state(c).activeRemoteChatData?['uuid'], 'remote');
    expect(
      ((_state(c).activeRemoteChatData!['members']) as List).single,
      {'uuid': 'remote'},
    );

    final data = c.read(activeChatDataProvider);
    expect(data?.uuid, 'remote');
    expect(data?.type, 'USER');
  });

  test('a fetched chat that exists locally is selected instead', () async {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    setApiGatewayForTesting(
      FakeGateway.always({'uuid': 'c1', 'name': 'One', 'type': 'GROUP'}),
    );

    await c.read(activeChatProvider.notifier).setSelectedHandle('known');

    expect(_state(c).selectedChatUUID, 'c1');
    expect(_state(c).activeRemoteChatData, isNull);
  });

  test('a refused lookup keeps the handle state', () async {
    final c = _container();
    setApiGatewayForTesting(FakeGateway.failure());

    await c.read(activeChatProvider.notifier).setSelectedHandle('bob');

    expect(_state(c).selectedHandle, 'bob');
    expect(_state(c).activeRemoteChatData, isNull);
  });

  test('a transport error is swallowed', () async {
    final c = _container();
    setApiGatewayForTesting(FakeGateway.offline());

    await c.read(activeChatProvider.notifier).setSelectedHandle('bob');

    expect(_state(c).selectedHandle, 'bob');
  });

  test('sub and view changes reach the draft of the active chat', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    final notifier = c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1');

    notifier.setSelectedSub(2);
    notifier.setContentView('vocal');

    expect(_state(c).selectedSub, 2);
    expect(_state(c).contentView, 'vocal');
    final draft = c.read(chatDraftProvider('c1'));
    expect(draft.selectedSub, 2);
    expect(draft.contentView, 'vocal');
  });

  test('sub and view changes without a chat only touch the state', () {
    final c = _container();
    c.read(activeChatProvider.notifier)
      ..setSelectedSub(5)
      ..setContentView('both');

    expect(_state(c).selectedSub, 5);
    expect(_state(c).contentView, 'both');
  });

  test('header height is stored', () {
    final c = _container();

    c.read(activeChatProvider.notifier).setHeaderHeight(56);

    expect(_state(c).headerHeight, 56);
  });

  test('scroll targets can be set and cleared', () {
    final c = _container();
    final notifier = c.read(activeChatProvider.notifier)
      ..setScrollToMessageID('42', rangeStart: 1, rangeEnd: 5);

    expect(_state(c).scrollToMessageID, '42');
    expect(_state(c).scrollToRangeStart, 1);
    expect(_state(c).scrollToRangeEnd, 5);

    notifier.setScrollToMessageID(null);
    expect(_state(c).scrollToMessageID, isNull);
    expect(_state(c).scrollToRangeStart, isNull);

    notifier.setScrollToMessageID('7');
    notifier.clearScrollTarget();
    expect(_state(c).scrollToMessageID, isNull);
    expect(_state(c).scrollToRangeEnd, isNull);
  });

  test('jumpToMessage ignores an empty id', () {
    final c = _container();

    c.read(activeChatProvider.notifier).jumpToMessage(null);

    expect(_state(c).scrollToMessageID, isNull);
  });

  test('jumpToMessage switches sub and leaves the vocal view', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    final notifier = c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1')
      ..setContentView('vocal')
      ..setSelectedSub(0);

    notifier.jumpToMessage(7, subID: 2, rangeStart: 1, rangeEnd: 3);

    expect(_state(c).selectedSub, 2);
    expect(_state(c).contentView, 'chat');
    expect(_state(c).scrollToMessageID, '7');
    expect(_state(c).scrollToRangeStart, 1);
    expect(_state(c).scrollToRangeEnd, 3);

    final draft = c.read(chatDraftProvider('c1'));
    expect(draft.selectedSub, 2);
    expect(draft.contentView, 'chat');
  });

  test('jumpToMessage without a switch keeps the current view', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1')
      ..setSelectedSub(1);

    c.read(activeChatProvider.notifier).jumpToMessage('9');

    expect(_state(c).selectedSub, 1);
    expect(_state(c).scrollToMessageID, '9');
  });

  test('message highlight is stored and cleared', () {
    final c = _container();
    final notifier = c.read(activeChatProvider.notifier);

    notifier.setMessageHighlight('id-1');
    expect(_state(c).messageHighlight, 'id-1');

    notifier.setMessageHighlight(null);
    expect(_state(c).messageHighlight, isNull);
  });

  test('clear resets the whole active chat state', () {
    final c = _container();
    c.read(activeChatProvider.notifier)
      ..setSelectedChatUUID('c1')
      ..setScrollToMessageID('4');

    c.read(activeChatProvider.notifier).clear();

    expect(_state(c).selectedChatUUID, isNull);
    expect(_state(c).scrollToMessageID, isNull);
  });

  test('activeChatDataProvider resolves a local chat', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    c.read(activeChatProvider.notifier).setSelectedChatUUID('c1');

    expect(c.read(activeChatDataProvider)?.name, 'One');
  });

  test('activeChatDraftProvider follows the selected chat', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'c1', 'name': 'One', 'type': 'GROUP'},
    ]);
    c.read(chatDraftProvider('c1').notifier).setSelectedSub(3);
    c.read(activeChatProvider.notifier).setSelectedChatUUID('c1');

    expect(c.read(activeChatDraftProvider).selectedSub, 3);
  });

  test('copyWith clears the nullable fields through the function form', () {
    const state = ActiveChatState(
      selectedChatUUID: 'c1',
      selectedHandle: 'bob',
      scrollToMessageID: '1',
      activeRemoteChatData: {'uuid': 'r'},
    );

    final cleared = state.copyWith(
      selectedChatUUID: () => null,
      selectedHandle: () => null,
      scrollToMessageID: () => null,
      activeRemoteChatData: () => null,
    );

    expect(cleared.selectedChatUUID, isNull);
    expect(cleared.selectedHandle, isNull);
    expect(cleared.scrollToMessageID, isNull);
    expect(cleared.activeRemoteChatData, isNull);
    expect(cleared.selectedSub, 0);
  });
}
