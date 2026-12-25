/// Experiment execution mode for A/B evaluating the Edgix.
enum EdgixMode {
  /// Treatment group: ranks candidate items dynamically on-device.
  adaptive,

  /// Control group: preserves the default static card order untouched while
  /// emitting identical telemetry events for fair A/B comparison.
  staticControl;

  /// Analytics-friendly variant label (`'adaptive'` or `'static'`).
  String get variantName => this == EdgixMode.adaptive ? 'adaptive' : 'static';
}

/// Deterministically assigns a user to [EdgixMode.adaptive] or
/// [EdgixMode.staticControl] using a 32-bit FNV-1a hash of [userId].
///
/// The raw [userId] is hashed strictly in-memory and never stored or logged
/// (zero PII). Defaults to a 50/50 split (`treatmentRatio = 0.5`).
EdgixMode assignEdgixMode(
  String userId, {
  double treatmentRatio = 0.5,
  String salt = 'edgix_v1',
}) {
  if (!treatmentRatio.isFinite ||
      treatmentRatio < 0.0 ||
      treatmentRatio > 1.0) {
    throw ArgumentError.value(
      treatmentRatio,
      'treatmentRatio',
      'must be finite and between 0.0 and 1.0',
    );
  }
  if (treatmentRatio == 0.0) {
    return EdgixMode.staticControl;
  }
  if (treatmentRatio == 1.0) {
    return EdgixMode.adaptive;
  }

  final bucket = (_fnv1a32('$salt:$userId') % 10000) / 10000.0;
  return bucket < treatmentRatio ? EdgixMode.adaptive : EdgixMode.staticControl;
}

/// Callback invoked by the SDK whenever a privacy-safe evaluation or
/// performance guardrail event is emitted.
typedef EdgixTelemetryCallback = void Function(EdgixTelemetryEvent event);

/// Privacy-safe evaluation and guardrail telemetry event designed to be
/// forwarded to any host analytics provider (e.g., Firebase, Amplitude, or
/// local debug logs) with zero PII.
class EdgixTelemetryEvent {
  /// Creates an [EdgixTelemetryEvent].
  const EdgixTelemetryEvent._({
    required this.name,
    required this.slotId,
    required this.variant,
    required this.timestamp,
    this.cardId,
    this.position,
    this.isTop3,
    this.dwellTimeMs,
    this.latencyMs,
    this.candidateCount,
  });

  /// Event emitted when a user taps a candidate card (`card_clicked`).
  ///
  /// Used to compute **Top-3 Hit Rate** (`isTop3 == true` when `position <= 2`).
  factory EdgixTelemetryEvent.cardClicked({
    required String slotId,
    required String cardId,
    required int position,
    required EdgixMode mode,
    DateTime? timestamp,
  }) {
    if (position < 0) {
      throw ArgumentError.value(position, 'position', 'must be non-negative');
    }
    return EdgixTelemetryEvent._(
      name: cardClickedEventName,
      slotId: slotId,
      variant: mode.variantName,
      timestamp: timestamp ?? DateTime.now(),
      cardId: cardId,
      position: position,
      isTop3: position <= 2,
    );
  }

  /// Event emitted when a user taps a card and navigates back within the
  /// configured `quickBackThresholdMs` (`quick_back`).
  ///
  /// Serves as both an UX guardrail metric and a negative reward signal.
  factory EdgixTelemetryEvent.quickBack({
    required String slotId,
    required String cardId,
    required int position,
    required int dwellTimeMs,
    required EdgixMode mode,
    DateTime? timestamp,
  }) {
    if (position < 0) {
      throw ArgumentError.value(position, 'position', 'must be non-negative');
    }
    if (dwellTimeMs < 0) {
      throw ArgumentError.value(
        dwellTimeMs,
        'dwellTimeMs',
        'must be non-negative',
      );
    }
    return EdgixTelemetryEvent._(
      name: quickBackEventName,
      slotId: slotId,
      variant: mode.variantName,
      timestamp: timestamp ?? DateTime.now(),
      cardId: cardId,
      position: position,
      dwellTimeMs: dwellTimeMs,
    );
  }

  /// Event emitted after on-device ranking executes (`ranking_latency_ms`).
  ///
  /// Tracks frame-budget compliance (target `< 10ms` / `< 16ms`).
  factory EdgixTelemetryEvent.rankingLatency({
    required String slotId,
    required double latencyMs,
    required int candidateCount,
    required EdgixMode mode,
    DateTime? timestamp,
  }) {
    if (!latencyMs.isFinite || latencyMs < 0.0) {
      throw ArgumentError.value(
        latencyMs,
        'latencyMs',
        'must be finite and non-negative',
      );
    }
    if (candidateCount < 0) {
      throw ArgumentError.value(
        candidateCount,
        'candidateCount',
        'must be non-negative',
      );
    }
    return EdgixTelemetryEvent._(
      name: rankingLatencyEventName,
      slotId: slotId,
      variant: mode.variantName,
      timestamp: timestamp ?? DateTime.now(),
      latencyMs: latencyMs,
      candidateCount: candidateCount,
    );
  }

  /// Analytics event name for card click tracking.
  static const String cardClickedEventName = 'card_clicked';

  /// Analytics event name for quick-back guardrail tracking.
  static const String quickBackEventName = 'quick_back';

  /// Analytics event name for on-device ranking latency tracking.
  static const String rankingLatencyEventName = 'ranking_latency_ms';

  /// Event name (`card_clicked`, `quick_back`, or `ranking_latency_ms`).
  final String name;

  /// Identifier of the [EdgixSlot] where the event occurred.
  final String slotId;

  /// Experiment variant label (`'adaptive'` or `'static'`).
  final String variant;

  /// Local timestamp when the event was recorded.
  final DateTime timestamp;

  /// Identifier of the tapped/returned card, if applicable.
  final String? cardId;

  /// 0-indexed display position of the card when interacted with.
  final int? position;

  /// Whether the tapped card was within the top 3 slots (`position <= 2`).
  final bool? isTop3;

  /// Milliseconds spent on the destination screen before returning (`quick_back`).
  final int? dwellTimeMs;

  /// On-device ranking execution duration in milliseconds (`ranking_latency_ms`).
  final double? latencyMs;

  /// Number of candidate items ranked (`ranking_latency_ms`).
  final int? candidateCount;

  /// Converts this event into a flat, PII-free parameter map ready for
  /// Firebase Analytics, Amplitude, Mixpanel, or local logs.
  Map<String, Object?> toAnalyticsMap() {
    final map = <String, Object?>{
      'slot_id': slotId,
      'variant': variant,
      'timestamp': timestamp.toIso8601String(),
    };
    if (cardId != null) {
      map['card_id'] = cardId;
    }
    if (position != null) {
      map['position'] = position;
    }
    if (isTop3 != null) {
      map['is_top3'] = isTop3;
    }
    if (dwellTimeMs != null) {
      map['dwell_time_ms'] = dwellTimeMs;
    }
    if (latencyMs != null) {
      map['latency_ms'] = latencyMs;
    }
    if (candidateCount != null) {
      map['candidate_count'] = candidateCount;
    }
    return Map<String, Object?>.unmodifiable(map);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is EdgixTelemetryEvent &&
        other.name == name &&
        other.slotId == slotId &&
        other.variant == variant &&
        other.timestamp == timestamp &&
        other.cardId == cardId &&
        other.position == position &&
        other.isTop3 == isTop3 &&
        other.dwellTimeMs == dwellTimeMs &&
        other.latencyMs == latencyMs &&
        other.candidateCount == candidateCount;
  }

  @override
  int get hashCode => Object.hash(
        name,
        slotId,
        variant,
        timestamp,
        cardId,
        position,
        isTop3,
        dwellTimeMs,
        latencyMs,
        candidateCount,
      );

  @override
  String toString() => 'EdgixTelemetryEvent($name, ${toAnalyticsMap()})';
}

/// Deterministic 32-bit FNV-1a hash used for consistent cross-session A/B splits.
int _fnv1a32(String input) {
  const int fnvOffsetBasis = 0x811c9dc5;
  const int fnvPrime = 0x01000193;

  var hash = fnvOffsetBasis;
  for (var i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * fnvPrime) & 0xffffffff;
  }
  return hash;
}
