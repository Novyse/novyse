import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/message/message_audio_player.dart';

/// Displays a voice message with waveform visualization and playback controls.
class MessageVoice extends StatelessWidget {
  const MessageVoice({
    super.key,
    required this.fileRef,
    required this.uuid,
    this.size,
    this.duration,
    this.isPending = false,
    this.waveform,
    this.messageID,
    this.chatUUID,
    this.subID,
    this.senderUUID,
  });

  final String? fileRef;
  final String uuid;
  final int? size;
  final int? duration;
  final bool isPending;
  final List<double>? waveform;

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
      size: size,
      duration: duration,
      isPending: isPending,
      isVoice: true,
      waveform: waveform,
      messageID: messageID,
      chatUUID: chatUUID,
      subID: subID,
      senderUUID: senderUUID,
    );
  }
}
