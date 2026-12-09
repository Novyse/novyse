import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime/chat_publish.dart';

import '../../../helpers/fake_centrifuge_client.dart';

void main() {
  test('publishing without a connection is a no-op', () async {
    await expectLater(
      publishOnChat(null, 'chat-1', {'type': 'typing'}),
      completes,
    );
  });

  test('publishes the JSON payload on the chat channel', () async {
    final client = FakeCentrifugeClient();
    addTearDown(client.close);

    await publishOnChat(client, 'chat-9', {'type': 'typing', 'value': true});

    expect(client.publishCalls, hasLength(1));
    expect(client.publishCalls.single.channel, 'chat:chat-9');
    expect(jsonDecode(utf8.decode(client.publishCalls.single.data)), {
      'type': 'typing',
      'value': true,
    });
  });

  test('a rejected publication is swallowed', () async {
    final client = FakeCentrifugeClient()
      ..publishError = Exception('not subscribed');
    addTearDown(client.close);

    await expectLater(
      publishOnChat(client, 'chat-1', {'type': 'typing'}),
      completes,
    );
    expect(client.publishCalls, hasLength(1));
  });
}
