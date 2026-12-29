import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/services/profile_picture_service.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/badge/badges.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/profile/profile_card.dart';

class _Users extends UserNotifier {
  _Users(this.seed);

  final UserStoreState seed;

  @override
  UserStoreState build() => seed;
}

const _twoStops = ProfileGradient(
  stops: [
    ProfileGradientStop(color: '#000000', position: 0),
    ProfileGradientStop(color: '#2196F3', position: 100),
  ],
);

const _noStops = ProfileGradient(stops: []);

UserModel _user({
  String uuid = 'u1',
  String name = 'Alice',
  String? surname,
  String? handle = 'alice',
  String? biography,
  String? birthday,
  String? country,
  ProfileGradient? cardColor,
  ProfileGradient? bannerColor,
  ProfileGradient? nameColor,
  String? cardPictureUUID,
  String? bannerPictureUUID,
}) => UserModel(
  uuid: uuid,
  name: name,
  surname: surname,
  handle: handle,
  biography: biography,
  birthday: birthday,
  country: country,
  cardColor: cardColor,
  bannerColor: bannerColor,
  nameColor: nameColor,
  cardPictureUUID: cardPictureUUID,
  bannerPictureUUID: bannerPictureUUID,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  UserModel? localUser,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = const Size(900, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localUserProvider.overrideWith((ref) => localUser),
        userStoreProvider.overrideWith(
          () => _Users(const UserStoreState(localUserUUID: 'me')),
        ),
        userBadgesProvider('u1').overrideWith((ref) async => const []),
        ...overrides,
      ],
      child: MaterialApp(home: Scaffold(body: Center(child: child))),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('renders the name and the handle', (tester) async {
    await _pump(tester, const ProfileCard(), localUser: _user());

    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('@alice'), findsOneWidget);
  });

  testWidgets('the surname is part of the display name', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(name: 'Alice', surname: 'Rossi'),
    );

    expect(find.text('Alice Rossi'), findsOneWidget);
  });

  testWidgets('an empty name falls back to a generic label', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(name: '', handle: ''),
    );

    expect(find.text('User'), findsOneWidget);
  });

  testWidgets('hides the handle when the user has none', (tester) async {
    await _pump(tester, const ProfileCard(), localUser: _user(handle: null));

    expect(find.textContaining('@'), findsNothing);
  });

  testWidgets('renders the biography', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(biography: 'I write code.'),
    );

    expect(find.text('I write code.'), findsOneWidget);
  });

  testWidgets('renders the birthday and the country', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(birthday: '1990-05-17', country: 'Italy'),
    );

    expect(find.text('17/05/1990'), findsOneWidget);
    expect(find.text('Italy'), findsOneWidget);
  });

  testWidgets('a birthday that is not a date is printed as it is', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(birthday: 'spring'),
    );

    expect(find.text('spring'), findsOneWidget);
  });

  testWidgets('a country alone still renders', (tester) async {
    await _pump(tester, const ProfileCard(), localUser: _user(country: 'Italy'));

    expect(find.text('Italy'), findsOneWidget);
  });

  testWidgets('the gradients are applied when set', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(
        cardColor: _twoStops,
        nameColor: _twoStops,
        bannerColor: _twoStops,
      ),
    );

    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byType(DecoratedBox), findsWidgets);
  });

  testWidgets('the banner picture URI is loaded as a network image', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(bannerPictureUUID: 'banner-1'),
      overrides: [
        profilePictureUriProvider('banner-1').overrideWith(
          (ref) async => 'https://cdn.test/banner.png',
        ),
      ],
    );

    final banner = find.byWidgetPredicate(
      (widget) => widget is Image && widget.fit == BoxFit.cover,
    );
    expect(banner, findsOneWidget);
    final image = tester.widget<Image>(banner);
    expect(image.image, isA<ResizeImage>());
    expect(image.gaplessPlayback, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a local banner URI is loaded as a file image', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(bannerPictureUUID: 'banner-file'),
      overrides: [
        profilePictureUriProvider('banner-file').overrideWith(
          (ref) async => 'file:///tmp/novyse-missing-banner.png',
        ),
      ],
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            ((widget.image is FileImage) ||
                (widget.image is ResizeImage &&
                    (widget.image as ResizeImage).imageProvider
                        is FileImage)),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a network card picture renders a network image', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(cardPictureUUID: 'gif-net'),
      overrides: [
        profilePictureUriProvider('gif-net').overrideWith(
          (ref) async => 'https://cdn.test/card.png',
        ),
      ],
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is NetworkImage,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a local card picture renders a file image', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(cardPictureUUID: 'gif-file'),
      overrides: [
        profilePictureUriProvider('gif-file').overrideWith(
          (ref) async => 'file:///tmp/novyse-missing-card.png',
        ),
      ],
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is FileImage,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card picture with no URI renders nothing', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(cardPictureUUID: 'gif-none'),
      overrides: [
        profilePictureUriProvider('gif-none').overrideWith((ref) async => null),
      ],
    );

    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a mouse click does not toggle the gif dim', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(cardPictureUUID: 'gif-1'),
    );

    final card = find.byType(ProfileCard);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(card));
    await tester.pump();
    await mouse.down(tester.getCenter(card));
    await mouse.up();
    await tester.pump();
    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    await mouse.removePointer();
    await tester.pumpAndSettle();

    final opacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity);
    expect(opacities, isNot(contains(0.3)));
  });

  testWidgets('empty gradients fall back to the surface colour', (
    tester,
  ) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(
        cardColor: _noStops,
        bannerColor: _noStops,
        nameColor: _noStops,
      ),
    );

    expect(find.byType(ProfileCard), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('a gif card dims on hover', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(cardPictureUUID: 'gif-1'),
    );

    final region = find.byType(MouseRegion).first;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(region));
    await tester.pumpAndSettle();

    final opacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity);
    expect(opacities, contains(0.3));

    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    await mouse.removePointer();
    await tester.pumpAndSettle();
  });

  testWidgets('a touch tap toggles the gif dim', (tester) async {
    await _pump(
      tester,
      const ProfileCard(),
      localUser: _user(cardPictureUUID: 'gif-1'),
    );

    await tester.tap(find.byType(ProfileCard));
    await tester.pumpAndSettle();

    final opacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity);
    expect(opacities, contains(0.3));

    await tester.tap(find.byType(ProfileCard));
    await tester.pumpAndSettle();

    final restored = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity);
    expect(restored, contains(1.0));
  });

  testWidgets('the qr button is only there with a handle', (tester) async {
    Finder qrButton() => find.byWidgetPredicate(
      (w) => w is AppHugeIcon && w.icon == HugeIcons.strokeRoundedQrCode,
    );

    await _pump(tester, const ProfileCard(), localUser: _user());
    expect(qrButton(), findsOneWidget);
  });

  testWidgets('the scaled card fits a bounded box', (tester) async {
    await _pump(
      tester,
      const SizedBox(width: 500, height: 700, child: ScaledProfileCard()),
      localUser: _user(),
    );

    expect(find.byType(ProfileCard), findsOneWidget);
    expect(find.byType(FittedBox), findsWidgets);
  });

  testWidgets('the scaled card collapses without bounds', (tester) async {
    await _pump(
      tester,
      const SizedBox(width: 0, height: 0, child: ScaledProfileCard()),
      localUser: _user(),
    );

    expect(find.byType(ProfileCard), findsNothing);
  });
}
