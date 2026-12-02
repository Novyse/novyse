import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/badge/badge_content.dart';
import 'package:novyse/ui/components/badge/badges.dart';
import 'package:novyse/ui/components/badge/user_badge.dart';

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: Center(child: child))),
    );

UserBadge _badge({
  String id = 'b1',
  String name = 'Contributor',
  String? icon,
  BadgeColor color = const BadgeColor(type: BadgeColorType.solid),
}) => UserBadge(id: id, name: name, icon: icon, color: color);

void main() {
  group('parseBadgeHex', () {
    test('parses the hex forms', () {
      expect(parseBadgeHex('#ff0000'), const Color(0xFFFF0000));
      expect(parseBadgeHex('00ff00'), const Color(0xFF00FF00));
      expect(parseBadgeHex('#f00'), const Color(0xFFFF0000));
      expect(parseBadgeHex('#800000FF'), const Color(0x800000FF));
    });

    test('parses hsl and hsla', () {
      expect(parseBadgeHex('hsl(0, 100%, 50%)'), const Color(0xFFFF0000));
      expect(
        parseBadgeHex('hsla(120, 100%, 25%, 0.5)'),
        const Color(0x80008000),
      );
    });

    test('returns the fallback for invalid input', () {
      const fallback = Color(0xFF123456);
      expect(parseBadgeHex(null, fallback: fallback), fallback);
      expect(parseBadgeHex('', fallback: fallback), fallback);
      expect(parseBadgeHex('nope', fallback: fallback), fallback);
      expect(parseBadgeHex('12', fallback: fallback), fallback);
      expect(parseBadgeHex('transparent'), Colors.transparent);
    });
  });

  group('model', () {
    test('reads a nested color object', () {
      final badge = UserBadge.fromMap({
        'badge_id': 'b1',
        'name': 'Star',
        'icon': 'StarIcon',
        'color': {
          'type': 'gradientAnimated',
          'bgColors': ['#fff', '#000'],
          'textColor': '#123456',
          'borderColor': 'hsl(0, 100%, 50%)',
        },
      });

      expect(badge.id, 'b1');
      expect(badge.color.type, BadgeColorType.gradientAnimated);
      expect(badge.color.bgColors, ['#fff', '#000']);
      expect(badge.color.textColor, '#123456');
    });

    test('reads a color encoded as a JSON string', () {
      final badge = UserBadge.fromMap({
        'id': 'b2',
        'label': 'Fan',
        'color': jsonEncode({'type': 'solid', 'value': 0xFF00FF00}),
      });

      expect(badge.id, 'b2');
      expect(badge.name, 'Fan');
      expect(badge.color.value, '#FF00FF00');
    });

    test('falls back to a solid color', () {
      final badge = UserBadge.fromMap({'code': 'x'});
      expect(badge.color.type, BadgeColorType.solid);
      expect(badge.name, isNotEmpty);

      final empty = UserBadge.fromMap({});
      expect(empty.id, 'badge');
    });

    test('parses a nested JSON list of colors', () {
      final color = BadgeColor.fromMap({
        'type': 'static gradient',
        'colors': '["#fff", "red"]',
      });

      expect(color.type, BadgeColorType.gradientStatic);
      expect(color.bgColors, ['#fff']);
      expect(color.safeBgColors, ['#fff', '#fff']);
    });

    test('normalizes the safe background colors', () {
      const none = BadgeColor();
      expect(none.safeBgColors, ['transparent', 'transparent']);

      const short = BadgeColor(bgColors: ['#fff']);
      expect(short.safeBgColors, ['#fff', '#fff']);

      const two = BadgeColor(bgColors: ['#fff', '#000']);
      expect(two.safeBgColors, ['#fff', '#000']);
    });

    test('parses the color type loosely', () {
      expect(BadgeColorType.fromString('gradient_ANIMATED'), BadgeColorType.gradientAnimated);
      expect(BadgeColorType.fromString('The Static Gradient'), BadgeColorType.gradientStatic);
      expect(BadgeColorType.fromString('solid'), BadgeColorType.solid);
      expect(BadgeColorType.fromString(null), BadgeColorType.solid);
    });
  });

  test('maps known icon names', () {
    expect(badgeIconFromName('StarIcon'), isNotNull);
    expect(badgeIconFromName('VerifiedIcon'), isNotNull);
    expect(badgeIconFromName('missing'), isNull);
    expect(badgeIconFromName(null), isNull);
    expect(badgeIconFromName(''), isNull);
  });

  testWidgets('renders a solid badge', (tester) async {
    await tester.pumpWidget(_app(BadgeRenderer(badge: _badge())));

    expect(find.text('Contributor'), findsOneWidget);
  });

  testWidgets('renders a static gradient badge with an icon', (tester) async {
    await tester.pumpWidget(
      _app(
        BadgeRenderer(
          badge: _badge(
            icon: 'StarIcon',
            color: const BadgeColor(
              type: BadgeColorType.gradientStatic,
              bgColors: ['#fff', '#000'],
              textColor: '#000000',
              borderColor: '#ff0000',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Contributor'), findsOneWidget);
  });

  testWidgets('renders an animated badge', (tester) async {
    await tester.pumpWidget(
      _app(
        BadgeRenderer(
          badge: _badge(
            color: const BadgeColor(
              type: BadgeColorType.gradientAnimated,
              bgColors: ['#fff', '#000'],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Contributor'), findsOneWidget);
  });

  testWidgets('renders the badges of a user', (tester) async {
    await tester.pumpWidget(
      _app(
        const Badges(userUUID: 'u1'),
        overrides: [
          userBadgesProvider('u1').overrideWith(
            (ref) async => [_badge(), _badge(id: 'b2', name: 'Staff')],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Contributor'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
  });

  testWidgets('renders nothing without badges', (tester) async {
    await tester.pumpWidget(
      _app(
        const Badges(userUUID: 'u1'),
        overrides: [
          userBadgesProvider('u1').overrideWith((ref) async => []),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Contributor'), findsNothing);
  });

  testWidgets('skips the request for an empty uuid', (tester) async {
    await tester.pumpWidget(_app(const Badges(userUUID: '')));
    await tester.pumpAndSettle();

    expect(find.byType(Badges), findsOneWidget);
  });
}
