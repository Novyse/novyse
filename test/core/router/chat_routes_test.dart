import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/router/chat_routes.dart';

void main() {
  group('chatUUIDFromPath', () {
    test('extracts the chat UUID', () {
      expect(chatUUIDFromPath('/chats/chat-1'), 'chat-1');
      expect(chatUUIDFromPath('/chats/chat-1/2'), 'chat-1');
      expect(chatUUIDFromPath('/chats/chat-1/2/overview'), 'chat-1');
    });

    test('returns null for paths outside a chat', () {
      expect(chatUUIDFromPath('/chats'), isNull);
      expect(chatUUIDFromPath('/settings'), isNull);
      expect(chatUUIDFromPath('/other/chat-1'), isNull);
    });

    test('ignores query parameters', () {
      expect(chatUUIDFromPath('/chats/chat-1/2?tab=members'), 'chat-1');
    });
  });

  group('chatSubIDFromPath', () {
    test('parses the sub id', () {
      expect(chatSubIDFromPath('/chats/chat-1/2'), 2);
      expect(chatSubIDFromPath('/chats/chat-1/2/overview'), 2);
    });

    test('defaults to zero when missing or invalid', () {
      expect(chatSubIDFromPath('/chats/chat-1'), 0);
      expect(chatSubIDFromPath('/chats/chat-1/dev'), 0);
      expect(chatSubIDFromPath('/chats/chat-1/2/overview/favorites'), 2);
    });
  });

  group('resolveChatSub', () {
    test('returns zero when the chat has no subs', () {
      expect(resolveChatSub(subs: const [], requestedSub: 3), 0);
    });

    test('keeps an existing requested sub', () {
      expect(
        resolveChatSub(
          subs: [
            {'id': 0},
            {'id': 2},
          ],
          requestedSub: 2,
        ),
        2,
      );
    });

    test('falls back to the first available sub', () {
      expect(
        resolveChatSub(
          subs: [
            {'id': 4},
            {'id': 5},
          ],
          requestedSub: 0,
        ),
        4,
      );
    });

    test('falls back to zero for a missing first sub id', () {
      expect(
        resolveChatSub(
          subs: [
            {'id': null},
          ],
          requestedSub: 1,
        ),
        0,
      );
    });
  });

  group('path builders', () {
    test('build chat, overview and favorites paths', () {
      expect(chatSubPath('chat-1', 2), '/chats/chat-1/2');
      expect(chatOverviewPath('chat-1', 2), '/chats/chat-1/2/overview');
      expect(
        chatFavoritesPath('chat-1', 2),
        '/chats/chat-1/2/overview/favorites',
      );
    });
  });

  group('tab helpers', () {
    test('maps tab indexes to paths', () {
      expect(pathForTab(0), '/chats');
      expect(pathForTab(1), '/settings');
      expect(pathForTab(2), '/profile');
      expect(pathForTab(9), '/chats');
    });

    test('maps paths back to their tab index', () {
      expect(tabIndexFromPath('/chats'), 0);
      expect(tabIndexFromPath('/settings/appearance'), 1);
      expect(tabIndexFromPath('/profile'), 2);
    });

    test('has no tab for chat detail and unknown paths', () {
      expect(tabIndexFromPath('/chats/chat-1/2'), isNull);
      expect(tabIndexFromPath('/welcome'), isNull);
    });
  });
}
