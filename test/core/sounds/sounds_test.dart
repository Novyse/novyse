import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/sounds/sounds.dart';

void main() {
  // Map keys, unknown keys and two enum paths live in `sound_player_test.dart`.
  // This file keeps only what that test does not cover.
  test('resolveSoundPath falls back to the enum name', () {
    expect(resolveSoundPath('commsJoin'), 'assets/audio/comms/join.wav');
    expect(resolveSoundPath('commsActivityStop'), endsWith('stop.wav'));
  });

  test('resolveSoundPath trims whitespace before the lookup', () {
    expect(resolveSoundPath('  comms.join  '), 'assets/audio/comms/join.wav');
  });

  test('resolveSoundPath resolves the activity aliases', () {
    expect(
      resolveSoundPath('comms.activity.start'),
      'assets/audio/comms/screen_share/start.wav',
    );
    expect(
      resolveSoundPath('comms.activity.stop'),
      'assets/audio/comms/screen_share/stop.wav',
    );
  });

  test('resolveSoundPath returns null for partial keys', () {
    expect(resolveSoundPath('comms'), isNull);
    expect(resolveSoundPath(''), isNull);
    expect(resolveSoundPath('comms.join.extra'), isNull);
  });

  test('every AppSound strips the assets prefix for the player', () {
    for (final sound in AppSound.values) {
      expect(sound.assetPath, startsWith('assets/'), reason: sound.name);
      expect(
        sound.audioPlayerSourcePath,
        sound.assetPath.substring('assets/'.length),
        reason: sound.name,
      );
      expect(resolveSoundPath(sound.key), sound.assetPath, reason: sound.name);
    }
  });
}
