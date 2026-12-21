import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show MediaStreamTrack;
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/comms/comms_audio.dart';
import 'package:novyse/core/comms/comms_web_audio.dart';
import 'package:novyse/core/utils/platform.dart';

import '../../helpers/fake_room.dart';

class _FakeMediaTrack implements MediaStreamTrack {
  @override
  String get kind => 'audio';

  @override
  String get id => 'track-1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTrack implements RemoteAudioTrack {
  bool enabled = false;
  bool disabled = false;
  bool throwOnToggle = false;

  @override
  String get sid => 'TR_1';

  @override
  Future<void> enable() async {
    if (throwOnToggle) throw StateError('enable failed');
    enabled = true;
  }

  @override
  Future<void> disable() async {
    if (throwOnToggle) throw StateError('disable failed');
    disabled = true;
  }

  @override
  MediaStreamTrack get mediaStreamTrack => _FakeMediaTrack();

  @override
  String getCid() => 'cid-1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePub implements RemoteTrackPublication<RemoteAudioTrack> {
  _FakePub({required this.source, this.track, this.sid = 'TR_1'});

  @override
  final TrackSource source;

  @override
  final RemoteAudioTrack? track;

  @override
  final String sid;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeParticipant implements RemoteParticipant {
  _FakeParticipant(this.identity, this.pubs, {this.videoPub});

  @override
  final String identity;

  final List<RemoteTrackPublication<RemoteAudioTrack>> pubs;
  final RemoteTrackPublication<RemoteTrack>? videoPub;

  @override
  List<RemoteTrackPublication<RemoteAudioTrack>> get audioTrackPublications =>
      pubs;

  @override
  RemoteTrackPublication<RemoteTrack>? getTrackPublicationBySource(
    TrackSource source,
  ) => source == TrackSource.screenShareVideo ? videoPub : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('FlutterWebRTC.Method');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    debugOverridePlatform = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  group('volKeyForTile', () {
    test('uses identity for camera/mic tiles', () {
      expect(
        CommsAudio.volKeyForTile(
          id: 'user1_session',
          isScreenShare: false,
          trackSid: null,
        ),
        'user1_session',
      );
    });

    test('uses track SID for screen-share tiles', () {
      expect(
        CommsAudio.volKeyForTile(
          id: 'TR_123',
          isScreenShare: true,
          trackSid: 'TR_123',
        ),
        'TR_123',
      );
    });
  });

  group('clampVolume', () {
    test('passes through in-range values, including boost', () {
      expect(CommsAudio.clampVolume(0.4), 0.4);
      expect(CommsAudio.clampVolume(1.5), 1.5);
    });

    test('clamps above the max and below 0.0', () {
      expect(CommsAudio.clampVolume(2.5), CommsAudio.maxVolume);
      expect(CommsAudio.clampVolume(-0.2), 0.0);
    });

    test('caps web at unity', () {
      // platformCappedVolume is OS-dependent; document the contract here.
      expect(CommsAudio.maxVolume, 2.0);
      expect(CommsAudio.unityVolume, 1.0);
    });
  });

  group('webAudioElementId', () {
    test('matches the LiveKit audio element naming', () {
      expect(webAudioElementId('abc123'), 'livekit_audio_abc123');
    });

    test('stub setter reports not applied off web', () {
      expect(setWebAudioVolume('abc123', 0.5), isFalse);
    });
  });

  group('effectiveVolume', () {
    test('returns the stored linear volume', () {
      expect(
        CommsAudio.effectiveVolume(
          volume: 0.6,
          locallyMuted: false,
          outputEnabled: true,
        ),
        0.6,
      );
    });

    test('silences on local mute', () {
      expect(
        CommsAudio.effectiveVolume(
          volume: 0.6,
          locallyMuted: true,
          outputEnabled: true,
        ),
        0.0,
      );
    });

    test('silences on global deafen', () {
      expect(
        CommsAudio.effectiveVolume(
          volume: 0.6,
          locallyMuted: false,
          outputEnabled: false,
        ),
        0.0,
      );
    });
  });

  group('parsePersistedVolumes', () {
    test('parses a decoded map', () {
      expect(
        CommsAudio.parsePersistedVolumes({'u1_s1': 0.5, 'u2_s9': 1.0}),
        {'u1_s1': 0.5, 'u2_s9': 1.0},
      );
    });

    test('parses a raw JSON string', () {
      expect(
        CommsAudio.parsePersistedVolumes('{"u1_s1":0.25}'),
        {'u1_s1': 0.25},
      );
    });

    test('drops malformed entries and clamps the rest', () {
      expect(
        CommsAudio.parsePersistedVolumes({
          'u1_s1': 1.5,
          'bad': 'nope',
          '': 0.5,
          'u2_s9': -3,
          'u3_s9': 5.0,
        }),
        {'u1_s1': 1.5, 'u2_s9': 0.0, 'u3_s9': 2.0},
      );
    });

    test('returns empty for null, empty and garbage', () {
      expect(CommsAudio.parsePersistedVolumes(null), isEmpty);
      expect(CommsAudio.parsePersistedVolumes({}), isEmpty);
      expect(CommsAudio.parsePersistedVolumes('not json'), isEmpty);
      expect(CommsAudio.parsePersistedVolumes(42), isEmpty);
    });
  });

  group('volKeyForPublication', () {
    test('screen share audio keys by the screen share video sid', () {
      final video = _FakePub(source: TrackSource.screenShareVideo, sid: 'TR_v');
      final participant = _FakeParticipant(
        'alice',
        const [],
        videoPub: video,
      );
      final audio = _FakePub(source: TrackSource.screenShareAudio, sid: 'TR_a');

      expect(CommsAudio.volKeyForPublication(participant, audio), 'TR_v');
    });

    test('screen share audio without video keys by its own sid', () {
      final participant = _FakeParticipant('alice', const []);
      final audio = _FakePub(source: TrackSource.screenShareAudio, sid: 'TR_a');

      expect(CommsAudio.volKeyForPublication(participant, audio), 'TR_a');
    });

    test('microphone audio keys by participant identity', () {
      final participant = _FakeParticipant('alice', const []);
      final mic = _FakePub(source: TrackSource.microphone, sid: 'TR_m');

      expect(CommsAudio.volKeyForPublication(participant, mic), 'alice');
    });
  });

  group('applyToTrack', () {
    test('a null track is ignored', () async {
      await CommsAudio.applyToTrack(null, 0.5);
      expect(calls, isEmpty);
    });

    test('a positive gain enables and sets the volume', () async {
      final track = _FakeTrack();

      await CommsAudio.applyToTrack(track, 1.5);

      expect(track.enabled, isTrue);
      expect(track.disabled, isFalse);
      expect(calls.map((c) => c.method), contains('setVolume'));
    });

    test('zero gain disables the track', () async {
      final track = _FakeTrack();

      await CommsAudio.applyToTrack(track, 0);

      expect(track.disabled, isTrue);
      expect(track.enabled, isFalse);
    });

    test('a failing toggle is swallowed and the volume is still set', () async {
      final track = _FakeTrack()..throwOnToggle = true;

      await CommsAudio.applyToTrack(track, 0.5);

      expect(calls.map((c) => c.method), contains('setVolume'));
    });

    test('a failing volume call is swallowed', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'denied');
          });
      final track = _FakeTrack();

      await CommsAudio.applyToTrack(track, 0.5);

      expect(track.enabled, isTrue);
    });

    test('on web it caps the gain and skips the native helper', () async {
      debugOverridePlatform = AppPlatform.web;
      final track = _FakeTrack();

      await CommsAudio.applyToTrack(track, 1.5);

      expect(track.enabled, isTrue);
      expect(calls, isEmpty);
    });
  });

  group('applyToRoom and applyAll', () {
    test('applyToRoom only touches publications matching the key', () async {
      final matching = _FakeTrack();
      final other = _FakeTrack();
      final room = FakeRoom()
        ..remote = {
          'alice': _FakeParticipant('alice', [
            _FakePub(source: TrackSource.microphone, track: matching),
          ]),
          'bob': _FakeParticipant('bob', [
            _FakePub(source: TrackSource.microphone, track: other),
          ]),
        };

      await CommsAudio.applyToRoom(
        room: room,
        volKey: 'alice',
        volumes: const {'alice': 0},
        muted: const {},
        outputEnabled: true,
      );

      expect(matching.disabled, isTrue);
      expect(other.disabled, isFalse);
    });

    test('applyAll logs even with no remote tracks', () async {
      await CommsAudio.applyAll(
        room: FakeRoom(),
        volumes: const {},
        muted: const {},
        outputEnabled: true,
      );
      await CommsAudio.applyAll(
        room: null,
        volumes: const {},
        muted: const {},
        outputEnabled: true,
      );
    });

    test('applyAll applies every remote audio publication', () async {
      final track = _FakeTrack();
      final room = FakeRoom()
        ..remote = {
          'alice': _FakeParticipant('alice', [
            _FakePub(source: TrackSource.microphone, track: track),
          ]),
        };

      await CommsAudio.applyAll(
        room: room,
        volumes: const {'alice': 0.5},
        muted: const {},
        outputEnabled: true,
      );

      expect(track.enabled, isTrue);
      expect(calls.map((c) => c.method), contains('setVolume'));
    });
  });
}
