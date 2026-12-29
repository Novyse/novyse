import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/chat_permission_helpers.dart';
import 'package:novyse/core/chat/message_loading.dart';
import 'package:novyse/core/l10n/l10n.dart';
import 'package:novyse/core/router/chat_routes.dart';
import 'package:novyse/core/share/incoming_share_service.dart';
import 'package:novyse/core/shortcuts/chat_shortcuts.dart';
import 'package:novyse/core/storage/database/database.dart';
import 'package:novyse/core/stores/chat/active_chat_store.dart';
import 'package:novyse/core/stores/chat/chat_draft_store.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/core/utils/platform.dart';
import 'package:novyse/pages/app/adaptive.dart';
import 'package:novyse/pages/app/chat_call_page.dart';
import 'package:novyse/ui/components/chat/bottom_bar/chat_bottom_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_composer_panel.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_detail_floating_bar.dart';
import 'package:novyse/ui/components/chat/chat_detail/chat_header_panel.dart';
import 'package:novyse/ui/components/chat/chat_drop_zone.dart';
import 'package:novyse/ui/components/chat/chat_list_item.dart';
import 'package:novyse/ui/components/chat/message_list.dart';
import 'package:novyse/ui/components/chat/sub/sub_list.dart';
import 'package:novyse/ui/components/floating/floating_style.dart';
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
  Timer? _searchDebounce;
  int _searchToken = 0;
  String _searchQuery = '';
  List<String> _searchResultIds = const [];
  int _searchIndex = 0;
  bool _searchError = false;
  double _subListWidth = kSubListDefaultWidth;
  final _composerKey = GlobalKey<ChatBottomBarState>();
  static const double _initialBottomInset = 132;
  double _bottomInset = _initialBottomInset;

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
    _searchDebounce?.cancel();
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
      if (_searching) {
        _searchDebounce?.cancel();
        _searchResultIds = const [];
        _searchIndex = 0;
        _searchError = false;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref
            .read(activeChatProvider.notifier)
            .setSelectedChatUUID(widget.chatUUID, subOverride: widget.subID);
        if (_searching && _searchQuery.trim().isNotEmpty) {
          _startSearch(immediate: true);
        }
      });
    }
  }

  int get _selectedSub => ref.read(activeChatProvider).selectedSub;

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
    _searchDebounce?.cancel();
    _searchToken++;
    if (!_searching) return;
    setState(() {
      _searching = false;
      _searchQuery = '';
      _searchResultIds = const [];
      _searchIndex = 0;
      _searchError = false;
      if (resetText) _searchController.clear();
    });
    _searchFocusNode.unfocus();
  }

  void _onSearchQueryChanged(String value) {
    setState(() {
      _searchQuery = value;
      _searchResultIds = const [];
      _searchIndex = 0;
      _searchError = false;
    });
    _startSearch();
  }

  void _startSearch({bool immediate = false}) {
    _searchDebounce?.cancel();
    final query = _searchQuery.trim();
    final token = ++_searchToken;
    if (query.isEmpty) return;
    if (immediate) {
      unawaited(_loadSearchResults(token, query));
      return;
    }
    final debounce = ref.read(messageLoadingConfigProvider).searchDebounce;
    _searchDebounce = Timer(debounce, () {
      unawaited(_loadSearchResults(token, query));
    });
  }

  Future<void> _loadSearchResults(int token, String query) async {
    if (!mounted || token != _searchToken || !_searching) return;
    final selectedSub = _selectedSub;
    List<String> ids = const [];
    var failed = false;
    try {
      ids = await ref
          .read(databaseProvider)
          .message
          .searchIds(query, chatUUID: widget.chatUUID, subID: selectedSub);
    } catch (_) {
      failed = true;
    }
    if (!mounted || token != _searchToken || !_searching) return;
    if (_searchQuery.trim() != query || _selectedSub != selectedSub) return;
    setState(() {
      _searchResultIds = ids;
      _searchIndex = 0;
      _searchError = failed;
    });
    if (ids.isNotEmpty) _jumpToSearchMatch();
  }

  void _jumpToSearchMatch() {
    if (!_searching) return;
    final results = _searchResultIds;
    if (results.isEmpty) return;
    final index = _searchIndex.clamp(0, results.length - 1);
    ref
        .read(activeChatProvider.notifier)
        .jumpToMessage(results[index], subID: _selectedSub);
  }

  void _goToNextResult(int total) {
    if (total == 0) return;
    setState(() => _searchIndex = (_searchIndex + 1) % total);
    _jumpToSearchMatch();
  }

  void _goToPreviousResult(int total) {
    if (total == 0) return;
    setState(() => _searchIndex = (_searchIndex - 1 + total) % total);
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

    final trimmedQuery = _searching ? _searchQuery.trim() : '';
    final lowerQuery = trimmedQuery.toLowerCase();
    final searchTotal = lowerQuery.isEmpty ? 0 : _searchResultIds.length;
    final searchIndex = searchTotal == 0
        ? 0
        : _searchIndex.clamp(0, searchTotal - 1);
    final currentSearchId = searchTotal == 0
        ? null
        : _searchResultIds[searchIndex];

    final selectedMessages = ref.watch(
      chatDraftProvider(chatUUID).select((d) => d.selectedMessages),
    );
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

    final floatingBar = ChatDetailFloatingBar(
      chatUUID: chatUUID,
      chat: chat,
      metadata: metadata,
      subtitleText: subtitleText,
      selectedMessages: selectedMessages,
      searching: _searching,
      showVocal: showVocal,
      showSearch: showSearch,
      showViewToggle: showViewToggle,
      searchController: _searchController,
      searchFocusNode: _searchFocusNode,
      searchTotal: searchTotal,
      searchIndex: searchIndex,
      searchError: _searchError ? l10n.statusError : null,
      onSearchQueryChanged: _onSearchQueryChanged,
      onCloseSearch: () => _closeSearch(),
      onNextResult: () => _goToNextResult(searchTotal),
      onPreviousResult: () => _goToPreviousResult(searchTotal),
      onBack: _handleBack,
      onOpenSearch: _openSearch,
      onToggleView: callOpen ? _closeCall : _openCall,
      onOpenOverview: () =>
          context.push(chatOverviewPath(chatUUID, selectedSub)),
    );

    // Mobile: Scaffold does not resize for the IME; keyboard_controller
    // reports native keyboard height.
    final isMobile = currentPlatform == AppPlatform.mobile;
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    final effectiveBottomInset = showComposer
        ? _bottomInset
        : bottomPadding + FloatingConsts.pillSpacing;
    final messagePane = Stack(
      children: [
        Positioned.fill(
          child: ChatDropZone(
            chatUUID: chatUUID,
            child: MessageList(
              chatUUID: chatUUID,
              subID: selectedSub,
              searchQuery: _searching ? trimmedQuery : '',
              highlightedMessageId: _searching ? currentSearchId : null,
              bottomInset: effectiveBottomInset,
            ),
          ),
        ),
        if (showComposer)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ChatComposerPanel(
              chatUUID: chatUUID,
              subID: selectedSub,
              readOnly: !canSendMessage,
              composerKey: _composerKey,
              onEmojiOpenChanged: (open) {
                if (_isEmojiMenuOpen == open) return;
                setState(() => _isEmojiMenuOpen = open);
              },
              onHeightChanged: (height) {
                final next = height + FloatingConsts.pillSpacing;
                if ((next - _bottomInset).abs() > 1) {
                  setState(() => _bottomInset = next);
                }
              },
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
                child: ChatHeaderPanel(
                  onHeightChanged: (height) {
                    final current = ref.read(
                      activeChatProvider.select((s) => s.headerHeight),
                    );
                    if ((height - current).abs() > 1) {
                      ref
                          .read(activeChatProvider.notifier)
                          .setHeaderHeight(height);
                    }
                  },
                  child: floatingBar,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
