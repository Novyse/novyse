import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/chat/message_action_methods.dart';
import 'package:novyse/core/chat/message_quick_action.dart';
import 'package:novyse/core/settings/settings_controller.dart';
import 'package:novyse/core/stores/chat/chat_list_store.dart';
import 'package:novyse/core/stores/message/message_store.dart';
import 'package:novyse/core/stores/user/user_store.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Hover actions for one message (desktop/web only, see MessageBase).
class MessageQuickActionsOverlay extends StatelessWidget {
  const MessageQuickActionsOverlay({
    super.key,
    required this.enabled,
    required this.isSender,
    required this.message,
    required this.child,
  });

  final bool enabled;
  final bool isSender;
  final MessageModel message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _HoverActionsOverlay(
      enabled: enabled,
      alignLeft: isSender,
      actions: _QuickActionButtons(message: message),
      child: child,
    );
  }
}

/// Desktop hover toolbar shown slightly above its [child].
///
/// The overlay is created with an [OverlayPortal] and a [LayerLink] only when
/// built; keep it off mobile hot paths where there is no hover.
class _HoverActionsOverlay extends StatefulWidget {
  const _HoverActionsOverlay({
    required this.enabled,
    required this.alignLeft,
    required this.actions,
    required this.child,
  });

  final bool enabled;

  /// When true the toolbar is anchored to the top-left corner of [child]
  /// (outgoing rows); otherwise to the top-right corner (incoming rows).
  final bool alignLeft;

  final Widget actions;
  final Widget child;

  @override
  State<_HoverActionsOverlay> createState() => _HoverActionsOverlayState();
}

class _HoverActionsOverlayState extends State<_HoverActionsOverlay>
    with SingleTickerProviderStateMixin {
  static const double _overlap = 0.175;
  static const double _lift = 0.775;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );

  var _overChild = false;
  var _overActions = false;
  var _shown = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_onStatus);
  }

  @override
  void didUpdateWidget(_HoverActionsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) _applyShown();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  void _setHover({bool? child, bool? actions}) {
    final overChild = child ?? _overChild;
    final overActions = actions ?? _overActions;
    if (overChild == _overChild && overActions == _overActions) return;
    _overChild = overChild;
    _overActions = overActions;
    _applyShown();
  }

  void _applyShown() {
    final show = widget.enabled && (_overChild || _overActions);
    if (show == _shown) return;
    if (show) {
      if (!_portal.isShowing) _portal.show();
      setState(() => _shown = true);
      _controller.forward();
    } else {
      setState(() => _shown = false);
      _controller.reverse();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || _shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _shown) return;
      _portal.hide();
    });
  }

  @override
  Widget build(BuildContext context) {
    final anchor = widget.alignLeft ? Alignment.topLeft : Alignment.topRight;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) {
        return Stack(
          children: [
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: anchor,
              followerAnchor: anchor,
              child: FractionalTranslation(
                translation: Offset(
                  widget.alignLeft ? -_overlap : _overlap,
                  -_lift,
                ),
                child: IgnorePointer(
                  ignoring: !_shown,
                  child: FadeTransition(
                    opacity: _opacity,
                    child: MouseRegion(
                      onEnter: (_) => _setHover(actions: true),
                      onExit: (_) => _setHover(actions: false),
                      child: widget.actions,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: MouseRegion(
        onEnter: (_) => _setHover(child: true),
        onExit: (_) => _setHover(child: false),
        child: CompositedTransformTarget(link: _link, child: widget.child),
      ),
    );
  }
}

class _QuickActionButtons extends ConsumerWidget {
  const _QuickActionButtons({required this.message});

  final MessageModel message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = MessageQuickAction.resolve(
      ref.watch(settingValueProvider(MessageQuickAction.settingKey1)),
      ref.watch(settingValueProvider(MessageQuickAction.settingKey2)),
    );
    final localUserUUID = ref.watch(
      userStoreProvider.select((s) => s.localUserUUID),
    );
    final chat = ref.watch(chatProvider(message.chatUUID));
    final visible = [
      for (final action in actions)
        if (MessageQuickAction.isAllowed(
          action: action,
          message: message,
          chat: chat,
          localUserUUID: localUserUUID,
        ))
          action,
    ];
    if (visible.isEmpty) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        for (final action in visible)
          _QuickActionButton(
            icon: MessageQuickAction.iconFor(action),
            color: action == MessageQuickAction.delete
                ? colorScheme.error
                : colorScheme.onSurface,
            onTap: () {
              final methods = MessageActionMethods(
                ref: ref,
                context: context,
                chatUUID: message.chatUUID,
                subID: message.subID,
              );
              switch (action) {
                case MessageQuickAction.reply:
                  methods.reply(message);
                case MessageQuickAction.edit:
                  methods.edit(message);
                case MessageQuickAction.delete:
                  unawaited(methods.delete(context, message));
              }
            },
          ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final List<List<dynamic>> icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      elevation: 2,
      shadowColor: Colors.black54,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: AppHugeIcon(icon: icon, size: 14, color: color),
        ),
      ),
    );
  }
}
