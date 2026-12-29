import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_audio_service.dart';
import 'package:novyse/core/storage/file/file_utils.dart';
import 'package:novyse/core/storage/file/playable_uri.dart';
import 'package:novyse/core/storage/file/uri_resolver.dart';
import 'package:novyse/core/storage/file/waveform_generator.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/message_placeholder_bar.dart';
import 'package:novyse/ui/components/chat/message/message_play_button.dart';
import 'package:novyse/ui/components/slider/app_progress_slider.dart';

/// Shared player UI for audio file attachments and voice messages.
///
/// Resolves the file, listens to [ChatAudioService], and renders the play
/// button, progress slider (waveform for voice messages), times and size.
class MessageAudioPlayer extends ConsumerWidget {
  const MessageAudioPlayer({
    super.key,
    required this.fileRef,
    required this.uuid,
    this.title,
    this.size,
    this.duration,
    this.isPending = false,
    this.isVoice = false,
    this.waveform,
    this.messageID,
    this.chatUUID,
    this.subID,
    this.senderUUID,
  });

  final String? fileRef;
  final String uuid;
  final String? title;
  final int? size;
  final int? duration;
  final bool isPending;
  final bool isVoice;
  final List<double>? waveform;

  /// Chat context, stored in [ChatAudioService] for the global voice bar.
  final dynamic messageID;
  final String? chatUUID;
  final int? subID;
  final String? senderUUID;

  Future<void> _seek(double value) async {
    await ChatAudioService.instance.seek(
      Duration(milliseconds: value.toInt()),
    );
  }

  Future<void> _togglePlayPause(WidgetRef ref, String? uri) async {
    if (!isPlayableMediaUri(uri)) return;

    final senderLabel = ref.read(userProvider(senderUUID ?? ''))?.displayLabel;
    await ChatAudioService.instance.togglePlayPause(
      id: uuid,
      uri: uri!,
      initialDuration: duration != null ? Duration(seconds: duration!) : null,
      chatUUID: chatUUID,
      subID: subID,
      messageID: messageID,
      senderUUID: senderUUID,
      isVoice: isVoice,
      title: isVoice ? senderLabel : title,
      subtitle: isVoice ? null : senderLabel,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    return UriResolver(
      ref: fileRef,
      fileUUID: uuid,
      name: title,
      autoDownload: true,
      placeholder: _buildPlayerWidget(ref, colorScheme, null, loading: true),
      builder: (context, resolvedUri) {
        final displayUri = resolveMediaUri(resolvedUri, fileRef);

        return ListenableBuilder(
          listenable: ChatAudioService.instance.uiListenable,
          builder: (context, _) =>
              _buildPlayerWidget(ref, colorScheme, displayUri),
        );
      },
    );
  }

  Widget _buildPlayerWidget(
    WidgetRef ref,
    ColorScheme colorScheme,
    String? displayUri, {
    bool loading = false,
  }) {
    final audioService = ChatAudioService.instance;
    final isItemActive = !loading && audioService.isItemActive(uuid);
    final isPlaying = !loading && audioService.isItemPlaying(uuid);
    final currentPosition = loading
        ? Duration.zero
        : audioService.getItemPosition(uuid);

    final totalMs =
        !loading && isItemActive && audioService.duration > Duration.zero
        ? audioService.duration.inMilliseconds
        : (loading ? 0 : (duration ?? 0) * 1000);

    final waveformData = isVoice
        ? (waveform != null && waveform!.isNotEmpty
              ? waveform!
              : WaveformGenerator.empty)
        : null;

    return Container(
      constraints: const BoxConstraints(minWidth: 200, maxWidth: 280),
      padding: EdgeInsets.symmetric(horizontal: isVoice ? 10 : 0, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MessagePlayButton(
            isPlaying: isPlaying,
            isPlayable: isPlayableMediaUri(displayUri),
            isPending: isPending,
            isLoading: loading,
            onTap: () => _togglePlayPause(ref, displayUri),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: isVoice
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    title!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                AppProgressSlider(
                  waveform: waveformData,
                  positionMs: currentPosition.inMilliseconds.toDouble(),
                  totalMs: totalMs.toDouble(),
                  onSeek: isItemActive ? _seek : null,
                  onSeekStart: isItemActive
                      ? ChatAudioService.instance.beginSeek
                      : null,
                  onSeekEnd: isItemActive
                      ? ChatAudioService.instance.endSeek
                      : null,
                ),
                if (loading)
                  Padding(
                    padding: EdgeInsets.only(top: isVoice ? 6 : 2),
                    child: const Align(
                      alignment: Alignment.centerRight,
                      child: MessagePlaceholderBar(),
                    ),
                  )
                else ...[
                  if (isVoice) const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        formatTime(currentPosition.inSeconds),
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        formatDuration(
                          totalMs > 0 ? totalMs ~/ 1000 : duration,
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (size != null && size! > 0)
                    Text(
                      formatFileSize(size),
                      style: TextStyle(
                        fontSize: 10,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
