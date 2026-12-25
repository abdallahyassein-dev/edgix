import 'dart:math' as math;
import 'dart:typed_data';

import '../math/matrix_ops.dart';
import '../models/arm_model_state.dart';
import 'bandit_policy.dart';

class _MutableArmState {
  _MutableArmState({required this.aInv, required this.b, this.pullCount = 0});

  final Float64List aInv;
  final Float64List b;
  int pullCount;
}

/// Pure-Dart **Discounted LinUCB** implementation of [BanditPolicy].
///
/// Decouples UCB scoring (`dot(theta, x) + alpha * sqrt(max(0, x^T A^-1 x))`)
/// from [MatrixOps] (zero-allocation $O(d^2)$ Sherman-Morrison updates) and
/// from local storage ([loadArmStates] / [exportArmState]).
///
/// Contains zero Flutter imports and zero direct `DateTime.now()` calls so
/// offline 1,000-session simulations run deterministically in milliseconds.
class LinUcbPolicy implements BanditPolicy {
  /// Creates a [LinUcbPolicy] with explicit hyperparameters.
  ///
  /// Throws [ArgumentError] at runtime if any hyperparameter is invalid.
  LinUcbPolicy({
    required this.dimension,
    this.alpha = 0.5,
    this.lambda = 1.0,
    this.gamma = 0.95,
    this.capDiagonalAtPrior = true,
  })  : _scratchV = Float64List(dimension > 0 ? dimension : 1),
        _scratchTheta = Float64List(dimension > 0 ? dimension : 1) {
    if (dimension <= 0) {
      throw ArgumentError.value(
        dimension,
        'dimension',
        'must be strictly positive',
      );
    }
    if (!alpha.isFinite || alpha < 0.0) {
      throw ArgumentError.value(
        alpha,
        'alpha',
        'must be finite and non-negative',
      );
    }
    if (!lambda.isFinite || lambda <= 0.0) {
      throw ArgumentError.value(
        lambda,
        'lambda',
        'must be finite and strictly positive',
      );
    }
    if (!gamma.isFinite || gamma <= 0.0 || gamma > 1.0) {
      throw ArgumentError.value(
        gamma,
        'gamma',
        'must be finite and in (0.0, 1.0]',
      );
    }
  }

  /// Fixed context feature vector dimension ($d$).
  final int dimension;

  /// Exploration weight (`alpha >= 0`). Higher values favor uncertain arms.
  final double alpha;

  /// Ridge regularization prior (`lambda > 0`). Cold-start arms initialize
  /// with $A^{-1} = \frac{1}{\lambda} I_d$.
  final double lambda;

  /// Discount factor (`gamma` in `(0.0, 1.0]`) for forgetting stale habits.
  /// Set to `1.0` for standard undiscounted LinUCB.
  final double gamma;

  /// When `true` (default), caps diagonal entries of $A^{-1}$ at `1 / lambda`
  /// during discounting to guarantee numerical stability over long lifetimes.
  final bool capDiagonalAtPrior;

  final Map<String, _MutableArmState> _arms = <String, _MutableArmState>{};

  // Pre-allocated scratch buffers reused across all score/rank/update calls.
  final Float64List _scratchV;
  final Float64List _scratchTheta;

  /// Returns the number of tracked arms currently in memory.
  int get armCount => _arms.length;

  /// Returns the total reward updates applied to [itemId] (`0` if unseen).
  int pullCount(String itemId) => _arms[itemId]?.pullCount ?? 0;

  /// Ensures [itemId] exists in the policy, initializing it with
  /// $A^{-1} = \frac{1}{\lambda} I_d$ and optional [initialBiasPrior] on `b[0]`
  /// if not already present.
  void ensureArm(String itemId, {double initialBiasPrior = 0.0}) {
    if (_arms.containsKey(itemId)) {
      return;
    }
    if (!initialBiasPrior.isFinite) {
      throw ArgumentError.value(
        initialBiasPrior,
        'initialBiasPrior',
        'must be finite',
      );
    }
    _arms[itemId] = _createInitialArm(initialBiasPrior: initialBiasPrior);
  }

  /// Hydrates arms from persisted [ArmModelState] snapshots (e.g. loaded from
  /// `StorageAdapter.getSlotArmStates`).
  void loadArmStates(Iterable<ArmModelState> states) {
    for (final state in states) {
      if (state.dimension != dimension) {
        throw ArgumentError(
          'ArmModelState dimension (${state.dimension}) for "${state.itemId}" '
          'does not match policy dimension ($dimension).',
        );
      }
      _arms[state.itemId] = _MutableArmState(
        aInv: Float64List.fromList(state.aInverse),
        b: Float64List.fromList(state.bVector),
        pullCount: state.pullCount,
      );
    }
  }

  /// Exports an immutable [ArmModelState] snapshot for [itemId] ready for
  /// local persistence. [updatedAt] must be injected by the caller.
  ArmModelState exportArmState({
    required String slotId,
    required String itemId,
    required DateTime updatedAt,
  }) {
    final arm = _getOrCreateArm(itemId);
    return ArmModelState(
      slotId: slotId,
      itemId: itemId,
      dimension: dimension,
      aInverse: arm.aInv,
      bVector: arm.b,
      pullCount: arm.pullCount,
      updatedAt: updatedAt,
    );
  }

  /// Computes and returns the current linear weight vector $\theta = A^{-1} b$
  /// for [itemId] as an unmodifiable [Float64List] snapshot.
  Float64List getWeights(String itemId) {
    final arm = _getOrCreateArm(itemId);
    final theta = Float64List(dimension);
    MatrixOps.matVecMul(arm.aInv, arm.b, dimension, theta);
    return theta.asUnmodifiableView();
  }

  @override
  double score({required String itemId, required Float64List contextVector}) {
    MatrixOps.validateVector(contextVector, dimension, name: 'contextVector');
    return _scoreUnchecked(itemId, contextVector);
  }

  double _scoreUnchecked(String itemId, Float64List x) {
    final arm = _getOrCreateArm(itemId);

    // theta = A_inv * b  (in-place into _scratchTheta)
    MatrixOps.matVecMul(arm.aInv, arm.b, dimension, _scratchTheta);
    final expectedReward = MatrixOps.dot(_scratchTheta, x);

    // variance = x^T * A_inv * x  (guarded against tiny negative float drift)
    final rawVariance = MatrixOps.quadraticForm(
      arm.aInv,
      x,
      dimension,
      _scratchV,
    );
    final safeVariance = rawVariance > 0.0 ? rawVariance : 0.0;
    final uncertainty = math.sqrt(safeVariance);

    return expectedReward + (alpha * uncertainty);
  }

  @override
  List<String> rank({
    required Float64List contextVector,
    required List<String> candidateIds,
  }) {
    MatrixOps.validateVector(contextVector, dimension, name: 'contextVector');
    if (candidateIds.length <= 1) {
      return List<String>.of(candidateIds, growable: false);
    }

    final n = candidateIds.length;
    final scores = Float64List(n);
    final indices = List<int>.generate(n, (i) => i, growable: false);

    for (var i = 0; i < n; i++) {
      scores[i] = _scoreUnchecked(candidateIds[i], contextVector);
    }

    // Sort descending by UCB score; break exact ties deterministically by
    // original input index to protect cold-start stability.
    indices.sort((a, b) {
      final diff = scores[b] - scores[a];
      if (diff.abs() <= 1e-12) {
        return a.compareTo(b);
      }
      return diff > 0 ? 1 : -1;
    });

    return List<String>.generate(
      n,
      (i) => candidateIds[indices[i]],
      growable: false,
    );
  }

  @override
  void update({
    required String itemId,
    required Float64List contextVector,
    required double reward,
  }) {
    final arm = _getOrCreateArm(itemId);
    final updated = MatrixOps.shermanMorrisonUpdate(
      aInv: arm.aInv,
      b: arm.b,
      x: contextVector,
      reward: reward,
      d: dimension,
      scratchV: _scratchV,
      gamma: gamma,
      maxDiagonal: capDiagonalAtPrior ? (1.0 / lambda) : null,
    );
    if (updated) {
      arm.pullCount += 1;
    }
  }

  /// Removes learned state for [itemId].
  void resetArm(String itemId) {
    _arms.remove(itemId);
  }

  /// Clears all learned arm states in memory.
  void resetAll() {
    _arms.clear();
  }

  _MutableArmState _getOrCreateArm(String itemId) {
    return _arms.putIfAbsent(itemId, _createInitialArm);
  }

  _MutableArmState _createInitialArm({double initialBiasPrior = 0.0}) {
    final diagonalPrior = 1.0 / lambda;
    final aInv = Float64List(dimension * dimension);
    for (var i = 0; i < dimension; i++) {
      aInv[i * dimension + i] = diagonalPrior;
    }
    final b = Float64List(dimension);
    b[0] = initialBiasPrior;
    return _MutableArmState(aInv: aInv, b: b);
  }
}
