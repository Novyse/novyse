import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/recording/voice_recorder_controller.dart';
import 'package:record_platform_interface/record_platform_interface.dart';

/// Stands in for the native recorder: `record` resolves it through
/// `RecordPlatform.instance`, so every gesture of the notifier can be driven
/// without a microphone.
class _FakeRecordPlatform extends RecordPlatform {
  bool permission = true;
  bool throwOnPermission = false;
  bool throwOnStart = false;
  bool throwOnPause = false;
  bool throwOnResume = false;
  bool throwOnStop = false;
  String? stoppedPath;
  double currentDb = -10;
  int amplitudeReads = 0;
  final List<String> started = <String>[];
  final List<String> paused = <String>[];

  @override
  Future<void> create(String recorderId) async {}

  @override
  Future<void> start(
    String recorderId,
    RecordConfig config, {
    required String path,
  }) async {
    if (throwOnStart) throw StateError('start failed');
    started.add(path);
  }

  @override
  Future<Stream<Uint8List>> startStream(
    String recorderId,
    RecordConfig config,
  ) async => const Stream<Uint8List>.empty();

  @override
  Future<String?> stop(String recorderId) async {
    if (throwOnStop) throw StateError('stop failed');
    return stoppedPath;
  }

  @override
  Future<void> pause(String recorderId) async {
    if (throwOnPause) throw StateError('pause failed');
    paused.add(recorderId);
  }

  @override
  Future<void> resume(String recorderId) async {
    if (throwOnResume) throw StateError('resume failed');
  }

  @override
  Future<bool> isRecording(String recorderId) async => false;

  @override
  Future<bool> isPaused(String recorderId) async => false;

  @override
  Future<bool> hasPermission(String recorderId, {bool request = true}) async {
    if (throwOnPermission) throw StateError('no permission channel');
    return permission;
  }

  @override
  Future<void> dispose(String recorderId) async {}

  @override
  Future<Amplitude> getAmplitude(String recorderId) async {
    amplitudeReads++;
    return Amplitude(current: currentDb, max: currentDb);
  }

  @override
  Future<bool> isEncoderSupported(
    String recorderId,
    AudioEncoder encoder,
  ) async => true;

  @override
  Future<List<InputDevice>> listInputDevices(String recorderId) async =>
      const <InputDevice>[];

  @override
  Future<void> cancel(String recorderId) async {}

  @override
  Stream<RecordState> onStateChanged(String recorderId) =>
      const Stream<RecordState>.empty();

  @override
  Stream<RecordStop> onStopped(String recorderId) =>
      const Stream<RecordStop>.empty();

  @override
  void setOnConfigChanged(
    String recorderId,
    void Function(RecordConfig config)? handler,
  ) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeRecordPlatform platform;
  late RecordPlatform originalPlatform;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('novyse_voice_');
    platform = _FakeRecordPlatform();
    originalPlatform = RecordPlatform.instance;
    RecordPlatform.instance = platform;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async =>
              call.method == 'getTemporaryDirectory' ? tempDir.path : null,
        );
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  // The fakes stay installed for the whole file: `addTearDown(container.dispose)`
  // runs after the per-test teardown and the recorder must still see them.
  tearDownAll(() {
    RecordPlatform.instance = originalPlatform;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
  });

  ProviderContainer watch(String chatUUID) {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(voiceRecorderProvider(chatUUID), (_, _) {});
    return container;
  }

  group('VoiceRecorderNotifier session', () {
    test('a granted microphone starts a recording in the temp dir', () async {
      final container = watch('chat-start');
      final notifier = container.read(
        voiceRecorderProvider('chat-start').notifier,
      );

      expect(await notifier.startRecording(), isTrue);

      final state = container.read(voiceRecorderProvider('chat-start'));
      expect(state.isRecording, isTrue);
      expect(state.isPaused, isFalse);
      expect(state.recordedFilePath, startsWith(tempDir.path));
      expect(state.recordedFilePath, endsWith('.m4a'));
      expect(platform.started, [state.recordedFilePath]);

      await notifier.cancelRecording();
    });

    test('the ticker samples the amplitude into the waveform', () async {
      final container = watch('chat-ticker');
      final notifier = container.read(
        voiceRecorderProvider('chat-ticker').notifier,
      );

      await notifier.startRecording();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final state = container.read(voiceRecorderProvider('chat-ticker'));
      expect(platform.amplitudeReads, greaterThanOrEqualTo(2));
      expect(state.waveform, isNotEmpty);
      expect(state.amplitude, -10);
      expect(state.duration, greaterThan(Duration.zero));

      await notifier.cancelRecording();
    });

    test('pause stops sampling and resume starts it again', () async {
      final container = watch('chat-pause');
      final notifier = container.read(
        voiceRecorderProvider('chat-pause').notifier,
      );

      await notifier.startRecording();
      await notifier.pauseRecording();

      expect(
        container.read(voiceRecorderProvider('chat-pause')).isPaused,
        true,
      );
      expect(platform.paused, hasLength(1));

      final reads = platform.amplitudeReads;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(platform.amplitudeReads, reads);

      await notifier.resumeRecording();
      expect(
        container.read(voiceRecorderProvider('chat-pause')).isPaused,
        false,
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(platform.amplitudeReads, greaterThan(reads));

      await notifier.cancelRecording();
    });

    test('togglePause flips the paused flag', () async {
      final container = watch('chat-toggle');
      final notifier = container.read(
        voiceRecorderProvider('chat-toggle').notifier,
      );

      await notifier.startRecording();
      await notifier.togglePause();
      expect(
        container.read(voiceRecorderProvider('chat-toggle')).isPaused,
        true,
      );

      await notifier.togglePause();
      expect(
        container.read(voiceRecorderProvider('chat-toggle')).isPaused,
        false,
      );

      await notifier.cancelRecording();
    });

    test('cancel stops the take and deletes the file', () async {
      final container = watch('chat-cancel');
      final notifier = container.read(
        voiceRecorderProvider('chat-cancel').notifier,
      );

      await notifier.startRecording();
      final path = container
          .read(voiceRecorderProvider('chat-cancel'))
          .recordedFilePath;
      File(path!).writeAsBytesSync([1, 2, 3]);
      platform.stoppedPath = path;

      await notifier.cancelRecording();

      expect(File(path).existsSync(), isFalse);
      expect(
        container.read(voiceRecorderProvider('chat-cancel')).isRecording,
        isFalse,
      );
    });

    test('stopAndDraft adds the recorded file to the draft', () async {
      final container = watch('chat-draft');
      final notifier = container.read(
        voiceRecorderProvider('chat-draft').notifier,
      );

      await notifier.startRecording();
      final path = container
          .read(voiceRecorderProvider('chat-draft'))
          .recordedFilePath;
      File(path!).writeAsBytesSync(List<int>.filled(42, 7));
      platform.stoppedPath = path;

      await notifier.stopAndDraft();

      final draft = container.read(chatDraftProvider('chat-draft'));
      expect(draft.files, hasLength(1));

      final file = draft.files.single as Map;
      expect(file['type'], 'VOICE');
      expect(file['mimeType'], 'audio/aac');
      expect(file['name'], endsWith('.m4a'));
      expect(file['size'], 42);
      expect(
        container.read(voiceRecorderProvider('chat-draft')).isRecording,
        isFalse,
      );
    });

    test('a denied microphone never starts', () async {
      platform.permission = false;
      final container = watch('chat-denied');
      final notifier = container.read(
        voiceRecorderProvider('chat-denied').notifier,
      );

      expect(await notifier.startRecording(), isFalse);
      expect(platform.started, isEmpty);
    });

    test('a broken permission channel is a failed start', () async {
      platform.throwOnPermission = true;
      final container = watch('chat-broken');
      final notifier = container.read(
        voiceRecorderProvider('chat-broken').notifier,
      );

      expect(await notifier.startRecording(), isFalse);
      expect(
        container.read(voiceRecorderProvider('chat-broken')).isRecording,
        isFalse,
      );
    });

    test('a failing pause is swallowed and keeps recording', () async {
      final container = watch('chat-pause-error');
      final notifier = container.read(
        voiceRecorderProvider('chat-pause-error').notifier,
      );

      await notifier.startRecording();
      platform.throwOnPause = true;
      await notifier.pauseRecording();

      final state = container.read(voiceRecorderProvider('chat-pause-error'));
      expect(state.isRecording, isTrue);
      expect(state.isPaused, isFalse);
      await notifier.cancelRecording();
    });

    test('a failing resume is swallowed and keeps the pause', () async {
      final container = watch('chat-resume-error');
      final notifier = container.read(
        voiceRecorderProvider('chat-resume-error').notifier,
      );

      await notifier.startRecording();
      await notifier.pauseRecording();
      platform.throwOnResume = true;
      await notifier.resumeRecording();

      final state = container.read(voiceRecorderProvider('chat-resume-error'));
      expect(state.isPaused, isTrue);
      await notifier.cancelRecording();
    });

    test('a failing stop during cancel is swallowed', () async {
      final container = watch('chat-cancel-error');
      final notifier = container.read(
        voiceRecorderProvider('chat-cancel-error').notifier,
      );

      await notifier.startRecording();
      platform.throwOnStop = true;
      await notifier.cancelRecording();

      expect(
        container.read(voiceRecorderProvider('chat-cancel-error')).isRecording,
        isFalse,
      );
    });

    test('a failing recorder resets the state', () async {
      platform.throwOnStart = true;
      final container = watch('chat-fail');
      final notifier = container.read(
        voiceRecorderProvider('chat-fail').notifier,
      );

      expect(await notifier.startRecording(), isFalse);
      expect(
        container.read(voiceRecorderProvider('chat-fail')).isRecording,
        isFalse,
      );
      expect(platform.amplitudeReads, 0);
    });
  });
}
