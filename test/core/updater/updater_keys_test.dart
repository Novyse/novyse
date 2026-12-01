import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/config/global.dart' as config;
import 'package:novyse/core/updater/updater_keys.dart';

void main() {
  test('declares at least one trusted release key', () {
    expect(trustedReleasePublicKeys, isNotEmpty);
  });

  test('every key id carries a base64 ed25519 public key', () {
    for (final entry in trustedReleasePublicKeys.entries) {
      expect(entry.key, startsWith('release-'));
      expect(entry.value, isNotEmpty);
      expect(entry.value, endsWith('='));
      expect(entry.value, isNot(contains(' ')));
    }
  });

  test('points the production feed at the desktop archive', () {
    expect(
      productionAppArchiveUrl.toString(),
      config.desktopUpdaterArchiveUrl,
    );
    expect(productionAppArchiveUrl.scheme, 'https');
    expect(productionAppArchiveUrl.path, endsWith('app-archive.json'));
  });
}
