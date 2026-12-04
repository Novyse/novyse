import 'package:novyse_audio/novyse_audio.dart';

/// Web fallback: the capture post-processing hook is a native plugin call, so
/// the web build installs nothing here. The browser path uses an AudioWorklet
/// instead, which is a separate file in the same pipeline.
Future<bool> applyCaptureProcessor(NoiseNode node) async => false;
