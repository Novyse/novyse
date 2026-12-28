import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/huge_icon.dart';

/// Swipe gesture on a chat message row that triggers a reply.
///
/// Swiping past the threshold triggers [onReply] with haptic feedback, then
/// springs back. The offset lives in a [ValueNotifier], so only the transform
/// and the indicator rebuild during a drag, never the child.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onReply;
  final bool enabled;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const double _maxDragOffset = 76.0;
  static const double _triggerThreshold = 42.0;

  late final AnimationController _controller;
  final ValueNotifier<double> _dragOffset = ValueNotifier<double>(0.0);
  Animation<double>? _animation;

  bool _hasTriggered = false;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addListener(() {
          final animation = _animation;
          if (animation != null) {
            _dragOffset.value = animation.value;
            if (_dragOffset.value == 0.0) {
              _hasTriggered = false;
            }
          }
        });
  }

  @override
  void dispose() {
    _controller.dispose();
    _dragOffset.dispose();
    super.dispose();
  }

  void _handleDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    _controller.stop();
    _dragOffset.value = 0.0;
    _hasTriggered = false;
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final delta = details.primaryDelta ?? 0.0;
    final newOffset = _dragOffset.value + delta;

    final sign = newOffset == 0 ? 0.0 : (newOffset > 0 ? 1.0 : -1.0);
    final rawMagnitude = newOffset.abs();
    final clampedMagnitude = rawMagnitude <= _maxDragOffset
        ? rawMagnitude
        : _maxDragOffset + (rawMagnitude - _maxDragOffset) * 0.2;
    final clampedOffset = sign * clampedMagnitude;

    if (clampedOffset.abs() >= _triggerThreshold) {
      if (!_hasTriggered) {
        _hasTriggered = true;
        HapticFeedback.lightImpact();
      }
    } else {
      _hasTriggered = false;
    }

    _dragOffset.value = clampedOffset;
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    if (_hasTriggered) {
      widget.onReply();
    }
    _animateBack();
  }

  void _handleDragCancel() {
    if (!widget.enabled) return;
    _animateBack();
  }

  void _animateBack() {
    final begin = _dragOffset.value;
    if (begin == 0.0) {
      _hasTriggered = false;
      return;
    }
    _animation = Tween<double>(
      begin: begin,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        HorizontalDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
              HorizontalDragGestureRecognizer
            >(
              () => HorizontalDragGestureRecognizer(
                supportedDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.trackpad,
                },
              ),
              (instance) {
                instance
                  ..onStart = _handleDragStart
                  ..onUpdate = _handleDragUpdate
                  ..onEnd = _handleDragEnd
                  ..onCancel = _handleDragCancel;
              },
            ),
      },
      child: ValueListenableBuilder<double>(
        valueListenable: _dragOffset,
        child: widget.child,
        builder: (context, offset, child) {
          final isSwiping = offset != 0.0;
          final isSwipingRight = offset > 0;
          final progress = (offset.abs() / _triggerThreshold).clamp(0.0, 1.0);
          final triggered = _hasTriggered;

          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (isSwiping)
                Positioned.fill(
                  child: Align(
                    alignment: isSwipingRight
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: isSwipingRight ? 12 : 0,
                        right: isSwipingRight ? 0 : 12,
                      ),
                      child: Opacity(
                        opacity: progress,
                        child: Transform.scale(
                          scale: triggered ? 1.12 : (0.4 + 0.6 * progress),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: triggered
                                  ? colorScheme.primary
                                  : colorScheme.surfaceContainerHighest,
                              boxShadow: [
                                BoxShadow(
                                  color: colorScheme.shadow.withValues(
                                    alpha: 0.12,
                                  ),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Transform.flip(
                                flipX: isSwipingRight,
                                child: AppHugeIcon(
                                  icon: HugeIcons.strokeRoundedArrowMoveUpLeft,
                                  size: 18,
                                  color: triggered
                                      ? colorScheme.onPrimary
                                      : colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Transform.translate(offset: Offset(offset, 0), child: child),
            ],
          );
        },
      ),
    );
  }
}
