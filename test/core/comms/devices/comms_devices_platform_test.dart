import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/comms/devices/comms_devices_platform.dart';
import 'package:novyse/core/utils/platform.dart';

import '../../../helpers/fake_room.dart';

class _FakeRemoteAudio implements RemoteAudioTrack {
  _FakeRemoteAudio({this.throwOnSink = false});

  @override
  String get sid => 'TR_1';
  final bool throwOnSink;
  final List<String> sinks = [];

  @override
  void setSinkId(String deviceId) {
    if (throwOnSink) throw StateError('sink failed');
    sinks.add(deviceId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTrack implements Track {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePub implements RemoteTrackPublication<RemoteAudioTrack> {
  _FakePub(this.track);

  @override
  final RemoteAudioTrack? track;

  @override
  String get sid => 'TR_1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeParticipant implements RemoteParticipant {
  _FakeParticipant(this.pubs);

  final List<RemoteTrackPublication<RemoteAudioTrack>> pubs;

  @override
  List<RemoteTrackPublication<RemoteAudioTrack>> get audioTrackPublications =>
      pubs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Output routing branches on the platform: the room (and the OS enumerator)
/// is replaced with a fake, so every guard is exercised on the VM.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('FlutterWebRTC.Method');
  final calls = <MethodCall>[];

  void mockSources(
    List<Map<String, Object?>> sources, {
    bool fail = false,
  }) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (fail) {
            throw PlatformException(code: 'denied', message: 'no permission');
          }
          if (call.method == 'getSources') {
            return <String, Object?>{'sources': sources};
          }
          return null;
        });
  }

  Map<String, Object?> source(String id, String kind) => {
    'deviceId': id,
    'label': id,
    'kind': kind,
    'groupId': '',
  };

  setUp(calls.clear);

  tearDown(() {
    debugOverridePlatform = null;
    debugOverrideOS = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('applyAudioOutput', () {
    test('does nothing without a room', () async {
      await CommsDevicesPlatform.applyAudioOutput(
        room: null,
        savedId: 'speaker-1',
      );
    });

    test('the default id never reaches the OS enumerator', () async {
      debugOverridePlatform = AppPlatform.desktop;

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'default',
      );
    });

    test('an empty id is treated as the system default', () async {
      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: '',
      );
    });

    test('the web branch leaves an empty room alone', () async {
      debugOverridePlatform = AppPlatform.web;

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'speaker-1',
      );
    });

    test('desktop selects the matching output device', () async {
      debugOverridePlatform = AppPlatform.desktop;
      debugOverrideOS = AppOS.linux;
      mockSources([
        source('speaker-1', 'audiooutput'),
        source('mic-1', 'audioinput'),
      ]);

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'speaker-1',
      );

      final selected = calls.where((c) => c.method == 'selectAudioOutput');
      expect(selected, hasLength(1));
      expect(
        (selected.single.arguments as Map)['deviceId'],
        'speaker-1',
      );
    });

    test('desktop reports an output device that is gone', () async {
      debugOverridePlatform = AppPlatform.desktop;
      debugOverrideOS = AppOS.linux;
      mockSources([source('other', 'audiooutput')]);

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'speaker-1',
      );

      expect(calls.where((c) => c.method == 'selectAudioOutput'), isEmpty);
    });

    test('desktop swallows an enumeration failure', () async {
      debugOverridePlatform = AppPlatform.desktop;
      debugOverrideOS = AppOS.linux;
      mockSources(const [], fail: true);

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'speaker-1',
      );

      expect(calls.map((c) => c.method), contains('getSources'));
    });

    test('iOS keeps the system output routing', () async {
      debugOverridePlatform = AppPlatform.mobile;
      debugOverrideOS = AppOS.ios;
      mockSources([source('speaker-1', 'audiooutput')]);

      await CommsDevicesPlatform.applyAudioOutput(
        room: FakeRoom(),
        savedId: 'speaker-1',
      );

      expect(calls, isEmpty);
    });

    test('web routes every remote audio track to the sink', () async {
      debugOverridePlatform = AppPlatform.web;
      final good = _FakeRemoteAudio();
      final bad = _FakeRemoteAudio(throwOnSink: true);
      final room = FakeRoom()
        ..remote = {
          'alice': _FakeParticipant([
            _FakePub(good),
            _FakePub(null),
          ]),
          'bob': _FakeParticipant([_FakePub(bad)]),
        };

      await CommsDevicesPlatform.applyAudioOutput(
        room: room,
        savedId: 'speaker-1',
      );

      expect(good.sinks, ['speaker-1']);
      expect(bad.sinks, isEmpty);
    });
  });

  group('applyAudioOutputToTrack', () {
    test('does nothing off web', () {
      debugOverrideOS = AppOS.linux;
      final track = _FakeRemoteAudio();

      CommsDevicesPlatform.applyAudioOutputToTrack(
        track: track,
        savedOutputId: 'speaker-1',
      );

      expect(track.sinks, isEmpty);
    });

    test('the default output never calls setSinkId', () {
      debugOverrideOS = AppOS.web;
      final track = _FakeRemoteAudio();

      CommsDevicesPlatform.applyAudioOutputToTrack(
        track: track,
        savedOutputId: 'default',
      );

      expect(track.sinks, isEmpty);
    });

    test('web routes a remote audio track', () {
      debugOverrideOS = AppOS.web;
      final track = _FakeRemoteAudio();

      CommsDevicesPlatform.applyAudioOutputToTrack(
        track: track,
        savedOutputId: 'speaker-1',
      );

      expect(track.sinks, ['speaker-1']);
    });

    test('web ignores a non audio track', () {
      debugOverrideOS = AppOS.web;

      CommsDevicesPlatform.applyAudioOutputToTrack(
        track: _FakeTrack(),
        savedOutputId: 'speaker-1',
      );
    });

    test('web swallows a failing setSinkId', () {
      debugOverrideOS = AppOS.web;
      final track = _FakeRemoteAudio(throwOnSink: true);

      CommsDevicesPlatform.applyAudioOutputToTrack(
        track: track,
        savedOutputId: 'speaker-1',
      );

      expect(track.sinks, isEmpty);
    });
  });
}
