import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_action_methods.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/fake_gateway.dart';

class _FakeUserNotifier extends UserNotifier {
  _FakeUserNotifier(this.uuid);

  final String uuid;

  @override
  UserStoreState build() => UserStoreState(localUserUUID: uuid);
}

/// A `WidgetRef` that only reads providers from a container: the actions
/// tested here never touch a widget tree.
class _FakeRef implements WidgetRef {
  _FakeRef(this.container);

  final ProviderContainer container;

  @override
  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

MessageModel _message({
  int id = 7,
  bool favorited = false,
  bool pinned = false,
  List<Map<String, dynamic>> reactions = const [],
}) => MessageModel(
  id: id,
  chatUUID: 'chat-1',
  subID: 2,
  userUUID: 'u1',
  content: 'hello',
  favorited: favorited,
  pinned: pinned,
  reactions: reactions,
  createdAt: DateTime(2026, 1, 1),
);

MessageActionMethods _methods(ProviderContainer container) =>
    MessageActionMethods(
      ref: _FakeRef(container),
      context: _FakeContext(),
      chatUUID: 'chat-1',
      subID: 2,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        userStoreProvider.overrideWith(() => _FakeUserNotifier('me')),
      ],
    );
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    container.dispose();
    await db.close();
  });

  group('favorite', () {
    test('adds through the gateway', () async {
      final http = FakeGateway.always({
        'createdAt': '2026-01-01T00:00:00.000Z',
        'userEventID': 3,
      }).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.favorite(_message(favorited: false));

      expect(http.requests.any((r) => r.method == 'PUT'), isTrue);
    });

    test('removes when the message is already a favorite', () async {
      final http = FakeGateway.always({'userEventID': 4}).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.favorite(_message(favorited: true));

      expect(http.requests.any((r) => r.method == 'DELETE'), isTrue);
    });

    test('a refused envelope changes nothing', () async {
      setApiGatewayForTesting(FakeGateway.failure());
      final methods = _methods(container);

      await methods.favorite(_message());
      await methods.favorite(_message(favorited: true));

      expect(container.read(userStoreProvider).localUserUUID, 'me');
    });

    test('a transport error is reported, not thrown', () async {
      setApiGatewayForTesting(FakeGateway.offline());
      final methods = _methods(container);

      await methods.favorite(_message());
      await methods.favorite(_message(favorited: true));
    });
  });

  group('pin', () {
    test('pins and unpins through the gateway', () async {
      final http = FakeGateway.always({
        'chatEventID': 9,
        'pinnedAt': '2026-01-01T00:00:00.000Z',
      }).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.pin(_message(pinned: false));
      await methods.pin(_message(pinned: true));

      expect(
        http.requests.map((r) => r.method).toSet(),
        containsAll({'PUT', 'DELETE'}),
      );
    });

    test('survives a refused envelope', () async {
      setApiGatewayForTesting(FakeGateway.failure());
      final methods = _methods(container);

      await methods.pin(_message());
      await methods.pin(_message(pinned: true));
    });

    test('survives a transport error', () async {
      setApiGatewayForTesting(FakeGateway.offline());
      final methods = _methods(container);

      await methods.pin(_message());
      await methods.pin(_message(pinned: true));
    });
  });

  group('toggleReaction', () {
    test('adds a reaction the user has not given yet', () async {
      final http = FakeGateway.always({
        'chatEventID': 2,
        'reactedAt': '2026-01-01T00:00:00.000Z',
      }).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.toggleReaction(_message(), '👍');

      expect(http.requests.any((r) => r.method == 'PUT'), isTrue);
    });

    test('removes the reaction the user already gave', () async {
      final http = FakeGateway.always({'chatEventID': 3}).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.toggleReaction(
        _message(
          reactions: [
            {
              'emoji': '🔥',
              'userUUIDs': ['me', 'other'],
            },
          ],
        ),
        '🔥',
      );

      expect(http.requests.any((r) => r.method == 'DELETE'), isTrue);
    });

    test('a reaction list without the user adds', () async {
      final http = FakeGateway.always({'chatEventID': 3}).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.toggleReaction(
        _message(
          reactions: [
            {
              'emoji': '🔥',
              'userUUIDs': ['other'],
            },
          ],
        ),
        '🔥',
      );

      expect(http.requests.any((r) => r.method == 'PUT'), isTrue);
    });

    test('tolerates a reaction entry without userUUIDs', () async {
      final http = FakeGateway.always({'chatEventID': 3}).http;
      setApiGatewayForTesting(FakeGateway(http));
      final methods = _methods(container);

      await methods.toggleReaction(
        _message(
          reactions: [
            {'emoji': '🔥'},
          ],
        ),
        '🔥',
      );

      expect(http.requests.any((r) => r.method == 'PUT'), isTrue);
    });

    test('survives a transport error', () async {
      setApiGatewayForTesting(FakeGateway.offline());
      final methods = _methods(container);

      await methods.toggleReaction(_message(), '👋');
      await methods.toggleReaction(
        _message(
          reactions: [
            {
              'emoji': '👋',
              'userUUIDs': ['me'],
            },
          ],
        ),
        '👋',
      );
    });
  });
}
