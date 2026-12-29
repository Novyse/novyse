import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/stores/user/profile_draft_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';

void main() {
  const base = UserModel(
    uuid: 'u1',
    name: 'Ada',
    surname: 'Lovelace',
    biography: 'Math',
  );

  ProviderContainer container() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test('untouched draft follows the baseline', () {
    final c = container();
    expect(
      c.read(profileDraftProvider.notifier).isDirty(base),
      isFalse,
    );
  });

  test('editing any field marks the draft dirty', () {
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    notifier.setName('Grace');
    expect(notifier.isDirty(base), isTrue);

    notifier.discard();
    expect(notifier.isDirty(base), isFalse);

    notifier.setSurname('Hopper');
    expect(notifier.isDirty(base), isTrue);

    notifier.discard();
    notifier.setBiography('COBOL');
    expect(notifier.isDirty(base), isTrue);
  });

  test('reverting to the baseline values clears the dirty flag', () {
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    notifier.setName('Grace');
    expect(notifier.isDirty(base), isTrue);
    notifier.setName('Ada');
    expect(notifier.isDirty(base), isFalse);
  });

  test('discard drops edits and bumps the revision', () {
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    notifier.setName('Grace');
    notifier.discard();

    final state = c.read(profileDraftProvider);
    expect(state.name, isNull);
    expect(state.revision, 1);
    expect(notifier.isDirty(base), isFalse);
  });

  test('editing the birthday marks the draft dirty', () {
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    notifier.setBirthday('1990-05-06');
    expect(notifier.isDirty(base), isTrue);

    notifier.clearBirthday();
    // Clearing an absent birthday is a no-op for the dirty flag.
    expect(notifier.isDirty(base), isFalse);
  });

  test('setting and clearing gradients marks the draft dirty', () {
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    notifier.setNameColor(
      const ProfileGradient(
        angle: 90,
        stops: [ProfileGradientStop(color: '#FF0000', position: 0)],
      ),
    );
    expect(notifier.isDirty(base), isTrue);

    notifier.discard();
    expect(notifier.isDirty(base), isFalse);

    notifier.setBannerColor(
      const ProfileGradient(
        angle: 0,
        stops: [ProfileGradientStop(color: '#00FF00', position: 0)],
      ),
    );
    expect(notifier.isDirty(base), isTrue);

    notifier.clearBannerColor();
    expect(notifier.isDirty(base), isFalse);
  });

  test('reverting a gradient to the saved value clears the dirty flag', () {
    const saved = UserModel(
      uuid: 'u1',
      name: 'Ada',
      nameColor: ProfileGradient(
        angle: 90,
        stops: [ProfileGradientStop(color: '#FF0000', position: 0)],
      ),
    );
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    expect(notifier.isDirty(saved), isFalse);
    notifier.setNameColor(
      const ProfileGradient(
        angle: 0,
        stops: [ProfileGradientStop(color: '#00FF00', position: 0)],
      ),
    );
    expect(notifier.isDirty(saved), isTrue);
    notifier.setNameColor(saved.nameColor!);
    expect(notifier.isDirty(saved), isFalse);
  });

  test('gradient comparison checks every stop and card color', () {
    const saved = UserModel(
      uuid: 'u1',
      name: 'Ada',
      cardColor: ProfileGradient(
        angle: 45,
        stops: [
          ProfileGradientStop(color: '#FF0000', position: 0),
          ProfileGradientStop(color: '#0000FF', position: 1),
        ],
      ),
    );
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    expect(notifier.isDirty(saved), isFalse);
    notifier.setCardColor(
      const ProfileGradient(
        angle: 45,
        stops: [
          ProfileGradientStop(color: '#FF0000', position: 0),
          ProfileGradientStop(color: '#00FF00', position: 1),
        ],
      ),
    );
    expect(notifier.isDirty(saved), isTrue);
    expect(notifier.effectiveCardColor(saved)?.stops.last.color, '#00FF00');

    notifier.discard();
    notifier.setCardColor(
      const ProfileGradient(
        angle: 45,
        stops: [
          ProfileGradientStop(color: '#FF0000', position: 0),
          ProfileGradientStop(color: '#0000FF', position: 0.5),
        ],
      ),
    );
    expect(notifier.isDirty(saved), isTrue);
  });

  test('effective colors follow touched flags and baseline user', () {
    const gradient = ProfileGradient(
      angle: 0,
      stops: [ProfileGradientStop(color: '#111111', position: 0)],
    );
    const saved = UserModel(
      uuid: 'u1',
      name: 'Ada',
      nameColor: gradient,
      bannerColor: gradient,
      cardColor: gradient,
    );
    final c = container();
    final notifier = c.read(profileDraftProvider.notifier);

    expect(notifier.effectiveNameColor(saved), gradient);
    expect(notifier.effectiveBannerColor(saved), gradient);
    expect(notifier.effectiveCardColor(saved), gradient);

    notifier.clearNameColor();
    notifier.clearBannerColor();
    notifier.clearCardColor();
    expect(notifier.effectiveNameColor(saved), isNull);
    expect(notifier.effectiveBannerColor(saved), isNull);
    expect(notifier.effectiveCardColor(saved), isNull);
  });
}
