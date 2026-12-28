import 'package:flutter/foundation.dart';
import 'package:novyse/core/stores/message_model.dart';

/// State for the paginated message list of a specific chat & sub-channel.
@immutable
class MessageListState {
  final List<MessageModel> messages;
  final bool loading;
  final bool hasMore;
  final bool historyLoaded;

  const MessageListState({
    this.messages = const [],
    this.loading = false,
    this.hasMore = true,
    this.historyLoaded = false,
  });

  MessageListState copyWith({
    List<MessageModel>? messages,
    bool? loading,
    bool? hasMore,
    bool? historyLoaded,
  }) {
    return MessageListState(
      messages: messages ?? this.messages,
      loading: loading ?? this.loading,
      hasMore: hasMore ?? this.hasMore,
      historyLoaded: historyLoaded ?? this.historyLoaded,
    );
  }
}
