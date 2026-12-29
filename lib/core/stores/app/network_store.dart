import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';

import '../status/status_store.dart';
// State

/// Immutable snapshot of the pure network & sync infrastructure state.
class NetworkState {
  const NetworkState({
    this.isConnected = false,
    this.connectionType = const [],
    this.isSynced = false,
  });

  final bool isConnected;
  final List<ConnectivityResult> connectionType;
  final bool isSynced;

  NetworkState copyWith({
    bool? isConnected,
    List<ConnectivityResult>? connectionType,
    bool? isSynced,
  }) {
    return NetworkState(
      isConnected: isConnected ?? this.isConnected,
      connectionType: connectionType ?? this.connectionType,
      isSynced: isSynced ?? this.isSynced,
    );
  }
}

// Notifier

/// Riverpod [Notifier] that manages network & sync state.
class NetworkNotifier extends Notifier<NetworkState> {
  bool _initialized = false;
  bool? _lastConnected;

  @override
  NetworkState build() {
    if (!_initialized) {
      _initialized = true;
      _init();
    }
    return const NetworkState();
  }

  void _init() {
    Connectivity().onConnectivityChanged.listen(_apply);
    Connectivity().checkConnectivity().then(_apply);
  }

  /// Applies a connectivity change and records it once per actual transition.
  void _apply(List<ConnectivityResult> results) {
    final connected =
        results.isNotEmpty && !results.contains(ConnectivityResult.none);

    if (_lastConnected != connected) {
      _lastConnected = connected;
      AppLog.info(
        LogEvents.netState,
        data: <String, Object?>{
          'state': connected ? 'online' : 'offline',
          'count': results.length,
        },
      );
    }

    state = state.copyWith(isConnected: connected, connectionType: results);
    ref.read(statusProvider.notifier).setOffline(!connected);
  }

  void setSynced(bool synced) => state = state.copyWith(isSynced: synced);
}

// Provider

/// Global provider for [NetworkNotifier].
final networkProvider = NotifierProvider<NetworkNotifier, NetworkState>(
  NetworkNotifier.new,
);
