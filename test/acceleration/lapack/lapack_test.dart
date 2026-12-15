import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('Lapack Factorizations & Solvers', () {
    accelerationTest('dpotrf Cholesky factorization', () {
      final a = Float64List.fromList([4.0, 2.0, 2.0, 5.0]);
      final ok = Lapack.dpotrf(n: 2, a: a, lda: 2);
      check(ok).isTrue;
      // L = [[2, 0], [1, 2]]
      check(a[0]).isCloseTo(2.0, 1e-10);
      check(a[1]).isCloseTo(1.0, 1e-10);
      check(a[3]).isCloseTo(2.0, 1e-10);
    }, isSupported: Lapack.isAvailable);

    accelerationTest(
      'dpotrf on non-SPD matrix returns false without throwing',
      () {
        final a = Float64List.fromList([4.0, 6.0, 6.0, 5.0]);
        final ok = Lapack.dpotrf(n: 2, a: a, lda: 2);
        check(ok).isFalse;
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest('dgesv linear system solve', () {
      final a = Float64List.fromList([2.0, 1.0, 1.0, 3.0]);
      final b = Float64List.fromList([5.0, 5.0]);
      final ok = Lapack.dgesv(n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1);
      check(ok).isTrue;
      check(b[0]).isCloseTo(2.0, 1e-10);
      check(b[1]).isCloseTo(1.0, 1e-10);
    }, isSupported: Lapack.isAvailable);

    accelerationTest(
      'dgesv on singular matrix returns false without throwing',
      () {
        final a = Float64List.fromList([1.0, 2.0, 2.0, 4.0]);
        final b = Float64List.fromList([1.0, 2.0]);
        final ok = Lapack.dgesv(n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1);
        check(ok).isFalse;
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest('dgels linear least squares overdetermined', () {
      // 3 equations, 2 unknowns, 2 RHS, lda = 3 > n, ldb = 2
      final a = Float64List.fromList([
        1.0, 1.0, 99.0, // row 0 (padded)
        1.0, 2.0, 99.0, // row 1 (padded)
        1.0, 3.0, 99.0, // row 2 (padded)
      ]);
      final b = Float64List.fromList([
        1.0, 1.0, // row 0: RHS1=1, RHS2=1
        2.0, 1.0, // row 1: RHS1=2, RHS2=1
        3.0, 1.0, // row 2: RHS1=3, RHS2=1
      ]);
      final ok = Lapack.dgels(m: 3, n: 2, nrhs: 2, a: a, lda: 3, b: b, ldb: 2);
      check(ok).isTrue;
      // RHS 1 solution is [0, 1], RHS 2 solution is [1, 0]
      check(b[0 * 2 + 0]).isCloseTo(0.0, 1e-9);
      check(b[0 * 2 + 1]).isCloseTo(1.0, 1e-9);
      check(b[1 * 2 + 0]).isCloseTo(1.0, 1e-9);
      check(b[1 * 2 + 1]).isCloseTo(0.0, 1e-9);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dsyev symmetric eigenvalue solve', () {
      final a0 = [2.0, 1.0, 0.0, 1.0, 3.0, 1.0, 0.0, 1.0, 2.0];
      final a = Float64List.fromList(a0);
      final w = Float64List(3);
      final ok = Lapack.dsyev(n: 3, a: a, lda: 3, w: w);
      check(ok).isTrue;
      // Eigenvalues of tridiagonal [[2,1,0],[1,3,1],[0,1,2]] are 1, 2, 4
      check(w[0]).isCloseTo(1.0, 1e-9);
      check(w[1]).isCloseTo(2.0, 1e-9);
      check(w[2]).isCloseTo(4.0, 1e-9);

      // Verify that eigenvectors are stored in columns of a: A0 * v_j = lambda_j * v_j
      for (var j = 0; j < 3; j++) {
        final lambda = w[j];
        for (var i = 0; i < 3; i++) {
          var avI = 0.0;
          for (var k = 0; k < 3; k++) {
            avI += a0[i * 3 + k] * a[k * 3 + j];
          }
          final lvI = lambda * a[i * 3 + j];
          check(avI).isCloseTo(lvI, 1e-9);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('ssyev float32 eigenvalue solve', () {
      final a0 = [2.0, 1.0, 1.0, 2.0];
      final a = Float32List.fromList(a0);
      final w = Float32List(2);
      final ok = Lapack.ssyev(n: 2, a: a, lda: 2, w: w);
      check(ok).isTrue;
      check(w[0]).isCloseTo(1.0, 1e-5);
      check(w[1]).isCloseTo(3.0, 1e-5);

      for (var j = 0; j < 2; j++) {
        final lambda = w[j];
        for (var i = 0; i < 2; i++) {
          var avI = 0.0;
          for (var k = 0; k < 2; k++) {
            avI += a0[i * 2 + k] * a[k * 2 + j];
          }
          final lvI = lambda * a[i * 2 + j];
          check(avI).isCloseTo(lvI, 1e-5);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd singular value decomposition', () {
      // 3x2 matrix A:
      // [1, 2]
      // [3, 4]
      // [5, 6]
      final a0 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0];
      final a = Float64List.fromList(a0);
      final s = Float64List(2);
      final u = Float64List(3 * 3);
      final vt = Float64List(2 * 2);

      final ok = Lapack.dgesvd(
        m: 3,
        n: 2,
        a: a,
        lda: 2,
        s: s,
        u: u,
        ldu: 3,
        vt: vt,
        ldvt: 2,
      );
      check(ok).isTrue;

      // Singular values descending
      check(s[0]).isGreaterThan(s[1]);
      check(s[0]).isCloseTo(9.525518, 1e-4);
      check(s[1]).isCloseTo(0.514300, 1e-4);

      // Verify A = U * S * VT
      // U is 3x3 (ldu=3), VT is 2x2 (ldvt=2)
      for (var r = 0; r < 3; r++) {
        for (var c = 0; c < 2; c++) {
          var sum = 0.0;
          for (var k = 0; k < 2; k++) {
            sum += u[r * 3 + k] * s[k] * vt[k * 2 + c];
          }
          check(sum).isCloseTo(a0[r * 2 + c], 1e-5);
        }
      }

      // Check U is orthogonal: U^T * U = I_3
      for (var r = 0; r < 3; r++) {
        for (var c = 0; c < 3; c++) {
          var dot = 0.0;
          for (var k = 0; k < 3; k++) {
            dot += u[k * 3 + r] * u[k * 3 + c];
          }
          check(dot).isCloseTo(r == c ? 1.0 : 0.0, 1e-5);
        }
      }

      // Check VT is orthogonal: VT * VT^T = I_2
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 2; c++) {
          var dot = 0.0;
          for (var k = 0; k < 2; k++) {
            dot += vt[r * 2 + k] * vt[c * 2 + k];
          }
          check(dot).isCloseTo(r == c ? 1.0 : 0.0, 1e-5);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd values-only with jobu: N, jobvt: N', () {
      final a = Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
      final s = Float64List(2);

      final ok = Lapack.dgesvd(
        jobu: SvdVectors.none,
        jobvt: SvdVectors.none,
        m: 3,
        n: 2,
        a: a,
        lda: 2,
        s: s,
      );
      check(ok).isTrue;
      check(s[0]).isCloseTo(9.525518, 1e-4);
      check(s[1]).isCloseTo(0.514300, 1e-4);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd wide matrix (m < n)', () {
      final a0 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0];
      final a = Float64List.fromList(a0);
      final s = Float64List(2);
      final u = Float64List(2 * 2);
      final vt = Float64List(3 * 3);

      final ok = Lapack.dgesvd(
        m: 2,
        n: 3,
        a: a,
        lda: 3,
        s: s,
        u: u,
        ldu: 2,
        vt: vt,
        ldvt: 3,
      );
      check(ok).isTrue;

      // Verify A = U * S * VT
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 3; c++) {
          var sum = 0.0;
          for (var k = 0; k < 2; k++) {
            sum += u[r * 2 + k] * s[k] * vt[k * 3 + c];
          }
          check(sum).isCloseTo(a0[r * 3 + c], 1e-5);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd thin SVD (jobu: S, jobvt: S) for tall matrix', () {
      final a0 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
      final a = Float64List.fromList(a0);
      final s = Float64List(2);
      final u = Float64List(4 * 2);
      final vt = Float64List(2 * 2);

      final ok = Lapack.dgesvd(
        jobu: SvdVectors.economy,
        jobvt: SvdVectors.economy,
        m: 4,
        n: 2,
        a: a,
        lda: 2,
        s: s,
        u: u,
        vt: vt,
      );
      check(ok).isTrue;
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 2; c++) {
          var sum = 0.0;
          for (var k = 0; k < 2; k++) {
            sum += u[r * 2 + k] * s[k] * vt[k * 2 + c];
          }
          check(sum).isCloseTo(a0[r * 2 + c], 1e-10);
        }
      }
      // Columns of U are orthonormal: U^T * U = I_2.
      for (var i = 0; i < 2; i++) {
        for (var j = 0; j < 2; j++) {
          var dot = 0.0;
          for (var r = 0; r < 4; r++) {
            dot += u[r * 2 + i] * u[r * 2 + j];
          }
          check(dot).isCloseTo(i == j ? 1.0 : 0.0, 1e-10);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd thin SVD (jobu: S, jobvt: S) for wide matrix', () {
      final a0 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0];
      final a = Float64List.fromList(a0);
      final s = Float64List(2);
      final u = Float64List(2 * 2);
      final vt = Float64List(2 * 4);

      final ok = Lapack.dgesvd(
        jobu: SvdVectors.economy,
        jobvt: SvdVectors.economy,
        m: 2,
        n: 4,
        a: a,
        lda: 4,
        s: s,
        u: u,
        vt: vt,
      );
      check(ok).isTrue;
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 4; c++) {
          var sum = 0.0;
          for (var k = 0; k < 2; k++) {
            sum += u[r * 2 + k] * s[k] * vt[k * 4 + c];
          }
          check(sum).isCloseTo(a0[r * 4 + c], 1e-10);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd mixed jobu: S, jobvt: N', () {
      final a = Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
      final s = Float64List(2);
      final u = Float64List(3 * 2);
      final ok = Lapack.dgesvd(
        jobu: SvdVectors.economy,
        jobvt: SvdVectors.none,
        m: 3,
        n: 2,
        a: a,
        lda: 2,
        s: s,
        u: u,
      );
      check(ok).isTrue;
      check(s[0]).isGreaterThan(s[1]);
      for (var i = 0; i < 2; i++) {
        var norm2 = 0.0;
        for (var r = 0; r < 3; r++) {
          norm2 += u[r * 2 + i] * u[r * 2 + i];
        }
        check(norm2).isCloseTo(1.0, 1e-10);
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('Lapack routines handle n = 0 without error', () {
      final empty64 = Float64List(0);
      final empty32 = Float32List(0);
      check(Lapack.dpotrf(n: 0, a: empty64, lda: 1)).isTrue;
      check(Lapack.dgesv(n: 0, nrhs: 0, a: empty64, lda: 1, b: empty64, ldb: 1))
          .isTrue;
      check(
        Lapack.dgels(
          m: 0,
          n: 0,
          nrhs: 0,
          a: empty64,
          lda: 1,
          b: empty64,
          ldb: 1,
        ),
      ).isTrue;
      check(Lapack.dsyev(n: 0, a: empty64, lda: 1, w: empty64)).isTrue;
      check(Lapack.ssyev(n: 0, a: empty32, lda: 1, w: empty32)).isTrue;
      check(
        Lapack.dgesvd(
          m: 0,
          n: 0,
          a: empty64,
          lda: 1,
          s: empty64,
          jobu: SvdVectors.none,
          jobvt: SvdVectors.none,
        ),
      ).isTrue;
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgesvd does not mutate input matrix a', () {
      final a = Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
      final aExpected = Float64List.fromList(a);
      final s = Float64List(2);
      final ok = Lapack.dgesvd(
        jobu: SvdVectors.none,
        jobvt: SvdVectors.none,
        m: 3,
        n: 2,
        a: a,
        lda: 2,
        s: s,
      );
      check(ok).isTrue;
      check(a).deepEquals(aExpected);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dgels does not mutate input matrix a', () {
      final a = Float64List.fromList([1.0, 1.0, 1.0, 2.0, 1.0, 3.0]);
      final aExpected = Float64List.fromList(a);
      final b = Float64List.fromList([1.0, 2.0, 3.0]);
      final ok = Lapack.dgels(m: 3, n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1);
      check(ok).isTrue;
      check(a).deepEquals(aExpected);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('Lapack returns false on NaN inputs', () {
      final nanMat1 = Float64List.fromList([double.nan, 0.0, 0.0, 1.0]);
      check(Lapack.dpotrf(uplo: MatrixTriangle.upper, n: 2, a: nanMat1, lda: 2))
          .isFalse;
      final nanMat2 = Float64List.fromList([double.nan, 0.0, 0.0, 1.0]);
      final b1 = Float64List.fromList([1.0, 1.0]);
      check(Lapack.dgesv(n: 2, nrhs: 1, a: nanMat2, lda: 2, b: b1, ldb: 1))
          .isFalse;
      final validA1 = Float64List.fromList([1.0, 0.0, 0.0, 1.0]);
      final nanB1 = Float64List.fromList([double.nan, 1.0]);
      check(Lapack.dgesv(n: 2, nrhs: 1, a: validA1, lda: 2, b: nanB1, ldb: 1))
          .isFalse;
      final nanMat3 = Float64List.fromList([double.nan, 0.0, 0.0, 1.0]);
      final b2 = Float64List.fromList([1.0, 1.0]);
      check(
        Lapack.dgels(m: 2, n: 2, nrhs: 1, a: nanMat3, lda: 2, b: b2, ldb: 1),
      ).isFalse;
      final validA2 = Float64List.fromList([1.0, 0.0, 0.0, 1.0]);
      final nanB2 = Float64List.fromList([double.nan, 1.0]);
      check(
        Lapack.dgels(m: 2, n: 2, nrhs: 1, a: validA2, lda: 2, b: nanB2, ldb: 1),
      ).isFalse;

      final infPotrf = Float64List.fromList([4.0, 0.0, 0.0, double.infinity]);
      check(
        Lapack.dpotrf(uplo: MatrixTriangle.upper, n: 2, a: infPotrf, lda: 2),
      ).isFalse;
      final infOffPotrf = Float64List.fromList([
        4.0,
        double.infinity,
        0.0,
        5.0,
      ]);
      check(
        Lapack.dpotrf(uplo: MatrixTriangle.upper, n: 2, a: infOffPotrf, lda: 2),
      ).isFalse;
      final singleInfPotrf = Float64List.fromList([double.infinity]);
      check(
        Lapack.dpotrf(
          uplo: MatrixTriangle.upper,
          n: 1,
          a: singleInfPotrf,
          lda: 1,
        ),
      ).isFalse;

      final nanSym1 = Float64List.fromList([double.nan]);
      final w1 = Float64List(1);
      check(Lapack.dsyev(n: 1, a: nanSym1, lda: 1, w: w1)).isFalse;

      final nanSym2 = Float64List.fromList([double.nan, 0.0, 0.0, 1.0]);
      final w2 = Float64List(2);
      check(Lapack.dsyev(n: 2, a: nanSym2, lda: 2, w: w2)).isFalse;

      final infSym2 = Float64List.fromList([double.infinity, 1.0, 1.0, 2.0]);
      check(Lapack.dsyev(n: 2, a: infSym2, lda: 2, w: w2)).isFalse;

      final nanSym32 = Float32List.fromList([double.nan, 0.0, 0.0, 1.0]);
      final w2f = Float32List(2);
      check(Lapack.ssyev(n: 2, a: nanSym32, lda: 2, w: w2f)).isFalse;

      final nanSvd = Float64List.fromList([double.nan, 1.0, 2.0, 3.0]);
      final sSvd = Float64List(2);
      check(
        Lapack.dgesvd(
          m: 2,
          n: 2,
          a: nanSvd,
          lda: 2,
          s: sSvd,
          jobu: SvdVectors.none,
          jobvt: SvdVectors.none,
        ),
      ).isFalse;
    }, isSupported: Lapack.isAvailable);

    accelerationTest('dpotrf and dsyev ignore unreferenced triangle', () {
      final upperSpd = Float64List.fromList([4.0, 2.0, double.nan, 5.0]);
      check(
        Lapack.dpotrf(uplo: MatrixTriangle.upper, n: 2, a: upperSpd, lda: 2),
      ).isTrue;
      check(upperSpd[0]).isCloseTo(2.0, 1e-10);
      check(upperSpd[1]).isCloseTo(1.0, 1e-10);
      check(upperSpd[3]).isCloseTo(2.0, 1e-10);

      final lowerSym = Float64List.fromList([2.0, double.nan, 1.0, 2.0]);
      final wSym = Float64List(2);
      check(
        Lapack.dsyev(
          jobz: EigenVectors.compute,
          uplo: MatrixTriangle.lower,
          n: 2,
          a: lowerSym,
          lda: 2,
          w: wSym,
        ),
      ).isTrue;
      check(wSym[0]).isCloseTo(1.0, 1e-10);
      check(wSym[1]).isCloseTo(3.0, 1e-10);

      final lowerSym32 = Float32List.fromList([2.0, double.nan, 1.0, 2.0]);
      final wSym32 = Float32List(2);
      check(
        Lapack.ssyev(
          jobz: EigenVectors.none,
          uplo: MatrixTriangle.lower,
          n: 2,
          a: lowerSym32,
          lda: 2,
          w: wSym32,
        ),
      ).isTrue;
      check(wSym32[0]).isCloseTo(1.0, 1e-5);
      check(wSym32[1]).isCloseTo(3.0, 1e-5);
    }, isSupported: Lapack.isAvailable);

    accelerationTest(
      'dsyev and dgesvd handle zero and extreme-scale matrices',
      () {
        final zeroSym = Float64List(4);
        final wZero = Float64List(2);
        check(
          Lapack.dsyev(
            jobz: EigenVectors.none,
            n: 2,
            a: zeroSym,
            lda: 2,
            w: wZero,
          ),
        ).isTrue;
        check(wZero).deepEquals([0.0, 0.0]);

        final hugeSym = Float64List.fromList([1e200, 1e200, 1e200, 1e200]);
        final wHuge = Float64List(2);
        check(Lapack.dsyev(n: 2, a: hugeSym, lda: 2, w: wHuge)).isTrue;
        check(wHuge[0]).isCloseTo(0.0, 1e186);
        check(wHuge[1]).isCloseTo(2e200, 1e186);

        final zeroSvd = Float64List(4);
        final sZero = Float64List(2);
        final uZero = Float64List(4);
        final vtZero = Float64List(4);
        check(
          Lapack.dgesvd(
            m: 2,
            n: 2,
            a: zeroSvd,
            lda: 2,
            s: sZero,
            u: uZero,
            ldu: 2,
            vt: vtZero,
            ldvt: 2,
          ),
        ).isTrue;
        check(sZero).deepEquals([0.0, 0.0]);

        final hugeSvd = Float64List.fromList([1e200, 0.0, 0.0, 2e200]);
        final sHuge = Float64List(2);
        check(
          Lapack.dgesvd(
            jobu: SvdVectors.none,
            jobvt: SvdVectors.none,
            m: 2,
            n: 2,
            a: hugeSvd,
            lda: 2,
            s: sHuge,
          ),
        ).isTrue;
        check(sHuge[0]).isCloseTo(2e200, 1e186);
        check(sHuge[1]).isCloseTo(1e200, 1e186);

        final tinySvd = Float64List.fromList([1e-200, 0.0, 0.0, 2e-200]);
        final sTiny = Float64List(2);
        check(
          Lapack.dgesvd(
            jobu: SvdVectors.none,
            jobvt: SvdVectors.none,
            m: 2,
            n: 2,
            a: tinySvd,
            lda: 2,
            s: sTiny,
          ),
        ).isTrue;
        check(sTiny[0]).isCloseTo(2e-200, 1e-214);
        check(sTiny[1]).isCloseTo(1e-200, 1e-214);
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest(
      'dgels solves tiny scaled systems and rejects zero matrices',
      () {
        final tinyA = Float64List.fromList([1e-15, 0.0, 0.0, 1e-15]);
        final tinyB = Float64List.fromList([1e-15, 2e-15]);
        check(
          Lapack.dgels(m: 2, n: 2, nrhs: 1, a: tinyA, lda: 2, b: tinyB, ldb: 1),
        ).isTrue;
        check(tinyB[0]).isCloseTo(1.0, 1e-10);
        check(tinyB[1]).isCloseTo(2.0, 1e-10);

        final zeroA = Float64List(4);
        final zeroB = Float64List.fromList([1.0, 2.0]);
        check(
          Lapack.dgels(m: 2, n: 2, nrhs: 1, a: zeroA, lda: 2, b: zeroB, ldb: 1),
        ).isFalse;
      },
      isSupported: Lapack.isAvailable,
    );

    test('Lapack routines validate bounds and argument constraints', () {
      final a = Float64List(4);
      final w = Float64List(2);
      check(() => Lapack.dpotrf(n: 2, a: Float64List(2), lda: 2))
          .throws<RangeError>();
      check(() => Lapack.dpotrf(n: 0, a: a, aOffset: -1, lda: 1))
          .throws<RangeError>();
      check(
        () => Lapack.dgesv(
          n: 2,
          nrhs: 1,
          a: a,
          lda: 2,
          b: Float64List(1),
          ldb: 1,
        ),
      ).throws<RangeError>();
      check(() => Lapack.dsyev(n: 2, a: a, lda: 2, w: Float64List(1)))
          .throws<RangeError>();
      check(() => Lapack.dsyev(n: 0, a: a, lda: 1, w: w, wOffset: -1))
          .throws<RangeError>();
      check(() => Lapack.dpotrf(n: -1, a: a, lda: 2)).throws<ArgumentError>();
      check(() => Lapack.dgesv(n: -1, nrhs: 1, a: a, lda: 2, b: w, ldb: 1))
          .throws<ArgumentError>();
      check(() => Lapack.dgesv(n: 2, nrhs: -1, a: a, lda: 2, b: w, ldb: 1))
          .throws<ArgumentError>();
      check(
        () => Lapack.dgels(m: -1, n: 2, nrhs: 1, a: a, lda: 2, b: w, ldb: 1),
      ).throws<ArgumentError>();
      check(
        () => Lapack.dgels(m: 2, n: -1, nrhs: 1, a: a, lda: 2, b: w, ldb: 1),
      ).throws<ArgumentError>();
      check(
        () => Lapack.dgels(m: 2, n: 2, nrhs: -1, a: a, lda: 2, b: w, ldb: 1),
      ).throws<ArgumentError>();
      check(() => Lapack.dsyev(n: -1, a: a, lda: 2, w: w))
          .throws<ArgumentError>();
      final af = Float32List(4);
      final wf = Float32List(2);
      check(() => Lapack.ssyev(n: -1, a: af, lda: 2, w: wf))
          .throws<ArgumentError>();
      check(() => Lapack.dgesvd(m: -1, n: 2, a: a, lda: 2, s: w))
          .throws<ArgumentError>();
      check(() => Lapack.dgesvd(m: 2, n: -1, a: a, lda: 2, s: w))
          .throws<ArgumentError>();
      check(() => Lapack.dgesvd(m: 2, n: 2, a: a, lda: 1, s: w))
          .throws<ArgumentError>();
      check(() => Lapack.dgesvd(m: 2, n: 2, a: a, lda: 2, s: Float64List(1)))
          .throws<RangeError>();
      check(
        () => Lapack.dgesvd(
          m: 2,
          n: 2,
          a: a,
          lda: 2,
          s: w,
          jobu: SvdVectors.all,
          u: null,
        ),
      ).throws<ArgumentError>();
      check(
        () => Lapack.dgesvd(
          m: 2,
          n: 2,
          a: a,
          lda: 2,
          s: w,
          jobu: SvdVectors.none,
          jobvt: SvdVectors.all,
          vt: null,
        ),
      ).throws<ArgumentError>();
    });

    test('dgetrf validates dimensions and ipiv length', () {
      final a = Float64List(4);
      final ipiv = Int32List(2);
      check(() => Lapack.dgetrf(m: -1, n: 2, a: a, lda: 2, ipiv: ipiv))
          .throws<ArgumentError>();
      check(() => Lapack.dgetrf(m: 2, n: -1, a: a, lda: 2, ipiv: ipiv))
          .throws<ArgumentError>();
      check(() => Lapack.dgetrf(m: 2, n: 2, a: a, lda: 2, ipiv: Int32List(1)))
          .throws<RangeError>();
    });

    test('dgetri validates dimension and pivot indices', () {
      final a = Float64List(4);
      final ipiv = Int32List(2);
      check(() => Lapack.dgetri(n: -1, a: a, lda: 2, ipiv: ipiv))
          .throws<ArgumentError>();
      check(
        () =>
            Lapack.dgetri(n: 2, a: a, lda: 2, ipiv: Int32List.fromList([0, 5])),
      ).throws<RangeError>();
    });

    test('dgeqrf validates dimensions and tau length', () {
      final a = Float64List(4);
      final w = Float64List(2);
      check(() => Lapack.dgeqrf(m: -1, n: 2, a: a, lda: 2, tau: w))
          .throws<ArgumentError>();
      check(() => Lapack.dgeqrf(m: 2, n: -1, a: a, lda: 2, tau: w))
          .throws<ArgumentError>();
      check(() => Lapack.dgeqrf(m: 2, n: 2, a: a, lda: 2, tau: Float64List(1)))
          .throws<RangeError>();
    });

    test('dorgqr validates dimensions and k <= n <= m', () {
      final a = Float64List(4);
      final w = Float64List(2);
      check(() => Lapack.dorgqr(m: 2, n: 3, k: 2, a: a, lda: 3, tau: w))
          .throws<ArgumentError>();
      check(() => Lapack.dorgqr(m: 2, n: 2, k: 3, a: a, lda: 2, tau: w))
          .throws<ArgumentError>();
      check(() => Lapack.dorgqr(m: -1, n: 0, k: 0, a: a, lda: 1, tau: w))
          .throws<ArgumentError>();
    });

    test('dgeev validates job flags, dimension, and eigenvector buffers', () {
      final a = Float64List(4);
      final w = Float64List(2);
      check(() => Lapack.dgeev(n: -1, a: a, lda: 2, wr: w, wi: w))
          .throws<ArgumentError>();
      check(
        () => Lapack.dgeev(
          jobvl: EigenVectors.compute,
          n: 2,
          a: a,
          lda: 2,
          wr: w,
          wi: w,
        ),
      ).throws<ArgumentError>();
      check(
        () => Lapack.dgeev(
          jobvr: EigenVectors.compute,
          n: 2,
          a: a,
          lda: 2,
          wr: w,
          wi: w,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('Lapack Double LU, QR & General Eigenvalue', () {
    accelerationTest(
      'dgetrf and dgetri invert square matrix with pivoting',
      () {
        final orig = Float64List.fromList([
          0.0,
          2.0,
          1.0,
          1.0,
          1.0,
          0.0,
          2.0,
          1.0,
          3.0,
        ]);
        final lu = Float64List.fromList(orig);
        final ipiv = Int32List(3);
        check(Lapack.dgetrf(m: 3, n: 3, a: lu, lda: 3, ipiv: ipiv)).isTrue;
        check(Lapack.dgetri(n: 3, a: lu, lda: 3, ipiv: ipiv)).isTrue;

        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 3; j++) {
            var sum = 0.0;
            for (var k = 0; k < 3; k++) {
              sum += orig[i * 3 + k] * lu[k * 3 + j];
            }
            check(sum).isCloseTo(i == j ? 1.0 : 0.0, 1e-10);
          }
        }
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest('dgetrf and dgetri return false on singular matrix', () {
      final sing = Float64List.fromList([1.0, 2.0, 2.0, 4.0]);
      final singIpiv = Int32List(2);
      check(Lapack.dgetrf(m: 2, n: 2, a: sing, lda: 2, ipiv: singIpiv)).isFalse;
      check(Lapack.dgetri(n: 2, a: sing, lda: 2, ipiv: singIpiv)).isFalse;
    }, isSupported: Lapack.isAvailable);

    accelerationTest(
      'dgetrf handles rectangular matrices, offsets, and lda',
      () {
        final a = Float64List.fromList([
          99.0,
          1.0,
          2.0,
          9.0,
          3.0,
          8.0,
          9.0,
          2.0,
          6.0,
          9.0,
        ]);
        final ipiv = Int32List(3);
        check(
          Lapack.dgetrf(
            m: 3,
            n: 2,
            a: a,
            aOffset: 1,
            lda: 3,
            ipiv: ipiv,
            ipivOffset: 1,
          ),
        ).isTrue;
        check(a[0]).equals(99.0);
        check(a[3]).equals(9.0);
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest('dgeqrf and dorgqr compute orthonormal Q and upper R', () {
      final orig = Float64List.fromList([
        12.0,
        -51.0,
        4.0,
        6.0,
        167.0,
        -68.0,
        -4.0,
        24.0,
        -41.0,
        1.0,
        2.0,
        3.0,
      ]);
      final a = Float64List.fromList(orig);
      final tau = Float64List(3);
      check(Lapack.dgeqrf(m: 4, n: 3, a: a, lda: 3, tau: tau)).isTrue;

      final r = Float64List(9);
      for (var i = 0; i < 3; i++) {
        for (var j = i; j < 3; j++) {
          r[i * 3 + j] = a[i * 3 + j];
        }
      }

      check(Lapack.dorgqr(m: 4, n: 3, k: 3, a: a, lda: 3, tau: tau)).isTrue;

      // Q^T * Q == I
      for (var i = 0; i < 3; i++) {
        for (var j = 0; j < 3; j++) {
          var dot = 0.0;
          for (var row = 0; row < 4; row++) {
            dot += a[row * 3 + i] * a[row * 3 + j];
          }
          check(dot).isCloseTo(i == j ? 1.0 : 0.0, 1e-10);
        }
      }

      // Q * R == orig
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 3; j++) {
          var sum = 0.0;
          for (var k = 0; k < 3; k++) {
            sum += a[i * 3 + k] * r[k * 3 + j];
          }
          check(sum).isCloseTo(orig[i * 3 + j], 1e-9);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest(
      'dgeev computes real and complex eigenvalues and left/right eigenvectors',
      () {
        // Mix of real (3) and complex conjugate (1 +/- 2i) eigenvalues
        final a = Float64List.fromList([
          1.0,
          -2.0,
          0.5,
          2.0,
          1.0,
          -0.3,
          0.0,
          0.0,
          3.0,
        ]);
        final wr = Float64List(3);
        final wi = Float64List(3);
        final vl = Float64List(9);
        final vr = Float64List(9);
        check(
          Lapack.dgeev(
            jobvl: EigenVectors.compute,
            jobvr: EigenVectors.compute,
            n: 3,
            a: a,
            lda: 3,
            wr: wr,
            wi: wi,
            vl: vl,
            vr: vr,
          ),
        ).isTrue;

        // Verify right and left eigenvector equations column-by-column
        var j = 0;
        while (j < 3) {
          if (wi[j] == 0.0) {
            for (var i = 0; i < 3; i++) {
              var av = 0.0;
              var uA = 0.0;
              for (var k = 0; k < 3; k++) {
                av += a[i * 3 + k] * vr[k * 3 + j];
                uA += vl[k * 3 + j] * a[k * 3 + i];
              }
              check(av).isCloseTo(wr[j] * vr[i * 3 + j], 1e-9);
              check(uA).isCloseTo(wr[j] * vl[i * 3 + j], 1e-9);
            }
            j++;
          } else {
            check(wi[j] > 0.0).isTrue;
            check(wi[j + 1]).isCloseTo(-wi[j], 1e-12);
            for (var i = 0; i < 3; i++) {
              var avRe = 0.0;
              var avIm = 0.0;
              var uARe = 0.0;
              var uAIm = 0.0;
              for (var k = 0; k < 3; k++) {
                avRe += a[i * 3 + k] * vr[k * 3 + j];
                avIm += a[i * 3 + k] * vr[k * 3 + j + 1];
                // u^H * A = (vl[:,j]^T - i*vl[:,j+1]^T) * A
                uARe += vl[k * 3 + j] * a[k * 3 + i];
                uAIm -= vl[k * 3 + j + 1] * a[k * 3 + i];
              }
              final rhsRRe = wr[j] * vr[i * 3 + j] - wi[j] * vr[i * 3 + j + 1];
              final rhsRIm = wr[j] * vr[i * 3 + j + 1] + wi[j] * vr[i * 3 + j];
              check(avRe).isCloseTo(rhsRRe, 1e-9);
              check(avIm).isCloseTo(rhsRIm, 1e-9);

              // lambda * u^H = (wr + i*wi) * (vl[:,j] - i*vl[:,j+1])
              final rhsLRe = wr[j] * vl[i * 3 + j] + wi[j] * vl[i * 3 + j + 1];
              final rhsLIm = wi[j] * vl[i * 3 + j] - wr[j] * vl[i * 3 + j + 1];
              check(uARe).isCloseTo(rhsLRe, 1e-9);
              check(uAIm).isCloseTo(rhsLIm, 1e-9);
            }
            j += 2;
          }
        }
      },
      isSupported: Lapack.isAvailable,
    );
  });

  group('Lapack Single-Precision', () {
    accelerationTest(
      'spotrf factors symmetric positive definite matrix (upper)',
      () {
        final a = Float32List.fromList([
          4.0,
          12.0,
          -16.0,
          99.0,
          37.0,
          -43.0,
          99.0,
          99.0,
          98.0,
        ]);
        check(Lapack.spotrf(uplo: MatrixTriangle.upper, n: 3, a: a, lda: 3))
            .isTrue;
        check(a[0]).isCloseTo(2.0, 1e-4);
        check(a[1]).isCloseTo(6.0, 1e-4);
        check(a[2]).isCloseTo(-8.0, 1e-4);
        check(a[4]).isCloseTo(1.0, 1e-4);
        check(a[5]).isCloseTo(5.0, 1e-4);
        check(a[8]).isCloseTo(3.0, 1e-4);
        check(a[3]).equals(99.0);
        check(a[6]).equals(99.0);
        check(a[7]).equals(99.0);
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest(
      'spotrf factors symmetric positive definite matrix (lower)',
      () {
        final a = Float32List.fromList([
          4.0,
          99.0,
          99.0,
          12.0,
          37.0,
          99.0,
          -16.0,
          -43.0,
          98.0,
        ]);
        check(Lapack.spotrf(uplo: MatrixTriangle.lower, n: 3, a: a, lda: 3))
            .isTrue;
        check(a[0]).isCloseTo(2.0, 1e-4);
        check(a[3]).isCloseTo(6.0, 1e-4);
        check(a[4]).isCloseTo(1.0, 1e-4);
        check(a[6]).isCloseTo(-8.0, 1e-4);
        check(a[7]).isCloseTo(5.0, 1e-4);
        check(a[8]).isCloseTo(3.0, 1e-4);
        check(a[1]).equals(99.0);
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest(
      'spotrf returns false on non-positive-definite matrix',
      () {
        final a = Float32List.fromList([1.0, 2.0, 2.0, 1.0]);
        check(Lapack.spotrf(uplo: MatrixTriangle.upper, n: 2, a: a, lda: 2))
            .isFalse;
      },
      isSupported: Lapack.isAvailable,
    );

    test('spotrf validates uplo, n, and bounds', () {
      final a = Float32List(4);
      check(
        () => Lapack.spotrf(uplo: MatrixTriangle.upper, n: -1, a: a, lda: 2),
      ).throws<ArgumentError>();
      check(() => Lapack.spotrf(uplo: MatrixTriangle.upper, n: 2, a: a, lda: 1))
          .throws<ArgumentError>();
    });

    accelerationTest('sgetrf factorizes matrix with partial pivoting', () {
      final a = Float32List.fromList([0.0, 2.0, 1.0, 3.0]);
      final ipiv = Int32List(2);
      check(Lapack.sgetrf(m: 2, n: 2, a: a, lda: 2, ipiv: ipiv)).isTrue;
      check(ipiv[0]).equals(1);
      check(a[0]).isCloseTo(1.0, 1e-5);
      check(a[1]).isCloseTo(3.0, 1e-5);
      check(a[2]).isCloseTo(0.0, 1e-5);
      check(a[3]).isCloseTo(2.0, 1e-5);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('sgetrf returns false on singular matrix', () {
      final a = Float32List.fromList([1.0, 2.0, 2.0, 4.0]);
      final ipiv = Int32List(2);
      check(Lapack.sgetrf(m: 2, n: 2, a: a, lda: 2, ipiv: ipiv)).isFalse;
    }, isSupported: Lapack.isAvailable);

    test('sgetrf validates dimensions and ipiv length', () {
      final a = Float32List(4);
      check(() => Lapack.sgetrf(m: -1, n: 2, a: a, lda: 2, ipiv: Int32List(2)))
          .throws<ArgumentError>();
      check(() => Lapack.sgetrf(m: 2, n: -1, a: a, lda: 2, ipiv: Int32List(2)))
          .throws<ArgumentError>();
      check(() => Lapack.sgetrf(m: 2, n: 2, a: a, lda: 2, ipiv: Int32List(1)))
          .throws<RangeError>();
    });

    accelerationTest(
      'sgesv solves general square system with multiple RHS',
      () {
        final a = Float32List.fromList([2.0, 1.0, 1.0, 3.0]);
        final aCopy = Float32List.fromList(a);
        final b = Float32List.fromList([4.0, 5.0, 7.0, 10.0]);
        check(Lapack.sgesv(n: 2, nrhs: 2, a: a, lda: 2, b: b, ldb: 2)).isTrue;
        check(a).deepEquals(aCopy);
        check(b[0]).isCloseTo(1.0, 1e-4);
        check(b[1]).isCloseTo(1.0, 1e-4);
        check(b[2]).isCloseTo(2.0, 1e-4);
        check(b[3]).isCloseTo(3.0, 1e-4);
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest('sgesv returns false on singular matrix', () {
      final a = Float32List.fromList([1.0, 2.0, 2.0, 4.0]);
      final b = Float32List.fromList([3.0, 6.0]);
      check(Lapack.sgesv(n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1)).isFalse;
    }, isSupported: Lapack.isAvailable);

    test('sgesv validates dimensions and bounds', () {
      final a = Float32List(4);
      final b = Float32List(2);
      check(() => Lapack.sgesv(n: -1, nrhs: 1, a: a, lda: 2, b: b, ldb: 1))
          .throws<ArgumentError>();
      check(() => Lapack.sgesv(n: 2, nrhs: -1, a: a, lda: 2, b: b, ldb: 1))
          .throws<ArgumentError>();
    });

    accelerationTest('sgels solves overdetermined least-squares system', () {
      final a = Float32List.fromList([1.0, 1.0, 1.0, 2.0, 1.0, 3.0]);
      final b = Float32List.fromList([6.0, 0.0, 0.0]);
      check(Lapack.sgels(m: 3, n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1))
          .isTrue;
      check(b[0]).isCloseTo(8.0, 1e-4);
      check(b[1]).isCloseTo(-3.0, 1e-4);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('sgels solves underdetermined minimum-norm system', () {
      final a = Float32List.fromList([1.0, 1.0, 1.0]);
      final b = Float32List.fromList([3.0, 0.0, 0.0]);
      check(Lapack.sgels(m: 1, n: 3, nrhs: 1, a: a, lda: 3, b: b, ldb: 1))
          .isTrue;
      check(b[0]).isCloseTo(1.0, 1e-4);
      check(b[1]).isCloseTo(1.0, 1e-4);
      check(b[2]).isCloseTo(1.0, 1e-4);
    }, isSupported: Lapack.isAvailable);

    test('sgels validates dimensions', () {
      final a = Float32List(4);
      final b = Float32List(2);
      check(
        () => Lapack.sgels(m: -1, n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1),
      ).throws<ArgumentError>();
      check(
        () => Lapack.sgels(m: 2, n: -1, nrhs: 1, a: a, lda: 2, b: b, ldb: 1),
      ).throws<ArgumentError>();
      check(
        () => Lapack.sgels(m: 2, n: 2, nrhs: -1, a: a, lda: 2, b: b, ldb: 1),
      ).throws<ArgumentError>();
    });

    accelerationTest(
      'sgesvd computes full SVD and reconstructs input matrix',
      () {
        final orig = Float32List.fromList([3.0, 2.0, 2.0, 2.0, 3.0, -2.0]);
        final a = Float32List.fromList(orig);
        final s = Float32List(2);
        final u = Float32List(4);
        final vt = Float32List(9);
        check(Lapack.sgesvd(m: 2, n: 3, a: a, lda: 3, s: s, u: u, vt: vt))
            .isTrue;
        check(s[0]).isCloseTo(5.0, 1e-4);
        check(s[1]).isCloseTo(3.0, 1e-4);

        for (var i = 0; i < 2; i++) {
          for (var j = 0; j < 3; j++) {
            var sum = 0.0;
            for (var k = 0; k < 2; k++) {
              sum += u[i * 2 + k] * s[k] * vt[k * 3 + j];
            }
            check(sum).isCloseTo(orig[i * 3 + j], 1e-4);
          }
        }
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest(
      'sgesvd thin SVD (jobu: S, jobvt: S) reconstructs tall and wide matrices',
      () {
        final orig = Float32List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
        final a = Float32List.fromList(orig);
        final s = Float32List(2);
        final u = Float32List(3 * 2);
        final vt = Float32List(2 * 2);
        check(
          Lapack.sgesvd(
            jobu: SvdVectors.economy,
            jobvt: SvdVectors.economy,
            m: 3,
            n: 2,
            a: a,
            lda: 2,
            s: s,
            u: u,
            vt: vt,
          ),
        ).isTrue;
        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 2; j++) {
            var sum = 0.0;
            for (var k = 0; k < 2; k++) {
              sum += u[i * 2 + k] * s[k] * vt[k * 2 + j];
            }
            check(sum).isCloseTo(orig[i * 2 + j], 1e-4);
          }
        }
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest(
      'thin dgesvd and sgesvd preserve strided ldu/ldvt padding elements',
      () {
        const sentinel64 = -999.25;
        final a64 = Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
        final s64 = Float64List(2);
        final u64 = Float64List(3 * 4)..fillRange(0, 12, sentinel64);
        final vt64 = Float64List(2 * 4)..fillRange(0, 8, sentinel64);
        check(
          Lapack.dgesvd(
            jobu: SvdVectors.economy,
            jobvt: SvdVectors.economy,
            m: 3,
            n: 2,
            a: a64,
            lda: 2,
            s: s64,
            u: u64,
            ldu: 4,
            vt: vt64,
            ldvt: 4,
          ),
        ).isTrue;
        for (var i = 0; i < 3; i++) {
          check(u64[i * 4 + 2]).equals(sentinel64);
          check(u64[i * 4 + 3]).equals(sentinel64);
        }
        for (var i = 0; i < 2; i++) {
          check(vt64[i * 4 + 2]).equals(sentinel64);
          check(vt64[i * 4 + 3]).equals(sentinel64);
        }

        const sentinel32 = -125.5;
        final a32 = Float32List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
        final s32 = Float32List(2);
        final u32 = Float32List(3 * 4)..fillRange(0, 12, sentinel32);
        final vt32 = Float32List(2 * 4)..fillRange(0, 8, sentinel32);
        check(
          Lapack.sgesvd(
            jobu: SvdVectors.economy,
            jobvt: SvdVectors.economy,
            m: 3,
            n: 2,
            a: a32,
            lda: 2,
            s: s32,
            u: u32,
            ldu: 4,
            vt: vt32,
            ldvt: 4,
          ),
        ).isTrue;
        for (var i = 0; i < 3; i++) {
          check(u32[i * 4 + 2]).equals(sentinel32);
          check(u32[i * 4 + 3]).equals(sentinel32);
        }
        for (var i = 0; i < 2; i++) {
          check(vt32[i * 4 + 2]).equals(sentinel32);
          check(vt32[i * 4 + 3]).equals(sentinel32);
        }
      },
      isSupported: Lapack.isAvailable,
    );

    accelerationTest(
      'sgesvd computes singular values only when jobu and jobvt are N',
      () {
        final a = Float32List.fromList([3.0, 0.0, 0.0, 4.0]);
        final s = Float32List(2);
        check(
          Lapack.sgesvd(
            jobu: SvdVectors.none,
            jobvt: SvdVectors.none,
            m: 2,
            n: 2,
            a: a,
            lda: 2,
            s: s,
          ),
        ).isTrue;
        check(s[0]).isCloseTo(4.0, 1e-4);
        check(s[1]).isCloseTo(3.0, 1e-4);
      },
      isSupported: Lapack.isAvailable,
    );

    test('sgesvd validates job flags and required buffers', () {
      final a = Float32List(4);
      final s = Float32List(2);
      check(() => Lapack.sgesvd(m: -1, n: 2, a: a, lda: 2, s: s))
          .throws<ArgumentError>();
      check(() => Lapack.sgesvd(m: 2, n: -1, a: a, lda: 2, s: s))
          .throws<ArgumentError>();
      check(
        () => Lapack.sgesvd(
          jobu: SvdVectors.all,
          jobvt: SvdVectors.none,
          m: 2,
          n: 2,
          a: a,
          lda: 2,
          s: s,
          u: null,
        ),
      ).throws<ArgumentError>();
      check(
        () => Lapack.sgesvd(
          jobu: SvdVectors.none,
          jobvt: SvdVectors.all,
          m: 2,
          n: 2,
          a: a,
          lda: 2,
          s: s,
          vt: null,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('Lapack Complex (zgesv & zgeev)', () {
    accelerationTest('zgesv solves square complex system with pivoting', () {
      // [0, 1+i; 2-i, 1] * [[1; 2i], [i; 1]] = [[-2+2i; 2-i], [1+i; 1+2i]]?
      // Compute directly:
      // col 0: x0 = [1, 2i] -> b0 = [(1+i)*(2i) = -2+2i, (2-i)*1 + 1*(2i) = 2+i]
      // col 1: x1 = [i, 1] -> b1 = [(1+i)*1 = 1+i, (2-i)*i + 1 = 2+2i]
      final orig = Float64ComplexList.fromList([
        Complex.zero,
        const Complex(1, 1),
        const Complex(2, -1),
        Complex.one,
      ]);
      final a = Float64ComplexList.fromList(orig);
      final ipiv = Int32List(2);
      final b = Float64ComplexList.fromList([
        const Complex(-2, 2),
        const Complex(1, 1),
        const Complex(2, 1),
        const Complex(2, 2),
      ]);
      check(Lapack.zgesv(n: 2, nrhs: 2, a: a, lda: 2, ipiv: ipiv, b: b, ldb: 2))
          .isTrue;
      check(a).deepEquals(orig);
      check(ipiv[0]).equals(1);
      check(b[0].a).isCloseTo(1.0, 1e-10);
      check(b[0].b).isCloseTo(0.0, 1e-10);
      check(b[2].a).isCloseTo(0.0, 1e-10);
      check(b[2].b).isCloseTo(2.0, 1e-10);
      check(b[1].a).isCloseTo(0.0, 1e-10);
      check(b[1].b).isCloseTo(1.0, 1e-10);
      check(b[3].a).isCloseTo(1.0, 1e-10);
      check(b[3].b).isCloseTo(0.0, 1e-10);
    }, isSupported: Lapack.isAvailable);

    accelerationTest('zgesv returns false on singular complex matrix', () {
      final a = Float64ComplexList.fromList([
        const Complex(1, 1),
        const Complex(2, 2),
        const Complex(2, 2),
        const Complex(4, 4),
      ]);
      final b = Float64ComplexList.fromList([Complex.one, const Complex(2, 0)]);
      check(Lapack.zgesv(n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1)).isFalse;
    }, isSupported: Lapack.isAvailable);

    test('zgesv validates dimensions and ipiv bounds', () {
      final a = Float64ComplexList(4);
      final b = Float64ComplexList(2);
      check(() => Lapack.zgesv(n: -1, nrhs: 1, a: a, lda: 2, b: b, ldb: 1))
          .throws<ArgumentError>();
      check(() => Lapack.zgesv(n: 2, nrhs: -1, a: a, lda: 2, b: b, ldb: 1))
          .throws<ArgumentError>();
      check(
        () => Lapack.zgesv(
          n: 2,
          nrhs: 1,
          a: a,
          lda: 2,
          ipiv: Int32List(1),
          b: b,
          ldb: 1,
        ),
      ).throws<RangeError>();
    });

    accelerationTest('zgeev computes eigenvalues and left/right eigenvectors of general complex matrix', () {
      final a = Float64ComplexList.fromList([
        const Complex(2, 1),
        const Complex(1, -1),
        const Complex(0.5, 0.2),
        const Complex(0, 2),
        const Complex(3, -2),
        const Complex(1, 0),
        const Complex(1, 0.5),
        const Complex(0, -1),
        const Complex(-1, 4),
      ]);
      final w = Float64ComplexList(3);
      final vl = Float64ComplexList(9);
      final vr = Float64ComplexList(9);
      check(
        Lapack.zgeev(
          jobvl: EigenVectors.compute,
          jobvr: EigenVectors.compute,
          n: 3,
          a: a,
          lda: 3,
          w: w,
          vl: vl,
          vr: vr,
        ),
      ).isTrue;

      for (var j = 0; j < 3; j++) {
        final lam = w[j];
        for (var i = 0; i < 3; i++) {
          var av = Complex.zero;
          var uA = Complex.zero;
          for (var k = 0; k < 3; k++) {
            av += a[i * 3 + k] * vr[k * 3 + j];
            uA += vl[k * 3 + j].conjugate() * a[k * 3 + i];
          }
          final lamVr = lam * vr[i * 3 + j];
          check(av.a).isCloseTo(lamVr.a, 1e-9);
          check(av.b).isCloseTo(lamVr.b, 1e-9);
          final lamVlH = lam * vl[i * 3 + j].conjugate();
          check(uA.a).isCloseTo(lamVlH.a, 1e-9);
          check(uA.b).isCloseTo(lamVlH.b, 1e-9);
        }
      }
    }, isSupported: Lapack.isAvailable);

    accelerationTest('zgeev computes real eigenvalues of Hermitian matrix', () {
      final a = Float64ComplexList.fromList([
        const Complex(2, 0),
        const Complex(0, -1),
        const Complex(0, 1),
        const Complex(2, 0),
      ]);
      final w = Float64ComplexList(2);
      final vr = Float64ComplexList(4);
      check(
        Lapack.zgeev(
          jobvr: EigenVectors.compute,
          n: 2,
          a: a,
          lda: 2,
          w: w,
          vr: vr,
        ),
      ).isTrue;
      final reals = [w[0].a.toDouble(), w[1].a.toDouble()]..sort();
      check(reals[0]).isCloseTo(1.0, 1e-10);
      check(reals[1]).isCloseTo(3.0, 1e-10);
      check(w[0].b.abs()).isCloseTo(0.0, 1e-10);
      check(w[1].b.abs()).isCloseTo(0.0, 1e-10);
    }, isSupported: Lapack.isAvailable);

    accelerationTest(
      'zgeev handles cyclic permutation matrix (exceptional shift)',
      () {
        final a = Float64ComplexList.fromList([
          Complex.zero,
          Complex.one,
          Complex.zero,
          Complex.zero,
          Complex.zero,
          Complex.one,
          Complex.one,
          Complex.zero,
          Complex.zero,
        ]);
        final w = Float64ComplexList(3);
        check(Lapack.zgeev(n: 3, a: a, lda: 3, w: w)).isTrue;
        for (var j = 0; j < 3; j++) {
          final lam = w[j];
          final lam3 = lam * lam * lam;
          check(lam3.a).isCloseTo(1.0, 1e-10);
          check(lam3.b).isCloseTo(0.0, 1e-10);
        }
      },
      isSupported: Lapack.isAvailable,
    );

    test('zgeev validates job flags, n, and buffers', () {
      final a = Float64ComplexList(4);
      final w = Float64ComplexList(2);
      check(() => Lapack.zgeev(n: -1, a: a, lda: 2, w: w))
          .throws<ArgumentError>();
      check(
        () => Lapack.zgeev(
          jobvl: EigenVectors.compute,
          n: 2,
          a: a,
          lda: 2,
          w: w,
          vl: null,
        ),
      ).throws<ArgumentError>();
      check(
        () => Lapack.zgeev(
          jobvr: EigenVectors.compute,
          n: 2,
          a: a,
          lda: 2,
          w: w,
          vr: null,
        ),
      ).throws<ArgumentError>();
    });

    accelerationTest('dgesvd, sgesvd, dgeev, and zgeev handle zero dimensions with default leading dimensions', () {
      check(
        Lapack.dgesvd(
          m: 0,
          n: 0,
          a: Float64List(0),
          lda: 1,
          s: Float64List(0),
          u: Float64List(0),
          vt: Float64List(0),
        ),
      ).isTrue;
      check(
        Lapack.dgesvd(
          jobu: SvdVectors.economy,
          jobvt: SvdVectors.economy,
          m: 3,
          n: 0,
          a: Float64List(0),
          lda: 1,
          s: Float64List(0),
          u: Float64List(0),
          vt: Float64List(0),
        ),
      ).isTrue;
      check(
        Lapack.sgesvd(
          m: 0,
          n: 0,
          a: Float32List(0),
          lda: 1,
          s: Float32List(0),
          u: Float32List(0),
          vt: Float32List(0),
        ),
      ).isTrue;
      check(
        Lapack.dgeev(
          jobvl: EigenVectors.compute,
          jobvr: EigenVectors.compute,
          n: 0,
          a: Float64List(0),
          lda: 1,
          wr: Float64List(0),
          wi: Float64List(0),
          vl: Float64List(0),
          vr: Float64List(0),
        ),
      ).isTrue;
      check(
        Lapack.zgeev(
          jobvl: EigenVectors.compute,
          jobvr: EigenVectors.compute,
          n: 0,
          a: Float64ComplexList(0),
          lda: 1,
          w: Float64ComplexList(0),
          vl: Float64ComplexList(0),
          vr: Float64ComplexList(0),
        ),
      ).isTrue;
    }, isSupported: Lapack.isAvailable);
  });
}
