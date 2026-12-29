import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/message/message_store.dart';

/// One row of the flattened message list (newest-first order).
sealed class MessageListEntry {
  const MessageListEntry();

  Key get key;
}

/// A chat message bubble row.
final class MessageListMessageEntry extends MessageListEntry {
  const MessageListMessageEntry(this.message, this.key);

  final MessageModel message;
  @override
  final Key key;
}

/// A date pill row ("Today", "12/03/2026", ...).
final class MessageListDateEntry extends MessageListEntry {
  const MessageListDateEntry(this.date, this.key);

  final DateTime date;
  @override
  final Key key;
}

/// The "new messages" separator row.
final class MessageListUnreadEntry extends MessageListEntry {
  const MessageListUnreadEntry(this.key);

  @override
  final Key key;
}

/// Flat entries plus the key -> index lookup used by
/// [ListView.builder.findChildIndexCallback].
class MessageListEntries {
  const MessageListEntries({required this.items, required this.indexByKey});

  static const empty = MessageListEntries(items: [], indexByKey: {});

  final List<MessageListEntry> items;
  final Map<Key, int> indexByKey;
}

/// Builds the flat list for the newest-first, `reverse: true` ListView.
///
/// [messages] is newest-first. For each message it adds the message row and,
/// when needed, the unread divider and the date separator for its day.
MessageListEntries buildMessageListEntries(
  List<MessageModel> messages,
  int? unreadId,
) {
  final entries = <MessageListEntry>[];

  for (var i = 0; i < messages.length; i++) {
    final msg = messages[i];
    entries.add(
      MessageListMessageEntry(msg, ValueKey<String>('msg_${msg.id}')),
    );

    if (unreadId != null && msg.id.toString() == unreadId.toString()) {
      entries.add(
        MessageListUnreadEntry(ValueKey<String>('unread_$unreadId')),
      );
    }

    final msgDate = msg.createdAt.toLocal();
    final isFirstOfDay =
        (i == messages.length - 1) ||
        !_isSameDay(msgDate, messages[i + 1].createdAt.toLocal());
    if (isFirstOfDay) {
      entries.add(
        MessageListDateEntry(
          msgDate,
          ValueKey<String>(
            'date_entry_${msgDate.year}_${msgDate.month}_${msgDate.day}',
          ),
        ),
      );
    }
  }

  final indices = <Key, int>{};
  for (var i = 0; i < entries.length; i++) {
    indices[entries[i].key] = i;
  }

  return MessageListEntries(items: entries, indexByKey: indices);
}

bool _isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
