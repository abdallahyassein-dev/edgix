import '../models/user_context.dart';

/// In-memory collector for live on-device behavioral context signals
/// (`previousScreen`, `sessionDepth`, and `scrollSpeedPxPerSec`).
///
/// Signals stay strictly on-device and are automatically read by
/// [UserContext.autoDetect].
class EdgixContextTracker {
  /// Creates an isolated [EdgixContextTracker] instance.
  ///
  /// Most apps should use the shared [instance] singleton; creating separate
  /// instances is useful for unit testing.
  EdgixContextTracker({double scrollSmoothingFactor = 0.3})
    : assert(
        scrollSmoothingFactor > 0.0 && scrollSmoothingFactor <= 1.0,
        'scrollSmoothingFactor must be in (0.0, 1.0]',
      ),
      _scrollSmoothingFactor = scrollSmoothingFactor;

  /// Shared default tracker used by [UserContext.autoDetect],
  /// `EdgixNavigationObserver`, and `EdgixScrollTracker`.
  static final EdgixContextTracker instance = EdgixContextTracker();

  final double _scrollSmoothingFactor;

  String? _currentScreen;
  String? _previousScreen;
  int _sessionDepth = 0;
  double _scrollSpeedPxPerSec = 0.0;
  bool _hasScrollSample = false;
  Set<int> _weekendDays = UserContext.defaultWeekendDays;

  /// Name of the currently active screen/route, if known.
  String? get currentScreen => _currentScreen;

  /// Name of the screen/route visited immediately before [currentScreen].
  String? get previousScreen => _previousScreen;

  /// Number of screen transitions recorded in the current session.
  int get sessionDepth => _sessionDepth;

  /// Smoothed recent scroll velocity in logical pixels per second.
  double get scrollSpeedPxPerSec => _scrollSpeedPxPerSec;

  /// Configured app-wide weekend days used by [UserContext.autoDetect].
  Set<int> get weekendDays => _weekendDays;

  /// Configures app-wide [weekendDays] (e.g. `{DateTime.friday, DateTime.saturday}`).
  void configureWeekendDays(Set<int> weekendDays) {
    assert(
      weekendDays.every((d) => d >= DateTime.monday && d <= DateTime.sunday),
      'All weekend days must be between 1 (Monday) and 7 (Sunday)',
    );
    _weekendDays = Set<int>.unmodifiable(weekendDays);
  }

  /// Records a navigation transition into [currentScreen].
  ///
  /// If [previousScreen] is provided, it overrides the tracked previous screen;
  /// otherwise the prior [currentScreen] becomes [previousScreen].
  void recordNavigation({
    required String? currentScreen,
    String? previousScreen,
  }) {
    if (previousScreen != null) {
      _previousScreen = previousScreen;
    } else if (_currentScreen != null && _currentScreen != currentScreen) {
      _previousScreen = _currentScreen;
    }

    if (currentScreen != null) {
      _currentScreen = currentScreen;
    }

    _sessionDepth += 1;
  }

  /// Records a raw scroll delta over [elapsed] time and updates the smoothed
  /// [scrollSpeedPxPerSec] using an exponential moving average (EMA).
  void recordScrollSample({
    required double pixelsDelta,
    required Duration elapsed,
  }) {
    if (elapsed.inMicroseconds <= 0) {
      return;
    }
    final elapsedSeconds =
        elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final instantaneousVelocity = pixelsDelta.abs() / elapsedSeconds;
    recordScrollVelocity(instantaneousVelocity);
  }

  /// Updates [scrollSpeedPxPerSec] with a direct velocity measurement
  /// (logical pixels per second).
  void recordScrollVelocity(double velocityPxPerSec) {
    if (velocityPxPerSec.isNaN || velocityPxPerSec.isInfinite) {
      return;
    }
    final clamped = velocityPxPerSec < 0.0 ? 0.0 : velocityPxPerSec;
    if (!_hasScrollSample) {
      _scrollSpeedPxPerSec = clamped;
      _hasScrollSample = true;
    } else {
      _scrollSpeedPxPerSec =
          (_scrollSmoothingFactor * clamped) +
          ((1.0 - _scrollSmoothingFactor) * _scrollSpeedPxPerSec);
    }
  }

  /// Resets session-scoped signals while keeping app-wide configuration
  /// such as [weekendDays].
  void startNewSession() {
    _currentScreen = null;
    _previousScreen = null;
    _sessionDepth = 0;
    _scrollSpeedPxPerSec = 0.0;
    _hasScrollSample = false;
  }

  /// Resets all tracked signals and restores default configuration.
  void reset() {
    startNewSession();
    _weekendDays = UserContext.defaultWeekendDays;
  }
}
