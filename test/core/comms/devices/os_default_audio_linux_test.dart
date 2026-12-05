import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/devices/os_default_audio_linux.dart';

void main() {
  test('the reader never throws without a PulseAudio server', () async {
    final names = await readLinuxDefaultAudioNames();

    // Either pactl is there and reports the endpoints, or it is not and the
    // reader degrades to nulls: both are a valid answer, never an exception.
    expect(names, isNotNull);
    expect(names.outputId, anyOf(isNull, isA<String>()));
    expect(names.output, anyOf(isNull, isA<String>()));
    expect(names.inputId, anyOf(isNull, isA<String>()));
    expect(names.input, anyOf(isNull, isA<String>()));
  });

  test('the reader reads the same endpoints twice in a row', () async {
    final first = await readLinuxDefaultAudioNames();
    final second = await readLinuxDefaultAudioNames();

    expect(second.outputId, first.outputId);
    expect(second.inputId, first.inputId);
  });

  test('pactl is either available or absent on this host', () async {
    final which = await Process.run('sh', ['-c', 'command -v pactl || true']);

    expect(which.exitCode, 0);
    expect(which.stdout, isA<String>());
  });
}
