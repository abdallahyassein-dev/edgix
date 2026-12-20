import 'package:flutter/widgets.dart';

import '../core/edgix_context_tracker.dart';

/// Passive wrapper widget that measures scroll velocity from descendant
/// scrollables and reports it to [EdgixContextTracker].
///
/// Never blocks or consumes scroll notifications, keeping scrolling silky
/// smooth with negligible overhead.
class EdgixScrollTracker extends StatefulWidget {
  /// Creates an [EdgixScrollTracker] wrapping [child].
  const EdgixScrollTracker({
    super.key,
    required this.child,
    this.tracker,
    this.nowProvider,
  });

  /// Descendant widget tree containing one or more scrollables.
  final Widget child;

  /// Optional tracker override (defaults to [EdgixContextTracker.instance]).
  final EdgixContextTracker? tracker;

  /// Optional clock override for deterministic unit/widget testing.
  final DateTime Function()? nowProvider;

  @override
  State<EdgixScrollTracker> createState() => _EdgixScrollTrackerState();
}

class _EdgixScrollTrackerState extends State<EdgixScrollTracker> {
  DateTime? _lastUpdateTime;

  EdgixContextTracker get _tracker =>
      widget.tracker ?? EdgixContextTracker.instance;

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification) {
      _lastUpdateTime = _now();
    } else if (notification is ScrollUpdateNotification) {
      final now = _now();
      final delta = notification.scrollDelta;
      if (_lastUpdateTime != null && delta != null && delta != 0.0) {
        final elapsed = now.difference(_lastUpdateTime!);
        if (elapsed.inMicroseconds > 0) {
          _tracker.recordScrollSample(pixelsDelta: delta, elapsed: elapsed);
        }
      }
      _lastUpdateTime = now;
    } else if (notification is ScrollEndNotification) {
      _lastUpdateTime = null;
    }
    // Never absorb scroll notifications.
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: widget.child,
    );
  }
}
