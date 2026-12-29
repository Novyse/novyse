import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_file.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/ui/components/chat/message/message_audio.dart';
import 'package:novyse/ui/components/chat/message/message_file.dart';
import 'package:novyse/ui/components/chat/message/message_image.dart';
import 'package:novyse/ui/components/chat/message/message_video.dart';
import 'package:novyse/ui/components/chat/message/message_voice.dart';

/// Groups [files] by type and builds the matching attachment widgets.
List<Widget> buildMessageAttachments(
  BuildContext context,
  MessageModel message,
  List<MessageFile> files,
) {
  if (files.isEmpty) return [];

  final widgets = <Widget>[];

  final images = files
      .where((f) => f.isImage && !f.mimeType.contains('gif'))
      .toList();
  final videos = files.where((f) => f.isVideo).toList();
  final audios = files.where((f) => f.isAudio).toList();
  final voices = files.where((f) => f.isVoice).toList();
  final others = files
      .where((f) => f.isOther || f.isDocument || f.isCode || f.isArchive)
      .toList();

  if (images.isNotEmpty) {
    if (images.length == 1 && videos.isEmpty) {
      final img = images.first;
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MessageImage(
            fileRef: img.playableUri ?? img.ref,
            uuid: img.uuid,
            size: img.size,
            width: img.width,
            height: img.height,
            isSingle: true,
            isPending: message.isPending,
            chatUUID: message.chatUUID,
          ),
        ),
      );
    } else {
      widgets.add(_buildMediaGrid(message, images, videos));
    }
  }

  // Standalone videos only when there are no images to group them with.
  if (videos.isNotEmpty && images.isEmpty) {
    for (final video in videos) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MessageVideo(
            fileRef: video.playableUri ?? video.ref,
            uuid: video.uuid,
            size: video.size,
            width: video.width,
            height: video.height,
            duration: video.duration,
            isSingle: true,
            isPending: message.isPending,
            chatUUID: message.chatUUID,
          ),
        ),
      );
    }
  }

  for (final audio in audios) {
    widgets.add(
      MessageAudio(
        fileRef: audio.playableUri ?? audio.ref,
        uuid: audio.uuid,
        name: audio.name,
        size: audio.size,
        duration: audio.duration,
        isPending: message.isPending,
        messageID: message.id,
        chatUUID: message.chatUUID,
        subID: message.subID,
        senderUUID: message.userUUID,
      ),
    );
  }

  for (final voice in voices) {
    widgets.add(
      MessageVoice(
        fileRef: voice.playableUri ?? voice.ref,
        uuid: voice.uuid,
        size: voice.size,
        duration: voice.duration,
        isPending: message.isPending,
        waveform: voice.waveform,
        messageID: message.id,
        chatUUID: message.chatUUID,
        subID: message.subID,
        senderUUID: message.userUUID,
      ),
    );
  }

  for (final file in others) {
    widgets.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: MessageFileAttachment(
          fileRef: file.playableUri ?? file.ref,
          uuid: file.uuid,
          mimeType: file.mimeType,
          name: file.name,
          size: file.size,
          isPending: message.isPending,
        ),
      ),
    );
  }

  return widgets;
}

/// Two-column grid for multiple media files.
Widget _buildMediaGrid(
  MessageModel message,
  List<MessageFile> images,
  List<MessageFile> videos,
) {
  final allMedia = [...images, ...videos];
  if (allMedia.isEmpty) return const SizedBox.shrink();

  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var start = 0; start < allMedia.length; start += 2)
        Row(
          children: allMedia.skip(start).take(2).map((media) {
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.all(1),
                child: media.isImage
                    ? MessageImage(
                        fileRef: media.playableUri ?? media.ref,
                        uuid: media.uuid,
                        size: media.size,
                        width: media.width,
                        height: media.height,
                        isSingle: false,
                        isPending: message.isPending,
                        chatUUID: message.chatUUID,
                      )
                    : MessageVideo(
                        fileRef: media.playableUri ?? media.ref,
                        uuid: media.uuid,
                        size: media.size,
                        width: media.width,
                        height: media.height,
                        duration: media.duration,
                        isSingle: false,
                        isPending: message.isPending,
                        chatUUID: message.chatUUID,
                      ),
              ),
            );
          }).toList(),
        ),
    ],
  );
}
