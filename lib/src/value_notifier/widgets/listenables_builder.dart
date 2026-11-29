import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A widget that rebuilds when any of its [listenables] notifies.
///
/// [buildWhen] and [threshold] apply to rebuilds requested by the sources.
/// The parent can also rebuild this widget.
///
/// ```dart
/// ListenablesBuilder(
///   listenables: [firstName, lastName],
///   builder: (_) => Text('${firstName.value} ${lastName.value}'),
/// );
/// ```
class ListenablesBuilder extends StatefulWidget {
  /// Creates a widget that rebuilds when any item in [listenables] notifies.
  const ListenablesBuilder({
    required this.listenables,
    required this.builder,
    this.buildWhen,
    this.threshold,
    super.key,
  });

  /// The sources observed by this widget. Each non-null instance is observed
  /// once, including when the same source appears more than once.
  final List<Listenable?> listenables;

  /// Builds the widget from the current source values.
  final Widget Function(BuildContext context) builder;

  /// Whether a source notification should request a rebuild.
  ///
  /// Defaults to accepting every notification.
  final bool Function()? buildWhen;

  /// The minimum interval between rebuild requests from the sources.
  ///
  /// The first accepted notification requests a rebuild immediately. During
  /// the interval, further accepted notifications share one trailing rebuild.
  /// A null, zero, or negative duration lets every accepted notification through.
  final Duration? threshold;

  @override
  State<ListenablesBuilder> createState() => _ListenablesBuilderState();
}

class _ListenablesBuilderState extends State<ListenablesBuilder> {
  Set<Listenable> _activeListenables = Set<Listenable>.identity();
  Timer? _thresholdTimer;
  bool _pendingBuild = false;

  @override
  void initState() {
    super.initState();
    _updateListeners();
  }

  bool _updateListeners() {
    final sources = Set<Listenable>.identity()
      ..addAll(widget.listenables.nonNulls);
    if (setEquals(_activeListenables, sources)) {
      return false;
    }
    for (final source in _activeListenables.difference(sources)) {
      source.removeListener(_listener);
    }
    for (final source in sources.difference(_activeListenables)) {
      source.addListener(_listener);
    }
    _activeListenables = sources;
    return true;
  }

  void _listener() {
    if (!mounted || !(widget.buildWhen?.call() ?? true)) {
      return;
    }
    if (_thresholdTimer != null) {
      _pendingBuild = true;
      return;
    }
    _requestBuild();
  }

  void _requestBuild() {
    setState(() {
      _pendingBuild = false;
    });
    final threshold = widget.threshold;
    if (threshold != null && threshold > Duration.zero) {
      _thresholdTimer = Timer(threshold, () {
        _thresholdTimer = null;
        if (_pendingBuild) {
          _requestBuild();
        }
      });
    }
  }

  @override
  void didUpdateWidget(ListenablesBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourcesChanged = _updateListeners();
    // The parent is already rebuilding with the latest values. Keep the
    // running interval when the same sources and threshold stay in use.
    _pendingBuild = false;
    if (sourcesChanged || oldWidget.threshold != widget.threshold) {
      _thresholdTimer?.cancel();
      _thresholdTimer = null;
    }
  }

  @override
  void dispose() {
    _thresholdTimer?.cancel();
    for (final source in _activeListenables) {
      source.removeListener(_listener);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
