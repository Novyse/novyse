import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/fake_gateway.dart';import '../../../helpers/fake_http.dart';
class _FakeUsers extends UserNotifier {
  _FakeUsers(this.uuid);

  final String uuid;

  @override
  UserStoreState build() => UserStoreState(localUserUUID: uuid);
}

ProviderContainer _container({String uuid = 'me'}) {
  final c = ProviderContainer(
    overrides: [userStoreProvider.overrideWith(() => _FakeUsers(uuid))],
  );
  addTearDown(c.dispose);
  return c;
}

void _seed(ProviderContainer c, List<Map<String, dynamic>> chats) {
  final notifier = c.read(chatListProvider.notifier);
  for (final chat in chats) {
    notifier.onNewChat(chat);
  }
}

ChatModel? _chat(ProviderContainer c, String uuid) => c.read(chatProvider(uuid));

List<String> _order(ProviderContainer c) =>
    c.read(chatListProvider).chats.map((chat) => chat.uuid).toList();

void main() {
  group('ChatModel.fromMap', () {
    test('parses the base fields and list members', () {
      final chat = ChatModel.fromMap({
        'chatUUID': 'c1',
        'name': 'Dev',
        'type': 'GROUP',
        'unreadCount': 4,
        'members': [
          {'uuid': 'u1'},
        ],
        'subs': [
          {'id': 0, 'name': 'general'},
        ],
        'roles': [
          {'id': 'r1'},
        ],
        'pinnedMessages': [
          {'messageID': 1},
        ],
        'pinPosition': 2,
        'createdAt': '2026-01-02T03:04:05.000Z',
      });

      expect(chat.uuid, 'c1');
      expect(chat.name, 'Dev');
      expect(chat.type, 'GROUP');
      expect(chat.unreadCount, 4);
      expect(chat.members, hasLength(1));
      expect(chat.subs, hasLength(1));
      expect(chat.roles, hasLength(1));
      expect(chat.pinnedMessages, hasLength(1));
      expect(chat.isPinned, isTrue);
      expect(chat.createdAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    });

    test('defaults the missing fields', () {
      final chat = ChatModel.fromMap(const {});

      expect(chat.uuid, '');
      expect(chat.name, '');
      expect(chat.type, 'DM');
      expect(chat.unreadCount, 0);
      expect(chat.members, isEmpty);
      expect(chat.isPinned, isFalse);
      expect(chat.createdAt, isNull);
    });

    test('picks the newest message across messages and subs', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c1',
        'name': 'Dev',
        'messages': [
          {'id': 1, 'created_at': '2026-01-01T10:00:00.000Z'},
          {'id': 3, 'created_at': '2026-01-03T10:00:00.000Z'},
        ],
        'subs': [
          {
            'id': 4,
            'lastMessage': {
              'id': 2,
              'createdAt': '2026-01-02T10:00:00.000Z',
            },
          },
        ],
      });

      expect(chat.lastMessage?['id'], 3);
    });

    test('keeps the first message when no date can be parsed', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c1',
        'name': 'Dev',
        'messages': [
          {'id': 1},
          {'id': 2},
        ],
      });

      expect(chat.lastMessage?['id'], 1);
    });

    test('an explicit lastMessage wins over the embedded history', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c1',
        'lastMessage': {'id': 9},
        'messages': [
          {'id': 3, 'created_at': '2026-01-03T10:00:00.000Z'},
        ],
      });

      expect(chat.lastMessage?['id'], 9);
    });

    test('ignores non-list member fields', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c1',
        'members': 'nope',
        'subs': 42,
      });

      expect(chat.members, isEmpty);
      expect(chat.subs, isEmpty);
    });

    test('copyWith can clear the last message and the pin', () {
      const chat = ChatModel(
        uuid: 'c1',
        name: 'Dev',
        lastMessage: {'id': 1},
        pinPosition: 1,
      );

      final cleared = chat.copyWith(
        clearLastMessage: true,
        clearPinPosition: true,
      );

      expect(cleared.lastMessage, isNull);
      expect(cleared.pinPosition, isNull);
      expect(cleared.name, 'Dev');
    });
  });

  group('chat updates', () {
    test('rename and picture apply to groups only', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
        {'uuid': 'd', 'name': 'DM', 'type': 'DM'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onChatUpdate('g', 'rename', {'name': 'Renamed'});
      notifier.onChatUpdate('g', 'picture', {'pictureUUID': 'pic-1'});
      notifier.onChatUpdate('d', 'rename', {'name': 'Nope'});
      notifier.onChatUpdate('d', 'picture', {'pictureUUID': 'pic-2'});

      expect(_chat(c, 'g')?.name, 'Renamed');
      expect(_chat(c, 'g')?.profilePictureUUID, 'pic-1');
      expect(_chat(c, 'd')?.name, 'DM');
      expect(_chat(c, 'd')?.profilePictureUUID, isNull);
    });

    test('sub channels can be created, renamed and deleted', () {
      final c = _container();
      _seed(c, [
        {
          'uuid': 'g',
          'name': 'Group',
          'type': 'GROUP',
          'subs': [
            {'id': 1, 'name': 'one'},
          ],
        },
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onChatUpdate('g', 'sub_create', {
        'sub': {'id': 2, 'name': 'two'},
      });
      notifier.onChatUpdate('g', 'sub_create', {
        'sub': {'id': 2, 'name': 'two'},
      });
      expect(_chat(c, 'g')?.subs, hasLength(2));

      notifier.onChatUpdate('g', 'sub_rename', {
        'sub': {'id': 2, 'name': 'second'},
      });
      expect(
        _chat(c, 'g')?.subs.firstWhere((s) => s['id'] == 2)['name'],
        'second',
      );

      notifier.onChatUpdate('g', 'sub_delete', {'subID': 1});
      expect(_chat(c, 'g')?.subs.map((s) => s['id']), [2]);
    });

    test('a flat sub payload is accepted and unknown actions are ignored', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onChatUpdate('g', 'sub_create', {'id': 7, 'name': 'seven'});
      notifier.onChatUpdate('g', 'unknown', {'name': 'ignored'});

      expect(_chat(c, 'g')?.subs.single['id'], 7);
      expect(_chat(c, 'g')?.name, 'Group');
    });

    test('members join, leave and change activity', () {
      final c = _container();
      _seed(c, [
        {
          'uuid': 'g',
          'name': 'Group',
          'type': 'GROUP',
          'members': [
            {'uuid': 'u1'},
          ],
        },
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onMemberJoined('g', {'userUUID': 'u2'});
      notifier.onMemberJoined('g', {'uuid': 'u2'});
      expect(_chat(c, 'g')?.members, hasLength(2));

      notifier.onMemberActivity('g', 'u2', 'typing');
      expect(
        _chat(
          c,
          'g',
        )?.members.firstWhere((m) => (m['uuid'] ?? m['userUUID']) == 'u2')['action'],
        'typing',
      );

      notifier.onMemberLeft('g', {'uuid': 'u1'});
      expect(
        _chat(c, 'g')?.members.map((m) => m['uuid'] ?? m['userUUID']),
        ['u2'],
      );
    });

    test('member updates ignore other chats and unknown users', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onMemberActivity('other', 'u1', 'typing');
      notifier.onMemberActivity('g', 'ghost', 'typing');
      notifier.onMemberLeft('other', {'uuid': 'u1'});

      expect(_chat(c, 'g')?.members, isEmpty);
    });
  });

  group('unread badges', () {
    test('ignores messages without a chat', () {
      final c = _container();
      final notifier = c.read(chatListProvider.notifier);

      notifier.onNewMessage({'id': 1, 'content': 'orphan'});

      expect(c.read(chatListProvider).chats, isEmpty);
    });

    test('counts incoming messages but not our own', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onNewMessage({
        'id': 1,
        'chatUUID': 'g',
        'subID': 0,
        'senderUUID': 'me',
        'content': 'mine',
      });
      expect(_chat(c, 'g')?.unreadCount, 0);

      notifier.onNewMessage({
        'id': 2,
        'chatUUID': 'g',
        'subID': 0,
        'senderUUID': 'other',
        'content': 'theirs',
      });
      expect(_chat(c, 'g')?.unreadCount, 1);
      expect(_chat(c, 'g')?.lastMessage?['content'], 'theirs');
    });

    test('applyRead with a non-positive count only stores the watermark', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.applyRead('g', 0, 10, 0);
      notifier.onNewMessage({
        'id': 5,
        'chatUUID': 'g',
        'subID': 0,
        'senderUUID': 'other',
        'content': 'old',
      });

      expect(_chat(c, 'g')?.unreadCount, 0);
    });

    test('markAsRead resets only the requested chat', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP', 'unreadCount': 3},
        {'uuid': 'b', 'name': 'B', 'type': 'GROUP', 'unreadCount': 2},
      ]);

      c.read(chatListProvider.notifier).markAsRead('a');

      expect(_chat(c, 'a')?.unreadCount, 0);
      expect(_chat(c, 'b')?.unreadCount, 2);
    });
  });

  group('file download previews', () {
    test('ignores empty ids and chats without previews', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onFileDownloaded(
        const FileDownloadedEvent(fileUUID: '', uri: 'u'),
      );
      notifier.onFileDownloaded(
        const FileDownloadedEvent(fileUUID: 'f1', uri: 'u'),
      );

      expect(_chat(c, 'g')?.lastMessage, isNull);
    });

    test('patches the matching attachment only', () {
      final c = _container();
      _seed(c, [
        {
          'uuid': 'g',
          'name': 'Group',
          'type': 'GROUP',
          'lastMessage': {
            'id': 1,
            'created_at': '2026-01-01T00:00:00.000Z',
            'files': [
              {'uuid': 'f1'},
              {'uuid': 'f2'},
            ],
          },
        },
      ]);

      c.read(chatListProvider.notifier).onFileDownloaded(
        const FileDownloadedEvent(
          fileUUID: 'f1',
          uri: 'file:///tmp/f1',
          duration: 5,
          waveform: [0.1, 0.2],
        ),
      );

      final files =
          (_chat(c, 'g')!.lastMessage!['files'] as List).cast<Map>();
      expect(files[0]['uri'], 'file:///tmp/f1');
      expect(files[0]['duration'], 5);
      expect(files[0]['waveform'], [0.1, 0.2]);
      expect(files[1]['uri'], isNull);
    });

    test('ignores a preview without a files list', () {
      final c = _container();
      _seed(c, [
        {
          'uuid': 'g',
          'name': 'Group',
          'type': 'GROUP',
          'lastMessage': {'id': 1},
        },
      ]);

      c.read(chatListProvider.notifier).onFileDownloaded(
        const FileDownloadedEvent(fileUUID: 'f1', uri: 'u'),
      );

      expect(_chat(c, 'g')?.lastMessage?['files'], isNull);
    });
  });

  group('pinned order', () {
    test('adds pinned chats in the requested position', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP'},
        {'uuid': 'b', 'name': 'B', 'type': 'GROUP'},
        {'uuid': 'c', 'name': 'C', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onUserChatSettingUpdate('a', 'pin_add', {'position': 0});
      notifier.onUserChatSettingUpdate('b', 'pin_add', {'position': 1});
      notifier.onUserChatSettingUpdate('c', 'pin_add', {'position': 1});

      expect(_order(c).take(3), ['a', 'c', 'b']);
      expect(_chat(c, 'a')?.pinPosition, 0);
      expect(_chat(c, 'c')?.pinPosition, 1);
      expect(_chat(c, 'b')?.pinPosition, 2);
    });

    test('a repeated pin event is a no-op and unknown chats are ignored', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onUserChatSettingUpdate('a', 'pin_add', {'position': 0});
      notifier.onUserChatSettingUpdate('a', 'pin_add', {'position': 0});
      notifier.onUserChatSettingUpdate('ghost', 'pin_add', {'position': 3});
      notifier.onUserChatSettingUpdate('a', 'unrelated', {});

      expect(_chat(c, 'a')?.pinPosition, 0);
      expect(_order(c), ['a']);
    });

    test('clamps negative and out-of-range positions', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onUserChatSettingUpdate('a', 'pin_add', {'position': -5});
      expect(_chat(c, 'a')?.pinPosition, 0);

      notifier.onUserChatSettingUpdate('a', 'pin_add', {'position': 99});
      expect(_chat(c, 'a')?.pinPosition, 0);
    });

    test('removing a pin rewrites the remaining positions', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP'},
        {'uuid': 'b', 'name': 'B', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onUserChatSettingUpdate('a', 'pin_add', {'position': 0});
      notifier.onUserChatSettingUpdate('b', 'pin_add', {'position': 1});
      notifier.onUserChatSettingUpdate('a', 'pin_remove', {});

      expect(_chat(c, 'a')?.isPinned, isFalse);
      expect(_chat(c, 'b')?.pinPosition, 0);
    });

    test('removing a chat that is not pinned is a no-op', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP'},
      ]);

      c.read(chatListProvider.notifier)
          .onUserChatSettingUpdate('a', 'pin_remove', {});

      expect(_chat(c, 'a')?.isPinned, isFalse);
    });
  });

  group('message updates', () {
    test('ignores a non-numeric message id', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);

      c.read(chatListProvider.notifier)
          .onMessageUpdate('g', 0, 'abc', 'pin_add', {});

      expect(_chat(c, 'g')?.pinnedMessages, isEmpty);
    });

    test('pins and unpins a message without duplicates', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onMessageUpdate('g', 0, '4', 'pin_add', {
        'pinnedAt': 'now',
        'userUUID': 'u1',
      });
      notifier.onMessageUpdate('g', 0, '4', 'pin_add', {
        'pinnedAt': 'later',
        'userUUID': 'u1',
      });
      expect(_chat(c, 'g')?.pinnedMessages, hasLength(1));
      expect(_chat(c, 'g')?.pinnedMessages.single['pinnedAt'], 'now');

      notifier.onMessageUpdate('g', 0, '4', 'pin_remove', {});
      expect(_chat(c, 'g')?.pinnedMessages, isEmpty);
    });

    test('read receipts without a reader advance nothing', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onMessageUpdate('g', 0, '9', 'read', {'userUUID': '  '});
      notifier.onMessageUpdate('g', 0, '9', 'read', {});
      notifier.onMessageUpdate('g', 0, '9', 'read', {'userUUID': 'other'});

      notifier.onNewMessage({
        'id': 8,
        'chatUUID': 'g',
        'subID': 0,
        'senderUUID': 'other',
        'content': 'still unread',
      });
      expect(_chat(c, 'g')?.unreadCount, 1);
    });

    test('a read receipt from the local user advances the watermark', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onMessageUpdate('g', 0, '10', 'read', {'userUUID': 'me'});
      notifier.onNewMessage({
        'id': 9,
        'chatUUID': 'g',
        'subID': 0,
        'senderUUID': 'other',
        'content': 'older',
      });

      expect(_chat(c, 'g')?.unreadCount, 0);
    });
  });

  test('clear resets every chat', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
    ]);

    c.read(chatListProvider.notifier).clear();

    expect(c.read(chatListProvider).chats, isEmpty);
  });

  test('the riverpod container shares one notifier', () {
    final c = _container();
    _seed(c, [
      {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
    ]);

    expect(
      identical(
        c.read(chatListProvider.notifier),
        c.read(chatListProvider.notifier),
      ),
      isTrue,
    );
    expect(c.read(eventBusProvider), isNotNull);
  });

  group('event bus listeners', () {
    test('chat, member, message and badge events reach the state', () async {
      final c = _container();
      final bus = c.read(eventBusProvider);
      c.read(chatListProvider.notifier);

      bus.emit(
        const ChatNewEvent(
          chat: {
            'uuid': 'g',
            'name': 'Group',
            'type': 'GROUP',
            'unreadCount': 3,
            'members': [
              {'uuid': 'u1'},
            ],
          },
          users: [],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(_chat(c, 'g')?.name, 'Group');

      bus.emit(
        const ChatMemberActivityEvent(
          chatUUID: 'g',
          userUUID: 'u1',
          action: 'typing',
        ),
      );
      bus.emit(
        const MessageNewEvent({
          'id': 1,
          'chatUUID': 'g',
          'subID': 0,
          'senderUUID': 'other',
          'content': 'hello',
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(_chat(c, 'g')?.members.single['action'], 'typing');
      expect(_chat(c, 'g')?.unreadCount, 4);

      bus.emit(
        const ChatBadgeDecrementEvent(
          chatUUID: 'g',
          subID: 0,
          targetId: 5,
          count: 2,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(_chat(c, 'g')?.unreadCount, 2);

      bus.emit(
        const ChatBadgeDecrementEvent(
          chatUUID: 'g',
          subID: 0,
          targetId: 5,
          count: 2,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(_chat(c, 'g')?.unreadCount, 2);
    });

    test('a repeated new chat replaces the existing entry', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Old', 'type': 'GROUP'},
      ]);

      c.read(chatListProvider.notifier).onNewChat({
        'uuid': 'g',
        'name': 'New',
        'type': 'GROUP',
      });

      expect(c.read(chatListProvider).chats, hasLength(1));
      expect(_chat(c, 'g')?.name, 'New');
    });

    test('applyRead lowers the badge and floors at zero', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'a', 'name': 'A', 'type': 'GROUP', 'unreadCount': 3},
        {'uuid': 'b', 'name': 'B', 'type': 'GROUP', 'unreadCount': 2},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.applyRead('a', 0, 10, 2);
      expect(_chat(c, 'a')?.unreadCount, 1);
      expect(_chat(c, 'b')?.unreadCount, 2);

      notifier.applyRead('a', 0, 11, 5);
      expect(_chat(c, 'a')?.unreadCount, 0);
    });

    test('updating an unknown chat is a no-op', () {
      final c = _container();
      _seed(c, [
        {'uuid': 'g', 'name': 'Group', 'type': 'GROUP'},
      ]);

      c.read(chatListProvider.notifier)
          .onChatUpdate('missing', 'unknown', const {});

      expect(_chat(c, 'g')?.name, 'Group');
    });
  });

  group('pins and deleted previews', () {
    late AppDatabase db;

    setUp(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      db = AppDatabase.instance;
      await db.initialize(inMemory: true);
      await db.clear();
    });

    tearDown(() async {
      await db.close();
    });

    ProviderContainer dbContainer({required dynamic gateway}) {
      final c = ProviderContainer(
        overrides: [
          userStoreProvider.overrideWith(() => _FakeUsers('me')),
          databaseProvider.overrideWithValue(db),
          apiGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('pinChats, movePinnedChat and unpinChats keep the order', () async {
      await db.chat.add({'uuid': 'g1', 'name': 'G1', 'type': 'GROUP'});
      await db.chat.add({'uuid': 'g2', 'name': 'G2', 'type': 'GROUP'});
      final gateway = FakeGateway(
        FakeHttp.replying((options) {
          final body = options.data;
          final position = body is Map ? body['position'] : null;
          return envelope(data: {'position': position, 'userEventID': 5});
        }),
      );
      final c = dbContainer(gateway: gateway);
      _seed(c, [
        {'uuid': 'g1', 'name': 'G1', 'type': 'GROUP'},
        {'uuid': 'g2', 'name': 'G2', 'type': 'GROUP'},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      await notifier.pinChats(['g1', 'g2', 'missing']);
      expect(_chat(c, 'g1')?.pinPosition, 0);
      expect(_chat(c, 'g2')?.pinPosition, 1);
      expect(gateway.requests.map((r) => r.path), ['/chat/pin', '/chat/pin']);

      await notifier.movePinnedChat('g1', 1);
      expect(_order(c), ['g2', 'g1']);
      expect(_chat(c, 'g1')?.pinPosition, 1);

      await notifier.unpinChats(['g1']);
      expect(_chat(c, 'g1')?.isPinned, isFalse);
      expect(_chat(c, 'g2')?.pinPosition, 0);
      expect(gateway.requests.last.path, '/chat/pin');
    });

    test('a failed move restores the previous pin order', () async {
      final c = dbContainer(gateway: FakeGateway.offline());
      _seed(c, [
        {'uuid': 'g1', 'name': 'G1', 'type': 'GROUP', 'pinPosition': 0},
        {'uuid': 'g2', 'name': 'G2', 'type': 'GROUP', 'pinPosition': 1},
      ]);
      final notifier = c.read(chatListProvider.notifier);

      await notifier.movePinnedChat('g1', 1);

      expect(_order(c), ['g1', 'g2']);
      expect(_chat(c, 'g1')?.pinPosition, 0);
      expect(_chat(c, 'g2')?.pinPosition, 1);
    });

    test('a failed unpin is ignored', () async {
      final c = dbContainer(gateway: FakeGateway.offline());
      _seed(c, [
        {'uuid': 'g1', 'name': 'G1', 'type': 'GROUP', 'pinPosition': 0},
        {'uuid': 'g2', 'name': 'G2', 'type': 'GROUP', 'pinPosition': 1},
      ]);

      await c.read(chatListProvider.notifier).unpinChats(['g1', 'missing']);

      expect(_chat(c, 'g1')?.isPinned, isFalse);
      expect(_chat(c, 'g2')?.pinPosition, 0);
    });

    test('deleting the preview message loads the previous one', () async {
      await db.chat.add({'uuid': 'g', 'name': 'Group', 'type': 'GROUP'});
      await db.message.add({
        'id': 1,
        'chatUUID': 'g',
        'subID': 0,
        'senderUUID': 'u',
        'content': 'older',
        'createdAt': '2026-01-01T10:00:00.000Z',
      });
      final c = dbContainer(gateway: FakeGateway.always({'success': true}));
      _seed(c, [
        {
          'uuid': 'g',
          'name': 'Group',
          'type': 'GROUP',
          'lastMessage': {'id': 2, 'subID': 0, 'messageID': 2, 'content': 'gone'},
        },
      ]);

      c.read(chatListProvider.notifier).onMessageUpdate('g', 0, '2', 'delete', {});
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(_chat(c, 'g')?.lastMessage?['content'], 'older');
    });

    test('deleting a preview with no older message clears it', () async {
      await db.chat.add({'uuid': 'g', 'name': 'Group', 'type': 'GROUP'});
      final c = dbContainer(gateway: FakeGateway.always({'success': true}));
      _seed(c, [
        {
          'uuid': 'g',
          'name': 'Group',
          'type': 'GROUP',
          'lastMessage': {'id': 2, 'subID': 0, 'messageID': 2, 'content': 'gone'},
        },
      ]);
      final notifier = c.read(chatListProvider.notifier);

      notifier.onMessageUpdate('g', 1, '2', 'delete', {});
      notifier.onMessageUpdate('g', 0, '99', 'delete', {});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(_chat(c, 'g')?.lastMessage?['content'], 'gone');

      notifier.onMessageUpdate('g', 0, '2', 'delete', {});
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(_chat(c, 'g')?.lastMessage, isNull);
    });
  });
}
