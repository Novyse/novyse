import 'dart:async' show StreamSubscription, unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/comms/screen_share_audio_field.dart';
import 'package:novyse/ui/components/comms/screen_share_selector_modal.dart';
import 'package:novyse/ui/components/comms/screen_share_source_picker.dart';
import 'package:novyse/ui/components/comms/screen_share_thumbnails.dart';
import 'package:novyse/ui/components/responsiveOverlay/responsive_overlay.dart';

/// Outcome of the per-share edit menu: source and audio only.
class ScreenShareEditResult {
  final ScreenShareConfig config;
  final String? newSourceId;

  /// Desktop: what to capture now. Null means no audio.
  final ScreenShareAudioTarget? audioTarget;

  /// Web/mobile: whether the browser-provided audio is wanted.
  final bool? audioEnabled;

  /// Whether the audio choice differs from the one in use.
  final bool audioChanged;

  final bool repickSource;

  const ScreenShareEditResult({
    required this.config,
    this.newSourceId,
    this.audioTarget,
    this.audioEnabled,
    this.audioChanged = false,
    this.repickSource = false,
  });
}

class ScreenShareEditModal extends StatefulWidget {
  final ScreenShareConfig current;
  final bool hasAudio;
  final String? currentSourceId;
  final String? currentActive;
  final ScreenShareAudioTarget? currentAudioTarget;

  const ScreenShareEditModal({
    super.key,
    required this.current,
    required this.hasAudio,
    this.currentSourceId,
    this.currentActive,
    this.currentAudioTarget,
  });

  bool get customPicker => ScreenShareSelectorModal.useCustomPicker;

  static Future<ScreenShareEditResult?> show(
    BuildContext context, {
    required ScreenShareConfig current,
    required bool hasAudio,
    String? currentSourceId,
    String? currentActive,
    ScreenShareAudioTarget? currentAudioTarget,
  }) {
    return ResponsiveOverlay.show<ScreenShareEditResult>(
      context: context,
      title: AppLocalizations.of(context)!.screenShareEditTitle,
      mode: ResponsiveOverlayMode.modal,
      maxWidth: 560,
      child: ScreenShareEditModal(
        current: current,
        hasAudio: hasAudio,
        currentSourceId: currentSourceId,
        currentActive: currentActive,
        currentAudioTarget: currentAudioTarget,
      ),
    );
  }

  @override
  State<ScreenShareEditModal> createState() => _ScreenShareEditModalState();
}

class _ScreenShareEditModalState extends State<ScreenShareEditModal> {
  late bool _audio;
  // Whether the checkbox captures the desktop or the shared window's app: a
  // share that already has audio says which.
  late bool _audioIsDesktop;
  ScreenShareAudioCapabilities? _audioCapabilities;

  String? _selectedSourceId;
  bool _sourceTouched = false;

  List<DesktopCapturerSource> _sources = [];
  bool _loadingSources = false;
  StreamSubscription<DesktopCapturerSource>? _thumbSub;

  @override
  void initState() {
    super.initState();
    _audio = widget.hasAudio;
    _audioIsDesktop = ShareAudio.isDesktopTarget(widget.currentAudioTarget) ||
        widget.currentAudioTarget == null;
    if (widget.customPicker) {
      _thumbSub = ScreenShareThumbnails.listen(() {
        if (mounted) setState(() {});
      });
      _loadSources();
    }
    if (ShareAudio.isSupported) unawaited(_loadAudioCapabilities());
  }

  @override
  void dispose() {
    _thumbSub?.cancel();
    super.dispose();
  }

  Future<void> _loadAudioCapabilities() async {
    final capabilities = await ShareAudio.capabilities();
    if (!mounted) return;
    setState(() => _audioCapabilities = capabilities);
  }

  /// What the checkbox would capture right now: null when it is off.
  ScreenShareAudioTarget? get _audioTarget {
    if (!_audio) return null;
    if (_audioIsDesktop || _audioCapabilities?.perApp != true) {
      return const ScreenShareAudioTarget.desktop();
    }
    // The platform resolves the window id to its owner; the caller falls back
    // to the desktop mix when it cannot.
    final sourceId = _selectedSourceId ?? widget.currentSourceId;
    if (sourceId == null || sourceId.isEmpty) {
      return const ScreenShareAudioTarget.desktop();
    }
    return ScreenShareAudioTarget.window(sourceId);
  }

  Future<void> _loadSources() async {
    setState(() => _loadingSources = true);
    try {
      final sources = await desktopCapturer.getSources(
        types: [SourceType.Screen, SourceType.Window],
      );
      if (!mounted) return;
      ScreenShareThumbnails.remember(sources);
      setState(() {
        _sources = sources;
        _loadingSources = false;
      });
      unawaited(
        ScreenShareThumbnails.fetchMissing(
          sources,
          onChanged: () {
            if (mounted) setState(() {});
          },
        ),
      );
    } catch (e) {
      debugPrint('[ScreenShareEdit] Error loading desktop sources: $e');
      if (mounted) setState(() => _loadingSources = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    // Body only: title bar, padding and scrolling come from OverlayDialog via
    // ResponsiveOverlay.show(), so no inner scroll view here.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.customPicker)
          _buildSourceSection(context)
        else
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(
                ScreenShareEditResult(
                  config: widget.current,
                  repickSource: true,
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l10n.screenShareChangeSource),
            ),
          ),
        const SizedBox(height: 12),
        if (ShareAudio.isSupported)
          ScreenShareAudioField(
            enabled: _audio,
            desktop: _audioIsDesktop,
            capabilities: _audioCapabilities,
            onChanged: (value) => setState(() => _audio = value),
          )
        else if (kIsWeb)
          Row(
            children: [
              Checkbox(
                value: _audio,
                onChanged: (val) => setState(() => _audio = val ?? false),
              ),
              const SizedBox(width: 4),
              Text(
                l10n.screenShareIncludeSystemAudio,
                style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
              ),
            ],
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: l10n.cancel,
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).pop(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton(
                label: l10n.screenShareApply,
                onPressed: () {
                  String? newSourceId;
                  if (_sourceTouched &&
                      _selectedSourceId != null &&
                      _selectedSourceId != widget.currentSourceId) {
                    newSourceId = _selectedSourceId;
                  }
                  final target = ShareAudio.isSupported ? _audioTarget : null;
                  Navigator.of(context, rootNavigator: true).pop(
                    ScreenShareEditResult(
                      config: widget.current,
                      newSourceId: newSourceId,
                      audioTarget: target,
                      audioChanged: ShareAudio.isSupported
                          ? target != widget.currentAudioTarget
                          : _audio != widget.hasAudio,
                      audioEnabled: ShareAudio.isSupported
                          ? null
                          : (_audio == widget.hasAudio ? null : _audio),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSourceSection(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final effectiveId = _sourceTouched
        ? _selectedSourceId
        : widget.currentActive ?? widget.currentSourceId;
    if (_loadingSources) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.screenSharePreview,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        if (_sources.isEmpty)
          Center(
            child: Text(
              l10n.screenShareNoSourcesDetected,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (_sources.isNotEmpty)
          ScreenShareSourcePicker(
            sources: _sources,
            selectedId: effectiveId,
            onChanged: (v) => setState(() {
              _selectedSourceId = v;
              _sourceTouched = true;
            }),
          ),
      ],
    );
  }
}
