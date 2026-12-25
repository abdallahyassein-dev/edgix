import '../models/interaction_event.dart';

/// Pure-Dart reward shaping function translating user interactions into
/// bounded scalar rewards for Contextual Bandit updates:
/// - **Fast tap** (`<= fastTapThresholdMs`): [maxTapReward] (`+1.0`).
/// - **Slower tap**: smooth linear decay down to [minTapReward] (`+0.25`).
/// - **Ignore**: mild negative reward [ignorePenalty] (`-0.15`).
/// - **Quick-back / Undo**: stronger negative reward [undoOrBackPenalty] (`-0.50`).
class RewardCalculator {
  /// Creates a [RewardCalculator] with configurable reward bounds.
  const RewardCalculator({
    this.maxTapReward = 1.0,
    this.minTapReward = 0.25,
    this.fastTapThresholdMs = 1000,
    this.slowTapThresholdMs = 10000,
    this.ignorePenalty = -0.15,
    this.undoOrBackPenalty = -0.50,
  })  : assert(
          maxTapReward >= minTapReward,
          'maxTapReward must be >= minTapReward',
        ),
        assert(minTapReward >= 0.0, 'minTapReward must be non-negative'),
        assert(
          fastTapThresholdMs >= 0,
          'fastTapThresholdMs must be non-negative',
        ),
        assert(
          slowTapThresholdMs > fastTapThresholdMs,
          'slowTapThresholdMs must be > fastTapThresholdMs',
        ),
        assert(ignorePenalty <= 0.0, 'ignorePenalty must be non-positive'),
        assert(
          undoOrBackPenalty <= 0.0,
          'undoOrBackPenalty must be non-positive',
        );

  /// Reward for an immediate, decisive tap (`<= fastTapThresholdMs`).
  final double maxTapReward;

  /// Floor reward for a slow tap (`>= slowTapThresholdMs`).
  final double minTapReward;

  /// Milliseconds below which a tap receives full [maxTapReward].
  final int fastTapThresholdMs;

  /// Milliseconds at or above which a tap decays to [minTapReward].
  final int slowTapThresholdMs;

  /// Negative reward applied when a shown item is ignored.
  final double ignorePenalty;

  /// Negative reward applied when a user taps a card and immediately returns
  /// (`quick_back` / `undoOrBack`).
  final double undoOrBackPenalty;

  /// Computes a positive scalar reward for a tap based on [timeToTapMs].
  double forTap({int? timeToTapMs}) {
    if (timeToTapMs == null || timeToTapMs <= fastTapThresholdMs) {
      return maxTapReward;
    }
    if (timeToTapMs >= slowTapThresholdMs) {
      return minTapReward;
    }
    final progress = (timeToTapMs - fastTapThresholdMs) /
        (slowTapThresholdMs - fastTapThresholdMs);
    return maxTapReward - (progress * (maxTapReward - minTapReward));
  }

  /// Returns the negative reward for an ignored item.
  double forIgnore() => ignorePenalty;

  /// Returns the negative reward for a `quick_back` or undo action.
  double forUndoOrBack({int? dwellTimeMs}) => undoOrBackPenalty;

  /// Dispatches reward computation for any [InteractionType].
  double compute({
    required InteractionType type,
    int? timeToTapMs,
    int? dwellTimeMs,
  }) {
    switch (type) {
      case InteractionType.tap:
        return forTap(timeToTapMs: timeToTapMs);
      case InteractionType.ignore:
        return forIgnore();
      case InteractionType.undoOrBack:
        return forUndoOrBack(dwellTimeMs: dwellTimeMs);
      case InteractionType.impression:
        return 0.0;
    }
  }
}
