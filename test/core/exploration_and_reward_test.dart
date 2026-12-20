import 'dart:math' as math;

import 'package:edgix/edgix_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EpsilonGreedyExplorer (T-06)', () {
    test('never alters order when explorationRate is 0.0', () {
      final explorer = EpsilonGreedyExplorer(
        explorationRate: 0.0,
        random: math.Random(42),
      );
      const ranked = ['a', 'b', 'c', 'd'];

      for (var i = 0; i < 50; i++) {
        expect(explorer.maybeExplore(ranked), equals(ranked));
      }
    });

    test('performs a gentle single-item swap when exploration triggers', () {
      final explorer = EpsilonGreedyExplorer(
        explorationRate: 1.0,
        random: math.Random(7),
      );
      const ranked = ['a', 'b', 'c', 'd'];

      final explored = explorer.maybeExplore(ranked);
      expect(explored.first, isNot('a'));
      expect(explored.toSet(), equals(ranked.toSet()));

      // Exactly 2 positions differ (index 0 and the swapped candidate)
      var diffs = 0;
      for (var i = 0; i < ranked.length; i++) {
        if (explored[i] != ranked[i]) {
          diffs += 1;
        }
      }
      expect(diffs, 2);
    });

    test('explores approximately 10% of sessions over 1,000 trials', () {
      final explorer = EpsilonGreedyExplorer(
        explorationRate: 0.10,
        random: math.Random(12345),
      );
      const ranked = ['a', 'b', 'c', 'd'];

      var explorationCount = 0;
      for (var i = 0; i < 1000; i++) {
        if (explorer.maybeExplore(ranked).first != 'a') {
          explorationCount += 1;
        }
      }
      expect(explorationCount, inInclusiveRange(70, 130));
    });

    test(
      'EdgixEngine respects pinnedIds even when explorationRate is 1.0',
      () async {
        final now = DateTime(2026, 12, 18, 9);
        final engine = EdgixEngine(
          config: const EdgixConfig(
            explorationRate: 1.0,
            minSessionsBeforeReorder: 0,
          ),
          clock: () => now,
          random: math.Random(99),
        );
        await engine.initialize();

        final vec = UserContext.autoDetect(now: now).toFeatureVector();
        const candidates = ['wallet', 'coffee', 'offers', 'expenses'];
        const pinned = ['wallet'];

        for (var i = 0; i < 20; i++) {
          final ranked = await engine.rankSlot(
            slotId: 'home',
            contextVector: vec,
            candidateIds: candidates,
            pinnedIds: pinned,
          );
          expect(ranked[0], 'wallet'); // Pinned item never moves
        }

        await engine.dispose();
      },
    );
  });

  group('RewardCalculator (T-07)', () {
    const calculator = RewardCalculator();

    test('computes smooth tap rewards and negative penalties', () {
      // Fast tap <= 1000ms -> maxTapReward (1.0)
      expect(calculator.forTap(timeToTapMs: 350), closeTo(1.0, 1e-9));
      expect(calculator.forTap(timeToTapMs: 1000), closeTo(1.0, 1e-9));

      // Midpoint (5500ms) -> 0.625
      expect(calculator.forTap(timeToTapMs: 5500), closeTo(0.625, 1e-9));

      // Slow tap >= 10000ms -> minTapReward (0.25)
      expect(calculator.forTap(timeToTapMs: 10000), closeTo(0.25, 1e-9));
      expect(calculator.forTap(timeToTapMs: 25000), closeTo(0.25, 1e-9));

      // Negative rewards
      expect(calculator.forIgnore(), closeTo(-0.15, 1e-9));
      expect(calculator.forUndoOrBack(dwellTimeMs: 1200), closeTo(-0.50, 1e-9));
      expect(calculator.compute(type: InteractionType.impression), 0.0);
    });

    test(
      'EdgixEngine recordTap and recordQuickBack shift ranking appropriately',
      () async {
        final now = DateTime(2026, 12, 18, 10);
        final engine = EdgixEngine(
          config: const EdgixConfig(
            explorationRate: 0.0,
            minSessionsBeforeReorder: 0,
            linUcbAlpha: 0.1,
          ),
          clock: () => now,
        );
        await engine.initialize();

        final vec = UserContext.autoDetect(now: now).toFeatureVector();
        const candidates = ['offers', 'coffee', 'expenses'];

        // Fast taps on 'coffee', quick-backs on 'offers', ignores on 'expenses'
        for (var i = 0; i < 6; i++) {
          await engine.recordTap(
            slotId: 'home',
            itemId: 'coffee',
            contextVector: vec,
            timeToTapMs: 400,
            position: 1,
          );
          await engine.recordQuickBack(
            slotId: 'home',
            itemId: 'offers',
            contextVector: vec,
            dwellTimeMs: 900,
            position: 0,
          );
          await engine.recordIgnore(
            slotId: 'home',
            itemId: 'expenses',
            contextVector: vec,
          );
        }

        final ranked = await engine.rankSlot(
          slotId: 'home',
          contextVector: vec,
          candidateIds: candidates,
        );

        // 'coffee' (+1.0) > 'expenses' (-0.15) > 'offers' (-0.50)
        expect(ranked, equals(const ['coffee', 'expenses', 'offers']));

        await engine.dispose();
      },
    );
  });
}
