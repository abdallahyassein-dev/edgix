import 'dart:math' as math;

/// UX-safe Epsilon-Greedy exploration wrapper for on-device card ordering.
///
/// With probability [explorationRate] (default `0.10`), performs a single
/// gentle swap promoting one non-top movable candidate into position `0`,
/// enabling discovery of shifting user habits without scrambling the whole UI.
class EpsilonGreedyExplorer {
  /// Creates an [EpsilonGreedyExplorer].
  ///
  /// Inject a seeded [random] in tests and simulations for full determinism.
  EpsilonGreedyExplorer({this.explorationRate = 0.10, math.Random? random})
      : _random = random ?? math.Random() {
    if (!explorationRate.isFinite ||
        explorationRate < 0.0 ||
        explorationRate > 1.0) {
      throw ArgumentError.value(
        explorationRate,
        'explorationRate',
        'must be finite and between 0.0 and 1.0',
      );
    }
  }

  /// Probability of triggering an exploration swap (`0.0..1.0`).
  final double explorationRate;

  final math.Random _random;

  /// Returns either [rankedMovableIds] unchanged (exploitation) or a copy with
  /// one randomly selected non-top item swapped into index `0` (exploration).
  List<String> maybeExplore(List<String> rankedMovableIds) {
    final n = rankedMovableIds.length;
    if (n <= 1 || explorationRate == 0.0) {
      return rankedMovableIds;
    }
    if (_random.nextDouble() >= explorationRate) {
      return rankedMovableIds;
    }

    // Gentle single-card swap: promote one non-top candidate to index 0.
    final exploreIndex = 1 + _random.nextInt(n - 1);
    final copy = List<String>.of(rankedMovableIds, growable: false);
    final top = copy[0];
    copy[0] = copy[exploreIndex];
    copy[exploreIndex] = top;
    return copy;
  }
}
