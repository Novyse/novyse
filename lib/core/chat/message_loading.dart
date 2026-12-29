import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opaque position of a message in the conversation ordering.
///
/// Messages are ordered by `(created_at, id)`. [createdAt] is the raw
/// `created_at` value stored in SQLite, so the cursor stays valid across
/// conversions between database rows and [DateTime] values.
class MessageCursor {
  const MessageCursor({required this.createdAt, required this.id});

  final String createdAt;
  final int id;

  @override
  bool operator ==(Object other) =>
      other is MessageCursor && other.createdAt == createdAt && other.id == id;

  @override
  int get hashCode => Object.hash(createdAt, id);

  @override
  String toString() => 'MessageCursor($createdAt, $id)';
}

/// One page returned by the database, always in chronological order
/// (oldest to newest). Messages are raw rows; the controller maps them to
/// models.
class MessagePage {
  const MessagePage({
    required this.messages,
    this.olderCursor,
    this.newerCursor,
    this.hasOlder = false,
    this.hasNewer = false,
  });

  final List<Map<String, dynamic>> messages;
  final MessageCursor? olderCursor;
  final MessageCursor? newerCursor;
  final bool hasOlder;
  final bool hasNewer;

  static const empty = MessagePage(messages: []);
}

/// Limits and timing used by the message window controller and list.
class MessageLoadingConfig {
  const MessageLoadingConfig({
    this.pageSize = 50,
    this.aroundBefore = 20,
    this.aroundAfter = 4,
    this.prefetchPixels = 400.0,
    this.nearBottomPixels = 80.0,
    this.scrollToBottomThreshold = 1.0,
    this.readDebounce = const Duration(milliseconds: 400),
    this.highlightDuration = const Duration(seconds: 2),
    this.jumpScrollDuration = const Duration(milliseconds: 300),
    this.bottomScrollDuration = const Duration(milliseconds: 200),
    this.searchDebounce = const Duration(milliseconds: 250),
  });

  /// Messages loaded per page when no explicit limit is passed.
  final int pageSize;

  /// Messages loaded before the target when jumping to a message.
  final int aroundBefore;

  /// Messages loaded after the target when jumping to a message.
  final int aroundAfter;

  /// Distance from an edge of the list that triggers the next page.
  final double prefetchPixels;

  /// Distance from the newest edge still treated as "at the bottom".
  final double nearBottomPixels;

  /// Distance from the newest edge above which the down-arrow is shown.
  final double scrollToBottomThreshold;

  /// Pause after scrolling before visible messages are marked as read.
  final Duration readDebounce;

  /// Duration of the temporary jump/search highlight.
  final Duration highlightDuration;

  /// Duration of the scroll animation to a message.
  final Duration jumpScrollDuration;

  /// Duration of the scroll animation back to the newest edge.
  final Duration bottomScrollDuration;

  /// Debounce applied while typing a search query.
  final Duration searchDebounce;
}

final messageLoadingConfigProvider = Provider<MessageLoadingConfig>(
  (ref) => const MessageLoadingConfig(),
);
