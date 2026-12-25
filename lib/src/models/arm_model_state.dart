import 'dart:typed_data';

import '_collection_equals.dart';

/// Persisted on-device parameter state for a single Contextual Bandit arm
/// (`itemId`) within an [EdgixSlot] (`slotId`).
///
/// Backed by contiguous 1D [Float64List] buffers for zero-boxing matrix math:
/// - [aInverse]: the $d \times d$ inverse covariance matrix $A^{-1}$ stored in
///   flat row-major order (`index = row * dimension + col`).
/// - [bVector]: the $d$-dimensional reward-weighted context vector $b$.
class ArmModelState {
  /// Creates an [ArmModelState] with explicit [Float64List] buffers and metadata.
  ArmModelState({
    required this.slotId,
    required this.itemId,
    required this.dimension,
    required List<double> aInverse,
    required List<double> bVector,
    this.pullCount = 0,
    required this.updatedAt,
  })  : assert(dimension > 0, 'dimension must be positive'),
        assert(
          aInverse.length == dimension * dimension,
          'aInverse must have length dimension * dimension',
        ),
        assert(
          bVector.length == dimension,
          'bVector must have length dimension',
        ),
        assert(pullCount >= 0, 'pullCount must be non-negative'),
        aInverse = Float64List.fromList(aInverse).asUnmodifiableView(),
        bVector = Float64List.fromList(bVector).asUnmodifiableView();

  /// Creates a cold-start [ArmModelState] with
  /// $A^{-1} = \frac{1}{\lambda} I_d$ and $b = [\text{initialBiasPrior}, 0, \dots, 0]$.
  ///
  /// Pass a small positive [initialBiasPrior] (Warm Prior) to gently reflect a
  /// card's default static position during early sessions.
  ///
  /// Throws an [ArgumentError] at runtime if [dimension] is not positive,
  /// [lambda] is not finite and strictly positive, or [initialBiasPrior] is
  /// not finite.
  factory ArmModelState.initial({
    required String slotId,
    required String itemId,
    required int dimension,
    double lambda = 1.0,
    double initialBiasPrior = 0.0,
    DateTime? updatedAt,
  }) {
    if (dimension <= 0) {
      throw ArgumentError.value(
        dimension,
        'dimension',
        'must be strictly positive',
      );
    }
    if (!lambda.isFinite || lambda <= 0.0) {
      throw ArgumentError.value(
        lambda,
        'lambda',
        'must be finite and strictly positive',
      );
    }
    if (!initialBiasPrior.isFinite) {
      throw ArgumentError.value(
        initialBiasPrior,
        'initialBiasPrior',
        'must be finite',
      );
    }

    final diagonalPrior = 1.0 / lambda;
    final aInv = Float64List(dimension * dimension);
    for (var i = 0; i < dimension; i++) {
      aInv[i * dimension + i] = diagonalPrior;
    }

    final b = Float64List(dimension);
    b[0] = initialBiasPrior;

    return ArmModelState(
      slotId: slotId,
      itemId: itemId,
      dimension: dimension,
      aInverse: aInv,
      bVector: b,
      pullCount: 0,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  /// Deserializes an [ArmModelState] from a local storage JSON map.
  factory ArmModelState.fromJson(Map<String, Object?> json) {
    final rawAInv = (json['aInverse']! as List<Object?>)
        .map((e) => (e! as num).toDouble())
        .toList(growable: false);
    final rawB = (json['bVector']! as List<Object?>)
        .map((e) => (e! as num).toDouble())
        .toList(growable: false);

    return ArmModelState(
      slotId: json['slotId']! as String,
      itemId: json['itemId']! as String,
      dimension: json['dimension']! as int,
      aInverse: Float64List.fromList(rawAInv),
      bVector: Float64List.fromList(rawB),
      pullCount: json['pullCount']! as int,
      updatedAt: DateTime.parse(json['updatedAt']! as String),
    );
  }

  /// Identifier of the slot owning this arm.
  final String slotId;

  /// Identifier of the candidate item this arm represents.
  final String itemId;

  /// Context feature vector dimension ($d$).
  final int dimension;

  /// Unmodifiable flattened $d \times d$ row-major inverse covariance matrix $A^{-1}$.
  final Float64List aInverse;

  /// Unmodifiable $d$-dimensional reward-weighted context sum vector $b$.
  final Float64List bVector;

  /// Total number of reward updates applied to this arm.
  final int pullCount;

  /// Local timestamp of the most recent update.
  final DateTime updatedAt;

  /// Returns a copy of this state with the specified fields replaced.
  ArmModelState copyWith({
    List<double>? aInverse,
    List<double>? bVector,
    int? pullCount,
    DateTime? updatedAt,
  }) {
    return ArmModelState(
      slotId: slotId,
      itemId: itemId,
      dimension: dimension,
      aInverse: aInverse ?? this.aInverse,
      bVector: bVector ?? this.bVector,
      pullCount: pullCount ?? this.pullCount,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Serializes this [ArmModelState] into a JSON-compatible map.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'slotId': slotId,
      'itemId': itemId,
      'dimension': dimension,
      'aInverse': aInverse,
      'bVector': bVector,
      'pullCount': pullCount,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ArmModelState &&
        other.slotId == slotId &&
        other.itemId == itemId &&
        other.dimension == dimension &&
        other.pullCount == pullCount &&
        other.updatedAt == updatedAt &&
        doubleListEquals(other.aInverse, aInverse) &&
        doubleListEquals(other.bVector, bVector);
  }

  @override
  int get hashCode => Object.hash(
        slotId,
        itemId,
        dimension,
        pullCount,
        updatedAt,
        Object.hashAll(aInverse),
        Object.hashAll(bVector),
      );

  @override
  String toString() {
    return 'ArmModelState('
        'slotId: $slotId, '
        'itemId: $itemId, '
        'dimension: $dimension, '
        'pullCount: $pullCount, '
        'updatedAt: $updatedAt'
        ')';
  }
}
