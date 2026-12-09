import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/avatar/avatar_backdrop.dart';

void main() {
  test('gradientFromScheme uses primary container then primary', () {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2563EB),
      dynamicSchemeVariant: DynamicSchemeVariant.content,
    );
    expect(AvatarBackdrop.gradientFromScheme(scheme), [
      scheme.primaryContainer,
      scheme.primary,
    ]);
  });

  testWidgets('undecodable bytes yield no gradient', (tester) async {
    final gradient = await AvatarBackdrop.gradientFromBytes(
      Uint8List.fromList([1, 2, 3, 4]),
    );

    expect(gradient, isNull);
  });

  test('both backdrop providers short-circuit on empty arguments', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final byUUID = await container.read(
      avatarBackdropGradientProvider((
        pfpUUID: '',
        brightness: Brightness.light,
      )).future,
    );
    final byUri = await container.read(
      avatarBackdropUriGradientProvider((uri: '', brightness: Brightness.dark))
          .future,
    );

    expect(byUUID, isNull);
    expect(byUri, isNull);
  });
}
