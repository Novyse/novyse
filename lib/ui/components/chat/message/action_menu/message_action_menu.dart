import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_action_methods.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/chat/message/action_menu/message_action_items.dart';
import 'package:novyse/ui/components/chat/message/action_menu/reaction_menu.dart';
import 'package:novyse/ui/components/context_menu/app_context_menu.dart';
import 'package:novyse/ui/components/context_menu/app_context_menu_item.dart';
import 'package:novyse/ui/components/context_menu/app_context_menu_stat.dart';

class MessageActionMenu extends ConsumerStatefulWidget {
  const MessageActionMenu({
    super.key,
    required this.position,
    required this.message,
    this.selectedText,
    this.hostContext,
  });

  final Offset position;
  final MessageModel message;
  final String? selectedText;

  final BuildContext? hostContext;

  static const double menuWidth = 175.0;
  static const double edgePadding = AppMenuTokens.edgePadding;
  static const double itemHeight = AppMenuTokens.itemHeight;

  static Future<void> show({
    required BuildContext context,
    required Offset position,
    required MessageModel message,
    String? selectedText,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'DismissContextOverlay',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return FadeTransition(
          opacity: animation,
          child: MessageActionMenu(
            position: position,
            message: message,
            selectedText: selectedText,
            hostContext: context,
          ),
        );
      },
    );
  }

  @override
  ConsumerState<MessageActionMenu> createState() => _MessageActionMenuState();
}

class _MessageActionMenuState extends ConsumerState<MessageActionMenu> {
  bool _isReactionExpanded = false;

  void _runAction(MessageMenuAction action) {
    final message = widget.message;
    final hostContext = widget.hostContext ?? context;
    final methods = MessageActionMethods(
      ref: ref,
      context: hostContext,
      chatUUID: message.chatUUID,
      subID: message.subID,
    );
    switch (action) {
      case MessageMenuAction.reply:
        Navigator.of(context).pop();
        methods.reply(message);
      case MessageMenuAction.quoteAndReply:
        final text = widget.selectedText;
        if (text == null) break;
        Navigator.of(context).pop();
        methods.quoteAndReply(message, text);
      case MessageMenuAction.pin:
        Navigator.of(context).pop();
        methods.pin(message);
      case MessageMenuAction.favorite:
        Navigator.of(context).pop();
        methods.favorite(message);
      case MessageMenuAction.copy:
        Navigator.of(context).pop();
        methods.copy(message);
      case MessageMenuAction.copySelected:
        final text = widget.selectedText;
        if (text == null) break;
        Navigator.of(context).pop();
        methods.copySelected(text);
      case MessageMenuAction.download:
        Navigator.of(context).pop();
        methods.download(message);
      case MessageMenuAction.edit:
        Navigator.of(context).pop();
        methods.edit(message);
      case MessageMenuAction.forward:
        break;
      case MessageMenuAction.share:
        Navigator.of(context).pop();
        methods.share(context, message);
      case MessageMenuAction.select:
        Navigator.of(context).pop();
        methods.select(message);
      case MessageMenuAction.delete:
        Navigator.of(context).pop();
        unawaited(methods.delete(hostContext, message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final position = widget.position;
    final l10n = AppLocalizations.of(context)!;
    final screenSize = MediaQuery.sizeOf(context);

    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );
    final chat = ref.watch(chatProvider(message.chatUUID));

    final items =
        buildMessageMenuEntries(
          l10n: l10n,
          message: message,
          chat: chat,
          localUserUUID: localUserUUID,
          selectedText: widget.selectedText,
        ).map((entry) {
          return MessageActionMenuItem(
            label: entry.label,
            icon: entry.icon,
            isDanger: entry.isDanger,
            enabled: entry.enabled,
            onTap: entry.enabled ? () => _runAction(entry.action) : null,
          );
        }).toList();

    // Stats calculations
    final distinctReaders = <String>{};
    for (final r in message.reads) {
      final uuid =
          ((r is Map ? (r['userUUID'] as String?) : r.toString()) ?? '').trim();
      if (uuid.isEmpty || uuid == message.userUUID) continue;
      distinctReaders.add(uuid);
    }
    final readCount = distinctReaders.length;
    final hasRead = readCount > 0;

    final reactions = message.reactions;
    final totalReactions = reactions.fold<int>(
      0,
      (acc, r) => acc + ((r['userUUIDs'] as List?)?.length ?? 0),
    );
    final hasReactions = totalReactions > 0;
    final isMine = message.userUUID == localUserUUID;
    final showStats =
        !message.isPending && ((isMine && hasRead) || hasReactions);

    const menuWidth = MessageActionMenu.menuWidth;
    const edgePadding = MessageActionMenu.edgePadding;
    const itemHeight = MessageActionMenu.itemHeight;

    const reactionHeaderHeight = 44.0;
    const reactionHeaderMargin = AppMenuTokens.padding;
    final actionsCardHeight = items.isNotEmpty
        ? items.length * itemHeight + AppMenuTokens.padding * 2
        : 0.0;
    final statsHeight = showStats ? 8.0 + AppMenuTokens.itemHeight : 0.0;

    final expandedReactionHeight = math.max(
      306.0,
      actionsCardHeight +
          reactionHeaderHeight +
          reactionHeaderMargin +
          statsHeight,
    );
    final maxAllowedHeight = screenSize.height - edgePadding * 2;
    final targetExpandedHeight = math.min(
      expandedReactionHeight,
      maxAllowedHeight,
    );

    final collapsedTotalHeight =
        (message.isPending
            ? 0.0
            : (reactionHeaderHeight + reactionHeaderMargin)) +
        actionsCardHeight +
        statsHeight;

    final neededHeight = math.max(
      _isReactionExpanded ? targetExpandedHeight : 0.0,
      collapsedTotalHeight,
    );

    final resolved = resolveAppMenuPosition(
      anchor: position,
      overlaySize: screenSize,
      width: menuWidth,
      estimatedHeight: neededHeight,
      edgePadding: edgePadding,
    );

    return Stack(
      children: [
        // Barrier dismiss listener
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            onSecondaryTap: () => Navigator.of(context).pop(),
            child: const SizedBox.expand(),
          ),
        ),

        // Positioned Menu Card
        AnimatedPositioned(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          left: resolved.dx,
          top: resolved.dy,
          child: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: menuWidth,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Base column: Spacer for reaction header + actions + stats
                  Container(
                    constraints: BoxConstraints(
                      minHeight: _isReactionExpanded
                          ? targetExpandedHeight
                          : 0.0,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!message.isPending)
                          const SizedBox(
                            height: reactionHeaderHeight + reactionHeaderMargin,
                          ),
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: _isReactionExpanded ? 0.0 : 1.0,
                          child: IgnorePointer(
                            ignoring: _isReactionExpanded,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (items.isNotEmpty) ...[
                                  AppMenuShell(
                                    width: menuWidth,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: items
                                          .map(
                                            (item) => AppMenuItem(
                                              label: item.label,
                                              icon: item.icon,
                                              onTap: item.onTap,
                                              isDanger: item.isDanger,
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ),
                                ],
                                if (showStats) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      if (!message.isPending && hasRead)
                                        Expanded(
                                          child: AppMenuStat(
                                            icon: HugeIcons.strokeRoundedView,
                                            text: '$readCount',
                                          ),
                                        ),
                                      if (!message.isPending &&
                                          hasRead &&
                                          hasReactions)
                                        const SizedBox(width: 8),
                                      if (hasReactions)
                                        Expanded(
                                          child: AppMenuStat(
                                            icon: HugeIcons.strokeRoundedSmile,
                                            text: '$totalReactions',
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Floating ReactionMenu Header (quick mode: sits in the
                  // spacer; full mode: expands over the menu)
                  if (!message.isPending)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ReactionMenu(
                        width: menuWidth,
                        expandedHeight: targetExpandedHeight,
                        onSelectEmoji: (emoji) {
                          Navigator.of(context).pop();
                          MessageActionMethods(
                            ref: ref,
                            context: widget.hostContext ?? context,
                            chatUUID: message.chatUUID,
                            subID: message.subID,
                          ).toggleReaction(message, emoji);
                        },
                        onExpandChanged: (expanded) {
                          setState(() {
                            _isReactionExpanded = expanded;
                          });
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
