part of '../comms_controller.dart';

/// Local mic / camera toggles.
mixin CommsLocalMediaMixin
    on Notifier<CommsState>, CommsDevicesLiveMixin, CommsMediaSettingsMixin {
  /// Toggles local microphone.
  Future<void> toggleAudio() async {
    final localParticipant = state.room?.localParticipant;
    if (localParticipant == null) return;

    try {
      final next = !state.isAudioEnabled;
      await localParticipant.setMicrophoneEnabled(
        next,
        audioCaptureOptions: microphoneCaptureOptions(
          deviceId: _microphoneDeviceId(),
        ),
      );
      AppLog.info(
        LogEvents.commsAudio,
        message: 'microphone toggled',
        data: <String, Object?>{
          'enabled': next,
          'deviceId': _microphoneDeviceId(),
        },
      );
      state = state.copyWith(
        isAudioEnabled: next,
        wasMicEnabledBeforeSpeakerMute: (!state.isAudioOutputEnabled && !next)
            ? () => false
            : null,
      );
      (this as CommsNotifier).syncCommsNotification();
      unawaited(_reconcileMicrophoneDevice());
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'microphone toggle failed', err: e);
      state = state.copyWith(
        errorMessageBuilder: () =>
            (l10n) => l10n.commsMicAccessError,
      );
    }
  }

  /// Explicitly sets microphone enabled or disabled.
  Future<void> setAudioEnabled(bool enabled) async {
    if (state.isAudioEnabled == enabled) return;
    final localParticipant = state.room?.localParticipant;
    if (localParticipant == null) {
      state = state.copyWith(isAudioEnabled: enabled);
      return;
    }

    try {
      await localParticipant.setMicrophoneEnabled(
        enabled,
        audioCaptureOptions: microphoneCaptureOptions(
          deviceId: _microphoneDeviceId(),
        ),
      );
      AppLog.info(
        LogEvents.commsAudio,
        message: 'microphone state changed',
        data: <String, Object?>{
          'enabled': enabled,
          'deviceId': _microphoneDeviceId(),
        },
      );
      state = state.copyWith(isAudioEnabled: enabled);
      (this as CommsNotifier).syncCommsNotification();
      unawaited(_reconcileMicrophoneDevice());
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'microphone state failed', err: e);
      state = state.copyWith(
        errorMessageBuilder: () =>
            (l10n) => l10n.commsMicAccessError,
      );
    }
  }

  /// Toggles local camera.
  Future<void> toggleVideo() async {
    final localParticipant = state.room?.localParticipant;
    if (localParticipant == null) return;

    try {
      final next = !state.isVideoEnabled;
      await localParticipant.setCameraEnabled(
        next,
        cameraCaptureOptions: _cameraCaptureOptions(),
      );
      if (next) {
        final track = _activeCameraTrack(localParticipant);
        final encoding = _cameraCaptureOptions().params.encoding;
        if (track != null && encoding != null) {
          await _pushVideoSenderEncoding(track, encoding, simulcast: true);
        }
      }
      state = state.copyWith(isVideoEnabled: next);
      (this as CommsNotifier).syncCommsNotification();
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'camera toggle failed', err: e);
      state = state.copyWith(
        errorMessageBuilder: () =>
            (l10n) => l10n.commsCameraAccessError,
      );
    }
  }

  /// Explicitly sets camera enabled or disabled.
  Future<void> setVideoEnabled(bool enabled) async {
    if (state.isVideoEnabled == enabled) return;
    final localParticipant = state.room?.localParticipant;
    if (localParticipant == null) return;

    try {
      await localParticipant.setCameraEnabled(
        enabled,
        cameraCaptureOptions: _cameraCaptureOptions(),
      );
      if (enabled) {
        final track = _activeCameraTrack(localParticipant);
        final encoding = _cameraCaptureOptions().params.encoding;
        if (track != null && encoding != null) {
          await _pushVideoSenderEncoding(track, encoding, simulcast: true);
        }
      }
      state = state.copyWith(isVideoEnabled: enabled);
      (this as CommsNotifier).syncCommsNotification();
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'camera state failed', err: e);
      state = state.copyWith(
        errorMessageBuilder: () =>
            (l10n) => l10n.commsCameraAccessError,
      );
    }
  }
}
