import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/plugins/activity_stream.dart';
import 'package:novyse/core/plugins/bridge/bridge_protocol.dart';
import 'package:novyse/core/plugins/plugin_exception.dart';

import '../../helpers/fake_room.dart';

class _FakeRemote implements RemoteParticipant {
  _FakeRemote(this.identity);

  @override
  final String identity;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLocal implements LocalParticipant {
  final List<({List<int> data, bool? reliable, String? topic})> sent = [];

  @override
  Future<void> publishData(
    List<int> data, {
    bool? reliable,
    List<String>? destinationIdentities,
    String? topic,
  }) async {
    sent.add((data: List<int>.from(data), reliable: reliable, topic: topic));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  ActivityStream stream() => ActivityStream(
    instanceId: 'act-1',
    room: () => null,
    onPacket: (sender, bytes) {},
  );

  test('topics are namespaced by instance', () {
    expect(ActivityStream.topicFor('act-1'), 'act.act-1');
    expect(ActivityStream.controlTopicFor('act-1'), 'act.act-1.ctl');
  });

  test('send refuses a stream packet over the ceiling', () async {
    await expectLater(
      stream().send(Uint8List(BridgeProtocol.maxStreamBytes + 1)),
      throwsA(
        isA<PluginCacheException>().having(
          (error) => error.code,
          'code',
          'E_TOO_LARGE',
        ),
      ),
    );
  });

  test('send without a room is a no-op for a small packet', () async {
    await stream().send(Uint8List(1));
  });

  test('publishAction refuses an action over the ceiling', () async {
    await expectLater(
      stream().publishAction(Uint8List(BridgeProtocol.maxActionBytes + 1)),
      throwsA(
        isA<PluginCacheException>().having(
          (error) => error.code,
          'code',
          'E_TOO_LARGE',
        ),
      ),
    );
  });

  test('publishAction requires a room', () async {
    await expectLater(
      stream().publishAction(Uint8List(1)),
      throwsA(
        isA<PluginCacheException>().having(
          (error) => error.code,
          'code',
          'E_NOT_IN_ROOM',
        ),
      ),
    );
  });

  group('room binding', () {
    test('routes packets and actions on its own topics only', () async {
      final room = FakeRoom();
      final packets = <(String, List<int>)>[];
      final actions = <(String, List<int>)>[];
      final subject = ActivityStream(
        instanceId: 'act-1',
        room: () => room,
        onPacket: (sender, bytes) => packets.add((sender, bytes.toList())),
        onAction: (sender, bytes) => actions.add((sender, bytes.toList())),
      );

      subject.bind();
      subject.bind(); // same room: no second listener

      room.emit(
        DataReceivedEvent(
          participant: _FakeRemote('alice'),
          data: const [1, 2],
          topic: 'act.act-1',
        ),
      );
      room.emit(
        DataReceivedEvent(
          participant: _FakeRemote('bob'),
          data: const [3],
          topic: 'act.act-1.ctl',
        ),
      );
      // Other topics, an empty sender and a server packet are ignored.
      room.emit(
        DataReceivedEvent(
          participant: _FakeRemote('alice'),
          data: const [9],
          topic: 'act.other',
        ),
      );
      room.emit(
        DataReceivedEvent(
          participant: _FakeRemote(''),
          data: const [9],
          topic: 'act.act-1',
        ),
      );
      room.emit(
        const DataReceivedEvent(
          participant: null,
          data: [9],
          topic: 'act.act-1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(packets, hasLength(1));
      expect(packets.single.$1, 'alice');
      expect(packets.single.$2, [1, 2]);
      expect(actions, hasLength(1));
      expect(actions.single.$1, 'bob');
      expect(actions.single.$2, [3]);

      subject.unbind();
      room.emit(
        DataReceivedEvent(
          participant: _FakeRemote('alice'),
          data: const [4],
          topic: 'act.act-1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(packets, hasLength(1));
    });

    test('rebinds when the room changes and disposes cleanly', () async {
      final first = FakeRoom();
      final second = FakeRoom();
      var current = first;
      final packets = <String>[];
      final subject = ActivityStream(
        instanceId: 'act-1',
        room: () => current,
        onPacket: (sender, bytes) => packets.add(sender),
      );

      subject.bind();
      current = second;
      subject.bind();

      first.emit(
        DataReceivedEvent(
          participant: _FakeRemote('old'),
          data: const [1],
          topic: 'act.act-1',
        ),
      );
      second.emit(
        DataReceivedEvent(
          participant: _FakeRemote('new'),
          data: const [2],
          topic: 'act.act-1',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(packets, ['new']);
      await subject.dispose();
    });

    test('a room without a local participant drops outgoing data', () async {
      final local = _FakeLocal();
      final room = FakeRoom()..local = local;
      final subject = ActivityStream(
        instanceId: 'act-1',
        room: () => room,
        onPacket: (sender, bytes) {},
      );

      await subject.send(Uint8List.fromList([1, 2]));
      await subject.publishAction(Uint8List.fromList([3, 4]));

      expect(local.sent, hasLength(2));
      expect(local.sent[0].data, [1, 2]);
      expect(local.sent[0].reliable, isFalse);
      expect(local.sent[0].topic, 'act.act-1');
      expect(local.sent[1].data, [3, 4]);
      expect(local.sent[1].reliable, isTrue);
      expect(local.sent[1].topic, 'act.act-1.ctl');

      room.local = null;
      await subject.send(Uint8List(1));
      await expectLater(
        subject.publishAction(Uint8List(1)),
        throwsA(
          isA<PluginCacheException>().having(
            (error) => error.code,
            'code',
            'E_NOT_IN_ROOM',
          ),
        ),
      );
      expect(local.sent, hasLength(2));
    });
  });
}
