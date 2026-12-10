import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';

void main() {
  group('CommsDevicesState', () {
    test('devicesFor and selectedIdFor', () {
      const state = CommsDevicesState(
        audioInputs: [
          CommsDevice(
            id: 'm1',
            label: 'Mic',
            kind: CommsDeviceKind.audioInput,
          ),
        ],
        selectedAudioInputId: 'm1',
      );
      expect(state.devicesFor(CommsDeviceKind.audioInput), hasLength(1));
      expect(state.selectedIdFor(CommsDeviceKind.audioInput), 'm1');
    });

    test('displayLabelFor falls back to Default for missing selection', () {
      const state = CommsDevicesState();
      expect(
        state.displayLabelFor(CommsDeviceKind.audioInput),
        'Default',
      );
    });

    test('displayLabelFor resolves a known device label', () {
      const state = CommsDevicesState(
        audioInputs: [
          CommsDevice(
            id: 'm1',
            label: 'Mic',
            kind: CommsDeviceKind.audioInput,
          ),
        ],
        selectedAudioInputId: 'm1',
      );
      expect(state.displayLabelFor(CommsDeviceKind.audioInput), 'Mic');
    });

    test('copyWith updates fields', () {
      const state = CommsDevicesState();
      final next = state.copyWith(loading: false, errorMessage: () => 'err');
      expect(next.loading, isFalse);
      expect(next.errorMessage, 'err');
    });
  });
}
