import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/storage/file/file_uri.dart';

/// Centralized audio service for chat voice and audio messages.
/// Ensures that ONLY ONE audio or voice message can be played at any given time.
/// Playing a new track automatically stops/pauses any previous playback.
class ChatAudioService extends ChangeNotifier {
  ChatAudioService._();

  static final ChatAudioService instance = ChatAudioService._();

  // Built on first playback: reading the state of the service (the send path
  // asks whether a draft is playing) must not need the audio engine.
  AudioPlayer? _playerInstance;
  AudioPlayer get _player => _playerInstance ??= AudioPlayer();

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  String? _activeId;
  String? _activeUri;
  bool _isPlaying = false;
  bool _isSeeking = false;
  bool _resumeAfterSeek = false;
  Future<void>? _pauseForSeek;
  Duration _position = Duration.zero;
  final ValueNotifier<Duration> _positionNotifier = ValueNotifier(
    Duration.zero,
  );
  Duration _duration = Duration.zero;
  double _speed = 1.0;
  String? _activeChatUUID;
  int? _activeSubID;
  dynamic _activeMessageID;
  String? _activeSenderUUID;
  bool _activeIsVoice = false;
  String? _activeTitle;
  String? _activeSubtitle;

  static final AudioContext _playbackAudioContext = AudioContextConfig(
    focus: AudioContextConfigFocus.gain,
    stayAwake: true,
  ).build();

  /// Identifier (UUID or key) of the currently loaded/playing audio item.
  String? get activeId => _activeId;

  /// Playable URI of the currently active item.
  String? get activeUri => _activeUri;

  /// Whether playback is currently active.
  bool get isPlaying => _isPlaying;

  /// Current playback position of the active item.
  Duration get position => _position;

  /// Notifies only when [position] changes.
  ValueListenable<Duration> get positionListenable => _positionNotifier;

  /// Notifies on any change, [position] included.
  late final Listenable uiListenable = Listenable.merge([
    this,
    _positionNotifier,
  ]);

  void _setPosition(Duration value) {
    _position = value;
    _positionNotifier.value = value;
  }

  /// Total duration of the active item.
  Duration get duration => _duration;

  /// Current playback speed multiplier (e.g. 1.0, 1.5, 2.0).
  double get speed => _speed;

  /// Chat UUID of the active item, if it comes from a chat message.
  String? get activeChatUUID => _activeChatUUID;

  /// Sub-channel ID of the active item, if it comes from a chat message.
  int? get activeSubID => _activeSubID;

  /// Message ID of the active item, if it comes from a chat message.
  dynamic get activeMessageID => _activeMessageID;

  /// Sender UUID of the active item, if known.
  String? get activeSenderUUID => _activeSenderUUID;

  /// Whether the active item is a voice message (vs plain audio file).
  bool get activeIsVoice => _activeIsVoice;

  /// Primary label for the OS media notification (file name or sender).
  String? get activeTitle => _activeTitle;

  /// Secondary label for the OS media notification (sender or kind).
  String? get activeSubtitle => _activeSubtitle;

  /// Discrete playback speeds offered by the active-voice bar.
  static const List<double> speedSteps = [
    0.25,
    0.5,
    0.75,
    1.0,
    1.5,
    2.0,
    3.0,
    5.0,
  ];

  void _initSubscriptions() {
    _cancelSubscriptions();

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      final playing = state == PlayerState.playing;
      if (_isPlaying != playing) {
        _isPlaying = playing;
        notifyListeners();
      }
    });

    _positionSub = _player.onPositionChanged.listen((pos) {
      _setPosition(pos);
    });

    _durationSub = _player.onDurationChanged.listen((dur) {
      _duration = dur;
      notifyListeners();
    });

    _completeSub = _player.onPlayerComplete.listen((_) {
      _isPlaying = false;
      _setPosition(Duration.zero);
      notifyListeners();
    });
  }

  void _cancelSubscriptions() {
    _stateSub?.cancel();
    _stateSub = null;
    _positionSub?.cancel();
    _positionSub = null;
    _durationSub?.cancel();
    _durationSub = null;
    _completeSub?.cancel();
    _completeSub = null;
  }

  /// Checks whether [id] is the currently active audio item.
  bool isItemActive(String id) => _activeId == id;

  /// Checks whether [id] is currently playing.
  bool isItemPlaying(String id) => _activeId == id && _isPlaying;

  /// Returns the current playback position for [id], or zero if inactive.
  Duration getItemPosition(String id) =>
      _activeId == id ? _position : Duration.zero;

  /// Returns the duration for [id], falling back to [fallback] if inactive.
  Duration getItemDuration(String id, [Duration? fallback]) {
    if (_activeId == id && _duration > Duration.zero) {
      return _duration;
    }
    return fallback ?? Duration.zero;
  }

  /// Plays or resumes playback for [id] with [uri].
  /// If another audio was playing, it is stopped immediately.
  /// Optional chat context ([chatUUID]/[subID]/[messageID]/[senderUUID])
  /// is stored so the global active-voice bar can resolve metadata.
  /// Speed always resets to 1.0 when a different track starts.
  Future<void> play({
    required String id,
    required String uri,
    Duration? initialDuration,
    String? chatUUID,
    int? subID,
    dynamic messageID,
    String? senderUUID,
    bool isVoice = false,
    String? title,
    String? subtitle,
  }) async {
    if (uri.isEmpty) return;

    try {
      if (_activeId != id) {
        _isSeeking = false;
        _resumeAfterSeek = false;
        _pauseForSeek = null;
      }

      if (_activeId == id) {
        if (title != null) _activeTitle = title;
        if (subtitle != null) _activeSubtitle = subtitle;
        if (!_isPlaying) {
          if (_position == Duration.zero) {
            await _startPlayback(uri);
          } else {
            await _player.resume();
          }
        } else {
          notifyListeners();
        }
        return;
      }

      // Stop previous track if any
      _activeId = id;
      _activeUri = uri;
      _setPosition(Duration.zero);
      _duration = initialDuration ?? Duration.zero;
      _isPlaying = false;
      _speed = 1.0;
      _activeChatUUID = chatUUID;
      _activeSubID = subID;
      _activeMessageID = messageID;
      _activeSenderUUID = senderUUID;
      _activeIsVoice = isVoice;
      _activeTitle = title;
      _activeSubtitle = subtitle;
      notifyListeners();

      await _player.stop();

      _setPosition(Duration.zero);
      _isPlaying = false;
      notifyListeners();

      await _startPlayback(uri);
    } catch (e) {
      AppLog.error(LogEvents.mediaError, message: 'audio play failed', err: e);
      _isPlaying = false;
      notifyListeners();
    }
  }

  Future<void> _startPlayback(String uri) async {
    final isValid =
        uri.startsWith('http://') ||
        uri.startsWith('https://') ||
        uri.startsWith('blob:') ||
        uri.startsWith('data:') ||
        (!kIsWeb && (uri.startsWith('file://') || uri.startsWith('/')));

    if (!isValid) {
      AppLog.warn(LogEvents.mediaError, message: 'audio play skipped: invalid uri');
      _isPlaying = false;
      notifyListeners();
      return;
    }

    _initSubscriptions();

    Source source;
    if (!kIsWeb && (uri.startsWith('file://') || uri.startsWith('/'))) {
      source = DeviceFileSource(filePathFromUri(uri));
    } else {
      source = UrlSource(uri);
    }

    try {
      await _player
          .play(source, ctx: _playbackAudioContext)
          .timeout(const Duration(seconds: 2), onTimeout: () {});
      if (_speed != 1.0) {
        await _player
            .setPlaybackRate(_speed)
            .timeout(const Duration(milliseconds: 500), onTimeout: () {});
      }
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'playback failed', err: e);
    }
  }

  /// Pauses current playback.
  Future<void> pause() async {
    if (_isPlaying) {
      try {
        await _player.pause().timeout(
          const Duration(milliseconds: 500),
          onTimeout: () {},
        );
      } catch (e) {
        AppLog.warn(LogEvents.mediaError, message: 'pause failed', err: e);
      }
      _isPlaying = false;
      notifyListeners();
    }
  }

  /// Resumes the active track from the media notification or lock screen.
  ///
  /// After completion the player position is back to zero, so playback is
  /// restarted from the beginning instead of resuming a released source.
  Future<void> resume() async {
    final uri = _activeUri;
    if (_activeId == null || uri == null || uri.isEmpty || _isPlaying) return;

    try {
      if (_position == Duration.zero) {
        await _startPlayback(uri);
      } else {
        await _player.resume();
        _isPlaying = true;
        notifyListeners();
      }
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'resume failed', err: e);
      _isPlaying = false;
      notifyListeners();
    }
  }

  /// Stops current playback and resets position.
  Future<void> stop() async {
    _isSeeking = false;
    _resumeAfterSeek = false;
    _pauseForSeek = null;
    if (_activeId != null || _isPlaying) {
      try {
        await _player.stop().timeout(
          const Duration(milliseconds: 500),
          onTimeout: () {},
        );
      } catch (_) {}
    }
    _cancelSubscriptions();
    _setPosition(Duration.zero);
    _isPlaying = false;
    _activeId = null;
    _activeUri = null;
    _activeChatUUID = null;
    _activeSubID = null;
    _activeMessageID = null;
    _activeSenderUUID = null;
    _activeIsVoice = false;
    _activeTitle = null;
    _activeSubtitle = null;
    notifyListeners();
  }

  /// Pauses playback while the user is dragging a seek control.
  ///
  /// Remembers whether playback was active so [endSeek] can resume it.
  Future<void> beginSeek() async {
    if (_isSeeking) return;
    _isSeeking = true;
    _resumeAfterSeek = _isPlaying;
    if (!_isPlaying) return;

    _isPlaying = false;
    notifyListeners();
    _pauseForSeek = _player
        .pause()
        .timeout(const Duration(milliseconds: 500), onTimeout: () {})
        .catchError((Object e) {
          AppLog.warn(LogEvents.mediaError, message: 'pause before seek failed', err: e);
        });
  }

  /// Resumes playback after a seek if it was playing when the seek started.
  Future<void> endSeek() async {
    if (!_isSeeking) return;
    _isSeeking = false;

    final pauseFuture = _pauseForSeek;
    _pauseForSeek = null;
    final shouldResume = _resumeAfterSeek;
    _resumeAfterSeek = false;

    if (pauseFuture != null) {
      try {
        await pauseFuture;
      } catch (_) {}
    }

    if (!shouldResume || _activeId == null || _isPlaying) return;

    try {
      await _player.resume();
      _isPlaying = true;
      notifyListeners();
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'resume after seek failed', err: e);
      _isPlaying = false;
      notifyListeners();
    }
  }

  /// Seeks to [targetPosition] in the active audio.
  Future<void> seek(Duration targetPosition) async {
    try {
      await _player
          .seek(targetPosition)
          .timeout(const Duration(milliseconds: 500), onTimeout: () {});
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'seek failed', err: e);
    }
  }

  /// Sets playback speed without native player for testing or internal updates.
  @visibleForTesting
  void setActiveItemForTesting(
    String? id, {
    bool isPlaying = false,
    Duration? position,
    Duration? duration,
    String? uri,
    String? chatUUID,
    int? subID,
    dynamic messageID,
    String? senderUUID,
    bool isVoice = false,
    String? title,
    String? subtitle,
  }) {
    _activeId = id;
    _isPlaying = isPlaying;
    _setPosition(position ?? Duration.zero);
    _duration = duration ?? Duration.zero;
    _activeUri = uri;
    _activeChatUUID = chatUUID;
    _activeSubID = subID;
    _activeMessageID = messageID;
    _activeSenderUUID = senderUUID;
    _activeIsVoice = isVoice;
    _activeTitle = title;
    _activeSubtitle = subtitle;
    notifyListeners();
  }

  /// Resets state for testing.
  @visibleForTesting
  void resetForTesting() {
    _cancelSubscriptions();
    _activeId = null;
    _activeUri = null;
    _isPlaying = false;
    _isSeeking = false;
    _resumeAfterSeek = false;
    _pauseForSeek = null;
    _setPosition(Duration.zero);
    _duration = Duration.zero;
    _speed = 1.0;
    _activeChatUUID = null;
    _activeSubID = null;
    _activeMessageID = null;
    _activeSenderUUID = null;
    _activeIsVoice = false;
    _activeTitle = null;
    _activeSubtitle = null;
    notifyListeners();
  }

  /// Sets the playback rate multiplier (e.g. 1.0, 1.5, 2.0).
  Future<void> setSpeed(double newSpeed) async {
    _speed = newSpeed;
    notifyListeners();
    try {
      await _player.setPlaybackRate(newSpeed);
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'set speed failed', err: e);
    }
  }

  /// Toggles play/pause for [id].
  Future<void> togglePlayPause({
    required String id,
    required String uri,
    Duration? initialDuration,
    String? chatUUID,
    int? subID,
    dynamic messageID,
    String? senderUUID,
    bool isVoice = false,
    String? title,
    String? subtitle,
  }) async {
    if (isItemPlaying(id)) {
      await pause();
    } else {
      await play(
        id: id,
        uri: uri,
        initialDuration: initialDuration,
        chatUUID: chatUUID,
        subID: subID,
        messageID: messageID,
        senderUUID: senderUUID,
        isVoice: isVoice,
        title: title,
        subtitle: subtitle,
      );
    }
  }

  @override
  // ignore: must_call_super — process-lifetime singleton, see above.
  void dispose() {}

  @visibleForTesting
  void disposeForTesting() {
    _stateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _completeSub?.cancel();
    _playerInstance?.dispose();
    _playerInstance = null;
    super.dispose();
  }
}

/// Riverpod provider for reactive UI consumption of ChatAudioService.
final chatAudioServiceProvider = ChangeNotifierProvider<ChatAudioService>(
  (ref) => ChatAudioService.instance,
);
