@TestOn('vm')
library;

import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/src/acceleration/utils/library_loader_ffi.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void _withDynamicLookup(void Function() body) {
  final prevMode = AccelerationManager.mode;
  useDynamicLookupOverride = true;
  AccelerationManager.mode = AccelerationMode.accelerated;
  try {
    body();
  } finally {
    useDynamicLookupOverride = null;
    AccelerationManager.mode = prevMode;
  }
}

void main() {
  group('lookupSymbol & useDynamicLookup', () {
    test('lookupSymbol returns null for missing symbol', () {
      check(
        lookupSymbol<ffi.Void>(
          'definitely_missing_symbol_xyz',
          platformBlasLibraries,
        ),
      ).isNull;
    });

    test('lookupSymbol resolves cblas_ddot when BLAS is available', () {
      if (!Blas.isAvailable) return;
      final ptr = lookupSymbol<ffi.Void>('cblas_ddot', platformBlasLibraries);
      check(ptr).isNotNull();
    });

    test('useDynamicLookupOverride toggles and resets cleanly', () {
      try {
        useDynamicLookupOverride = true;
        check(useDynamicLookup).isTrue;
        useDynamicLookupOverride = false;
        check(useDynamicLookup).isFalse;
      } finally {
        useDynamicLookupOverride = null;
      }
    });
  });

  group('DynamicLookup BLAS Level 1', () {
    test('ddot and sdot match dart mode', () {
      if (!Blas.isAvailable) return;
      _withDynamicLookup(() {
        final xd = Float64List.fromList([0.0, 1.0, 2.0, 3.0, 4.0]);
        final yd = Float64List.fromList([0.0, 5.0, 6.0, 7.0, 8.0]);
        check(
          Blas.ddot(
            n: 3,
            x: xd,
            xOffset: 1,
            incX: 1,
            y: yd,
            yOffset: 2,
            incY: 1,
          ),
        ).isCloseTo(44.0, 1e-12);

        final xs = Float32List.fromList([1.0, 2.0, 3.0]);
        final ys = Float32List.fromList([4.0, 5.0, 6.0]);
        check(
          Blas.sdot(
            n: 3,
            x: xs,
            xOffset: 0,
            incX: 1,
            y: ys,
            yOffset: 0,
            incY: 1,
          ),
        ).isCloseTo(32.0, 1e-5);
      });
    });

    test('dnrm2 and snrm2 match Euclidean norm', () {
      if (!Blas.isAvailable) return;
      _withDynamicLookup(() {
        final xd = Float64List.fromList([0.0, 3.0, 4.0]);
        check(Blas.dnrm2(n: 2, x: xd, xOffset: 1, incX: 1))
            .isCloseTo(5.0, 1e-12);

        final xs = Float32List.fromList([3.0, 4.0]);
        check(Blas.snrm2(n: 2, x: xs, xOffset: 0, incX: 1))
            .isCloseTo(5.0, 1e-5);
      });
    });

    test('daxpy, saxpy, dscal, and sscal mutate target slices', () {
      if (!Blas.isAvailable) return;
      _withDynamicLookup(() {
        final xd = Float64List.fromList([1.0, 2.0, 3.0]);
        final yd = Float64List.fromList([99.0, 10.0, 20.0, 30.0]);
        Blas.daxpy(
          n: 3,
          alpha: 2.0,
          x: xd,
          xOffset: 0,
          incX: 1,
          y: yd,
          yOffset: 1,
          incY: 1,
        );
        check(yd[0]).equals(99.0);
        check(yd[1]).isCloseTo(12.0, 1e-12);
        check(yd[3]).isCloseTo(36.0, 1e-12);

        final xs = Float32List.fromList([1.0, 2.0]);
        final ys = Float32List.fromList([3.0, 4.0]);
        Blas.saxpy(n: 2, alpha: 2.0, x: xs, y: ys);
        check(ys[0]).isCloseTo(5.0, 1e-5);
        check(ys[1]).isCloseTo(8.0, 1e-5);

        Blas.dscal(n: 2, alpha: 3.0, x: xd, xOffset: 1, incX: 1);
        check(xd[0]).equals(1.0);
        check(xd[1]).isCloseTo(6.0, 1e-12);
        check(xd[2]).isCloseTo(9.0, 1e-12);

        Blas.sscal(n: 2, alpha: 2.0, x: xs);
        check(xs[0]).isCloseTo(2.0, 1e-5);
        check(xs[1]).isCloseTo(4.0, 1e-5);
      });
    });
  });

  group('DynamicLookup BLAS Level 2', () {
    test('dgemv and sgemv compute A * x + beta * y', () {
      if (!Blas.isAvailable) return;
      _withDynamicLookup(() {
        final ad = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
        final xd = Float64List.fromList([10.0, 20.0]);
        final yd = Float64List.fromList([1.0, 2.0]);
        Blas.dgemv(
          m: 2,
          n: 2,
          alpha: 1.0,
          a: ad,
          lda: 2,
          x: xd,
          beta: 1.0,
          y: yd,
        );
        check(yd[0]).isCloseTo(51.0, 1e-12);
        check(yd[1]).isCloseTo(112.0, 1e-12);

        final af = Float32List.fromList([1.0, 2.0, 3.0, 4.0]);
        final xf = Float32List.fromList([10.0, 20.0]);
        final yf = Float32List.fromList([0.0, 0.0]);
        Blas.sgemv(
          m: 2,
          n: 2,
          alpha: 1.0,
          a: af,
          lda: 2,
          x: xf,
          beta: 0.0,
          y: yf,
        );
        check(yf[0]).isCloseTo(50.0, 1e-4);
        check(yf[1]).isCloseTo(110.0, 1e-4);
      });
    });

    test(
      'dsyr2, ssyr2, dtrmv, strmv, dtrsv, and strsv match expected values',
      () {
        if (!Blas.isAvailable) return;
        _withDynamicLookup(() {
          final ad = Float64List.fromList([1.0, 0.0, 0.0, 1.0]);
          final xd = Float64List.fromList([1.0, 2.0]);
          final yd = Float64List.fromList([3.0, 4.0]);
          Blas.dsyr2(n: 2, alpha: 1.0, x: xd, y: yd, a: ad, lda: 2);
          check(ad[0]).isCloseTo(7.0, 1e-12);
          check(ad[1]).isCloseTo(10.0, 1e-12);
          check(ad[2]).isCloseTo(10.0, 1e-12);
          check(ad[3]).isCloseTo(17.0, 1e-12);

          final af = Float32List.fromList([1.0, 0.0, 0.0, 1.0]);
          final xf = Float32List.fromList([1.0, 2.0]);
          final yf = Float32List.fromList([3.0, 4.0]);
          Blas.ssyr2(n: 2, alpha: 1.0, x: xf, y: yf, a: af, lda: 2);
          check(af[1]).isCloseTo(10.0, 1e-5);

          final td = Float64List.fromList([2.0, 1.0, 0.0, 3.0]);
          final vx = Float64List.fromList([4.0, 5.0]);
          Blas.dtrmv(n: 2, a: td, lda: 2, x: vx);
          check(vx[0]).isCloseTo(13.0, 1e-12);
          check(vx[1]).isCloseTo(15.0, 1e-12);
          Blas.dtrsv(n: 2, a: td, lda: 2, x: vx);
          check(vx[0]).isCloseTo(4.0, 1e-12);
          check(vx[1]).isCloseTo(5.0, 1e-12);

          final tf = Float32List.fromList([2.0, 1.0, 0.0, 3.0]);
          final vf = Float32List.fromList([4.0, 5.0]);
          Blas.strmv(n: 2, a: tf, lda: 2, x: vf);
          check(vf[0]).isCloseTo(13.0, 1e-5);
          Blas.strsv(n: 2, a: tf, lda: 2, x: vf);
          check(vf[0]).isCloseTo(4.0, 1e-5);
        });
      },
    );
  });

  group('DynamicLookup BLAS Level 3', () {
    test(
      'dgemm, sgemm, dsyrk, ssyrk, dsymm, ssymm, dtrmm, strmm, dtrsm, strsm',
      () {
        if (!Blas.isAvailable) return;
        _withDynamicLookup(() {
          final ad = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
          final bd = Float64List.fromList([5.0, 6.0, 7.0, 8.0]);
          final cd = Float64List(4);
          Blas.dgemm(
            m: 2,
            n: 2,
            k: 2,
            alpha: 1.0,
            a: ad,
            lda: 2,
            b: bd,
            ldb: 2,
            beta: 0.0,
            c: cd,
            ldc: 2,
          );
          check(cd[0]).isCloseTo(19.0, 1e-12);
          check(cd[3]).isCloseTo(50.0, 1e-12);

          final af = Float32List.fromList([1.0, 2.0, 3.0, 4.0]);
          final bf = Float32List.fromList([5.0, 6.0, 7.0, 8.0]);
          final cf = Float32List(4);
          Blas.sgemm(
            m: 2,
            n: 2,
            k: 2,
            alpha: 1.0,
            a: af,
            lda: 2,
            b: bf,
            ldb: 2,
            beta: 0.0,
            c: cf,
            ldc: 2,
          );
          check(cf[0]).isCloseTo(19.0, 1e-4);

          final syrkD = Float64List(4);
          Blas.dsyrk(
            n: 2,
            k: 2,
            alpha: 1.0,
            a: ad,
            lda: 2,
            beta: 0.0,
            c: syrkD,
            ldc: 2,
          );
          check(syrkD[0]).isCloseTo(5.0, 1e-12);
          check(syrkD[2]).isCloseTo(11.0, 1e-12);

          final syrkF = Float32List(4);
          Blas.ssyrk(
            n: 2,
            k: 2,
            alpha: 1.0,
            a: af,
            lda: 2,
            beta: 0.0,
            c: syrkF,
            ldc: 2,
          );
          check(syrkF[0]).isCloseTo(5.0, 1e-4);

          final symD = Float64List.fromList([2.0, 1.0, 1.0, 3.0]);
          final symC = Float64List(4);
          Blas.dsymm(
            m: 2,
            n: 2,
            alpha: 1.0,
            a: symD,
            lda: 2,
            b: bd,
            ldb: 2,
            beta: 0.0,
            c: symC,
            ldc: 2,
          );
          check(symC[0]).isCloseTo(17.0, 1e-12);

          final symF = Float32List.fromList([2.0, 1.0, 1.0, 3.0]);
          final symCF = Float32List(4);
          Blas.ssymm(
            m: 2,
            n: 2,
            alpha: 1.0,
            a: symF,
            lda: 2,
            b: bf,
            ldb: 2,
            beta: 0.0,
            c: symCF,
            ldc: 2,
          );
          check(symCF[0]).isCloseTo(17.0, 1e-4);

          final triD = Float64List.fromList([2.0, 1.0, 0.0, 3.0]);
          final rhsD = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
          Blas.dtrmm(m: 2, n: 2, alpha: 1.0, a: triD, lda: 2, b: rhsD, ldb: 2);
          check(rhsD[0]).isCloseTo(5.0, 1e-12);
          Blas.dtrsm(m: 2, n: 2, alpha: 1.0, a: triD, lda: 2, b: rhsD, ldb: 2);
          check(rhsD[0]).isCloseTo(1.0, 1e-12);

          final triF = Float32List.fromList([2.0, 1.0, 0.0, 3.0]);
          final rhsF = Float32List.fromList([1.0, 2.0, 3.0, 4.0]);
          Blas.strmm(m: 2, n: 2, alpha: 1.0, a: triF, lda: 2, b: rhsF, ldb: 2);
          check(rhsF[0]).isCloseTo(5.0, 1e-4);
          Blas.strsm(m: 2, n: 2, alpha: 1.0, a: triF, lda: 2, b: rhsF, ldb: 2);
          check(rhsF[0]).isCloseTo(1.0, 1e-4);
        });
      },
    );
  });

  group('DynamicLookup LAPACK', () {
    test('dpotrf, dgesv, dgels, dsyev, ssyev, and dgesvd execute cleanly', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final spd = Float64List.fromList([4.0, 2.0, 2.0, 5.0]);
        check(Lapack.dpotrf(n: 2, a: spd, lda: 2)).isTrue;
        check(spd[0]).isCloseTo(2.0, 1e-12);
        check(spd[3]).isCloseTo(2.0, 1e-12);

        final a = Float64List.fromList([2.0, 1.0, 1.0, 3.0]);
        final b1 = Float64List.fromList([4.0, 7.0]);
        check(Lapack.dgesv(n: 2, nrhs: 1, a: a, lda: 2, b: b1, ldb: 1)).isTrue;
        check(b1[0]).isCloseTo(1.0, 1e-12);
        check(b1[1]).isCloseTo(2.0, 1e-12);

        final b2 = Float64List.fromList([4.0, 5.0, 7.0, 10.0]);
        check(Lapack.dgesv(n: 2, nrhs: 2, a: a, lda: 2, b: b2, ldb: 2)).isTrue;
        check(b2[0]).isCloseTo(1.0, 1e-12);
        check(b2[3]).isCloseTo(3.0, 1e-12);

        final lsA = Float64List.fromList([1.0, 0.0, 0.0, 1.0, 0.0, 0.0]);
        final lsB = Float64List.fromList([3.0, 4.0, 0.0]);
        check(Lapack.dgels(m: 3, n: 2, nrhs: 1, a: lsA, lda: 2, b: lsB, ldb: 1))
            .isTrue;
        check(lsB[0]).isCloseTo(3.0, 1e-12);
        check(lsB[1]).isCloseTo(4.0, 1e-12);

        final sym = Float64List.fromList([2.0, 0.0, 0.0, 5.0]);
        final w = Float64List(2);
        check(Lapack.dsyev(n: 2, a: sym, lda: 2, w: w)).isTrue;
        check(w[0]).isCloseTo(2.0, 1e-12);
        check(w[1]).isCloseTo(5.0, 1e-12);

        final symF = Float32List.fromList([2.0, 0.0, 0.0, 5.0]);
        final wF = Float32List(2);
        check(Lapack.ssyev(n: 2, a: symF, lda: 2, w: wF)).isTrue;
        check(wF[0]).isCloseTo(2.0, 1e-5);

        final svdA = Float64List.fromList([3.0, 0.0, 0.0, 4.0]);
        final s = Float64List(2);
        final u = Float64List(4);
        final vt = Float64List(4);
        check(Lapack.dgesvd(m: 2, n: 2, a: svdA, lda: 2, s: s, u: u, vt: vt))
            .isTrue;
        check(s[0]).isCloseTo(4.0, 1e-12);
        check(s[1]).isCloseTo(3.0, 1e-12);
      });
    });

    test('dgetrf and dgetri succeed under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final luA = Float64List.fromList([4.0, 7.0, 2.0, 6.0]);
        final ipiv = Int32List(2);
        check(Lapack.dgetrf(m: 2, n: 2, a: luA, lda: 2, ipiv: ipiv)).isTrue;
        check(Lapack.dgetri(n: 2, a: luA, lda: 2, ipiv: ipiv)).isTrue;
        check(luA[0]).isCloseTo(0.6, 1e-12);
        check(luA[1]).isCloseTo(-0.7, 1e-12);
      });
    });

    test('dgeqrf and dorgqr succeed under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final qrA = Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);
        final tau = Float64List(2);
        check(Lapack.dgeqrf(m: 3, n: 2, a: qrA, lda: 2, tau: tau)).isTrue;
        check(Lapack.dorgqr(m: 3, n: 2, k: 2, a: qrA, lda: 2, tau: tau)).isTrue;
        check(qrA[0] * qrA[0] + qrA[2] * qrA[2] + qrA[4] * qrA[4])
            .isCloseTo(1.0, 1e-12);
      });
    });

    test('dgeev succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final evA = Float64List.fromList([0.0, -1.0, 1.0, 0.0]);
        final wr = Float64List(2);
        final wi = Float64List(2);
        final vl = Float64List(4);
        final vr = Float64List(4);
        check(
          Lapack.dgeev(
            jobvl: EigenVectors.compute,
            jobvr: EigenVectors.compute,
            n: 2,
            a: evA,
            lda: 2,
            wr: wr,
            wi: wi,
            vl: vl,
            vr: vr,
          ),
        ).isTrue;
        check(wr[0]).isCloseTo(0.0, 1e-12);
        check(wi[0].abs()).isCloseTo(1.0, 1e-12);
      });
    });

    test('spotrf succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final spd = Float32List.fromList([4.0, 2.0, 2.0, 5.0]);
        check(Lapack.spotrf(n: 2, a: spd, lda: 2)).isTrue;
        check(spd[0]).isCloseTo(2.0, 1e-5);
        check(spd[3]).isCloseTo(2.0, 1e-5);
      });
    });

    test('sgetrf succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final luA = Float32List.fromList([4.0, 7.0, 2.0, 6.0]);
        final ipiv = Int32List(2);
        check(Lapack.sgetrf(m: 2, n: 2, a: luA, lda: 2, ipiv: ipiv)).isTrue;
        check(ipiv[0]).equals(0);
      });
    });

    test('sgesv succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final a = Float32List.fromList([2.0, 1.0, 1.0, 3.0]);
        final b = Float32List.fromList([4.0, 5.0, 7.0, 10.0]);
        check(Lapack.sgesv(n: 2, nrhs: 2, a: a, lda: 2, b: b, ldb: 2)).isTrue;
        check(b[0]).isCloseTo(1.0, 1e-4);
        check(b[3]).isCloseTo(3.0, 1e-4);
      });
    });

    test('sgels succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final a = Float32List.fromList([1.0, 0.0, 0.0, 1.0, 0.0, 0.0]);
        final b = Float32List.fromList([3.0, 4.0, 0.0]);
        check(Lapack.sgels(m: 3, n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1))
            .isTrue;
        check(b[0]).isCloseTo(3.0, 1e-4);
        check(b[1]).isCloseTo(4.0, 1e-4);
      });
    });

    test('sgesvd succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final a = Float32List.fromList([3.0, 0.0, 0.0, 4.0]);
        final s = Float32List(2);
        final u = Float32List(4);
        final vt = Float32List(4);
        check(Lapack.sgesvd(m: 2, n: 2, a: a, lda: 2, s: s, u: u, vt: vt))
            .isTrue;
        check(s[0]).isCloseTo(4.0, 1e-4);
        check(s[1]).isCloseTo(3.0, 1e-4);
      });
    });

    test('zgemv succeeds under dynamic lookup', () {
      if (!Blas.isAvailable) return;
      _withDynamicLookup(() {
        final a = Float64ComplexList.fromList([
          const Complex(1, 1),
          const Complex(2, 0),
          const Complex(0, -1),
          const Complex(1, 2),
        ]);
        final x = Float64ComplexList.fromList([
          Complex.one,
          const Complex(0, 1),
        ]);
        final y = Float64ComplexList(2);
        check(Blas.zgemv(m: 2, n: 2, a: a, lda: 2, x: x, y: y)).isTrue;
        check(y[0].a).isCloseTo(1.0, 1e-12);
        check(y[0].b).isCloseTo(3.0, 1e-12);
      });
    });

    test('zgemm succeeds under dynamic lookup', () {
      if (!Blas.isAvailable) return;
      _withDynamicLookup(() {
        final a = Float64ComplexList.fromList([
          const Complex(1, 1),
          Complex.zero,
          Complex.zero,
          const Complex(2, -1),
        ]);
        final b = Float64ComplexList.fromList([
          const Complex(2, 0),
          const Complex(0, 1),
          const Complex(1, 1),
          Complex.one,
        ]);
        final c = Float64ComplexList(4);
        check(
          Blas.zgemm(
            m: 2,
            n: 2,
            k: 2,
            a: a,
            lda: 2,
            b: b,
            ldb: 2,
            c: c,
            ldc: 2,
          ),
        ).isTrue;
        check(c[0].a).isCloseTo(2.0, 1e-12);
        check(c[0].b).isCloseTo(2.0, 1e-12);
      });
    });

    test('zgesv succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
        final a = Float64ComplexList.fromList([
          const Complex(2, 1),
          Complex.one,
          Complex.one,
          const Complex(3, -1),
        ]);
        final b = Float64ComplexList.fromList([
          const Complex(3, 1),
          const Complex(4, -1),
        ]);
        check(Lapack.zgesv(n: 2, nrhs: 1, a: a, lda: 2, b: b, ldb: 1)).isTrue;
        check(b[0].a).isCloseTo(1.0, 1e-12);
        check(b[1].a).isCloseTo(1.0, 1e-12);
      });
    });

    test('zgeev succeeds under dynamic lookup', () {
      if (!Lapack.isAvailable) return;
      _withDynamicLookup(() {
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
        check(w[0].b.abs()).isCloseTo(0.0, 1e-10);
      });
    });
  });
}
