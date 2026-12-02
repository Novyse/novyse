import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime_service.dart';
import 'package:novyse/core/stores/network_store.dart';

class _OfflineNetwork extends NetworkNotifier {
  @override
  NetworkState build() => const NetworkState();
}

class _OnlineNetwork extends NetworkNotifier {
  _OnlineNetwork(this.seedState);

  final NetworkState seedState;

  @override
  NetworkState build() => seedState;
}

void main() {
  test('starts closed and refuses to send', () {
    final container = ProviderContainer(
      overrides: [networkProvider.overrideWith(_OfflineNetwork.new)],
    );
    addTearDown(container.dispose);

    final service = container.read(socketServiceProvider);

    expect(service.isOpen, isFalse);
    expect(service.client, isNull);
    expect(service.send(), isNull);
  });

  test('open does nothing while the network is offline', () async {
    final container = ProviderContainer(
      overrides: [networkProvider.overrideWith(_OfflineNetwork.new)],
    );
    addTearDown(container.dispose);

    final service = container.read(socketServiceProvider);
    await service.open();

    expect(service.isOpen, isFalse);
    expect(service.client, isNull);
  });

  test('close resets the socket status even without a client', () {
    final container = ProviderContainer(
      overrides: [networkProvider.overrideWith(_OfflineNetwork.new)],
    );
    addTearDown(container.dispose);

    final service = container.read(socketServiceProvider);
    service.close();

    expect(service.isOpen, isFalse);
    expect(service.send(), isNull);
  });

  test('keeps the provider instance stable', () {
    final container = ProviderContainer(
      overrides: [networkProvider.overrideWith(_OfflineNetwork.new)],
    );
    addTearDown(container.dispose);

    expect(
      identical(
        container.read(socketServiceProvider),
        container.read(socketServiceProvider),
      ),
      isTrue,
    );
  });

  test('an online network is only a precondition, not a connection', () {
    final container = ProviderContainer(
      overrides: [
        networkProvider.overrideWith(
          () => _OnlineNetwork(
            const NetworkState(isConnected: true, isSynced: true),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final service = container.read(socketServiceProvider);

    expect(service.isOpen, isFalse);
    expect(service.send(), isNull);
  });
}
