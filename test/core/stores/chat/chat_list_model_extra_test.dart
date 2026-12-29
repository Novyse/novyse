import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';

void main() {
  group('ChatModel.fromMap', () {
    test('reads the flat fields and defaults the rest', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c1',
        'name': 'Team',
        'type': 'GROUP',
        'handle': 'team',
        'unreadCount': 3,
        'pinPosition': 2,
        'createdAt': '2026-01-02T03:04:05Z',
      });

      expect(chat.uuid, 'c1');
      expect(chat.name, 'Team');
      expect(chat.type, 'GROUP');
      expect(chat.handle, 'team');
      expect(chat.unreadCount, 3);
      expect(chat.isPinned, isTrue);
      expect(chat.pinPosition, 2);
      expect(chat.createdAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    });

    test('chatUUID and defaults are accepted', () {
      final chat = ChatModel.fromMap({'chatUUID': 'c2'});

      expect(chat.uuid, 'c2');
      expect(chat.name, '');
      expect(chat.type, 'DM');
      expect(chat.unreadCount, 0);
      expect(chat.isPinned, isFalse);
      expect(chat.members, isEmpty);
      expect(chat.lastMessage, isNull);
    });

    test('an explicit lastMessage wins', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c3',
        'lastMessage': {'id': 9, 'content': 'explicit'},
        'messages': [
          {'id': 1, 'content': 'older', 'createdAt': '2026-01-01T00:00:00Z'},
        ],
      });

      expect(chat.lastMessage!['content'], 'explicit');
    });

    test('the newest message is picked when there is no explicit one', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c4',
        'messages': [
          {'id': 1, 'content': 'old', 'createdAt': '2026-01-01T00:00:00Z'},
          {'id': 2, 'content': 'new', 'createdAt': '2026-03-01T00:00:00Z'},
          {'id': 3, 'content': 'mid', 'createdAt': '2026-02-01T00:00:00Z'},
        ],
      });

      expect(chat.lastMessage!['content'], 'new');
    });

    test('sub messages are considered too', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c5',
        'messages': [
          {'id': 1, 'content': 'base', 'createdAt': '2026-01-01T00:00:00Z'},
        ],
        'subs': [
          {
            'lastMessage': {
              'id': 2,
              'content': 'answer',
              'createdAt': '2026-05-01T00:00:00Z',
            },
          },
          {'lastMessage': 'not a map'},
        ],
      });

      expect(chat.lastMessage!['content'], 'answer');
    });

    test('a malformed list is ignored instead of throwing', () {
      final chat = ChatModel.fromMap({
        'uuid': 'c6',
        'members': 'nope',
        'messages': 'nope',
        'subs': 42,
      });

      expect(chat.members, isEmpty);
      expect(chat.subs, isEmpty);
      expect(chat.lastMessage, isNull);
    });

    test('an unparsable createdAt stays null', () {
      final chat = ChatModel.fromMap({'uuid': 'c7', 'createdAt': 'garbage'});

      expect(chat.createdAt, isNull);
    });
  });

  group('ChatModel.copyWith', () {
    const base = ChatModel(uuid: 'c', name: 'Chat', pinPosition: 1);
    const last = {'id': 1};

    test('keeps untouched fields', () {
      final copy = base.copyWith(unreadCount: 5);

      expect(copy.uuid, 'c');
      expect(copy.name, 'Chat');
      expect(copy.unreadCount, 5);
      expect(copy.pinPosition, 1);
    });

    test('can clear the pin and the last message', () {
      final copy = base.copyWith(
        lastMessage: last,
        clearLastMessage: true,
        clearPinPosition: true,
      );

      expect(copy.isPinned, isFalse);
      expect(copy.lastMessage, isNull);
    });

    test('a new last message replaces the old one', () {
      final copy = base.copyWith(lastMessage: last);

      expect(copy.lastMessage, last);
    });
  });

  test('ChatListState.copyWith keeps the other fields', () {
    const state = ChatListState(
      chats: [ChatModel(uuid: 'a', name: 'A')],
      loading: true,
    );
    final next = state.copyWith(loading: false);

    expect(next.chats, hasLength(1));
    expect(next.loading, isFalse);
    expect(next.pinnedChats, isEmpty);
  });
}
