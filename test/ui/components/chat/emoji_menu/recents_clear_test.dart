import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/ui/components/chat/emoji_menu/emoji/emoji_recents_store.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_models.dart';
import 'package:novyse/ui/components/chat/emoji_menu/gif/gif_recents_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _gif = GifItem(
  id: 'g1',
  provider: 'klipy',
  url: 'https://cdn.example/g1.gif',
  previewUrl: 'https://cdn.example/g1_preview.gif',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GifRecentsStore.clear', () {
    test('empties the state and removes the persisted key', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(gifRecentsProvider.notifier);
      await notifier.push(_gif);
      expect(prefs.getString(GifRecentsStore.storageKey), isNotNull);

      await notifier.clear();

      expect(container.read(gifRecentsProvider), isEmpty);
      expect(prefs.getString(GifRecentsStore.storageKey), isNull);

      // A restart after the clear starts empty.
      final restarted = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(restarted.dispose);
      expect(restarted.read(gifRecentsProvider), isEmpty);
    });

    test('clearing an empty store is harmless', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(gifRecentsProvider.notifier).clear();

      expect(container.read(gifRecentsProvider), isEmpty);
      expect(prefs.getString(GifRecentsStore.storageKey), isNull);
    });
  });

  group('EmojiRecentsStore.clear', () {
    test('empties the state and removes the persisted key', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(emojiRecentsProvider.notifier);
      await notifier.push('🔥');
      expect(prefs.getString(EmojiRecentsStore.storageKey), isNotNull);

      await notifier.clear();

      expect(container.read(emojiRecentsProvider), isEmpty);
      expect(prefs.getString(EmojiRecentsStore.storageKey), isNull);

      final restarted = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(restarted.dispose);
      expect(restarted.read(emojiRecentsProvider), isEmpty);
    });

    test('clearing an empty store is harmless', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(emojiRecentsProvider.notifier).clear();

      expect(container.read(emojiRecentsProvider), isEmpty);
      expect(prefs.getString(EmojiRecentsStore.storageKey), isNull);
    });

    test('an empty emoji is not recorded', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(emojiRecentsProvider.notifier).push('');

      expect(container.read(emojiRecentsProvider), isEmpty);
      expect(prefs.getString(EmojiRecentsStore.storageKey), isNull);
    });
  });
}
