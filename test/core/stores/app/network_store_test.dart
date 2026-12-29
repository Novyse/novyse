import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/app/network_store.dart';

void main() {
  group('NetworkState', () {
    test('starts disconnected, unsynced and without a connection type', () {
      const state = NetworkState();

      expect(state.isConnected, isFalse);
      expect(state.isSynced, isFalse);
      expect(state.connectionType, isEmpty);
    });

    test('copyWith replaces only the supplied fields', () {
      const original = NetworkState(
        isConnected: true,
        connectionType: [ConnectivityResult.wifi],
      );

      final copy = original.copyWith(isSynced: true);

      expect(copy.isConnected, isTrue);
      expect(copy.isSynced, isTrue);
      expect(copy.connectionType, [ConnectivityResult.wifi]);
    });

    test('copyWith can change the connection type', () {
      const original = NetworkState(isConnected: true);

      final copy = original.copyWith(
        isConnected: false,
        connectionType: [ConnectivityResult.none],
      );

      expect(copy.isConnected, isFalse);
      expect(copy.connectionType, [ConnectivityResult.none]);
    });
  });
}
