import 'package:material_ui/material_ui.dart';

/// Tracks the mounted [BuildContext] of rows by id.
///
/// Lazy lists can use this instead of one [GlobalKey] per row: only the
/// rows currently in the tree are registered, and they are removed when
/// the row leaves the tree.
class RowContextRegistry {
  final Map<String, BuildContext> _contexts = {};

  /// Live map `id -> context` of the currently mounted rows.
  Map<String, BuildContext> get contexts => _contexts;

  void clear() => _contexts.clear();
}

/// Registers its own context in [registry] under [rowId] while mounted.
class RowContextScope extends StatefulWidget {
  const RowContextScope({
    super.key,
    required this.rowId,
    required this.registry,
    required this.child,
  });

  final String rowId;
  final RowContextRegistry registry;
  final Widget child;

  @override
  State<RowContextScope> createState() => _RowContextScopeState();
}

class _RowContextScopeState extends State<RowContextScope> {
  @override
  void initState() {
    super.initState();
    widget.registry.contexts[widget.rowId] = context;
  }

  @override
  void didUpdateWidget(covariant RowContextScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.registry, widget.registry)) {
      _unregister(oldWidget.rowId, oldWidget.registry);
      widget.registry.contexts[widget.rowId] = context;
    } else if (oldWidget.rowId != widget.rowId) {
      _unregister(oldWidget.rowId, widget.registry);
      widget.registry.contexts[widget.rowId] = context;
    }
  }

  @override
  void dispose() {
    _unregister(widget.rowId, widget.registry);
    super.dispose();
  }

  void _unregister(String id, RowContextRegistry registry) {
    if (identical(registry.contexts[id], context)) {
      registry.contexts.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
