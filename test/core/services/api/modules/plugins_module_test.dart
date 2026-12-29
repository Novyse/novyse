import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/plugins/plugin_exception.dart';
import 'package:novyse/core/services/api/modules/plugins_module.dart';

import '../../../../helpers/fake_http.dart';
Map<String, dynamic> _pluginJson(String slug) => {
  'slug': slug,
  'name': 'Plugin $slug',
  'description': 'A plugin',
  'version': '1.0.0',
  'author': {'name': 'Novyse', 'url': 'https://novyse.com'},
  'capabilities': ['state'],
  'permissions': {
    'channels': ['chat'],
    'frame': ['https://novyse.com'],
  },
};

void main() {
  group('PluginRegistryModule.list', () {
    test('parses the library and every plugin', () async {
      final http = FakeHttp.always({
        'library': 'Official',
        'plugins': [_pluginJson('paint'), _pluginJson('chess')],
      });

      final res = await PluginsModule(http.dio).registry.list();

      expect(http.only.path, '/plugins');
      expect(res.library, 'Official');
      expect(res.plugins.map((p) => p.slug), ['paint', 'chess']);
      expect(res.plugins.first.name, 'Plugin paint');
      expect(res.plugins.first.channels, ['chat']);
      expect(res.plugins.first.frameOrigins, ['https://novyse.com']);
    });

    test('returns an empty library on a failed envelope', () async {
      final res = await PluginsModule(FakeHttp.failure().dio).registry.list();

      expect(res.library, isNull);
      expect(res.plugins, isEmpty);
    });

    test('tolerates a payload without plugins', () async {
      final res = await PluginsModule(
        FakeHttp.always({'library': 'Official'}).dio,
      ).registry.list();

      expect(res.library, 'Official');
      expect(res.plugins, isEmpty);
    });

    test('maps transport errors to PluginApiException', () async {
      final module = PluginsModule(FakeHttp.offline().dio).registry;

      await expectLater(
        module.list(),
        throwsA(
          isA<PluginApiException>()
              .having((e) => e.code, 'code', 'E_NETWORK')
              .having((e) => e.status, 'status', 0),
        ),
      );
    });
  });

  group('PluginRegistryModule.get', () {
    test('GETs the plugin by slug', () async {
      final http = FakeHttp.always(_pluginJson('paint'));

      final plugin = await PluginsModule(http.dio).registry.get('paint');

      expect(http.only.path, '/plugins/paint');
      expect(plugin.slug, 'paint');
      expect(plugin.version, '1.0.0');
    });

    test('reports E_UNAVAILABLE for a missing plugin', () async {
      final module = PluginsModule(
        FakeHttp.failure({'slug': 'paint'}).dio,
      ).registry;

      await expectLater(
        module.get('paint'),
        throwsA(
          isA<PluginApiException>()
              .having((e) => e.code, 'code', 'E_UNAVAILABLE')
              .having((e) => e.message, 'message', contains('paint')),
        ),
      );
    });
  });

  group('PluginActivityModule.snapshot', () {
    test('parses the server time and running activities', () async {
      final http = FakeHttp.always({
        'serverNow': 1735689600000,
        'activities': [
          {
            'instanceId': 'inst-1',
            'slug': 'paint',
            'version': '1.0.0',
            'startedBy': 'u1_s1',
            'startedAt': 100,
            'seq': 2,
            'truncated': false,
            'events': [
              {'seq': 1, 'sender': 'u1_s1', 'ts': 101, 'type': 'STATE'},
            ],
          },
        ],
      });

      final res = await PluginsModule(
        http.dio,
      ).activities.snapshot('chat-1', 3);

      expect(http.only.path, '/comms/activities');
      expect(http.only.query, {'chatUUID': 'chat-1', 'subID': 3});
      expect(res.serverNow, 1735689600000);
      expect(res.activities.single.instanceId, 'inst-1');
      expect(res.activities.single.events, hasLength(1));
    });

    test('returns an empty snapshot on a failed envelope', () async {
      final res = await PluginsModule(
        FakeHttp.failure().dio,
      ).activities.snapshot('chat-1', 3);

      expect(res.serverNow, 0);
      expect(res.activities, isEmpty);
    });
  });

  group('PluginActivityModule.start', () {
    test('POSTs the slug and returns the pinned instance', () async {
      final http = FakeHttp.always({
        'instanceId': 'inst-9',
        'slug': 'chess',
        'version': '2.0.0',
        'startedBy': 'u1_s1',
        'startedAt': 10,
        'seq': 0,
        'truncated': false,
        'events': <dynamic>[],
      });

      final instance = await PluginsModule(
        http.dio,
      ).activities.start('chat-1', 2, 'chess');

      expect(http.only.method, 'POST');
      expect(http.only.path, '/comms/activities/start');
      expect(http.only.json, {
        'chatUUID': 'chat-1',
        'subID': '2',
        'slug': 'chess',
      });
      expect(instance.instanceId, 'inst-9');
      expect(instance.slug, 'chess');
    });

    test('reports E_INTERNAL when the activity does not start', () async {
      final module = PluginsModule(
        FakeHttp.failure().dio,
      ).activities;

      await expectLater(
        module.start('chat-1', 2, 'chess'),
        throwsA(isA<PluginApiException>()),
      );
    });
  });

  group('PluginActivityModule.send', () {
    test('POSTs the event and returns the assigned sequence', () async {
      final http = FakeHttp.always({'seq': 12, 'ts': 99});

      final res = await PluginsModule(
        http.dio,
      ).activities.send('chat-1', 2, 'inst-1', 'DRAW', {'x': 1});

      expect(http.only.path, '/comms/activities/event');
      expect(http.only.json, {
        'chatUUID': 'chat-1',
        'subID': '2',
        'instanceId': 'inst-1',
        'type': 'DRAW',
        'data': {'x': 1},
      });
      expect(res.seq, 12);
      expect(res.ts, 99);
    });

    test('omits a null payload', () async {
      final http = FakeHttp.always({'seq': 1, 'ts': 2});

      await PluginsModule(
        http.dio,
      ).activities.send('chat-1', 2, 'inst-1', 'STATE', null);

      expect(http.only.json.containsKey('data'), isFalse);
    });

    test('reports E_INTERNAL when the event is not stored', () async {
      final module = PluginsModule(FakeHttp.failure().dio).activities;

      await expectLater(
        module.send('chat-1', 2, 'inst-1', 'STATE', null),
        throwsA(
          isA<PluginApiException>()
              .having((e) => e.code, 'code', 'E_INTERNAL'),
        ),
      );
    });
  });

  group('PluginActivityModule files', () {
    test('prepareFile reserves the upload and returns the URLs', () async {
      final http = FakeHttp.always({
        'fileUUID': 'file-1',
        'uploadURL': 'https://s3.test/put',
        'expiresAt': '2026-01-01T00:00:00Z',
      });

      final res = await PluginsModule(http.dio).activities.prepareFile(
        'chat-1',
        2,
        'inst-1',
        'a.png',
        'image/png',
        12,
      );

      expect(http.only.path, '/comms/activities/files/prepare');
      expect(http.only.json['name'], 'a.png');
      expect(http.only.json['size'], 12);
      expect(res.fileUUID, 'file-1');
      expect(res.uploadURL, 'https://s3.test/put');
      expect(res.expiresAt, '2026-01-01T00:00:00Z');
    });

    test('confirm POSTs the reserved file', () async {
      final http = FakeHttp.always(null);

      await PluginsModule(http.dio).files.confirm(
        'chat-1',
        2,
        'inst-1',
        'file-1',
      );

      expect(http.only.path, '/comms/activities/files/confirm');
      expect(http.only.json['fileUUID'], 'file-1');
    });

    test('download parses the file metadata', () async {
      final http = FakeHttp.always({
        'downloadURL': 'https://s3.test/get',
        'name': 'a.png',
        'size': 12,
        'mimeType': 'image/png',
      });

      final res = await PluginsModule(http.dio).files.download(
        'chat-1',
        2,
        'inst-1',
        'file-1',
      );

      expect(http.only.path, '/comms/activities/files/download');
      expect(http.only.query['fileUUID'], 'file-1');
      expect(res.downloadURL, 'https://s3.test/get');
      expect(res.size, 12);
      expect(res.mimeType, 'image/png');
    });

    test('download returns nulls on a failed envelope', () async {
      final res = await PluginsModule(FakeHttp.failure().dio).files.download(
        'chat-1',
        2,
        'inst-1',
        'file-1',
      );

      expect(res.downloadURL, isNull);
      expect(res.name, isNull);
      expect(res.size, isNull);
      expect(res.mimeType, isNull);
    });

    test('remove DELETEs the temp file', () async {
      final http = FakeHttp.always(null);

      await PluginsModule(http.dio).files.remove(
        'chat-1',
        2,
        'inst-1',
        'file-1',
      );

      expect(http.only.method, 'DELETE');
      expect(http.only.path, '/comms/activities/files/file');
    });
  });

  group('PluginActivityModule.stop', () {
    test('swallows a 404 for an already stopped activity', () async {
      final http = FakeHttp.replying((options) {
        throw DioException(
          requestOptions: options,
          response: Response<dynamic>(requestOptions: options, statusCode: 404),
        );
      });

      await expectLater(
        PluginsModule(http.dio).activities.stop('chat-1', 2, 'inst-1'),
        completes,
      );
    });

    test('maps other errors to PluginApiException', () async {
      final module = PluginsModule(FakeHttp.offline().dio).activities;

      await expectLater(
        module.stop('chat-1', 2, 'inst-1'),
        throwsA(isA<PluginApiException>()),
      );
    });
  });
}
