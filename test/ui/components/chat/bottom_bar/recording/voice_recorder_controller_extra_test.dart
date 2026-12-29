import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/voice_recorder_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The recorder plugin is not registered in the test VM: its channels are
  // stubbed so constructing the notifier never fails the test zone.
  setUpAll(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'com.llfbandit.record/messages',
      'com.llfbandit.record/events',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  group('normalizeRecorderAmplitude', () {
    test('silence and invalid values collapse to zero', () {
      expect(normalizeRecorderAmplitude(-60), 0);
      expect(normalizeRecorderAmplitude(-50), 0);
      expect(normalizeRecorderAmplitude(-80), 0);
      expect(normalizeRecorderAmplitude(double.nan), 0);
      expect(normalizeRecorderAmplitude(double.infinity), 0);
    });

    test('maps the dynamic range into 0..1', () {
      expect(normalizeRecorderAmplitude(0), 1);
      expect(normalizeRecorderAmplitude(-25), closeTo(0.5, 0.001));
      expect(normalizeRecorderAmplitude(-10), closeTo(0.8, 0.001));
    });

    test('clamps values above zero', () {
      expect(normalizeRecorderAmplitude(20), 1);
    });

    test('falls back slowly when the level drops', () {
      expect(normalizeRecorderAmplitude(0, previous: 1), 1);
      expect(
        normalizeRecorderAmplitude(-50, previous: 1),
        closeTo(0.65, 0.001),
      );
      expect(
        normalizeRecorderAmplitude(-50, previous: 0.5),
        closeTo(0.325, 0.001),
      );
    });

    test('follows rises immediately', () {
      expect(
        normalizeRecorderAmplitude(-25, previous: 0.1),
        closeTo(0.5, 0.001),
      );
    });
  });

  group('VoiceRecorderState', () {
    test('starts idle', () {
      const state = VoiceRecorderState();

      expect(state.isRecording, isFalse);
      expect(state.isPaused, isFalse);
      expect(state.duration, Duration.zero);
      expect(state.amplitude, -60);
      expect(state.waveform, isEmpty);
      expect(state.recordedFilePath, isNull);
    });

    test('copyWith replaces only the given fields', () {
      const state = VoiceRecorderState();

      final next = state.copyWith(
        isRecording: true,
        duration: const Duration(seconds: 3),
        waveform: const [0.1, 0.2],
      );

      expect(next.isRecording, isTrue);
      expect(next.isPaused, isFalse);
      expect(next.duration, const Duration(seconds: 3));
      expect(next.waveform, const [0.1, 0.2]);
      expect(next.amplitude, -60);
    });

    test('copyWith can clear the recorded file', () {
      const state = VoiceRecorderState(recordedFilePath: '/tmp/a.m4a');

      expect(state.copyWith(recordedFilePath: () => null).recordedFilePath, isNull);
      expect(
        state.copyWith(recordedFilePath: () => '/tmp/b.m4a').recordedFilePath,
        '/tmp/b.m4a',
      );
    });
  });

  group('VoiceRecorderNotifier', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() => container.dispose());

    test('builds an idle recorder per chat', () {
      final state = container.read(voiceRecorderProvider('chat-1'));

      expect(state, isA<VoiceRecorderState>());
      expect(state.isRecording, isFalse);
    });

    test('pause and cancel are no-ops when idle', () async {
      final notifier = container.read(voiceRecorderProvider('chat-1').notifier);

      await notifier.pauseRecording();
      await notifier.resumeRecording();
      await notifier.togglePause();
      await notifier.cancelRecording();
      await notifier.stopAndDraft();
      await notifier.stopAndSend();

      expect(
        container.read(voiceRecorderProvider('chat-1')).isRecording,
        isFalse,
      );
    });

    test('starting without a microphone reports failure', () async {
      final notifier = container.read(voiceRecorderProvider('chat-1').notifier);

      final started = await notifier.startRecording();

      expect(started, isFalse);
      expect(
        container.read(voiceRecorderProvider('chat-1')).isRecording,
        isFalse,
      );
    });
  });
}
