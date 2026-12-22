import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/sounds/sounds.dart';

/// Service for playing short audio UI effects and system sounds.
///
/// Reuses a small pool of low-latency players instead of creating a native
/// player for every sound, and always disposes a player that fails to play.
class SoundPlayer {
  SoundPlayer._();
  static final SoundPlayer instance = SoundPlayer._();

  static const int _maxIdlePlayers = 2;
  static const Duration _operationTimeout = Duration(seconds: 2);

  final List<AudioPlayer> _idlePlayers = [];
  final Map<AudioPlayer, StreamSubscription<void>> _completions = {};

  bool _isMuted = false;
  bool get isMuted => _isMuted;

  void setMuted(bool muted) {
    _isMuted = muted;
  }

  /// Plays a sound effect.
  /// [sound] can be an [AppSound] enum, a dot-notation key (e.g. `'comms.join'`),
  /// or a raw asset path (e.g. `'assets/audio/comms/join.wav'`).
  Future<void> playSound(dynamic sound, {double volume = 1.0}) async {
    if (_isMuted) return;

    String? path;
    if (sound is AppSound) {
      path = sound.assetPath;
    } else if (sound is String) {
      path = resolveSoundPath(sound);
      if (path == null &&
          (sound.startsWith('assets/') ||
              sound.endsWith('.wav') ||
              sound.endsWith('.mp3') ||
              sound.endsWith('.ogg'))) {
        path = sound;
      }
    }

    if (path == null || path.isEmpty) {
      AppLog.warn(LogEvents.mediaError, message: 'sound not found', data: <String, Object?>{'slug': sound});
      return;
    }

    // audioplayers expects paths relative to the assets root
    final sourcePath = path.startsWith('assets/')
        ? path.substring('assets/'.length)
        : path;

    AudioPlayer? player;
    try {
      player = await _acquirePlayer();
      final activePlayer = player;
      await activePlayer
          .setVolume(volume.clamp(0.0, 1.0))
          .timeout(_operationTimeout);

      await _cancelQuietly(_completions.remove(activePlayer));
      _completions[activePlayer] = activePlayer.onPlayerComplete.listen((_) {
        _releasePlayer(activePlayer);
      });

      await activePlayer
          .play(AssetSource(sourcePath))
          .timeout(_operationTimeout);
      AppLog.debug(LogEvents.mediaPlay, message: 'sound played', data: <String, Object?>{'slug': sound});
    } catch (e) {
      if (player != null) {
        await _disposePlayer(player);
      }
      AppLog.warn(LogEvents.mediaError, message: 'sound play failed', data: <String, Object?>{'slug': sound}, err: e);
    }
  }

  Future<AudioPlayer> _acquirePlayer() async {
    if (_idlePlayers.isNotEmpty) {
      return _idlePlayers.removeLast();
    }
    final player = AudioPlayer();
    try {
      await player
          .setPlayerMode(PlayerMode.lowLatency)
          .timeout(_operationTimeout);
    } catch (_) {
      await _disposePlayer(player);
      rethrow;
    }
    return player;
  }

  void _releasePlayer(AudioPlayer player) {
    unawaited(_cancelQuietly(_completions.remove(player)));
    if (_idlePlayers.length < _maxIdlePlayers) {
      _idlePlayers.add(player);
    } else {
      unawaited(_disposePlayer(player));
    }
  }

  Future<void> _disposePlayer(AudioPlayer player) async {
    await _cancelQuietly(_completions.remove(player));
    try {
      await player.dispose();
    } catch (_) {}
  }

  Future<void> _cancelQuietly(StreamSubscription<void>? subscription) async {
    try {
      await subscription?.cancel();
    } catch (_) {}
  }
}

/// Riverpod provider for [SoundPlayer].
final soundPlayerProvider = Provider<SoundPlayer>((ref) {
  return SoundPlayer.instance;
});
