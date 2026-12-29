import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/settings/profile_settings_bindings.dart';
import 'package:novyse/core/stores/user/profile_draft_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

/// Captures the [WidgetRef] the bindings need, exactly as the settings
/// renderer holds it while building a row.
Future<WidgetRef> mount(WidgetTester tester, ProviderContainer container) async {
  late WidgetRef captured;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) {
            captured = ref;
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  return captured;
}

UserModel localUser({String? birthday}) => UserModel(
  uuid: 'me',
  name: 'Ada',
  surname: 'Lovelace',
  birthday: birthday,
  nameColor: ProfileGradient.solid('#FF0000', angle: 45),
  bannerColor: ProfileGradient.solid('#00FF00'),
);

class SeededUsers extends UserNotifier {
  SeededUsers(this.seed);

  final UserStoreState seed;

  @override
  UserStoreState build() => seed;
}

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [
        userStoreProvider.overrideWith(
          () => SeededUsers(
            UserStoreState(
              localUserUUID: 'me',
              users: {'me': localUser(birthday: '1990-05-04')},
            ),
          ),
        ),
      ],
    );
  });

  tearDown(() => container.dispose());

  group('birthday', () {
    testWidgets('loads the stored birthday', (tester) async {
      final ref = await mount(tester, container);

      expect(loadProfileBirthday(ref), DateTime(1990, 5, 4));
    });

    testWidgets('prefers the draft over the stored value', (tester) async {
      final ref = await mount(tester, container);

      saveProfileBirthday(ref, DateTime(2000, 1, 2));

      expect(loadProfileBirthday(ref), DateTime(2000, 1, 2));
      expect(container.read(profileDraftProvider).birthday, '2000-01-02');
    });

    testWidgets('clearing empties the field', (tester) async {
      final ref = await mount(tester, container);
      saveProfileBirthday(ref, DateTime(2000, 1, 2));

      clearProfileBirthday(ref);

      // Clearing writes an empty string, which wins over the stored value.
      expect(container.read(profileDraftProvider).birthday, '');
      expect(loadProfileBirthday(ref), isNull);
    });

    testWidgets('returns null for a missing or invalid birthday', (tester) async {
      final empty = ProviderContainer(
        overrides: [
          userStoreProvider.overrideWith(
            () => SeededUsers(
              const UserStoreState(
                localUserUUID: 'me',
                users: {'me': UserModel(uuid: 'me', name: 'Ada')},
              ),
            ),
          ),
        ],
      );
      addTearDown(empty.dispose);

      final ref = await mount(tester, empty);

      expect(loadProfileBirthday(ref), isNull);
    });
  });

  group('colors', () {
    testWidgets('loads the stored name color with the preview name', (
      tester,
    ) async {
      final ref = await mount(tester, container);

      final value = loadProfileNameColor(ref);

      expect(value.gradient, isNotNull);
      expect(value.gradient!.colors.first, const Color(0xFFFF0000));
      expect(value.angle, 45);
      expect(value.previewText, 'Ada Lovelace');
    });

    testWidgets('loads the banner and card colors without a preview', (
      tester,
    ) async {
      final ref = await mount(tester, container);

      final banner = loadProfileBannerColor(ref);
      final card = loadProfileCardColor(ref);

      expect(banner.gradient, isNotNull);
      expect(banner.previewText, isNull);
      expect(card.gradient, isNull);
      expect(card.angle, 90);
    });

    testWidgets('saves and loads each color through the draft', (tester) async {
      final ref = await mount(tester, container);
      const gradient = LinearGradient(
        colors: [Color(0xFF000000), Color(0xFFFFFFFF)],
      );

      saveProfileNameColor(ref, gradient, 120);
      saveProfileBannerColor(ref, gradient, 30);
      saveProfileCardColor(ref, gradient, 200);

      final name = loadProfileNameColor(ref);
      expect(name.angle, 120);
      expect(name.gradient!.colors, gradient.colors);

      expect(loadProfileBannerColor(ref).angle, 30);
      expect(loadProfileCardColor(ref).angle, 200);
    });

    testWidgets('clearing a color drops the value', (tester) async {
      final ref = await mount(tester, container);
      const gradient = LinearGradient(colors: [Color(0xFF123456)]);

      saveProfileNameColor(ref, gradient, 10);
      expect(loadProfileNameColor(ref).angle, 10);

      // Clearing marks the field touched with no color, so the stored value
      // stays hidden instead of coming back.
      clearProfileNameColor(ref);
      expect(loadProfileNameColor(ref).gradient, isNull);
      expect(loadProfileNameColor(ref).angle, 90);

      clearProfileBannerColor(ref);
      expect(loadProfileBannerColor(ref).gradient, isNull);

      clearProfileCardColor(ref);
      expect(loadProfileCardColor(ref).gradient, isNull);
    });
  });
}
