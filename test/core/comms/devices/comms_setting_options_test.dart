import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/comms/devices/comms_setting_options.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Comms extends CommsNotifier {
  final calls = <String>[];

  @override
  CommsState build() => const CommsState();

  @override
  Future<void> setAudioInputDevice(String deviceId) async {
    calls.add('input:$deviceId');
    await super.setAudioInputDevice(deviceId);
  }

  @override
  Future<void> setAudioOutputDevice(String deviceId) async {
    calls.add('output:$deviceId');
    await super.setAudioOutputDevice(deviceId);
  }

  @override
  Future<void> setVideoInputDevice(String deviceId) async {
    calls.add('video:$deviceId');
    await super.setVideoInputDevice(deviceId);
  }
}

class _Devices extends CommsDevicesNotifier {
  _Devices(this.seed);

  final CommsDevicesState seed;
  final calls = <String>[];

  @override
  CommsDevicesState build() => seed;

  @override
  Future<void> refresh() async {}

  @override
  Future<bool> setAudioInput(String deviceId) async {
    calls.add('input:$deviceId');
    return true;
  }

  @override
  Future<bool> setAudioOutput(String deviceId) async {
    calls.add('output:$deviceId');
    return true;
  }

  @override
  Future<bool> setVideoInput(String deviceId) async {
    calls.add('video:$deviceId');
    return true;
  }
}

class _Ref implements WidgetRef {
  _Ref(this.container);

  final ProviderContainer container;

  @override
  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

const _mic = CommsDevice(
  id: 'mic-1',
  label: 'USB Mic',
  kind: CommsDeviceKind.audioInput,
);
const _speaker = CommsDevice(
  id: 'spk-1',
  label: 'USB Speaker',
  kind: CommsDeviceKind.audioOutput,
);
const _camera = CommsDevice(
  id: 'cam-1',
  label: 'USB Camera',
  kind: CommsDeviceKind.videoInput,
);

late ProviderContainer _container;
late _Comms _comms;
late _Devices _devices;
late _Ref _ref;

void _setUpContainer() {
  const state = CommsDevicesState(
    audioInputs: [_mic],
    audioOutputs: [_speaker],
    videoInputs: [_camera],
    systemDefaultAudioInput: SystemDefaultDevice(label: 'Built-in Mic'),
    systemDefaultAudioOutput: SystemDefaultDevice(label: 'Built-in Speaker'),
    loading: false,
  );
  _container = ProviderContainer(
    overrides: [
      commsProvider.overrideWith(_Comms.new),
      commsDevicesProvider.overrideWith(() => _Devices(state)),
    ],
  );
  _comms = _container.read(commsProvider.notifier) as _Comms;
  _devices = _container.read(commsDevicesProvider.notifier) as _Devices;
  _ref = _Ref(_container);
}

final l10n = lookupAppL10n(const Locale('en'));

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppDatabase.instance.initialize(inMemory: true);
    _setUpContainer();
  });

  tearDown(() async {
    _container.dispose();
    await AppDatabase.instance.close();
  });

  test('loads the microphone options with the system default first', () async {
    final options = await loadMicOptions(_ref);

    expect(options.first.value, CommsDevicesDefaults.kDefaultId);
    expect(options.first.label(l10n), contains('Built-in Mic'));
    expect(options.map((o) => o.value), contains('mic-1'));
  });

  test('loads the speaker options', () async {
    final options = await loadSpeakerOptions(_ref);

    expect(options.first.label(l10n), contains('Built-in Speaker'));
    expect(options.map((o) => o.value), contains('spk-1'));
  });

  test('loads the camera options without a system label', () async {
    final options = await loadCameraOptions(_ref);

    expect(options.first.value, CommsDevicesDefaults.kDefaultId);
    expect(options.map((o) => o.value), contains('cam-1'));
  });

  test('saving a microphone persists it', () async {
    await saveMicOption(_ref, 'mic-1');

    expect(_devices.calls, ['input:mic-1']);
    expect(_comms.calls, ['input:mic-1']);
  });

  test('saving a speaker persists it', () async {
    await saveSpeakerOption(_ref, 'spk-1');

    expect(_devices.calls, ['output:spk-1']);
    expect(_comms.calls, ['output:spk-1']);
  });

  test('saving a camera persists it', () async {
    await saveCameraOption(_ref, 'cam-1');

    expect(_devices.calls, ['video:cam-1']);
    expect(_comms.calls, ['video:cam-1']);
  });

  test('saving the quality also stores a matching bitrate', () async {
    await saveVideoQualityOption(_ref, '720p');
    final settings = _container.read(settingsControllerProvider);

    expect(settings[CommsMediaConstraints.videoQualityKey], '720p');
    expect(settings[CommsMediaConstraints.videoBitrateKey], isNotNull);
  });

  test('saving the fps also stores a matching bitrate', () async {
    await saveVideoFpsOption(_ref, '30');
    final settings = _container.read(settingsControllerProvider);

    expect(settings[CommsMediaConstraints.videoFramerateKey], '30');
    expect(settings[CommsMediaConstraints.videoBitrateKey], isNotNull);
  });

  test('saving the bitrate parses an integer', () async {
    await saveVideoBitrateOption(_ref, '2500');

    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.videoBitrateKey],
      2500,
    );
  });

  test('saving an invalid bitrate keeps the raw value', () async {
    await saveVideoBitrateOption(_ref, 'auto');

    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.videoBitrateKey],
      'auto',
    );
  });

  test('saving the share mode persists it', () async {
    await saveShareModeOption(_ref, 'custom');

    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.shareModeKey],
      'custom',
    );
  });

  test('saving the custom share quality stores its bitrate', () async {
    await saveShareCustomQualityOption(_ref, '1080p');

    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.shareCustomQualityKey],
      '1080p',
    );
    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.shareCustomBitrateKey],
      isNotNull,
    );
  });

  test('saving the custom share fps stores its bitrate', () async {
    await saveShareCustomFpsOption(_ref, '60');

    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.shareCustomFpsKey],
      '60',
    );
  });

  test('saving the custom share bitrate parses an integer', () async {
    await saveShareCustomBitrateOption(_ref, '4000');

    expect(
      _container.read(settingsControllerProvider)[
          CommsMediaConstraints.shareCustomBitrateKey],
      4000,
    );
  });
}
