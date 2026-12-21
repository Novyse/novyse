import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/chat_audio_handler.dart';
import 'package:novyse/core/chat/chat_audio_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers/events/global',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => null,
      );
    }
  });

  late ChatAudioHandler handler;

  setUp(() {
    ChatAudioService.instance.resetForTesting();
    handler = ChatAudioHandler(ChatAudioService.instance);
  });

  tearDown(() {
    ChatAudioService.instance.resetForTesting();
  });

  test('publishes voice metadata and pause control while playing', () {
    ChatAudioService.instance.setActiveItemForTesting(
      'voice-1',
      isPlaying: true,
      position: const Duration(seconds: 2),
      duration: const Duration(seconds: 30),
      uri: 'https://example.com/voice.ogg',
      isVoice: true,
      title: 'Alice',
    );

    expect(handler.mediaItem.value?.title, 'Alice');
    expect(handler.mediaItem.value?.artist, 'Voice message');
    expect(handler.mediaItem.value?.duration, const Duration(seconds: 30));
    expect(handler.playbackState.value.playing, isTrue);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.controls, contains(MediaControl.pause));
    expect(handler.playbackState.value.controls, contains(MediaControl.stop));
  });

  test('publishes the file name and sender for audio attachments', () {
    ChatAudioService.instance.setActiveItemForTesting(
      'audio-1',
      isPlaying: false,
      position: const Duration(seconds: 5),
      duration: const Duration(seconds: 40),
      uri: 'https://example.com/song.mp3',
      title: 'song.mp3',
      subtitle: 'Bob',
    );

    expect(handler.mediaItem.value?.title, 'song.mp3');
    expect(handler.mediaItem.value?.artist, 'Bob');
    expect(handler.playbackState.value.playing, isFalse);
    expect(handler.playbackState.value.controls, contains(MediaControl.play));
  });

  test('goes idle when the message reaches the end', () {
    ChatAudioService.instance.setActiveItemForTesting(
      'audio-1',
      isPlaying: true,
      position: const Duration(seconds: 40),
      duration: const Duration(seconds: 40),
      uri: 'https://example.com/song.mp3',
      title: 'song.mp3',
    );
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );

    ChatAudioService.instance.setActiveItemForTesting(
      'audio-1',
      isPlaying: false,
      position: Duration.zero,
      duration: const Duration(seconds: 40),
      uri: 'https://example.com/song.mp3',
      title: 'song.mp3',
    );

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.controls, isEmpty);
  });

  test('falls back to the kind label when metadata is missing', () {
    ChatAudioService.instance.setActiveItemForTesting(
      'voice-2',
      isPlaying: false,
      duration: const Duration(seconds: 10),
      uri: 'https://example.com/voice2.ogg',
      isVoice: true,
      title: '   ',
    );

    expect(handler.mediaItem.value?.title, isNotEmpty);
    expect(handler.mediaItem.value?.artist, isNull);

    ChatAudioService.instance.setActiveItemForTesting(
      'audio-2',
      isPlaying: false,
      duration: const Duration(seconds: 10),
      uri: 'https://example.com/song2.mp3',
      title: '',
    );

    expect(handler.mediaItem.value?.title, isNotEmpty);
    expect(handler.mediaItem.value?.artist, isNull);
  });

  test('a large position jump republishes the playback state', () {
    ChatAudioService.instance.setActiveItemForTesting(
      'audio-1',
      isPlaying: true,
      position: const Duration(seconds: 5),
      duration: const Duration(seconds: 40),
      uri: 'https://example.com/song.mp3',
      title: 'song.mp3',
    );
    expect(
      handler.playbackState.value.updatePosition,
      const Duration(seconds: 5),
    );

    ChatAudioService.instance.setActiveItemForTesting(
      'audio-1',
      isPlaying: true,
      position: const Duration(seconds: 20),
      duration: const Duration(seconds: 40),
      uri: 'https://example.com/song.mp3',
      title: 'song.mp3',
    );

    expect(
      handler.playbackState.value.updatePosition,
      const Duration(seconds: 20),
    );
  });

  test('media actions delegate to the audio service', () async {
    ChatAudioService.instance.setActiveItemForTesting(
      'voice-3',
      isPlaying: false,
      position: const Duration(seconds: 2),
      duration: const Duration(seconds: 30),
      uri: 'https://example.com/voice3.ogg',
      isVoice: true,
      title: 'Alice',
    );

    await handler.play();
    expect(ChatAudioService.instance.isPlaying, isTrue);

    await handler.pause();
    expect(ChatAudioService.instance.isPlaying, isFalse);

    await handler.seek(const Duration(seconds: 7));
    await handler.setSpeed(1.5);
    expect(ChatAudioService.instance.speed, 1.5);
    expect(
      handler.playbackState.value.speed,
      1.5,
    );

    await handler.stop();
    expect(ChatAudioService.instance.activeId, isNull);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
  });

  test('background media controls are disabled off mobile', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(ChatAudioBackground.isSupported, isFalse);
    await ChatAudioBackground.init();
    await ChatAudioBackground.init();
  });

  test('background media controls register the handler on mobile', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    // audio_service builds its default cache manager, which asks path_provider
    // for a directory to store artwork.
    final cacheDir = Directory.systemTemp.createTempSync('chat_audio_cache_');
    addTearDown(() {
      if (cacheDir.existsSync()) cacheDir.deleteSync(recursive: true);
    });
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(
      pathProvider,
      (call) async => cacheDir.path,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));

    expect(ChatAudioBackground.isSupported, isTrue);
    await ChatAudioBackground.init();
    // A second init must be a no-op: the handler is kept for the process.
    await ChatAudioBackground.init();
  });
}
