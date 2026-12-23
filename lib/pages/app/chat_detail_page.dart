import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_permission_helpers.dart';
import 'package:novyse/core/chat/message_actions_service.dart';
import 'package:novyse/core/chat/message_share_service.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/router/chat_routes.dart';
import 'package:novyse/core/share/incoming_share_service.dart';
import 'package:novyse/core/shortcuts/chat_shortcuts.dart';
import 'package:novyse/core/stores/active_chat_store.dart';
import 'package:novyse/core/stores/chat_draft_store.dart';
import 'package:novyse/core/stores/chat_list_store.dart';
import 'package:novyse/core/stores/message_store.dart';
import 'package:novyse/core/stores/status_message_type.dart';
import 'package:novyse/core/stores/status_store.dart';
import 'package:novyse/core/stores/user_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/pages/app/adaptive.dart';
import 'package:novyse/pages/app/chat_call_page.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_bottom_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_app_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_search_app_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_selected_header.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_sub_header.dart';
import 'package:novyse/ui/components/chat/chat_drop_zone.dart';
import 'package:novyse/ui/components/chat/chat_list_item.dart';
import 'package:novyse/ui/components/chat/message_list.dart';
import 'package:novyse/ui/components/chat/sub/sub_list.dart';
import 'package:novyse/ui/components/huge_icon.dart';

class ChatDetailPage extends ConsumerStatefulWidget {
  const ChatDetailPage({
    super.key,
    required this.chatUUID,
    required this.subID,
  });

  final String chatUUID;
  final int subID;

  @override
  ConsumerState<ChatDetailPage> createState() => _ChatDetailPageState();
}

class _ChatDetailPageState extends ConsumerState<ChatDetailPage> {
  bool _searching = false;
  bool _isEmojiMenuOpen = false;
  bool _routeSyncPending = false;
  bool _callOpened = false;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _searchQuery = '';
  int _searchIndex = 0;
  double _subListWidth = kSubListDefaultWidth;
  final _bottomBarKey = GlobalKey();
  final _composerKey = GlobalKey<ChatBottomBarState>();
  final _headerBarKey = GlobalKey();
  // Stima iniziale bottombar a una riga (48 pill + 24 padding + safe + fade).
  // Aggiornata alla misura reale via SizeChangedLayoutNotifier (altezza variabile).
  double _bottomInset = 132;

  @override
  void initState() {
    super.initState();
    _routeSyncPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(activeChatProvider.notifier)
            .setSelectedChatUUID(widget.chatUUID, subOverride: widget.subID);
        _consumeIncomingShare();
      }
    });
  }

  /// Consume-once: the first opened chat absorbs the pending incoming share.
  void _consumeIncomingShare() {
    final pending = IncomingShareService.consumePending(ref);
    if (pending.isEmpty) return;
    final draft = ref.read(chatDraftProvider(widget.chatUUID).notifier);
    if (pending.text.trim().isNotEmpty) {
      draft.setText(pending.text.trim());
      try {
        final controller = ref.read(
          chatTextControllerProvider(widget.chatUUID),
        );
        if (controller.text != pending.text.trim()) {
          controller.text = pending.text.trim();
        }
      } catch (_) {}
    }
    if (pending.files.isNotEmpty) {
      draft.setFiles(IncomingShareService.toDraftFiles(pending.files));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chatUUID != widget.chatUUID) {
      _isEmojiMenuOpen = false;
      _composerKey.currentState?.hideAccessoryPanel();
      _closeSearch(resetText: true);
    }
    if (oldWidget.chatUUID != widget.chatUUID ||
        oldWidget.subID != widget.subID) {
      _callOpened = false;
      _routeSyncPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(activeChatProvider.notifier)
              .setSelectedChatUUID(widget.chatUUID, subOverride: widget.subID);
        }
      });
    }
  }

  int get _selectedSub =>
      ref.read(activeChatProvider.select((s) => s.selectedSub));

  void _openCall() {
    if (ref.read(activeChatProvider).contentView == 'vocal') return;
    _closeSearch(resetText: true);
    ref.read(activeChatProvider.notifier).setContentView('vocal');
  }

  void _closeCall() {
    if (ref.read(activeChatProvider).contentView != 'vocal') return;
    ref.read(activeChatProvider.notifier).setContentView('chat');
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch({bool resetText = true}) {
    if (!_searching) return;
    setState(() {
      _searching = false;
      _searchQuery = '';
      _searchIndex = 0;
      if (resetText) _searchController.clear();
    });
    _searchFocusNode.unfocus();
  }

  void _onSearchQueryChanged(String value) {
    setState(() {
      _searchQuery = value;
      _searchIndex = 0;
    });
    _jumpToSearchMatch();
  }

  List<MessageModel> _currentSearchMatches() {
    final selectedSub = _selectedSub;
    final messages = ref.read(
      chatMessagesProvider((chatUUID: widget.chatUUID, subID: selectedSub))
          .select((s) => s.messages),
    );
    final trimmedQuery = _searchQuery.trim().toLowerCase();
    if (trimmedQuery.isEmpty) return const [];
    return messages
        .where((m) => (m.content ?? '').toLowerCase().contains(trimmedQuery))
        .toList();
  }

  void _jumpToSearchMatch() {
    if (!_searching) return;
    final matches = _currentSearchMatches();
    if (matches.isEmpty) return;
    final index = _searchIndex.clamp(0, matches.length - 1);
    ref
        .read(activeChatProvider.notifier)
        .jumpToMessage(matches[index].id, subID: _selectedSub);
  }

  void _goToNextResult(int total) {
    if (total == 0) return;
    setState(() => _searchIndex = (_searchIndex - 1 + total) % total);
    _jumpToSearchMatch();
  }

  void _goToPreviousResult(int total) {
    if (total == 0) return;
    setState(() => _searchIndex = (_searchIndex + 1) % total);
    _jumpToSearchMatch();
  }

  Future<void> _closeEmojiMenu({bool animated = true}) async {
    await _composerKey.currentState?.hideAccessoryPanel(animated: animated);
    if (_isEmojiMenuOpen && mounted) {
      setState(() => _isEmojiMenuOpen = false);
    }
  }

  void _handleBack() {
    // Toolbar back always leaves the chat. Intercepting only to dismiss the
    // emoji sheet felt broken (button presses, nothing navigates). System
    // back still closes the panel first via PopScope.
    final hasSelection = ref
        .read(chatDraftProvider(widget.chatUUID))
        .selectedMessages
        .isNotEmpty;
    if (hasSelection) {
      ref
          .read(chatDraftProvider(widget.chatUUID).notifier)
          .clearSelectedMessages();
      return;
    }
    if (_searching) {
      _closeSearch();
      return;
    }
    if (ref.read(activeChatProvider).contentView == 'vocal') {
      _closeCall();
      return;
    }
    popOrChats(context);
  }

  @override
  Widget build(BuildContext context) {
    final chatUUID = widget.chatUUID;
    final chat = ref.watch(chatProvider(chatUUID));
    final l10n = AppLocalizations.of(context)!;
    final goRouter = GoRouter.of(context);
    final providerSub = ref.watch(
      activeChatProvider.select((s) => s.selectedSub),
    );
    var selectedSub = _routeSyncPending ? widget.subID : providerSub;

    if (chat == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.chatTitle),
          leading: IconButton(
            icon: const AppHugeIcon(icon: HugeIcons.strokeRoundedArrowLeft01),
            onPressed: () => popOrChats(context),
          ),
        ),
        body: Center(child: Text(l10n.chatNotFoundWithId(chatUUID))),
      );
    }

    selectedSub = resolveChatSub(subs: chat.subs, requestedSub: selectedSub);
    if (_routeSyncPending && providerSub == widget.subID) {
      _routeSyncPending = false;
    }
    if (selectedSub != widget.subID) {
      final targetSub = selectedSub;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final target = chatSubPath(chatUUID, targetSub);
        if (goRouter.state.uri.path != target) {
          goRouter.replace(target);
        }
      });
    }

    final colorScheme = Theme.of(context).colorScheme;
    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );
    final peerUuid = resolveDmPeerUuid(chat, localUserUUID);
    final peer = peerUuid == null ? null : ref.watch(userProvider(peerUuid));
    final users = <String, UserModel>{};
    if (peer != null) users[peer.uuid] = peer;
    final metadata = resolveChatMetadata(
      chat: chat,
      localUserUUID: localUserUUID,
      users: users,
      l10n: l10n,
    );

    String subtitleText;
    if (metadata.isSavedMessages) {
      subtitleText = '';
    } else if (chat.type == 'DM') {
      subtitleText = metadata.isOnline ? l10n.online : l10n.offline;
    } else {
      subtitleText = l10n.membersCount(chat.members.length);
    }

    final messages = ref.watch(
      chatMessagesProvider((chatUUID: chatUUID, subID: selectedSub))
          .select((s) => s.messages),
    );
    final trimmedQuery = _searchQuery.trim();
    final lowerQuery = trimmedQuery.toLowerCase();
    final searchMatches = lowerQuery.isEmpty
        ? const []
        : messages
              .where(
                (m) => (m.content ?? '').toLowerCase().contains(lowerQuery),
              )
              .toList();
    final searchTotal = searchMatches.length;
    final searchIndex = searchTotal == 0
        ? 0
        : _searchIndex.clamp(0, searchTotal - 1);
    final displayIndex = searchTotal == 0 ? 0 : searchTotal - 1 - searchIndex;

    final draftState = ref.watch(chatDraftProvider(chatUUID));
    final selectedMessages = draftState.selectedMessages;
    final hasSelection = selectedMessages.isNotEmpty;

    final forum = chat.type == 'FORUM';
    final wideLayout = isMasterDetailLayout(context);
    final subListCollapsed =
        !wideLayout || _subListWidth < kSubListExpandThreshold;
    final subListWidth = forum
        ? (wideLayout ? _subListWidth : kSubListCollapsedWidth)
        : 0.0;

    final sub = chat.subs
        .where((s) => s['id'] as int == selectedSub)
        .firstOrNull;
    final subType = sub?['type'] as String?;
    final showComposer =
        subType == 'MIXED' || subType == 'TEXT' || subType == 'ANNOUNCE';
    final canSendMessage = ChatPermissionHelpers.canUserSendMessage(
      chat,
      localUserUUID,
      subID: selectedSub,
    );

    // VOCAL -> only vocal UI. TEXT/ANNOUNCE -> only chat. MIXED -> toggle.
    final callOpen = ref.watch(
      activeChatProvider.select((s) => s.contentView == 'vocal'),
    );
    final showViewToggle = subType == null || subType == 'MIXED';
    final showSearch =
        subType == null ||
        subType == 'MIXED' ||
        subType == 'TEXT' ||
        subType == 'ANNOUNCE';
    final showVocal = subType == 'VOCAL' || (showViewToggle && callOpen);

    if (subType == 'VOCAL' && _searching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeSearch();
      });
    }
    if ((subType == 'TEXT' || subType == 'ANNOUNCE') && callOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeCall();
      });
    }

    final Widget floatingBar;

    if (hasSelection) {
      floatingBar = ChatSelectedHeader(
        selectedCount: selectedMessages.length,
        onClose: () {
          ref
              .read(chatDraftProvider(chatUUID).notifier)
              .clearSelectedMessages();
        },
        onReply: () {
          for (final m in selectedMessages) {
            ref.read(chatDraftProvider(chatUUID).notifier).addReply(m);
          }
          ref
              .read(chatDraftProvider(chatUUID).notifier)
              .clearSelectedMessages();
        },
        onShare: () {
          final toShare = List<MessageModel>.from(selectedMessages);
          ref.read(chatDraftProvider(chatUUID).notifier).clearSelectedMessages();
          MessageShareService.shareMessages(context, ref, toShare);
        },
        onDelete: () async {
          final actions = ref.read(messageActionsServiceProvider);
          var deleted = 0;
          for (final m in selectedMessages) {
            final ok = await actions.delete(
              chatUUID: chatUUID,
              subID: m.subID,
              messageID: m.id.toString(),
            );
            if (ok) deleted++;
          }
          if (deleted == 0 && selectedMessages.isNotEmpty) {
            ref
                .read(statusProvider.notifier)
                .showStatus(
                  StatusItem(
                    id: 'bulk_delete_failed',
                    source: StatusSource.general,
                    type: StatusMessageType.danger,
                    titleBuilder: (l10n) => l10n.statusError,
                    contentBuilders: [(l10n) => l10n.messageActionFailed],
                    closable: true,
                    timeout: const Duration(seconds: 4),
                  ),
                );
          }
          ref
              .read(chatDraftProvider(chatUUID).notifier)
              .clearSelectedMessages();
        },
        bottom: ChatSubHeader(chatUUID: chatUUID, showAuxBars: false),
      );
    } else if (_searching) {
      floatingBar = ChatDetailSearchAppBar(
        controller: _searchController,
        focusNode: _searchFocusNode,
        onQueryChanged: _onSearchQueryChanged,
        onClose: () => _closeSearch(),
        totalResults: searchTotal,
        currentIndex: displayIndex,
        onNext: () => _goToNextResult(searchTotal),
        onPrevious: () => _goToPreviousResult(searchTotal),
        bottom: ChatSubHeader(chatUUID: chatUUID, showAuxBars: false),
      );
    } else {
      floatingBar = ChatDetailAppBar(
        title: metadata.name,
        subtitle: subtitleText,
        subtitleHighlighted: chat.type == 'DM' && metadata.isOnline,
        avatarUuid: metadata.profilePictureUUID,
        seedKey: metadata.avatarSeed,
        isOnline: metadata.isOnline,
        isSavedMessages: metadata.isSavedMessages,
        chatType: chat.type,
        showVocal: showVocal,
        showSearch: showSearch,
        showViewToggle: showViewToggle,
        onBack: _handleBack,
        onOpenSearch: _openSearch,
        onToggleView: callOpen ? _closeCall : _openCall,
        onOpenOverview: () =>
            context.push(chatOverviewPath(chatUUID, selectedSub)),
        bottom: ChatSubHeader(chatUUID: chatUUID),
      );
    }

    // Lista full-bleed + bottombar flottante in overlay: i messaggi
    // scorrono sotto la bottombar (ProgressiveOpacityBackground bottomToTop).
    // bottomInset dinamico = altezza reale bottombar (testo fino a 4 righe,
    // reply/edit/files/mention + keyboard/emoji panel) + 12 di respiro.
    //
    // Mobile: Scaffold does not resize for the IME. keyboard_controller
    // reports native keyboard height; the emoji sheet uses that exact value.
    final isMobile = currentPlatform == AppPlatform.mobile;
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    final effectiveBottomInset = showComposer
        ? _bottomInset
        : bottomPadding + 12;
    final messagePane = Stack(
      children: [
        Positioned.fill(
          child: ChatDropZone(
            chatUUID: chatUUID,
            child: MessageList(
              chatUUID: chatUUID,
              subID: selectedSub,
              searchQuery: _searching ? trimmedQuery : '',
              bottomInset: effectiveBottomInset,
            ),
          ),
        ),
        if (showComposer)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                // The notification fires during layout, when boxes may
                // still be dirty: never read .size synchronously here.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  final size = _bottomBarKey.currentContext?.size;
                  if (size != null) {
                    final next = size.height + 12;
                    if ((next - _bottomInset).abs() > 1) {
                      setState(() => _bottomInset = next);
                    }
                  }
                });
                return true;
              },
              child: SizeChangedLayoutNotifier(
                child: Container(
                  key: _bottomBarKey,
                  child: ChatBottomBar(
                    key: _composerKey,
                    chatUUID: chatUUID,
                    subID: selectedSub,
                    readOnly: !canSendMessage,
                    onEmojiOpenChanged: (open) {
                      if (_isEmojiMenuOpen == open) return;
                      setState(() => _isEmojiMenuOpen = open);
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    // The call view, once opened, is kept in the tree until the sub changes:
    // going back to the chat hides it instead of disposing its tiles.
    if (callOpen) _callOpened = true;
    final mountCall = subType == 'VOCAL' || (showViewToggle && _callOpened);

    final contentPane = mountCall
        ? Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: !showVocal,
                child: ChatCallPage(chatUUID: chatUUID, subID: selectedSub),
              ),
              if (!showVocal) messagePane,
            ],
          )
        : messagePane;

    final chatBody = forum
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SubList(
                chat: chat,
                selectedSub: selectedSub,
                isCollapsed: subListCollapsed,
                width: subListWidth,
                topPadding: 78,
              ),
              if (wideLayout)
                SubListResizeHandle(
                  onDragUpdate: (dx) {
                    setState(() {
                      _subListWidth = (_subListWidth + dx).clamp(
                        kSubListMinWidth,
                        kSubListMaxWidth,
                      );
                    });
                  },
                ),
              Expanded(child: contentPane),
            ],
          )
        : contentPane;

    return PopScope(
      canPop:
          !callOpen &&
          !_searching &&
          !hasSelection &&
          !_isEmojiMenuOpen &&
          // Con una sola route nello stack (apertura via go/deep link) il
          // pop svuoterebbe lo shell: veto e torna alla lista a mano.
          Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isEmojiMenuOpen) {
          unawaited(_closeEmojiMenu());
          return;
        }
        if (hasSelection) {
          ref
              .read(chatDraftProvider(chatUUID).notifier)
              .clearSelectedMessages();
          return;
        }
        if (_searching) {
          _closeSearch();
          return;
        }
        if (ref.read(activeChatProvider).contentView == 'vocal') {
          _closeCall();
          return;
        }
        // Veto per stack a route singola (non per overlay): niente uscita
        // dall'app, torna alla lista chat.
        if (callOpen) return;
        if (!mounted) return;
        context.go('/chats');
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (_searching && _searchFocusNode.hasFocus) {
            return KeyEventResult.ignored;
          }
          return ChatKeyboardHandler.handleKeyEvent(
            event: event,
            ref: ref,
            context: context,
            chatUUID: chatUUID,
            subID: selectedSub,
            textController: ref.read(chatTextControllerProvider(chatUUID)),
            onSendMessage: () {},
          );
        },
        child: Scaffold(
          // Mobile: keyboard_controller + reserved slot own the IME inset.
          resizeToAvoidBottomInset: !isMobile,
          body: Stack(
            children: [
              chatBody,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: colorScheme.brightness == Brightness.dark
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark,
                  child: NotificationListener<SizeChangedLayoutNotification>(
                    onNotification: (_) {
                      // Same as the bottom bar: read .size post-frame,
                      // never synchronously during layout.
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        final height =
                            _headerBarKey.currentContext?.size?.height;
                        if (height != null) {
                          final current = ref.read(
                            activeChatProvider.select((s) => s.headerHeight),
                          );
                          if ((height - current).abs() > 1) {
                            ref
                                .read(activeChatProvider.notifier)
                                .setHeaderHeight(height);
                          }
                        }
                      });
                      return true;
                    },
                    child: SizeChangedLayoutNotifier(
                      child: Container(
                        key: _headerBarKey,
                        child: floatingBar,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
