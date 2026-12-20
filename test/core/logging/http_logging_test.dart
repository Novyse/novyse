import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/logging/correlation.dart';
import 'package:novyse/core/logging/http_logging.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_sink_api.dart';
import 'package:novyse/core/logging/log_writer.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(
    this.body, {
    this.status = 200,
    this.headers = const <String, List<String>>{},
  });

  final String body;
  final int status;
  final Map<String, List<String>> headers;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      body,
      status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
        ...headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryLogSink sink;
  final List<Dio> clients = <Dio>[];

  Dio withAdapter(_FakeAdapter adapter) {
    final client = Dio(BaseOptions(baseUrl: 'https://api.novyse.test'));
    client.httpClientAdapter = adapter;
    client.interceptors.add(HttpLoggingInterceptor());
    clients.add(client);
    return client;
  }

  List<Map<String, Object?>> parse(List<String> lines) {
    return lines
        .map((line) => jsonDecode(line) as Map<String, Object?>)
        .toList();
  }

  Future<List<Map<String, Object?>>> records() async =>
      parse(await sink.read());

  setUp(() {
    sink = MemoryLogSink();
    AppLog.configure(writer: LogWriter(sink: sink));
  });

  tearDown(() {
    AppLog.reset();
    for (final client in clients) {
      client.close(force: true);
    }
    clients.clear();
  });

  test('a successful call logs request and response with timing', () async {
    final adapter = _FakeAdapter('{"ok":true,"items":[1,2]}');
    final dio = withAdapter(adapter);

    await dio.get<Object?>(
      '/chat/messages',
      queryParameters: <String, Object?>{'q': 'private search'},
    );
    await AppLog.flush();

    final parsed = await records();
    expect(parsed.map((record) => record['evt']), <String>[
      'http.request',
      'http.response',
    ]);

    final request = parsed.first;
    expect(request['app'], isA<Map<String, Object?>>());
    expect((request['app']! as Map<String, Object?>)['version'], isA<String>());

    final response = parsed.last;
    final responseData = response['data']! as Map<String, Object?>;
    final http = responseData['http']! as Map<String, Object?>;
    expect(http['method'], 'GET');
    expect(http['path'], '/chat/messages');
    expect(http['status'], 200);
    expect(http['durationMs'], isA<int>());
    expect(http['resBytes'], greaterThan(0));

    final correlationId = http['correlationId'];
    expect(correlationId, isA<String>());
    expect((correlationId! as String).isNotEmpty, isTrue);
    expect(adapter.requests.single.headers['X-Correlation-ID'], correlationId);

    final requestData = request['data']! as Map<String, Object?>;
    final requestHttp = requestData['http']! as Map<String, Object?>;
    expect(requestHttp['correlationId'], correlationId);

    final session = response['session']! as Map<String, Object?>;
    expect(session['appSessionId'], isA<String>());
    expect(session.containsKey('correlationId'), isFalse);

    final responseShape = responseData['response']! as Map<String, Object?>;
    final responseFields = responseShape['fields']! as Map<String, Object?>;
    expect(responseFields['ok'], <String, Object?>{
      'present': true,
      'type': 'bool',
    });

    final encoded = jsonEncode(parsed);
    expect(encoded, isNot(contains('private search')));
  });

  test('the request body is a shape, never the values', () async {
    final dio = withAdapter(_FakeAdapter('{"ok":true}'));

    await dio.post<Object?>(
      '/message/send',
      data: <String, Object?>{
        'chatUUID': 'c_7d2a',
        'content': 'a private message',
        'attachments': <String>['one.pdf', 'two.pdf'],
      },
    );
    await AppLog.flush();

    final request = (await records()).first;
    final data = request['data']! as Map<String, Object?>;
    final body = data['request']! as Map<String, Object?>;
    final fields = body['fields']! as Map<String, Object?>;

    expect(fields['content'], <String, Object?>{
      'present': true,
      'type': 'string',
      'len': 17,
    });
    expect(fields['attachments'], <String, Object?>{
      'present': true,
      'type': 'array',
      'count': 2,
    });

    final encoded = jsonEncode(await records());
    expect(encoded, isNot(contains('a private message')));
    expect(encoded, isNot(contains('one.pdf')));
  });

  test('an error logs status, transport and retryability', () async {
    final dio = withAdapter(
      _FakeAdapter('{"error":"bad request"}', status: 422),
    );

    await expectLater(
      dio.post<Object?>(
        '/message/send',
        data: <String, Object?>{'content': 'x'},
      ),
      throwsA(isA<DioException>()),
    );
    await AppLog.flush();

    final parsed = await records();
    expect(parsed.map((record) => record['evt']), <String>[
      'http.request',
      'http.error',
    ]);

    final error = parsed.last;
    final errorData = error['data']! as Map<String, Object?>;
    final http = errorData['http']! as Map<String, Object?>;
    expect(http['status'], 422);
    expect(http['transport'], 'badResponse');
    expect(http['retryable'], isFalse);
    expect(http['durationMs'], isA<int>());

    final err = error['err']! as Map<String, Object?>;
    expect(err['type'], 'DioException');
  });

  test('a 5xx is marked retryable', () async {
    final dio = withAdapter(_FakeAdapter('{}', status: 503));

    await expectLater(
      dio.get<Object?>('/health'),
      throwsA(isA<DioException>()),
    );
    await AppLog.flush();

    final error = (await records()).last;
    final errorData = error['data']! as Map<String, Object?>;
    final http = errorData['http']! as Map<String, Object?>;
    expect(http['retryable'], isTrue);
  });

  test('authorization is never written, safe headers are', () async {
    final dio = withAdapter(_FakeAdapter('{}'));

    await dio.get<Object?>(
      '/me',
      options: Options(
        headers: <String, Object?>{
          'Authorization': 'Bearer super-secret-token',
          'x-platform': 'linux',
        },
      ),
    );
    await AppLog.flush();

    final request = (await records()).first;
    final data = request['data']! as Map<String, Object?>;
    final headers = data['headers']! as Map<String, Object?>;

    expect(headers['x-platform'], 'linux');
    expect(headers.containsKey('authorization'), isFalse);
    expect(jsonEncode(await records()), isNot(contains('super-secret-token')));
  });

  test('a correlation scope is reused for the request', () async {
    final adapter = _FakeAdapter('{}');
    final dio = withAdapter(adapter);

    await CorrelationId.run(() => dio.get<Object?>('/me'), id: 'corr-flow-1');
    await AppLog.flush();

    final parsed = await records();
    final data = parsed.first['data']! as Map<String, Object?>;
    final http = data['http']! as Map<String, Object?>;
    expect(http['correlationId'], 'corr-flow-1');
    expect(adapter.requests.single.headers['X-Correlation-ID'], 'corr-flow-1');
    expect(data.containsKey('correlationId'), isFalse);
  });

  test('the authentication session header is never recorded', () async {
    final dio = withAdapter(
      _FakeAdapter(
        '{}',
        headers: <String, List<String>>{
          'x-set-session-id': <String>['srv_7b21'],
        },
      ),
    );

    await dio.get<Object?>('/me');
    await AppLog.flush();

    final encoded = jsonEncode(await records());
    expect(encoded, isNot(contains('srv_7b21')));
    expect(encoded, isNot(contains('sessionId')));
    expect(encoded, contains('correlationId'));
  });

  test('multipart bodies log a field/file shape and byte count', () async {
    final dio = withAdapter(_FakeAdapter('{"ok":true}'));
    final form = FormData.fromMap(<String, Object?>{
      'title': 'report',
      'file': MultipartFile.fromBytes(<int>[1, 2, 3, 4], filename: 'a.bin'),
    });

    await dio.post<Object?>('/upload', data: form);
    await AppLog.flush();

    final request = (await records()).first;
    final data = request['data']! as Map<String, Object?>;
    final http = data['http']! as Map<String, Object?>;
    final shape = data['request']! as Map<String, Object?>;
    expect(http['reqBytes'], greaterThan(0));
    expect(shape['type'], 'form');
    expect(shape['fields'], 1);
    expect(shape['files'], 1);
  });

  test('raw byte bodies log their byte length', () async {
    final dio = withAdapter(_FakeAdapter('{}'));

    await dio.post<Object?>(
      '/bytes',
      data: Uint8List.fromList(<int>[9, 8, 7]),
      options: Options(contentType: 'application/octet-stream'),
    );
    await AppLog.flush();

    final request = (await records()).first;
    final data = request['data']! as Map<String, Object?>;
    final http = data['http']! as Map<String, Object?>;
    final shape = data['request']! as Map<String, Object?>;
    expect(http['reqBytes'], 3);
    expect(shape, <String, Object?>{'type': 'bytes', 'len': 3});
  });
}
