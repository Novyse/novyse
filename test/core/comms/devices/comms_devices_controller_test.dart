import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' show Hardware;
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/settings/settings_controller.dart';

class _Settings extends SettingsController {
  _Settings(this.seed, {this.persistFails = false});

  final Map<String, Object?> seed;
  final bool persistFails;

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(seed);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    if (persistFails) throw StateError('settings unavailable');
    state = <String, Object?>{...state, settingKey: value};
    return true;
  }
}

const _channel = MethodChannel('FlutterWebRTC.Method');

Map<String, Object?> _source(
  String id,
  String label,
  String kind, {
  String? group,
}) => <String, Object?>{
  'deviceId': id,
  'label': label,
  'kind': kind,
  'groupId': group ?? '',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  void mockSources(List<Map<String, Object?>> sources) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'getSources') {
            return <String, Object?>{'sources': sources};
          }
          return null;
        });
  }

  void mockFailure() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          throw PlatformException(code: 'denied', message: 'no permission');
        });
  }

  ProviderContainer seed({Map<String, Object?> settings = const {}}) {
    container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(() => _Settings(settings)),
      ],
    );
    return container;
  }

  CommsDevicesNotifier notifier() =>
      container.read(commsDevicesProvider.notifier);

  tearDown(() {
    container.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('refresh lists the devices and drops the loading flag', () async {
    mockSources([
      _source('mic-1', 'Built-in microphone', 'audioinput'),
      _source('mic-2', '  ', 'audioinput'),
      _source('spk-1', 'Speakers', 'audiooutput'),
      _source('cam-1', 'Front camera', 'videoinput'),
    ]);
    seed();

    await notifier().refresh();

    final state = container.read(commsDevicesProvider);
    expect(state.loading, isFalse);
    expect(
      state.audioInputs.map((d) => d.label),
      ['Built-in microphone', 'Microphone 2'],
    );
    expect(state.audioInputs.first.id, 'mic-1');
    expect(state.audioOutputs.single.label, 'Speakers');
    expect(state.videoInputs.single.label, 'Front camera');
  });

  test('an unnamed device gets a numbered fallback label', () async {
    mockSources([
      _source('mic-1', '', 'audioinput'),
      _source('mic-2', '   ', 'audioinput'),
    ]);
    seed();

    await notifier().refresh();

    final labels = container.read(commsDevicesProvider).audioInputs
        .map((d) => d.label)
        .toList();
    expect(labels, anyOf(contains('Microphone 1'), contains('Microphone 2')));
  });

  test('saved devices that still exist stay selected', () async {
    mockSources([
      _source('mic-1', 'Mic One', 'audioinput'),
      _source('spk-1', 'Speakers', 'audiooutput'),
      _source('cam-1', 'Camera', 'videoinput'),
    ]);
    seed(
      settings: {
        CommsDevicesDefaults.kAudioInputKey: 'mic-1',
        CommsDevicesDefaults.kAudioOutputKey: 'spk-1',
        CommsDevicesDefaults.kVideoInputKey: 'cam-1',
      },
    );

    await notifier().refresh();

    final state = container.read(commsDevicesProvider);
    expect(state.selectedAudioInputId, 'mic-1');
    expect(state.selectedAudioOutputId, 'spk-1');
    expect(state.selectedVideoInputId, 'cam-1');
  });

  test('a saved device that disappeared falls back to default', () async {
    mockSources([_source('mic-1', 'Mic One', 'audioinput')]);
    seed(
      settings: {
        CommsDevicesDefaults.kAudioInputKey: 'gone',
        CommsDevicesDefaults.kAudioOutputKey: 'gone-too',
        CommsDevicesDefaults.kVideoInputKey: 'gone-three',
      },
    );

    await notifier().refresh();

    final state = container.read(commsDevicesProvider);
    expect(state.selectedAudioInputId, CommsDevicesDefaults.kDefaultId);
    expect(state.selectedAudioOutputId, CommsDevicesDefaults.kDefaultId);
    expect(state.selectedVideoInputId, CommsDevicesDefaults.kDefaultId);
  });

  test('a redacted pre-permission device is not offered', () async {
    // Browsers list a single entry with an empty id + label until a capture
    // has been granted: it can never be opened back as a device.
    mockSources([
      _source('', '', 'audioinput'),
      _source('mic-1', 'Mic One', 'audioinput'),
    ]);
    seed(
      settings: {CommsDevicesDefaults.kAudioInputKey: 'mic-1'},
    );

    await notifier().refresh();

    final state = container.read(commsDevicesProvider);
    expect(state.audioInputs.map((d) => d.id), ['mic-1']);
    expect(state.selectedAudioInputId, 'mic-1');
  });

  test('the browser pseudo-device becomes the system default', () async {
    mockSources([
      _source('default', 'Default', 'audioinput', group: 'g1'),
      _source('mic-1', 'Mic One', 'audioinput', group: 'g1'),
    ]);
    seed();

    await notifier().refresh();

    final state = container.read(commsDevicesProvider);
    expect(state.systemDefaultAudioInput.id, 'mic-1');
    expect(state.audioInputs.map((d) => d.id), isNot(contains('default')));
  });

  test('an enumeration failure is reported, not thrown', () async {
    mockFailure();
    seed();

    await notifier().refresh();

    final state = container.read(commsDevicesProvider);
    expect(state.loading, isFalse);
    expect(state.errorMessage, isNotNull);
  });

  test('picking a microphone updates the state and the settings', () async {
    mockSources([_source('mic-1', 'Mic One', 'audioinput')]);
    seed();

    final saved = await notifier().setAudioInput('mic-1');

    expect(saved, isTrue);
    expect(
      container.read(commsDevicesProvider).selectedAudioInputId,
      'mic-1',
    );
    expect(
      container.read(settingsControllerProvider)[
          CommsDevicesDefaults.kAudioInputKey],
      'mic-1',
    );
  });

  test('picking a speaker updates the state and the settings', () async {
    mockSources([_source('spk-1', 'Speakers', 'audiooutput')]);
    seed();

    expect(await notifier().setAudioOutput('spk-1'), isTrue);
    expect(
      container.read(commsDevicesProvider).selectedAudioOutputId,
      'spk-1',
    );
    expect(
      container.read(settingsControllerProvider)[
          CommsDevicesDefaults.kAudioOutputKey],
      'spk-1',
    );
  });

  test('picking a camera updates the state and the settings', () async {
    mockSources([_source('cam-1', 'Camera', 'videoinput')]);
    seed();

    expect(await notifier().setVideoInput('cam-1'), isTrue);
    expect(container.read(commsDevicesProvider).selectedVideoInputId, 'cam-1');
    expect(
      container.read(settingsControllerProvider)[
          CommsDevicesDefaults.kVideoInputKey],
      'cam-1',
    );
  });

  test('a failing settings write is reported as false', () async {
    mockSources([_source('mic-1', 'Mic One', 'audioinput')]);
    container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(
          () => _Settings(const {}, persistFails: true),
        ),
      ],
    );

    expect(await notifier().setAudioInput('mic-1'), isFalse);
    expect(
      container.read(commsDevicesProvider).selectedAudioInputId,
      'mic-1',
    );
  });

  test('an OS device-set change re-enumerates and notifies', () async {
    mockSources([_source('mic-1', 'Mic One', 'audioinput')]);
    seed();
    await notifier().refresh();

    mockSources([
      _source('mic-1', 'Mic One', 'audioinput'),
      _source('mic-2', 'Usb Mic', 'audioinput'),
    ]);

    final events = <void>[];
    final sub = notifier().deviceChanges.listen(events.add);

    Hardware.instance.onDeviceChange.add(const []);

    for (var i = 0; i < 20 && events.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await sub.cancel();

    expect(events, isNotEmpty);
    expect(
      container.read(commsDevicesProvider).audioInputs.map((d) => d.id),
      contains('mic-2'),
    );
  });
}
