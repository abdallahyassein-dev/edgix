import 'dart:typed_data';

/// Contract for on-device Contextual Multi-Armed Bandit ranking policies
/// (e.g., LinUCB or Linear Thompson Sampling).
///
/// Decoupled from local storage and UI widgets so scoring strategies can be
/// swapped without changing arm persistence or matrix update math.
abstract class BanditPolicy {
  /// Computes the expected utility / selection score for [itemId] under
  /// [contextVector].
  double score({required String itemId, required Float64List contextVector});

  /// Ranks [candidateIds] in descending order of expected utility given
  /// the numerical [contextVector].
  ///
  /// Must preserve deterministic order on exact ties (cold start) and execute
  /// on-device in under 10ms.
  List<String> rank({
    required Float64List contextVector,
    required List<String> candidateIds,
  });

  /// Updates the internal model parameters for [itemId] after observing
  /// [reward] under [contextVector].
  void update({
    required String itemId,
    required Float64List contextVector,
    required double reward,
  });
}
