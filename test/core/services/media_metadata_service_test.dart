import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/media_metadata_service.dart';

void main() {
  test('non-voice files produce no waveform', () async {
    final waveform = await generateVoiceWaveform(
      fileUUID: 'file-1',
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      name: 'document.pdf',
      mimeType: 'application/pdf',
    );

    expect(waveform, isNull);
  });

  test('empty voice bytes produce no waveform', () async {
    final waveform = await generateVoiceWaveform(
      fileUUID: 'file-1',
      bytes: Uint8List(0),
      name: 'novyse_vocal_1.m4a',
      mimeType: 'audio/aac',
    );

    expect(waveform, isNull);
  });

  test('enrichment of a document completes without metadata', () async {
    await expectLater(
      enrichDownloadedMedia(
        fileUUID: 'file-1',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        name: 'document.pdf',
        mimeType: 'application/pdf',
        localUri: '/tmp/document.pdf',
      ),
      completes,
    );
  });
}
