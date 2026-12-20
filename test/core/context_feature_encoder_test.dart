import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContextFeatureEncoder', () {
    const encoder = ContextFeatureEncoder();

    test('produces compact 12-dim default vector and aligned featureNames', () {
      expect(encoder.dimension, 12);
      expect(encoder.featureNames.length, encoder.dimension);
      expect(
        encoder.featureNames.sublist(0, 8),
        equals(const [
          'bias',
          'hour_sin',
          'hour_cos',
          'dow_sin',
          'dow_cos',
          'is_weekend',
          'scroll_speed_norm',
          'session_depth_norm',
        ]),
      );
    });

    test(
      'encodes bias, cyclical hour, cyclical dayOfWeek, and normalized scalars',
      () {
        // Monday, Dec 14, 2026 at 06:00 (quarter-day -> sin=1, cos=0)
        final ctx = UserContext.autoDetect(
          now: DateTime(2026, 12, 14, 6),
          scrollSpeedPxPerSec: 1000.0,
          sessionDepth: 5,
        );

        final v = ctx.toFeatureVector();
        expect(v, isA<Float64List>());
        expect(v.length, 12);
        expect(v[0], 1.0); // bias
        expect(v[1], closeTo(1.0, 1e-9)); // sin(2π * 6 / 24)
        expect(v[2], closeTo(0.0, 1e-9)); // cos(2π * 6 / 24)
        expect(v[3], closeTo(0.0, 1e-9)); // Monday sin(0)
        expect(v[4], closeTo(1.0, 1e-9)); // Monday cos(0)
        expect(v[5], 0.0); // weekday
        expect(v[6], closeTo(0.5, 1e-9)); // 1000 / 2000
        expect(v[7], closeTo(0.5, 1e-9)); // 5 / 10
        expect(v.sublist(8, 12), equals(const [0.0, 0.0, 0.0, 0.0]));
      },
    );

    test('cyclical hour keeps 23:00 closer to 00:00 than to 12:00', () {
      final midnight = UserContext.autoDetect(now: DateTime(2026, 12, 14, 0))
          .toFeatureVector();
      final noon = UserContext.autoDetect(now: DateTime(2026, 12, 14, 12))
          .toFeatureVector();
      final lateNight = UserContext.autoDetect(now: DateTime(2026, 12, 14, 23))
          .toFeatureVector();

      double hourDist(List<double> a, List<double> b) {
        final dx = a[1] - b[1];
        final dy = a[2] - b[2];
        return math.sqrt(dx * dx + dy * dy);
      }

      expect(hourDist(midnight, lateNight), lessThan(hourDist(midnight, noon)));
    });

    test('cyclical dayOfWeek keeps Sunday closer to Monday than Thursday', () {
      final monday = UserContext.autoDetect(now: DateTime(2026, 12, 14, 12))
          .toFeatureVector();
      final thursday = UserContext.autoDetect(now: DateTime(2026, 12, 17, 12))
          .toFeatureVector();
      final sunday = UserContext.autoDetect(now: DateTime(2026, 12, 20, 12))
          .toFeatureVector();

      double dowDist(List<double> a, List<double> b) {
        final dx = a[3] - b[3];
        final dy = a[4] - b[4];
        return math.sqrt(dx * dx + dy * dy);
      }

      expect(dowDist(monday, sunday), lessThan(dowDist(monday, thursday)));
    });

    test(
      'clamps scrollSpeed and sessionDepth above maxima and guards Infinity',
      () {
        final ctx = UserContext.autoDetect(
          now: DateTime(2026, 12, 19, 23), // Saturday night
          scrollSpeedPxPerSec: 9999.0,
          sessionDepth: 42,
        );

        final v = ctx.toFeatureVector();
        expect(v[5], 1.0); // weekend
        expect(v[6], 1.0); // clamped scroll speed
        expect(v[7], 1.0); // clamped session depth

        final infiniteScrollCtx = UserContext.autoDetect(
          now: DateTime(2026, 12, 19, 23),
          scrollSpeedPxPerSec: double.infinity,
        );
        expect(infiniteScrollCtx.toFeatureVector()[6], 0.0);
      },
    );

    test('hashes previousScreen deterministically into a single bucket', () {
      final ctxA1 = UserContext.autoDetect(
        now: DateTime(2026, 12, 14, 15),
        previousScreen: '/wallet',
      );
      final ctxA2 = UserContext.autoDetect(
        now: DateTime(2026, 12, 14, 15),
        previousScreen: '/wallet',
      );

      final v1 = ctxA1.toFeatureVector();
      final v2 = ctxA2.toFeatureVector();

      final buckets1 = v1.sublist(8, 12);
      final buckets2 = v2.sublist(8, 12);

      expect(buckets1, equals(buckets2));
      expect(buckets1.where((x) => x == 1.0).length, 1);
      expect(buckets1.where((x) => x == 0.0).length, 3);
    });

    test('supports customFeatureKeys in fixed order with safe clamping', () {
      const customEncoder = ContextFeatureEncoder(
        screenHashBuckets: 2,
        customFeatureKeys: ['cart_norm', 'vip_flag', 'missing_key', 'nan_key'],
      );

      expect(customEncoder.dimension, 14);
      expect(customEncoder.featureNames.length, 14);

      final ctx = UserContext.autoDetect(
        now: DateTime(2026, 12, 14, 18),
        customFeatures: const {
          'cart_norm': 2.5, // clamps to 1.0
          'vip_flag': -3.0, // clamps to -1.0
          'nan_key': double.nan, // ignored -> 0.0
          'unregistered': 0.9, // ignored so dimension stays fixed
        },
      );

      final v = ctx.toFeatureVector(encoder: customEncoder);
      expect(v.length, 14);
      expect(v.sublist(10, 14), equals(const [1.0, -1.0, 0.0, 0.0]));
    });

    test(
      'encodes 1,000 contexts well under the 10ms inference latency budget',
      () {
        final ctx = UserContext.autoDetect(
          now: DateTime(2026, 12, 14, 10),
          scrollSpeedPxPerSec: 600.0,
          previousScreen: '/home',
          sessionDepth: 4,
        );

        final stopwatch = Stopwatch()..start();
        for (var i = 0; i < 1000; i++) {
          ctx.toFeatureVector();
        }
        stopwatch.stop();

        expect(stopwatch.elapsedMilliseconds, lessThan(100));
      },
    );
  });
}
