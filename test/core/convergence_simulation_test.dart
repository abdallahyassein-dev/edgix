import 'dart:math' as math;

import 'package:edgix/edgix_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('T-08: 1,000-Session Convergence, Non-Stationarity & Performance', () {
    test(
        'converges over 1,000 sessions, beats staticControl on Top-3 Hit Rate, and stays < 10ms',
        () async {
      final rng = math.Random(2026);
      final adaptiveLatencies = <double>[];

      var simTime = DateTime(2026, 12, 1, 8);
      final adaptiveEngine = EdgixEngine(
        config: EdgixConfig(
          mode: EdgixMode.adaptive,
          explorationRate: 0.10,
          linUcbAlpha: 0.4,
          linUcbLambda: 1.0,
          discountGamma: 0.98,
          minSessionsBeforeReorder: 3,
          onTelemetryEvent: (e) {
            if (e.name == EdgixTelemetryEvent.rankingLatencyEventName) {
              adaptiveLatencies.add(e.latencyMs!);
            }
          },
        ),
        clock: () => simTime,
        random: math.Random(42),
      );

      final staticEngine = EdgixEngine(
        config: const EdgixConfig(
          mode: EdgixMode.staticControl,
          minSessionsBeforeReorder: 3,
        ),
        clock: () => simTime,
        random: math.Random(42),
      );

      await adaptiveEngine.initialize();
      await staticEngine.initialize();

      // Static order buries the user's 3 contextual targets at indices 3, 4, 5.
      // 'wallet' is pinned at index 0.
      const candidates = [
        'wallet',
        'support',
        'settings',
        'expenses',
        'offers',
        'coffee',
      ];
      const pinned = ['wallet'];

      var earlyAdaptiveTop3 = 0;
      var lateAdaptiveTop3 = 0;
      var lateAdaptiveTopNonPinned = 0;
      var totalAdaptiveTop3 = 0;
      var totalStaticTop3 = 0;

      const totalSessions = 1000;

      for (var session = 0; session < totalSessions; session++) {
        // Rotate across morning / afternoon / evening personas
        final bucket = session % 3;
        final int hour;
        final String targetCard;
        if (bucket == 0) {
          hour = 8 + rng.nextInt(3); // 08:00 - 10:00 -> coffee
          targetCard = 'coffee';
        } else if (bucket == 1) {
          hour = 13 + rng.nextInt(3); // 13:00 - 15:00 -> expenses
          targetCard = 'expenses';
        } else {
          hour = 19 + rng.nextInt(3); // 19:00 - 21:00 -> offers
          targetCard = 'offers';
        }

        simTime = DateTime(2026, 12, 1 + (session ~/ 6), hour);
        final ctx = UserContext.autoDetect(
          now: simTime,
          scrollSpeedPxPerSec: 300.0 + rng.nextDouble() * 500.0,
          sessionDepth: 1 + (session % 5),
        );
        final vec = adaptiveEngine.encoder.encode(ctx);

        final adaptiveOrder = await adaptiveEngine.rankSlot(
          slotId: 'home_quick_actions',
          contextVector: vec,
          candidateIds: candidates,
          pinnedIds: pinned,
        );
        final staticOrder = await staticEngine.rankSlot(
          slotId: 'home_quick_actions',
          contextVector: vec,
          candidateIds: candidates,
          pinnedIds: pinned,
        );

        // Guardrail check: pinned item must NEVER move in any of the 1,000 sessions
        expect(adaptiveOrder[0], 'wallet');
        expect(staticOrder[0], 'wallet');

        final adaptivePos = adaptiveOrder.indexOf(targetCard);
        final staticPos = staticOrder.indexOf(targetCard);

        if (adaptivePos <= 2) {
          totalAdaptiveTop3 += 1;
          if (session < 50) {
            earlyAdaptiveTop3 += 1;
          }
          if (session >= 800) {
            lateAdaptiveTop3 += 1;
          }
        }
        if (session >= 800 && adaptivePos == 1) {
          lateAdaptiveTopNonPinned += 1;
        }
        if (staticPos <= 2) {
          totalStaticTop3 += 1;
        }

        // Simulate realistic user feedback:
        // Fast tap on target card; occasional quick-back if wrong card is at pos 1
        final timeToTapMs = 400 + (adaptivePos * 350);
        await adaptiveEngine.recordTap(
          slotId: 'home_quick_actions',
          itemId: targetCard,
          contextVector: vec,
          timeToTapMs: timeToTapMs,
          position: adaptivePos,
        );

        final topMovable = adaptiveOrder[1];
        if (topMovable != targetCard) {
          if (rng.nextDouble() < 0.25) {
            await adaptiveEngine.recordQuickBack(
              slotId: 'home_quick_actions',
              itemId: topMovable,
              contextVector: vec,
              dwellTimeMs: 1100,
              position: 1,
            );
          } else {
            await adaptiveEngine.recordIgnore(
              slotId: 'home_quick_actions',
              itemId: topMovable,
              contextVector: vec,
            );
          }
        }
      }

      // 1. Convergence: late Top-3 hit rate >= 85% and late Top-1 (first movable) >= 80%
      final lateTop3Rate = lateAdaptiveTop3 / 200.0;
      final lateTop1Rate = lateAdaptiveTopNonPinned / 200.0;
      final earlyTop3Rate = earlyAdaptiveTop3 / 50.0;
      final overallAdaptiveTop3Rate = totalAdaptiveTop3 / totalSessions;
      final overallStaticTop3Rate = totalStaticTop3 / totalSessions;

      expect(lateTop3Rate, greaterThanOrEqualTo(0.85));
      expect(lateTop1Rate, greaterThanOrEqualTo(0.80));
      expect(lateTop3Rate, greaterThan(earlyTop3Rate));

      // 2. A/B Lift: adaptive vastly outperforms staticControl (0% Top-3 here)
      expect(overallStaticTop3Rate, equals(0.0));
      expect(overallAdaptiveTop3Rate, greaterThanOrEqualTo(0.80));

      // 3. Performance KPI: average ranking latency << 10ms
      expect(adaptiveLatencies.length, totalSessions);
      final avgLatencyMs =
          adaptiveLatencies.reduce((a, b) => a + b) / adaptiveLatencies.length;
      expect(avgLatencyMs, lessThan(2.0));

      await adaptiveEngine.dispose();
      await staticEngine.dispose();
    });

    test(
        'Discounted LinUCB adapts cleanly to a mid-journey habit shift across 1,000 sessions',
        () async {
      var simTime = DateTime(2026, 12, 1, 8);
      final engine = EdgixEngine(
        config: const EdgixConfig(
          explorationRate: 0.10,
          linUcbAlpha: 0.3,
          linUcbLambda: 1.0,
          discountGamma: 0.95,
          minSessionsBeforeReorder: 3,
        ),
        clock: () => simTime,
        random: math.Random(7),
      );
      await engine.initialize();

      const candidates = ['offers', 'expenses', 'coffee', 'groceries'];
      var phase1CoffeeTop = 0;
      var phase2GroceriesTop = 0;

      for (var session = 0; session < 1000; session++) {
        simTime = DateTime(2026, 12, 1 + (session ~/ 4), 8);
        final vec = UserContext.autoDetect(now: simTime).toFeatureVector();
        final target = session < 500 ? 'coffee' : 'groceries';

        final order = await engine.rankSlot(
          slotId: 'morning_slot',
          contextVector: vec,
          candidateIds: candidates,
        );

        if (session >= 300 && session < 500 && order.first == 'coffee') {
          phase1CoffeeTop += 1;
        }
        if (session >= 700 && session < 1000 && order.first == 'groceries') {
          phase2GroceriesTop += 1;
        }

        await engine.recordTap(
          slotId: 'morning_slot',
          itemId: target,
          contextVector: vec,
          timeToTapMs: 450,
          position: order.indexOf(target),
        );
        if (order.first != target) {
          await engine.recordIgnore(
            slotId: 'morning_slot',
            itemId: order.first,
            contextVector: vec,
          );
        }
      }

      // Phase 1 converged to 'coffee' (>= 80% in sessions 300..499)
      expect(phase1CoffeeTop / 200.0, greaterThanOrEqualTo(0.80));
      // Phase 2 forgot old habit and converged to 'groceries' (>= 80% in sessions 700..999)
      expect(phase2GroceriesTop / 300.0, greaterThanOrEqualTo(0.80));

      // Verify zero NaN/Infinity in all arm weights after 1,000 discounted updates
      for (final id in candidates) {
        final weights = await engine.getArmWeights('morning_slot', id);
        expect(weights, isNotNull);
        expect(weights!.every((w) => w.isFinite), isTrue);
      }

      await engine.dispose();
    });

    test(
        'completes 1,000 full encode + rank + update cycles (10 arms, d=12) well under 2s total',
        () async {
      final now = DateTime(2026, 12, 18, 9);
      final engine = EdgixEngine(
        config: const EdgixConfig(
          explorationRate: 0.10,
          minSessionsBeforeReorder: 0,
        ),
        clock: () => now,
        random: math.Random(101),
      );
      await engine.initialize();

      final candidates = List<String>.generate(10, (i) => 'card_$i');
      final ctx = UserContext.autoDetect(
        now: now,
        scrollSpeedPxPerSec: 650.0,
        previousScreen: '/home',
        sessionDepth: 3,
      );

      final stopwatch = Stopwatch()..start();
      for (var i = 0; i < 1000; i++) {
        final order = await engine.rankSlotForContext(
          slotId: 'perf_slot',
          context: ctx,
          candidateIds: candidates,
        );
        await engine.recordTap(
          slotId: 'perf_slot',
          itemId: order.first,
          contextVector: engine.encoder.encode(ctx),
          timeToTapMs: 500,
          position: 0,
        );
      }
      stopwatch.stop();

      // < 2000ms for 1,000 full sessions => < 2ms per full encode+rank+update cycle
      expect(stopwatch.elapsedMilliseconds, lessThan(2000));

      await engine.dispose();
    });
  });
}
