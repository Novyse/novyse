import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/comms_state.dart';

void main() {
  group('isRoomMatch', () {
    test('requires a connection and the same chat and sub', () {
      const state = CommsState(
        connected: true,
        currentChatUUID: 'chat-1',
        currentSub: 2,
      );

      expect(state.isRoomMatch('chat-1', 2), isTrue);
      expect(state.isRoomMatch('chat-1', 0), isFalse);
      expect(state.isRoomMatch('chat-2', 2), isFalse);
    });

    test('is false while disconnected', () {
      const state = CommsState(currentChatUUID: 'chat-1', currentSub: 2);

      expect(state.isRoomMatch('chat-1', 2), isFalse);
    });
  });

  group('screen share helpers', () {
    test('reports sharing while any local track is active', () {
      expect(const CommsState().isScreenSharing, isFalse);
      expect(
        const CommsState(activeScreenShareTrackSids: {'TR_1'}).isScreenSharing,
        isTrue,
      );
    });

    test('reports hidden share videos per track', () {
      const state = CommsState(hiddenShareVideoSids: {'TR_1'});

      expect(state.isShareVideoHidden('TR_1'), isTrue);
      expect(state.isShareVideoHidden('TR_2'), isFalse);
    });
  });

  group('participantCount', () {
    test('is zero without a room', () {
      expect(const CommsState().participantCount, 0);
    });
  });

  group('copyWith', () {
    test('replaces only the supplied fields', () {
      const original = CommsState(
        connected: true,
        currentChatUUID: 'chat-1',
        currentSub: 2,
        isAudioEnabled: true,
        pinnedStreamId: 'TR_1',
      );

      final copy = original.copyWith(
        connected: false,
        isVideoEnabled: true,
        errorMessage: () => 'boom',
      );

      expect(copy.connected, isFalse);
      expect(copy.isVideoEnabled, isTrue);
      expect(copy.errorMessage, 'boom');
      expect(copy.currentChatUUID, 'chat-1');
      expect(copy.currentSub, 2);
      expect(copy.isAudioEnabled, isTrue);
      expect(copy.pinnedStreamId, 'TR_1');
    });

    test('can clear nullable fields through the function form', () {
      const original = CommsState(
        currentChatUUID: 'chat-1',
        pinnedStreamId: 'TR_1',
        fullscreenStreamId: 'TR_2',
      );

      final copy = original.copyWith(
        currentChatUUID: () => null,
        pinnedStreamId: () => null,
        fullscreenStreamId: () => null,
      );

      expect(copy.currentChatUUID, isNull);
      expect(copy.pinnedStreamId, isNull);
      expect(copy.fullscreenStreamId, isNull);
    });

    test('replaces the per-share maps', () {
      const original = CommsState();
      const config = ScreenShareConfig(mode: 'text');

      final copy = original.copyWith(
        screenShareConfigs: {'TR_1': config},
        remoteScreenShareQualities: {'TR_2': 'low'},
        remoteVolumes: {'u1': 0.5},
        localMuted: {'u1': true},
        speakingParticipants: {'u1'},
      );

      expect(copy.screenShareConfigs['TR_1'], config);
      expect(copy.remoteScreenShareQualities['TR_2'], 'low');
      expect(copy.remoteVolumes['u1'], 0.5);
      expect(copy.localMuted['u1'], isTrue);
      expect(copy.speakingParticipants, {'u1'});
    });
  });
}
