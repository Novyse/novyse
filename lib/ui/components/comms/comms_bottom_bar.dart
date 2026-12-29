import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/comms_data_provider.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/plugins/ui/plugin_store_sheet.dart';
import 'package:novyse/core/stores/status/status_message_type.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/pages/app/settings/settings_catalog_page.dart';
import 'package:novyse/ui/components/comms/comms_more_options_sheet.dart';
import 'package:novyse/ui/components/comms/screen_share_actions.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/status/status_message.dart';

/// Floating bottom control bar for vocal communication.
class CommsBottomBar extends ConsumerWidget {
  final String chatUUID;
  final int sub;

  const CommsBottomBar({super.key, required this.chatUUID, this.sub = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final commsState = ref.watch(commsProvider);
    final isConnected = ref.watch(
      commsRoomConnectedProvider((chatUUID: chatUUID, sub: sub)),
    );
    final controller = ref.read(commsProvider.notifier);

    final hasError =
        commsState.errorMessage != null ||
        commsState.errorMessageBuilder != null;

    Widget errorBanner = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StatusMessage(
        type: StatusMessageType.danger,
        closable: true,
        onClose: controller.clearError,
        content: commsState.errorMessage != null
            ? [commsState.errorMessage!]
            : const [],
        contentBuilders: commsState.errorMessageBuilder != null
            ? [commsState.errorMessageBuilder!]
            : null,
      ),
    );

    if (isConnected) {
      return Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24, left: 12, right: 12),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasError) errorBanner,
                _buildControlBar(context, l10n, ref, commsState, controller),
              ],
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24, left: 12, right: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasError) errorBanner,
              Center(
                child: _buildJoinButton(context, l10n, commsState, controller),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJoinButton(
    BuildContext context,
    AppLocalizations l10n,
    commsState,
    CommsNotifier controller,
  ) {
    return FloatingPill(
      padding: const EdgeInsets.all(9),
      child: SizedBox(
        width: FloatingConsts.iconButtonSize,
        height: FloatingConsts.iconButtonSize,
        child: Center(
          child: commsState.connecting
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                )
              : FloatingIconButton(
                  tooltip: l10n.commsJoinRoom,
                  onPressed: () => controller.join(chatUUID, sub: sub),
                  icon: AppHugeIcon(
                    icon: HugeIcons.strokeRoundedCall02,
                    color: context.statusColors.success,
                    size: 22,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildControlBar(
    BuildContext context,
    AppLocalizations l10n,
    WidgetRef ref,
    commsState,
    CommsNotifier controller,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final status = context.statusColors;
    final idleBg = scheme.surfaceContainerHighest;
    final idleIcon = scheme.onSurfaceVariant;

    final readOnly = ref.watch(
      activityControllerProvider.select((state) => state.readOnly),
    );

    final children = isMobile
        ? _buildMobileControls(
            context,
            l10n,
            ref,
            commsState,
            controller,
            idleBg: idleBg,
            idleIcon: idleIcon,
            status: status,
            scheme: scheme,
          )
        : _buildDesktopControls(
            context,
            l10n,
            ref,
            commsState,
            controller,
            idleBg: idleBg,
            idleIcon: idleIcon,
            status: status,
            scheme: scheme,
            readOnly: readOnly,
          );

    final row = Row(mainAxisSize: MainAxisSize.min, children: children);

    return FloatingPill(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      // Mobile keeps full-size hit targets; desktop may shrink when crowded.
      child: isMobile ? row : FittedBox(fit: BoxFit.scaleDown, child: row),
    );
  }

  List<Widget> _buildMobileControls(
    BuildContext context,
    AppLocalizations l10n,
    WidgetRef ref,
    commsState,
    CommsNotifier controller, {
    required Color idleBg,
    required Color idleIcon,
    required AppStatusColors status,
    required ColorScheme scheme,
  }) {
    return [
      _buildControlButton(
        icon: commsState.isAudioEnabled
            ? HugeIcons.strokeRoundedMic02
            : HugeIcons.strokeRoundedMicOff02,
        tooltip: commsState.isAudioEnabled
            ? l10n.commsMuteMic
            : l10n.commsUnmuteMic,
        backgroundColor: !commsState.isAudioEnabled ? status.danger : idleBg,
        iconColor: !commsState.isAudioEnabled ? Colors.white : idleIcon,
        onPressed: controller.toggleAudio,
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: commsState.isVideoEnabled
            ? HugeIcons.strokeRoundedVideo02
            : HugeIcons.strokeRoundedVideoOff,
        tooltip: commsState.isVideoEnabled
            ? l10n.commsTurnOffCamera
            : l10n.commsTurnOnCamera,
        backgroundColor: commsState.isVideoEnabled ? scheme.primary : idleBg,
        iconColor: commsState.isVideoEnabled ? scheme.onPrimary : idleIcon,
        onPressed: controller.toggleVideo,
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: HugeIcons.strokeRoundedComputerScreenShare,
        tooltip: l10n.commsShareScreen,
        backgroundColor: idleBg,
        iconColor: idleIcon,
        onPressed: () => ScreenShareActions.startShareFlow(context, ref),
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: HugeIcons.strokeRoundedMoreHorizontal,
        tooltip: l10n.commsMoreOptions,
        backgroundColor: idleBg,
        iconColor: idleIcon,
        onPressed: () => unawaited(CommsMoreOptionsSheet.show(context)),
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: HugeIcons.strokeRoundedCall02,
        tooltip: l10n.commsLeaveRoom,
        backgroundColor: status.danger,
        iconColor: Colors.white,
        onPressed: controller.leave,
      ),
    ];
  }

  List<Widget> _buildDesktopControls(
    BuildContext context,
    AppLocalizations l10n,
    WidgetRef ref,
    commsState,
    CommsNotifier controller, {
    required Color idleBg,
    required Color idleIcon,
    required AppStatusColors status,
    required ColorScheme scheme,
    required bool readOnly,
  }) {
    return [
      _buildControlButton(
        icon: commsState.isAudioEnabled
            ? HugeIcons.strokeRoundedMic02
            : HugeIcons.strokeRoundedMicOff02,
        tooltip: commsState.isAudioEnabled
            ? l10n.commsMuteMic
            : l10n.commsUnmuteMic,
        backgroundColor: !commsState.isAudioEnabled ? status.danger : idleBg,
        iconColor: !commsState.isAudioEnabled ? Colors.white : idleIcon,
        onPressed: controller.toggleAudio,
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: commsState.isVideoEnabled
            ? HugeIcons.strokeRoundedVideo02
            : HugeIcons.strokeRoundedVideoOff,
        tooltip: commsState.isVideoEnabled
            ? l10n.commsTurnOffCamera
            : l10n.commsTurnOnCamera,
        backgroundColor: commsState.isVideoEnabled ? scheme.primary : idleBg,
        iconColor: commsState.isVideoEnabled ? scheme.onPrimary : idleIcon,
        onPressed: controller.toggleVideo,
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: commsState.isAudioOutputEnabled
            ? HugeIcons.strokeRoundedVolumeHigh
            : HugeIcons.strokeRoundedVolumeOff,
        tooltip: commsState.isAudioOutputEnabled
            ? l10n.commsDeafen
            : l10n.commsUndeafen,
        backgroundColor: !commsState.isAudioOutputEnabled
            ? status.danger
            : idleBg,
        iconColor: !commsState.isAudioOutputEnabled ? Colors.white : idleIcon,
        onPressed: controller.toggleAudioOutput,
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: HugeIcons.strokeRoundedComputerScreenShare,
        tooltip: l10n.commsShareScreen,
        backgroundColor: idleBg,
        iconColor: idleIcon,
        onPressed: () => ScreenShareActions.startShareFlow(context, ref),
      ),
      const SizedBox(width: 8),
      if (!readOnly) ...[
        _buildControlButton(
          icon: HugeIcons.strokeRoundedPuzzle,
          tooltip: l10n.activitiesOpenStore,
          backgroundColor: idleBg,
          iconColor: idleIcon,
          onPressed: () => unawaited(PluginStoreSheet.show(context)),
        ),
        const SizedBox(width: 8),
      ],
      _buildControlButton(
        icon: HugeIcons.strokeRoundedSettings01,
        tooltip: l10n.settings,
        backgroundColor: idleBg,
        iconColor: idleIcon,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  const SettingsCategoryPage(categoryId: 'comms'),
            ),
          );
        },
      ),
      const SizedBox(width: 8),
      _buildControlButton(
        icon: HugeIcons.strokeRoundedCall02,
        tooltip: l10n.commsLeaveRoom,
        backgroundColor: status.danger,
        iconColor: Colors.white,
        onPressed: controller.leave,
      ),
    ];
  }

  Widget _buildControlButton({
    required dynamic icon,
    required String tooltip,
    required Color backgroundColor,
    required Color iconColor,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: FloatingConsts.iconButtonSize,
            height: FloatingConsts.iconButtonSize,
            child: Center(
              child: AppHugeIcon(icon: icon, color: iconColor, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}
