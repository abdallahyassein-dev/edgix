import 'dart:typed_data';

/// High-performance, zero-allocation pure-Dart linear algebra operations
/// backed by flat 1D [Float64List] buffers (row-major: `index = row * d + col`).
///
/// Designed for on-device Discounted LinUCB with $O(d^2)$ Sherman-Morrison
/// updates and strict runtime numerical safety guards.
class MatrixOps {
  MatrixOps._();

  /// Minimum safe Sherman-Morrison denominator to prevent division by near-zero.
  static const double minSafeDenominator = 1e-12;

  /// Validates that [vector] has length [d] and contains only finite numbers.
  static void validateVector(
    Float64List vector,
    int d, {
    String name = 'vector',
  }) {
    if (d <= 0) {
      throw ArgumentError.value(d, 'd', 'dimension must be strictly positive');
    }
    if (vector.length != d) {
      throw ArgumentError.value(
        vector.length,
        name,
        'expected vector of length $d, got ${vector.length}',
      );
    }
    for (var i = 0; i < d; i++) {
      if (!vector[i].isFinite) {
        throw ArgumentError.value(
          vector[i],
          '$name[$i]',
          'vector entries must be finite',
        );
      }
    }
  }

  /// Validates that flat row-major [matrix] has length `d * d`.
  static void validateMatrix(
    Float64List matrix,
    int d, {
    String name = 'matrix',
  }) {
    if (d <= 0) {
      throw ArgumentError.value(d, 'd', 'dimension must be strictly positive');
    }
    final expected = d * d;
    if (matrix.length != expected) {
      throw ArgumentError.value(
        matrix.length,
        name,
        'expected $d x $d matrix (length $expected), got ${matrix.length}',
      );
    }
  }

  /// Computes the dot product $a^T b$ of two [Float64List] vectors.
  static double dot(Float64List a, Float64List b) {
    final len = a.length;
    if (b.length != len) {
      throw ArgumentError(
        'Vector length mismatch in dot(): a.length=$len, b.length=${b.length}',
      );
    }
    var sum = 0.0;
    for (var i = 0; i < len; i++) {
      sum += a[i] * b[i];
    }
    return sum;
  }

  /// Computes the matrix-vector product `out = matrix * vector` in-place with
  /// zero heap allocations.
  ///
  /// [matrix] is a flat row-major `d x d` [Float64List]; [vector] and [out]
  /// must have length [d].
  static void matVecMul(
    Float64List matrix,
    Float64List vector,
    int d,
    Float64List out,
  ) {
    validateMatrix(matrix, d, name: 'matrix');
    if (vector.length != d) {
      throw ArgumentError.value(vector.length, 'vector', 'expected length $d');
    }
    if (out.length != d) {
      throw ArgumentError.value(out.length, 'out', 'expected length $d');
    }

    for (var row = 0; row < d; row++) {
      final rowOffset = row * d;
      var sum = 0.0;
      for (var col = 0; col < d; col++) {
        sum += matrix[rowOffset + col] * vector[col];
      }
      out[row] = sum;
    }
  }

  /// Computes the quadratic form $x^T M x$ using a pre-allocated [scratch]
  /// buffer of length [d] to avoid heap allocations.
  static double quadraticForm(
    Float64List matrix,
    Float64List x,
    int d,
    Float64List scratch,
  ) {
    matVecMul(matrix, x, d, scratch);
    return dot(x, scratch);
  }

  /// Performs an in-place $O(d^2)$ **Discounted Sherman-Morrison** rank-1 update
  /// on [aInv] ($A^{-1}$) and [b] using pre-allocated [scratchV]:
  ///
  /// 1. Optional discounting (`gamma < 1.0`): scales $A^{-1}$ by `scale <= 1/gamma`
  ///    (preserving symmetry & PSD while capping diagonal entries to [maxDiagonal]
  ///    so repeated discounting never causes numerical explosion) and scales $b$
  ///    by `gamma`.
  /// 2. Computes $v = A_{\text{scaled}}^{-1} x$ into [scratchV].
  /// 3. Computes $\text{denom} = 1.0 + x^T v$; if non-finite or `<= 1e-12`,
  ///    aborts safely without mutating [aInv] or [b] and returns `false`.
  /// 4. Updates upper triangle of $A^{-1} \leftarrow A_{\text{scaled}}^{-1} - \frac{v v^T}{\text{denom}}$
  ///    and mirrors to lower triangle to prevent floating-point symmetry drift.
  /// 5. Updates $b \leftarrow \gamma b + r \cdot x$.
  ///
  /// Returns `true` if the update was applied, or `false` if skipped by a
  /// numerical safety guard.
  static bool shermanMorrisonUpdate({
    required Float64List aInv,
    required Float64List b,
    required Float64List x,
    required double reward,
    required int d,
    required Float64List scratchV,
    double gamma = 1.0,
    double? maxDiagonal,
  }) {
    validateMatrix(aInv, d, name: 'aInv');
    validateVector(x, d, name: 'x');
    if (b.length != d) {
      throw ArgumentError.value(b.length, 'b', 'expected length $d');
    }
    if (scratchV.length != d) {
      throw ArgumentError.value(
        scratchV.length,
        'scratchV',
        'expected length $d',
      );
    }
    if (!reward.isFinite) {
      throw ArgumentError.value(reward, 'reward', 'must be finite');
    }
    if (!gamma.isFinite || gamma <= 0.0 || gamma > 1.0) {
      throw ArgumentError.value(
        gamma,
        'gamma',
        'must be finite and in (0.0, 1.0]',
      );
    }
    if (maxDiagonal != null && (!maxDiagonal.isFinite || maxDiagonal <= 0.0)) {
      throw ArgumentError.value(
        maxDiagonal,
        'maxDiagonal',
        'must be finite and strictly positive',
      );
    }

    // Determine safe PSD-preserving discount scale for A_inv.
    var aScale = 1.0 / gamma;
    if (gamma < 1.0 && maxDiagonal != null) {
      var currentMaxDiag = 0.0;
      for (var i = 0; i < d; i++) {
        final diag = aInv[i * d + i];
        if (!diag.isFinite) {
          return false;
        }
        if (diag > currentMaxDiag) {
          currentMaxDiag = diag;
        }
      }
      if (currentMaxDiag > 0.0 && currentMaxDiag * aScale > maxDiagonal) {
        aScale = maxDiagonal / currentMaxDiag;
      }
    }

    // Step 1: v = (aScale * A_inv) * x  (computed without mutating aInv yet)
    matVecMul(aInv, x, d, scratchV);
    if (aScale != 1.0) {
      for (var i = 0; i < d; i++) {
        scratchV[i] *= aScale;
      }
    }

    // Step 2: denom = 1.0 + x^T v  (guard against NaN / Inf / near-zero)
    final xTv = dot(x, scratchV);
    final denom = 1.0 + xTv;
    if (!denom.isFinite || denom <= minSafeDenominator) {
      return false;
    }

    final invDenom = 1.0 / denom;

    // Step 3: In-place upper-triangle Sherman-Morrison update + exact mirror
    for (var row = 0; row < d; row++) {
      final rowOffset = row * d;
      final vRow = scratchV[row] * invDenom;
      for (var col = row; col < d; col++) {
        final idx = rowOffset + col;
        final updated = (aInv[idx] * aScale) - (vRow * scratchV[col]);
        aInv[idx] = updated;
        if (col != row) {
          aInv[col * d + row] = updated;
        }
      }
    }

    // Step 4: b = gamma * b + reward * x
    for (var i = 0; i < d; i++) {
      b[i] = (b[i] * gamma) + (reward * x[i]);
    }

    return true;
  }
}
