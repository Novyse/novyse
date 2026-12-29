import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_state.dart';
import 'package:novyse/core/comms/devices/comms_devices_controller.dart';
import 'package:novyse/core/comms/devices/comms_devices_state.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/settings/settings_controller.dart';

import '../../../helpers/fake_gateway.dart';import '../../../helpers/fake_http.dart';import '../../../helpers/fake_room.dart';
/// `CommsNotifier.join` talks to two things: the API gateway for the token and
/// a LiveKit `Room` for the connection. Both are replaceable in tests — the
/// gateway through `setApiGatewayForTesting`, the room through the state it is
/// seeded with — so the whole lifecycle runs on the VM.
class _Comms extends CommsNotifier {
  _Comms(this.seed);

  final CommsState seed;

  @override
  CommsState build() => seed;
}

/// Device enumeration goes through `Hardware.instance`, which needs the native
/// WebRTC channel: the comms controller only reads the selection, so the
/// enumeration is replaced with a static, empty device set.
class _StubDevices extends CommsDevicesNotifier {
  @override
  CommsDevicesState build() => const CommsDevicesState();

  @override
  Stream<void> get deviceChanges => const Stream<void>.empty();

  @override
  Future<void> refresh() async {}

  @override
  Future<bool> setAudioInput(String id) async => true;

  @override
  Future<bool> setAudioOutput(String id) async => true;

  @override
  Future<bool> setVideoInput(String id) async => true;
}

class _StubSettings extends SettingsController {
  _StubSettings(this.preset);

  final Map<String, Object?> preset;
  final Map<String, Object?> written = <String, Object?>{};

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(preset);

  @override
  Future<bool> set(String settingKey, Object? value) async {
    written[settingKey] = value;
    state = <String, Object?>{...state, settingKey: value};
    return true;
  }
}

final l10n = lookupAppL10n(const Locale('en'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  tearDown(() {
    setApiGatewayForTesting(null);
    container.dispose();
  });

  ProviderContainer seed({
    CommsState state = const CommsState(),
    Map<String, Object?> settings = const <String, Object?>{},
  }) {
    final built = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(
          () => _StubSettings(settings),
        ),
        commsDevicesProvider.overrideWith(_StubDevices.new),
        commsProvider.overrideWith(() => _Comms(state)),
      ],
    );
    container = built;
    return built;
  }

  CommsState read() => container.read(commsProvider);
  CommsNotifier notifier() => container.read(commsProvider.notifier);

  String describeError() {
    final builder = read().errorMessageBuilder;
    if (builder == null) return '<none>';
    return builder(l10n);
  }


  group('join', () {
    test('is a no-op when already in that room', () async {
      final existing = FakeRoom();
      seed(
        state: CommsState(
          room: existing,
          connected: true,
          currentChatUUID: 'chat-1',
          currentSub: 2,
        ),
      );
      setApiGatewayForTesting(FakeGateway.failure());

      await notifier().join('chat-1', sub: 2);

      expect(existing.disconnectCalls, 0);
      expect(read().connected, isTrue);
      expect(read().currentChatUUID, 'chat-1');
      expect(read().currentSub, 2);
    });

    test('leaves the previous room before joining another', () async {
      final existing = FakeRoom();
      seed(
        state: CommsState(
          room: existing,
          connected: true,
          currentChatUUID: 'chat-1',
          remoteVolumes: const <String, double>{'u1_s1': 0.4},
        ),
      );
      setApiGatewayForTesting(FakeGateway.failure());

      await notifier().join('chat-2');

      expect(existing.disconnectCalls, 1);
      expect(read().connected, isFalse);
      expect(read().currentChatUUID, 'chat-2');
      expect(
        read().remoteVolumes,
        <String, double>{'u1_s1': 0.4},
        reason: 'volumes survive a room change',
      );
    });

    test('reports a token error when the API refuses', () async {
      seed();
      setApiGatewayForTesting(FakeGateway.failure());

      await notifier().join('chat-1');

      expect(read().connecting, isFalse);
      expect(read().connected, isFalse);
      expect(read().room, isNull);
      expect(read().currentChatUUID, 'chat-1');
      expect(describeError(), l10n.commsTokenError);
    });

    test('reports a token error when the token is missing', () async {
      seed();
      setApiGatewayForTesting(FakeGateway.always(<String, Object?>{
        'url': 'wss://livekit.test',
      }));

      await notifier().join('chat-1');

      expect(read().connected, isFalse);
      expect(describeError(), l10n.commsTokenError);
    });

    test('reports a connection error when the room cannot be reached', () async {
      seed();
      setApiGatewayForTesting(
        FakeGateway(
          FakeHttp.always(<String, Object?>{
            'token': 'a-token',
            'url': 'wss://127.0.0.1:1',
          }),
        ),
      );

      await notifier().join('chat-1');

      expect(read().connecting, isFalse);
      expect(read().connected, isFalse);
      expect(read().room, isNull);
      final template = l10n.commsConnectionError('MARKER');
      expect(
        describeError(),
        startsWith(template.substring(0, template.indexOf('MARKER'))),
        reason: 'the transport error is reported to the user',
      );
    });

    test('clears a previous error when the join starts again', () async {
      seed(
        state: CommsState(
          errorMessageBuilder: (_) => 'previous failure',
          connecting: true,
        ),
      );
      setApiGatewayForTesting(FakeGateway.failure());

      await notifier().join('chat-1');

      expect(describeError(), l10n.commsTokenError);
      expect(describeError(), isNot('previous failure'));
    });
  });

  group('leave', () {
    test('tears the room down and resets the state', () async {
      final room = FakeRoom();
      seed(
        state: CommsState(
          room: room,
          connected: true,
          connecting: false,
          currentChatUUID: 'chat-1',
          currentSub: 3,
          isAudioEnabled: true,
          isVideoEnabled: true,
          pinnedStreamId: 'TR_1',
          remoteVolumes: const <String, double>{'u1_s1': 0.2},
        ),
      );

      await notifier().leave();

      expect(room.disconnectCalls, 1);
      expect(room.disposeCalls, 1);
      expect(read().connected, isFalse);
      expect(read().connecting, isFalse);
      expect(read().room, isNull);
      expect(read().currentChatUUID, isNull);
      expect(read().currentSub, 0);
      expect(read().isAudioEnabled, isFalse);
      expect(read().isVideoEnabled, isFalse);
      expect(read().pinnedStreamId, isNull);
      expect(read().remoteVolumes, <String, double>{'u1_s1': 0.2});
    });

    test('without a room it only resets the state', () async {
      seed(
        state: const CommsState(
          connected: true,
          currentChatUUID: 'chat-1',
          remoteVolumes: <String, double>{'u2_s2': 0.9},
        ),
      );

      await notifier().leave();

      expect(read().connected, isFalse);
      expect(read().currentChatUUID, isNull);
      expect(read().remoteVolumes, <String, double>{'u2_s2': 0.9});
    });

    test('a concurrent call does not tear the room down twice', () async {
      final room = FakeRoom();
      seed(state: CommsState(room: room, connected: true));

      final first = notifier().leave();
      final second = notifier().leave();
      await Future.wait(<Future<void>>[first, second]);

      expect(room.disconnectCalls, 1);
      expect(room.disposeCalls, 1);
    });

    test('a room that fails to dispose still ends the call', () async {
      final room = FakeRoom()..disposeResult = false;
      seed(state: CommsState(room: room, connected: true));

      await notifier().leave();

      expect(read().connected, isFalse);
      expect(read().room, isNull);
      expect(room.disposeCalls, 1);
    });
  });
}
