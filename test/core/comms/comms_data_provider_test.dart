import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_data_provider.dart';

void main() {
  group('comms data provider', () {
    test('sharePublicationHasTile truth table', () {
      expect(sharePublicationHasTile(videoHidden: true, muted: true), isTrue);
      expect(sharePublicationHasTile(videoHidden: true, muted: false), isTrue);
      expect(sharePublicationHasTile(videoHidden: false, muted: true), isFalse);
      expect(sharePublicationHasTile(videoHidden: false, muted: false), isTrue);
    });

    test('CommsRoomViewData copyWith and equality', () {
      const a = CommsRoomViewData(isLoading: true);
      final b = a.copyWith(isLoading: false, tiles: const []);
      expect(b.isLoading, isFalse);
      expect(b.isConnectedToThisRoom, isFalse);
      expect(a, isNot(equals(b)));
      final c = a.copyWith();
      expect(c, equals(a));
    });
  });
}
