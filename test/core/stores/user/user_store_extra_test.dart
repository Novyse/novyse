import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/stores/user/user_store.dart';

import '../../../helpers/fake_gateway.dart';
ProviderContainer _container() {
  final c = ProviderContainer();
  addTearDown(c.dispose);
  return c;
}

UserModel _user({
  String uuid = 'u1',
  String name = 'Ada',
  String? surname = 'Lovelace',
  String? handle,
  String status = 'OFFLINE',
}) => UserModel(
  uuid: uuid,
  name: name,
  surname: surname,
  handle: handle,
  status: status,
);

void main() {
  tearDown(() => setApiGatewayForTesting(null));

  group('UserModel', () {
    test('displayName joins the surname when present', () {
      expect(_user().displayName, 'Ada Lovelace');
      expect(_user(surname: '').displayName, 'Ada');
      expect(_user(surname: null).displayName, 'Ada');
    });

    test('displayLabel falls back to the handle and then to empty', () {
      expect(_user().displayLabel, 'Ada Lovelace');
      expect(_user(name: '', handle: 'ada').displayLabel, '@ada');
      expect(_user(name: '', surname: null).displayLabel, '');
    });

    test('isOnline is case insensitive', () {
      expect(_user(status: 'ONLINE').isOnline, isTrue);
      expect(_user(status: 'online').isOnline, isTrue);
      expect(_user().isOnline, isFalse);
    });

    test('toMap carries both uuid keys and the colors', () {
      const gradient = ProfileGradient(
        angle: 45,
        stops: [ProfileGradientStop(color: '#FFFFFF', position: 100)],
      );
      final map = _user().copyWith(nameColor: gradient).toMap();

      expect(map['uuid'], 'u1');
      expect(map['userUUID'], 'u1');
      expect(map['name'], 'Ada');
      expect(map['nameColor'], gradient.toJson());
    });

    test('fromMap reads the nested customization first', () {
      final user = UserModel.fromMap({
        'userUUID': 'u2',
        'name': 'Grace',
        'customization': {
          'nameColor': {
            'angle': 90,
            'stops': [
              {'color': '#FF0000', 'position': 0},
            ],
          },
          'cardEffect': 'glow',
        },
        'cardEffect': 'flat',
        'isOnline': true,
        'lastAccessAt': '2026-01-01T10:00:00.000Z',
      });

      expect(user.uuid, 'u2');
      expect(user.nameColor?.stops.single.color, '#FF0000');
      expect(user.cardEffect, 'glow');
      expect(user.status, 'ONLINE');
      expect(user.lastAccessAt, DateTime.utc(2026, 1, 1, 10));
    });

    test('fromMap tolerates missing and malformed values', () {
      final user = UserModel.fromMap(const {});

      expect(user.uuid, '');
      expect(user.name, '');
      expect(user.status, 'OFFLINE');
      expect(user.lastAccessAt, isNull);
      expect(user.nameColor, isNull);
    });

    test('fromMap parses a birthday and a DateTime last access', () {
      final user = UserModel.fromMap({
        'uuid': 'u3',
        'birthday': '1990-05-06',
        'lastAccessAt': DateTime.utc(2026, 2, 3),
      });

      expect(user.birthday, '1990-05-06');
      expect(user.lastAccessAt, DateTime.utc(2026, 2, 3));
    });

    test('mergeProfile updates present keys and clears nulls', () {
      final user = _user(handle: 'ada');

      final merged = user.mergeProfile({
        'name': 'Grace',
        'surname': null,
        'biography': 'COBOL',
        'customization': {
          'nameColor': {
            'angle': 0,
            'stops': [
              {'color': '#00FF00', 'position': 0},
            ],
          },
        },
      });

      expect(merged.name, 'Grace');
      expect(merged.surname, isNull);
      expect(merged.biography, 'COBOL');
      expect(merged.nameColor?.stops.single.color, '#00FF00');
      expect(merged.handle, 'ada');
    });

    test('mergeProfile without keys keeps everything', () {
      final user = _user(handle: 'ada');

      final merged = user.mergeProfile(const {});

      expect(merged.name, 'Ada');
      expect(merged.handle, 'ada');
    });

    test('copyWith replaces only the supplied fields', () {
      final user = _user();

      final copy = user.copyWith(name: 'Grace', status: 'ONLINE');

      expect(copy.name, 'Grace');
      expect(copy.status, 'ONLINE');
      expect(copy.surname, 'Lovelace');
      expect(copy.uuid, 'u1');
    });
  });

  group('UserNotifier', () {
    test('getUser and getUserByHandle read the local map', () {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada', 'handle': 'Ada'});

      expect(notifier.getUser('u1')?.name, 'Ada');
      expect(notifier.getUser('missing'), isNull);
      expect(notifier.getUserByHandle('ADA')?.uuid, 'u1');
      expect(notifier.getUserByHandle('nope'), isNull);
    });

    test('onProfileUpdate merges the existing user', () {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'});

      notifier.onProfileUpdate('u1', {'name': 'Grace'});
      notifier.onProfileUpdate('missing', {'name': 'Nobody'});

      expect(c.read(userProvider('u1'))?.name, 'Grace');
      expect(c.read(userProvider('missing')), isNull);
    });

    test('onPresenceUpdate applies the status and the date', () {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'});

      notifier.onPresenceUpdate('u1', 'ONLINE', '2026-01-01T00:00:00.000Z');
      expect(c.read(userProvider('u1'))?.status, 'ONLINE');
      expect(c.read(userProvider('u1'))?.lastAccessAt, isNotNull);

      notifier.onPresenceUpdate('u1', 'OFFLINE', 'not-a-date');
      expect(c.read(userProvider('u1'))?.status, 'OFFLINE');
      expect(c.read(userProvider('u1'))?.lastAccessAt, isNotNull);

      notifier.onPresenceUpdate('u1', 'ONLINE', null);
      expect(c.read(userProvider('u1'))?.status, 'ONLINE');

      notifier.onPresenceUpdate('missing', 'ONLINE', null);
      expect(c.read(userProvider('missing')), isNull);
    });

    test('onNewChat only adds unknown users', () {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewChat([
          {'uuid': 'u1', 'name': 'Ada'},
          {'uuid': 'u1', 'name': 'Ignored'},
          {'uuid': 'u2', 'name': 'Grace'},
          'not a map',
        ]);

      expect(notifier.getUser('u1')?.name, 'Ada');
      expect(notifier.getUser('u2')?.name, 'Grace');
      expect(c.read(userStoreProvider).users, hasLength(2));
    });

    test('onNewMember replaces the known user', () {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'})
        ..onNewMember({'uuid': 'u1', 'name': 'Grace'});

      expect(notifier.getUser('u1')?.name, 'Grace');
    });

    test('localUserProvider resolves the local user', () {
      final c = _container();
      c.read(userStoreProvider.notifier)
          .onNewMember({'uuid': 'me', 'name': 'Me'});

      expect(c.read(localUserProvider), isNull);

      final seeded = ProviderContainer(
        overrides: [
          userStoreProvider.overrideWith(() => _Seeded()),
        ],
      );
      addTearDown(seeded.dispose);
      expect(seeded.read(localUserProvider)?.name, 'Me');
    });

    test('fetchPresence does nothing without users', () async {
      final c = _container();
      setApiGatewayForTesting(FakeGateway.offline());

      await c.read(userStoreProvider.notifier).fetchPresence();

      expect(c.read(userStoreProvider).users, isEmpty);
    });

    test('fetchPresence applies a map payload', () async {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'})
        ..onNewMember({'uuid': 'u2', 'name': 'Grace'});
      setApiGatewayForTesting(
        FakeGateway.always({
          'u1': {'status': 'ONLINE', 'lastAccessAt': '2026-01-01T00:00:00Z'},
          'missing': {'status': 'ONLINE'},
        }),
      );

      await notifier.fetchPresence();

      expect(c.read(userProvider('u1'))?.status, 'ONLINE');
      expect(c.read(userProvider('u2'))?.status, 'OFFLINE');
    });

    test('fetchPresence applies a list payload', () async {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'});
      setApiGatewayForTesting(
        FakeGateway.always([
          {'userUUID': 'u1', 'status': 'ONLINE'},
          {'uuid': 'ghost', 'status': 'ONLINE'},
          'nope',
        ]),
      );

      await notifier.fetchPresence();

      expect(c.read(userProvider('u1'))?.status, 'ONLINE');
    });

    test('fetchPresence swallows failures and transport errors', () async {
      final c = _container();
      final notifier = c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'});

      setApiGatewayForTesting(FakeGateway.failure());
      await notifier.fetchPresence();
      expect(c.read(userProvider('u1'))?.status, 'OFFLINE');

      setApiGatewayForTesting(FakeGateway.offline());
      await notifier.fetchPresence();
      expect(c.read(userProvider('u1'))?.status, 'OFFLINE');
    });

    test('clear resets the store', () {
      final c = _container();
      c.read(userStoreProvider.notifier)
        ..onNewMember({'uuid': 'u1', 'name': 'Ada'})
        ..clear();

      expect(c.read(userStoreProvider).users, isEmpty);
    });
  });
}

class _Seeded extends UserNotifier {
  @override
  UserStoreState build() => const UserStoreState(
    localUserUUID: 'me',
    users: {
      'me': UserModel(uuid: 'me', name: 'Me'),
    },
  );
}
