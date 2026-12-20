import '../models/edgix_telemetry_event.dart';

/// Callback triggered when a `quick_back` guardrail event is detected,
/// allowing the bandit engine to apply a negative reward (e.g. `-0.5`).
typedef QuickBackRewardHandler = void Function(EdgixTelemetryEvent event);

class _PendingTap {
  const _PendingTap({
    required this.slotId,
    required this.cardId,
    required this.position,
    required this.mode,
    required this.tappedAt,
  });

  final String slotId;
  final String cardId;
  final int position;
  final EdgixMode mode;
  final DateTime tappedAt;
}

/// Lightweight on-device detector that tracks when a user taps a card and
/// navigates back within [thresholdMs] (default `3000ms`).
///
/// Emits a privacy-safe `quick_back` [EdgixTelemetryEvent] and optionally
/// forwards it to a negative-reward handler for the bandit engine.
class QuickBackDetector {
  /// Creates an isolated [QuickBackDetector] instance.
  QuickBackDetector({this.onQuickBack});

  /// Shared default detector used by `EdgixNavigationObserver` and
  /// `EdgixSlot`.
  static final QuickBackDetector instance = QuickBackDetector();

  /// Optional engine hook invoked whenever a `quick_back` is detected so the
  /// bandit can apply a negative reward.
  QuickBackRewardHandler? onQuickBack;

  _PendingTap? _pendingTap;

  /// Whether a card tap is currently awaiting a potential quick-back return.
  bool get hasPendingTap => _pendingTap != null;

  /// Records a card tap so a fast subsequent return navigation can be
  /// classified as a `quick_back`.
  void recordCardTap({
    required String slotId,
    required String cardId,
    required int position,
    required EdgixMode mode,
    DateTime? timestamp,
  }) {
    if (position < 0) {
      throw ArgumentError.value(position, 'position', 'must be non-negative');
    }
    _pendingTap = _PendingTap(
      slotId: slotId,
      cardId: cardId,
      position: position,
      mode: mode,
      tappedAt: timestamp ?? DateTime.now(),
    );
  }

  /// Evaluates a return navigation (e.g. `NavigatorObserver.didPop`) against
  /// the pending card tap.
  ///
  /// Returns the emitted `quick_back` [EdgixTelemetryEvent] if the dwell
  /// time is within `0..thresholdMs`, or `null` otherwise. Always clears the
  /// pending tap so each click can trigger at most one `quick_back`.
  EdgixTelemetryEvent? handleReturn({
    int thresholdMs = 3000,
    DateTime? timestamp,
    EdgixTelemetryCallback? onTelemetryEvent,
  }) {
    final pending = _pendingTap;
    _pendingTap = null;
    if (pending == null) {
      return null;
    }

    final now = timestamp ?? DateTime.now();
    final dwellTimeMs = now.difference(pending.tappedAt).inMilliseconds;
    if (dwellTimeMs < 0 || dwellTimeMs > thresholdMs) {
      return null;
    }

    final event = EdgixTelemetryEvent.quickBack(
      slotId: pending.slotId,
      cardId: pending.cardId,
      position: pending.position,
      dwellTimeMs: dwellTimeMs,
      mode: pending.mode,
      timestamp: now,
    );
    onTelemetryEvent?.call(event);
    onQuickBack?.call(event);
    return event;
  }

  /// Clears any pending tap without emitting an event.
  void clear() {
    _pendingTap = null;
  }
}
