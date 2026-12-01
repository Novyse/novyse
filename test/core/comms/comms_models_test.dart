import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';
import 'package:novyse/core/plugins/models/plugin_entry.dart';

ActivityInstance _activity({int seq = 1}) => ActivityInstance(
  instanceId: 'inst-1',
  slug: 'paint',
  version: '1.0.0',
  startedBy: 'u1_s1',
  startedAt: 0,
  seq: seq,
  truncated: false,
  bundle: const PluginBundle(
    downloadUrl: '',
    entryUrl: '',
    sha256: '',
    sizeBytes: 0,
    capabilities: [],
    channels: [],
    manifestUrl: '',
  ),
  events: const [],
);

void main() {
  group('extractUserUUID', () {
    test('returns an empty string for an empty identity', () {
      expect(extractUserUUID(''), '');
    });

    test('returns the plain identity when there is no session suffix', () {
      expect(extractUserUUID('user-1'), 'user-1');
    });

    test('drops the session id after the first underscore', () {
      expect(extractUserUUID('user-1_session-9'), 'user-1');
      expect(extractUserUUID('user-1_s_9'), 'user-1');
    });
  });

  group('CommsTileItem', () {
    test('is an activity tile only with an activity attached', () {
      expect(
        const CommsTileItem(id: 'u1', userUUID: 'u1').isActivity,
        isFalse,
      );
      expect(
        CommsTileItem(
          id: 'act',
          userUUID: '',
          activity: _activity(),
        ).isActivity,
        isTrue,
      );
    });

    test('has no active video without a track', () {
      expect(
        const CommsTileItem(id: 'u1', userUUID: 'u1').hasActiveVideo,
        isFalse,
      );
    });

    test('compares by every rendered field', () {
      const base = CommsTileItem(id: 'u1', userUUID: 'u1');

      expect(base, const CommsTileItem(id: 'u1', userUUID: 'u1'));
      expect(base == const CommsTileItem(id: 'u2', userUUID: 'u2'), isFalse);
      expect(base == base.copyWith(effectiveVolume: 0.5), isFalse);
      expect(base == base.copyWith(isSpeaking: true), isFalse);
      expect(base == base.copyWith(isLocallyMuted: true), isFalse);
      expect(
        base.hashCode,
        const CommsTileItem(id: 'u1', userUUID: 'u1').hashCode,
      );
    });

    test('compares activity tiles by instance and sequence', () {
      final tile = CommsTileItem(
        id: 'act',
        userUUID: '',
        activity: _activity(),
      );

      expect(tile, tile.copyWith(activity: _activity()));
      expect(tile == tile.copyWith(activity: _activity(seq: 2)), isFalse);
      expect(
        tile.hashCode,
        tile.copyWith(activity: _activity()).hashCode,
      );
    });

    test('copyWith replaces only the supplied fields', () {
      const base = CommsTileItem(id: 'u1', userUUID: 'u1');
      final copy = base.copyWith(
        isScreenShare: true,
        trackSid: 'TR_1',
        isLocal: true,
      );

      expect(copy.id, 'u1');
      expect(copy.userUUID, 'u1');
      expect(copy.isScreenShare, isTrue);
      expect(copy.trackSid, 'TR_1');
      expect(copy.isLocal, isTrue);
      expect(copy.isSpeaking, isFalse);
    });
  });

  group('CommsRemoteScreenShare', () {
    test('compares by owner and track', () {
      const share = CommsRemoteScreenShare(
        ownerUUID: 'u1',
        trackSid: 'TR_1',
      );

      expect(
        share,
        const CommsRemoteScreenShare(ownerUUID: 'u1', trackSid: 'TR_1'),
      );
      expect(
        share == const CommsRemoteScreenShare(
          ownerUUID: 'u2',
          trackSid: 'TR_1',
        ),
        isFalse,
      );
      expect(
        share.hashCode,
        const CommsRemoteScreenShare(
          ownerUUID: 'u1',
          trackSid: 'TR_1',
        ).hashCode,
      );
    });
  });

  group('CommsRoomRemoteData.fromApi', () {
    test('normalizes both map shapes of the room', () {
      final dynamic room = <dynamic, dynamic>{'name': 'room'};

      final data = CommsRoomRemoteData.fromApi(room, null);

      expect(data.roomInfo, {'name': 'room'});
      expect(data.participantUserUUIDs, isEmpty);
      expect(data.screenShares, isEmpty);
      expect(data.activities, isEmpty);
    });

    test('ignores a non-map room', () {
      expect(CommsRoomRemoteData.fromApi('nope', null).roomInfo, isNull);
      expect(CommsRoomRemoteData.fromApi(null, null).roomInfo, isNull);
    });

    test('extracts and de-duplicates participant UUIDs', () {
      final data = CommsRoomRemoteData.fromApi(null, [
        {'identity': 'u1_s1'},
        {'identity': 'u1_s2'},
        {'userUUID': 'u2_session'},
        {'uuid': 'u3'},
        {'user_uuid': 'u4_x'},
        'u5_y',
        {'unknown': true},
        42,
      ]);

      expect(data.participantUserUUIDs, ['u1', 'u2', 'u3', 'u4', 'u5']);
    });

    test('reads nested participantInfo and participant identities', () {
      final data = CommsRoomRemoteData.fromApi(null, [
        {
          'participantInfo': {'identity': 'u1_s1'},
        },
        {
          'participant': {'identity': 'u2_s1'},
        },
      ]);

      expect(data.participantUserUUIDs, ['u1', 'u2']);
    });

    test('collects screen-share tracks from every supported shape', () {
      final data = CommsRoomRemoteData.fromApi(null, [
        {
          'identity': 'u1_s1',
          'tracks': [
            {'sid': 'TR_str', 'source': 'SCREEN_SHARE'},
            {'sid': 'TR_num', 'source': 3},
            {'sid': 'TR_name', 'name': 'Screen Share'},
            {'sid': 'TR_cam', 'source': 'CAMERA'},
            {'sid': 'TR_dup', 'source': 'screenShareVideo'},
            {'trackSid': 'TR_dup', 'source': 'SCREEN_SHARE'},
          ],
        },
        {
          'identity': 'u2_s1',
          'participantInfo': {
            'tracks': [
              {'track_sid': 'TR_nested', 'source': 'SCREEN_SHARE'},
            ],
          },
        },
      ]);

      expect(data.screenShares.map((s) => s.trackSid), [
        'TR_str',
        'TR_num',
        'TR_name',
        'TR_dup',
        'TR_nested',
      ]);
      expect(
        data.screenShares.first.ownerUUID,
        'u1',
      );
    });

    test('parses the running activities', () {
      final data = CommsRoomRemoteData.fromApi(
        null,
        null,
        rawActivities: [
          {'instanceId': 'inst-1', 'slug': 'paint', 'seq': 4},
          'invalid',
        ],
      );

      expect(data.activities.single.instanceId, 'inst-1');
      expect(data.activities.single.seq, 4);
    });

    test('tolerates non-list participants and activities', () {
      final data = CommsRoomRemoteData.fromApi(
        null,
        {'identity': 'u1'},
        rawActivities: 'nope',
      );

      expect(data.participantUserUUIDs, isEmpty);
      expect(data.activities, isEmpty);
    });
  });
}
