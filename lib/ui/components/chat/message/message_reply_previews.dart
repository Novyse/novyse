import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/ui/components/chat/message/message_reply.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

/// Resolves a reply target that is not in the loaded message window.
typedef ReplyMessageLookup = Future<MessageModel?> Function(
  String chatUUID,
  int subID,
  int messageID,
);

/// Builds one [MessageReply] preview for each entry in
/// [MessageModel.replyTos]. Targets outside the loaded window are resolved
/// asynchronously with [lookupMessage], without changing the window.
List<Widget> buildMessageReplyPreviews(
  BuildContext context, {
  required MessageModel message,
  required MessageModel? Function(String chatUUID, int subID, int messageID)?
  getMessage,
  ReplyMessageLookup? lookupMessage,
  required UserModel? Function(String uuid)? getUser,
  bool isSender = false,
  required void Function({
    required String chatUUID,
    required int subID,
    required int messageID,
    int? rangeStart,
    int? rangeEnd,
  })?
  onReplyTap,
}) {
  if (message.replyTos.isEmpty ||
      (getMessage == null && lookupMessage == null)) {
    return [];
  }

  final widgets = <Widget>[];
  for (final replyTo in message.replyTos) {
    if (replyTo is! Map) continue;
    final chatUUID = (replyTo['chatUUID'] ?? '').toString();
    final subID = _parseInt(replyTo['subID']);
    final messageID = _parseInt(replyTo['messageID']);
    final rangeStart = replyTo['rangeStart'] is num
        ? (replyTo['rangeStart'] as num).toInt()
        : null;
    final rangeEnd = replyTo['rangeEnd'] is num
        ? (replyTo['rangeEnd'] as num).toInt()
        : null;

    final replyMessage = getMessage?.call(chatUUID, subID, messageID);
    if (replyMessage != null) {
      widgets.add(
        _replyWidget(
          context,
          replyMessage: replyMessage,
          chatUUID: chatUUID,
          subID: subID,
          messageID: messageID,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          getUser: getUser,
          isSender: isSender,
          onReplyTap: onReplyTap,
        ),
      );
    } else if (lookupMessage != null) {
      widgets.add(
        _DeferredReplyPreview(
          key: ValueKey('deferred-reply-$chatUUID-$subID-$messageID'),
          chatUUID: chatUUID,
          subID: subID,
          messageID: messageID,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          lookupMessage: lookupMessage,
          getUser: getUser,
          isSender: isSender,
          onReplyTap: onReplyTap,
        ),
      );
    }
  }
  return widgets;
}

Widget _replyWidget(
  BuildContext context, {
  required MessageModel replyMessage,
  required String chatUUID,
  required int subID,
  required int messageID,
  int? rangeStart,
  int? rangeEnd,
  required UserModel? Function(String uuid)? getUser,
  required bool isSender,
  required void Function({
    required String chatUUID,
    required int subID,
    required int messageID,
    int? rangeStart,
    int? rangeEnd,
  })?
  onReplyTap,
}) {
  final replySender = getUser?.call(replyMessage.userUUID);
  final senderName = replySender?.name ?? context.l10n.chatUnknown;

  return MessageReply(
    senderName: senderName,
    message: replyMessage,
    chatUUID: chatUUID,
    messageID: messageID,
    rangeStart: rangeStart,
    rangeEnd: rangeEnd,
    isSender: isSender,
    onTap: () {
      onReplyTap?.call(
        chatUUID: chatUUID,
        subID: subID,
        messageID: messageID,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      );
    },
  );
}

/// Loads a reply target outside the window once and renders its preview.
class _DeferredReplyPreview extends StatefulWidget {
  const _DeferredReplyPreview({
    super.key,
    required this.chatUUID,
    required this.subID,
    required this.messageID,
    required this.rangeStart,
    required this.rangeEnd,
    required this.lookupMessage,
    required this.getUser,
    required this.isSender,
    required this.onReplyTap,
  });

  final String chatUUID;
  final int subID;
  final int messageID;
  final int? rangeStart;
  final int? rangeEnd;
  final ReplyMessageLookup lookupMessage;
  final UserModel? Function(String uuid)? getUser;
  final bool isSender;
  final void Function({
    required String chatUUID,
    required int subID,
    required int messageID,
    int? rangeStart,
    int? rangeEnd,
  })?
  onReplyTap;

  @override
  State<_DeferredReplyPreview> createState() => _DeferredReplyPreviewState();
}

class _DeferredReplyPreviewState extends State<_DeferredReplyPreview> {
  MessageModel? _message;
  bool _resolved = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _DeferredReplyPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatUUID != widget.chatUUID ||
        oldWidget.subID != widget.subID ||
        oldWidget.messageID != widget.messageID) {
      _message = null;
      _resolved = false;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    if (_resolved) return;
    final request = ++_request;
    MessageModel? resolved;
    try {
      resolved = await widget.lookupMessage(
        widget.chatUUID,
        widget.subID,
        widget.messageID,
      );
    } catch (_) {
      resolved = null;
    }
    if (!mounted || request != _request) return;
    setState(() {
      _resolved = true;
      _message = resolved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final message = _message;
    if (message == null) {
      if (_resolved) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: FloatingConsts.barInset * 2),
        child: Container(
          key: const ValueKey('reply-preview-placeholder'),
          height: FloatingConsts.barContentSize,
          decoration: BoxDecoration(
            color: messageReplyBackgroundColor(
              context,
              isSender: widget.isSender,
            ),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      );
    }
    return _replyWidget(
      context,
      replyMessage: message,
      chatUUID: widget.chatUUID,
      subID: widget.subID,
      messageID: widget.messageID,
      rangeStart: widget.rangeStart,
      rangeEnd: widget.rangeEnd,
      getUser: widget.getUser,
      isSender: widget.isSender,
      onReplyTap: widget.onReplyTap,
    );
  }
}

int _parseInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '0') ?? 0;
}
