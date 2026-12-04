import 'package:flutter/foundation.dart';
import 'package:novyse_audio/novyse_audio.dart';

/// Applies the selected [node] to the captured microphone.
Future<bool> applyCaptureProcessor(NoiseNode node) async {
  final applied = await NovyseAudio.setNode(node);
  if (!applied) {
    debugPrint('[NoiseFilter] node $node unavailable, filter off');
  }
  return applied;
}
