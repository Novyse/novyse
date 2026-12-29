import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/audio/audio_filter.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/logging/log.dart';
import 'package:novyse/core/logging/log_events.dart';
import 'package:novyse/core/settings/settings_actions.dart';
import 'package:novyse/core/settings/settings_catalog.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/responsiveOverlay/responsive_overlay.dart';
import 'package:novyse/ui/components/settings/settings_external_link_row.dart';
import 'package:novyse/ui/components/settings/settings_section.dart';
import 'package:novyse/ui/components/settings/settings_select_row.dart';
import 'package:novyse_audio/novyse_audio.dart';

Future<T?> _showSettingsSheet<T>({
  required BuildContext context,
  required String title,
  required Widget child,
  String? subtitle,
}) {
  return ResponsiveOverlay.show<T>(
    context: context,
    title: title,
    subtitle: subtitle,
    mode: ResponsiveOverlayMode.dynamic,
    child: child,
  );
}

Future<void> showSettingsSelectSheet({
  required BuildContext context,
  required WidgetRef ref,
  required SettingItem item,
}) {
  final title = context.settingsText(item.title);
  if (item.optionsLoader != null) {
    return _showSettingsSheet(
      context: context,
      title: title,
      subtitle: context.l10n.settingsCommonSelectOption,
      child: _LazySelectBody(item: item),
    );
  }
  final settingKey = item.settingKey;
  return _showSettingsSheet(
    context: context,
    title: title,
    subtitle: context.l10n.settingsCommonSelectOption,
    child: Consumer(
      builder: (context, ref, _) {
        ref.watch(settingsCatalogRevisionProvider);
        final current = settingKey == null
            ? item
            : SettingsCatalog.findBySettingKey(settingKey) ?? item;
        final options = (current.options ?? const [])
            .where((option) => !option.hidden)
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SettingsSection(
              children: [
                for (final option in options)
                  _SelectOptionRow(
                    item: current,
                    option: option,
                    onPick: () async {
                      final onPicked = current.onOptionPicked;
                      if (onPicked != null) {
                        await onPicked(ref, option.value);
                      } else if (settingKey != null) {
                        await ref
                            .read(settingsControllerProvider.notifier)
                            .set(settingKey, option.value);
                      }
                      if (context.mounted) {
                        Navigator.of(context, rootNavigator: true).pop();
                      }
                    },
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _SelectOptionRow extends ConsumerWidget {
  final SettingItem item;
  final SettingOption option;
  final Future<void> Function() onPick;

  const _SelectOptionRow({
    required this.item,
    required this.option,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingKey = item.settingKey;
    final current = settingKey == null
        ? item.defaultValue
        : (ref.watch(settingValueProvider(settingKey)) ?? item.defaultValue);
    final label = context.settingsText(option.label);
    final description = option.description;
    final link = option.url;
    final descriptionText = description == null
        ? null
        : context.settingsText(description);
    final hasLink =
        option.linkActionId != null || (link != null && link.isNotEmpty);
    return SettingsSelectRow(
      title: label.isEmpty ? option.value : label,
      subtitle: hasLink ? null : descriptionText,
      subtitleWidget: !hasLink
          ? null
          : option.linkLabel == null
          ? _link(context, ref, descriptionText)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (descriptionText != null) ...[
                  Text(
                    descriptionText,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant
                          .withValues(alpha: option.disabled ? 0.5 : 1),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                _link(context, ref, descriptionText),
              ],
            ),
      selected: current == option.value,
      disabled: option.disabled,
      onTap: () => onPick(),
    );
  }

  /// The link line of the option: the description itself, or [linkLabel] under
  /// it when the description must stay plain text.
  Widget _link(BuildContext context, WidgetRef ref, String? descriptionText) {
    final theme = Theme.of(context);
    final label = option.linkLabel;

    return TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        alignment: AlignmentDirectional.centerStart,
      ),
      onPressed: () => _openLink(context, ref),
      child: Text(
        label == null
            ? (descriptionText ?? option.url ?? '')
            : context.settingsText(label),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.primary,
          decoration: TextDecoration.underline,
          decorationColor: theme.colorScheme.primary,
        ),
      ),
    );
  }

  /// Opens what the description stands for: a sheet of the app when the option
  /// names an action, the browser when it is a plain URL.
  void _openLink(BuildContext context, WidgetRef ref) {
    switch (option.linkActionId) {
      case 'installDeepFilterNet':
        unawaited(showDeepFilterNetSheet(context: context, ref: ref));
      default:
        final link = option.url;
        if (link != null && link.isNotEmpty) openExternalUrl(link);
    }
  }
}

/// Lazy select body: loads options only when the sheet opens.
/// Same visuals as the static select sheet.
class _LazySelectBody extends ConsumerStatefulWidget {
  final SettingItem item;

  const _LazySelectBody({required this.item});

  @override
  ConsumerState<_LazySelectBody> createState() => _LazySelectBodyState();
}

class _LazySelectBodyState extends ConsumerState<_LazySelectBody> {
  late final Future<List<SettingOption>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.item.optionsLoader!(ref);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SettingOption>>(
      future: _future,
      builder: (context, snapshot) {
        final options = (snapshot.data ?? const <SettingOption>[])
            .where((option) => !option.hidden)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (snapshot.connectionState == ConnectionState.waiting)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              SettingsSection(
                children: [
                  for (final option in options)
                    _LazyOptionRow(item: widget.item, option: option),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _LazyOptionRow extends ConsumerWidget {
  final SettingItem item;
  final SettingOption option;

  const _LazyOptionRow({required this.item, required this.option});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingKey = item.settingKey;
    final current = settingKey == null
        ? item.defaultValue
        : (ref.watch(settingValueProvider(settingKey)) ?? item.defaultValue);
    final label = context.settingsText(option.label);
    return SettingsSelectRow(
      title: label.isEmpty ? option.value : label,
      selected: current == option.value,
      disabled: option.disabled,
      onTap: () async {
        final onPicked = item.onOptionPicked;
        if (onPicked != null) {
          await onPicked(ref, option.value);
        } else if (settingKey != null) {
          await ref
              .read(settingsControllerProvider.notifier)
              .set(settingKey, option.value);
        }
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
      },
    );
  }
}

/// Multi-choice picker. Persists a comma-joined value string.
Future<void> showSettingsMultiSelectSheet({
  required BuildContext context,
  required WidgetRef ref,
  required SettingItem item,
}) {
  final title = context.settingsText(item.title);
  final settingKey = item.settingKey;
  final options = (item.options ?? const [])
      .where((option) => !option.hidden)
      .toList();
  final raw = settingKey == null
      ? item.defaultValue
      : ref.read(settingsControllerProvider)[settingKey];
  final initial = raw is String && raw.isNotEmpty
      ? raw.split(',').where((e) => e.isNotEmpty).toSet()
      : <String>{};
  var selected = Set<String>.from(initial);

  return _showSettingsSheet(
    context: context,
    title: title,
    child: StatefulBuilder(
      builder: (sheetContext, setSheetState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingsSection(
            children: [
              for (final option in options)
                _MultiOptionRow(
                  item: item,
                  option: option,
                  checked: selected.contains(option.value),
                  onChanged: (checked) => setSheetState(() {
                    if (checked) {
                      selected.add(option.value);
                    } else {
                      selected.remove(option.value);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton(
            label: context.l10n.settingsCommonDone,
            onPressed: () async {
              if (settingKey != null) {
                await ref
                    .read(settingsControllerProvider.notifier)
                    .set(settingKey, selected.join(','));
              }
              if (context.mounted) {
                Navigator.of(context, rootNavigator: true).pop();
              }
            },
          ),
        ],
      ),
    ),
  );
}

class _MultiOptionRow extends StatelessWidget {
  final SettingItem item;
  final SettingOption option;
  final bool checked;
  final ValueChanged<bool> onChanged;

  const _MultiOptionRow({
    required this.item,
    required this.option,
    required this.checked,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final label = context.settingsText(option.label);
    return CheckboxListTile(
      value: checked,
      onChanged: (next) => onChanged(next ?? false),
      title: Text(label.isEmpty ? option.value : label),
      controlAffinity: ListTileControlAffinity.trailing,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15),
    );
  }
}

/// Slider editor. Persists the numeric value on release.
Future<void> showSettingsSliderSheet({
  required BuildContext context,
  required WidgetRef ref,
  required SettingItem item,
}) {
  final title = context.settingsText(item.title);
  final settingKey = item.settingKey;
  final min = item.min ?? 0;
  final max = item.max ?? 100;
  final raw = settingKey == null
      ? item.defaultValue
      : ref.read(settingsControllerProvider)[settingKey];
  var current = switch (raw) {
    num v => v.toDouble().clamp(min, max),
    _ => (min + max) / 2,
  };

  return _showSettingsSheet(
    context: context,
    title: title,
    child: StatefulBuilder(
      builder: (sheetContext, setSheetState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The live value lives in the body, not in the header: the header
          // title is fixed for the whole lifetime of the overlay.
          Center(
            child: Text(
              current.toStringAsFixed(current % 1 == 0 ? 0 : 1),
              style: Theme.of(sheetContext).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          Slider(
            value: current,
            min: min,
            max: max,
            onChanged: (next) => setSheetState(() => current = next),
            onChangeEnd: (next) {
              if (settingKey != null) {
                ref
                    .read(settingsControllerProvider.notifier)
                    .set(settingKey, next % 1 == 0 ? next.toInt() : next);
              }
            },
          ),
          const SizedBox(height: 8),
          AppButton(
            label: sheetContext.l10n.settingsCommonDone,
            onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
          ),
        ],
      ),
    ),
  );
}

/// Free-text editor with save button.
Future<void> showSettingsTextSheet({
  required BuildContext context,
  required WidgetRef ref,
  required SettingItem item,
}) {
  final title = context.settingsText(item.title);
  final settingKey = item.settingKey;
  final raw = settingKey == null
      ? item.defaultValue
      : ref.read(settingsControllerProvider)[settingKey];

  return _showSettingsSheet(
    context: context,
    title: title,
    child: _SettingsTextFieldBody(
      hintText: title,
      initialText: raw?.toString() ?? '',
      onSave: (text) async {
        if (settingKey != null) {
          await ref
              .read(settingsControllerProvider.notifier)
              .set(settingKey, text);
        }
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
      },
    ),
  );
}

class _SettingsTextFieldBody extends StatefulWidget {
  const _SettingsTextFieldBody({
    required this.hintText,
    required this.initialText,
    required this.onSave,
  });

  final String hintText;
  final String initialText;
  final Future<void> Function(String text) onSave;

  @override
  State<_SettingsTextFieldBody> createState() => _SettingsTextFieldBodyState();
}

class _SettingsTextFieldBodyState extends State<_SettingsTextFieldBody> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: widget.hintText,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => widget.onSave(_controller.text),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: context.l10n.settingsCommonSave,
          onPressed: () => widget.onSave(_controller.text),
        ),
      ],
    );
  }
}

/// Placeholder sheet for editors not implemented yet (custom renderers,
/// hotkey recorder). Acknowledges the tap instead of doing nothing.
Future<void> showSettingsComingSoonSheet({
  required BuildContext context,
  required SettingItem item,
}) {
  final title = context.settingsText(item.title);
  return _showSettingsSheet(
    context: context,
    title: context.l10n.settingsCommonComingSoonTitle,
    subtitle: '$title · ${context.l10n.settingsCommonComingSoonMessage}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppButton(
          label: context.l10n.settingsCommonDone,
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
      ],
    ),
  );
}

/// DeepFilterNet, the pack behind `heavy`: install it, remove it, or hand the
/// manual route to a machine the download cannot reach.
///
/// After an install the sheet selects `heavy` and bumps
/// [settingsCatalogRevisionProvider], so the page behind it rebuilds with the
/// option enabled: no restart.
Future<void> showDeepFilterNetSheet({
  required BuildContext context,
  required WidgetRef ref,
}) => _showSettingsSheet(
  context: context,
  title: context.l10n.settingsItemDeepFilterNetTitle,
  subtitle: context.l10n.settingsDeepFilterNetSheetSubtitle,
  child: _DeepFilterNetBody(ref: ref),
);

/// Why the last attempt failed.
enum _DeepFilterNetFailure { install, remove, notLoaded }

class _DeepFilterNetBody extends ConsumerStatefulWidget {
  const _DeepFilterNetBody({required this.ref});

  /// The ref of the row that opened the sheet, valid until the page pops.
  final WidgetRef ref;

  @override
  ConsumerState<_DeepFilterNetBody> createState() => _DeepFilterNetBodyState();
}

class _DeepFilterNetBodyState extends ConsumerState<_DeepFilterNetBody> {
  /// Whether the crate can load a pack right now.
  bool _installed = NovyseAudio.supports(NoiseNode.heavy);
  int _bytes = 0;
  bool _busy = false;
  bool _removing = false;
  bool _confirmingRemove = false;
  _DeepFilterNetFailure? _failure;
  int _received = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  void _close() => Navigator.of(context, rootNavigator: true).pop();

  Future<void> _reload() async {
    try {
      final bytes = await DfnInstaller.installedBytes();
      if (mounted) setState(() => _bytes = bytes);
    } catch (error) {
      AppLog.warn(LogEvents.settingsSync, message: 'deep filter pack size failed', err: error);
    }
  }

  Future<void> _install() async {
    setState(() {
      _busy = true;
      _failure = null;
      _received = 0;
    });

    try {
      // The sheet only offers the download when the pack does not load, so
      // whatever is on disk is either missing or unusable: replace it.
      await DfnInstaller.install(
        force: true,
        onProgress: (received, _) {
          if (mounted) setState(() => _received = received);
        },
      );
      if (!mounted) return;

      // The user asked for the pack, not for a file on disk: select what it
      // enables. `CommsNotifier` listens to the setting and applies it to the
      // running capture.
      await widget.ref
          .read(settingsControllerProvider.notifier)
          .set(AudioFilter.modeKey, NoiseNode.heavy.name);

      _reloadPages();
      await _reload();

      if (mounted) {
        // Downloaded is not loaded: the crate is the only side that knows
        // whether this machine can run the pack it just wrote. A pack that is
        // not on disk at all is a failed install, not an unloadable one.
        final loaded = NovyseAudio.supports(NoiseNode.heavy);

        setState(() {
          _installed = loaded;
          _busy = false;
          _failure = loaded
              ? null
              : _bytes > 0
              ? _DeepFilterNetFailure.notLoaded
              : _DeepFilterNetFailure.install;
        });
      }
    } catch (error) {
      AppLog.error(LogEvents.settingsSync, message: 'deep filter install failed', err: error);
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = _DeepFilterNetFailure.install;
        });
      }
    }
  }

  Future<void> _remove() async {
    setState(() {
      _busy = true;
      _removing = true;
      _confirmingRemove = false;
      _failure = null;
    });

    try {
      // The node cannot outlive the files: fall back to the shipped filter
      // before the pack disappears.
      final settings = widget.ref.read(settingsControllerProvider);
      if (settings[AudioFilter.modeKey] == NoiseNode.heavy.name) {
        await widget.ref
            .read(settingsControllerProvider.notifier)
            .set(AudioFilter.modeKey, NoiseNode.light.name);
      }

      await DfnInstaller.remove();
      _reloadPages();
      await _reload();

      if (mounted) {
        setState(() {
          _installed = false;
          _busy = false;
          _removing = false;
        });
      }
    } catch (error) {
      AppLog.error(LogEvents.settingsSync, message: 'deep filter remove failed', err: error);
      if (mounted) {
        setState(() {
          _busy = false;
          _removing = false;
          _failure = _DeepFilterNetFailure.remove;
        });
      }
    }
  }

  /// The row reads the pack from the catalog, which was built before it
  /// existed: ask for a rebuild.
  void _reloadPages() =>
      widget.ref.read(settingsCatalogRevisionProvider.notifier).state++;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = _status(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Right after the description of the sheet, where the reader is.
        if (!_busy) ...[_manual(l10n), const SizedBox(height: 16)],
        if (status != null) ...[status, const SizedBox(height: 20)],
        if (!_busy) ...[
          if (_confirmingRemove) ..._confirm(l10n) else _actions(l10n),
        ],
      ],
    );
  }

  /// The one line of state the sheet has to say: what it is doing, or what it
  /// found. `null` when the sheet has just opened on a machine without a pack.
  Widget? _status(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    if (_busy) {
      final received = (_received / (1024 * 1024)).toStringAsFixed(1);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: const LinearProgressIndicator(minHeight: 4),
          ),
          const SizedBox(height: 10),
          Text(
            _removing
                ? l10n.settingsDeepFilterNetRemoving
                : '${l10n.settingsDeepFilterNetDownloading} $received MB',
            style: theme.textTheme.bodySmall,
          ),
        ],
      );
    }

    if (_installed) {
      // A size of zero means the measurement failed: say less, not a lie.
      final megabytes = _bytes > 0
          ? ' · ${(_bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
          : '';

      return Text(
        '${l10n.settingsDeepFilterNetInstalled}$megabytes',
        style: theme.textTheme.bodyMedium,
      );
    }

    final failure = switch (_failure) {
      _DeepFilterNetFailure.install => l10n.settingsDeepFilterNetFailed,
      _DeepFilterNetFailure.remove => l10n.settingsDeepFilterNetRemoveFailed,
      _DeepFilterNetFailure.notLoaded => l10n.settingsDeepFilterNetNotLoaded,
      null => null,
    };

    if (failure == null) return null;

    return Text(
      failure,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.error,
      ),
    );
  }

  Widget _actions(AppLocalizations l10n) =>
      _installed ? _installedActions(l10n) : _installActions(l10n);

  List<Widget> _confirm(AppLocalizations l10n) => [
    Text(l10n.settingsDeepFilterNetRemoveConfirm),
    const SizedBox(height: 16),
    Row(
      children: [
        Expanded(
          child: AppButton(
            label: l10n.settingsCommonCancel,
            onPressed: () => setState(() => _confirmingRemove = false),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton(
            label: l10n.settingsCommonRemove,
            variant: AppButtonVariant.danger,
            onPressed: _remove,
          ),
        ),
      ],
    ),
  ];

  /// The way out for a machine the download cannot reach.
  Widget _manual(AppLocalizations l10n) {
    final theme = Theme.of(context);

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: () => openExternalUrl(DfnInstaller.guideUrl),
        child: Text(
          l10n.settingsDeepFilterNetManual,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.primary,
            decoration: TextDecoration.underline,
            decorationColor: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _installActions(AppLocalizations l10n) => Row(
    children: [
      Expanded(
        child: AppButton(label: l10n.settingsCommonCancel, onPressed: _close),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: AppButton(
          label: l10n.settingsDeepFilterNetDownload,
          onPressed: _install,
        ),
      ),
    ],
  );

  Widget _installedActions(AppLocalizations l10n) => Row(
    children: [
      Expanded(
        child: AppButton(
          label: l10n.settingsCommonRemove,
          variant: AppButtonVariant.danger,
          onPressed: () => setState(() => _confirmingRemove = true),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: AppButton(label: l10n.settingsCommonDone, onPressed: _close),
      ),
    ],
  );
}

/// Confirmation sheet for catalog actions. Returns true when confirmed
/// and the action was handled (e.g. logout navigates away by itself).
Future<bool> showSettingsConfirmSheet({
  required BuildContext context,
  required WidgetRef ref,
  required SettingItem item,
}) async {
  final title = context.settingsText(item.title);
  final subtitle = context.settingsText(item.subtitle);
  final actionId = item.actionId;
  var confirmed = false;

  await _showSettingsSheet(
    context: context,
    title: title,
    subtitle: subtitle.isEmpty ? null : subtitle,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: context.l10n.settingsCommonCancel,
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).pop(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton(
                label: context.l10n.settingsCommonConfirm,
                variant: item.danger
                    ? AppButtonVariant.danger
                    : AppButtonVariant.primary,
                onPressed: () async {
                  var handled = false;
                  if (actionId != null) {
                    handled = await runSettingsAction(ref, context, actionId);
                  }
                  confirmed = true;
                  if (context.mounted && !handled) {
                    Navigator.of(context, rootNavigator: true).pop();
                  }
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );

  return confirmed;
}

/// On backend failure the sheet stays open with an
/// error; on success [runSettingsAction] navigates to `/welcome` on its own.
Future<void> showDeleteProfileSheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return _showSettingsSheet(
    context: context,
    title: context.l10n.deleteProfileConfirmTitle,
    subtitle: context.l10n.deleteProfileConfirmWarning,
    child: _DeleteProfileBody(ref: ref),
  );
}

/// Guide linked from the delete-profile sheet.
const _deleteAccountGuideUrl =
    'https://www.novyse.com/help/guides/account/delete';

class _DeleteProfileBody extends ConsumerStatefulWidget {
  const _DeleteProfileBody({required this.ref});

  final WidgetRef ref;

  @override
  ConsumerState<_DeleteProfileBody> createState() => _DeleteProfileBodyState();
}

class _DeleteProfileBodyState extends ConsumerState<_DeleteProfileBody> {
  late final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final handled = await runSettingsAction(
      widget.ref,
      context,
      'deleteProfile',
    );
    if (!context.mounted) return;
    if (!handled) {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final username = ref.watch(localUserProvider)?.handle ?? '';
    final matches = username.isNotEmpty && _controller.text == username;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.deleteProfileConfirmInstruction(username),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(
            hintText: username,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {
            _failed = false;
          }),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => openExternalUrl(_deleteAccountGuideUrl),
            child: Text(l10n.deleteProfileLearnMore),
          ),
        ),
        if (_failed) ...[
          const SizedBox(height: 8),
          Text(
            l10n.deleteProfileError,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: l10n.settingsCommonCancel,
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context, rootNavigator: true).pop(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton(
                label: l10n.delete,
                variant: AppButtonVariant.danger,
                isLoading: _busy,
                onPressed: matches && !_busy ? _confirm : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
