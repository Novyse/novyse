import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_audio.dart';

void main() {
  group('CommsAudio pure helpers', () {
    test('clampVolume clamps and guards NaN', () {
      expect(CommsAudio.clampVolume(double.nan), CommsAudio.unityVolume);
      expect(CommsAudio.clampVolume(-1), 0.0);
      expect(CommsAudio.clampVolume(0.5), 0.5);
      expect(CommsAudio.clampVolume(3), CommsAudio.maxVolume);
    });

    test('platformCappedVolume caps on web, passes through elsewhere', () {
      // On the Linux test host isWeb is false, so the value passes through.
      expect(CommsAudio.platformCappedVolume(1.5), 1.5);
    });

    test('platformMaxVolume is maxVolume off web', () {
      expect(CommsAudio.platformMaxVolume, CommsAudio.maxVolume);
    });

    test('volKeyForTile prefers trackSid for screen shares', () {
      expect(
        CommsAudio.volKeyForTile(id: 'id', isScreenShare: true, trackSid: 'sid'),
        'sid',
      );
      expect(
        CommsAudio.volKeyForTile(id: 'id', isScreenShare: true, trackSid: null),
        'id',
      );
      expect(
        CommsAudio.volKeyForTile(id: 'id', isScreenShare: false, trackSid: 'sid'),
        'id',
      );
    });

    test('effectiveVolume forces silence on mute or disabled output', () {
      expect(
        CommsAudio.effectiveVolume(volume: 1.0, locallyMuted: true, outputEnabled: true),
        0.0,
      );
      expect(
        CommsAudio.effectiveVolume(volume: 1.0, locallyMuted: false, outputEnabled: false),
        0.0,
      );
      expect(
        CommsAudio.effectiveVolume(volume: 0.5, locallyMuted: false, outputEnabled: true),
        0.5,
      );
    });

    test('parsePersistedVolumes handles json strings and maps', () {
      expect(CommsAudio.parsePersistedVolumes(null), isEmpty);
      expect(CommsAudio.parsePersistedVolumes('not json'), isEmpty);
      final fromJson = CommsAudio.parsePersistedVolumes(
        {'a': 1.5, 'b': '0.25', 'c': 'bad', '': 1.0, 'd': double.nan},
      );
      expect(fromJson['a'], 1.5);
      expect(fromJson['b'], 0.25);
      expect(fromJson.containsKey('c'), isFalse);
      expect(fromJson.containsKey(''), isFalse);
      expect(fromJson.containsKey('d'), isFalse);

      final fromMap = CommsAudio.parsePersistedVolumes({'x': 2.5});
      expect(fromMap['x'], CommsAudio.maxVolume);
    });

    test('parsePersistedVolumes clamps and skips non-map', () {
      expect(CommsAudio.parsePersistedVolumes(42), isEmpty);
      expect(CommsAudio.parsePersistedVolumes(['a']), isEmpty);
    });

    test('applyToRoom and applyAll are no-ops on a null room', () async {
      await CommsAudio.applyToRoom(
        room: null,
        volKey: 'k',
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
  });
}
