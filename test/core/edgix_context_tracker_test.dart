import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EdgixContextTracker', () {
    late EdgixContextTracker tracker;

    setUp(() {
      tracker = EdgixContextTracker(scrollSmoothingFactor: 0.5);
    });

    test('tracks navigation history and increments sessionDepth', () {
      expect(tracker.currentScreen, isNull);
      expect(tracker.previousScreen, isNull);
      expect(tracker.sessionDepth, 0);

      tracker.recordNavigation(currentScreen: '/home');
      expect(tracker.currentScreen, '/home');
      expect(tracker.previousScreen, isNull);
      expect(tracker.sessionDepth, 1);

      tracker.recordNavigation(currentScreen: '/wallet');
      expect(tracker.currentScreen, '/wallet');
      expect(tracker.previousScreen, '/home');
      expect(tracker.sessionDepth, 2);

      tracker.recordNavigation(
        currentScreen: '/offers',
        previousScreen: '/custom_prev',
      );
      expect(tracker.currentScreen, '/offers');
      expect(tracker.previousScreen, '/custom_prev');
      expect(tracker.sessionDepth, 3);
    });

    test(
      'computes EMA-smoothed scroll velocity and ignores invalid samples',
      () {
        // First sample: 200px in 0.5s => 400 px/s
        tracker.recordScrollSample(
          pixelsDelta: -200.0,
          elapsed: const Duration(milliseconds: 500),
        );
        expect(tracker.scrollSpeedPxPerSec, closeTo(400.0, 0.001));

        // Second sample: 100px in 0.5s => 200 px/s; EMA(0.5) => 300 px/s
        tracker.recordScrollSample(
          pixelsDelta: 100.0,
          elapsed: const Duration(milliseconds: 500),
        );
        expect(tracker.scrollSpeedPxPerSec, closeTo(300.0, 0.001));

        // Zero elapsed duration and NaN/Infinity are safely ignored
        tracker.recordScrollSample(pixelsDelta: 500.0, elapsed: Duration.zero);
        tracker.recordScrollVelocity(double.nan);
        tracker.recordScrollVelocity(double.infinity);
        expect(tracker.scrollSpeedPxPerSec, closeTo(300.0, 0.001));
      },
    );

    test('startNewSession clears session signals but keeps weekend config', () {
      tracker.configureWeekendDays(const <int>{
        DateTime.friday,
        DateTime.saturday,
      });
      tracker.recordNavigation(currentScreen: '/home');
      tracker.recordNavigation(currentScreen: '/cart');
      tracker.recordScrollVelocity(500.0);

      tracker.startNewSession();

      expect(tracker.currentScreen, isNull);
      expect(tracker.previousScreen, isNull);
      expect(tracker.sessionDepth, 0);
      expect(tracker.scrollSpeedPxPerSec, 0.0);
      expect(
        tracker.weekendDays,
        equals(const <int>{DateTime.friday, DateTime.saturday}),
      );
    });

    test('UserContext.autoDetect pulls live signals from tracker', () {
      tracker.configureWeekendDays(const <int>{
        DateTime.friday,
        DateTime.saturday,
      });
      tracker.recordNavigation(currentScreen: '/home');
      tracker.recordNavigation(currentScreen: '/wallet');
      tracker.recordScrollVelocity(450.0);

      // Friday, Dec 18, 2026 at 09:00
      final fridayMorning = DateTime(2026, 12, 18, 9);
      final ctx = UserContext.autoDetect(now: fridayMorning, tracker: tracker);

      expect(ctx.timeOfDay, TimeOfDayBucket.morning);
      expect(ctx.isWeekend, isTrue);
      expect(ctx.previousScreen, '/home');
      expect(ctx.sessionDepth, 2);
      expect(ctx.scrollSpeedPxPerSec, closeTo(450.0, 0.001));

      // Explicit overrides still take precedence over tracker
      final overridden = UserContext.autoDetect(
        now: fridayMorning,
        tracker: tracker,
        previousScreen: '/override',
        sessionDepth: 99,
        scrollSpeedPxPerSec: 10.0,
      );
      expect(overridden.previousScreen, '/override');
      expect(overridden.sessionDepth, 99);
      expect(overridden.scrollSpeedPxPerSec, 10.0);
    });
  });
}
