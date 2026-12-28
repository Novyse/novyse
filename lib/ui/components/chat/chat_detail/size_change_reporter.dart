import 'package:material_ui/material_ui.dart';

/// Reports height changes of [child] to [onHeightChanged] after layout.
///
/// The size is read in a post-frame callback, never synchronously during
/// layout (boxes may still be dirty at notification time).
class SizeChangeReporter extends StatefulWidget {
  const SizeChangeReporter({
    super.key,
    required this.child,
    required this.onHeightChanged,
  });

  final Widget child;
  final ValueChanged<double> onHeightChanged;

  @override
  State<SizeChangeReporter> createState() => _SizeChangeReporterState();
}

class _SizeChangeReporterState extends State<SizeChangeReporter> {
  final _measureKey = GlobalKey();
  double? _lastHeight;

  bool _onNotification(SizeChangedLayoutNotification notification) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = _measureKey.currentContext?.size?.height;
      if (height == null) return;
      if (_lastHeight == null || (height - _lastHeight!).abs() > 1) {
        _lastHeight = height;
        widget.onHeightChanged(height);
      }
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: _onNotification,
      child: SizeChangedLayoutNotifier(
        child: Container(key: _measureKey, child: widget.child),
      ),
    );
  }
}
