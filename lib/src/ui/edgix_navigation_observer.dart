import 'package:flutter/widgets.dart';

import '../core/edgix_context_tracker.dart';
import '../core/quick_back_detector.dart';
import '../models/edgix_telemetry_event.dart';

/// A lightweight [NavigatorObserver] that automatically feeds route names
/// (`previousScreen`) and `sessionDepth` into [EdgixContextTracker], and
/// detects `quick_back` guardrail events on pop navigations.
///
/// Attach once to your app's `MaterialApp` or `CupertinoApp`:
/// ```dart
/// MaterialApp(
///   navigatorObservers: [EdgixNavigationObserver()],
/// )
/// ```
class EdgixNavigationObserver extends NavigatorObserver {
  /// Creates an [EdgixNavigationObserver].
  ///
  /// Optionally pass a custom [tracker], [quickBackDetector],
  /// [quickBackThresholdMs], [onTelemetryEvent], or [nowProvider] for testing.
  EdgixNavigationObserver({
    EdgixContextTracker? tracker,
    QuickBackDetector? quickBackDetector,
    this.quickBackThresholdMs = 3000,
    this.onTelemetryEvent,
    this.nowProvider,
    this.fallbackToRuntimeType = false,
  })  : assert(
          quickBackThresholdMs > 0,
          'quickBackThresholdMs must be strictly positive',
        ),
        _tracker = tracker ?? EdgixContextTracker.instance,
        _quickBackDetector = quickBackDetector ?? QuickBackDetector.instance;

  final EdgixContextTracker _tracker;
  final QuickBackDetector _quickBackDetector;

  /// Maximum dwell time in milliseconds after a card tap for a `didPop`
  /// return to be logged as a `quick_back`. Defaults to `3000`.
  final int quickBackThresholdMs;

  /// Optional telemetry callback forwarded to [QuickBackDetector.handleReturn].
  final EdgixTelemetryCallback? onTelemetryEvent;

  /// Optional clock override for deterministic testing.
  final DateTime Function()? nowProvider;

  /// When `true`, routes without a `settings.name` fall back to their
  /// `runtimeType.toString()`. Defaults to `false`.
  final bool fallbackToRuntimeType;

  String? _extractRouteName(Route<dynamic>? route) {
    if (route == null) {
      return null;
    }
    final name = route.settings.name;
    if (name != null && name.isNotEmpty) {
      // Strip query parameters (?...) and fragments (#...) to prevent
      // accidental PII or token leakage from deep-link route names.
      final sanitized = name.split('?').first.split('#').first.trim();
      if (sanitized.isNotEmpty) {
        return sanitized;
      }
    }
    return fallbackToRuntimeType ? route.runtimeType.toString() : null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _tracker.recordNavigation(
      currentScreen: _extractRouteName(route),
      previousScreen: _extractRouteName(previousRoute),
    );
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _tracker.recordNavigation(
      currentScreen: _extractRouteName(previousRoute),
      previousScreen: _extractRouteName(route),
    );
    _quickBackDetector.handleReturn(
      thresholdMs: quickBackThresholdMs,
      timestamp: (nowProvider ?? DateTime.now)(),
      onTelemetryEvent: onTelemetryEvent,
    );
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _tracker.recordNavigation(
      currentScreen: _extractRouteName(newRoute),
      previousScreen: _extractRouteName(oldRoute),
    );
  }
}
