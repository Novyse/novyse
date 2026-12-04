import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/l10n/l10n.dart';

/// The audio choice of a share: one checkbox. What it captures follows the
/// source, so the app never asks which application a window belongs to.
class ScreenShareAudioField extends StatelessWidget {
  /// Whether the share carries audio.
  final bool enabled;

  /// What [enabled] would capture: true for a display, false for a window.
  final bool desktop;

  final ScreenShareAudioCapabilities? capabilities;
  final ValueChanged<bool> onChanged;

  const ScreenShareAudioField({
    super.key,
    required this.enabled,
    required this.desktop,
    required this.capabilities,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final caps = capabilities;
    // Still loading, or nothing this platform can capture: no checkbox at all.
    if (caps == null || !caps.available) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    final hint = desktop
        ? (caps.excludesSelf
              ? l10n.screenShareAudioDesktopExcludingSelf
              : l10n.screenShareAudioDesktopIncludingSelf)
        : caps.perApp
        ? l10n.screenShareAudioApplicationOnly
        : l10n.screenShareAudioDesktopIncludingSelf;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: enabled,
          onChanged: (value) => onChanged(value ?? false),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.screenShareIncludeAudio,
                  style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
                ),
                if (enabled)
                  Text(
                    hint,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
