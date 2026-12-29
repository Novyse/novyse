import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/services/api_gateway.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/user/profile_draft_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/fake_gateway.dart';import '../../../helpers/fake_http.dart';
class _FakeUsers extends UserNotifier {
  _FakeUsers(this.uuid);

  final String uuid;
  Map<String, dynamic>? lastUpdate;

  @override
  UserStoreState build() => UserStoreState(localUserUUID: uuid);

  @override
  void onProfileUpdate(String userUUID, Map<String, dynamic> updates) {
    lastUpdate = updates;
  }
}

const _gradient = ProfileGradient(
  angle: 90,
  stops: [ProfileGradientStop(color: '#FF0000', position: 0)],
);

const _base = UserModel(
  uuid: 'u1',
  name: 'Ada',
  surname: 'Lovelace',
  biography: 'Math',
  birthday: '1815-12-10',
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.instance;
    await db.initialize(inMemory: true);
    await db.clear();
  });

  tearDown(() async {
    setApiGatewayForTesting(null);
    try {
      await db.close();
    } catch (_) {}
  });

  ProviderContainer buildContainer(String uuid) => ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      userStoreProvider.overrideWith(() => _FakeUsers(uuid)),
    ],
  );

  test('refuses to save without a local user', () async {
    final container = buildContainer('');
    addTearDown(container.dispose);
    setApiGatewayForTesting(FakeGateway.always(null));

    final notifier = container.read(profileDraftProvider.notifier);
    notifier.setName('Grace');

    expect(await notifier.save(_base), isFalse);
  });

  test('an untouched draft succeeds without a request', () async {
    final container = buildContainer('u1');
    addTearDown(container.dispose);
    final http = FakeHttp.always(null);
    setApiGatewayForTesting(FakeGateway(http));

    expect(
      await container.read(profileDraftProvider.notifier).save(_base),
      isTrue,
    );
    expect(http.requests, isEmpty);
  });

  test('saves every dirty field and mirrors it locally', () async {
    final container = buildContainer('u1');
    addTearDown(container.dispose);
    final http = FakeHttp.always({'profileEventID': 1});
    setApiGatewayForTesting(FakeGateway(http));
    final users = container.read(userStoreProvider.notifier) as _FakeUsers;

    final notifier = container.read(profileDraftProvider.notifier)
      ..setName('Grace')
      ..setSurname('Hopper')
      ..setBiography('COBOL')
      ..setBirthday('1906-12-09')
      ..setNameColor(_gradient)
      ..setBannerColor(_gradient)
      ..setCardColor(_gradient);

    expect(await notifier.save(_base), isTrue);
    expect(container.read(profileDraftProvider).saving, isFalse);

    final paths = http.requests.map((r) => r.path).toList();
    expect(paths, contains('/user/profile'));
    expect(paths, contains('/user/profile/birthday'));
    expect(paths, contains('/user/profile/name/color'));
    expect(paths, contains('/user/profile/banner/color'));
    expect(paths, contains('/user/profile/card/color'));

    expect(users.lastUpdate?['name'], 'Grace');
    expect(users.lastUpdate?['surname'], 'Hopper');
    expect(users.lastUpdate?['biography'], 'COBOL');
    expect(users.lastUpdate?['birthday'], '1906-12-09');
    expect(users.lastUpdate?['nameColor'], _gradient.toJson());
  });

  test('clears the birthday when the draft clears it', () async {
    final container = buildContainer('u1');
    addTearDown(container.dispose);
    final http = FakeHttp.always({'profileEventID': 1});
    setApiGatewayForTesting(FakeGateway(http));

    final notifier = container.read(profileDraftProvider.notifier)
      ..clearBirthday();

    expect(await notifier.save(_base), isTrue);

    final birthday = http.requests.firstWhere(
      (r) => r.path == '/user/profile/birthday',
    );
    expect(birthday.json['birthday'], isNull);
  });

  test('a refused profile update leaves the draft unsaved', () async {
    final container = buildContainer('u1');
    addTearDown(container.dispose);
    setApiGatewayForTesting(FakeGateway.failure());

    final notifier = container.read(profileDraftProvider.notifier)
      ..setName('Grace');

    expect(await notifier.save(_base), isFalse);
    expect(container.read(profileDraftProvider).saving, isFalse);
    expect(container.read(profileDraftProvider).name, 'Grace');
  });

  test('a refused birthday stops before the colors', () async {
    final container = buildContainer('u1');
    addTearDown(container.dispose);
    final http = FakeHttp.replying((options) {
      final failed = options.path == '/user/profile/birthday';
      return envelope(success: !failed, data: {'profileEventID': 1});
    });
    setApiGatewayForTesting(FakeGateway(http));

    final notifier = container.read(profileDraftProvider.notifier)
      ..setName('Grace')
      ..setBirthday('1900-01-01')
      ..setNameColor(_gradient);

    expect(await notifier.save(_base), isFalse);
    expect(
      http.requests.any((r) => r.path == '/user/profile/name/color'),
      isFalse,
    );
  });

  test('a transport error is reported as a failed save', () async {
    final container = buildContainer('u1');
    addTearDown(container.dispose);
    setApiGatewayForTesting(FakeGateway.offline());

    final notifier = container.read(profileDraftProvider.notifier)
      ..setName('Grace');

    expect(await notifier.save(_base), isFalse);
    expect(container.read(profileDraftProvider).saving, isFalse);
  });

  test('saving with a disposed scope does not throw', () async {
    final container = buildContainer('u1');
    final http = FakeHttp.always({'profileEventID': 1});
    setApiGatewayForTesting(FakeGateway(http));
    final notifier = container.read(profileDraftProvider.notifier)
      ..setName('Grace');

    final future = notifier.save(_base);
    container.dispose();

    expect(await future, isFalse);
  });
}
