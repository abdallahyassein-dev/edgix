import 'dart:typed_data';

import 'package:edgix/edgix_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MatrixOps basic operations', () {
    test('dot, matVecMul, and quadraticForm compute exact values', () {
      final a = Float64List.fromList([1.0, 2.0, 3.0]);
      final b = Float64List.fromList([4.0, -5.0, 6.0]);
      expect(MatrixOps.dot(a, b), closeTo(12.0, 1e-12));

      // 2x2 matrix [[2, 1], [1, 3]] * [4, 5] = [13, 19]
      final m = Float64List.fromList([2.0, 1.0, 1.0, 3.0]);
      final x = Float64List.fromList([4.0, 5.0]);
      final out = Float64List(2);

      MatrixOps.matVecMul(m, x, 2, out);
      expect(out[0], closeTo(13.0, 1e-12));
      expect(out[1], closeTo(19.0, 1e-12));

      // x^T M x = 4*13 + 5*19 = 147
      expect(MatrixOps.quadraticForm(m, x, 2, out), closeTo(147.0, 1e-12));
    });

    test(
        'throws runtime ArgumentError on mismatched dimensions or non-finite inputs',
        () {
      final aInv = Float64List.fromList([1.0, 0.0, 0.0, 1.0]);
      final b = Float64List(2);
      final scratch = Float64List(2);

      // Dimension mismatch
      expect(
        () => MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: Float64List.fromList([1.0, 0.0, 1.0]),
          reward: 1.0,
          d: 2,
          scratchV: scratch,
        ),
        throwsArgumentError,
      );

      // Non-finite x
      expect(
        () => MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: Float64List.fromList([1.0, double.nan]),
          reward: 1.0,
          d: 2,
          scratchV: scratch,
        ),
        throwsArgumentError,
      );

      // Non-finite reward
      expect(
        () => MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: Float64List.fromList([1.0, 0.0]),
          reward: double.infinity,
          d: 2,
          scratchV: scratch,
        ),
        throwsArgumentError,
      );

      // Invalid gamma
      expect(
        () => MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: Float64List.fromList([1.0, 0.0]),
          reward: 1.0,
          d: 2,
          scratchV: scratch,
          gamma: 0.0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('MatrixOps Sherman-Morrison exact numerical verification', () {
    test(
      'matches exact closed-form values for d=4, lambda=1.0, x=[1,0,1,0]',
      () {
        const d = 4;
        final aInv = Float64List(d * d);
        for (var i = 0; i < d; i++) {
          aInv[i * d + i] = 1.0; // (1 / lambda) * I_4 with lambda = 1.0
        }
        final b = Float64List(d);
        final x = Float64List.fromList([1.0, 0.0, 1.0, 0.0]);
        final scratchV = Float64List(d);
        final theta = Float64List(d);

        // --- Round 1: r = 1.0 ---
        final ok1 = MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: x,
          reward: 1.0,
          d: d,
          scratchV: scratchV,
          gamma: 1.0,
        );
        expect(ok1, isTrue);

        // Active diagonals: 2/3 (~0.6667), inactive diagonals: 1.0
        expect(aInv[0 * d + 0], closeTo(2.0 / 3.0, 1e-9));
        expect(aInv[2 * d + 2], closeTo(2.0 / 3.0, 1e-9));
        expect(aInv[1 * d + 1], closeTo(1.0, 1e-9));
        expect(aInv[3 * d + 3], closeTo(1.0, 1e-9));
        // Active off-diagonals: -1/3 (~-0.3333)
        expect(aInv[0 * d + 2], closeTo(-1.0 / 3.0, 1e-9));
        expect(aInv[2 * d + 0], closeTo(-1.0 / 3.0, 1e-9));

        // theta = A_inv * b -> active entries 1/3 (~0.3333)
        MatrixOps.matVecMul(aInv, b, d, theta);
        expect(theta[0], closeTo(1.0 / 3.0, 1e-9));
        expect(theta[1], closeTo(0.0, 1e-9));
        expect(theta[2], closeTo(1.0 / 3.0, 1e-9));
        expect(theta[3], closeTo(0.0, 1e-9));

        // --- Round 2: r = 1.0, same x ---
        final ok2 = MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: x,
          reward: 1.0,
          d: d,
          scratchV: scratchV,
          gamma: 1.0,
        );
        expect(ok2, isTrue);

        // Active diagonals: 0.6, active off-diagonals: -0.4
        expect(aInv[0 * d + 0], closeTo(0.6, 1e-9));
        expect(aInv[2 * d + 2], closeTo(0.6, 1e-9));
        expect(aInv[0 * d + 2], closeTo(-0.4, 1e-9));
        expect(aInv[2 * d + 0], closeTo(-0.4, 1e-9));

        // theta active entries: 0.4
        MatrixOps.matVecMul(aInv, b, d, theta);
        expect(theta[0], closeTo(0.4, 1e-9));
        expect(theta[1], closeTo(0.0, 1e-9));
        expect(theta[2], closeTo(0.4, 1e-9));
        expect(theta[3], closeTo(0.0, 1e-9));
      },
    );

    test(
        'Discounted LinUCB (gamma=0.95) caps diagonals and preserves symmetry over 500 updates',
        () {
      const d = 12;
      const lambda = 1.0;
      const maxDiag = 1.0 / lambda;
      final aInv = Float64List(d * d);
      for (var i = 0; i < d; i++) {
        aInv[i * d + i] = maxDiag;
      }
      final b = Float64List(d);
      final scratchV = Float64List(d);

      for (var step = 0; step < 500; step++) {
        final x = Float64List(d);
        x[0] = 1.0;
        x[1 + (step % 4)] = 1.0;
        x[6] = (step % 10) / 10.0;

        final ok = MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: x,
          reward: step < 250 ? 1.0 : -0.5,
          d: d,
          scratchV: scratchV,
          gamma: 0.95,
          maxDiagonal: maxDiag,
        );
        expect(ok, isTrue);
      }

      // Check all entries finite, exact symmetry, and diagonal cap respected
      for (var row = 0; row < d; row++) {
        expect(aInv[row * d + row].isFinite, isTrue);
        expect(aInv[row * d + row], lessThanOrEqualTo(maxDiag + 1e-9));
        expect(aInv[row * d + row], greaterThan(0.0));
        for (var col = row + 1; col < d; col++) {
          expect(aInv[row * d + col], equals(aInv[col * d + row]));
        }
      }
      for (var i = 0; i < d; i++) {
        expect(b[i].isFinite, isTrue);
      }
    });

    test(
      'aborts safely without mutating state if denominator is non-positive',
      () {
        // Artificially corrupted negative-definite matrix to force denom <= 0
        final aInv = Float64List.fromList([-2.0, 0.0, 0.0, -2.0]);
        final b = Float64List.fromList([0.5, 0.5]);
        final x = Float64List.fromList([1.0, 0.0]);
        final scratchV = Float64List(2);

        final ok = MatrixOps.shermanMorrisonUpdate(
          aInv: aInv,
          b: b,
          x: x,
          reward: 1.0,
          d: 2,
          scratchV: scratchV,
        );

        expect(ok, isFalse);
        // State remains completely untouched
        expect(aInv, equals([-2.0, 0.0, 0.0, -2.0]));
        expect(b, equals([0.5, 0.5]));
      },
    );
  });
}
