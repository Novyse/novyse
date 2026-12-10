import 'package:flutter_test/flutter_test.dart';

import 'package:novyse/core/appicon/app_icon_service.dart';
import 'package:novyse/core/utils/platform.dart';

void main() {
  tearDown(() {
    debugOverridePlatform = null;
  });

  test('desktop apply goes through the desktop backend', () async {
    debugOverridePlatform = AppPlatform.desktop;
    String? desktopId;
    String? mobileAlias;
    final service = AppIconService(
      isSupported: () async => false,
      changeIcon: (alias) async => mobileAlias = alias,
      applyDesktop: (iconId) async {
        desktopId = iconId;
        return true;
      },
    );

    // debugOverridePlatform makes the desktop branch deterministic on any
    // host, so this exercises the desktop path everywhere.
    await service.applyIconId('sakura');
    expect(desktopId, 'sakura');
    expect(mobileAlias, isNull);
  });

  test('applyAlias maps null to the default glyph id', () async {
    debugOverridePlatform = AppPlatform.desktop;
    String? applied;
    final service = AppIconService(
      isSupported: () async => true,
      changeIcon: (alias) async {},
      applyDesktop: (iconId) async {
        applied = iconId;
        return true;
      },
    );
    await service.applyAlias(null);
    expect(applied, 'white');
  });

  test('mobile apply goes through the launcher-icon backend', () async {
    debugOverridePlatform = AppPlatform.mobile;
    String? alias;
    String? desktopId;
    final service = AppIconService(
      isSupported: () async => true,
      changeIcon: (value) async => alias = value,
      applyDesktop: (iconId) async {
        desktopId = iconId;
        return true;
      },
    );

    await service.applyIconId('sakura');

    expect(alias, isNotNull);
    expect(desktopId, isNull);
  });

  test('web apply goes through the favicon backend', () async {
    debugOverridePlatform = AppPlatform.web;
    String? faviconId;
    final service = AppIconService(
      applyFavicon: (iconId) async {
        faviconId = iconId;
        return true;
      },
    );

    await service.applyIconId('sakura');

    expect(faviconId, 'sakura');
  });

  test('supportsDynamicIcons is true on desktop and web without asking', () async {
    var asked = 0;
    final service = AppIconService(
      isSupported: () async {
        asked++;
        return false;
      },
    );

    debugOverridePlatform = AppPlatform.desktop;
    expect(await service.supportsDynamicIcons, isTrue);

    debugOverridePlatform = AppPlatform.web;
    expect(await service.supportsDynamicIcons, isTrue);

    expect(asked, 0);
  });

  test('mobile support is asked from the plugin and errors are swallowed', () async {
    debugOverridePlatform = AppPlatform.mobile;

    expect(
      await AppIconService(isSupported: () async => true).supportsDynamicIcons,
      isTrue,
    );
    expect(
      await AppIconService(
        isSupported: () async => throw StateError('boom'),
      ).supportsDynamicIcons,
      isFalse,
    );
  });

  test('unsupported platforms skip the apply entirely', () async {
    debugOverridePlatform = AppPlatform.mobile;
    var calls = 0;
    final service = AppIconService(
      isSupported: () async => false,
      changeIcon: (_) async => calls++,
      applyDesktop: (_) async {
        calls++;
        return true;
      },
      applyFavicon: (_) async {
        calls++;
        return true;
      },
    );

    await service.applyIconId('sakura');

    expect(calls, 0);
  });

  test('currentAlias is null outside mobile', () async {
    debugOverridePlatform = AppPlatform.desktop;

    expect(await AppIconService().currentAlias(), isNull);
  });

  test('currentAlias reports the mobile alias and tolerates failures', () async {
    debugOverridePlatform = AppPlatform.mobile;

    expect(
      await AppIconService(
        isSupported: () async => true,
        currentIcon: () async => 'sakura',
      ).currentAlias(),
      'sakura',
    );
    expect(
      await AppIconService(
        isSupported: () async => true,
        currentIcon: () async => throw StateError('boom'),
      ).currentAlias(),
      isNull,
    );
    expect(
      await AppIconService(isSupported: () async => false).currentAlias(),
      isNull,
    );
  });
}
