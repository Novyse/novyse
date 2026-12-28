import 'package:material_ui/material_ui.dart';
import 'package:novyse/core/themes/themes.dart';
import 'package:novyse/core/utils/platform.dart';

/// Displays system messages (date separators, join/leave notifications, etc.)
class MessageSystem extends StatefulWidget {
  const MessageSystem({
    super.key,
    required this.type,
    required this.data,
    this.onOpenContextMenu,
  });

  /// Type of system message: 'date', 'system', or 'separator-with-lines'.
  final String type;

  /// The text content or data for the system message.
  final String data;

  final void Function(Offset position)? onOpenContextMenu;

  @override
  State<MessageSystem> createState() => _MessageSystemState();
}

class _MessageSystemState extends State<MessageSystem> {
  Offset _lastTapPosition = Offset.zero;

  @override
  Widget build(BuildContext context) {
    switch (widget.type) {
      case 'date':
        return _buildPill(context);
      case 'system':
        return _buildInteractivePill(context);
      case 'separator-with-lines':
        return _buildSeparatorWithLines(context);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildInteractivePill(BuildContext context) {
    if (widget.onOpenContextMenu == null) {
      return _buildPill(context);
    }

    return Center(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTapDown: (details) => _lastTapPosition = details.globalPosition,
          onSecondaryTapDown: (details) =>
              _lastTapPosition = details.globalPosition,
          onSecondaryTap: () {
            widget.onOpenContextMenu?.call(_lastTapPosition);
          },
          onTap: () {
            if (currentPlatform == AppPlatform.mobile) {
              widget.onOpenContextMenu?.call(_lastTapPosition);
            }
          },
          onLongPress: () {
            widget.onOpenContextMenu?.call(_lastTapPosition);
          },
          child: _SystemPill(child: _pillText()),
        ),
      ),
    );
  }

  Widget _buildPill(BuildContext context) {
    return Center(child: _SystemPill(child: _pillText()));
  }

  Widget _buildSeparatorWithLines(BuildContext context) {
    final lineColor = Theme.of(context).colorScheme.surfaceContainerHighest;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 15),
      child: Row(
        children: [
          Expanded(child: Container(height: 0.5, color: lineColor)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: _SystemPill(
              margin: EdgeInsets.zero,
              child: _pillText(),
            ),
          ),
          Expanded(child: Container(height: 0.5, color: lineColor)),
        ],
      ),
    );
  }

  Widget _pillText() {
    final colorScheme = Theme.of(context).colorScheme;
    return Text(
      widget.data,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// Rounded translucent pill shared by all system message variants.
class _SystemPill extends StatelessWidget {
  const _SystemPill({
    required this.child,
    this.margin = const EdgeInsets.symmetric(vertical: 5),
  });

  final Widget child;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: child,
    );
  }
}
