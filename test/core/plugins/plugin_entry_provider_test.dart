import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/plugin_entry_provider.dart';
import 'package:novyse/core/services/api_gateway.dart';

import '../../helpers/fake_gateway.dart';

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  test('reads the registry entry of the slug', () async {
    setApiGatewayForTesting(
      FakeGateway.always({
        'slug': 'weather',
        'name': 'Weather',
        'description': 'Forecast',
        'version': '1.2.0',
        'author': {'name': 'Novyse'},
        'capabilities': ['state'],
      }),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final entry = await container.read(pluginEntryProvider('weather').future);

    expect(entry?.slug, 'weather');
    expect(entry?.name, 'Weather');
    expect(entry?.version, '1.2.0');
    expect(entry?.author.name, 'Novyse');
  });

  test('returns null when the registry rejects the request', () async {
    setApiGatewayForTesting(FakeGateway.failure());
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final entry = await container.read(pluginEntryProvider('missing').future);

    expect(entry, isNull);
  });

  test('returns null when the gateway is offline', () async {
    setApiGatewayForTesting(FakeGateway.offline());
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final entry = await container.read(pluginEntryProvider('offline').future);

    expect(entry, isNull);
  });
}
