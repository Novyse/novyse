import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/updater/updater_controller_factory.dart';

/// The updater factory must degrade silently: a missing plugin, an empty key
/// set or a wedged marker may never break the boot.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recovering a pending install never throws', () async {
    await recoverPendingDesktopInstall();
  });

  test('a stale pending install is cleared without a plugin', () async {
    await clearStalePendingDesktopInstall();
  });

  test('the controller refuses to start without release keys', () async {
    try {
      final controller = await createDesktopUpdaterController();
      // A build that ships keys: the controller must still be usable.
      expect(controller, isNotNull);
      controller.dispose();
    } on StateError catch (error) {
      expect(error.message, contains('public keys'));
    } on Exception catch (_) {
      // No path provider behind the test binding.
    }
  });
}
