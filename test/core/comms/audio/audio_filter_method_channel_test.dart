import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/audio/audio_filter_method_channel.dart';
import 'package:novyse_audio/novyse_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // In the test VM the native audio library is absent, so both wrappers
  // must report "not applied" instead of throwing.
  test('applyCaptureProcessor reports unavailable native engine', () async {
    expect(await applyCaptureProcessor(NoiseNode.off), isFalse);
  });

  test('applyCaptureFilters reports unavailable native engine', () async {
    const filters = AudioFilters(highPassHz: 80, noiseGate: true);
    expect(await applyCaptureFilters(filters), isFalse);
  });
}
