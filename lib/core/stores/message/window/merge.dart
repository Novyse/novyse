import 'package:novyse/core/stores/message/message_model.dart';

/// Pure merge rules for one contiguous message window.
///
/// Pages are received already ordered newest-first. Messages whose id is
/// already loaded are skipped, so overlapping pages never duplicate rows.

/// Appends an older page after [current].
List<MessageModel> appendOlderPage(
  List<MessageModel> current,
  List<MessageModel> pageNewestFirst,
) {
  final seen = current.map((m) => m.id.toString()).toSet();
  return [
    ...current,
    ...pageNewestFirst.where((m) => seen.add(m.id.toString())),
  ];
}

/// Prepends a newer page before [current].
List<MessageModel> prependNewerPage(
  List<MessageModel> current,
  List<MessageModel> pageNewestFirst,
) {
  final seen = current.map((m) => m.id.toString()).toSet();
  return [
    ...pageNewestFirst.where((m) => seen.add(m.id.toString())),
    ...current,
  ];
}
