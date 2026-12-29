import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart';
import 'package:novyse/core/comms/audio/audio_filter.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/comms/comms_audio.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_device.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_platform.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/comms/devices/comms_screenshare_android.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/notifications/comms_notification_service.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/sounds/sound_player.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse_audio/novyse_audio.dart';

part 'controller/comms_connection.dart';
part 'controller/comms_devices_live.dart';
part 'controller/comms_local_media.dart';
part 'controller/comms_media_settings.dart';
part 'controller/comms_screenshare.dart';
part 'controller/comms_view_state.dart';
part 'controller/comms_volumes.dart';

/// Riverpod Notifier managing the LiveKit Room connection and audio/video controls.
class CommsNotifier extends Notifier<CommsState>
    with
        CommsMediaSettingsMixin,
        CommsDevicesLiveMixin,
        CommsScreenshareMixin,
        CommsViewStateMixin,
        CommsVolumesMixin,
        CommsLocalMediaMixin,
        CommsConnectionMixin {
  @override
  bool _isDisposed = false;

  /// Settings key holding the persisted per-member linear volumes.
  static const volumesSettingsKey = 'comms.remoteVolumes';
  static const maxPersistedVolumes = 200;
  static const volumesPersistDebounce = Duration(milliseconds: 500);

  /// Settings key for auto-muting microphone when speaker is muted.
  static const muteMicWithSpeakerSettingsKey = 'comms.muteMicWithSpeaker';

  @override
  CommsState build() {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _volumesPersistDebounce?.cancel();
      _volumesPersistDebounce = null;
      _unwatchDevices();
      unawaited(leave());
    });
    ref.listen<Map<String, Object?>>(settingsControllerProvider, (prev, next) {
      _hydrateVolumes(next);
      if (prev?[AudioFilter.modeKey] != next[AudioFilter.modeKey] ||
          AudioFilter.filtersChanged(prev, next)) {
        AppLog.debug(LogEvents.settingsSync, message: 'audio filter settings changed', data: <String, Object?>{'count': AudioFilter.changedKeys(prev, next).length});
        unawaited(applyAudioFilterSetting());
      }
      if (prev?[CommsMediaConstraints.echoCancellationKey] !=
          next[CommsMediaConstraints.echoCancellationKey]) {
        unawaited(_reopenMicrophone());
      }
    });
    ref.listen<ChatListState>(chatListProvider, (prev, next) {
      if (state.connected) {
        syncCommsNotification();
      }
    });
    Future.microtask(() {
      if (_isDisposed) return;
      try {
        _hydrateVolumes(ref.read(settingsControllerProvider));
      } catch (_) {}
    });
    return const CommsState();
  }

  /// Synchronizes the ongoing mobile notification with the current comms state.
  void syncCommsNotification() {
    if (!CommsNotificationService.isSupported) return;
    if (!state.connected || state.currentChatUUID == null) {
      unawaited(CommsNotificationService.instance.dismiss());
      return;
    }
    final chatUUID = state.currentChatUUID!;
    final sub = state.currentSub;
    String chatName = '';
    try {
      final chats = ref.read(chatListProvider).chats;
      for (final c in chats) {
        if (c.uuid == chatUUID) {
          if (sub > 0) {
            final subMap = c.subs
                .where((s) => s['id'] == sub || s['subID'] == sub)
                .firstOrNull;
            final subName = subMap?['name']?.toString().trim();
            chatName = (subName != null && subName.isNotEmpty)
                ? '${c.name} (#$subName)'
                : c.name;
          } else {
            chatName = c.name;
          }
          break;
        }
      }
    } catch (_) {}

    unawaited(
      CommsNotificationService.instance.showOrUpdate(
        chatUUID: chatUUID,
        subID: sub,
        chatName: chatName,
        participantCount: state.participantCount,
        isAudioEnabled: state.isAudioEnabled,
        isVideoEnabled: state.isVideoEnabled,
      ),
    );
  }
}

/// Global provider for vocal communications.
final commsProvider = NotifierProvider<CommsNotifier, CommsState>(
  CommsNotifier.new,
);
