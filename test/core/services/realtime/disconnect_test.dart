import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/realtime/disconnect.dart';

void main() {
  group('classifyDisconnect', () {
    test('routes session-invalidating codes back to sign in', () {
      expect(classifyDisconnect(3510), DisconnectReaction.signInAgain);
      expect(classifyDisconnect(3511), DisconnectReaction.signInAgain);
      expect(sessionInvalidatingDisconnectCodes, {3510, 3511});
    });

    test('reconnects with a fresh token on an invalid token', () {
      expect(
        classifyDisconnect(disconnectInvalidToken),
        DisconnectReaction.reconnectWithFreshToken,
      );
    });

    test('reconnects after a server shutdown', () {
      expect(
        classifyDisconnect(disconnectServerShutdown),
        DisconnectReaction.reconnectAfterShutdown,
      );
    });

    test('leaves temporary codes to the SDK', () {
      expect(classifyDisconnect(3000), DisconnectReaction.sdkHandles);
      expect(classifyDisconnect(0), DisconnectReaction.sdkHandles);
      expect(classifyDisconnect(9999), DisconnectReaction.sdkHandles);
    });
  });
}
