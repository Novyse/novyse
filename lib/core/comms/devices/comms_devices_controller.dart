import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/comms/devices/os_default_audio.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/settings/settings_controller.dart';

/// Single source of truth for OS devices + persisted selection.
///
/// - Enumerates via `Hardware.instance` (same list on desktop/mobile/web,
///   each platform simply exposes what it can).
/// - Persists selection in existing settings keys
///   (`comms.inputDevice`, `comms.outputDevice`, `comms.webcam`).
/// - Live apply is done by `CommsNotifier`;
///   this notifier only enumerates + persists.
class CommsDevicesNotifier extends Notifier<CommsDevicesState> {
  StreamSubscription<List<MediaDevice>>? _deviceSub;
  final _deviceChanges = StreamController<void>.broadcast();
  bool _refreshing = false;

  /// Fires after every OS device-set change has been re-enumerated.
  ///
  /// Live playout routing listens here: the device set changing under a running
  /// call is the only chance the app gets to re-apply the output route before
  /// the room is left and rejoined.
  Stream<void> get deviceChanges => _deviceChanges.stream;

  @override
  CommsDevicesState build() {
    final settings = ref.watch(settingsControllerProvider);
    final selectedAudioInput = _savedId(
      settings[CommsDevicesDefaults.kAudioInputKey],
    );
    final selectedAudioOutput = _savedId(
      settings[CommsDevicesDefaults.kAudioOutputKey],
    );
    final selectedVideoInput = _savedId(
      settings[CommsDevicesDefaults.kVideoInputKey],
    );

    state = CommsDevicesState(
      selectedAudioInputId: selectedAudioInput,
      selectedAudioOutputId: selectedAudioOutput,
      selectedVideoInputId: selectedVideoInput,
      loading: true,
    );

    _deviceSub?.cancel();
    try {
      _deviceSub = Hardware.instance.onDeviceChange.stream.listen((_) async {
        AppLog.debug(LogEvents.commsDevices, message: 'os device change event');
        // Emit after re-enumerating, so listeners see the new device set: the
        // event on its own says nothing about what is available now.
        await refresh();
        if (!_deviceChanges.isClosed) _deviceChanges.add(null);
      });
    } catch (_) {}

    ref.onDispose(() {
      unawaited(_deviceSub?.cancel());
      _deviceSub = null;
    });

    Future.microtask(() => refresh());
    return state;
  }

  static String _savedId(Object? raw) {
    if (raw is String && raw.isNotEmpty) return raw;
    return CommsDevicesDefaults.kDefaultId;
  }

  /// Re-enumerate OS devices. Falls back to `Default` when saved id vanished.
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final inputs = await Hardware.instance.audioInputs();
      final outputs = await Hardware.instance.audioOutputs();
      final videos = await Hardware.instance.videoInputs();
      final osDefaults = await readOsDefaultAudioNames();

      final audioInputs = CommsDevicesDefaults.collapseSystemDefault(
        _toDevices(inputs, CommsDeviceKind.audioInput, 'Microphone'),
        osDefaultId: osDefaults.inputId,
        osDefaultLabel: osDefaults.input,
      );
      final audioOutputs = CommsDevicesDefaults.collapseSystemDefault(
        _toDevices(outputs, CommsDeviceKind.audioOutput, 'Speaker'),
        osDefaultId: osDefaults.outputId,
        osDefaultLabel: osDefaults.output,
      );

      state = state.copyWith(
        audioInputs: audioInputs.devices,
        audioOutputs: audioOutputs.devices,
        systemDefaultAudioInput: audioInputs.systemDefault,
        systemDefaultAudioOutput: audioOutputs.systemDefault,
        videoInputs: _toDevices(videos, CommsDeviceKind.videoInput, 'Camera'),
        loading: false,
        errorMessage: () => null,
      );

      _clampSelectionToAvailable();
      AppLog.debug(
        LogEvents.commsDevices,
        message: 'devices enumerated',
        data: <String, Object?>{
          'inputs': audioInputs.devices.length,
          'outputs': audioOutputs.devices.length,
          'defaultInput': osDefaults.inputId,
          'defaultOutput': osDefaults.outputId,
          'selectedInput': state.selectedAudioInputId,
          'selectedOutput': state.selectedAudioOutputId,
        },
      );
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'enumerate failed', err: e);
      state = state.copyWith(loading: false, errorMessage: () => e.toString());
    } finally {
      _refreshing = false;
    }
  }

  Future<bool> setAudioInput(String id) => _persist(
    key: CommsDevicesDefaults.kAudioInputKey,
    id: id,
    apply: (s) => s.copyWith(selectedAudioInputId: id),
  );

  Future<bool> setAudioOutput(String id) => _persist(
    key: CommsDevicesDefaults.kAudioOutputKey,
    id: id,
    apply: (s) => s.copyWith(selectedAudioOutputId: id),
  );

  Future<bool> setVideoInput(String id) => _persist(
    key: CommsDevicesDefaults.kVideoInputKey,
    id: id,
    apply: (s) => s.copyWith(selectedVideoInputId: id),
  );

  Future<bool> _persist({
    required String key,
    required String id,
    required CommsDevicesState Function(CommsDevicesState) apply,
  }) async {
    state = apply(state);
    try {
      return await ref.read(settingsControllerProvider.notifier).set(key, id);
    } catch (e) {
      AppLog.warn(LogEvents.settingsSync, message: 'persist device failed', data: <String, Object?>{'settingKey': key}, err: e);
      return false;
    }
  }

  void _clampSelectionToAvailable() {
    String clamp(String id, List<CommsDevice> list) {
      if (id == CommsDevicesDefaults.kDefaultId) return id;
      if (list.any((d) => d.id == id)) return id;
      return CommsDevicesDefaults.kDefaultId;
    }

    final input = clamp(state.selectedAudioInputId, state.audioInputs);
    final output = clamp(state.selectedAudioOutputId, state.audioOutputs);
    final video = clamp(state.selectedVideoInputId, state.videoInputs);
    if (input != state.selectedAudioInputId) {
      AppLog.info(
        LogEvents.commsDevices,
        message: 'input device unavailable, using default',
        data: <String, Object?>{'was': state.selectedAudioInputId},
      );
    }
    if (output != state.selectedAudioOutputId) {
      AppLog.info(
        LogEvents.commsDevices,
        message: 'output device unavailable, using default',
        data: <String, Object?>{'was': state.selectedAudioOutputId},
      );
    }
    if (video != state.selectedVideoInputId) {
      AppLog.debug(
        LogEvents.commsDevices,
        message: 'video device unavailable, using default',
        data: <String, Object?>{'was': state.selectedVideoInputId},
      );
    }
    state = state.copyWith(
      selectedAudioInputId: input,
      selectedAudioOutputId: output,
      selectedVideoInputId: video,
    );
  }

  static List<CommsDevice> _toDevices(
    List<MediaDevice> raw,
    CommsDeviceKind kind,
    String fallback,
  ) => [
    for (var i = 0; i < raw.length; i++)
      if (raw[i].deviceId.trim().isNotEmpty)
        CommsDevice(
          id: raw[i].deviceId,
          label: raw[i].label.trim().isNotEmpty
              ? raw[i].label.trim()
              : '$fallback ${i + 1}',
          kind: kind,
          groupId: raw[i].groupId,
        ),
  ];
}

final commsDevicesProvider =
    NotifierProvider<CommsDevicesNotifier, CommsDevicesState>(
      CommsDevicesNotifier.new,
    );
