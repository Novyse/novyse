import 'package:novyse_audio/novyse_audio.dart';

/// Applies the selected [node] to the captured microphone on the web.
Future<bool> applyCaptureProcessor(NoiseNode node) => NovyseAudio.setNode(node);

/// Applies the extra stages on the web: the worklet feeds the same crate.
Future<bool> applyCaptureFilters(AudioFilters filters) =>
    NovyseAudio.setFilters(filters);
