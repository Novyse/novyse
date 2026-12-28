import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_bottom_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/size_change_reporter.dart';

/// Floating composer panel; reports its real height so the message list can
/// keep the last bubble above the bar.
class ChatComposerPanel extends StatelessWidget {
  const ChatComposerPanel({
    super.key,
    required this.chatUUID,
    required this.subID,
    required this.readOnly,
    required this.composerKey,
    required this.onEmojiOpenChanged,
    required this.onHeightChanged,
  });

  final String chatUUID;
  final int subID;
  final bool readOnly;
  final GlobalKey<ChatBottomBarState> composerKey;
  final ValueChanged<bool> onEmojiOpenChanged;
  final ValueChanged<double> onHeightChanged;

  @override
  Widget build(BuildContext context) {
    return SizeChangeReporter(
      onHeightChanged: onHeightChanged,
      child: ChatBottomBar(
        key: composerKey,
        chatUUID: chatUUID,
        subID: subID,
        readOnly: readOnly,
        onEmojiOpenChanged: onEmojiOpenChanged,
      ),
    );
  }
}
