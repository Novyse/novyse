import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';

void main() {
  group('ChatModel', () {
    test('fromMap reads basic fields', () {
      final m = ChatModel.fromMap({
        'uuid': 'u1',
        'name': 'Chat',
        'type': 'GROUP',
        'unreadCount': 3,
        'members': [
          {'id': 1},
        ],
      });
      expect(m.uuid, 'u1');
      expect(m.name, 'Chat');
      expect(m.type, 'GROUP');
      expect(m.unreadCount, 3);
      expect(m.members, hasLength(1));
      expect(m.isPinned, isFalse);
    });

    test('fromMap falls back on chatUUID and defaults', () {
      final m = ChatModel.fromMap({'chatUUID': 'c2'});
      expect(m.uuid, 'c2');
      expect(m.name, '');
      expect(m.type, 'DM');
    });

    test('fromMap resolves lastMessage from messages', () {
      final m = ChatModel.fromMap({
        'uuid': 'u',
        'messages': [
          {'content': 'first', 'createdAt': '2024-01-01T00:00:00Z'},
          {'content': 'second', 'createdAt': '2024-02-01T00:00:00Z'},
        ],
      });
      expect(m.lastMessage, isNotNull);
      expect(m.lastMessage!['content'], 'second');
    });

    test('fromMap resolves lastMessage from subs', () {
      final m = ChatModel.fromMap({
        'uuid': 'u',
        'subs': [
          {
            'lastMessage': {'content': 'submsg'},
          },
        ],
      });
      expect(m.lastMessage?['content'], 'submsg');
    });

    test('copyWith clearLastMessage and clearPinPosition', () {
      const m = ChatModel(uuid: 'u', name: 'n', pinPosition: 1);
      final next = m.copyWith(clearLastMessage: true, clearPinPosition: true);
      expect(next.lastMessage, isNull);
      expect(next.pinPosition, isNull);
      expect(next.isPinned, isFalse);
    });

    test('copyWith updates unreadCount', () {
      const m = ChatModel(uuid: 'u', name: 'n', unreadCount: 0);
      expect(m.copyWith(unreadCount: 5).unreadCount, 5);
    });
  });

  group('ChatListState', () {
    test('copyWith updates fields', () {
      const s = ChatListState();
      final next = s.copyWith(loading: true, chats: const []);
      expect(next.loading, isTrue);
      expect(next.chats, isEmpty);
    });
  });
}
