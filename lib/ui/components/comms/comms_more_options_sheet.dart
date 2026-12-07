import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/plugins/activity_controller.dart';
import 'package:novyse/core/plugins/ui/plugin_store_sheet.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/pages/app/settings/settings_catalog_page.dart';
import 'package:novyse/ui/components/huge_icon.dart';
import 'package:novyse/ui/components/responsiveOverlay/overlay_bottom_sheet.dart';

/// Overflow actions for the mobile [CommsBottomBar]
class CommsMoreOptionsSheet extends ConsumerWidget {
  const CommsMoreOptionsSheet({super.key, this.hostContext});
  
  final BuildContext? hostContext;

  static Future<void> show(BuildContext hostContext) {
    final l10n = AppLocalizations.of(hostContext)!;
    return OverlayBottomSheet.show<void>(
      hostContext,
      title: l10n.commsMoreOptions,
      child: CommsMoreOptionsSheet(hostContext: hostContext),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final commsState = ref.watch(commsProvider);
    final controller = ref.read(commsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final status = context.statusColors;
    final idleBg = scheme.surfaceContainerHighest;
    final idleIcon = scheme.onSurfaceVariant;
    final host = hostContext ?? context;

    final readOnly = ref.watch(
      activityControllerProvider.select((state) => state.readOnly),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MoreOptionTile(
          icon: commsState.isAudioOutputEnabled
              ? HugeIcons.strokeRoundedVolumeHigh
              : HugeIcons.strokeRoundedVolumeOff,
          label: commsState.isAudioOutputEnabled
              ? l10n.commsDeafen
              : l10n.commsUndeafen,
          backgroundColor: !commsState.isAudioOutputEnabled
              ? status.danger
              : idleBg,
          iconColor: !commsState.isAudioOutputEnabled
              ? Colors.white
              : idleIcon,
          onTap: controller.toggleAudioOutput,
        ),
        if (!readOnly)
          _MoreOptionTile(
            icon: HugeIcons.strokeRoundedPuzzle,
            label: l10n.activitiesOpenStore,
            backgroundColor: idleBg,
            iconColor: idleIcon,
            onTap: () {
              Navigator.of(context).pop();
              if (host.mounted) {
                unawaited(PluginStoreSheet.show(host));
              }
            },
          ),
        _MoreOptionTile(
          icon: HugeIcons.strokeRoundedSettings01,
          label: l10n.settings,
          backgroundColor: idleBg,
          iconColor: idleIcon,
          onTap: () {
            Navigator.of(context).pop();
            if (!host.mounted) return;
            Navigator.of(host).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    const SettingsCategoryPage(categoryId: 'comms'),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _MoreOptionTile extends StatelessWidget {
  const _MoreOptionTile({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.iconColor,
    required this.onTap,
  });

  final dynamic icon;
  final String label;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              Material(
                color: backgroundColor,
                shape: const CircleBorder(),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: AppHugeIcon(icon: icon, color: iconColor, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
