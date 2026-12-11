import 'package:flutter_webrtc/flutter_webrtc.dart'
    show ScreenAudioTrack, createScreenAudioTrack;
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse_audio/novyse_audio.dart';

// Re-exported: the comms controller and the UI work with these types and
// should not depend on the audio plugin directly.
export 'package:novyse_audio/novyse_audio.dart'
    show
        ScreenShareAudioApp,
        ScreenShareAudioCapabilities,
        ScreenShareAudioTarget,
        ScreenShareAudioTargetKind;

/// Screen-share audio policy: what to capture from the share the user chose.
///
/// The capture lives in the audio SDK, the WebRTC fork only builds the track.
abstract final class ShareAudio {
  /// Desktop only: the web goes through the browser's own getDisplayMedia
  /// audio, mobile cannot capture other applications at all.
  static bool get isSupported => isDesktop;

  /// Whether a share can carry audio at all: on the web the browser captures
  /// it (native WebRTC), everywhere else the SDK does.
  static bool get isAvailable => isSupported || isWeb;

  static const ScreenShareAudioCapabilities _unavailable =
      ScreenShareAudioCapabilities(
    note: 'screen audio is only available on desktop',
  );

  static Future<ScreenShareAudioCapabilities> capabilities() {
    if (!isSupported) return Future.value(_unavailable);
    return NovyseScreenAudio.capabilities();
  }

  /// Applications playing right now, this one excluded.
  static Future<List<ScreenShareAudioApp>> apps() {
    if (!isSupported) return Future.value(const []);
    return NovyseScreenAudio.apps();
  }

  /// The target implied by the video source the user picked: a display is
  /// "everything except us", a window is its own application (resolved by the
  /// platform from [sourceId], or given explicitly as [appId]).
  static ScreenShareAudioTarget? targetFor({
    required ScreenShareType type,
    String? sourceId,
    String? appId,
  }) {
    if (!isSupported) return null;
    if (appId != null) return ScreenShareAudioTarget.app(appId);
    if (type == ScreenShareType.screen || sourceId == null) {
      return const ScreenShareAudioTarget.desktop();
    }
    return ScreenShareAudioTarget.window(sourceId);
  }

  /// Creates the track and starts the capture into it. Null means "no audio":
  /// the platform refused the target and the share goes on without it.
  static Future<ScreenAudioTrack?> start(ScreenShareAudioTarget? target) async {
    if (target == null || !isSupported) return null;
    ScreenAudioTrack? track;
    try {
      track = await createScreenAudioTrack();
    } catch (e) {
      AppLog.warn(LogEvents.mediaError, message: 'share audio track creation failed', err: e);
      return null;
    }
    final started = await NovyseScreenAudio.start(
      sessionId: track.sessionId,
      target: target,
    );
    if (!started) {
      await track.release();
      return null;
    }
    return track;
  }

  /// Stops the capture, then drops the track.
  static Future<void> stop(ScreenAudioTrack? track) async {
    if (track == null) return;
    await NovyseScreenAudio.stop(track.sessionId);
    await track.release();
  }

  static bool isApplication(ScreenShareAudioTarget? target) =>
      target?.kind == ScreenShareAudioTargetKind.app;

  static bool isDesktopTarget(ScreenShareAudioTarget? target) =>
      target?.kind == ScreenShareAudioTargetKind.desktop;
}
