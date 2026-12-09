import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/bridge/bridge_factory.dart';
import 'package:novyse/core/plugins/bridge/bridge_protocol.dart';
import 'package:novyse/core/plugins/bridge/webview_all_bridge.dart';

void main() {
  test('builds the platform sandbox for the instance', () {
    final bridge = createPluginBridge(
      instanceId: 'tile-42',
      onRequest: (request) async => BridgeReply.success(request.id),
    );

    expect(bridge, isA<WebViewAllPluginBridge>());
    expect((bridge as WebViewAllPluginBridge).instanceId, 'tile-42');
    expect(bridge.onRequest, isNotNull);
  });

  test('forwards requests to the given handler', () async {
    final bridge = createPluginBridge(
      instanceId: 'tile-42',
      onRequest: (request) async => BridgeReply.success(request.id, 'ok'),
    );

    final reply = await bridge.onRequest(
      const BridgeRequest(id: 7, method: 'state.get'),
    );

    expect(reply.id, 7);
    expect(reply.ok, isTrue);
    expect(reply.result, 'ok');
  });
}
