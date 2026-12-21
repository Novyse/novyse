import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/services/media_metadata_service.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/storage/file/media_duration.dart';
import 'package:novyse/core/storage/file/waveform_generator.dart';

/// Builds a short mono 16-bit PCM WAV that libmpv can decode.
Uint8List _wav() {
  const sampleRate = 8000;
  const sampleCount = 1600;
  const dataLength = sampleCount * 2;
  final bytes = ByteData(44 + dataLength);
  void writeAscii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      bytes.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataLength, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  bytes.setUint32(40, dataLength, Endian.little);
  for (var i = 0; i < sampleCount; i++) {
    final sample = (16000 * (i % 40 < 20 ? 1 : -1));
    bytes.setInt16(44 + i * 2, sample, Endian.little);
  }
  return bytes.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase.instance;

  tearDown(() async {
    MediaDuration.debugDurationReader = null;
    if (db.isOpen) await db.close();
  });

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

  test('undecodable voice bytes produce no waveform', () async {
    final waveform = await generateVoiceWaveform(
      fileUUID: 'file-1',
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      name: 'novyse_vocal_1.m4a',
      mimeType: 'audio/aac',
    );

    expect(waveform, isNull);
  });

  test('a decodable voice message yields a normalized waveform', () async {
    final waveform = await generateVoiceWaveform(
      fileUUID: 'file-1',
      bytes: _wav(),
      name: 'novyse_vocal_1.m4a',
      mimeType: 'audio/aac',
    );

    expect(waveform, isNotNull);
    expect(waveform, hasLength(WaveformGenerator.defaultSamples));
    expect(waveform!.any((value) => value > 0), isTrue);
    expect(waveform.every((value) => value >= 0 && value <= 1), isTrue);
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

  test('enrichment of a video emits the duration and persists it', () async {
    await db.initialize(inMemory: true);
    await db.file.add('clip-1', 'clip.mp4', 'video/mp4', 4);
    MediaDuration.debugDurationReader = (source) async => 5;
    final eventFuture = EventBus.instance.on<FileDownloadedEvent>().first;

    await enrichDownloadedMedia(
      fileUUID: 'clip-1',
      bytes: Uint8List.fromList([1, 2, 3, 4]),
      name: 'clip.mp4',
      mimeType: 'video/mp4',
      localUri: 'https://cdn.test/clip.mp4',
    );

    final event = await eventFuture;
    expect(event.fileUUID, 'clip-1');
    expect(event.duration, 5);
    expect(event.waveform, isNull);
    final row = await db.file.get.all('clip-1');
    expect(row?['duration'], 5);
  });

  test('enrichment of a voice message emits duration and waveform', () async {
    await db.initialize(inMemory: true);
    await db.file.add('voice-1', 'novyse_vocal_1.m4a', 'audio/aac', 4);
    MediaDuration.debugDurationReader = (source) async => 3;
    final eventFuture = EventBus.instance.on<FileDownloadedEvent>().first;

    await enrichDownloadedMedia(
      fileUUID: 'voice-1',
      bytes: _wav(),
      name: 'novyse_vocal_1.m4a',
      mimeType: 'audio/aac',
      localUri: 'file:///tmp/missing-voice.m4a',
    );

    final event = await eventFuture;
    expect(event.fileUUID, 'voice-1');
    expect(event.duration, 3);
    expect(event.waveform, isNotNull);
    expect(event.waveform, hasLength(WaveformGenerator.defaultSamples));
    final row = await db.file.get.all('voice-1');
    expect(row?['duration'], 3);
    expect(row?['waveform'], isNotNull);
  });

  test('enrichment logs and swallows a duration reader failure', () async {
    MediaDuration.debugDurationReader = (_) async => throw StateError('boom');

    await expectLater(
      enrichDownloadedMedia(
        fileUUID: 'clip-2',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        name: 'clip.mp4',
        mimeType: 'video/mp4',
        localUri: 'https://cdn.test/clip.mp4',
      ),
      completes,
    );
  });
}
