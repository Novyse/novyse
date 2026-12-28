import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_audio_player.dart';

/// Displays an audio file message with playback controls and a slider.
class MessageAudio extends StatelessWidget {
  const MessageAudio({
    super.key,
    required this.fileRef,
    required this.uuid,
    required this.name,
    this.size,
    this.duration,
    this.isPending = false,
    this.messageID,
    this.chatUUID,
    this.subID,
    this.senderUUID,
  });

  final String? fileRef;
  final String uuid;
  final String name;
  final int? size;
  final int? duration;
  final bool isPending;

  /// Chat context, stored in `ChatAudioService` for the global voice bar.
  final dynamic messageID;
  final String? chatUUID;
  final int? subID;
  final String? senderUUID;

  @override
  Widget build(BuildContext context) {
    return MessageAudioPlayer(
      fileRef: fileRef,
      uuid: uuid,
      title: name,
      size: size,
      duration: duration,
      isPending: isPending,
      messageID: messageID,
      chatUUID: chatUUID,
      subID: subID,
      senderUUID: senderUUID,
    );
  }
}
