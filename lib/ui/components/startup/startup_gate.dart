import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/app.dart';
import 'package:novyse/core/bootstrap/app_bootstrap.dart';
import 'package:novyse/core/config/global.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart'
    show sharedPreferencesProvider;

const _splashLogoAsset = 'assets/images/novyse-icon-logo.png';

ThemeData _startupTheme(Brightness brightness) {
  final settings = SettingsCatalog.defaults;
  return AppTheme.build(
    brightness: brightness,
    palette: paletteFromSettings(settings),
    surface: surfaceFromSetting(settings['appearance.surfaceMode']),
  );
}

ThemeMode _startupThemeMode() =>
    themeModeFromSetting(SettingsCatalog.defaults['appearance.themeMode']);

/// Shows a splash while [AppBootstrap] runs the critical startup phases.
///
/// When the critical work is done, builds the real app with the loaded
/// preferences and starts the deferred startup work after the first frame.
class StartupGate extends StatefulWidget {
  const StartupGate({
    super.key,
    required this.args,
    this.starter = AppBootstrap.start,
    this.appBuilder = _defaultAppBuilder,
  });

  final List<String> args;
  final StartupBootstrapStarter starter;
  final Widget Function() appBuilder;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

Widget _defaultAppBuilder() => const MyApp();

class _StartupGateState extends State<StartupGate> {
  StartupBootstrap? _bootstrap;
  AppBootstrapResult? _result;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    final bootstrap = widget.starter(widget.args);
    _bootstrap = bootstrap;
    unawaited(
      bootstrap.ready.then(
        (result) {
          if (!mounted || _bootstrap != bootstrap) return;
          setState(() => _result = result);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _bootstrap != bootstrap) return;
            bootstrap.logReady();
            unawaited(bootstrap.startDeferred());
          });
        },
        onError: (Object error, StackTrace stack) {
          if (!mounted || _bootstrap != bootstrap) return;
          setState(() => _error = error);
        },
      ),
    );
  }

  void _retry() {
    setState(() {
      _bootstrap = null;
      _result = null;
      _error = null;
    });
    _start();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return StartupErrorView(onRetry: _retry);
    }
    final result = _result;
    if (result == null) {
      return const StartupSplash();
    }
    return ProviderScope(
      key: ObjectKey(result),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(result.preferences),
      ],
      child: widget.appBuilder(),
    );
  }
}

/// First frame shown while the critical startup phases are running.
class StartupSplash extends StatelessWidget {
  const StartupSplash({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _startupTheme(Brightness.light),
      darkTheme: _startupTheme(Brightness.dark),
      themeMode: _startupThemeMode(),
      home: Scaffold(
        body: Center(
          child: Image.asset(
            _splashLogoAsset,
            width: 112,
            height: 112,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// Shown when a required startup phase fails; [onRetry] starts them again.
class StartupErrorView extends StatelessWidget {
  const StartupErrorView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: supportedLocales,
      theme: _startupTheme(Brightness.light),
      darkTheme: _startupTheme(Brightness.dark),
      themeMode: _startupThemeMode(),
      home: Builder(
        builder: (context) {
          final l10n = context.l10n;
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      _splashLogoAsset,
                      width: 56,
                      height: 56,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      appName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.messageActionFailed,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: onRetry,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
