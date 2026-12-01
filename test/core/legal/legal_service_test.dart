import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/legal/legal_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_http.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<SharedPreferences> prefs() => SharedPreferences.getInstance();

  group('LegalDocument', () {
    test('exposes the bundled asset and endpoint path', () {
      expect(LegalDocument.privacy.asset, 'legal/privacy-policy.md');
      expect(LegalDocument.privacy.endpointPath, 'privacy');
      expect(LegalDocument.terms.asset, 'legal/terms-of-service.md');
      expect(LegalDocument.terms.endpointPath, 'tos');
      expect(LegalDocument.license.asset, 'LICENSE');
      expect(LegalDocument.license.endpointPath, 'license');
    });
  });

  group('load', () {
    test('returns the cached copy when present', () async {
      SharedPreferences.setMockInitialValues({
        'legal_content_privacy': 'cached privacy',
      });
      final service = LegalService(client: FakeHttp.always(null).dio);

      final content = await service.load(LegalDocument.privacy);

      expect(content, 'cached privacy');
    });

    test('falls back to the bundled asset without a cache', () async {
      final service = LegalService(client: FakeHttp.always(null).dio);

      final content = await service.load(LegalDocument.license);

      expect(content, contains('GNU'));
    });

    test('ignores an empty cached copy', () async {
      SharedPreferences.setMockInitialValues({'legal_content_license': ''});
      final service = LegalService(client: FakeHttp.always(null).dio);

      final content = await service.load(LegalDocument.license);

      expect(content, isNotEmpty);
      expect(content, contains('GNU'));
    });
  });

  group('prefetch', () {
    test('stores the fetched content and hash', () async {
      final http = FakeHttp.replying(
        (_) => {'content': 'remote tos', 'hash': 'h1'},
      );
      final service = LegalService(client: http.dio);

      await service.prefetch();

      final preferences = await prefs();
      expect(preferences.getString('legal_content_terms'), 'remote tos');
      expect(preferences.getString('legal_hash_terms'), 'h1');
      expect(http.requests, hasLength(LegalDocument.values.length));
      expect(
        http.requests.first.path,
        contains('/legal/'),
      );
    });

    test('sends the cached hash as an ETag', () async {
      SharedPreferences.setMockInitialValues({'legal_hash_privacy': 'old'});
      final http = FakeHttp.replying(
        (options) => options.path.endsWith('/privacy')
            ? {'content': 'fresh', 'hash': 'new'}
            : {'content': ''},
      );

      await LegalService(client: http.dio).prefetch();

      final privacy = http.requests.firstWhere(
        (r) => r.path.endsWith('/privacy'),
      );
      expect(privacy.options.headers['If-None-Match'], '"old"');
    });

    test('keeps the cached copy on a failed response', () async {
      SharedPreferences.setMockInitialValues({
        'legal_content_terms': 'stale',
      });
      final service = LegalService(
        client: FakeHttp.replying((_) => const {'success': false}).dio,
      );

      await service.prefetch();

      expect(
        (await prefs()).getString('legal_content_terms'),
        'stale',
      );
    });

    test('ignores empty or missing content payloads', () async {
      final service = LegalService(
        client: FakeHttp.replying((_) => {'content': '', 'hash': 'h'}).dio,
      );

      await service.prefetch();

      expect(
        (await prefs()).getString('legal_content_privacy'),
        isNull,
      );
    });

    test('never throws when the transport is offline', () async {
      final service = LegalService(client: FakeHttp.offline().dio);

      await expectLater(service.prefetch(), completes);
    });
  });
}
