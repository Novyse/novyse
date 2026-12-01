import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';

CommsDevice _mic(String id, String label) =>
    CommsDevice(id: id, label: label, kind: CommsDeviceKind.audioInput);
CommsDevice _speaker(String id, String label) =>
    CommsDevice(id: id, label: label, kind: CommsDeviceKind.audioOutput);
CommsDevice _camera(String id, String label) =>
    CommsDevice(id: id, label: label, kind: CommsDeviceKind.videoInput);

void main() {
  group('defaults', () {
    test('starts loading, with the default selection everywhere', () {
      const state = CommsDevicesState();

      expect(state.audioInputs, isEmpty);
      expect(state.audioOutputs, isEmpty);
      expect(state.videoInputs, isEmpty);
      expect(state.selectedAudioInputId, CommsDevicesDefaults.kDefaultId);
      expect(state.selectedAudioOutputId, CommsDevicesDefaults.kDefaultId);
      expect(state.selectedVideoInputId, CommsDevicesDefaults.kDefaultId);
      expect(state.loading, isTrue);
      expect(state.permissionRequested, isFalse);
      expect(state.errorMessage, isNull);
    });
  });

  group('device accessors', () {
    final state = CommsDevicesState(
      audioInputs: [_mic('mic-1', 'Headset')],
      audioOutputs: [_speaker('spk-1', 'Speakers')],
      videoInputs: [_camera('cam-1', 'Webcam')],
      loading: false,
    );

    test('devicesFor returns the list of the requested kind', () {
      expect(state.devicesFor(CommsDeviceKind.audioInput).single.id, 'mic-1');
      expect(state.devicesFor(CommsDeviceKind.audioOutput).single.id, 'spk-1');
      expect(state.devicesFor(CommsDeviceKind.videoInput).single.id, 'cam-1');
    });

    test('selectedIdFor returns the persisted selection', () {
      expect(
        state.selectedIdFor(CommsDeviceKind.audioInput),
        CommsDevicesDefaults.kDefaultId,
      );
    });

    test('displayLabelFor resolves the selected concrete device', () {
      final selected = state.copyWith(
        selectedAudioInputId: 'mic-1',
        selectedAudioOutputId: 'spk-1',
        selectedVideoInputId: 'cam-1',
      );

      expect(
        selected.displayLabelFor(CommsDeviceKind.audioInput),
        'Headset',
      );
      expect(
        selected.displayLabelFor(CommsDeviceKind.audioOutput),
        'Speakers',
      );
      expect(selected.displayLabelFor(CommsDeviceKind.videoInput), 'Webcam');
    });

    test('displayLabelFor falls back to Default for an unknown id', () {
      final selected = state.copyWith(selectedAudioInputId: 'gone');

      expect(selected.displayLabelFor(CommsDeviceKind.audioInput), 'Default');
    });

    test('displayLabelFor names the system default when known', () {
      const withDefault = CommsDevicesState(
        systemDefaultAudioInput: SystemDefaultDevice(
          id: 'mic-9',
          label: 'Headset',
        ),
        systemDefaultAudioOutput: SystemDefaultDevice(
          id: 'spk-9',
          label: 'Speakers',
        ),
      );

      expect(
        withDefault.displayLabelFor(CommsDeviceKind.audioInput),
        'Default: Headset',
      );
      expect(
        withDefault.displayLabelFor(CommsDeviceKind.audioOutput),
        'Default: Speakers',
      );
      expect(
        withDefault.displayLabelFor(CommsDeviceKind.videoInput),
        'Default',
      );
    });
  });

  group('copyWith', () {
    test('replaces only the supplied fields', () {
      const base = CommsDevicesState(errorMessage: 'old');
      final copy = base.copyWith(
        loading: false,
        permissionRequested: true,
        audioInputs: [_mic('mic-1', 'Headset')],
      );

      expect(copy.loading, isFalse);
      expect(copy.permissionRequested, isTrue);
      expect(copy.audioInputs.single.id, 'mic-1');
      expect(copy.audioOutputs, isEmpty);
      expect(copy.errorMessage, 'old');
    });

    test('clears the error through the function form', () {
      const base = CommsDevicesState(errorMessage: 'boom');

      expect(base.copyWith(errorMessage: () => null).errorMessage, isNull);
      expect(base.copyWith(errorMessage: () => 'new').errorMessage, 'new');
    });

    test('replaces the selections independently', () {
      const base = CommsDevicesState();
      final copy = base.copyWith(
        selectedAudioInputId: 'mic-1',
        selectedVideoInputId: 'cam-1',
      );

      expect(copy.selectedAudioInputId, 'mic-1');
      expect(copy.selectedVideoInputId, 'cam-1');
      expect(
        copy.selectedAudioOutputId,
        CommsDevicesDefaults.kDefaultId,
      );
    });
  });
}
