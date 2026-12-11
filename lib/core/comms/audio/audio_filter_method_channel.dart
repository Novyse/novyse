import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse_audio/novyse_audio.dart';

/// Applies the selected [node] to the captured microphone.
Future<bool> applyCaptureProcessor(NoiseNode node) async {
  final applied = await NovyseAudio.setNode(node);
  if (!applied) {
    AppLog.warn(LogEvents.settingsSync, message: 'audio filter node unavailable', data: <String, Object?>{'state': 'off'});
  }
  return applied;
}

/// Applies the extra stages (high-pass, gate, expander, keystroke).
Future<bool> applyCaptureFilters(AudioFilters filters) async {
  final applied = await NovyseAudio.setFilters(filters);
  if (!applied) {
    AppLog.warn(LogEvents.settingsSync, message: 'audio filters unavailable', data: <String, Object?>{'state': 'off'});
  }
  return applied;
}
