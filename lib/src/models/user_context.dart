import 'dart:typed_data';

import '../core/edgix_context_tracker.dart';
import '../core/context_feature_encoder.dart';
import '_collection_equals.dart';

/// Coarse time-of-day buckets used for contextual ranking on-device.
enum TimeOfDayBucket {
  /// Early morning to late morning (05:00 - 11:59).
  morning,

  /// Midday to late afternoon (12:00 - 16:59).
  afternoon,

  /// Early evening to nightfall (17:00 - 21:59).
  evening,

  /// Late night to pre-dawn (22:00 - 04:59).
  night;

  /// Resolves the [TimeOfDayBucket] for a 24-hour clock [hour] (`0..23`).
  static TimeOfDayBucket fromHour(int hour) {
    assert(hour >= 0 && hour <= 23, 'hour must be between 0 and 23');
    if (hour >= 5 && hour < 12) {
      return TimeOfDayBucket.morning;
    }
    if (hour >= 12 && hour < 17) {
      return TimeOfDayBucket.afternoon;
    }
    if (hour >= 17 && hour < 22) {
      return TimeOfDayBucket.evening;
    }
    return TimeOfDayBucket.night;
  }
}

/// Immutable on-device snapshot of the user's current behavioral and temporal
/// context used by the Contextual Bandit engine.
///
/// All signals remain strictly local to the device.
class UserContext {
  /// Creates a [UserContext] with explicit contextual signals.
  const UserContext({
    required this.timestamp,
    required this.timeOfDay,
    required this.dayOfWeek,
    required this.isWeekend,
    this.scrollSpeedPxPerSec = 0.0,
    this.previousScreen,
    this.sessionDepth = 0,
    this.customFeatures = const <String, double>{},
  })  : assert(
          dayOfWeek >= DateTime.monday && dayOfWeek <= DateTime.sunday,
          'dayOfWeek must be between 1 (Monday) and 7 (Sunday)',
        ),
        assert(
          scrollSpeedPxPerSec >= 0.0,
          'scrollSpeedPxPerSec must be non-negative',
        ),
        assert(sessionDepth >= 0, 'sessionDepth must be non-negative');

  /// Automatically detects temporal and behavioral context on-device.
  ///
  /// When [scrollSpeedPxPerSec], [previousScreen], [sessionDepth], or
  /// [weekendDays] are omitted, live values are automatically read from
  /// [tracker] (defaults to [EdgixContextTracker.instance]).
  ///
  /// Pass [now] in tests for deterministic behavior, and optionally customize
  /// [weekendDays] (e.g. `{DateTime.friday, DateTime.saturday}` for MENA
  /// locales).
  factory UserContext.autoDetect({
    DateTime? now,
    double? scrollSpeedPxPerSec,
    String? previousScreen,
    int? sessionDepth,
    Set<int>? weekendDays,
    Map<String, double> customFeatures = const <String, double>{},
    EdgixContextTracker? tracker,
  }) {
    final activeTracker = tracker ?? EdgixContextTracker.instance;
    final capturedAt = now ?? DateTime.now();
    final weekday = capturedAt.weekday;
    final effectiveWeekendDays = weekendDays ?? activeTracker.weekendDays;
    return UserContext(
      timestamp: capturedAt,
      timeOfDay: TimeOfDayBucket.fromHour(capturedAt.hour),
      dayOfWeek: weekday,
      isWeekend: effectiveWeekendDays.contains(weekday),
      scrollSpeedPxPerSec:
          scrollSpeedPxPerSec ?? activeTracker.scrollSpeedPxPerSec,
      previousScreen: previousScreen ?? activeTracker.previousScreen,
      sessionDepth: sessionDepth ?? activeTracker.sessionDepth,
      customFeatures: Map<String, double>.unmodifiable(customFeatures),
    );
  }

  /// Deserializes a [UserContext] from a local storage JSON map.
  factory UserContext.fromJson(Map<String, Object?> json) {
    final timestamp = DateTime.parse(json['timestamp']! as String);
    final timeOfDayName = json['timeOfDay']! as String;
    final rawCustom = json['customFeatures'] as Map<Object?, Object?>?;
    final parsedCustom = <String, double>{};
    if (rawCustom != null) {
      for (final entry in rawCustom.entries) {
        parsedCustom[entry.key! as String] = (entry.value! as num).toDouble();
      }
    }

    return UserContext(
      timestamp: timestamp,
      timeOfDay: TimeOfDayBucket.values.byName(timeOfDayName),
      dayOfWeek: json['dayOfWeek']! as int,
      isWeekend: json['isWeekend']! as bool,
      scrollSpeedPxPerSec: (json['scrollSpeedPxPerSec']! as num).toDouble(),
      previousScreen: json['previousScreen'] as String?,
      sessionDepth: json['sessionDepth']! as int,
      customFeatures: Map<String, double>.unmodifiable(parsedCustom),
    );
  }

  /// Default weekend days (Saturday and Sunday).
  static const Set<int> defaultWeekendDays = <int>{
    DateTime.saturday,
    DateTime.sunday,
  };

  /// Local timestamp when this context snapshot was captured.
  final DateTime timestamp;

  /// Bucketed time of day derived from [timestamp].
  final TimeOfDayBucket timeOfDay;

  /// ISO day of week (`1` = Monday through `7` = Sunday).
  final int dayOfWeek;

  /// Whether [dayOfWeek] falls on a weekend.
  final bool isWeekend;

  /// Recent scroll velocity in logical pixels per second.
  final double scrollSpeedPxPerSec;

  /// Route or screen identifier visited immediately prior to the current slot.
  final String? previousScreen;

  /// Number of screen transitions observed in the current user session.
  final int sessionDepth;

  /// Optional developer-supplied numerical context features (e.g. cart size).
  final Map<String, double> customFeatures;

  /// Returns a copy of this context with the specified fields replaced.
  UserContext copyWith({
    DateTime? timestamp,
    TimeOfDayBucket? timeOfDay,
    int? dayOfWeek,
    bool? isWeekend,
    double? scrollSpeedPxPerSec,
    String? previousScreen,
    bool clearPreviousScreen = false,
    int? sessionDepth,
    Map<String, double>? customFeatures,
  }) {
    return UserContext(
      timestamp: timestamp ?? this.timestamp,
      timeOfDay: timeOfDay ?? this.timeOfDay,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      isWeekend: isWeekend ?? this.isWeekend,
      scrollSpeedPxPerSec: scrollSpeedPxPerSec ?? this.scrollSpeedPxPerSec,
      previousScreen:
          clearPreviousScreen ? null : (previousScreen ?? this.previousScreen),
      sessionDepth: sessionDepth ?? this.sessionDepth,
      customFeatures: customFeatures != null
          ? Map<String, double>.unmodifiable(customFeatures)
          : this.customFeatures,
    );
  }

  /// Encodes this [UserContext] into a fixed-length numerical [Float64List]
  /// feature vector ready for on-device Contextual Bandit inference (e.g. LinUCB).
  Float64List toFeatureVector({
    ContextFeatureEncoder encoder = const ContextFeatureEncoder(),
  }) {
    return encoder.encode(this);
  }

  /// Serializes this [UserContext] to a JSON-compatible map for local storage.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'timestamp': timestamp.toIso8601String(),
      'timeOfDay': timeOfDay.name,
      'dayOfWeek': dayOfWeek,
      'isWeekend': isWeekend,
      'scrollSpeedPxPerSec': scrollSpeedPxPerSec,
      'previousScreen': previousScreen,
      'sessionDepth': sessionDepth,
      'customFeatures': customFeatures,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is UserContext &&
        other.timestamp == timestamp &&
        other.timeOfDay == timeOfDay &&
        other.dayOfWeek == dayOfWeek &&
        other.isWeekend == isWeekend &&
        other.scrollSpeedPxPerSec == scrollSpeedPxPerSec &&
        other.previousScreen == previousScreen &&
        other.sessionDepth == sessionDepth &&
        doubleMapEquals(other.customFeatures, customFeatures);
  }

  @override
  int get hashCode => Object.hash(
        timestamp,
        timeOfDay,
        dayOfWeek,
        isWeekend,
        scrollSpeedPxPerSec,
        previousScreen,
        sessionDepth,
        Object.hashAllUnordered(
          customFeatures.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  @override
  String toString() {
    return 'UserContext('
        'timestamp: $timestamp, '
        'timeOfDay: $timeOfDay, '
        'dayOfWeek: $dayOfWeek, '
        'isWeekend: $isWeekend, '
        'scrollSpeedPxPerSec: $scrollSpeedPxPerSec, '
        'previousScreen: $previousScreen, '
        'sessionDepth: $sessionDepth, '
        'customFeatures: $customFeatures'
        ')';
  }
}
