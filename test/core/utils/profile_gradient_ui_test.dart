import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/services/api/modules/user_module.dart';
import 'package:novyse/core/utils/profile_gradient_ui.dart';

ProfileGradient _gradient({
  double angle = 90,
  List<ProfileGradientStop> stops = const [
    ProfileGradientStop(color: '#FF0000', position: 0),
    ProfileGradientStop(color: '#0000FF', position: 100),
  ],
}) => ProfileGradient(angle: angle, stops: stops);

void main() {
  group('linearGradientFromProfileGradient', () {
    test('maps hex stops and positions', () {
      final gradient = linearGradientFromProfileGradient(_gradient());

      expect(gradient.colors, [
        const Color(0xFFFF0000),
        const Color(0xFF0000FF),
      ]);
      expect(gradient.stops, [0.0, 1.0]);
    });

    test('clamps the stop positions', () {
      final gradient = linearGradientFromProfileGradient(
        _gradient(
          stops: const [
            ProfileGradientStop(color: '#FF0000', position: -20),
            ProfileGradientStop(color: '#00FF00', position: 150),
          ],
        ),
      );

      expect(gradient.stops, [0.0, 1.0]);
    });

    test('duplicates a single stop into a solid gradient', () {
      final gradient = linearGradientFromProfileGradient(
        ProfileGradient.solid('#123456'),
      );

      expect(gradient.colors, [
        const Color(0xFF123456),
        const Color(0xFF123456),
      ]);
      expect(gradient.stops, [0.0, 1.0]);
    });

    test('falls back to transparent without stops', () {
      final gradient = linearGradientFromProfileGradient(
        const ProfileGradient(angle: 0, stops: []),
      );

      expect(gradient.colors, [Colors.transparent, Colors.transparent]);
      expect(gradient.stops, [0.0, 1.0]);
    });

    test('renders an unknown hex as transparent', () {
      final gradient = linearGradientFromProfileGradient(
        _gradient(
          stops: const [
            ProfileGradientStop(color: 'nope', position: 0),
            ProfileGradientStop(color: '#00FF00', position: 100),
          ],
        ),
      );

      expect(gradient.colors.first, Colors.transparent);
    });

    test('converts the CSS angle into begin and end', () {
      final down = linearGradientFromProfileGradient(_gradient(angle: 0));
      final right = linearGradientFromProfileGradient(_gradient(angle: 90));
      final topRight = linearGradientFromProfileGradient(
        _gradient(angle: 45),
      );

      Alignment resolve(AlignmentGeometry geometry) =>
          geometry.resolve(TextDirection.ltr);

      expect(resolve(down.begin).x, closeTo(0, 0.001));
      expect(resolve(down.begin).y, closeTo(1, 0.001));
      expect(resolve(down.end).x, closeTo(0, 0.001));
      expect(resolve(down.end).y, closeTo(-1, 0.001));
      expect(resolve(right.begin).x, closeTo(-1, 0.001));
      expect(resolve(right.begin).y, closeTo(0, 0.001));
      expect(resolve(right.end).x, closeTo(1, 0.001));
      expect(resolve(right.end).y, closeTo(0, 0.001));
      expect(resolve(topRight.begin).x, closeTo(-0.70, 0.01));
      expect(resolve(topRight.begin).y, closeTo(0.70, 0.01));
    });

    test('accepts 8-digit hex colors', () {
      final gradient = linearGradientFromProfileGradient(
        _gradient(
          stops: const [
            ProfileGradientStop(color: '#11223344', position: 0),
            ProfileGradientStop(color: '#556677', position: 100),
          ],
        ),
      );

      expect(gradient.colors.first, const Color(0xFF112233));
    });
  });

  group('profileGradientFromLinearGradient', () {
    test('round-trips colors and stops', () {
      final gradient = profileGradientFromLinearGradient(
        const LinearGradient(
          colors: [Color(0xFFFF0000), Color(0xFF0000FF)],
          stops: [0.25, 0.75],
        ),
        90,
      );

      expect(gradient.angle, 90);
      expect(gradient.stops, hasLength(2));
      expect(gradient.stops[0].color, '#FF0000');
      expect(gradient.stops[0].position, 25);
      expect(gradient.stops[1].color, '#0000FF');
      expect(gradient.stops[1].position, 75);
    });

    test('spaces the stops evenly when the gradient has none', () {
      final gradient = profileGradientFromLinearGradient(
        const LinearGradient(colors: [Color(0xFF000000), Color(0xFFFFFFFF)]),
        0,
      );

      expect(gradient.stops.map((s) => s.position), [0, 100]);
    });

    test('puts a single color at position zero', () {
      final gradient = profileGradientFromLinearGradient(
        const LinearGradient(colors: [Color(0xFF00FF00)]),
        0,
      );

      expect(gradient.stops.single.position, 0);
    });

    test('normalizes the angle into 0..360', () {
      final gradient = profileGradientFromLinearGradient(
        const LinearGradient(colors: [Color(0xFF000000), Color(0xFFFFFFFF)]),
        450,
      );

      expect(gradient.angle, 90);
    });
  });
}
