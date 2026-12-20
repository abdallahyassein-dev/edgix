import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edgix/edgix_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LinUcbPolicy validation & cold start', () {
    test('validates hyperparameters at runtime with ArgumentError', () {
      expect(() => LinUcbPolicy(dimension: 0), throwsArgumentError);
      expect(
        () => LinUcbPolicy(dimension: 4, alpha: -0.1),
        throwsArgumentError,
      );
      expect(
        () => LinUcbPolicy(dimension: 4, lambda: 0.0),
        throwsArgumentError,
      );
      expect(() => LinUcbPolicy(dimension: 4, gamma: 0.0), throwsArgumentError);
      expect(() => LinUcbPolicy(dimension: 4, gamma: 1.1), throwsArgumentError);
    });

    test(
      'preserves deterministic candidate order on cold-start exact ties',
      () {
        final policy = LinUcbPolicy(dimension: 4, alpha: 0.5, lambda: 1.0);
        final x = Float64List.fromList([1.0, 0.0, 1.0, 0.0]);
        const candidates = ['wallet', 'coffee', 'offers', 'expenses'];

        final ranked = policy.rank(contextVector: x, candidateIds: candidates);
        expect(ranked, equals(candidates));
      },
    );

    test('Warm Prior (initialBiasPrior) gently favors higher-prior items', () {
      final policy = LinUcbPolicy(dimension: 4, alpha: 0.5, lambda: 1.0);
      policy.ensureArm('coffee', initialBiasPrior: 0.20);
      policy.ensureArm('offers', initialBiasPrior: 0.05);
      policy.ensureArm('expenses', initialBiasPrior: 0.10);

      final x = Float64List.fromList([1.0, 0.0, 0.0, 0.0]);
      final ranked = policy.rank(
        contextVector: x,
        candidateIds: const ['offers', 'expenses', 'coffee'],
      );

      expect(ranked, equals(const ['coffee', 'expenses', 'offers']));
    });
  });

  group('LinUcbPolicy exact numerical accuracy', () {
    test('matches exact closed-form A_inv, theta, and UCB score for d=4, lambda=1.0', () {
      final policy = LinUcbPolicy(
        dimension: 4,
        alpha: 0.5,
        lambda: 1.0,
        gamma: 1.0, // Standard LinUCB for closed-form check
      );
      final x = Float64List.fromList([1.0, 0.0, 1.0, 0.0]);
      final now = DateTime(2026, 12, 18, 20);

      // Cold-start score: theta=0, x^T I x = 2 -> 0 + 0.5 * sqrt(2)
      expect(
        policy.score(itemId: 'card_a', contextVector: x),
        closeTo(0.5 * math.sqrt(2.0), 1e-9),
      );

      // --- Round 1: r = 1.0 ---
      policy.update(itemId: 'card_a', contextVector: x, reward: 1.0);
      expect(policy.pullCount('card_a'), 1);

      final state1 = policy.exportArmState(
        slotId: 'home',
        itemId: 'card_a',
        updatedAt: now,
      );
      expect(state1.aInverse[0], closeTo(2.0 / 3.0, 1e-9));
      expect(state1.aInverse[10], closeTo(2.0 / 3.0, 1e-9));
      expect(state1.aInverse[2], closeTo(-1.0 / 3.0, 1e-9));
      expect(state1.aInverse[8], closeTo(-1.0 / 3.0, 1e-9));

      final theta1 = policy.getWeights('card_a');
      expect(theta1[0], closeTo(1.0 / 3.0, 1e-9));
      expect(theta1[2], closeTo(1.0 / 3.0, 1e-9));
      expect(theta1[1], closeTo(0.0, 1e-9));
      expect(theta1[3], closeTo(0.0, 1e-9));

      // --- Round 2: r = 1.0, same x ---
      policy.update(itemId: 'card_a', contextVector: x, reward: 1.0);
      expect(policy.pullCount('card_a'), 2);

      final state2 = policy.exportArmState(
        slotId: 'home',
        itemId: 'card_a',
        updatedAt: now,
      );
      expect(state2.aInverse[0], closeTo(0.6, 1e-9));
      expect(state2.aInverse[10], closeTo(0.6, 1e-9));
      expect(state2.aInverse[2], closeTo(-0.4, 1e-9));
      expect(state2.aInverse[8], closeTo(-0.4, 1e-9));

      final theta2 = policy.getWeights('card_a');
      expect(theta2[0], closeTo(0.4, 1e-9));
      expect(theta2[2], closeTo(0.4, 1e-9));

      // UCB after round 2:
      // mean = x^T theta2 = 0.8
      // variance = x^T A_inv2 x = (0.6 - 0.4) + (-0.4 + 0.6) = 0.4
      // score = 0.8 + 0.5 * sqrt(0.4)
      expect(
        policy.score(itemId: 'card_a', contextVector: x),
        closeTo(0.8 + 0.5 * math.sqrt(0.4), 1e-9),
      );
    });
  });

  group('LinUcbPolicy contextual personalization & Discounted forgetting', () {
    test(
      'learns context-specific preferences (morning coffee vs evening offers)',
      () {
        final policy = LinUcbPolicy(
          dimension: 12,
          alpha: 0.3,
          lambda: 1.0,
          gamma: 0.95,
        );

        final morning = UserContext.autoDetect(now: DateTime(2026, 12, 18, 8))
            .toFeatureVector();
        final evening = UserContext.autoDetect(now: DateTime(2026, 12, 18, 20))
            .toFeatureVector();

        for (var i = 0; i < 15; i++) {
          policy.update(itemId: 'coffee', contextVector: morning, reward: 1.0);
          policy.update(itemId: 'offers', contextVector: morning, reward: 0.0);

          policy.update(itemId: 'offers', contextVector: evening, reward: 1.0);
          policy.update(itemId: 'coffee', contextVector: evening, reward: 0.0);
        }

        const candidates = ['expenses', 'offers', 'coffee'];
        expect(
          policy.rank(contextVector: morning, candidateIds: candidates).first,
          'coffee',
        );
        expect(
          policy.rank(contextVector: evening, candidateIds: candidates).first,
          'offers',
        );
      },
    );

    test('Discounted LinUCB (gamma=0.90) adapts quickly when user habits shift', () {
      final policy = LinUcbPolicy(
        dimension: 4,
        alpha: 0.2,
        lambda: 1.0,
        gamma: 0.90,
      );
      final x = Float64List.fromList([1.0, 1.0, 0.0, 0.0]);

      // Phase 1: user prefers old_habit for 30 rounds
      for (var i = 0; i < 30; i++) {
        policy.update(itemId: 'old_habit', contextVector: x, reward: 1.0);
        policy.update(itemId: 'new_habit', contextVector: x, reward: 0.0);
      }
      expect(
        policy
            .rank(
              contextVector: x,
              candidateIds: const ['old_habit', 'new_habit'],
            )
            .first,
        'old_habit',
      );

      // Phase 2: habit flips — user stops clicking old_habit and taps new_habit
      for (var i = 0; i < 20; i++) {
        policy.update(itemId: 'old_habit', contextVector: x, reward: 0.0);
        policy.update(itemId: 'new_habit', contextVector: x, reward: 1.0);
      }
      expect(
        policy
            .rank(
              contextVector: x,
              candidateIds: const ['old_habit', 'new_habit'],
            )
            .first,
        'new_habit',
      );
    });

    test(
      'round-trips arm states cleanly via exportArmState and loadArmStates',
      () {
        final policy1 = LinUcbPolicy(dimension: 4, alpha: 0.5, lambda: 1.0);
        final x = Float64List.fromList([1.0, 0.5, -0.5, 0.0]);
        final now = DateTime(2026, 12, 18, 21);

        policy1.update(itemId: 'coffee', contextVector: x, reward: 0.9);
        policy1.update(itemId: 'offers', contextVector: x, reward: 0.2);

        final exported = [
          policy1.exportArmState(
            slotId: 'home',
            itemId: 'coffee',
            updatedAt: now,
          ),
          policy1.exportArmState(
            slotId: 'home',
            itemId: 'offers',
            updatedAt: now,
          ),
        ];

        final policy2 = LinUcbPolicy(dimension: 4, alpha: 0.5, lambda: 1.0);
        policy2.loadArmStates(exported);

        expect(
          policy2.score(itemId: 'coffee', contextVector: x),
          closeTo(policy1.score(itemId: 'coffee', contextVector: x), 1e-12),
        );
        expect(
          policy2.score(itemId: 'offers', contextVector: x),
          closeTo(policy1.score(itemId: 'offers', contextVector: x), 1e-12),
        );
        expect(policy2.pullCount('coffee'), 1);
        expect(policy2.pullCount('offers'), 1);
      },
    );

    test(
      'ranks 10 candidates (d=12) well under the 10ms on-device latency KPI',
      () {
        final policy = LinUcbPolicy(dimension: 12, alpha: 0.5, lambda: 1.0);
        final x = UserContext.autoDetect(now: DateTime(2026, 12, 18, 9))
            .toFeatureVector();
        final candidates = List<String>.generate(10, (i) => 'card_$i');

        // Warm up arms
        for (final id in candidates) {
          policy.update(itemId: id, contextVector: x, reward: 0.5);
        }

        final stopwatch = Stopwatch()..start();
        for (var i = 0; i < 1000; i++) {
          policy.rank(contextVector: x, candidateIds: candidates);
        }
        stopwatch.stop();

        // 1,000 rankings in < 200ms => < 0.2ms per ranking (50x faster than 10ms KPI)
        expect(stopwatch.elapsedMilliseconds, lessThan(200));
      },
    );
  });
}
