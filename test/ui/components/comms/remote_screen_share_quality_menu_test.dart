import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart';
// ignore: implementation_imports
import 'package:livekit_client/src/proto/livekit_models.pb.dart' as lk;
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/remote_screen_share_quality_menu.dart';

lk.VideoLayer _layer(int height, int width, lk.VideoQuality quality) =>
    lk.VideoLayer(height: height, width: width, quality: quality);

lk.SimulcastCodecInfo _codec(List<lk.VideoLayer> layers) =>
    lk.SimulcastCodecInfo(layers: layers);

lk.TrackInfo _info({
  List<lk.SimulcastCodecInfo>? codecs,
  // ignore: deprecated_member_use
  List<lk.VideoLayer>? layers,
  int height = 0,
  // ignore: deprecated_member_use
}) => lk.TrackInfo(codecs: codecs, layers: layers, height: height);

class _FakePub implements RemoteTrackPublication {
  _FakePub({required this.simulcasted, dynamic info, dynamic track}) {
    _info = info;
    _track = track;
  }
  @override
  final bool simulcasted;
  late final dynamic _info;
  late final dynamic _track;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #latestInfo) return _info;
    if (invocation.memberName == #track) return _track;
    return super.noSuchMethod(invocation);
  }
}

class _FakeSettingsTrack implements RemoteVideoTrack {
  _FakeSettingsTrack(this.settings, {this.throws = false});
  final Map<String, dynamic> settings;
  final bool throws;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #mediaStreamTrack) {
      return _FakeMediaStreamTrack(settings, throws: throws);
    }
    return super.noSuchMethod(invocation);
  }
}

class _FakeMediaStreamTrack implements rtc.MediaStreamTrack {
  _FakeMediaStreamTrack(this.settings, {this.throws = false});
  final Map<String, dynamic> settings;
  final bool throws;

  @override
  Map<String, dynamic> getSettings() {
    if (throws) throw StateError('no settings');
    return settings;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  group('formatResolution', () {
    test('maps the standard heights', () {
      expect(RemoteQualityOption.formatResolution(2160), '4K (2160p)');
      expect(RemoteQualityOption.formatResolution(1440), '2K (1440p)');
      expect(RemoteQualityOption.formatResolution(1080), '1080p');
      expect(RemoteQualityOption.formatResolution(720), '720p');
      expect(RemoteQualityOption.formatResolution(480), '480p');
      expect(RemoteQualityOption.formatResolution(360), '360p');
      expect(RemoteQualityOption.formatResolution(240), '240p');
    });

    test('tolerates the codec rounding', () {
      expect(RemoteQualityOption.formatResolution(2150), '4K (2160p)');
      expect(RemoteQualityOption.formatResolution(1430), '2K (1440p)');
      expect(RemoteQualityOption.formatResolution(1070), '1080p');
      expect(RemoteQualityOption.formatResolution(710), '720p');
      expect(RemoteQualityOption.formatResolution(470), '480p');
      expect(RemoteQualityOption.formatResolution(350), '360p');
      expect(RemoteQualityOption.formatResolution(239), '240p');
    });

    test('rounds an odd height up or keeps it', () {
      expect(RemoteQualityOption.formatResolution(1000), '1000p');
      expect(RemoteQualityOption.formatResolution(0), '1080p');
      expect(RemoteQualityOption.formatResolution(-4), '1080p');
    });
  });

  test('canChooseQuality defaults to true', () {
    expect(RemoteQualityOption.canChooseQuality(null), isTrue);
    expect(RemoteQualityOption.canChooseQuality(true), isTrue);
    expect(RemoteQualityOption.canChooseQuality(false), isFalse);
  });

  test('resolveOptions without a publication falls back to the cascade', () {
    final options = RemoteQualityOption.resolveOptions(pub: null, l10n: l10n);

    expect(options.first.id, 'auto');
    expect(options.map((o) => o.label), containsAll(['1080p', '720p', '480p']));
    expect(options.skip(1).every((o) => o.height != null), isTrue);
  });

  test('single-layer publication has only auto', () {
    final options = RemoteQualityOption.resolveOptions(
      pub: _FakePub(simulcasted: false),
      l10n: l10n,
    );
    expect(options.map((o) => o.id), ['auto']);
  });

  test('resolveOptions reads codec layers and skips invalid entries', () {
    final info = _info(
      codecs: [
        _codec([
          _layer(0, 0, lk.VideoQuality.HIGH),
          _layer(240, 0, lk.VideoQuality.OFF),
          _layer(1080, 1920, lk.VideoQuality.HIGH),
          _layer(720, 1280, lk.VideoQuality.MEDIUM),
          _layer(360, 640, lk.VideoQuality.LOW),
          _layer(500, 900, lk.VideoQuality.LOW),
        ]),
      ],
    );
    final options = RemoteQualityOption.resolveOptions(
      pub: _FakePub(simulcasted: true, info: info),
      l10n: l10n,
    );
    expect(options.map((o) => o.label), [
      'Auto',
      '1080p',
      '720p',
      '360p',
    ]);
    final high = options[1];
    expect(high.height, 1080);
    expect(high.width, 1920);
    expect(options[2].width, 1280);
  });

  test('resolveOptions reads classic layers and track height', () {
    final info = _info(
      layers: [
        _layer(1080, 0, lk.VideoQuality.HIGH),
        _layer(720, 0, lk.VideoQuality.MEDIUM),
        _layer(480, 0, lk.VideoQuality.LOW),
      ],
      height: 1440,
    );
    final options = RemoteQualityOption.resolveOptions(
      pub: _FakePub(simulcasted: true, info: info),
      l10n: l10n,
    );
    expect(options.map((o) => o.label), [
      'Auto',
      '2K (1440p)',
      '720p',
      '480p',
    ]);
  });

  test('resolveOptions deduplicates equal resolutions', () {
    final info = _info(
      codecs: [
        _codec([
          _layer(720, 0, lk.VideoQuality.HIGH),
          _layer(720, 0, lk.VideoQuality.MEDIUM),
        ]),
      ],
    );
    final options = RemoteQualityOption.resolveOptions(
      pub: _FakePub(simulcasted: true, info: info),
      l10n: l10n,
    );
    expect(options.map((o) => o.label), ['Auto', '720p']);
  });

  test('resolveOptions ignores throwing layer metadata', () {
    final broken = _ThrowingInfo(1080);
    final options = RemoteQualityOption.resolveOptions(
      pub: _FakePub(simulcasted: true, info: broken),
      l10n: l10n,
    );
    expect(options.first.id, 'auto');
    expect(options.length, greaterThan(1));
  });

  test('resolveOptions deduces cascade from every top height', () {
    for (final top in [2160, 1440, 1080, 720, 480, 300, 0]) {
      final options = RemoteQualityOption.resolveOptions(
        pub: _FakePub(simulcasted: true, info: _info(height: top)),
        l10n: l10n,
      );
      expect(options.first.id, 'auto');
      expect(options.length, top == 0 ? 4 : 2);
    }
  });

  test('resolveOptions falls back to the video track settings', () {
    final options = RemoteQualityOption.resolveOptions(
      pub: _FakePub(
        simulcasted: true,
        info: null,
        track: _FakeSettingsTrack({'height': 720}),
      ),
      l10n: l10n,
    );
    expect(options.map((o) => o.label), [
      'Auto',
      '720p',
      '480p',
      '360p',
    ]);

    final failing = RemoteQualityOption.resolveOptions(
      pub: _FakePub(
        simulcasted: true,
        track: _FakeSettingsTrack({'height': 720}, throws: true),
      ),
      l10n: l10n,
    );
    expect(failing.map((o) => o.label), [
      'Auto',
      '1080p',
      '720p',
      '480p',
    ]);
  });
}

class _ThrowingInfo {
  _ThrowingInfo(this._height);
  final int _height;
  List<dynamic> get codecs => throw StateError('codecs');
  List<dynamic> get layers => throw StateError('layers');
  int get height => _height;
}
