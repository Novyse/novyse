import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse_audio/novyse_audio.dart';

import 'audio_filter_stub.dart'
    if (dart.library.io) 'audio_filter_method_channel.dart'
    if (dart.library.js_interop) 'audio_filter_web.dart';

/// Client-side noise reduction and voice shaping, between the WebRTC capture
/// and the encoder.
///
/// Every stage is independent and every parameter has a setting: the defaults
/// here are only what the UI shows before the user touches anything, the crate
/// clamps whatever it receives.
abstract final class AudioFilter {
  /// Setting key holding the selected [NoiseNode].
  static const modeKey = 'comms.noiseFilter';

  /// High-pass against rumble and handling noise.
  static const highPassKey = 'comms.highPassFilter';
  static const highPassFrequencyKey = 'comms.highPassFrequency';
  static const highPassQKey = 'comms.highPassQ';

  /// Noise gate: on/off and its four numbers.
  static const gateKey = 'comms.noiseGate';
  static const gateThresholdKey = 'comms.noiseGateDb';
  static const gateRangeKey = 'comms.noiseGateRange';
  static const gateAttackKey = 'comms.noiseGateAttack';
  static const gateHoldKey = 'comms.noiseGateHold';
  static const gateReleaseKey = 'comms.noiseGateRelease';

  /// Downward expander: on/off and its numbers.
  static const expanderKey = 'comms.expander';
  static const expanderAmountKey = 'comms.expanderAmount';
  static const expanderThresholdKey = 'comms.expanderThreshold';
  static const expanderRangeKey = 'comms.expanderRange';
  static const expanderAttackKey = 'comms.expanderAttack';
  static const expanderHoldKey = 'comms.expanderHold';
  static const expanderReleaseKey = 'comms.expanderRelease';

  /// Keyboard click attenuator.
  static const keystrokeKey = 'comms.keystrokeAttenuation';
  static const keystrokeDepthKey = 'comms.keystrokeDepth';
  static const keystrokeHoldKey = 'comms.keystrokeHold';
  static const keystrokeSensitivityKey = 'comms.keystrokeSensitivity';

  /// Loudness stage.
  static const gainKey = 'comms.audioGain';
  static const gainTargetKey = 'comms.audioGainTarget';
  static const gainMaxKey = 'comms.audioGainMax';

  /// High-pass cutoff, under the voice and over desk/room rumble.
  static const highPassDefaultHz = 90.0;
  static const highPassMinHz = 20.0;
  static const highPassMaxHz = 300.0;

  /// Butterworth: flat, no peak at the cutoff.
  static const highPassDefaultQ = 0.707;

  /// Default gate threshold, -42 dBFS: under a quiet voice, over room noise.
  static const gateDefaultDb = -42.0;
  static const gateDefaultRangeDb = 80.0;
  static const gateDefaultAttackMs = 2.0;
  static const gateDefaultHoldMs = 40.0;
  static const gateDefaultReleaseMs = 120.0;

  /// Default expander amount, the middle of the 0..100 scale.
  static const expanderDefaultAmount = 50.0;

  /// Expander threshold, -50 dBFS: it shapes what RNNoise left under speech.
  static const expanderThresholdDb = -50.0;
  static const expanderDefaultRangeDb = 24.0;
  static const expanderDefaultAttackMs = 20.0;
  static const expanderDefaultHoldMs = 0.0;
  static const expanderDefaultReleaseMs = 200.0;

  static const keystrokeDefaultDepthDb = 12.0;
  static const keystrokeDefaultHoldMs = 40.0;

  /// Percent of the 0..100 scale: higher catches more clicks.
  static const keystrokeDefaultSensitivity = 60.0;

  static const gainDefaultTargetDb = -18.0;
  static const gainDefaultMaxDb = 12.0;

  /// Keys the filter chain depends on: a change to any of them is a new
  /// selection to push into the capture.
  static const filterKeys = <String>[
    highPassKey,
    highPassFrequencyKey,
    highPassQKey,
    gateKey,
    gateThresholdKey,
    gateRangeKey,
    gateAttackKey,
    gateHoldKey,
    gateReleaseKey,
    expanderKey,
    expanderAmountKey,
    expanderThresholdKey,
    expanderRangeKey,
    expanderAttackKey,
    expanderHoldKey,
    expanderReleaseKey,
    keystrokeKey,
    keystrokeDepthKey,
    keystrokeHoldKey,
    keystrokeSensitivityKey,
    gainKey,
    gainTargetKey,
    gainMaxKey,
  ];

  static NoiseNode _applied = NoiseNode.off;

  /// Node actually installed, [NoiseNode.off] when nothing could be applied.
  static NoiseNode get applied => _applied;

  /// Installs [node] for the next capture.
  static Future<bool> apply(NoiseNode node) async {
    if (node == _applied) return node != NoiseNode.off;
    final applied = await applyCaptureProcessor(node);
    _applied = applied ? node : NoiseNode.off;
    AppLog.debug(LogEvents.settingsSync, message: 'audio filter requested', data: <String, Object?>{'state': applied ? 'on' : 'off'});
    return applied;
  }

  /// Reads the persisted setting, which stores the node name.
  static NoiseNode fromSetting(Object? value) => value is String
      ? NoiseNode.values.asNameMap()[value] ?? NoiseNode.off
      : NoiseNode.off;

  /// Value persisted for [node].
  static String settingValue(NoiseNode node) => node.name;

  /// Whether the persisted filters differ between two settings snapshots.
  static bool filtersChanged(
    Map<String, Object?>? previous,
    Map<String, Object?> next,
  ) {
    if (previous == null) return true;
    for (final key in filterKeys) {
      if (previous[key] != next[key]) return true;
    }
    return false;
  }

  /// The keys that changed between two settings snapshots, for the log: the
  /// node first, then every stage in the order the chain runs them.
  static List<String> changedKeys(
    Map<String, Object?>? previous,
    Map<String, Object?> next,
  ) {
    if (previous == null) return const ['init'];
    return <String>[
      if (previous[modeKey] != next[modeKey]) modeKey,
      for (final key in filterKeys)
        if (previous[key] != next[key]) key,
    ];
  }

  /// One line describing the selection, for the log: every stage and its
  /// numbers, so a stage that is still running cannot hide.
  static String describe(AudioFilters filters) {
    String db(double value) => value.toStringAsFixed(0);
    final highPass = filters.highPassHz > 0
        ? 'on(${filters.highPassHz.toStringAsFixed(0)}Hz Q${filters.highPassQ.toStringAsFixed(2)})'
        : 'off';
    final gate = !filters.noiseGate
        ? 'off'
        : 'on(${db(filters.gateThresholdDb)}dBFS range ${db(filters.gateRangeDb)} '
              'attack ${db(filters.gateAttackMs)}ms hold ${db(filters.gateHoldMs)}ms '
              'release ${db(filters.gateReleaseMs)}ms)';
    final expander = !filters.expander
        ? 'off'
        : 'on(${db(filters.expanderThresholdDb)}dBFS '
              'ratio ${filters.expanderRatio.toStringAsFixed(1)} '
              'range ${db(filters.expanderRangeDb)}dB '
              'attack ${db(filters.expanderAttackMs)}ms '
              'hold ${db(filters.expanderHoldMs)}ms '
              'release ${db(filters.expanderReleaseMs)}ms)';
    final keystroke = !filters.keystrokeAttenuation
        ? 'off'
        : 'on(depth ${db(filters.keystrokeDepthDb)}dB '
              'hold ${db(filters.keystrokeHoldMs)}ms '
              'sensitivity ${(filters.keystrokeSensitivity * 100).toStringAsFixed(0)}%)';
    final gain = !filters.gain
        ? 'off'
        : 'on(${db(filters.gainTargetDb)}dBFS max ${db(filters.gainMaxDb)}dB)';
    return 'highpass=$highPass gate=$gate expander=$expander '
        'keystroke=$keystroke gain=$gain';
  }

  /// The filter selection the persisted settings describe.
  ///
  /// The crate clamps every value again, so a stale entry lands on a sane
  /// stage instead of silencing the microphone.
  static AudioFilters filtersFrom(Map<String, Object?> settings) {
    double pick(String key, double fallback, double min, double max) =>
        (_number(settings[key]) ?? fallback).clamp(min, max).toDouble();

    final amount = pick(expanderAmountKey, expanderDefaultAmount, 0, 100);
    final sensitivity = pick(
      keystrokeSensitivityKey,
      keystrokeDefaultSensitivity,
      0,
      100,
    );
    return AudioFilters(
      highPassHz: settings[highPassKey] == true
          ? pick(
              highPassFrequencyKey,
              highPassDefaultHz,
              highPassMinHz,
              highPassMaxHz,
            )
          : 0,
      highPassQ: pick(highPassQKey, highPassDefaultQ, 0.3, 3.0),
      noiseGate: settings[gateKey] == true,
      gateThresholdDb: pick(gateThresholdKey, gateDefaultDb, -90, 0),
      gateRangeDb: pick(gateRangeKey, gateDefaultRangeDb, 6, 90),
      gateAttackMs: pick(gateAttackKey, gateDefaultAttackMs, 0.1, 50),
      gateHoldMs: pick(gateHoldKey, gateDefaultHoldMs, 0, 300),
      gateReleaseMs: pick(gateReleaseKey, gateDefaultReleaseMs, 5, 1000),
      expander: settings[expanderKey] == true,
      expanderThresholdDb: pick(
        expanderThresholdKey,
        expanderThresholdDb,
        -90,
        0,
      ),
      expanderRatio: (1.5 + amount / 100.0 * 2.5).toDouble(),
      expanderRangeDb: pick(expanderRangeKey, expanderDefaultRangeDb, 0, 90),
      expanderAttackMs: pick(
        expanderAttackKey,
        expanderDefaultAttackMs,
        0.1,
        200,
      ),
      expanderHoldMs: pick(expanderHoldKey, expanderDefaultHoldMs, 0, 500),
      expanderReleaseMs: pick(
        expanderReleaseKey,
        expanderDefaultReleaseMs,
        5,
        2000,
      ),
      keystrokeAttenuation: settings[keystrokeKey] == true,
      keystrokeDepthDb: pick(keystrokeDepthKey, keystrokeDefaultDepthDb, 0, 36),
      keystrokeHoldMs: pick(keystrokeHoldKey, keystrokeDefaultHoldMs, 0, 300),
      keystrokeSensitivity: sensitivity / 100.0,
      gain: settings[gainKey] != false,
      gainTargetDb: pick(gainTargetKey, gainDefaultTargetDb, -40, -6),
      gainMaxDb: pick(gainMaxKey, gainDefaultMaxDb, 0, 24),
    );
  }

  /// Applies the persisted node and filters, for a call that is starting or a
  /// setting that changed while it runs.
  static Future<bool> applyAll(Map<String, Object?> settings) async {
    final filters = filtersFrom(settings);
    final applied = await apply(fromSetting(settings[modeKey]));
    AppLog.debug(LogEvents.settingsSync, message: 'audio filters applied');
    await applyCaptureFilters(filters);
    return applied;
  }

  static double? _number(Object? value) => switch (value) {
    final num value => value.toDouble(),
    final String value => double.tryParse(value),
    _ => null,
  };
}
