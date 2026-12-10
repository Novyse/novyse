import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_web_audio.dart';

void main() {
  group('comms web audio', () {
    test('webAudioElementId prefixes the cid', () {
      expect(webAudioElementId('abc'), 'livekit_audio_abc');
    });

    test('setWebAudioVolume returns false on non-web host', () {
      expect(setWebAudioVolume('abc', 0.5), isFalse);
    });

    test('applyWebAudioVolume does not throw on non-web host', () {
      applyWebAudioVolume('abc', 0.5);
    });
  });
}
