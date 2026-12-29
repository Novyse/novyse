import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/avatar/avatar.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';

/// Floating mention bar that displays a list of group/channel members
/// when typing '@query' in the chat input.
///
/// Encapsulates mention query detection, chat type validation (non-DM only),
/// member filtering, and mention selection handling.
class MentionBar extends ConsumerStatefulWidget {
  const MentionBar({
    super.key,
    required this.chatUUID,
    this.focusNode,
    this.members,
    this.onSelectMember,
  });

  final String chatUUID;
  final FocusNode? focusNode;

  /// Optional manual member override (e.g. for standalone widget testing).
  final List<UserModel>? members;

  /// Optional manual select callback override.
  final ValueChanged<UserModel>? onSelectMember;

  @override
  ConsumerState<MentionBar> createState() => _MentionBarState();
}

class _MentionBarState extends ConsumerState<MentionBar> {
  TextEditingController? _controller;

  @override
  void initState() {
    super.initState();
    _attachController();
  }

  @override
  void didUpdateWidget(covariant MentionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatUUID != widget.chatUUID) {
      _detachController();
      _attachController();
    }
  }

  void _attachController() {
    if (widget.members != null) return;
    _controller = ref.read(chatTextControllerProvider(widget.chatUUID));
    _controller?.addListener(_onTextChanged);
  }

  void _detachController() {
    _controller?.removeListener(_onTextChanged);
    _controller = null;
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _detachController();
    super.dispose();
  }

  void _handleSelectMember(UserModel member, TextEditingController controller) {
    if (widget.onSelectMember != null) {
      widget.onSelectMember!(member);
      return;
    }

    final text = controller.text;
    final cursor = controller.selection.baseOffset;
    final textBeforeCursor = (cursor >= 0 && cursor <= text.length)
        ? text.substring(0, cursor)
        : text;
    final textAfterCursor = (cursor >= 0 && cursor <= text.length)
        ? text.substring(cursor)
        : '';

    final lastAtIndex = textBeforeCursor.lastIndexOf('@');
    if (lastAtIndex != -1) {
      final newPrefix =
          '${textBeforeCursor.substring(0, lastAtIndex)}@${member.handle} ';
      final newText = '$newPrefix$textAfterCursor';
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newPrefix.length),
      );
      ref.read(chatDraftProvider(widget.chatUUID).notifier).setText(newText);
    }
    widget.focusNode?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    List<UserModel> displayMembers;
    TextEditingController? activeController;

    if (widget.members != null) {
      displayMembers = widget.members!;
      if (displayMembers.isEmpty) return const SizedBox.shrink();
    } else {
      // 1. Only show for non-DM chats
      final chat = ref.watch(chatProvider(widget.chatUUID));
      if (chat == null || chat.type == 'DM') {
        return const SizedBox.shrink();
      }

      // 2. Read text and cursor from controller
      final controller = ref.watch(chatTextControllerProvider(widget.chatUUID));
      activeController = controller;
      final text = controller.text;
      final cursor = controller.selection.baseOffset;
      final textBeforeCursor = (cursor >= 0 && cursor <= text.length)
          ? text.substring(0, cursor)
          : text;

      // 3. Match @handle query
      final mentionMatch = RegExp(r'(?:^|\s)@([a-zA-Z0-9_.-]*)$')
          .firstMatch(textBeforeCursor);
      if (mentionMatch == null) {
        return const SizedBox.shrink();
      }

      final query = (mentionMatch.group(1) ?? '').toLowerCase();
      final users = ref.watch(userStoreProvider.select((s) => s.users));
      final localUserUUID = ref.watch(
        userStoreProvider.select((s) => s.localUserUUID),
      );

      // 4. Filter members of chat (excluding local user)
      displayMembers = chat.members
          .map((m) {
            final uid = (m['userUUID'] ?? m['uuid'])?.toString() ?? '';
            final user = users[uid];
            if (user != null) return user;
            return UserModel(
              uuid: uid,
              name: m['name']?.toString() ?? '',
              surname: m['surname']?.toString(),
              handle: m['handle']?.toString(),
              profilePictureUUID: m['profilePictureUUID']?.toString(),
            );
          })
          .where(
            (u) =>
                u.uuid.isNotEmpty &&
                u.uuid != localUserUUID &&
                u.handle != null &&
                u.handle!.isNotEmpty &&
                (u.handle!.toLowerCase().contains(query) ||
                    u.displayName.toLowerCase().contains(query)),
          )
          .toList();

      if (displayMembers.isEmpty) {
        return const SizedBox.shrink();
      }
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    const avatarSize = 32.0;
    // Match the 48px bar rhythm used by every other floating row.
    const rowExtent = FloatingConsts.barOuterSize;
    const rowVerticalPadding = (rowExtent - avatarSize) / 2;
    final listHeight = math.min(
      220.0,
      displayMembers.length * rowExtent +
          (displayMembers.length - 1) * FloatingConsts.barInset,
    );
    final rowRadius = BorderRadius.circular(FloatingConsts.centralRadius);

    return Padding(
      padding: const EdgeInsets.only(bottom: FloatingConsts.bottomGap),
      child: FloatingPill(
        radius: FloatingConsts.subHeaderRadius,
        padding: FloatingConsts.subHeaderOuterPadding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SizedBox(
            height: listHeight,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: displayMembers.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(height: FloatingConsts.barInset),
              itemBuilder: (context, index) {
                final member = displayMembers[index];
                return Material(
                  type: MaterialType.transparency,
                  borderRadius: rowRadius,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: rowRadius,
                    hoverColor:
                        colorScheme.onSurface.withValues(alpha: 0.08),
                    splashColor:
                        colorScheme.onSurface.withValues(alpha: 0.12),
                    highlightColor:
                        colorScheme.onSurface.withValues(alpha: 0.08),
                    focusColor:
                        colorScheme.onSurface.withValues(alpha: 0.08),
                    onTap: () {
                      if (widget.onSelectMember != null) {
                        widget.onSelectMember!(member);
                      } else if (activeController != null) {
                        _handleSelectMember(member, activeController);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: FloatingConsts.leadingGap,
                        vertical: rowVerticalPadding,
                      ),
                      child: Row(
                        children: [
                          Avatar(
                            uuid: member.profilePictureUUID,
                            name: member.displayName,
                            seedKey: member.uuid,
                            size: avatarSize,
                          ),
                          const SizedBox(
                            width: FloatingConsts.subHeaderActionsGap,
                          ),
                          Expanded(
                            child: Text(
                              member.displayName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(
                            width: FloatingConsts.subHeaderActionsGap,
                          ),
                          Text(
                            '@${member.handle}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
