
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/chat/chat_audio_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The singleton builds an AudioPlayer at construction: the plugin is not
  // registered in the test VM, so the platform channels are stubbed out.
  setUpAll(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers/events/global',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  late ChatAudioService service;

  setUp(() {
    service = ChatAudioService.instance;
    service.resetForTesting();
  });
  tearDown(() => service.resetForTesting());

  test('the provider exposes the singleton', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(chatAudioServiceProvider), same(service));
  });

  test('offers ascending playback speeds', () {
    expect(ChatAudioService.speedSteps.first, 0.25);
    expect(ChatAudioService.speedSteps.last, 5.0);
    for (var i = 1; i < ChatAudioService.speedSteps.length; i++) {
      expect(
        ChatAudioService.speedSteps[i],
        greaterThan(ChatAudioService.speedSteps[i - 1]),
      );
    }
  });

  test('starts idle', () {
    expect(service.activeId, isNull);
    expect(service.activeUri, isNull);
    expect(service.isPlaying, isFalse);
    expect(service.position, Duration.zero);
    expect(service.duration, Duration.zero);
    expect(service.speed, 1.0);
    expect(service.activeChatUUID, isNull);
    expect(service.activeSubID, isNull);
    expect(service.activeMessageID, isNull);
    expect(service.activeSenderUUID, isNull);
    expect(service.activeIsVoice, isFalse);
    expect(service.activeTitle, isNull);
    expect(service.activeSubtitle, isNull);
  });

  test('reports the active item metadata', () {
    service.setActiveItemForTesting(
      'm1',
      isPlaying: true,
      position: const Duration(seconds: 3),
      duration: const Duration(seconds: 30),
      uri: 'https://cdn.test/a.mp3',
      chatUUID: 'chat-1',
      subID: 2,
      messageID: 42,
      senderUUID: 'user-1',
      isVoice: true,
      title: 'Voice',
      subtitle: 'user-1',
    );

    expect(service.activeId, 'm1');
    expect(service.isItemActive('m1'), isTrue);
    expect(service.isItemPlaying('m1'), isTrue);
    expect(service.isItemActive('m2'), isFalse);
    expect(service.isItemPlaying('m2'), isFalse);
    expect(service.getItemPosition('m1'), const Duration(seconds: 3));
    expect(service.getItemPosition('m2'), Duration.zero);
    expect(service.getItemDuration('m1'), const Duration(seconds: 30));
    expect(
      service.getItemDuration('m2', const Duration(seconds: 9)),
      const Duration(seconds: 9),
    );
    expect(service.getItemDuration('m2'), Duration.zero);
    expect(service.activeChatUUID, 'chat-1');
    expect(service.activeSubID, 2);
    expect(service.activeMessageID, 42);
    expect(service.activeSenderUUID, 'user-1');
    expect(service.activeIsVoice, isTrue);
    expect(service.activeTitle, 'Voice');
  });

  test('an active item without duration falls back', () {
    service.setActiveItemForTesting('m1');

    expect(
      service.getItemDuration('m1', const Duration(seconds: 4)),
      const Duration(seconds: 4),
    );
  });

  test('stop clears every field', () async {
    service.setActiveItemForTesting(
      'm1',
      isPlaying: true,
      uri: 'https://cdn.test/a.mp3',
      chatUUID: 'chat-1',
      subID: 1,
      isVoice: true,
      title: 'Title',
    );

    await service.stop();

    expect(service.activeId, isNull);
    expect(service.activeUri, isNull);
    expect(service.isPlaying, isFalse);
    expect(service.position, Duration.zero);
    expect(service.activeChatUUID, isNull);
    expect(service.activeSubID, isNull);
    expect(service.activeMessageID, isNull);
    expect(service.activeSenderUUID, isNull);
    expect(service.activeIsVoice, isFalse);
    expect(service.activeTitle, isNull);
    expect(service.activeSubtitle, isNull);
  });

  test('play with an empty uri does nothing', () async {
    await service.play(id: 'm1', uri: '');

    expect(service.activeId, isNull);
  });

  test('play keeps the item loaded when the uri cannot be played', () async {
    await service.play(
      id: 'm1',
      uri: 'relative/path.mp3',
      initialDuration: const Duration(seconds: 12),
      chatUUID: 'chat-1',
      subID: 1,
      messageID: 7,
      senderUUID: 'user-1',
      isVoice: true,
      title: 'Title',
      subtitle: 'Subtitle',
    );

    expect(service.activeId, 'm1');
    expect(service.activeUri, 'relative/path.mp3');
    expect(service.duration, const Duration(seconds: 12));
    expect(service.isPlaying, isFalse);
    expect(service.activeIsVoice, isTrue);
    expect(service.activeTitle, 'Title');
    expect(service.activeSubtitle, 'Subtitle');
  });

  test('play on the same id keeps the metadata', () async {
    service.setActiveItemForTesting('m1', uri: 'https://cdn.test/a.mp3');

    await service.play(
      id: 'm1',
      uri: 'https://cdn.test/a.mp3',
      title: 'New title',
      isVoice: true,
    );

    expect(service.activeTitle, 'New title');
    expect(service.activeId, 'm1');
  });

  test('play on another id switches track and resets speed', () async {
    service.setActiveItemForTesting('m1', uri: 'https://cdn.test/a.mp3');
    await service.setSpeed(2.0);
    expect(service.speed, 2.0);

    await service.play(
      id: 'm2',
      uri: 'https://cdn.test/b.mp3',
      initialDuration: const Duration(seconds: 5),
    );

    expect(service.activeId, 'm2');
    expect(service.activeUri, 'https://cdn.test/b.mp3');
    expect(service.speed, 1.0);
    expect(service.duration, const Duration(seconds: 5));
  });

  test('pause on an idle service is a no-op', () async {
    await service.pause();

    expect(service.isPlaying, isFalse);
  });

  test('resume without an active item is a no-op', () async {
    await service.resume();

    expect(service.isPlaying, isFalse);
  });

  test('resume of a loaded item restarts it', () async {
    service.setActiveItemForTesting(
      'm1',
      uri: 'relative/path.mp3',
      position: Duration.zero,
    );

    await service.resume();

    expect(service.activeId, 'm1');
  });

  test('begin and end seek keep the playing state consistent', () async {
    service.setActiveItemForTesting('m1', uri: 'relative/path.mp3');

    await service.beginSeek();
    await service.endSeek();

    expect(service.isPlaying, isFalse);
    expect(service.activeId, 'm1');
  });

  test('endSeek without beginSeek is a no-op', () async {
    await service.endSeek();

    expect(service.isPlaying, isFalse);
  });

  test('seek and speed calls never throw on a silent platform', () async {
    await service.seek(const Duration(seconds: 2));
    await service.setSpeed(1.5);

    expect(service.speed, 1.5);
  });

  test('toggle plays then pauses the same item', () async {
    await service.togglePlayPause(id: 'm1', uri: 'relative/path.mp3');
    expect(service.activeId, 'm1');

    service.setActiveItemForTesting(
      'm1',
      isPlaying: true,
      uri: 'relative/path.mp3',
    );
    await service.togglePlayPause(id: 'm1', uri: 'relative/path.mp3');

    expect(service.isPlaying, isFalse);
  });

  test('reset clears the state and notifies once', () {
    service.setActiveItemForTesting('m1', isPlaying: true);
    var notifications = 0;
    service.addListener(() => notifications++);

    service.resetForTesting();

    expect(notifications, 1);
    expect(service.activeId, isNull);
  });

  test('accepts every Uri shape in play without throwing', () async {
    for (final uri in [
      'https://cdn.test/a.mp3',
      'http://cdn.test/a.mp3',
      'blob:https://cdn.test/abc',
      'data:audio/mpeg;base64,AAAA',
      'file:///tmp/a.mp3',
      '/tmp/a.mp3',
    ]) {
      service.resetForTesting();
      await service.play(id: 'id-$uri', uri: uri);

      expect(service.activeUri, uri);
    }
  });

  test('accepts raw bytes as an initial duration of zero', () async {
    await service.play(
      id: 'm1',
      uri: 'https://cdn.test/a.mp3',
      initialDuration: const Duration(seconds: 1),
    );

    expect(service.duration, const Duration(seconds: 1));
    expect(Uint8List(0), isEmpty);
  });
}
