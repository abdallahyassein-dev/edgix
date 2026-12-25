import '_collection_equals.dart';

/// Type of user interaction observed for an [EdgixItem].
enum InteractionType {
  /// Item was displayed to the user in a slot.
  impression,

  /// User tapped or engaged with the item.
  tap,

  /// User ignored or scrolled past the item during the session.
  ignore,

  /// User immediately navigated back or undid the action after tapping.
  undoOrBack,
}

/// Immutable telemetry record stored locally on-device for learning and auditing.
class InteractionEvent {
  /// Creates an [InteractionEvent].
  const InteractionEvent({
    required this.slotId,
    required this.itemId,
    required this.type,
    required this.timestamp,
    this.timeToTapMs,
    this.reward,
    this.contextVector = const <double>[],
  });

  /// Deserializes an [InteractionEvent] from a local storage JSON map.
  factory InteractionEvent.fromJson(Map<String, Object?> json) {
    final rawVector = json['contextVector'] as List<Object?>?;
    final parsedVector = rawVector == null
        ? const <double>[]
        : List<double>.unmodifiable(
            rawVector.map((e) => (e! as num).toDouble()),
          );

    return InteractionEvent(
      slotId: json['slotId']! as String,
      itemId: json['itemId']! as String,
      type: InteractionType.values.byName(json['type']! as String),
      timestamp: DateTime.parse(json['timestamp']! as String),
      timeToTapMs: json['timeToTapMs'] as int?,
      reward: (json['reward'] as num?)?.toDouble(),
      contextVector: parsedVector,
    );
  }

  /// Identifier of the [EdgixSlot] where the event occurred.
  final String slotId;

  /// Identifier of the [EdgixItem] involved.
  final String itemId;

  /// The kind of interaction recorded.
  final InteractionType type;

  /// Local timestamp when the event was recorded.
  final DateTime timestamp;

  /// Milliseconds elapsed between slot render and user tap, if applicable.
  final int? timeToTapMs;

  /// Computed scalar reward fed into the Contextual Bandit model, if calculated.
  final double? reward;

  /// Encoded numerical feature vector representing the [UserContext].
  final List<double> contextVector;

  /// Serializes this [InteractionEvent] to a JSON-compatible map for local storage.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'slotId': slotId,
      'itemId': itemId,
      'type': type.name,
      'timestamp': timestamp.toIso8601String(),
      'timeToTapMs': timeToTapMs,
      'reward': reward,
      'contextVector': contextVector,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is InteractionEvent &&
        other.slotId == slotId &&
        other.itemId == itemId &&
        other.type == type &&
        other.timestamp == timestamp &&
        other.timeToTapMs == timeToTapMs &&
        other.reward == reward &&
        doubleListEquals(other.contextVector, contextVector);
  }

  @override
  int get hashCode => Object.hash(
        slotId,
        itemId,
        type,
        timestamp,
        timeToTapMs,
        reward,
        Object.hashAll(contextVector),
      );

  @override
  String toString() {
    return 'InteractionEvent('
        'slotId: $slotId, '
        'itemId: $itemId, '
        'type: $type, '
        'timestamp: $timestamp, '
        'timeToTapMs: $timeToTapMs, '
        'reward: $reward'
        ')';
  }
}
