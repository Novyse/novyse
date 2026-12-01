import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  tearDown(() {
    debugOverridePlatform = null;
    debugOverrideInstallSource = null;
  });

  group('currentPlatform', () {
    test('reports the detected platform by default', () {
      expect(AppPlatform.values, contains(currentPlatform));
    });

    test('honours the debug override', () {
      debugOverridePlatform = AppPlatform.desktop;
      expect(isDesktop, isTrue);
      expect(isMobile, isFalse);
      expect(isWeb, isFalse);

      debugOverridePlatform = AppPlatform.mobile;
      expect(isMobile, isTrue);
      expect(isDesktop, isFalse);

      debugOverridePlatform = AppPlatform.web;
      expect(isWeb, isTrue);
    });
  });

  group('currentOS', () {
    test('is a known OS', () {
      expect(AppOS.values, contains(currentOS));
    });
  });

  group('currentStoreName', () {
    test('maps store-managed install sources to their names', () {
      debugOverrideInstallSource = AppInstallSource.playStore;
      expect(currentStoreName, 'Google Play');

      debugOverrideInstallSource = AppInstallSource.snapStore;
      expect(currentStoreName, 'Snap Store');

      debugOverrideInstallSource = AppInstallSource.flathub;
      expect(currentStoreName, 'Flathub');
    });

    test('returns null for direct and system package installs', () {
      debugOverrideInstallSource = AppInstallSource.direct;
      expect(currentStoreName, isNull);

      debugOverrideInstallSource = AppInstallSource.systemPackage;
      expect(currentStoreName, isNull);
    });
  });
}
