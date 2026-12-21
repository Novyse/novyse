import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/appicon/app_icon_binder.dart';
import 'package:novyse/core/appicon/app_icon_catalog.dart';
import 'package:novyse/core/appicon/app_icon_service.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/utils/platform.dart';

class _Settings extends SettingsController {
  _Settings(this.seed);

  final Map<String, Object?> seed;

  @override
  Map<String, Object?> build() => Map<String, Object?>.of(seed);

  void put(String key, Object? value) {
    state = <String, Object?>{...state, key: value};
  }
}

void main() {
  tearDown(() => debugOverridePlatform = null);

  Future<ProviderContainer> pumpBinder(
    WidgetTester tester, {
    required Map<String, Object?> settings,
    required AppIconService service,
  }) async {
    final container = ProviderContainer(
      overrides: [
        settingsControllerProvider.overrideWith(() => _Settings(settings)),
        appIconServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: AppIconBinder(child: Text('child')),
        ),
      ),
    );
    await tester.pump();
    return container;
  }

  testWidgets('desktop applies the saved icon and reacts to changes', (
    tester,
  ) async {
    debugOverridePlatform = AppPlatform.desktop;
    final applied = <String>[];
    final container = await pumpBinder(
      tester,
      settings: {AppIconCatalog.iconKey: 'sakura'},
      service: AppIconService(
        applyDesktop: (iconId) async {
          applied.add(iconId);
          return true;
        },
      ),
    );

    expect(find.text('child'), findsOneWidget);
    expect(applied, ['sakura']);

    // Reloading other settings does not reapply the same icon.
    final settings =
        container.read(settingsControllerProvider.notifier) as _Settings;
    settings.put('theme.mode', 'dark');
    await tester.pump();
    expect(applied, ['sakura']);

    // A new icon id is applied once.
    settings.put(AppIconCatalog.iconKey, 'dark');
    await tester.pump();
    expect(applied, ['sakura', 'dark']);
    settings.put(AppIconCatalog.iconKey, 'dark');
    await tester.pump();
    expect(applied, ['sakura', 'dark']);
  });

  testWidgets('a missing setting restores the default icon', (tester) async {
    debugOverridePlatform = AppPlatform.desktop;
    final applied = <String>[];
    await pumpBinder(
      tester,
      settings: const {},
      service: AppIconService(
        applyDesktop: (iconId) async {
          applied.add(iconId);
          return true;
        },
      ),
    );

    expect(applied, [AppIconCatalog.defaultIconId]);
  });

  testWidgets('web applies the favicon backend', (tester) async {
    debugOverridePlatform = AppPlatform.web;
    final applied = <String>[];
    await pumpBinder(
      tester,
      settings: {AppIconCatalog.iconKey: 'sakura'},
      service: AppIconService(
        applyFavicon: (iconId) async {
          applied.add(iconId);
          return true;
        },
      ),
    );

    expect(applied, ['sakura']);
  });

  testWidgets('mobile leaves the launcher icon to the OS', (tester) async {
    debugOverridePlatform = AppPlatform.mobile;
    var calls = 0;
    await pumpBinder(
      tester,
      settings: {AppIconCatalog.iconKey: 'sakura'},
      service: AppIconService(
        isSupported: () async => true,
        changeIcon: (_) async => calls++,
        applyDesktop: (_) async {
          calls++;
          return true;
        },
        applyFavicon: (_) async {
          calls++;
          return true;
        },
      ),
    );

    expect(calls, 0);
  });
}
