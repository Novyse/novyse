import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novyse/ui/components/chat/chat_detail/size_change_reporter.dart';

/// Wraps the floating chat header, sets the status bar icon style and reports
/// the real header height (used as top inset of the message list).
class ChatHeaderPanel extends StatelessWidget {
  const ChatHeaderPanel({
    super.key,
    required this.child,
    required this.onHeightChanged,
  });

  final Widget child;
  final ValueChanged<double> onHeightChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: colorScheme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: SizeChangeReporter(onHeightChanged: onHeightChanged, child: child),
    );
  }
}
