import 'package:flutter/foundation.dart';
import 'package:novyse_audio/novyse_audio.dart';

import 'noise_filter_stub.dart'
    if (dart.library.io) 'noise_filter_method_channel.dart'
    if (dart.library.js_interop) 'noise_filter_web.dart';

/// Client-side noise reduction, between the WebRTC capture and the encoder.
abstract final class NoiseFilter {
  /// Setting key holding the selected [NoiseNode].
  static const modeKey = 'comms.noiseFilter';

  static NoiseNode _applied = NoiseNode.off;

  /// Node actually installed, [NoiseNode.off] when nothing could be applied.
  static NoiseNode get applied => _applied;

  /// Installs [node] for the next capture.
  static Future<bool> apply(NoiseNode node) async {
    if (node == _applied) return node != NoiseNode.off;
    final applied = await applyCaptureProcessor(node);
    _applied = applied ? node : NoiseNode.off;
    debugPrint('[NoiseFilter] requested=$node applied=$_applied');
    return applied;
  }

  /// Reads the persisted setting, which stores the node name.
  static NoiseNode fromSetting(Object? value) => value is String
      ? NoiseNode.values.asNameMap()[value] ?? NoiseNode.off
      : NoiseNode.off;

  /// Value persisted for [node].
  static String settingValue(NoiseNode node) => node.name;
}
