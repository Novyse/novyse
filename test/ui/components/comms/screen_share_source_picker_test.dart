import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/comms/screen_share_source_picker.dart';
import 'package:novyse/ui/components/comms/screen_share_source_thumbnail.dart';

class _Source extends DesktopCapturerSource {
  _Source(this.id, this.name);

  @override
  final String id;

  @override
  final String name;

  @override
  Uint8List? get thumbnail => null;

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
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
    await tester.pump();
  }

  testWidgets('a source without bytes falls back to a placeholder', (
    tester,
  ) async {
    await pump(
      tester,
      ScreenShareSourceThumbnail(
        source: _Source('s1', 'Entire Screen'),
        isSelected: true,
      ),
    );

    expect(find.text('Entire Screen'), findsOneWidget);
    expect(find.byType(ScreenShareSourceThumbnail), findsOneWidget);
  });

  testWidgets('the picker lists every source and reports the tapped one', (
    tester,
  ) async {
    final picked = <String?>[];
    await pump(
      tester,
      ScreenShareSourcePicker(
        sources: [
          _Source('a', 'Entire Screen'),
          _Source('b', 'Second screen'),
        ],
        selectedId: 'a',
        onChanged: picked.add,
      ),
    );

    expect(find.text('Entire Screen'), findsOneWidget);
    expect(find.text('Second screen'), findsOneWidget);

    await tester.tap(find.text('Second screen'));
    await tester.pump();

    expect(picked, ['b']);
  });

  testWidgets('the picker works with no selection and no sources', (
    tester,
  ) async {
    final picked = <String?>[];
    await pump(
      tester,
      ScreenShareSourcePicker(
        sources: const [],
        selectedId: null,
        onChanged: picked.add,
      ),
    );

    expect(find.byType(ScreenShareSourcePicker), findsOneWidget);
    expect(picked, isEmpty);
  });

  testWidgets('a selected source is drawn as selected', (tester) async {
    await pump(
      tester,
      ScreenShareSourcePicker(
        sources: [_Source('a', 'Entire Screen')],
        selectedId: 'a',
        onChanged: (_) {},
      ),
    );

    final thumb = tester.widget<ScreenShareSourceThumbnail>(
      find.byType(ScreenShareSourceThumbnail),
    );
    expect(thumb.isSelected, isTrue);
    expect(thumb.showLabel, isFalse);
  });

  testWidgets('the picker renders in another locale', (tester) async {
    await pump(
      tester,
      ScreenShareSourcePicker(
        sources: [_Source('a', 'Entire Screen')],
        selectedId: null,
        onChanged: (_) {},
      ),
      locale: const Locale('it'),
    );

    expect(find.byType(ScreenShareSourcePicker), findsOneWidget);
  });
}
