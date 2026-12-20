import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_models.dart';
import 'package:novyse/core/plugins/models/activity_instance.dart';

void main() {
  group('comms models', () {
    test('extractUserUUID', () {
      expect(extractUserUUID(''), '');
      expect(extractUserUUID('abc'), 'abc');
      expect(extractUserUUID('abc_session1'), 'abc');
    });

    test('screenShareTileId', () {
      expect(screenShareTileId('sid1'), 'share:sid1');
    });

    test('CommsRoomRemoteData.fromApi parses participants and shares', () {
      final data = CommsRoomRemoteData.fromApi(
        {'id': 'r1'},
        [
          {
            'identity': 'user1_sess',
            'tracks': [
              {'sid': 't1', 'source': 'SCREEN_SHARE'},
              {'sid': 't2', 'source': 1},
            ],
          },
          'user2',
        ],
        rawActivities: [
          // minimal activity payload; ActivityInstance.fromJson may require fields
        ],
      );
      expect(data.roomInfo, isNotNull);
      expect(data.participantUserUUIDs, contains('user1'));
      expect(data.participantUserUUIDs, contains('user2'));
      expect(data.screenShares.map((s) => s.trackSid), contains('t1'));
      expect(data.screenShares.map((s) => s.trackSid), isNot(contains('t2')));
    });

    test('CommsTileItem.copyWith keeps or replaces every field', () {
      const base = CommsTileItem(id: 't1', userUUID: 'u1');

      final same = base.copyWith();
      expect(same, base);
      expect(identical(same, base), isFalse);

      final changed = base.copyWith(
        id: 't2',
        userUUID: 'u2',
        isScreenShare: true,
        isLocal: true,
        trackSid: 'sid-1',
        isSpeaking: true,
        isRemoteMuted: true,
        isLocallyMuted: true,
        effectiveVolume: 0.5,
      );
      expect(changed.id, 't2');
      expect(changed.userUUID, 'u2');
      expect(changed.isScreenShare, isTrue);
      expect(changed.isLocal, isTrue);
      expect(changed.trackSid, 'sid-1');
      expect(changed.isSpeaking, isTrue);
      expect(changed.isRemoteMuted, isTrue);
      expect(changed.isLocallyMuted, isTrue);
      expect(changed.effectiveVolume, 0.5);
    });

    test('CommsTileItem equality covers fields, activity and hashCode', () {
      const a = CommsTileItem(id: 't1', userUUID: 'u1');
      const b = CommsTileItem(id: 't1', userUUID: 'u1');
      const c = CommsTileItem(id: 't2', userUUID: 'u1');

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(a == Object(), isFalse);

      final activity = ActivityInstance.fromJson({
        'instanceId': 'inst-1',
        'slug': 'paint',
        'seq': 3,
      });
      final withActivity = CommsTileItem(
        id: 't1',
        userUUID: 'u1',
        activity: activity,
      );
      final sameActivity = CommsTileItem(
        id: 't1',
        userUUID: 'u1',
        activity: activity,
      );
      final nextActivity = CommsTileItem(
        id: 't1',
        userUUID: 'u1',
        activity: activity.copyWith(seq: 4),
      );

      expect(withActivity, sameActivity);
      expect(withActivity.hashCode, sameActivity.hashCode);
      expect(withActivity, isNot(nextActivity));
      expect(withActivity.isActivity, isTrue);
    });

    test('CommsRemoteScreenShare compares owner and track', () {
      const a = CommsRemoteScreenShare(ownerUUID: 'u1', trackSid: 's1');
      const b = CommsRemoteScreenShare(ownerUUID: 'u1', trackSid: 's1');
      const c = CommsRemoteScreenShare(ownerUUID: 'u2', trackSid: 's1');

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
    });

    test('fromApi accepts dynamic rooms, nested participants and activities', () {
      final rawRoom = <dynamic, dynamic>{'id': 'r1'};
      final data = CommsRoomRemoteData.fromApi(
        rawRoom,
        [
          {
            'participantInfo': {
              'identity': 'nestedUser',
              'tracks': [
                {'trackSid': 'n1', 'source': 3},
              ],
            },
          },
          {
            'participant': {'userUUID': 'deepUser'},
            'tracks': [
              {'id': 'd1', 'name': 'Screen Share'},
            ],
          },
        ],
        rawActivities: [
          'not-a-map',
          {'instanceId': 'i1', 'slug': 'paint', 'seq': 2},
        ],
      );

      expect(data.roomInfo, {'id': 'r1'});
      expect(
        data.participantUserUUIDs,
        containsAll(<String>['nestedUser', 'deepUser']),
      );
      expect(
        data.screenShares.map((s) => s.trackSid).toSet(),
        <String>{'n1', 'd1'},
      );
      expect(data.activities.single.instanceId, 'i1');
    });
  });
}
