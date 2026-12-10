import 'package:flutter/foundation.dart';
import 'package:novyse_audio/novyse_audio.dart';

/// Applies the selected [node] to the captured microphone.
Future<bool> applyCaptureProcessor(NoiseNode node) async {
  final applied = await NovyseAudio.setNode(node);
  if (!applied) {
    debugPrint('[AudioFilter] node $node unavailable, filter off');
  }
  return applied;
}

/// Applies the extra stages (high-pass, gate, expander, keystroke).
Future<bool> applyCaptureFilters(AudioFilters filters) async {
  final applied = await NovyseAudio.setFilters(filters);
  if (!applied) {
    debugPrint('[AudioFilter] filters unavailable, stages off');
  }
  return applied;
}
