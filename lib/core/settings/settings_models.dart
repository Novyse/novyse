/// Data model for the settings catalog.
///
/// Hierarchy: `Category -> Page -> Group -> Item`.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/utils/platform.dart';

extension SettingsL10nX on BuildContext {
  String settingsText(String Function(AppLocalizations) text) =>
      text(AppLocalizations.of(this)!);
}

typedef SettingOptionsLoader = Future<List<SettingOption>> Function(
  WidgetRef ref,
);

typedef SettingOptionPicked = Future<void> Function(
  WidgetRef ref,
  String value,
);

typedef SettingDateTimeValue = DateTime? Function(WidgetRef ref);

typedef SettingDateTimeChanged = void Function(WidgetRef ref, DateTime value);

typedef SettingValueCleared = void Function(WidgetRef ref);

class SettingColorValue {
  final LinearGradient? gradient;
  final double angle;
  final String? previewText;

  const SettingColorValue({this.gradient, this.angle = 90, this.previewText});
}

typedef SettingColorValueLoader = SettingColorValue Function(WidgetRef ref);

typedef SettingColorChanged = void Function(
  WidgetRef ref,
  LinearGradient gradient,
  double angle,
);

/// Conditional visibility: the item renders only when the persisted setting
/// at [settingKey] equals [equals] (falls back to [defaultValue] when unset).
class SettingVisibleWhen {
  final String settingKey;
  final Object? equals;
  final Object? defaultValue;
  const SettingVisibleWhen(this.settingKey, this.equals, {this.defaultValue});
}

/// Conditional disabled state: the item renders non-interactive when the
/// persisted setting at [settingKey] equals [equals]
/// (falls back to [defaultValue] when unset).
class SettingDisabledWhen {
  final String settingKey;
  final Object? equals;
  final Object? defaultValue;
  const SettingDisabledWhen(this.settingKey, this.equals, {this.defaultValue});
}

enum SettingScope { local, synchronized }

enum SettingComponent {
  navigation,
  modal,
  externalLink,
  switchToggle,
  select,
  multiSelect,
  slider,
  textInput,
  colorPicker,
  dateTime,
  value,
  staticText,
  action,
  custom,
  hotkey,
  stepper,
}

enum SettingDateTimeMode { date, time, dateTime }

/// A stable selectable value with a localized label ([label]).
///
/// [description] is an optional second line under the label in the select
/// sheet: what the option costs or does better, why it is unavailable. It is
/// not shown in the collapsed row, which keeps the current value short.
///
/// When [disabled] is true the option renders non-interactive.
///
/// When [hidden] is true the option is left out of every picker (and of the
/// multi-select list) but stays in the catalog, so the value and its metadata
/// are kept for the platforms that can use it. [disabled] is still the right
/// flag for "shown but not selectable"; [hidden] is for "not offered here".
class SettingOption {
  final String value;
  final String Function(AppLocalizations) label;
  final String Function(AppLocalizations)? description;
  final bool disabled;
  final bool hidden;
  final String? url;

  /// Action the description opens instead of [url]
  final String? linkActionId;

  /// Label of the link line. When set, [description] stays plain text above it;
  /// when absent the description itself is the link.
  final String Function(AppLocalizations)? linkLabel;

  const SettingOption(
    this.value,
    this.label, {
    this.description,
    this.disabled = false,
    this.hidden = false,
    this.url,
    this.linkActionId,
    this.linkLabel,
  });
}

/// A single row/element inside a group.
///
/// - [settingKey]: persisted preference key (absent for actions,
///   read-only info and navigation elements).
/// - [scope]: required when [settingKey] is present.
/// - [actionId]: handler id resolved by the Flutter action registry.
/// - [externalUrl]: URL opened directly by the external link row
///   (no action needed; only for [SettingComponent.externalLink]).
/// - [customRendererId]: renderer id for complex domain UI.
/// - [optionsLoader]/[onOptionPicked]: optional lazy select behavior. When
///   [optionsLoader] is present the select sheet calls it on open (spinner
///   meanwhile) instead of using static [options]; [onOptionPicked] handles
///   the tap, defaulting to the standard persist by [settingKey]. The
///   catalog references top-level feature functions, so settings never
///   imports feature code.
/// - [valueProviderId]: provider id for read-only values (e.g. app version).
/// - [dateTime*]/[color*]: feature bindings for date/color rows
///   (same pattern as [optionsLoader]).
/// - [disabled]: when true the row renders non-interactive (WIP placeholder).
///   Defaults to false.
/// - [disabledWhen]: when set, the row also renders non-interactive while
///   the watched setting equals the given value (e.g. open-in-background
///   while open-on-startup is off).
/// - [hidden]: when true the item is never shown in settings UI (pages,
///   groups, search and renderer all skip it). Defaults to false.
/// - [supportedOS]: OS list where the item is visible. Defaults to all
///   [AppOS.values]; e.g. tray/startup items use only desktop OS.
class SettingItem {
  final String id;
  final SettingComponent component;
  final String? settingKey;
  final SettingScope? scope;
  final Object? defaultValue;
  final List<SettingOption>? options;
  final double? min;
  final double? max;
  final double? step;

  /// Decimals kept by a [SettingComponent.stepper] (0 keeps it an integer).
  final int fractionDigits;
  final String? actionId;
  final String? externalUrl;
  final String? customRendererId;
  final SettingOptionsLoader? optionsLoader;
  final SettingOptionPicked? onOptionPicked;
  final String? valueProviderId;
  final String? targetPageId;
  final SettingDateTimeMode? dateTimeMode;
  final int? yearsBack;
  final int? yearsForward;
  final SettingDateTimeValue? dateTimeValue;
  final SettingDateTimeChanged? onDateTimeChanged;
  final SettingValueCleared? onDateTimeCleared;
  final SettingColorValueLoader? colorValue;
  final SettingColorChanged? onColorChanged;
  final SettingValueCleared? onColorCleared;
  final List<List<dynamic>>? icon;
  final String Function(AppLocalizations) title;
  final String Function(AppLocalizations) subtitle;
  final bool danger;
  final bool disabled;
  final bool hidden;
  final List<AppOS> supportedOS;
  final SettingVisibleWhen? visibleWhen;
  final SettingDisabledWhen? disabledWhen;

  const SettingItem({
    required this.id,
    required this.component,
    required this.title,
    required this.subtitle,
    this.settingKey,
    this.scope,
    this.defaultValue,
    this.options,
    this.min,
    this.max,
    this.step,
    this.fractionDigits = 0,
    this.actionId,
    this.externalUrl,
    this.customRendererId,
    this.optionsLoader,
    this.onOptionPicked,
    this.valueProviderId,
    this.targetPageId,
    this.dateTimeMode,
    this.yearsBack,
    this.yearsForward,
    this.dateTimeValue,
    this.onDateTimeChanged,
    this.onDateTimeCleared,
    this.colorValue,
    this.onColorChanged,
    this.onColorCleared,
    this.icon,
    this.danger = false,
    this.disabled = false,
    this.hidden = false,
    this.supportedOS = AppOS.values,
    this.visibleWhen,
    this.disabledWhen,
  });

  /// Whether this item should be shown on the current OS.
  bool get isSupportedOnCurrentOS => supportedOS.contains(currentOS);

  /// Whether the row must render as non-interactive.
  bool get isEffectivelyDisabled => disabled || !isSupportedOnCurrentOS;

  /// Whether the item may appear anywhere in settings UI.
  bool get isVisible => !hidden;
}

class SettingGroup {
  final String id;
  final String Function(AppLocalizations) title;
  final List<SettingItem> items;
  const SettingGroup({
    required this.id,
    required this.title,
    required this.items,
  });
}

class SettingPage {
  final String id;
  final String Function(AppLocalizations) title;
  final String Function(AppLocalizations) subtitle;
  final List<SettingGroup> groups;
  const SettingPage({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.groups,
  });
}

class SettingCategory {
  final String id;
  final List<List<dynamic>> icon;
  final String Function(AppLocalizations) title;
  final String Function(AppLocalizations) subtitle;
  final List<SettingPage> pages;
  final List<SettingItem> items;
  final bool hidden;

  const SettingCategory({
    required this.id,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.pages = const [],
    this.items = const [],
    this.hidden = false,
  });
}
