import 'package:flutter/foundation.dart';
import 'package:novyse/core/stores/message/message_model.dart';

/// Phase of the first load of a message window.
enum MessageLoadPhase { idle, loading, ready, empty, error }

/// Status of a pagination edge (older or newer messages).
enum MessageEdgeStatus { idle, loading, error }

/// State for one contiguous message window of a specific chat & sub-channel.
///
/// [messages] are ordered newest-first, ready for the reversed ListView.
@immutable
class MessageListState {
  final List<MessageModel> messages;

  /// True while any page request is in flight (kept for UI compatibility).
  final bool loading;

  /// True when older messages exist in the database (kept for compatibility).
  final bool hasMore;

  /// True after the first load succeeded (even if the result is empty).
  final bool historyLoaded;

  /// True when newer messages exist after the current window.
  final bool hasNewer;

  final MessageLoadPhase initialPhase;
  final MessageEdgeStatus olderStatus;
  final MessageEdgeStatus newerStatus;

  /// Oldest unread incoming message id in the database, if any.
  final int? firstUnreadId;

  /// Number of incoming unread messages in the database.
  final int unreadCount;

  /// Message the window was centered on by a jump, if any.
  final dynamic anchorId;

  /// Increments when a live new-message event changes the window. Page loads
  /// and jumps leave it unchanged, so the UI can tell them apart.
  final int newMessageVersion;

  const MessageListState({
    this.messages = const [],
    this.loading = false,
    this.hasMore = true,
    this.historyLoaded = false,
    this.hasNewer = false,
    this.initialPhase = MessageLoadPhase.idle,
    this.olderStatus = MessageEdgeStatus.idle,
    this.newerStatus = MessageEdgeStatus.idle,
    this.firstUnreadId,
    this.unreadCount = 0,
    this.anchorId,
    this.newMessageVersion = 0,
  });

  /// True when there are unread messages but the divider is outside the window.
  bool get hasUnreadOutsideWindow =>
      firstUnreadId != null &&
      unreadCount > 0 &&
      !messages.any((m) => m.id.toString() == firstUnreadId.toString());

  static const Object _unset = Object();

  MessageListState copyWith({
    List<MessageModel>? messages,
    bool? loading,
    bool? hasMore,
    bool? historyLoaded,
    bool? hasNewer,
    MessageLoadPhase? initialPhase,
    MessageEdgeStatus? olderStatus,
    MessageEdgeStatus? newerStatus,
    Object? firstUnreadId = _unset,
    int? unreadCount,
    Object? anchorId = _unset,
    int? newMessageVersion,
  }) {
    return MessageListState(
      messages: messages ?? this.messages,
      loading: loading ?? this.loading,
      hasMore: hasMore ?? this.hasMore,
      historyLoaded: historyLoaded ?? this.historyLoaded,
      hasNewer: hasNewer ?? this.hasNewer,
      initialPhase: initialPhase ?? this.initialPhase,
      olderStatus: olderStatus ?? this.olderStatus,
      newerStatus: newerStatus ?? this.newerStatus,
      firstUnreadId: identical(firstUnreadId, _unset)
          ? this.firstUnreadId
          : firstUnreadId as int?,
      unreadCount: unreadCount ?? this.unreadCount,
      anchorId: identical(anchorId, _unset) ? this.anchorId : anchorId,
      newMessageVersion: newMessageVersion ?? this.newMessageVersion,
    );
  }
}
