import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/config/global.dart';

void main() {
  test('describes the development deployment', () {
    expect(branch, 'development');
    expect(appName, 'Novyse.dev');
    expect(appId, 'com.novyse.dev');
    expect(desktopId, 'com.novyse.dev.novyse');
    expect(appScheme, 'novyse.dev');
    expect(installerName, 'Novyse.dev-Setup');
    expect(packageName, 'novyse-dev');
    expect(updateChannel, 'dev');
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

  test('builds the development domains', () {
    expect(getDomain('api'), 'api.dev.novyse.com');
    expect(getDomain('auth'), 'auth.dev.novyse.com');
    expect(getDomain('staging'), 'staging.dev.novyse.com');
  });

  test('builds the service URLs from the domains', () {
    expect(apiBaseUrl, 'https://api.dev.novyse.com');
    expect(authBaseUrl, 'https://auth.dev.novyse.com');
    expect(
      realtimeBaseUrl,
      'wss://realtime.dev.novyse.com/connection/websocket',
    );
    expect(appUrl, 'http://localhost:8081');
  });

  test('builds the store and project URLs', () {
    expect(playStoreUrl, contains('id=$appId'));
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
