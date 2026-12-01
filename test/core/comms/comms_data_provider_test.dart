import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_data_provider.dart';
import 'package:novyse/core/comms/comms_models.dart';

void main() {
  group('CommsRoomViewData', () {
    test('defaults to an empty disconnected view', () {
      const data = CommsRoomViewData();

      expect(data.isConnectedToThisRoom, isFalse);
      expect(data.tiles, isEmpty);
      expect(data.isLoading, isFalse);
    });

    test('compares by connection, loading and tiles', () {
      const tile = CommsTileItem(id: 'u1', userUUID: 'u1');
      const data = CommsRoomViewData(
        isConnectedToThisRoom: true,
        tiles: [tile],
      );

      expect(
        data,
        const CommsRoomViewData(
          isConnectedToThisRoom: true,
          tiles: [CommsTileItem(id: 'u1', userUUID: 'u1')],
        ),
      );
      expect(data == data.copyWith(isLoading: true), isFalse);
      expect(data == data.copyWith(tiles: const []), isFalse);
      expect(
        data.hashCode,
        const CommsRoomViewData(
          isConnectedToThisRoom: true,
          tiles: [CommsTileItem(id: 'u1', userUUID: 'u1')],
        ).hashCode,
      );
    });

    test('copyWith replaces only the supplied fields', () {
      const base = CommsRoomViewData(isConnectedToThisRoom: true);
      final copy = base.copyWith(
        isLoading: true,
        tiles: const [CommsTileItem(id: 'u1', userUUID: 'u1')],
      );

      expect(copy.isConnectedToThisRoom, isTrue);
      expect(copy.isLoading, isTrue);
      expect(copy.tiles, hasLength(1));
    });
  });

  group('sharePublicationHasTile', () {
    test('keeps a share that is not muted', () {
      expect(
        sharePublicationHasTile(videoHidden: false, muted: false),
        isTrue,
      );
    });

    test('keeps a hidden share so it can be restored', () {
      expect(
        sharePublicationHasTile(videoHidden: true, muted: true),
        isTrue,
      );
    });

    test('drops a muted share that is not hidden', () {
      expect(
        sharePublicationHasTile(videoHidden: false, muted: true),
        isFalse,
      );
    });
  });
}
