import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/utils/platform.dart';

/// Platform branching for device routing (single place).
///
/// - Desktop (Linux/Windows/macOS): full `Hardware.selectAudioOutput`.
/// - Mobile (Android/iOS): `selectAudioOutput` unsupported on iOS, input
///   selection only via capture `deviceId`.
/// - Web: output via `RemoteAudioTrack.setSinkId`, input via `deviceId`.
abstract final class CommsDevicesPlatform {
  /// Route playout to [savedId] (`'default'` = system default).
  static Future<void> applyAudioOutput({
    required Room? room,
    required String savedId,
  }) async {
    final deviceId = CommsDevicesDefaults.resolveLiveKitDeviceId(savedId);
    if (room == null) return;

    if (isWeb) {
      if (deviceId == null) return;
      var routed = 0;
      for (final participant in room.remoteParticipants.values) {
        for (final pub in participant.audioTrackPublications) {
          final track = pub.track;
          if (track is RemoteAudioTrack) {
            try {
              track.setSinkId(deviceId);
              routed++;
            } catch (e) {
              AppLog.warn(
                LogEvents.commsDevices,
                message: 'web output route failed',
                data: <String, Object?>{
                  'trackSid': pub.sid,
                  'deviceId': deviceId,
                },
                err: e,
              );
            }
          }
        }
      }
      AppLog.debug(
        LogEvents.commsDevices,
        message: 'web output route applied',
        data: <String, Object?>{'deviceId': deviceId, 'tracks': routed},
      );
      return;
    }

    if (currentOS == AppOS.ios) {
      // iOS: no enumerator output routing; keep system routing.
      return;
    }

    // Desktop + Android: native output selection.
    if (deviceId == null) {
      AppLog.debug(
        LogEvents.commsDevices,
        message: 'output route skipped: system default',
      );
      return;
    }
    try {
      final outputs = await Hardware.instance.audioOutputs();
      final match = outputs.where((d) => d.deviceId == deviceId).firstOrNull;
      if (match == null) {
        AppLog.warn(
          LogEvents.commsDevices,
          message: 'output device not found',
          data: <String, Object?>{
            'deviceId': deviceId,
            'available': [for (final d in outputs) d.deviceId],
          },
        );
        return;
      }
      await Hardware.instance.selectAudioOutput(match);
      AppLog.info(
        LogEvents.commsDevices,
        message: 'output route applied',
        data: <String, Object?>{'deviceId': match.deviceId, 'label': match.label},
      );
    } catch (e) {
      AppLog.warn(
        LogEvents.commsDevices,
        message: 'output route failed',
        data: <String, Object?>{'deviceId': deviceId},
        err: e,
      );
    }
  }

  /// Apply output routing to a freshly subscribed remote track.
  static void applyAudioOutputToTrack({
    required Track track,
    required String savedOutputId,
  }) {
    if (currentOS != AppOS.web) return;
    final deviceId = CommsDevicesDefaults.resolveLiveKitDeviceId(savedOutputId);
    if (deviceId == null) return;
    if (track is RemoteAudioTrack) {
      try {
        track.setSinkId(deviceId);
        AppLog.debug(
          LogEvents.commsDevices,
          message: 'web track output route applied',
          data: <String, Object?>{
            'trackSid': track.sid,
            'deviceId': deviceId,
          },
        );
      } catch (e) {
        AppLog.warn(
          LogEvents.commsDevices,
          message: 'web track output route failed',
          data: <String, Object?>{
            'trackSid': track.sid,
            'deviceId': deviceId,
          },
          err: e,
        );
      }
    }
  }
}
