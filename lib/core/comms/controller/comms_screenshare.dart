part of '../comms_controller.dart';

/// Local screen-share publish / unpublish.
///
/// Video and audio have separate lives (separate tracks, separate captures),
/// so changing source or quality never touches the audio.
mixin CommsScreenshareMixin
    on Notifier<CommsState>, CommsMediaSettingsMixin, CommsDevicesLiveMixin {
  /// Live screen-audio sessions by video publication SID.
  final Map<String, rtc.ScreenAudioTrack> _shareAudioSessions = {};

  /// Starts screen sharing from an explicit per-share config.
  /// Supports multiple concurrent shares. Returns the video publication SID.
  /// [audioTarget] is null for no audio, and always null on the web.
  Future<String?> startScreenShare({
    String? sourceId,
    required ScreenShareConfig config,
    bool captureScreenAudio = true,
    ScreenShareAudioTarget? audioTarget,
  }) async {
    final room = state.room;
    if (room?.localParticipant == null) return null;

    if (CommsScreenshareAndroid.isAndroid) {
      final ready = await CommsScreenshareAndroid.ensureProjectionReady();
      if (!ready) return null;
    }

    // Desktop audio is its own capture: asking getDisplayMedia would publish
    // the same sound twice.
    final wantAudio = captureScreenAudio && !ShareAudio.isSupported;

    try {
      final captureOptions = config.captureOptions(
        sourceId: sourceId,
        captureScreenAudio: wantAudio,
      );
      final params = captureOptions.params;
      CommsMediaConstraints.debugCommsMedia(
        'start screen share: mode=${config.mode} '
        'sourceId=${sourceId ?? '<os-picker>'} '
        '${params.dimensions.width}x${params.dimensions.height} '
        'fps=${params.encoding?.maxFramerate} '
        'bitrate=${params.encoding?.maxBitrate} audio=$wantAudio '
        'target=${audioTarget ?? 'none'}',
      );
      final tracks = await LocalVideoTrack.createScreenShareTracksWithAudio(
        captureOptions,
      );
      final videoTracks = tracks.whereType<LocalVideoTrack>().toList();
      final audioTracks = tracks.whereType<LocalAudioTrack>().toList();
      if (videoTracks.isEmpty) {
        for (final t in tracks) {
          try {
            await t.stop();
          } catch (_) {}
        }
        if (state.activeScreenShareTrackSids.isEmpty) {
          await CommsScreenshareAndroid.teardownProjectionService();
        }
        return null;
      }
      return await _publishShareTracks(
        videoTrack: videoTracks.first,
        audioTracks: audioTracks,
        config: config,
        sourceId: sourceId,
        captureScreenAudio: wantAudio,
        audioTarget: audioTarget,
      );
    } catch (e) {
      debugPrint('[CommsController] Screen share failed or cancelled: $e');
      if (state.activeScreenShareTrackSids.isEmpty) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
      return null;
    }
  }

  /// Publishes tracks already captured in the setup menu (native-picker flow:
  /// the OS picker ran there, so the tracks must be reused, never recreated).
  /// On desktop custom-picker flow the captured preview tracks are also reused,
  /// and [sourceId] identifies the desktop source they were captured from.
  /// Returns the video publication SID.
  Future<String?> publishPreviewShare({
    required LocalVideoTrack videoTrack,
    List<LocalAudioTrack> audioTracks = const [],
    required ScreenShareConfig config,
    bool captureScreenAudio = true,
    String? sourceId,
    ScreenShareAudioTarget? audioTarget,
  }) async {
    if (state.room?.localParticipant == null) return null;
    try {
      return await _publishShareTracks(
        videoTrack: videoTrack,
        audioTracks: audioTracks,
        config: config,
        sourceId: sourceId,
        captureScreenAudio: captureScreenAudio && !ShareAudio.isSupported,
        audioTarget: audioTarget,
      );
    } catch (e) {
      debugPrint('[CommsController] Preview share publish failed: $e');
      return null;
    }
  }

  Future<String?> _publishShareTracks({
    required LocalVideoTrack videoTrack,
    required List<LocalAudioTrack> audioTracks,
    required ScreenShareConfig config,
    required String? sourceId,
    required bool captureScreenAudio,
    ScreenShareAudioTarget? audioTarget,
  }) async {
    final local = state.room!.localParticipant!;
    int? sourceWidth;
    int? sourceHeight;
    try {
      final settings = videoTrack.mediaStreamTrack.getSettings();
      if (settings['width'] is int && (settings['width'] as int) > 0) {
        sourceWidth = settings['width'] as int;
      }
      if (settings['height'] is int && (settings['height'] as int) > 0) {
        sourceHeight = settings['height'] as int;
      }
    } catch (_) {}

    final resolvedCapture = config.captureOptions(
      sourceId: sourceId,
      captureScreenAudio: captureScreenAudio,
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
    );
    videoTrack.currentOptions = resolvedCapture;
    try {
      await videoTrack.mediaStreamTrack.applyConstraints({
        'width': resolvedCapture.params.dimensions.width,
        'height': resolvedCapture.params.dimensions.height,
        'frameRate': resolvedCapture.maxFrameRate,
      });
    } catch (_) {}

    final params = config.resolveParams(
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
    );
    debugPrint(
      '[CommsMedia] publish share: mode=${config.mode} '
      '${params.dimensions.width}x${params.dimensions.height} '
      'fps=${params.encoding?.maxFramerate} '
      'bitrate=${params.encoding?.maxBitrate} audio=$captureScreenAudio '
      'target=${audioTarget ?? 'none'}',
    );
    final pub = await local.publishVideoTrack(
      videoTrack,
      publishOptions: config.publishOptions(
        sourceWidth: sourceWidth,
        sourceHeight: sourceHeight,
      ),
    );
    final videoSid = pub.sid;

    // Web: the audio came with the capture, exactly as before.
    String? audioSid;
    if (captureScreenAudio) {
      for (final audio in audioTracks) {
        final audioPub = await local.publishAudioTrack(
          audio,
          publishOptions: const AudioPublishOptions(
            encoding: AudioEncoding.presetMusicHighQualityStereo,
          ),
        );
        audioSid ??= audioPub.sid;
      }
    } else {
      for (final audio in audioTracks) {
        try {
          await audio.mediaStreamTrack.stop();
        } catch (_) {}
      }
    }

    state = state.copyWith(
      activeScreenShareTrackSids: {
        ...state.activeScreenShareTrackSids,
        videoSid,
      },
      screenShareAudioSids: audioSid == null
          ? state.screenShareAudioSids
          : {...state.screenShareAudioSids, videoSid: audioSid},
      screenShareSourceIds: sourceId == null
          ? state.screenShareSourceIds
          : {...state.screenShareSourceIds, videoSid: sourceId},
      screenShareConfigs: {...state.screenShareConfigs, videoSid: config},
      hiddenShareVideoSids: {...state.hiddenShareVideoSids, videoSid},
    );

    if (audioTarget != null) {
      final started = await _startShareAudio(videoSid, audioTarget);
      if (!started) {
        debugPrint(
          '[CommsController] Screen share published without audio: '
          'target $audioTarget was refused',
        );
      }
    }

    debugPrint(
      '[CommsMedia] screen share published: videoSid=$videoSid '
      'audioSid=${state.screenShareAudioSids[videoSid]}',
    );
    return videoSid;
  }

  /// Starts, publishes and remembers the audio track of one share.
  Future<bool> _startShareAudio(
    String videoSid,
    ScreenShareAudioTarget target,
  ) async {
    final local = state.room?.localParticipant;
    if (local == null) return false;

    // The audio SDK captures into this track; WebRTC only carries it.
    final session = await ShareAudio.start(target);
    if (session == null) return false;

    try {
      // The constructor is internal because livekit_client builds these, not
      // the app: same shape as createScreenShareTracksWithAudio.
      // ignore: invalid_use_of_internal_member
      final track = LocalAudioTrack(
        TrackSource.screenShareAudio,
        session.stream,
        session.track,
        const AudioCaptureOptions(),
      );
      final pub = await local.publishAudioTrack(
        track,
        // Music and video: DTX would chop quiet passages.
        publishOptions: const AudioPublishOptions(
          encoding: AudioEncoding.presetMusicHighQualityStereo,
          dtx: false,
        ),
      );
      _shareAudioSessions[videoSid] = session;
      state = state.copyWith(
        screenShareAudioSids: {
          ...state.screenShareAudioSids,
          videoSid: pub.sid,
        },
        screenShareAudioTargets: {
          ...state.screenShareAudioTargets,
          videoSid: target,
        },
      );
      return true;
    } catch (e) {
      debugPrint('[CommsController] Failed to publish share audio: $e');
      await ShareAudio.stop(session);
      return false;
    }
  }

  /// Stops one share's audio: unpublish, then release the capture.
  Future<void> _stopShareAudio(String videoSid) async {
    final local = state.room?.localParticipant;
    final audioSid = state.screenShareAudioSids[videoSid];
    if (audioSid != null && local != null) {
      try {
        final audioPub = local.audioTrackPublications
            .where((p) => p.sid == audioSid)
            .firstOrNull;
        await audioPub?.track?.stop();
        await local.removePublishedTrack(audioSid);
      } catch (e) {
        debugPrint('[CommsController] Error stopping share audio: $e');
      }
    }
    final session = _shareAudioSessions.remove(videoSid);
    await ShareAudio.stop(session);

    final audioSids = Map<String, String>.from(state.screenShareAudioSids)
      ..remove(videoSid);
    final targets = Map<String, ScreenShareAudioTarget>.from(
      state.screenShareAudioTargets,
    )..remove(videoSid);
    state = state.copyWith(
      screenShareAudioSids: audioSids,
      screenShareAudioTargets: targets,
    );
  }

  /// Desktop only (needs an explicit source id).
  ///
  /// Only the video restarts: its audio keeps playing, which is the whole point
  /// of the separate track.
  Future<bool> switchScreenShareSource(
    String trackSid,
    String newSourceId,
  ) async {
    final local = state.room?.localParticipant;
    if (local == null) return false;
    LocalVideoTrack? track;
    for (final pub in local.videoTrackPublications) {
      if (pub.sid == trackSid && pub.track is LocalVideoTrack) {
        track = pub.track as LocalVideoTrack;
      }
    }
    if (track == null || track.source != TrackSource.screenShareVideo) {
      return false;
    }
    final config =
        state.screenShareConfigs[trackSid] ?? const ScreenShareConfig();
    try {
      await track.restartTrack(
        config.captureOptions(sourceId: newSourceId, captureScreenAudio: false),
      );
      await track.replaceTrackForMultiCodecSimulcast(track.mediaStreamTrack);
      state = state.copyWith(
        screenShareSourceIds: {
          ...state.screenShareSourceIds,
          trackSid: newSourceId,
        },
      );
      return true;
    } catch (e) {
      debugPrint('[CommsController] Failed to switch share source: $e');
      return false;
    }
  }

  /// Toggles the audio of one active share.
  ///
  /// Turning off unpublishes and releases the capture immediately. Turning on
  /// needs a target: the caller passes the one chosen in the menu, or the app
  /// reuses the last one for that share.
  Future<bool> setScreenShareAudio(
    String trackSid,
    bool enabled, {
    ScreenShareAudioTarget? target,
  }) async {
    if (state.room?.localParticipant == null) return false;
    if (!enabled) {
      if (!state.screenShareAudioSids.containsKey(trackSid)) return true;
      await _stopShareAudio(trackSid);
      return true;
    }
    if (state.screenShareAudioSids.containsKey(trackSid)) return true;
    final chosen = target ?? state.screenShareAudioTargets[trackSid];
    if (chosen == null) return false;
    return _startShareAudio(trackSid, chosen);
  }

  /// Stops a specific local screen share by its track SID.
  /// If trackSid is null and there are active shares, stops the first one.
  Future<void> stopScreenShare([String? trackSid]) async {
    final room = state.room;
    final localParticipant = room?.localParticipant;
    if (localParticipant == null) {
      if (state.activeScreenShareTrackSids.isEmpty) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
      return;
    }

    final targetSid = trackSid ?? state.activeScreenShareTrackSids.firstOrNull;
    if (targetSid == null) {
      if (state.activeScreenShareTrackSids.isEmpty) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
      return;
    }

    try {
      final publication = localParticipant.videoTrackPublications
          .where((p) => p.sid == targetSid)
          .firstOrNull;

      if (publication != null && publication.track != null) {
        final track = publication.track!;
        await track.stop();
        await localParticipant.removePublishedTrack(targetSid);
      } else {
        await localParticipant.setScreenShareEnabled(false);
      }

      // Stop this share's audio, web or desktop, before forgetting the SID.
      await _stopShareAudio(targetSid);

      final updatedSids = Set<String>.from(state.activeScreenShareTrackSids)
        ..remove(targetSid);
      final updatedSourceIds = Map<String, String>.from(
        state.screenShareSourceIds,
      )..remove(targetSid);
      final updatedConfigs = Map<String, ScreenShareConfig>.from(
        state.screenShareConfigs,
      )..remove(targetSid);
      final updatedHidden = Set<String>.from(state.hiddenShareVideoSids)
        ..remove(targetSid);
      state = state.copyWith(
        activeScreenShareTrackSids: updatedSids,
        screenShareSourceIds: updatedSourceIds,
        screenShareConfigs: updatedConfigs,
        hiddenShareVideoSids: updatedHidden,
      );

      if (state.pinnedStreamId == screenShareTileId(targetSid)) {
        state = state.copyWith(pinnedStreamId: () => null);
      }
      if (state.fullscreenStreamId == screenShareTileId(targetSid)) {
        state = state.copyWith(fullscreenStreamId: () => null);
      }

      if (updatedSids.isEmpty) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
    } catch (e) {
      debugPrint('[CommsController] Error stopping screen share: $e');
      if (state.activeScreenShareTrackSids.isEmpty) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
    }
  }

  /// Locates the [RemoteTrackPublication] corresponding to [trackSid], if available.
  RemoteTrackPublication? findRemoteTrackPublication(String trackSid) {
    final room = state.room;
    if (room == null) return null;
    for (final participant in room.remoteParticipants.values) {
      for (final pub in participant.videoTrackPublications) {
        if (pub.sid == trackSid) return pub;
      }
    }
    return null;
  }

  /// Shows or hides the video of the screen share [trackSid] on this client.
  Future<void> setShareVideoHidden(String trackSid, bool hidden) async {
    if (state.isShareVideoHidden(trackSid) == hidden) return;

    void updateHidden(bool value) {
      state = state.copyWith(
        hiddenShareVideoSids: value
            ? {...state.hiddenShareVideoSids, trackSid}
            : (Set<String>.from(state.hiddenShareVideoSids)..remove(trackSid)),
      );
    }

    if (hidden) updateHidden(true);

    final pub = findRemoteTrackPublication(trackSid);
    if (pub != null) {
      try {
        if (hidden) {
          await pub.unsubscribe();
        } else {
          await pub.subscribe();
        }
      } catch (e) {
        debugPrint('[CommsController] Failed to toggle share video: $e');
      }
    }

    if (!hidden) {
      for (var attempt = 0; attempt < 40; attempt++) {
        if (pub == null || pub.track != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      updateHidden(false);
    }
  }

  /// Adjusts subscribed quality for remote screen share track [trackSid].
  /// [quality] may be 'auto', 'high', 'medium', or 'low'.
  Future<void> setRemoteScreenShareQuality(
    String trackSid,
    String quality,
  ) async {
    final pub = findRemoteTrackPublication(trackSid);
    if (pub != null) {
      final vq = switch (quality) {
        'low' => VideoQuality.LOW,
        'medium' => VideoQuality.MEDIUM,
        _ => VideoQuality.HIGH,
      };
      try {
        await pub.setVideoQuality(vq);
      } catch (e) {
        debugPrint('[CommsController] Failed to set remote video quality: $e');
      }
    }
    state = state.copyWith(
      remoteScreenShareQualities: {
        ...state.remoteScreenShareQualities,
        trackSid: quality,
      },
    );
  }
}
