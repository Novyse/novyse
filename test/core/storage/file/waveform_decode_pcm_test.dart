import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/storage/file/waveform_decoder_native.dart';

void main() {
  group('decodePcm entry point', () {
    test('returns null without a path and without bytes', () async {
      expect(await decodePcm(), isNull);
    });

    test('returns null for a path that does not exist', () async {
      expect(await decodePcm(path: '/definitely/not/here.mp3'), isNull);
    });

    test('returns null for an empty buffer', () async {
      expect(await decodePcm(bytes: Uint8List(0)), isNull);
    });

    test('returns null for a relative path it cannot resolve', () async {
      expect(await decodePcm(path: 'relative/file.mp3'), isNull);
    });
  });

  group('decodePcm16', () {
    test('scales signed samples into the -1..1 range', () {
      final data = Int16List.fromList(<int>[0, 32767, -32768])
          .buffer
          .asUint8List();

      final pcm = decodePcm16(data);

      expect(pcm, isNotNull);
      expect(pcm!, hasLength(3));
      expect(pcm[0], 0);
      expect(pcm[1], closeTo(1, 0.001));
      expect(pcm[2], -1);
    });

    test('an odd trailing byte is ignored', () {
      final pcm = decodePcm16(Uint8List.fromList(<int>[0, 0, 0]));

      expect(pcm, hasLength(1));
      expect(pcm!.single, 0);
    });

    test('fewer than two bytes decode to null', () {
      expect(decodePcm16(Uint8List(0)), isNull);
      expect(decodePcm16(Uint8List.fromList(<int>[7])), isNull);
    });
  });
}
