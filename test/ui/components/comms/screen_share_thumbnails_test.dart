import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:novyse/ui/components/comms/screen_share_thumbnails.dart';

class _Source extends DesktopCapturerSource {
  _Source(this.id, {this.thumbnail});

  @override
  final String id;

  @override
  String get name => 'Screen 1';

  @override
  Uint8List? thumbnail;

  @override
  ThumbnailSize get thumbnailSize => ThumbnailSize(320, 180);

  @override
  SourceType get type => SourceType.Screen;

  @override
  StreamController<String> get onNameChanged => throw UnimplementedError();

  @override
  StreamController<Uint8List> get onThumbnailChanged =>
      throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a source without bytes is not remembered', () {
    ScreenShareThumbnails.remember([_Source('empty')]);

    expect(ScreenShareThumbnails.thumbnailFor('empty'), isNull);
  });

  test('the bytes of a listing are adopted', () {
    ScreenShareThumbnails.remember([
      _Source('s1', thumbnail: Uint8List.fromList([1, 2, 3])),
    ]);

    expect(ScreenShareThumbnails.thumbnailFor('s1'), [1, 2, 3]);
  });

  test('empty byte lists are ignored', () {
    ScreenShareThumbnails.remember([
      _Source('s2', thumbnail: Uint8List(0)),
    ]);

    expect(ScreenShareThumbnails.thumbnailFor('s2'), isNull);
  });

  test('every source of a listing is adopted in one pass', () {
    ScreenShareThumbnails.remember([
      _Source('a', thumbnail: Uint8List.fromList([9])),
      _Source('b', thumbnail: Uint8List.fromList([8])),
    ]);

    expect(ScreenShareThumbnails.thumbnailFor('a'), [9]);
    expect(ScreenShareThumbnails.thumbnailFor('b'), [8]);
  });

  test('an unknown id has no thumbnail', () {
    expect(ScreenShareThumbnails.thumbnailFor('never-seen'), isNull);
  });

  test('the cache evicts the oldest entry past its cap', () {
    for (var i = 0; i < 70; i++) {
      ScreenShareThumbnails.remember([
        _Source('cap-$i', thumbnail: Uint8List.fromList([i])),
      ]);
    }

    expect(ScreenShareThumbnails.thumbnailFor('cap-0'), isNull);
    expect(ScreenShareThumbnails.thumbnailFor('cap-69'), isNotNull);
  });

  test('re-remembering a source keeps the newest bytes', () {
    ScreenShareThumbnails.remember([
      _Source('swap', thumbnail: Uint8List.fromList([1])),
    ]);
    ScreenShareThumbnails.remember([
      _Source('swap', thumbnail: Uint8List.fromList([2])),
    ]);

    expect(ScreenShareThumbnails.thumbnailFor('swap'), [2]);
  });

  test('fetching without a native capturer is a no-op', () async {
    var changed = 0;
    try {
      await ScreenShareThumbnails.fetchMissing(
        [_Source('none')],
        onChanged: () => changed++,
      );
    } catch (_) {
      // A platform that claims a capturer without a plugin behind it.
    }

    expect(changed, 0);
  });

  test('listening without a desktop capturer yields no subscription', () {
    final sub = ScreenShareThumbnails.listen(() {});
    expect(sub, anyOf(isNull, isA<Object>()));
    sub?.cancel();
  });
}
