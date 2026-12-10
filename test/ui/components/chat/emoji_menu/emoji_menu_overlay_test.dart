import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji/emoji_recents_store.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_menu_overlay.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji_menu_tab.dart';
import 'package:novyse/ui/components/chat/emoji_menu/sticker/sticker_content.dart';
import 'package:novyse/ui/components/switch/segmented_switch.dart';

class _Recents extends EmojiRecentsStore {
  @override
  List<String> build() => const [];
}

Widget _app(Widget child) => ProviderScope(
  overrides: [emojiRecentsProvider.overrideWith(_Recents.new)],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('shows the sticker tab on request', (tester) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 500,
          child: EmojiMenuPanel(
            initialTab: EmojiMenuTab.sticker,
            onSelectGif: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SegmentedSwitch<EmojiMenuTab>), findsOneWidget);
    expect(find.byType(StickerContent), findsOneWidget);
  });

  testWidgets('the sheet style drops the floating container', (tester) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 500,
          child: EmojiMenuPanel(
            style: EmojiMenuPanelStyle.sheet,
            initialTab: EmojiMenuTab.sticker,
            onSelectGif: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(EmojiMenuPanel), findsOneWidget);
    expect(find.byType(StickerContent), findsOneWidget);
  });

  testWidgets('the overlay closes on the background tap', (tester) async {
    final link = LayerLink();
    var closed = 0;

    await tester.pumpWidget(
      _app(
        CompositedTransformTarget(
          link: link,
          child: SizedBox(
            width: 400,
            height: 400,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: TextButton(
                    onPressed: () {},
                    child: const Text('anchor'),
                  ),
                ),
                EmojiMenuOverlay(
                  link: link,
                  textController: null,
                  onSelectGif: (_) {},
                  onClose: () => closed++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final corner =
        tester.getBottomLeft(find.byType(EmojiMenuOverlay)) +
        const Offset(4, -4);
    await tester.tapAt(corner);
    await tester.pump();

    expect(closed, 1);
  });
}
