import 'dart:async' show StreamSubscription, unawaited;
import 'dart:io' as io;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/comms/audio/share_audio.dart';
import 'package:novyse/core/comms/comms_share_config.dart';
import 'package:novyse/core/comms/devices/comms_bitrate_options.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/comms/devices/comms_screenshare_android.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/button/app_button.dart';
import 'package:novyse/ui/components/comms/screen_share_audio_field.dart';
import 'package:novyse/ui/components/comms/screen_share_quality_fields.dart';
import 'package:novyse/ui/components/comms/screen_share_source_thumbnail.dart';
import 'package:novyse/ui/components/comms/screen_share_thumbnails.dart';
import 'package:novyse/ui/components/responsiveOverlay/responsive_overlay.dart';
import 'package:novyse/ui/components/switch/segmented_switch.dart';

/// Result of the mandatory screen-share setup menu.
class ScreenShareSetupResult {
  /// Chosen source (custom-picker flow only, null on native-picker flow).
  final DesktopCapturerSource? source;
  final ScreenShareType type;
  final bool includeAudio;

  /// Desktop screen audio: what to capture. Null means no audio at all, or a
  /// platform where the browser owns it ([includeAudio] then applies).
  final ScreenShareAudioTarget? audioTarget;
  final ScreenShareConfig config;

  /// Tracks captured in-menu for preview (native-picker flow only).
  /// Ownership passes to the caller: publish them, or stop them on cancel.
  final LocalVideoTrack? previewVideoTrack;
  final List<LocalAudioTrack> previewAudioTracks;

  const ScreenShareSetupResult({
    this.source,
    required this.type,
    required this.includeAudio,
    required this.config,
    this.audioTarget,
    this.previewVideoTrack,
    this.previewAudioTracks = const [],
  });
}

/// Mandatory setup menu shown before every screen share, on all platforms.
///
/// - Desktop with enumerator (X11 Linux, macOS, Windows): custom section
///   listing every screen/window, then per-share video settings (prefilled
///   from the settings defaults) and the audio toggle.
/// - Native-picker platforms (Wayland Linux, web, mobile): the preview area
///   offers the button that opens the OS picker, then shows the chosen source
///   with the same video settings + audio/cursor toggles below.
///
/// Nothing here writes to settings: the choices become the per-share
/// [ScreenShareConfig] used for that share only.
class ScreenShareSelectorModal extends StatefulWidget {
  final ScreenShareConfig initial;

  /// Whether the user has Premium; lifts the free-tier bitrate cap.
  final bool isPremium;

  const ScreenShareSelectorModal({
    super.key,
    required this.initial,
    this.isPremium = false,
  });

  static bool get hasNativePicker {
    if (kIsWeb) return false;
    if (io.Platform.isLinux) {
      final waylandDisplay = io.Platform.environment['WAYLAND_DISPLAY'];
      final sessionType = io.Platform.environment['XDG_SESSION_TYPE'];
      return (waylandDisplay != null && waylandDisplay.isNotEmpty) ||
          sessionType?.toLowerCase() == 'wayland';
    }
    return false;
  }

  static bool get useCustomPicker {
    if (kIsWeb) return false;
    if (hasNativePicker) return false;
    return io.Platform.isLinux || io.Platform.isMacOS || io.Platform.isWindows;
  }

  static Future<ScreenShareSetupResult?> show(
    BuildContext context, {
    required ScreenShareConfig initial,
    bool isPremium = false,
  }) {
    return ResponsiveOverlay.show<ScreenShareSetupResult>(
      context: context,
      title: AppLocalizations.of(context)!.screenShareSetupTitle,
      // Picker with thumbnails needs more room than the default 480px.
      mode: ResponsiveOverlayMode.dynamic,
      maxWidth: 620,
      child: ScreenShareSelectorModal(initial: initial, isPremium: isPremium),
    );
  }

  @override
  State<ScreenShareSelectorModal> createState() =>
      _ScreenShareSelectorModalState();
}

class _ScreenShareSelectorModalState extends State<ScreenShareSelectorModal> {
  // Per-share config draft (prefilled from settings defaults).
  late String _mode = widget.initial.mode;
  late String _quality = widget.initial.customQuality;
  late String _fps = widget.initial.customFps;
  late int _bitrateKbps = ScreenShareQualityFields.bitrateOrDefault(
    widget.initial.maxBitrateKbps,
    quality: widget.initial.customQuality,
    fps: widget.initial.customFps,
  );
  late bool _userCustomizedBitrate = widget.initial.maxBitrateKbps != null;
  late bool _showCursor = ScreenSharePreset.fromId(widget.initial.mode)
      .showCursor;
  late bool _simulcast = widget.initial.simulcast;

  // Custom-picker flow.
  ScreenShareType _selectedType = ScreenShareType.screen;
  List<DesktopCapturerSource> _sources = [];
  DesktopCapturerSource? _selectedSource;
  bool _loading = true;

  // On the web the same flag is the browser's own system-audio request.
  late bool _includeAudio = ShareAudio.isSupported;
  ScreenShareAudioCapabilities? _audioCapabilities;
  StreamSubscription<DesktopCapturerSource>? _thumbSub;

  // Native-picker flow (preview captured in-menu).
  LocalVideoTrack? _previewVideo;
  List<LocalAudioTrack> _previewAudio = [];
  bool _captureLoading = false;
  bool _captureFailed = false;
  bool _handedOff = false;

  bool get _custom => ScreenShareSelectorModal.useCustomPicker;
  bool get _isCustomMode =>
      CommsMediaConstraints.resolveShareMode(_mode) ==
      CommsMediaConstraints.shareCustom;

  @override
  void initState() {
    super.initState();
    if (_custom) {
      _thumbSub = ScreenShareThumbnails.listen(() {
        if (mounted) setState(() {});
      });
      _loadSources();
    } else {
      _loading = false;
    }
    if (ShareAudio.isSupported) {
      unawaited(_loadAudioCapabilities());
    }
  }

  /// What this platform can capture, for the audio checkbox.
  Future<void> _loadAudioCapabilities() async {
    final capabilities = await ShareAudio.capabilities();
    if (!mounted) return;
    setState(() => _audioCapabilities = capabilities);
  }

  /// Whether the source on screen is a display: the checkbox then means the
  /// whole desktop minus us, and a window means its own application. With the
  /// OS picker there is no source id (the portal says neither which window nor
  /// whether it is a screen), so an unknown source counts as a display.
  bool get _audioIsDesktop {
    if (!_custom) return true;
    if (_selectedType == ScreenShareType.screen || _selectedSource == null) {
      return true;
    }
    return _audioCapabilities?.perApp != true;
  }

  /// What the checkbox would capture right now: null when it is off, or when
  /// this platform has no capture backend at all.
  ScreenShareAudioTarget? get _audioTarget {
    if (!ShareAudio.isSupported || !_includeAudio) return null;
    final caps = _audioCapabilities;
    if (caps == null || !caps.available) return null;
    if (_audioIsDesktop) return const ScreenShareAudioTarget.desktop();
    return ScreenShareAudioTarget.window(_selectedSource!.id);
  }

  /// Audio appears only once there is a source to attach it to.
  bool get _hasSource =>
      _custom ? (!_loading && _selectedSource != null) : _previewVideo != null;

  @override
  void dispose() {
    _thumbSub?.cancel();
    if (!_handedOff) {
      _stopPreviewTracks();
      CommsScreenshareAndroid.teardownProjectionService();
    }
    super.dispose();
  }

  ScreenShareConfig get _draft => ScreenShareConfig(
    mode: _mode,
    customQuality: _quality,
    customFps: _fps,
    maxBitrateKbps: _isCustomMode ? _bitrateKbps : null,
    showCursor: _showCursor,
    simulcast: _simulcast,
  );

  /// Validation result for the current bitrate, checked before starting.
  CommsBitrateError get _bitrateError {
    if (!_isCustomMode) return CommsBitrateError.none;
    return CommsBitrateOptions.validate(
      kbps: _bitrateKbps,
      fps: _draft.resolveMaxFrameRate().round(),
      quality: _draft.resolveEffectiveQuality(),
      isPremium: widget.isPremium,
    );
  }

  void _updateBitrateForSelection({bool forceDefault = false}) {
    if (forceDefault) {
      _userCustomizedBitrate = false;
    }
    _bitrateKbps = ScreenShareQualityFields.bitrateOrDefault(
      _userCustomizedBitrate ? _bitrateKbps : null,
      quality: _quality,
      fps: _fps,
    );
  }

  void _syncPreviewOptions() {
    final video = _previewVideo;
    if (video != null) {
      final opts = _draft.captureOptions(captureScreenAudio: true);
      video.currentOptions = opts;
      try {
        video.mediaStreamTrack.applyConstraints({
          'width': opts.params.dimensions.width,
          'height': opts.params.dimensions.height,
          'frameRate': opts.maxFrameRate,
        });
      } catch (_) {}
    }
  }

  Future<void> _stopPreviewTracks() async {
    final video = _previewVideo;
    final audios = List<LocalAudioTrack>.from(_previewAudio);
    _previewVideo = null;
    _previewAudio = [];
    if (video != null) {
      try {
        await video.stop();
      } catch (_) {}
    }
    for (final audio in audios) {
      try {
        await audio.stop();
      } catch (_) {}
    }
  }

  /// Runs the OS picker and keeps the captured tracks for preview/publish.
  /// On Android the MediaProjection permission + foreground service must be
  /// up before any capture, otherwise getMediaProjection() throws
  /// SecurityException and the app crashes on consent.
  Future<void> _requestCapture() async {
    await _stopPreviewTracks();
    if (!mounted) return;
    setState(() {
      _captureLoading = true;
      _captureFailed = false;
    });
    if (CommsScreenshareAndroid.isAndroid) {
      final ready = await CommsScreenshareAndroid.ensureProjectionReady();
      if (!ready) {
        if (mounted) {
          setState(() {
            _captureLoading = false;
            _captureFailed = true;
          });
        }
        await CommsScreenshareAndroid.teardownProjectionService();
        return;
      }
      if (!mounted) return;
    }
    try {
      final tracks = await LocalVideoTrack.createScreenShareTracksWithAudio(
        _draft.captureOptions(captureScreenAudio: true),
      );
      if (!mounted) {
        for (final t in tracks) {
          try {
            await t.stop();
          } catch (_) {}
        }
        return;
      }
      final videos = tracks.whereType<LocalVideoTrack>().toList();
      final audios = tracks.whereType<LocalAudioTrack>().toList();
      final failed = videos.isEmpty;
      setState(() {
        _previewVideo = videos.isNotEmpty ? videos.first : null;
        _previewAudio = audios;
        _captureLoading = false;
        _captureFailed = failed;
      });
      if (failed && CommsScreenshareAndroid.isAndroid) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
      for (final extra in videos.skip(1)) {
        try {
          await extra.stop();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[ScreenShareSetup] OS capture failed or cancelled: $e');
      if (mounted) {
        setState(() {
          _captureLoading = false;
          _captureFailed = true;
        });
      }
      if (CommsScreenshareAndroid.isAndroid) {
        await CommsScreenshareAndroid.teardownProjectionService();
      }
    }
  }

  Future<void> _loadSources() async {
    setState(() => _loading = true);

    try {
      final type = _selectedType == ScreenShareType.screen
          ? SourceType.Screen
          : SourceType.Window;

      final sources = await desktopCapturer.getSources(types: [type]);
      if (!mounted) return;
      ScreenShareThumbnails.remember(sources);
      setState(() {
        _sources = sources;
        _selectedSource = sources.isNotEmpty ? sources.first : null;
        _loading = false;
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
      debugPrint('[ScreenShareSelector] Error loading desktop sources: $e');
      if (mounted) {
        setState(() {
          _sources = [];
          _loading = false;
        });
      }
    }
  }

  void _onTypeChanged(ScreenShareType type) {
    if (_selectedType == type) return;
    setState(() {
      _selectedType = type;
      // Only what the checkbox means changes, never the choice itself.
      if (!ShareAudio.isSupported && type == ScreenShareType.window) {
        _includeAudio = false;
      }
    });
    _loadSources();
  }

  void _popResult(ScreenShareSetupResult result) {
    _handedOff = true;
    Navigator.of(context, rootNavigator: true).pop(result);
  }

  void _cancel() {
    Navigator.of(context, rootNavigator: true).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_custom) _buildCustomPicker(context) else _buildNativeFlow(context),

        // Audio: one checkbox, once there is a source to attach it to.
        if (ShareAudio.isSupported && _hasSource) ...[
          const SizedBox(height: 4),
          ScreenShareAudioField(
            enabled: _includeAudio,
            desktop: _audioIsDesktop,
            capabilities: _audioCapabilities,
            onChanged: (value) => setState(() => _includeAudio = value),
          ),
        ],
        const SizedBox(height: 16),

        // Per-share video settings (defaults from settings).
        ScreenShareQualityFields(
          mode: _mode,
          customQuality: _quality,
          customFps: _fps,
          bitrateKbps: _bitrateKbps,
          isPremium: widget.isPremium,
          onModeChanged: (v) {
            setState(() {
              _mode = v;
              _showCursor = ScreenSharePreset.fromId(v).showCursor;
              _updateBitrateForSelection(forceDefault: true);
            });
            _syncPreviewOptions();
          },
          onQualityChanged: (v) {
            setState(() {
              _quality = v;
              _updateBitrateForSelection(forceDefault: true);
            });
            _syncPreviewOptions();
          },
          onFpsChanged: (v) {
            setState(() {
              _fps = v;
              _updateBitrateForSelection(forceDefault: true);
            });
            _syncPreviewOptions();
          },
          onBitrateChanged: (v) {
            setState(() {
              _userCustomizedBitrate = true;
              _bitrateKbps = v;
            });
            _syncPreviewOptions();
          },
          simulcast: _simulcast,
          onSimulcastChanged: (v) => setState(() => _simulcast = v),
        ),
        const SizedBox(height: 12),

        // Web: the browser captures it, so the checkbox is the browser's.
        if (kIsWeb)
          Row(
            children: [
              Checkbox(
                value: _includeAudio,
                onChanged: (val) =>
                    setState(() => _includeAudio = val ?? false),
              ),
              const SizedBox(width: 4),
              Text(
                l10n.screenShareIncludeSystemAudio,
                style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
              ),
            ],
          ),

        // Native-picker captures (Wayland portal, web, mobile) always carry the
        // compositor's cursor, so the choice is offered only where the desktop
        // capturer honours it.
        if (_custom)
          Row(
            children: [
              Checkbox(
                value: _showCursor,
                onChanged: (val) => setState(() => _showCursor = val ?? false),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  l10n.screenShareIncludeCursor,
                  style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
                ),
              ),
            ],
          ),
        const SizedBox(height: 16),

        // Bottom Buttons
        Row(
          children: [
            Expanded(
              child: AppButton(label: l10n.cancel, onPressed: _cancel),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton(
                label: l10n.screenShareStart,
                onPressed: _canStart
                    ? () {
                        _popResult(
                          ScreenShareSetupResult(
                            source: _selectedSource,
                            type: _selectedType,
                            includeAudio: _includeAudio,
                            audioTarget: _audioTarget,
                            config: _draft,
                            previewVideoTrack: _custom ? null : _previewVideo,
                            previewAudioTracks: _custom
                                ? const []
                                : _previewAudio,
                          ),
                        );
                      }
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  bool get _canStart =>
      (_custom
          ? (!_loading && _selectedSource != null)
          : (!_captureLoading && _previewVideo != null)) &&
      (!_isCustomMode || _bitrateError == CommsBitrateError.none);

  Widget _buildCustomPicker(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SegmentedSwitch<ScreenShareType>(
            value: _selectedType,
            segmentMinWidth: 140,
            options: [
              SegmentedOption<ScreenShareType>(
                value: ScreenShareType.screen,
                label: l10n.screenShareEntireScreen,
                icon: const Icon(Icons.monitor_rounded, size: 18),
              ),
              SegmentedOption<ScreenShareType>(
                value: ScreenShareType.window,
                label: l10n.screenShareWindow,
                icon: const Icon(Icons.window_rounded, size: 18),
              ),
            ],
            onChanged: _onTypeChanged,
          ),
        ),
        const SizedBox(height: 16),
        if (_loading && _sources.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_sources.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                _selectedType == ScreenShareType.screen
                    ? l10n.screenShareNoScreensDetected
                    : l10n.screenShareNoWindowsDetected,
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            primary: false,
            itemCount: _sources.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 16 / 11,
            ),
            itemBuilder: (context, index) {
              final source = _sources[index];
              final isSelected = _selectedSource?.id == source.id;

              return Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(AppRadius.bg),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _selectedSource = source),
                  borderRadius: BorderRadius.circular(AppRadius.bg),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.bg),
                      border: Border.all(
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.outline.withValues(alpha: 0.12),
                        width: isSelected ? 2.5 : 1,
                      ),
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ScreenShareSourceThumbnail(
                      source: source,
                      expand: true,
                      isSelected: isSelected,
                    ),
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildNativeFlow(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.screenSharePreview,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 260,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.12),
            ),
            color: Colors.black,
          ),
          clipBehavior: Clip.antiAlias,
          child: _captureLoading
              ? const Center(child: CircularProgressIndicator())
              : _previewVideo == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.monitor_rounded,
                          size: 36,
                          color: Colors.white24,
                        ),
                        const SizedBox(height: 12),
                        if (_captureFailed) ...[
                          Text(
                            l10n.screenShareCaptureFailed,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        AppButton(
                          label: _captureFailed
                              ? l10n.screenShareRetry
                              : l10n.screenSharePickSource,
                          onPressed: _requestCapture,
                        ),
                      ],
                    ),
                  ),
                )
              : VideoTrackRenderer(_previewVideo!, fit: VideoViewFit.cover),
        ),
        if (_previewVideo != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _captureLoading ? null : _requestCapture,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l10n.screenShareChangeSource),
            ),
          ),
        ],
      ],
    );
  }
}
