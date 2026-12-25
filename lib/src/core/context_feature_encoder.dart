import 'dart:math' as math;
import 'dart:typed_data';

import '../models/user_context.dart';

/// Encodes a [UserContext] snapshot into a fixed-length, numerically stable
/// feature vector (`List<double>`) suitable for on-device Contextual Bandits
/// such as LinUCB.
///
/// Default layout (`dimension == 12`):
/// - `[0]`: bias (`1.0`)
/// - `[1..2]`: cyclical hour of day (`sin(2π·hour/24)`, `cos(2π·hour/24)`) in `[-1.0, 1.0]`
/// - `[3..4]`: cyclical day of week (`sin(2π·(dow-1)/7)`, `cos(2π·(dow-1)/7)`) in `[-1.0, 1.0]`
/// - `[5]`: `isWeekend` (`1.0` or `0.0`)
/// - `[6]`: Min-Max normalized `scrollSpeedPxPerSec` clamped to `[0.0, 1.0]`
/// - `[7]`: Min-Max normalized `sessionDepth` clamped to `[0.0, 1.0]`
/// - `[8..11]`: deterministic FNV-1a hashed `previousScreen` bucket (4 dims)
/// - `[12..]`: optional ordered [customFeatureKeys] clamped to `[-1.0, 1.0]`
class ContextFeatureEncoder {
  /// Creates a [ContextFeatureEncoder] with configurable scaling bounds.
  const ContextFeatureEncoder({
    this.maxScrollSpeedPxPerSec = 2000.0,
    this.maxSessionDepth = 10,
    this.screenHashBuckets = 4,
    this.customFeatureKeys = const <String>[],
  })  : assert(
          maxScrollSpeedPxPerSec > 0.0,
          'maxScrollSpeedPxPerSec must be positive',
        ),
        assert(maxSessionDepth > 0, 'maxSessionDepth must be positive'),
        assert(
            screenHashBuckets >= 0, 'screenHashBuckets must be non-negative');

  /// Upper bound used to normalize [UserContext.scrollSpeedPxPerSec] into `[0, 1]`.
  final double maxScrollSpeedPxPerSec;

  /// Upper bound used to normalize [UserContext.sessionDepth] into `[0, 1]`.
  final int maxSessionDepth;

  /// Number of deterministic hashing buckets allocated for
  /// [UserContext.previousScreen]. Set to `0` to omit screen features.
  final int screenHashBuckets;

  /// Fixed, ordered list of [UserContext.customFeatures] keys to include.
  ///
  /// Declaring keys explicitly guarantees that the output vector [dimension]
  /// remains constant across sessions.
  final List<String> customFeatureKeys;

  /// Fixed length of every feature vector produced by [encode].
  int get dimension => 8 + screenHashBuckets + customFeatureKeys.length;

  /// Human-readable labels matching each index of [encode] (useful for
  /// debugging and the Debug Overlay).
  List<String> get featureNames => List<String>.unmodifiable(<String>[
        'bias',
        'hour_sin',
        'hour_cos',
        'dow_sin',
        'dow_cos',
        'is_weekend',
        'scroll_speed_norm',
        'session_depth_norm',
        for (var i = 0; i < screenHashBuckets; i++) 'prev_screen_bucket_$i',
        for (final key in customFeatureKeys) 'custom_$key',
      ]);

  /// Encodes [context] into an unmodifiable [Float64List] of length [dimension].
  Float64List encode(UserContext context) {
    final vector = Float64List(dimension);

    // 0: Bias term
    vector[0] = 1.0;

    // 1..2: Cyclical hour of day (preserves 23:00 <-> 00:00 continuity)
    final hourAngle = 2.0 * math.pi * context.timestamp.hour / 24.0;
    vector[1] = math.sin(hourAngle);
    vector[2] = math.cos(hourAngle);

    // 3..4: Cyclical day of week (preserves Sunday <-> Monday continuity)
    final dowAngle = 2.0 * math.pi * (context.dayOfWeek - 1) / 7.0;
    vector[3] = math.sin(dowAngle);
    vector[4] = math.cos(dowAngle);

    // 5: Weekend indicator
    vector[5] = context.isWeekend ? 1.0 : 0.0;

    // 6: Min-Max normalized scroll velocity in [0.0, 1.0] (guarded against NaN/Inf)
    final rawScroll = context.scrollSpeedPxPerSec;
    if (rawScroll.isFinite) {
      vector[6] = (rawScroll / maxScrollSpeedPxPerSec).clamp(0.0, 1.0);
    }

    // 7: Min-Max normalized session depth in [0.0, 1.0]
    vector[7] = (context.sessionDepth / maxSessionDepth).clamp(0.0, 1.0);

    // 8..(8 + screenHashBuckets - 1): Deterministic FNV-1a screen hashing
    if (screenHashBuckets > 0) {
      final prev = context.previousScreen;
      if (prev != null && prev.isNotEmpty) {
        final bucket = _fnv1a32(prev) % screenHashBuckets;
        vector[8 + bucket] = 1.0;
      }
    }

    // Custom developer features in fixed key order, clamped to [-1.0, 1.0]
    final customOffset = 8 + screenHashBuckets;
    for (var i = 0; i < customFeatureKeys.length; i++) {
      final raw = context.customFeatures[customFeatureKeys[i]] ?? 0.0;
      if (raw.isFinite) {
        vector[customOffset + i] = raw.clamp(-1.0, 1.0);
      }
    }

    return vector.asUnmodifiableView();
  }

  /// Deterministic 32-bit FNV-1a hash that produces identical results across
  /// app restarts and Dart VM runs (unlike `String.hashCode`).
  static int _fnv1a32(String input) {
    const int fnvOffsetBasis = 0x811c9dc5;
    const int fnvPrime = 0x01000193;

    var hash = fnvOffsetBasis;
    for (var i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * fnvPrime) & 0xffffffff;
    }
    return hash;
  }
}
