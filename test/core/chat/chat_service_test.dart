import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/chat_service.dart';

import '../../helpers/fake_gateway.dart';

void main() {
  group('ChatService', () {
    test('checks handle availability through the gateway', () async {
      final gateway = FakeGateway.always({'available': true});
      final service = ChatService(gateway);

      final res = await service.checkHandle('ada');

      expect(res.success, isTrue);
      expect(res.available, isTrue);
      expect(gateway.http.only.path, '/check/handle');
      expect(gateway.http.only.query, {'handle': 'ada'});
    });

    test('reports an taken handle as unavailable', () async {
      final service = ChatService(FakeGateway.always({'available': false}));

      final res = await service.checkHandle('taken');

      expect(res.success, isTrue);
      expect(res.available, isFalse);
    });

    test('creates a group chat with members, name and handle', () async {
      final gateway = FakeGateway.always({
        'chat': {'uuid': 'chat-1'},
        'users': <Object>[],
      });
      final service = ChatService(gateway);

      final res = await service.create(
        type: 'GROUP',
        name: 'Team',
        handle: 'team',
        memberUUIDs: ['u1', 'u2'],
      );

      expect(res['success'], isTrue);
      expect(res['chat'], {'uuid': 'chat-1'});
      expect(gateway.http.only.method, 'POST');
      expect(gateway.http.only.path, '/chat/create');
      expect(gateway.http.only.json, {
        'type': 'GROUP',
        'memberUUIDs': ['u1', 'u2'],
        'name': 'Team',
        'handle': 'team',
      });
    });

    test('creates a DM without a name or handle', () async {
      final gateway = FakeGateway.always({'chat': {'uuid': 'dm-1'}});
      final service = ChatService(gateway);

      await service.create(type: 'DM', memberUUIDs: ['u1']);

      expect(gateway.http.only.json, {
        'type': 'DM',
        'memberUUIDs': ['u1'],
      });
    });

    test('reports a failed creation', () async {
      final service = ChatService(FakeGateway.failure());

      final res = await service.create(type: 'GROUP');

      expect(res, {'success': false});
    });

    test('joins a chat by handle', () async {
      final gateway = FakeGateway.always({'chat': {'uuid': 'chat-2'}});
      final service = ChatService(gateway);

      final res = await service.join('team');

      expect(res['success'], isTrue);
      expect(gateway.http.only.path, '/chat/join');
      expect(gateway.http.only.json, {'handle': 'team'});
    });

    test('creates a sub channel', () async {
      final gateway = FakeGateway.always({'id': 3, 'name': 'Dev'});
      final service = ChatService(gateway);

      final res = await service.createSub(
        chatUUID: 'forum',
        name: 'Dev',
        type: 'CHANNEL',
      );

      expect(res.success, isTrue);
      expect(res.sub, {'id': 3, 'name': 'Dev'});
      expect(gateway.http.only.path, '/chat/sub/create');
      expect(gateway.http.only.json, {
        'chatUUID': 'forum',
        'name': 'Dev',
        'type': 'CHANNEL',
      });
    });

    test('reports a failed sub channel creation', () async {
      final service = ChatService(FakeGateway.failure());

      final res = await service.createSub(
        chatUUID: 'forum',
        name: 'Dev',
        type: 'CHANNEL',
      );

      expect(res.success, isFalse);
      expect(res.sub, isNull);
    });
  });
}
