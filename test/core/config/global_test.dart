import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/config/global.dart';

void main() {
  // Expectations derive from the define, so this file is green with and without
  // `--dart-define=APP_BRANCH=production`.
  const isProd = branch == 'production';
  const devSuffix = isProd ? '' : '.dev';

  test('branch matches the APP_BRANCH define', () {
    const expected = String.fromEnvironment(
      'APP_BRANCH',
      defaultValue: 'development',
    );
    expect(branch, expected);
  });

  test('describes the active deployment', () {
    expect(appName, isProd ? 'Novyse' : 'Novyse.dev');
    expect(appId, isProd ? 'com.novyse' : 'com.novyse.dev');
    expect(desktopId, isProd ? 'com.novyse.novyse' : 'com.novyse.dev.novyse');
    expect(appScheme, isProd ? 'novyse' : 'novyse.dev');
    expect(installerName, isProd ? 'Novyse-Setup' : 'Novyse.dev-Setup');
    expect(packageName, isProd ? 'novyse' : 'novyse-dev');
    expect(updateChannel, isProd ? 'production' : 'dev');
  });

  test('exposes the app metadata', () {
    expect(appVersion, matches(RegExp(r'^\d+\.\d+\.\d+')));
    expect(appDescription, contains('Communications'));
    expect(authorName, 'Novyse');
    expect(authorEmail, contains('@'));
    expect(projectLicense, 'GPL-3.0-or-later');
    expect(metadataLicense, 'CC0-1.0');
  });

  test('builds the copyright with the current year', () {
    expect(currentYear, DateTime.now().year);
    expect(copyright, contains('${DateTime.now().year}'));
    expect(copyright, startsWith('Copyright ©'));
  });

  test('builds the domains for the active branch', () {
    expect(getDomain('api'), 'api$devSuffix.novyse.com');
    expect(getDomain('auth'), 'auth$devSuffix.novyse.com');
    expect(getDomain('staging'), 'staging$devSuffix.novyse.com');
  });

  test('builds the service URLs from the domains', () {
    expect(apiBaseUrl, 'https://api$devSuffix.novyse.com');
    expect(authBaseUrl, 'https://auth$devSuffix.novyse.com');
    expect(
      realtimeBaseUrl,
      'wss://realtime$devSuffix.novyse.com/connection/websocket',
    );
    expect(appUrl, isProd ? 'https://app.novyse.com' : 'http://localhost:8081');
  });

  test('builds the store and project URLs', () {
    expect(playStoreUrl, contains('id=$appId'));
    expect(playStoreMarketUrl, 'market://details?id=$appId');
    expect(latestReleaseUrl, '$releasesUrl/latest');
    expect(githubRepoUrl, 'https://github.com/Novyse/novyse');
    expect(issuesUrl, '$githubRepoUrl/issues');
    expect(releasesUrl, '$githubRepoUrl/releases');
    expect(
      desktopUpdaterArchiveUrl,
      '$releasesUrl/latest/download/app-archive.json',
    );
    expect(appStoreUrl, startsWith('https://apps.apple.com/'));
    expect(snapStoreUrl, startsWith('https://snapcraft.io/'));
    expect(flathubUrl, 'https://flathub.org/apps/com.novyse.novyse');
  });

  test('declares the platform categories and keys', () {
    expect(webCategories, containsAll(['social', 'productivity', 'utilities']));
    expect(linuxCategories, contains('Chat'));
    expect(macOSCategory, 'public.app-category.social-networking');
    expect(cloudflareTurnstilePublic, isNotEmpty);
    expect(tinyAppUrl, isNotEmpty);
  });
}
