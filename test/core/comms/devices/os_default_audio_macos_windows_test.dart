import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/os_default_audio_macos.dart';
import 'package:novyse/core/comms/devices/os_default_audio_windows.dart';

/// Both readers open a platform framework or DLL: on their own OS they answer
/// with names, everywhere else they fail to load and must surface that as an
/// error rather than crash the app loop.
void main() {
  test('the macOS reader answers on macOS and rejects elsewhere', () async {
    if (Platform.isMacOS) {
      final names = await readMacOsDefaultAudioNames();
      expect(names, isNotNull);
      expect(names.inputId, anyOf(isNull, isA<String>()));
    } else {
      await expectLater(
        readMacOsDefaultAudioNames(),
        throwsA(isA<ArgumentError>()),
      );
    }
  });

  test('the Windows reader answers on Windows and rejects elsewhere', () async {
    if (Platform.isWindows) {
      final names = await readWindowsDefaultAudioNames();
      expect(names, isNotNull);
      expect(names.outputId, anyOf(isNull, isA<String>()));
    } else {
      await expectLater(
        readWindowsDefaultAudioNames(),
        throwsA(isA<ArgumentError>()),
      );
    }
  });
}
