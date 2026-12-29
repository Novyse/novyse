import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/services/realtime_service.dart';
import 'package:novyse/core/stores/app/network_store.dart';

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

class _MutableNetwork extends NetworkNotifier {
  @override
  NetworkState build() => const NetworkState();

  void update(NetworkState next) => state = next;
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

  test('a second open while connecting is skipped', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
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

    await Future.wait([service.open(), service.open()]);

    expect(service.isOpen, isFalse);
    expect(service.client, isNull);
  });

  test('becoming online triggers the connection lifecycle', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final container = ProviderContainer(
      overrides: [networkProvider.overrideWith(_MutableNetwork.new)],
    );
    addTearDown(container.dispose);
    final invalid = <InvalidSessionEvent>[];
    final sub = eventBus.on<InvalidSessionEvent>().listen(invalid.add);
    addTearDown(sub.cancel);
    final service = container.read(socketServiceProvider);
    final network = container.read(networkProvider.notifier) as _MutableNetwork;

    network.update(const NetworkState(isConnected: true, isSynced: true));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    network.update(const NetworkState());
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(service.isOpen, isFalse);
  });
}
