import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/message_actions_service.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    databaseFactory = databaseFactoryFfi;
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
  });

  tearDown(() async {
    await db.close();
  });

  test('deletes the message on the server and locally', () async {
    final gateway = FakeGateway.always({'chatEventID': 12});
    final service = MessageActionsService(gateway);

    final ok = await service.delete(
      chatUUID: 'chat-1',
      subID: 0,
      messageID: '7',
    );

    expect(ok, isTrue);
    expect(gateway.http.only.method, 'DELETE');
    expect(gateway.http.only.path, '/message');
    expect(gateway.http.only.json, {
      'chatUUID': 'chat-1',
      'subID': 0,
      'messageID': '7',
    });
  });

  test('returns false when the server rejects the deletion', () async {
    final service = MessageActionsService(FakeGateway.failure());

    final ok = await service.delete(
      chatUUID: 'chat-1',
      subID: 0,
      messageID: '7',
    );

    expect(ok, isFalse);
  });

  test('returns false when the transport fails', () async {
    final service = MessageActionsService(FakeGateway.offline());

    final ok = await service.delete(
      chatUUID: 'chat-1',
      subID: 0,
      messageID: '7',
    );

    expect(ok, isFalse);
  });
}
