part of '../comms_controller.dart';

/// Live device switching + audio-output routing.
mixin CommsDevicesLiveMixin on Notifier<CommsState>, CommsMediaSettingsMixin {
  /// Output devices the current playout route was last applied on.
  String? _appliedOutputSignature;

  /// Subscription to the enumerated device set while a room is connected.
  StreamSubscription<void>? _devicesSub;

  /// Debounces the playout re-route after a device-set change.
  Timer? _outputReapplyDebounce;

  /// Debounces the microphone re-open after a device-set change.
  Timer? _inputReapplyDebounce;

  /// Identity of the enumerated output devices, used to tell a real topology
  /// change from the state churn of every re-enumeration.
  String _outputSignature(CommsDevicesState state) {
    final ids = [
      for (final device in state.audioOutputs) '${device.id}|${device.label}',
    ]..sort();
    return '${state.systemDefaultAudioOutput.id}|${ids.join(',')}';
  }

  /// Subscribed remote audio tracks in [room].
  int _remoteAudioTrackCount(Room? room) {
    if (room == null) return 0;
    var count = 0;
    for (final participant in room.remoteParticipants.values) {
      count += participant.audioTrackPublications
          .where((pub) => pub.track != null)
          .length;
    }
    return count;
  }

  /// Watches the device set while a room is connected.
  ///
  /// Both directions are routed only on join, on track subscribe and when the
  /// user picks a device, so a source or sink that disappears or is re-created
  /// under a running call stays dead for the rest of it: playout goes silent for
  /// the local user, capture goes silent for everyone else.
  void _watchDevices() {
    unawaited(_devicesSub?.cancel());
    try {
      _devicesSub = ref
          .read(commsDevicesProvider.notifier)
          .deviceChanges
          .listen((_) {
            AppLog.debug(
              LogEvents.commsDevices,
              message: 'device change notification',
            );
            _reapplyOutputAfterDeviceChange();
            _reapplyInputAfterDeviceChange();
          });
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'device watch failed', err: e);
    }
  }

  void _unwatchDevices() {
    unawaited(_devicesSub?.cancel());
    _devicesSub = null;
    _outputReapplyDebounce?.cancel();
    _outputReapplyDebounce = null;
    _inputReapplyDebounce?.cancel();
    _inputReapplyDebounce = null;
    _appliedOutputSignature = null;
  }

  void _reapplyOutputAfterDeviceChange() {
    if (state.room == null) return;
    final signature = _outputSignature(ref.read(commsDevicesProvider));
    // Re-enumerations that end up with the same devices are not a reason to
    // restart the playout stream.
    if (signature == _appliedOutputSignature) {
      AppLog.debug(
        LogEvents.commsDevices,
        message: 'output reapply skipped: devices unchanged',
      );
      return;
    }
    AppLog.info(
      LogEvents.commsDevices,
      message: 'device change: scheduling output reapply',
      data: <String, Object?>{
        'savedOutput': _savedDeviceId(CommsDevicesDefaults.kAudioOutputKey),
        'resolvedOutput': _resolvedOutputDeviceId(),
      },
    );
    _outputReapplyDebounce?.cancel();
    _outputReapplyDebounce = Timer(const Duration(milliseconds: 400), () {
      _outputReapplyDebounce = null;
      if (state.room == null) return;
      unawaited(applySavedAudioOutput());
    });
  }

  /// Whether the published microphone is capturing a device other than the
  /// one the app would open now (selection changed, device removed, or a
  /// browser that ignored the request while prompting for the permission).
  bool _inputNeedsReopen() {
    final local = state.room?.localParticipant;
    if (local == null || !state.isAudioEnabled) return false;
    final target = _microphoneDeviceId();
    for (final publication in local.audioTrackPublications) {
      final track = publication.track;
      if (track is! LocalAudioTrack || track.source != TrackSource.microphone) {
        continue;
      }
      if (!CommsDevicesDefaults.microphoneCaptureMatches(
        target: target,
        requestedId: track.currentOptions.deviceId,
        capturedId: isWeb ? _capturedAudioDeviceId(track) : null,
      )) {
        return true;
      }
    }
    return false;
  }

  /// Device actually capturing [track], as reported by the media engine.
  String? _capturedAudioDeviceId(LocalAudioTrack track) {
    try {
      final id = track.mediaStreamTrack.getSettings()['deviceId'];
      if (id is String && id.isNotEmpty) return id;
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'capture device read failed', err: e);
    }
    return null;
  }

  /// Puts the live capture back on the saved microphone.
  Future<void> _reconcileMicrophoneDevice() async {
    if (!isWeb || state.room?.localParticipant == null) return;
    if (!state.isAudioEnabled) return;
    try {
      await ref.read(commsDevicesProvider.notifier).refresh();
      if (!_inputNeedsReopen()) return;
      AppLog.info(
        LogEvents.commsDevices,
        message: 'microphone out of sync; reopening',
        data: <String, Object?>{'target': _microphoneDeviceId()},
      );
      await _reopenMicrophone();
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'microphone reconcile failed', err: e);
    }
  }

  void _reapplyInputAfterDeviceChange() {
    if (!_inputNeedsReopen()) return;
    AppLog.info(
      LogEvents.commsDevices,
      message: 'device change: scheduling microphone reopen',
      data: <String, Object?>{'target': _microphoneDeviceId()},
    );
    _inputReapplyDebounce?.cancel();
    _inputReapplyDebounce = Timer(const Duration(milliseconds: 400), () {
      _inputReapplyDebounce = null;
      if (!_inputNeedsReopen()) return;
      unawaited(_reopenMicrophone());
    });
  }

  /// Re-opens the microphone on the current capture device.
  ///
  /// Capture is otherwise opened once: a stream whose source disappeared stays
  /// silent for the rest of the call and remote participants stop hearing the
  /// local user, with nothing in the app re-opening it.
  Future<void> _reopenMicrophone() async {
    final local = state.room?.localParticipant;
    if (local == null) return;
    final target = _microphoneDeviceId();
    try {
      var reopened = false;
      for (final publication in local.audioTrackPublications.toList()) {
        final track = publication.track;
        if (track is! LocalAudioTrack ||
            track.source != TrackSource.microphone) {
          continue;
        }
        await track.restartTrack(microphoneCaptureOptions(deviceId: target));
        reopened = true;
      }
      if (!reopened) {
        await local.setMicrophoneEnabled(
          true,
          audioCaptureOptions: microphoneCaptureOptions(deviceId: target),
        );
      }
      AppLog.info(
        LogEvents.commsDevices,
        message: 'microphone reopened',
        data: <String, Object?>{'deviceId': target, 'restarted': reopened},
      );
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'microphone reopen failed', err: e);
    }
  }

  /// Persist + immediately apply a new microphone (live switch if publishing).
  Future<void> setAudioInputDevice(String deviceId) async {
    await ref.read(commsDevicesProvider.notifier).setAudioInput(deviceId);
    AppLog.debug(
      LogEvents.commsDevices,
      message: 'microphone selection saved',
      data: <String, Object?>{'selected': deviceId},
    );
    final local = state.room?.localParticipant;
    if (local == null) return;
    final target = deviceId == CommsDevicesDefaults.kDefaultId
        ? _microphoneDeviceId()
        : CommsDevicesDefaults.resolveLiveKitDeviceId(deviceId);
    AppLog.info(
      LogEvents.commsDevices,
      message: 'microphone device selected',
      data: <String, Object?>{'selected': deviceId, 'target': target},
    );
    try {
      var switched = false;
      for (final pub in local.audioTrackPublications.toList()) {
        final track = pub.track;
        if (track is! LocalAudioTrack ||
            track.source != TrackSource.microphone) {
          continue;
        }
        if (target != null) {
          await track.setDeviceId(target);
        } else if (track.currentOptions.deviceId != null) {
          await track.restartTrack(microphoneCaptureOptions());
        }
        switched = true;
      }
      if (!switched && state.isAudioEnabled) {
        await local.setMicrophoneEnabled(
          true,
          audioCaptureOptions: microphoneCaptureOptions(deviceId: target),
        );
      }
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'microphone switch failed', err: e);
    }
  }

  /// Pushes [top] bitrate/framerate caps to the live RTCRtpSender(s).
  Future<bool> _pushVideoSenderEncoding(
    LocalVideoTrack track,
    VideoEncoding top, {
    required bool simulcast,
  }) async {
    var updated = false;
    try {
      final senders = <rtc.RTCRtpSender?>{
        track.sender,
        for (final info in track.simulcastCodecs.values) info.sender,
      };
      final quality = _savedMediaString(
        CommsMediaConstraints.videoQualityKey,
        CommsMediaConstraints.defaultVideoQuality,
      );
      final layers = CommsMediaConstraints.cameraSimulcastEncodingsFor(
        top,
        qualityId: quality,
      );
      for (final sender in senders) {
        if (sender == null) continue;
        try {
          final params = sender.parameters;
          var encodings = params.encodings?.toList();
          if (encodings == null || encodings.isEmpty) {
            encodings = simulcast
                ? [
                    for (final layer in layers)
                      rtc.RTCRtpEncoding(
                        active: true,
                        maxBitrate: layer.maxBitrate,
                        maxFramerate: layer.maxFramerate,
                      ),
                  ]
                : [
                    rtc.RTCRtpEncoding(
                      active: true,
                      maxBitrate: top.maxBitrate,
                      maxFramerate: top.maxFramerate,
                    ),
                  ];
          } else if (encodings.length == 1 || !simulcast) {
            encodings[0].maxBitrate = top.maxBitrate;
            encodings[0].maxFramerate = top.maxFramerate;
          } else {
            for (var i = 0; i < encodings.length; i++) {
              final layer = layers[i < 2 ? i : 2];
              encodings[i].maxBitrate = layer.maxBitrate;
              encodings[i].maxFramerate = layer.maxFramerate;
            }
          }
          params.encodings = encodings;
          if (await sender.setParameters(params)) updated = true;
        } catch (e) {
          AppLog.warn(LogEvents.commsDevices, message: 'sender encoding push failed', err: e);
        }
      }
      if (updated) {
        final fps = top.maxFramerate;
        track.lastPublishOptions = simulcast
            ? VideoPublishOptions(
                simulcast: true,
                videoCodec: 'vp8',
                videoEncoding: top,
                videoSimulcastLayers:
                    CommsMediaConstraints.cameraSimulcastLayersFor(
                      quality,
                      fps,
                    ),
                degradationPreference: DegradationPreference.maintainFramerate,
              )
            : VideoPublishOptions(
                simulcast: false,
                videoCodec: 'vp8',
                videoEncoding: top,
                degradationPreference: DegradationPreference.maintainFramerate,
              );
      }
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'sender encoding push failed', err: e);
    }
    return updated;
  }

  /// Live-applies the persisted camera quality + fps by restarting the
  /// active camera track. No-op when not publishing video.
  Future<void> applyVideoSettingsLive() async {
    final local = state.room?.localParticipant;
    if (local == null || !state.isVideoEnabled) {
      CommsMediaConstraints.debugCommsMedia(
        'apply video settings: skipped (not publishing camera)',
      );
      return;
    }
    final options = _cameraCaptureOptions();
    final params = options.params;
    CommsMediaConstraints.debugCommsMedia(
      'apply video settings: '
      '${params.dimensions.width}x${params.dimensions.height} '
      'fps=${params.encoding?.maxFramerate} '
      'bitrate=${params.encoding?.maxBitrate}',
    );
    try {
      final cameraTrack = _activeCameraTrack(local);
      if (cameraTrack == null) {
        await local.setCameraEnabled(false);
        await local.setCameraEnabled(true, cameraCaptureOptions: options);
        final fresh = _activeCameraTrack(local);
        if (fresh != null && params.encoding != null) {
          await _pushVideoSenderEncoding(
            fresh,
            params.encoding!,
            simulcast: true,
          );
        }
        return;
      }
      await cameraTrack.restartTrack(options);
      await cameraTrack.replaceTrackForMultiCodecSimulcast(
        cameraTrack.mediaStreamTrack,
      );
      if (params.encoding != null) {
        await _pushVideoSenderEncoding(
          cameraTrack,
          params.encoding!,
          simulcast: true,
        );
      }
      CommsMediaConstraints.debugCommsMedia(
        'apply video settings: camera track restarted',
      );
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'video settings apply failed', err: e);
    }
  }

  /// Persist + immediately apply a new camera (live switch if publishing).
  Future<void> setVideoInputDevice(String deviceId) async {
    await ref.read(commsDevicesProvider.notifier).setVideoInput(deviceId);
    final local = state.room?.localParticipant;
    if (local == null || !state.isVideoEnabled) return;
    final target = CommsDevicesDefaults.resolveLiveKitDeviceId(deviceId);
    try {
      final cameraTrack = _activeCameraTrack(local);
      if (cameraTrack == null) {
        // No camera track yet: republish path keeps the saved quality/fps.
        await local.setCameraEnabled(false);
        await local.setCameraEnabled(
          true,
          cameraCaptureOptions: _cameraCaptureOptions().copyWith(
            deviceId: target,
          ),
        );
        final fresh = _activeCameraTrack(local);
        final encoding = _cameraCaptureOptions().params.encoding;
        if (fresh != null && encoding != null) {
          await _pushVideoSenderEncoding(fresh, encoding, simulcast: true);
        }
        return;
      }
      await _restartCameraTrack(cameraTrack, target);
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'camera switch failed', err: e);
      state = state.copyWith(
        errorMessageBuilder: () =>
            (l10n) => l10n.commsCameraAccessError,
      );
    }
  }

  /// Restarts [track] on [deviceId] (`null` = OS default) and replaces the
  /// sender track so remote participants see the new camera.
  Future<void> _restartCameraTrack(
    LocalVideoTrack track,
    String? deviceId,
  ) async {
    if (deviceId != null) {
      final fastSwitch = currentPlatform == AppPlatform.mobile;
      try {
        await track.switchCamera(deviceId, fastSwitch: fastSwitch);
        return;
      } catch (e) {
        AppLog.warn(LogEvents.commsDevices, message: 'fast camera switch failed, restarting', err: e);
      }
      await track.switchCamera(deviceId);
    } else {
      final options = _cameraCaptureOptions();
      final params = options.params;
      CommsMediaConstraints.debugCommsMedia(
        'restart camera track: deviceId=<default> '
        '${params.dimensions.width}x${params.dimensions.height} '
        'fps=${params.encoding?.maxFramerate} '
        'bitrate=${params.encoding?.maxBitrate}',
      );
      await track.restartTrack(options);
      await track.replaceTrackForMultiCodecSimulcast(track.mediaStreamTrack);
      final encoding = params.encoding;
      if (encoding != null) {
        await _pushVideoSenderEncoding(track, encoding, simulcast: true);
      }
    }
  }

  LocalVideoTrack? _activeCameraTrack(LocalParticipant local) {
    for (final pub in local.videoTrackPublications) {
      final track = pub.track;
      if (track is LocalVideoTrack && track.source == TrackSource.camera) {
        return track;
      }
    }
    return null;
  }

  /// Quickly flip to the next camera (front/back on mobile).
  /// No-op when not publishing video or with fewer than 2 cameras.
  /// Returns the newly selected device id, or null when nothing switched.
  Future<String?> switchCamera() async {
    if (state.room?.localParticipant == null || !state.isVideoEnabled) {
      return null;
    }
    List<MediaDevice> cameras;
    try {
      cameras = await Hardware.instance.videoInputs();
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'camera enumerate failed', err: e);
      return null;
    }
    final seen = <String>{};
    final ids = <String>[];
    for (final camera in cameras) {
      final id = camera.deviceId.trim();
      if (id.isEmpty ||
          id.toLowerCase() == CommsDevicesDefaults.kDefaultId ||
          !seen.add(id.toLowerCase())) {
        continue;
      }
      ids.add(id);
    }
    if (ids.length < 2) return null;

    final saved = _savedDeviceId(CommsDevicesDefaults.kVideoInputKey);
    final index = ids.indexOf(saved);
    final next = index == -1 ? ids.first : ids[(index + 1) % ids.length];
    await setVideoInputDevice(next);
    return next;
  }

  /// Persist + immediately route playout to a new output device.
  Future<void> setAudioOutputDevice(String deviceId) async {
    await ref.read(commsDevicesProvider.notifier).setAudioOutput(deviceId);
    AppLog.info(
      LogEvents.commsDevices,
      message: 'output device selected',
      data: <String, Object?>{
        'selected': deviceId,
        'resolved': _resolvedOutputDeviceId(),
      },
    );
    await applySavedAudioOutput();
  }

  /// Re-apply the saved output device to all current remote tracks.
  Future<void> applySavedAudioOutput() async {
    final room = state.room;
    if (room == null) return;
    final devices = ref.read(commsDevicesProvider);
    final saved = _savedDeviceId(CommsDevicesDefaults.kAudioOutputKey);
    final resolved = _resolvedOutputDeviceId();
    AppLog.info(
      LogEvents.commsDevices,
      message: 'applying audio output',
      data: <String, Object?>{
        'saved': saved,
        'resolved': resolved,
        'defaultOutput': devices.systemDefaultAudioOutput.id,
        'outputs': devices.audioOutputs.length,
        'remoteAudioTracks': _remoteAudioTrackCount(room),
        'outputEnabled': state.isAudioOutputEnabled,
      },
    );
    try {
      await CommsDevicesPlatform.applyAudioOutput(
        room: room,
        savedId: resolved,
      );
      _appliedOutputSignature = _outputSignature(
        ref.read(commsDevicesProvider),
      );
    } catch (e) {
      AppLog.warn(LogEvents.commsDevices, message: 'audio output apply failed', err: e);
    }
  }

  /// Saved output id, resolved to a device that routing can actually apply.
  ///
  /// `'default'` carries no device for the routing layer, and a saved device
  /// that is no longer enumerated matches nothing: both would make the route
  /// re-apply a no-op exactly when it is needed (the device went away), so the
  /// concrete OS default endpoint is used instead.
  String _resolvedOutputDeviceId() {
    final saved = _savedDeviceId(CommsDevicesDefaults.kAudioOutputKey);
    final devices = ref.read(commsDevicesProvider);
    if (saved != CommsDevicesDefaults.kDefaultId &&
        devices.audioOutputs.any((device) => device.id == saved)) {
      return saved;
    }
    final fallback = devices.systemDefaultAudioOutput.id;
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return saved;
  }

  /// Toggles remote audio output (deafen mode).
  Future<void> toggleAudioOutput() async {
    final next = !state.isAudioOutputEnabled;
    final isMutingSpeaker = !next;
    final wasMicEnabled = state.isAudioEnabled;
    final syncMic = isMuteMicWithSpeakerEnabled;

    AppLog.info(
      LogEvents.commsAudio,
      message: 'speaker output toggled',
      data: <String, Object?>{'enabled': next},
    );

    if (isMutingSpeaker) {
      // Muting the speaker (deafening).
      // Track microphone's prior state: was it already muted or enabled?
      state = state.copyWith(
        isAudioOutputEnabled: false,
        wasMicEnabledBeforeSpeakerMute: () => wasMicEnabled,
      );
      if (syncMic && wasMicEnabled) {
        await (this as CommsNotifier).setAudioEnabled(false);
      }
    } else {
      // Unmuting the speaker (undeafening).
      // If mic was already muted before speaker was muted, keep it muted.
      // If mic was enabled before speaker was muted, automatically unmute it.
      final priorMic = state.wasMicEnabledBeforeSpeakerMute;
      state = state.copyWith(
        isAudioOutputEnabled: true,
        wasMicEnabledBeforeSpeakerMute: () => null,
      );
      if (syncMic && priorMic == true) {
        await (this as CommsNotifier).setAudioEnabled(true);
      }
    }

    final room = state.room;
    if (room == null) return;

    for (final participant in room.remoteParticipants.values) {
      for (final pub in participant.audioTrackPublications) {
        final track = pub.track;
        if (track != null) {
          await _applyAudioOutputTrack(track);
        }
      }
    }
  }

  Future<void> _applyAudioOutputTrack(Track track) async {
    // Route fresh remote tracks to the saved output (web setSinkId).
    try {
      CommsDevicesPlatform.applyAudioOutputToTrack(
        track: track,
        savedOutputId: _savedDeviceId(CommsDevicesDefaults.kAudioOutputKey),
      );
    } catch (e) {
      AppLog.warn(
        LogEvents.commsDevices,
        message: 'track output route failed',
        err: e,
      );
    }
    if (track is RemoteAudioTrack) {
      await CommsAudio.applyAll(
        room: state.room,
        volumes: state.remoteVolumes,
        muted: state.localMuted,
        outputEnabled: state.isAudioOutputEnabled,
      );
    }
  }
}
