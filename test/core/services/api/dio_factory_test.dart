import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/config/global.dart' as config;
import 'package:novyse/core/events/event_bus.dart';
import 'package:novyse/core/events/events.dart';
import 'package:novyse/core/services/api/dio_factory.dart';
import 'package:novyse/core/utils/platform.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.statusCode, {this.body = '{"ok":true}'});

  final int statusCode;
  final String body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('builds the base options with platform headers', () {
    final dio = createDefaultDio();

    expect(dio.options.baseUrl, config.apiBaseUrl);
    expect(dio.options.connectTimeout, const Duration(seconds: 10));
    expect(dio.options.receiveTimeout, const Duration(seconds: 10));
    expect(dio.options.headers['x-platform'], currentPlatform.name);
    expect(dio.options.headers['x-operating-system'], currentOS.name);
    expect(dio.options.headers['x-app-version'], config.appVersion);
    expect(dio.interceptors, isNotEmpty);
  });

  test('merges the extra headers', () {
    final dio = createDefaultDio(extraHeaders: {'x-test': 'yes'});

    expect(dio.options.headers['x-test'], 'yes');
    expect(dio.options.headers['x-platform'], currentPlatform.name);
  });

  test('keeps the Authorization header untouched on skipAuth', () async {
    final dio = createDefaultDio();
    final adapter = _FakeAdapter(200);
    dio.httpClientAdapter = adapter;

    final response = await dio.get<void>(
      '/ping',
      options: Options(extra: {'skipAuth': true}),
    );

    expect(response.statusCode, 200);
    expect(adapter.lastRequest!.headers.containsKey('Authorization'), isFalse);
  });

  test('sends a correlation identifier on every request', () async {
    final dio = createDefaultDio();
    final adapter = _FakeAdapter(200);
    dio.httpClientAdapter = adapter;

    await dio.get<void>('/ping', options: Options(extra: {'skipAuth': true}));

    final id = adapter.lastRequest!.headers['X-Correlation-ID'];
    expect(id, isA<String>());
    expect((id! as String).isNotEmpty, isTrue);
  });

  test('emits the update event on 426', () async {
    final dio = createDefaultDio();
    dio.httpClientAdapter = _FakeAdapter(
      426,
      body: '{"data":{"minVersion":"9.9.9"}}',
    );
    final events = <ClientUpdateRequiredEvent>[];
    final sub = EventBus.instance.on<ClientUpdateRequiredEvent>().listen(
      events.add,
    );
    addTearDown(sub.cancel);

    await expectLater(
      dio.get<void>('/ping', options: Options(extra: {'skipAuth': true})),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);

    expect(events, hasLength(1));
    expect(events.single.minVersion, '9.9.9');
  });

  test('forwards other errors without the update event', () async {
    final dio = createDefaultDio();
    dio.httpClientAdapter = _FakeAdapter(500, body: '{}');
    final events = <ClientUpdateRequiredEvent>[];
    final sub = EventBus.instance.on<ClientUpdateRequiredEvent>().listen(
      events.add,
    );
    addTearDown(sub.cancel);

    await expectLater(
      dio.get<void>('/ping', options: Options(extra: {'skipAuth': true})),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);

    expect(events, isEmpty);
  });
}
