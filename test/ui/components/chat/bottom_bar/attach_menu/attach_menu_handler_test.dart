import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/ui/components/chat/bottom_bar/attach_menu/attach_menu_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pickMedia swallows a missing picker plugin', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await AttachMenuHandler.pickMedia(container, 'chat-1');

    expect(container.read(chatDraftProvider('chat-1')).files, isEmpty);
  });

  test('pickFile swallows a missing picker plugin', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await AttachMenuHandler.pickFile(container, 'chat-1');

    expect(container.read(chatDraftProvider('chat-1')).files, isEmpty);
  });
}
