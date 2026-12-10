import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_read_service.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';

void main() {
  late AppDatabase db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    setApiGatewayForTesting(null);
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    await db.chat.add({'uuid': 'chat-1', 'type': 'GROUP'});
    await db.message.add({
      'id': 4,
      'chatUUID': 'chat-1',
      'subID': 0,
      'senderUUID': 'u2',
      'content': 'hello',
      'created_at': '2026-01-01T10:00:00.000Z',
    });
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    await db.close();
  });

  group('markUpTo', () {
    test('ignores empty ids and non-positive message ids', () async {
      final service = MessageReadService.instance;

      expect(
        await service.markUpTo(
          chatUUID: '',
          subID: 0,
          localUserUUID: 'u1',
          messageID: 4,
        ),
        isFalse,
      );
      expect(
        await service.markUpTo(
          chatUUID: 'chat-1',
          subID: 0,
          localUserUUID: '',
          messageID: 4,
        ),
        isFalse,
      );
      expect(
        await service.markUpTo(
          chatUUID: 'chat-1',
          subID: 0,
          localUserUUID: 'u1',
          messageID: 0,
        ),
        isFalse,
      );
    });

    test('stops when the caller is no longer active', () async {
      final gateway = FakeGateway.always({'chatEventID': 9});
      setApiGatewayForTesting(gateway);

      final ok = await MessageReadService.instance.markUpTo(
        chatUUID: 'chat-1',
        subID: 0,
        localUserUUID: 'u1',
        messageID: 4,
        isStillActive: () => false,
      );

      expect(ok, isFalse);
      expect(gateway.requests, isEmpty);
    });

    test('sends the watermark and stores the read receipt', () async {
      final gateway = FakeGateway.always({
        'chatEventID': 11,
        'userUUID': 'u1',
        'readAt': '2026-01-01T11:00:00.000Z',
      });
      setApiGatewayForTesting(gateway);

      final ok = await MessageReadService.instance.markUpTo(
        chatUUID: 'chat-1',
        subID: 0,
        localUserUUID: 'u1',
        messageID: 4,
        isStillActive: () => true,
      );

      expect(ok, isTrue);
      expect(gateway.http.only.path, '/message/read');
      expect(gateway.http.only.json, {
        'chatUUID': 'chat-1',
        'subID': 0,
        'messageID': '4',
      });

      final reads = await db.rawDb!.query(
        'message_read',
        where: 'chatUUID = ? AND messageID = ?',
        whereArgs: ['chat-1', 4],
      );
      expect(reads, hasLength(1));
      expect(reads.single['userUUID'], 'u1');
      expect(reads.single['readAt'], '2026-01-01T11:00:00.000Z');

      final chat = await db.rawDb!.query(
        'chat',
        where: 'uuid = ?',
        whereArgs: ['chat-1'],
      );
      expect(chat.single['eventID'], 11);
    });

    test('returns false when the server rejects the receipt', () async {
      setApiGatewayForTesting(FakeGateway.failure());

      final ok = await MessageReadService.instance.markUpTo(
        chatUUID: 'chat-1',
        subID: 0,
        localUserUUID: 'u1',
        messageID: 4,
      );

      expect(ok, isFalse);
      final reads = await db.rawDb!.query('message_read');
      expect(reads, isEmpty);
    });

    test('returns false when the transport fails', () async {
      setApiGatewayForTesting(FakeGateway.offline());

      final ok = await MessageReadService.instance.markUpTo(
        chatUUID: 'chat-1',
        subID: 0,
        localUserUUID: 'u1',
        messageID: 4,
      );

      expect(ok, isFalse);
    });
  });

  group('markNotificationMessageAsRead', () {
    test('ignores empty ids', () async {
      final service = MessageReadService.instance;

      expect(
        await service.markNotificationMessageAsRead(
          chatUUID: '',
          subID: 0,
          messageID: '4',
        ),
        isFalse,
      );
      expect(
        await service.markNotificationMessageAsRead(
          chatUUID: 'chat-1',
          subID: 0,
          messageID: '',
        ),
        isFalse,
      );
    });

    test('stores the receipt and decrements the chat badge', () async {
      setApiGatewayForTesting(
        FakeGateway.always({
          'chatEventID': 12,
          'userUUID': 'u1',
          'readAt': '2026-01-01T12:00:00.000Z',
        }),
      );

      ChatBadgeDecrementEvent? event;
      final sub = eventBus.on<ChatBadgeDecrementEvent>().listen(
        (e) => event = e,
      );

      final ok = await MessageReadService.instance
          .markNotificationMessageAsRead(
            chatUUID: 'chat-1',
            subID: 0,
            messageID: '4',
          );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(ok, isTrue);
      expect(event, isNotNull);
      expect(event!.chatUUID, 'chat-1');
      expect(event!.targetId, 4);
      expect(event!.count, 1);

      final reads = await db.rawDb!.query('message_read');
      expect(reads, hasLength(1));

      await sub.cancel();
    });

    test('does not emit the badge event when the server rejects', () async {
      setApiGatewayForTesting(FakeGateway.failure());

      ChatBadgeDecrementEvent? event;
      final sub = eventBus.on<ChatBadgeDecrementEvent>().listen(
        (e) => event = e,
      );

      final ok = await MessageReadService.instance
          .markNotificationMessageAsRead(
            chatUUID: 'chat-1',
            subID: 0,
            messageID: '4',
          );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(ok, isFalse);
      expect(event, isNull);

      await sub.cancel();
    });
  });
}
