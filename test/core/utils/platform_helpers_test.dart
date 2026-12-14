import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  tearDown(() {
    debugOverrideOS = null;
    debugOverridePlatform = null;
    debugOverrideInstallSource = null;
  });

  group('platform', () {
    test('currentOS is linux on the test host', () {
      expect(currentOS, AppOS.linux);
    });

    test('currentPlatform defaults to desktop', () {
      expect(currentPlatform, AppPlatform.desktop);
      expect(isDesktop, isTrue);
      expect(isMobile, isFalse);
      expect(isWeb, isFalse);
    });

    test('debugOverridePlatform overrides the category', () {
      debugOverridePlatform = AppPlatform.web;
      expect(currentPlatform, AppPlatform.web);
      expect(isWeb, isTrue);
      expect(isDesktop, isFalse);
    });

    test('currentInstallSource returns direct or systemPackage', () {
      // On the test host the executable lives under /home, so it is direct.
      expect(
        currentInstallSource == AppInstallSource.direct ||
            currentInstallSource == AppInstallSource.systemPackage,
        isTrue,
      );
    });

    test('currentStoreName is null for direct installs', () {
      debugOverrideInstallSource = AppInstallSource.direct;
      expect(currentStoreName, isNull);
    });

    test('currentStoreName maps store sources', () {
      debugOverrideInstallSource = AppInstallSource.playStore;
      expect(currentStoreName, 'Google Play');
      debugOverrideInstallSource = AppInstallSource.snapStore;
      expect(currentStoreName, 'Snap Store');
      debugOverrideInstallSource = AppInstallSource.flathub;
      expect(currentStoreName, 'Flathub');
    });

    test('resolveInstallSource honors the test override', () async {
      debugOverrideInstallSource = AppInstallSource.playStore;
      expect(await resolveInstallSource(), AppInstallSource.playStore);
    });

    test('resolveInstallSource matches sync detection off Android', () async {
      expect(await resolveInstallSource(), currentInstallSource);
    });
  });
}
