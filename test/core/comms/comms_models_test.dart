import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_models.dart';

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
  });
}
