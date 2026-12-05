import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_audio_service.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/storage/file/playable_uri.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/comms/chat_comms_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/sub_header/voice/chat_active_voice_bar.dart';
import 'package:novyse/ui/components/effects/app_backdrop_blur.dart';

/// Shared voice + comms bars column, each bar self-hides when inactive.
class SubHeaderAuxBars extends ConsumerWidget {
  const SubHeaderAuxBars({super.key, this.framed = false});

  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audio = ref.watch(chatAudioServiceProvider);
    final hasVoice =
        audio.activeId != null && isPlayableMediaUri(audio.activeUri);
    final commsState = ref.watch(commsProvider);
    final hasComms = commsState.connected && commsState.currentChatUUID != null;

    if (!hasVoice && !hasComms) return const SizedBox.shrink();

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasVoice) const ChatActiveVoiceBar(),
        if (hasComms) const ChatCommsBar(),
      ],
    );

    if (!framed) return column;

    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: BackdropFilter(
          filterConfig: appBackdropBlur(),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colorScheme.surface.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.25),
              ),
            ),
            child: column,
          ),
        ),
      ),
    );
  }
}
