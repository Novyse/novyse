import 'package:hugeicons/hugeicons.dart';
import 'package:novyse/core/comms/audio/noise_filter.dart';
import 'package:novyse/core/comms/comms_controller.dart';
import 'package:novyse/core/comms/devices/comms_bitrate_options.dart';
import 'package:novyse/core/comms/devices/comms_media_constraints.dart';
import 'package:novyse/core/comms/devices/comms_quality_options.dart';
import 'package:novyse/core/comms/devices/comms_setting_options.dart';
import 'package:novyse/core/settings/settings_models.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse_audio/novyse_audio.dart';

/// DeepFilterNet is not part of the shipped build: the guide tells the user how
/// to install it themselves.
const deepFilterNetGuideUrl =
    'https://github.com/Novyse/packages/blob/main/audio-sdk/docs/deepfilternet.md';

/// Comms settings.
final List<SettingCategory> commsCategory = [
  SettingCategory(
    id: 'comms',
    title: (l) => l.settingsCategoryCommsTitle,
    subtitle: (l) => l.settingsCategoryCommsSubtitle,
    icon: HugeIcons.strokeRoundedMic01,
    pages: [
      SettingPage(
        id: 'comms_voice',
        title: (l) => l.settingsPageCommsVoiceTitle,
        subtitle: (l) => l.settingsPageCommsVoiceSubtitle,
        groups: [
          SettingGroup(
            id: 'voice',
            title: (l) => l.settingsGroupVoiceTitle,
            items: [
              SettingItem(
                id: 'input_device',
                title: (l) => l.settingsItemInputDeviceTitle,
                subtitle: (l) => l.settingsItemInputDeviceSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.inputDevice',
                scope: SettingScope.local,
                defaultValue: 'default',
                optionsLoader: loadMicOptions,
                onOptionPicked: saveMicOption,
              ),
              SettingItem(
                id: 'output_device',
                title: (l) => l.settingsItemOutputDeviceTitle,
                subtitle: (l) => l.settingsItemOutputDeviceSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.outputDevice',
                scope: SettingScope.local,
                defaultValue: 'default',
                optionsLoader: loadSpeakerOptions,
                onOptionPicked: saveSpeakerOption,
              ),
              SettingItem(
                id: 'mute_mic_with_speaker',
                title: (l) => l.settingsItemMuteMicWithSpeakerTitle,
                subtitle: (l) => l.settingsItemMuteMicWithSpeakerSubtitle,
                component: SettingComponent.switchToggle,
                settingKey: CommsNotifier.muteMicWithSpeakerSettingsKey,
                scope: SettingScope.local,
                defaultValue: true,
              ),
              SettingItem(
                id: 'mic_test',
                title: (l) => l.settingsItemMicTestTitle,
                subtitle: (l) => l.settingsItemMicTestSubtitle,
                component: SettingComponent.action,
                scope: SettingScope.local,
                actionId: 'micTest',
                disabled: true,
              ),
              SettingItem(
                id: 'input_mode',
                title: (l) => l.settingsItemInputModeTitle,
                subtitle: (l) => l.settingsItemInputModeSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.inputMode',
                scope: SettingScope.local,
                defaultValue: 'vad',
                options: [
                  SettingOption(
                    'vad',
                    (l) => l.settingsOptionInputModeVadLabel,
                  ),
                  SettingOption(
                    'ptt',
                    (l) => l.settingsOptionInputModePttLabel,
                  ),
                ],
                disabled: true,
              ),
              SettingItem(
                id: 'noise_suppression',
                title: (l) => l.settingsItemNoiseSuppressionTitle,
                subtitle: (l) => l.settingsItemNoiseSuppressionSubtitle,
                component: SettingComponent.select,
                settingKey: NoiseFilter.modeKey,
                scope: SettingScope.local,
                defaultValue: 'light',
                options: [
                  SettingOption(
                    'off',
                    (l) => l.settingsOptionNoiseReductionOffLabel,
                    description: (l) =>
                        l.settingsOptionNoiseReductionOffDescription,
                  ),
                  SettingOption(
                    'light',
                    (l) => l.settingsOptionNoiseReductionLightLabel,
                    description: (l) =>
                        l.settingsOptionNoiseReductionLightDescription,
                  ),
                  SettingOption(
                    'strong',
                    (l) => l.settingsOptionNoiseReductionStrongLabel,
                    description: (l) =>
                        l.settingsOptionNoiseReductionStrongDescription,
                  ),
                  SettingOption(
                    'heavy',
                    (l) => l.settingsOptionNoiseReductionHeavyLabel,
                    description: NovyseAudio.supports(NoiseNode.heavy)
                        ? (l) => l.settingsOptionNoiseReductionHeavyDescription
                        : (l) => l.settingsOptionNoiseReductionHeavyUnavailable,
                    url: NovyseAudio.supports(NoiseNode.heavy)
                        ? null
                        : deepFilterNetGuideUrl,
                    disabled: !NovyseAudio.supports(NoiseNode.heavy),
                    hidden:
                        !isDesktop && !NovyseAudio.supports(NoiseNode.heavy),
                  ),
                ],
                onOptionPicked: saveNoiseFilterOption,
              ),
              SettingItem(
                id: 'expander',
                title: (l) => l.settingsItemExpanderTitle,
                subtitle: (l) => l.settingsItemExpanderSubtitle,
                component: SettingComponent.switchToggle,
                settingKey: 'comms.expander',
                scope: SettingScope.local,
                defaultValue: false,
                disabled: true,
              ),
              SettingItem(
                id: 'noise_gate',
                title: (l) => l.settingsItemNoiseGateTitle,
                subtitle: (l) => l.settingsItemNoiseGateSubtitle,
                component: SettingComponent.slider,
                settingKey: 'comms.noiseGateDb',
                scope: SettingScope.local,
                defaultValue: -42,
                min: -60,
                max: 0,
                disabled: true,
              ),
              SettingItem(
                id: 'keystroke_attenuation',
                title: (l) => l.settingsItemKeystrokeAttenuationTitle,
                subtitle: (l) => l.settingsItemKeystrokeAttenuationSubtitle,
                component: SettingComponent.switchToggle,
                settingKey: 'comms.keystrokeAttenuation',
                scope: SettingScope.local,
                defaultValue: false,
                disabled: true,
              ),
              SettingItem(
                id: 'echo_cancellation',
                title: (l) => l.settingsItemEchoCancellationTitle,
                subtitle: (l) => l.settingsItemEchoCancellationSubtitle,
                component: SettingComponent.switchToggle,
                settingKey: 'comms.echoCancellation',
                scope: SettingScope.local,
                defaultValue: false,
                disabled: true,
              ),
            ],
          ),
        ],
      ),
      SettingPage(
        id: 'comms_video',
        title: (l) => l.settingsPageCommsVideoTitle,
        subtitle: (l) => l.settingsPageCommsVideoSubtitle,
        groups: [
          SettingGroup(
            id: 'video',
            title: (l) => l.settingsGroupVideoTitle,
            items: [
              SettingItem(
                id: 'webcam',
                title: (l) => l.settingsItemWebcamTitle,
                subtitle: (l) => l.settingsItemWebcamSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.webcam',
                scope: SettingScope.local,
                defaultValue: 'default',
                optionsLoader: loadCameraOptions,
                onOptionPicked: saveCameraOption,
              ),
              SettingItem(
                id: 'video_quality',
                title: (l) => l.settingsItemVideoQualityTitle,
                subtitle: (l) => l.settingsItemVideoQualitySubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.videoQuality',
                scope: SettingScope.local,
                defaultValue: '1080p',
                options: CommsQualityOptions.videoQualityOptions(),
                onOptionPicked: saveVideoQualityOption,
              ),
              SettingItem(
                id: 'video_fps',
                title: (l) => l.settingsItemVideoFpsTitle,
                subtitle: (l) => l.settingsItemVideoFpsSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.videoFramerate',
                scope: SettingScope.local,
                defaultValue: '60',
                options: CommsQualityOptions.fpsOptions(),
                onOptionPicked: saveVideoFpsOption,
              ),
              SettingItem(
                id: 'video_bitrate',
                title: (l) => l.settingsItemVideoBitrateTitle,
                subtitle: (l) => l.settingsItemVideoBitrateSubtitle,
                component: SettingComponent.stepper,
                settingKey: CommsMediaConstraints.videoBitrateKey,
                scope: SettingScope.local,
                defaultValue: CommsBitrateOptions.fhd60.defaultKbps,
                step: CommsBitrateOptions.stepKbps.toDouble(),
                min: CommsBitrateOptions.fhd60.minKbps.toDouble(),
                max: CommsBitrateOptions.fhd60.maxKbps.toDouble(),
                onOptionPicked: saveVideoBitrateOption,
              ),
              SettingItem(
                id: 'virtual_bg',
                title: (l) => l.settingsItemVirtualBgTitle,
                subtitle: (l) => l.settingsItemVirtualBgSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.virtualBackground',
                scope: SettingScope.local,
                defaultValue: 'none',
                options: [
                  SettingOption(
                    'none',
                    (l) => l.settingsOptionVirtualBgNoneLabel,
                  ),
                  SettingOption(
                    'light_blur',
                    (l) => l.settingsOptionVirtualBgLightBlurLabel,
                  ),
                  SettingOption(
                    'heavy_blur',
                    (l) => l.settingsOptionVirtualBgHeavyBlurLabel,
                  ),
                  SettingOption(
                    'custom',
                    (l) => l.settingsOptionVirtualBgCustomLabel,
                  ),
                ],
                disabled: true,
              ),
            ],
          ),
        ],
      ),
      SettingPage(
        id: 'comms_screenshare',
        title: (l) => l.settingsPageCommsScreenshareTitle,
        subtitle: (l) => l.settingsPageCommsScreenshareSubtitle,
        groups: [
          SettingGroup(
            id: 'screenshare',
            title: (l) => l.settingsGroupScreenshareTitle,
            items: [
              SettingItem(
                id: 'share_quality',
                title: (l) => l.settingsItemShareQualityTitle,
                subtitle: (l) => l.settingsItemShareQualitySubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.shareQuality',
                scope: SettingScope.local,
                defaultValue: CommsMediaConstraints.defaultShareMode,
                options: CommsQualityOptions.shareModeOptions(),
                onOptionPicked: saveShareModeOption,
              ),
              SettingItem(
                id: 'share_custom_quality',
                title: (l) => l.settingsItemShareCustomQualityTitle,
                subtitle: (l) => l.settingsItemShareCustomQualitySubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.shareCustomQuality',
                scope: SettingScope.local,
                defaultValue: '1080p',
                options: CommsQualityOptions.shareCustomQualityOptions(),
                onOptionPicked: saveShareCustomQualityOption,
                visibleWhen: const SettingVisibleWhen(
                  'comms.shareQuality',
                  'custom',
                  defaultValue: CommsMediaConstraints.defaultShareMode,
                ),
              ),
              SettingItem(
                id: 'share_custom_fps',
                title: (l) => l.settingsItemShareCustomFpsTitle,
                subtitle: (l) => l.settingsItemShareCustomFpsSubtitle,
                component: SettingComponent.select,
                settingKey: 'comms.shareCustomFps',
                scope: SettingScope.local,
                defaultValue: '60',
                options: CommsQualityOptions.fpsOptions(),
                onOptionPicked: saveShareCustomFpsOption,
                visibleWhen: const SettingVisibleWhen(
                  'comms.shareQuality',
                  'custom',
                  defaultValue: CommsMediaConstraints.defaultShareMode,
                ),
              ),
              SettingItem(
                id: 'share_custom_bitrate',
                title: (l) => l.settingsItemShareCustomBitrateTitle,
                subtitle: (l) => l.settingsItemShareCustomBitrateSubtitle,
                component: SettingComponent.stepper,
                settingKey: CommsMediaConstraints.shareCustomBitrateKey,
                scope: SettingScope.local,
                defaultValue: CommsBitrateOptions.fhd60.defaultKbps,
                step: CommsBitrateOptions.stepKbps.toDouble(),
                min: CommsBitrateOptions.fhd60.minKbps.toDouble(),
                max: CommsBitrateOptions.fhd60.maxKbps.toDouble(),
                onOptionPicked: saveShareCustomBitrateOption,
                visibleWhen: const SettingVisibleWhen(
                  'comms.shareQuality',
                  'custom',
                  defaultValue: CommsMediaConstraints.defaultShareMode,
                ),
              ),
              SettingItem(
                id: 'hifi_audio',
                title: (l) => l.settingsItemHifiAudioTitle,
                subtitle: (l) => l.settingsItemHifiAudioSubtitle,
                component: SettingComponent.switchToggle,
                settingKey: 'comms.hifiAudioPassthrough',
                scope: SettingScope.local,
                defaultValue: true,
              ),
            ],
          ),
        ],
      ),
      SettingPage(
        id: 'comms_sounds',
        title: (l) => l.settingsPageCommsSoundsTitle,
        subtitle: (l) => l.settingsPageCommsSoundsSubtitle,
        groups: [
          SettingGroup(
            id: 'comms_sound_items',
            title: (l) => l.settingsGroupCommsSoundItemsTitle,
            items: [
              SettingItem(
                id: 'soundboard',
                title: (l) => l.settingsItemSoundboardTitle,
                subtitle: (l) => l.settingsItemSoundboardSubtitle,
                component: SettingComponent.custom,
                settingKey: 'comms.soundboard',
                scope: SettingScope.local,
                defaultValue: '{}',
                customRendererId: 'soundboard',
                disabled: true,
              ),
            ],
          ),
        ],
      ),
      SettingPage(
        id: 'comms_volumes',
        title: (l) => l.settingsPageCommsVolumesTitle,
        subtitle: (l) => l.settingsPageCommsVolumesSubtitle,
        groups: [
          SettingGroup(
            id: 'volumes',
            title: (l) => l.settingsGroupVolumesTitle,
            items: [
              SettingItem(
                id: 'volumes_list',
                title: (l) => l.settingsItemVolumesListTitle,
                subtitle: (l) => l.settingsItemVolumesListSubtitle,
                component: SettingComponent.custom,
                settingKey: 'comms.remoteVolumes',
                scope: SettingScope.local,
                defaultValue: const {},
                hidden: true,
              ),
            ],
          ),
        ],
      ),
    ],
  ),
];
