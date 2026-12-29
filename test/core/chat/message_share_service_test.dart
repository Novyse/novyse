import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_share_service.dart';
import 'package:novyse/core/stores/message/message_store.dart';

void main() {
  group('MessageShareService', () {
    test('joinTexts joins non-empty trimmed contents', () {
      final msgs = [
        MessageModel(
          id: 1,
          chatUUID: 'c',
          userUUID: 'u',
          createdAt: DateTime.now(),
          content: '  hello  ',
        ),
        MessageModel(
          id: 2,
          chatUUID: 'c',
          userUUID: 'u',
          createdAt: DateTime.now(),
          content: '',
        ),
        MessageModel(
          id: 3,
          chatUUID: 'c',
          userUUID: 'u',
          createdAt: DateTime.now(),
          content: 'world',
        ),
      ];
      expect(MessageShareService.joinTexts(msgs), 'hello\n\nworld');
    });

    test('joinTexts returns empty when all blank', () {
      final msgs = [
        MessageModel(
          id: 1,
          chatUUID: 'c',
          userUUID: 'u',
          createdAt: DateTime.now(),
        ),
      ];
      expect(MessageShareService.joinTexts(msgs), '');
    });
  });
}
