import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/services/profile_picture_service.dart';
import 'package:novyse/core/storage/file/file_storage.dart';
import 'package:novyse/ui/components/avatar/avatar_backdrop.dart';
import 'package:path/path.dart' as p;

void main() {
  test('gradientFromScheme uses primary container then primary', () {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2563EB),
      dynamicSchemeVariant: DynamicSchemeVariant.content,
    );
    expect(AvatarBackdrop.gradientFromScheme(scheme), [
      scheme.primaryContainer,
      scheme.primary,
    ]);
  });

  testWidgets('undecodable bytes yield no gradient', (tester) async {
    final gradient = await AvatarBackdrop.gradientFromBytes(
      Uint8List.fromList([1, 2, 3, 4]),
    );

    expect(gradient, isNull);
  });

  test('both backdrop providers short-circuit on empty arguments', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final byUUID = await container.read(
      avatarBackdropGradientProvider((
        pfpUUID: '',
        brightness: Brightness.light,
      )).future,
    );
    final byUri = await container.read(
      avatarBackdropUriGradientProvider((uri: '', brightness: Brightness.dark))
          .future,
    );

    expect(byUUID, isNull);
    expect(byUri, isNull);
  });

  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  testWidgets('valid bytes yield a gradient in both brightnesses', (
    tester,
  ) async {
    final light = await tester.runAsync(
      () => AvatarBackdrop.gradientFromBytes(png),
    );
    final dark = await tester.runAsync(
      () => AvatarBackdrop.gradientFromBytes(png, brightness: Brightness.dark),
    );

    expect(light, isNotNull);
    expect(light, hasLength(2));
    expect(dark, isNotNull);
    expect(dark, hasLength(2));
  });

  testWidgets('the UUID provider reads stored bytes and ignores misses', (
    tester,
  ) async {
    final tmp = Directory.systemTemp.createTempSync('avatar_backdrop_');
    addTearDown(() {
      FileStorage.instance.setCustomStoragePath(null);
      FileStorage.instance.setCurrentUser(null);
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    FileStorage.instance.setCustomStoragePath(tmp.path);
    File(p.join(tmp.path, 'empty.bin')).writeAsBytesSync(const []);

    final results = await tester.runAsync(() async {
      final saved = await FileStorage.instance.save.byBytes(png, 'avatar.png');
      final container = ProviderContainer(
        overrides: [
          profilePictureUriProvider(
            'pfp-1',
          ).overrideWith((ref) async => saved.ref),
          profilePictureUriProvider(
            'pfp-empty',
          ).overrideWith((ref) async => 'empty.bin'),
          profilePictureUriProvider(
            'pfp-missing',
          ).overrideWith((ref) async => 'missing.bin'),
          profilePictureUriProvider(
            'pfp-null',
          ).overrideWith((ref) async => null),
        ],
      );
      try {
        Future<List<Color>?> read(String uuid) => container.read(
          avatarBackdropGradientProvider((
            pfpUUID: uuid,
            brightness: Brightness.light,
          )).future,
        );
        final ok = await read('pfp-1');
        final empty = await read('pfp-empty');
        final missing = await read('pfp-missing');
        final noUri = await read('pfp-null');
        return (ok: ok, empty: empty, missing: missing, noUri: noUri);
      } finally {
        container.dispose();
      }
    });

    expect(results, isNotNull);
    expect(results!.ok, isNotNull);
    expect(results.ok, hasLength(2));
    expect(results.empty, isNull);
    expect(results.missing, isNull);
    expect(results.noUri, isNull);
  });

  testWidgets('the URI provider yields null when the image is unreachable', (
    tester,
  ) async {
    final gradient = await tester.runAsync(() async {
      final container = ProviderContainer();
      try {
        return await container.read(
          avatarBackdropUriGradientProvider((
            uri: 'https://example.invalid/missing.png',
            brightness: Brightness.light,
          )).future,
        );
      } finally {
        container.dispose();
      }
    });

    expect(gradient, isNull);
  });

  testWidgets('the URI provider builds a gradient from a network image', (
    tester,
  ) async {
    final oldProvider = debugNetworkImageHttpClientProvider;
    debugNetworkImageHttpClientProvider = () => _ImageHttpClient(png);
    addTearDown(() => debugNetworkImageHttpClientProvider = oldProvider);

    final gradient = await tester.runAsync(() async {
      final container = ProviderContainer();
      try {
        return await container.read(
          avatarBackdropUriGradientProvider((
            uri: 'https://cdn.test/avatar.png',
            brightness: Brightness.light,
          )).future,
        );
      } finally {
        container.dispose();
      }
    });

    expect(gradient, isNotNull);
    expect(gradient, hasLength(2));
  });
}

class _ImageHttpClient implements HttpClient {
  _ImageHttpClient(this.bytes);

  final List<int> bytes;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _ImageRequest(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ImageRequest implements HttpClientRequest {
  _ImageRequest(this.bytes);

  final List<int> bytes;

  @override
  HttpHeaders get headers => _ImageHeaders();

  @override
  Future<HttpClientResponse> close() async => _ImageResponse(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ImageHeaders implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ImageResponse extends Stream<List<int>> implements HttpClientResponse {
  _ImageResponse(this.bytes);

  final List<int> bytes;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
