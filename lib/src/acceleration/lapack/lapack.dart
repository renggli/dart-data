import 'dart:math' as math;
import 'dart:typed_data';

import '../../type/types/complex.dart';
import '../blas/blas_validation.dart';
import '../blas/cblas_constants.dart';
import '../utils/dispatcher.dart';
import 'lapack_dart.dart';
import 'lapack_stub.dart' if (dart.library.ffi) 'lapack_native.dart';

/// Linear Algebra Package (LAPACK) decomposition, factorization, and system
/// solvers.
///
/// Automatically routes execution between native LAPACK (via FFI) and optimized
/// pure Dart fallbacks according to acceleration mode.
abstract final class Lapack {
  /// Whether native LAPACK is available on the current platform.
  static bool get isAvailable => LapackNative.isAvailable;

  /// Computes the Cholesky factorization of a symmetric positive-definite
  /// matrix A in-place: `A = U^T * U` (upper) or `A = L * L^T` (lower).
  ///
  /// Only the triangle selected by [uplo] is read and overwritten; returns
  /// `false` if any referenced entry is non-finite or the matrix is not
  /// strictly positive definite.
  static bool dpotrf({
    int uplo = cblasUpper,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
  }) {
    checkBlasUplo(uplo);
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dpotrf',
      isAvailable: LapackNative.hasDpotrf,
      accelerate: () => LapackNative.dpotrf(
        uplo: uplo,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
      ),
      fallback: () =>
          LapackDart.dpotrf(uplo: uplo, n: n, a: a, aOffset: aOffset, lda: lda),
    );
  }

  /// Solves the general linear system `A * X = B` for a square `n x n` matrix
  /// [a] and right-hand side matrix [b] using LU decomposition with partial
  /// pivoting.
  ///
  /// Copies [a] internally so [a] is left unmodified, and overwrites [b] with
  /// the solution `X`. Returns `false` if [a] is singular or any input entry
  /// is non-finite.
  static bool dgesv({
    required int n,
    required int nrhs,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List b,
    int bOffset = 0,
    required int ldb,
  }) {
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    if (nrhs < 0) {
      throw ArgumentError.value(
        nrhs,
        'nrhs',
        'Number of right-hand sides must be non-negative',
      );
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasMatrixLeadingDim(ldb, 'ldb', nrhs);
    checkBlasMatrixBounds(b.length, n, nrhs, bOffset, ldb, 'b');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgesv',
      isAvailable: LapackNative.hasDgesv,
      accelerate: () => LapackNative.dgesv(
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => LapackDart.dgesv(
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Solves full-rank overdetermined (`m >= n`) or minimum-norm underdetermined
  /// (`m < n`) linear least-squares problems `min ||A * X - B||_2` via QR or
  /// LQ factorization.
  ///
  /// Leaves [a] unmodified and overwrites the leading `n x nrhs` rows of [b]
  /// with `X`. Returns `false` if [a] is rank-deficient or any input is
  /// non-finite.
  static bool dgels({
    required int m,
    required int n,
    required int nrhs,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List b,
    int bOffset = 0,
    required int ldb,
  }) {
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    if (nrhs < 0) {
      throw ArgumentError.value(
        nrhs,
        'nrhs',
        'Number of right-hand sides must be non-negative',
      );
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final maxMN = m > n ? m : n;
    checkBlasMatrixLeadingDim(ldb, 'ldb', nrhs);
    checkBlasMatrixBounds(b.length, maxMN, nrhs, bOffset, ldb, 'b');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgels',
      isAvailable: LapackNative.hasDgels,
      accelerate: () => LapackNative.dgels(
        m: m,
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => LapackDart.dgels(
        m: m,
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Computes all eigenvalues and, optionally, eigenvectors of a symmetric
  /// matrix for [Float64List].
  static bool dsyev({
    String jobz = 'V',
    int uplo = cblasUpper,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List w,
    int wOffset = 0,
  }) {
    final normJobz = jobz.toUpperCase();
    if (normJobz != 'V' && normJobz != 'N') {
      throw ArgumentError.value(jobz, 'jobz', "Must be 'V' or 'N'");
    }
    checkBlasUplo(uplo);
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(wOffset, w.length, 'wOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(w.length, n, wOffset, 1, 'w');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dsyev',
      isAvailable: LapackNative.hasDsyev,
      accelerate: () => LapackNative.dsyev(
        jobz: jobz,
        uplo: uplo,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        w: w,
        wOffset: wOffset,
      ),
      fallback: () => LapackDart.dsyev(
        jobz: jobz,
        uplo: uplo,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        w: w,
        wOffset: wOffset,
      ),
    );
  }

  /// Computes all eigenvalues and, optionally, eigenvectors of a symmetric
  /// matrix for [Float32List].
  static bool ssyev({
    String jobz = 'V',
    int uplo = cblasUpper,
    required int n,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List w,
    int wOffset = 0,
  }) {
    final normJobz = jobz.toUpperCase();
    if (normJobz != 'V' && normJobz != 'N') {
      throw ArgumentError.value(jobz, 'jobz', "Must be 'V' or 'N'");
    }
    checkBlasUplo(uplo);
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(wOffset, w.length, 'wOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(w.length, n, wOffset, 1, 'w');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'ssyev',
      isAvailable: LapackNative.hasSsyev,
      accelerate: () => LapackNative.ssyev(
        jobz: jobz,
        uplo: uplo,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        w: w,
        wOffset: wOffset,
      ),
      fallback: () => LapackDart.ssyev(
        jobz: jobz,
        uplo: uplo,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        w: w,
        wOffset: wOffset,
      ),
    );
  }

  /// Computes the Singular Value Decomposition (SVD) of an `m x n` matrix
  /// `A = U * Sigma * V^T`.
  ///
  /// Leaves [a] unmodified.
  ///
  /// - [jobu]: `'A'` to compute all `m` left singular vectors (`m x m`) in [u],
  ///   `'S'` to compute the first `min(m, n)` left singular vectors
  ///   (`m x min(m, n)`) in [u], or `'N'` for none.
  /// - [jobvt]: `'A'` to compute all `n` right singular vectors (`n x n`) in
  ///   [vt], `'S'` to compute the first `min(m, n)` right singular vectors
  ///   (`min(m, n) x n`) in [vt], or `'N'` for none.
  /// - [m]: Number of rows in `A`.
  /// - [n]: Number of columns in `A`.
  /// - [a]: `m x n` matrix in row-major layout with leading dimension [lda].
  /// - [lda]: Leading dimension of `A`, `lda >= max(1, n)`.
  /// - [s]: Output buffer for singular values `s_0 >= ... >= s_{min(m,n)-1} >= 0`.
  /// - [u]: Output buffer for left singular vectors if [jobu] is `'A'` or `'S'`.
  /// - [ldu]: Leading dimension of `U`, `ldu >= max(1, uCols)` where `uCols` is
  ///   `m` for `'A'` and `min(m, n)` for `'S'`.
  /// - [vt]: Output buffer for right singular vectors if [jobvt] is `'A'` or
  ///   `'S'`.
  /// - [ldvt]: Leading dimension of `V^T`, `ldvt >= max(1, n)`.
  static bool dgesvd({
    String jobu = 'A',
    String jobvt = 'A',
    required int m,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List s,
    int sOffset = 0,
    Float64List? u,
    int uOffset = 0,
    int? ldu,
    Float64List? vt,
    int vtOffset = 0,
    int? ldvt,
  }) {
    final normJobu = jobu.toUpperCase();
    if (normJobu != 'A' && normJobu != 'S' && normJobu != 'N') {
      throw ArgumentError.value(jobu, 'jobu', "Must be 'A', 'S', or 'N'");
    }
    final normJobvt = jobvt.toUpperCase();
    if (normJobvt != 'A' && normJobvt != 'S' && normJobvt != 'N') {
      throw ArgumentError.value(jobvt, 'jobvt', "Must be 'A', 'S', or 'N'");
    }
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final minMN = math.min(m, n);
    checkBlasOffset(sOffset, s.length, 'sOffset');
    checkBlasVectorBounds(s.length, minMN, sOffset, 1, 's');

    final uCols = normJobu == 'A' ? m : (normJobu == 'S' ? minMN : 0);
    final effLdu = ldu ?? uCols;
    if (normJobu != 'N') {
      if (u == null) throw ArgumentError.notNull('u');
      checkBlasOffset(uOffset, u.length, 'uOffset');
      checkBlasMatrixLeadingDim(effLdu, 'ldu', uCols);
      checkBlasMatrixBounds(u.length, m, uCols, uOffset, effLdu, 'u');
    }

    final vtRows = normJobvt == 'A' ? n : (normJobvt == 'S' ? minMN : 0);
    final effLdvt = ldvt ?? n;
    if (normJobvt != 'N') {
      if (vt == null) throw ArgumentError.notNull('vt');
      checkBlasOffset(vtOffset, vt.length, 'vtOffset');
      checkBlasMatrixLeadingDim(effLdvt, 'ldvt', n);
      checkBlasMatrixBounds(vt.length, vtRows, n, vtOffset, effLdvt, 'vt');
    }

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgesvd',
      isAvailable: LapackNative.hasDgesvd,
      accelerate: () => LapackNative.dgesvd(
        jobu: normJobu,
        jobvt: normJobvt,
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        s: s,
        sOffset: sOffset,
        u: u,
        uOffset: uOffset,
        ldu: effLdu,
        vt: vt,
        vtOffset: vtOffset,
        ldvt: effLdvt,
      ),
      fallback: () => LapackDart.dgesvd(
        jobu: normJobu,
        jobvt: normJobvt,
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        s: s,
        sOffset: sOffset,
        u: u,
        uOffset: uOffset,
        ldu: effLdu,
        vt: vt,
        vtOffset: vtOffset,
        ldvt: effLdvt,
      ),
    );
  }

  /// Computes the LU factorization of a general `m x n` matrix `A` in-place
  /// using partial pivoting with row interchanges: `P * A = L * U`.
  ///
  /// Stores 0-based pivot indices in [ipiv] (row `k` was interchanged with
  /// row `ipiv[ipivOffset + k]`). Returns `false` if the matrix is singular or
  /// contains non-finite entries.
  static bool dgetrf({
    required int m,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Int32List ipiv,
    int ipivOffset = 0,
  }) {
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final minMN = math.min(m, n);
    checkBlasOffset(ipivOffset, ipiv.length, 'ipivOffset');
    checkBlasVectorBounds(ipiv.length, minMN, ipivOffset, 1, 'ipiv');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgetrf',
      isAvailable: LapackNative.hasDgetrf,
      accelerate: () => LapackNative.dgetrf(
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
      ),
      fallback: () => LapackDart.dgetrf(
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
      ),
    );
  }

  /// Computes the inverse of an `n x n` matrix `A` in-place using the LU
  /// factorization `(a, ipiv)` computed by [dgetrf].
  ///
  /// Expects 0-based pivot indices in [ipiv]. Returns `false` if the matrix is
  /// singular or contains non-finite entries.
  static bool dgetri({
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Int32List ipiv,
    int ipivOffset = 0,
  }) {
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasOffset(ipivOffset, ipiv.length, 'ipivOffset');
    checkBlasVectorBounds(ipiv.length, n, ipivOffset, 1, 'ipiv');
    for (var k = 0; k < n; k++) {
      final p = ipiv[ipivOffset + k];
      if (p < 0 || p >= n) {
        throw RangeError.range(p, 0, n - 1, 'ipiv[${ipivOffset + k}]');
      }
    }

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgetri',
      isAvailable: LapackNative.hasDgetri,
      accelerate: () => LapackNative.dgetri(
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
      ),
      fallback: () => LapackDart.dgetri(
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
      ),
    );
  }

  /// Computes the QR factorization of a real `m x n` matrix `A = Q * R`
  /// in-place.
  ///
  /// Stores the upper triangular factor `R` on and above the diagonal of [a],
  /// essential Householder reflector vectors below the diagonal, and reflector
  /// scalar factors in [tau] (length at least `min(m, n)`). Returns `false` if
  /// any input entry is non-finite.
  static bool dgeqrf({
    required int m,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List tau,
    int tauOffset = 0,
  }) {
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final minMN = math.min(m, n);
    checkBlasOffset(tauOffset, tau.length, 'tauOffset');
    checkBlasVectorBounds(tau.length, minMN, tauOffset, 1, 'tau');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgeqrf',
      isAvailable: LapackNative.hasDgeqrf,
      accelerate: () => LapackNative.dgeqrf(
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        tau: tau,
        tauOffset: tauOffset,
      ),
      fallback: () => LapackDart.dgeqrf(
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        tau: tau,
        tauOffset: tauOffset,
      ),
    );
  }

  /// Generates an `m x n` real matrix `Q` with orthonormal columns in-place
  /// from the [k] elementary Householder reflectors `(a, tau)` returned by
  /// [dgeqrf] (`m >= n >= k >= 0`).
  ///
  /// Returns `false` if any input entry is non-finite.
  static bool dorgqr({
    required int m,
    required int n,
    required int k,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List tau,
    int tauOffset = 0,
  }) {
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0 || n > m) {
      throw ArgumentError.value(n, 'n', 'Must satisfy 0 <= n <= m ($m)');
    }
    if (k < 0 || k > n) {
      throw ArgumentError.value(k, 'k', 'Must satisfy 0 <= k <= n ($n)');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    checkBlasOffset(tauOffset, tau.length, 'tauOffset');
    checkBlasVectorBounds(tau.length, k, tauOffset, 1, 'tau');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dorgqr',
      isAvailable: LapackNative.hasDorgqr,
      accelerate: () => LapackNative.dorgqr(
        m: m,
        n: n,
        k: k,
        a: a,
        aOffset: aOffset,
        lda: lda,
        tau: tau,
        tauOffset: tauOffset,
      ),
      fallback: () => LapackDart.dorgqr(
        m: m,
        n: n,
        k: k,
        a: a,
        aOffset: aOffset,
        lda: lda,
        tau: tau,
        tauOffset: tauOffset,
      ),
    );
  }

  /// Computes the eigenvalues and, optionally, the left and/or right
  /// eigenvectors of a real nonsymmetric `n x n` matrix [a].
  ///
  /// Leaves [a] unmodified. Stores the real and imaginary parts of the
  /// eigenvalues in [wr] and [wi]. When [jobvl] or [jobvr] is `'V'`, the
  /// corresponding eigenvectors are stored as columns of [vl] or [vr] in
  /// row-major layout using LAPACK complex-conjugate pair packing (`wi[j] > 0`
  /// stores `Re(v_j)` in column `j` and `Im(v_j)` in column `j + 1`).
  ///
  /// Returns `false` if any input entry is non-finite or QR iteration fails to
  /// converge.
  static bool dgeev({
    String jobvl = 'N',
    String jobvr = 'V',
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List wr,
    int wrOffset = 0,
    required Float64List wi,
    int wiOffset = 0,
    Float64List? vl,
    int vlOffset = 0,
    int? ldvl,
    Float64List? vr,
    int vrOffset = 0,
    int? ldvr,
  }) {
    final normJobvl = jobvl.toUpperCase();
    if (normJobvl != 'V' && normJobvl != 'N') {
      throw ArgumentError.value(jobvl, 'jobvl', "Must be 'V' or 'N'");
    }
    final normJobvr = jobvr.toUpperCase();
    if (normJobvr != 'V' && normJobvr != 'N') {
      throw ArgumentError.value(jobvr, 'jobvr', "Must be 'V' or 'N'");
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasOffset(wrOffset, wr.length, 'wrOffset');
    checkBlasVectorBounds(wr.length, n, wrOffset, 1, 'wr');
    checkBlasOffset(wiOffset, wi.length, 'wiOffset');
    checkBlasVectorBounds(wi.length, n, wiOffset, 1, 'wi');

    final effLdvl = ldvl ?? n;
    if (normJobvl == 'V') {
      if (vl == null) throw ArgumentError.notNull('vl');
      checkBlasOffset(vlOffset, vl.length, 'vlOffset');
      checkBlasMatrixLeadingDim(effLdvl, 'ldvl', n);
      checkBlasMatrixBounds(vl.length, n, n, vlOffset, effLdvl, 'vl');
    }

    final effLdvr = ldvr ?? n;
    if (normJobvr == 'V') {
      if (vr == null) throw ArgumentError.notNull('vr');
      checkBlasOffset(vrOffset, vr.length, 'vrOffset');
      checkBlasMatrixLeadingDim(effLdvr, 'ldvr', n);
      checkBlasMatrixBounds(vr.length, n, n, vrOffset, effLdvr, 'vr');
    }

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'dgeev',
      isAvailable: LapackNative.hasDgeev,
      accelerate: () => LapackNative.dgeev(
        jobvl: normJobvl,
        jobvr: normJobvr,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        wr: wr,
        wrOffset: wrOffset,
        wi: wi,
        wiOffset: wiOffset,
        vl: vl,
        vlOffset: vlOffset,
        ldvl: effLdvl,
        vr: vr,
        vrOffset: vrOffset,
        ldvr: effLdvr,
      ),
      fallback: () => LapackDart.dgeev(
        jobvl: normJobvl,
        jobvr: normJobvr,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        wr: wr,
        wrOffset: wrOffset,
        wi: wi,
        wiOffset: wiOffset,
        vl: vl,
        vlOffset: vlOffset,
        ldvl: effLdvl,
        vr: vr,
        vrOffset: vrOffset,
        ldvr: effLdvr,
      ),
    );
  }

  /// Computes the Cholesky factorization of a symmetric positive-definite
  /// matrix A in-place for [Float32List]: `A = U^T * U` (upper) or
  /// `A = L * L^T` (lower).
  ///
  /// Only the triangle selected by [uplo] is read and overwritten; returns
  /// `false` if any referenced entry is non-finite or the matrix is not
  /// strictly positive definite.
  static bool spotrf({
    int uplo = cblasUpper,
    required int n,
    required Float32List a,
    int aOffset = 0,
    required int lda,
  }) {
    checkBlasUplo(uplo);
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'spotrf',
      isAvailable: LapackNative.hasSpotrf,
      accelerate: () => LapackNative.spotrf(
        uplo: uplo,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
      ),
      fallback: () =>
          LapackDart.spotrf(uplo: uplo, n: n, a: a, aOffset: aOffset, lda: lda),
    );
  }

  /// Computes the LU factorization of a general `m x n` matrix `A` in-place
  /// for [Float32List] using partial pivoting with row interchanges:
  /// `P * A = L * U`.
  ///
  /// Stores 0-based pivot indices in [ipiv] (row `k` was interchanged with
  /// row `ipiv[ipivOffset + k]`). Returns `false` if the matrix is singular or
  /// contains non-finite entries.
  static bool sgetrf({
    required int m,
    required int n,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Int32List ipiv,
    int ipivOffset = 0,
  }) {
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final minMN = math.min(m, n);
    checkBlasOffset(ipivOffset, ipiv.length, 'ipivOffset');
    checkBlasVectorBounds(ipiv.length, minMN, ipivOffset, 1, 'ipiv');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'sgetrf',
      isAvailable: LapackNative.hasSgetrf,
      accelerate: () => LapackNative.sgetrf(
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
      ),
      fallback: () => LapackDart.sgetrf(
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
      ),
    );
  }

  /// Solves the general linear system `A * X = B` for a square `n x n` matrix
  /// [a] and right-hand side matrix [b] in [Float32List] using LU
  /// decomposition with partial pivoting.
  ///
  /// Leaves [a] unmodified and overwrites [b] with the solution `X`. Returns
  /// `false` if [a] is singular or any input entry is non-finite.
  static bool sgesv({
    required int n,
    required int nrhs,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List b,
    int bOffset = 0,
    required int ldb,
  }) {
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    if (nrhs < 0) {
      throw ArgumentError.value(
        nrhs,
        'nrhs',
        'Number of right-hand sides must be non-negative',
      );
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasMatrixLeadingDim(ldb, 'ldb', nrhs);
    checkBlasMatrixBounds(b.length, n, nrhs, bOffset, ldb, 'b');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'sgesv',
      isAvailable: LapackNative.hasSgesv,
      accelerate: () => LapackNative.sgesv(
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => LapackDart.sgesv(
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Solves full-rank overdetermined (`m >= n`) or minimum-norm underdetermined
  /// (`m < n`) linear least-squares problems `min ||A * X - B||_2` in
  /// [Float32List] via QR or LQ factorization.
  ///
  /// Leaves [a] unmodified and overwrites the leading `n x nrhs` rows of [b]
  /// with `X`. Returns `false` if [a] is rank-deficient or any input is
  /// non-finite.
  static bool sgels({
    required int m,
    required int n,
    required int nrhs,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List b,
    int bOffset = 0,
    required int ldb,
  }) {
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    if (nrhs < 0) {
      throw ArgumentError.value(
        nrhs,
        'nrhs',
        'Number of right-hand sides must be non-negative',
      );
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final maxMN = m > n ? m : n;
    checkBlasMatrixLeadingDim(ldb, 'ldb', nrhs);
    checkBlasMatrixBounds(b.length, maxMN, nrhs, bOffset, ldb, 'b');

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'sgels',
      isAvailable: LapackNative.hasSgels,
      accelerate: () => LapackNative.sgels(
        m: m,
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => LapackDart.sgels(
        m: m,
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Computes the Singular Value Decomposition (SVD) `A = U * Sigma * V^T`
  /// for a single-precision matrix [a].
  ///
  /// Follows the same buffer layout and option contract as [dgesvd], using
  /// [Float32List] buffers for `A`, singular values `s`, left singular vectors
  /// `u`, and right singular vectors `vt`.
  static bool sgesvd({
    String jobu = 'A',
    String jobvt = 'A',
    required int m,
    required int n,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List s,
    int sOffset = 0,
    Float32List? u,
    int uOffset = 0,
    int? ldu,
    Float32List? vt,
    int vtOffset = 0,
    int? ldvt,
  }) {
    final normJobu = jobu.toUpperCase();
    if (normJobu != 'A' && normJobu != 'S' && normJobu != 'N') {
      throw ArgumentError.value(jobu, 'jobu', "Must be 'A', 'S', or 'N'");
    }
    final normJobvt = jobvt.toUpperCase();
    if (normJobvt != 'A' && normJobvt != 'S' && normJobvt != 'N') {
      throw ArgumentError.value(jobvt, 'jobvt', "Must be 'A', 'S', or 'N'");
    }
    if (m < 0) {
      throw ArgumentError.value(m, 'm', 'Matrix rows must be non-negative');
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix cols must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    final minMN = math.min(m, n);
    checkBlasOffset(sOffset, s.length, 'sOffset');
    checkBlasVectorBounds(s.length, minMN, sOffset, 1, 's');

    final uCols = normJobu == 'A' ? m : (normJobu == 'S' ? minMN : 0);
    final effLdu = ldu ?? uCols;
    if (normJobu != 'N') {
      if (u == null) throw ArgumentError.notNull('u');
      checkBlasOffset(uOffset, u.length, 'uOffset');
      checkBlasMatrixLeadingDim(effLdu, 'ldu', uCols);
      checkBlasMatrixBounds(u.length, m, uCols, uOffset, effLdu, 'u');
    }

    final vtRows = normJobvt == 'A' ? n : (normJobvt == 'S' ? minMN : 0);
    final effLdvt = ldvt ?? n;
    if (normJobvt != 'N') {
      if (vt == null) throw ArgumentError.notNull('vt');
      checkBlasOffset(vtOffset, vt.length, 'vtOffset');
      checkBlasMatrixLeadingDim(effLdvt, 'ldvt', n);
      checkBlasMatrixBounds(vt.length, vtRows, n, vtOffset, effLdvt, 'vt');
    }

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'sgesvd',
      isAvailable: LapackNative.hasSgesvd,
      accelerate: () => LapackNative.sgesvd(
        jobu: normJobu,
        jobvt: normJobvt,
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        s: s,
        sOffset: sOffset,
        u: u,
        uOffset: uOffset,
        ldu: effLdu,
        vt: vt,
        vtOffset: vtOffset,
        ldvt: effLdvt,
      ),
      fallback: () => LapackDart.sgesvd(
        jobu: normJobu,
        jobvt: normJobvt,
        m: m,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        s: s,
        sOffset: sOffset,
        u: u,
        uOffset: uOffset,
        ldu: effLdu,
        vt: vt,
        vtOffset: vtOffset,
        ldvt: effLdvt,
      ),
    );
  }

  /// Solves the complex general linear system `A * X = B` for a square
  /// `n x n` matrix [a] and right-hand side matrix [b] in [Float64ComplexList]
  /// buffers using LU decomposition with partial pivoting.
  ///
  /// Copies [a] internally so [a] is left unmodified, and overwrites [b] with
  /// the solution `X`. When [ipiv] is provided, stores 0-based pivot indices
  /// into [ipiv] starting at [ipivOffset]. Returns `false` if [a] is singular
  /// or any input entry is non-finite.
  static bool zgesv({
    required int n,
    required int nrhs,
    required Float64ComplexList a,
    int aOffset = 0,
    required int lda,
    Int32List? ipiv,
    int ipivOffset = 0,
    required Float64ComplexList b,
    int bOffset = 0,
    required int ldb,
  }) {
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    if (nrhs < 0) {
      throw ArgumentError.value(
        nrhs,
        'nrhs',
        'Number of right-hand sides must be non-negative',
      );
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasMatrixLeadingDim(ldb, 'ldb', nrhs);
    checkBlasMatrixBounds(b.length, n, nrhs, bOffset, ldb, 'b');
    if (ipiv != null) {
      checkBlasOffset(ipivOffset, ipiv.length, 'ipivOffset');
      checkBlasVectorBounds(ipiv.length, n, ipivOffset, 1, 'ipiv');
    }

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'zgesv',
      isAvailable: LapackNative.hasZgesv,
      accelerate: () => LapackNative.zgesv(
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => LapackDart.zgesv(
        n: n,
        nrhs: nrhs,
        a: a,
        aOffset: aOffset,
        lda: lda,
        ipiv: ipiv,
        ipivOffset: ipivOffset,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Computes the eigenvalues and, optionally, the left and/or right
  /// eigenvectors of a complex general `n x n` matrix `A`.
  ///
  /// Stores the eigenvalues in [w]. When [jobvr] is `'V'`, computes right
  /// eigenvectors (`A * v = lambda * v`) in the columns of [vr]. When [jobvl]
  /// is `'V'`, computes left eigenvectors (`u^H * A = lambda * u^H`) in the
  /// columns of [vl]. Leaves [a] unmodified and returns `false` on non-finite
  /// input or non-convergence.
  static bool zgeev({
    String jobvl = 'N',
    String jobvr = 'N',
    required int n,
    required Float64ComplexList a,
    int aOffset = 0,
    required int lda,
    required Float64ComplexList w,
    int wOffset = 0,
    Float64ComplexList? vl,
    int vlOffset = 0,
    int? ldvl,
    Float64ComplexList? vr,
    int vrOffset = 0,
    int? ldvr,
  }) {
    final normJobvl = jobvl.toUpperCase();
    if (normJobvl != 'V' && normJobvl != 'N') {
      throw ArgumentError.value(jobvl, 'jobvl', "Must be 'V' or 'N'");
    }
    final normJobvr = jobvr.toUpperCase();
    if (normJobvr != 'V' && normJobvr != 'N') {
      throw ArgumentError.value(jobvr, 'jobvr', "Must be 'V' or 'N'");
    }
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Matrix size must be non-negative');
    }
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasOffset(wOffset, w.length, 'wOffset');
    checkBlasVectorBounds(w.length, n, wOffset, 1, 'w');

    final effLdvl = ldvl ?? n;
    if (normJobvl == 'V') {
      if (vl == null) throw ArgumentError.notNull('vl');
      checkBlasOffset(vlOffset, vl.length, 'vlOffset');
      checkBlasMatrixLeadingDim(effLdvl, 'ldvl', n);
      checkBlasMatrixBounds(vl.length, n, n, vlOffset, effLdvl, 'vl');
    }

    final effLdvr = ldvr ?? n;
    if (normJobvr == 'V') {
      if (vr == null) throw ArgumentError.notNull('vr');
      checkBlasOffset(vrOffset, vr.length, 'vrOffset');
      checkBlasMatrixLeadingDim(effLdvr, 'ldvr', n);
      checkBlasMatrixBounds(vr.length, n, n, vrOffset, effLdvr, 'vr');
    }

    return executeAccelerated<bool>(
      feature: 'LAPACK',
      operation: 'zgeev',
      isAvailable: LapackNative.hasZgeev,
      accelerate: () => LapackNative.zgeev(
        jobvl: normJobvl,
        jobvr: normJobvr,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        w: w,
        wOffset: wOffset,
        vl: vl,
        vlOffset: vlOffset,
        ldvl: effLdvl,
        vr: vr,
        vrOffset: vrOffset,
        ldvr: effLdvr,
      ),
      fallback: () => LapackDart.zgeev(
        jobvl: normJobvl,
        jobvr: normJobvr,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        w: w,
        wOffset: wOffset,
        vl: vl,
        vlOffset: vlOffset,
        ldvl: effLdvl,
        vr: vr,
        vrOffset: vrOffset,
        ldvr: effLdvr,
      ),
    );
  }
}
