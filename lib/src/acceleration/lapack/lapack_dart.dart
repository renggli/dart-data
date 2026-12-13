import 'dart:math' as math;
import 'dart:typed_data';

import '../../type/types/complex.dart';
import '../blas/cblas_constants.dart';
import '../utils/norm_accumulator.dart';

/// Pure Dart reference implementation of LAPACK decomposition and solver routines.
abstract final class LapackDart {
  /// Computes the Cholesky factorization of a symmetric positive-definite matrix A.
  static bool dpotrf({
    required int uplo,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
  }) {
    if (n == 0) return true;
    final isUpper = uplo == cblasUpper;
    for (var i = 0; i < n; i++) {
      final start = isUpper ? i : 0;
      final end = isUpper ? n : i + 1;
      for (var j = start; j < end; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    final lower = Float64List(n * n);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j <= i; j++) {
        var sum = 0.0;
        for (var k = 0; k < j; k++) {
          sum += lower[i * n + k] * lower[j * n + k];
        }
        if (i == j) {
          final val = a[aOffset + i * lda + i] - sum;
          if (!val.isFinite || !(val > 0.0)) return false;
          lower[i * n + j] = math.sqrt(val);
        } else {
          final denom = lower[j * n + j];
          if (!denom.isFinite || !(denom > 0.0)) return false;
          final aij = isUpper
              ? a[aOffset + j * lda + i]
              : a[aOffset + i * lda + j];
          lower[i * n + j] = (aij - sum) / denom;
        }
      }
    }

    if (isUpper) {
      for (var i = 0; i < n; i++) {
        for (var j = i; j < n; j++) {
          a[aOffset + i * lda + j] = lower[j * n + i];
        }
      }
    } else {
      for (var i = 0; i < n; i++) {
        for (var j = 0; j <= i; j++) {
          a[aOffset + i * lda + j] = lower[i * n + j];
        }
      }
    }
    return true;
  }

  /// Solves `A * X = B` for general square matrix A using LU decomposition.
  static bool dgesv({
    required int n,
    required int nrhs,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) {
    if (n < 0 || nrhs < 0 || lda < n || (nrhs > 0 && ldb < nrhs)) return false;
    if (n == 0 || nrhs == 0) return true;
    final aRequired = aOffset + (n - 1) * lda + n;
    final bRequired = bOffset + (n - 1) * ldb + nrhs;
    if (a.length < aRequired || b.length < bRequired) return false;

    final aCopy = Float64List(n * n);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final val = a[aOffset + i * lda + j];
        if (!val.isFinite) return false;
        aCopy[i * n + j] = val;
      }
    }
    final bCopy = Float64List(n * nrhs);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        final val = b[bOffset + i * ldb + j];
        if (!val.isFinite) return false;
        bCopy[i * nrhs + j] = val;
      }
    }

    for (var i = 0; i < n; i++) {
      var maxVal = aCopy[i * n + i].abs();
      var maxRow = i;
      for (var row = i + 1; row < n; row++) {
        final val = aCopy[row * n + i].abs();
        if (val > maxVal) {
          maxVal = val;
          maxRow = row;
        }
      }
      if (!(maxVal > 0.0)) return false;

      if (maxRow != i) {
        for (var k = 0; k < n; k++) {
          final temp = aCopy[i * n + k];
          aCopy[i * n + k] = aCopy[maxRow * n + k];
          aCopy[maxRow * n + k] = temp;
        }
        for (var k = 0; k < nrhs; k++) {
          final temp = bCopy[i * nrhs + k];
          bCopy[i * nrhs + k] = bCopy[maxRow * nrhs + k];
          bCopy[maxRow * nrhs + k] = temp;
        }
      }

      final diag = aCopy[i * n + i];
      for (var row = i + 1; row < n; row++) {
        final factor = aCopy[row * n + i] / diag;
        aCopy[row * n + i] = factor;
        for (var col = i + 1; col < n; col++) {
          aCopy[row * n + col] -= factor * aCopy[i * n + col];
        }
        for (var col = 0; col < nrhs; col++) {
          bCopy[row * nrhs + col] -= factor * bCopy[i * nrhs + col];
        }
      }
    }

    for (var col = 0; col < nrhs; col++) {
      for (var i = n - 1; i >= 0; i--) {
        var sum = bCopy[i * nrhs + col];
        for (var k = i + 1; k < n; k++) {
          sum -= aCopy[i * n + k] * bCopy[k * nrhs + col];
        }
        bCopy[i * nrhs + col] = sum / aCopy[i * n + i];
      }
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        b[bOffset + i * ldb + j] = bCopy[i * nrhs + j];
      }
    }
    return true;
  }

  /// Solves overdetermined or underdetermined linear least squares in pure Dart.
  static bool dgels({
    required int m,
    required int n,
    required int nrhs,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) {
    if (m == 0 || n == 0 || nrhs == 0) return true;

    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    for (var i = 0; i < m; i++) {
      for (var col = 0; col < nrhs; col++) {
        if (!b[bOffset + i * ldb + col].isFinite) return false;
      }
    }

    if (m >= n) {
      // Overdetermined system: QR factorization via Householder reflections.
      final qr = Float64List(m * n);
      for (var i = 0; i < m; i++) {
        for (var j = 0; j < n; j++) {
          qr[i * n + j] = a[aOffset + i * lda + j];
        }
      }

      final bx = Float64List(m * nrhs);
      for (var i = 0; i < m; i++) {
        for (var col = 0; col < nrhs; col++) {
          bx[i * nrhs + col] = b[bOffset + i * ldb + col];
        }
      }

      final v = Float64List(m);
      for (var k = 0; k < n; k++) {
        var scale = 0.0;
        for (var i = k; i < m; i++) {
          final absVal = qr[i * n + k].abs();
          if (absVal > scale) scale = absVal;
        }

        if (!(scale > 0.0)) {
          return false;
        }

        var sumsq = 0.0;
        for (var i = k; i < m; i++) {
          final val = qr[i * n + k] / scale;
          sumsq += val * val;
        }
        var nrm = scale * math.sqrt(sumsq);
        final alpha = qr[k * n + k];
        if (alpha > 0) {
          nrm = -nrm;
        }
        final beta = alpha - nrm;
        v[k] = 1.0;
        for (var i = k + 1; i < m; i++) {
          v[i] = qr[i * n + k] / beta;
        }
        final tau = -beta / nrm;

        // Apply H_k = I - tau * v * v^T to qr[:, k+1:n]
        for (var j = k + 1; j < n; j++) {
          var w = qr[k * n + j];
          for (var i = k + 1; i < m; i++) {
            w += v[i] * qr[i * n + j];
          }
          final tauW = tau * w;
          qr[k * n + j] -= tauW;
          for (var i = k + 1; i < m; i++) {
            qr[i * n + j] -= tauW * v[i];
          }
        }
        qr[k * n + k] = nrm;

        // Apply H_k to bx
        for (var col = 0; col < nrhs; col++) {
          var w = bx[k * nrhs + col];
          for (var i = k + 1; i < m; i++) {
            w += v[i] * bx[i * nrhs + col];
          }
          final tauW = tau * w;
          bx[k * nrhs + col] -= tauW;
          for (var i = k + 1; i < m; i++) {
            bx[i * nrhs + col] -= tauW * v[i];
          }
        }
      }

      var maxDiag = 0.0;
      for (var k = 0; k < n; k++) {
        final d = qr[k * n + k].abs();
        if (d > maxDiag) maxDiag = d;
      }
      if (!(maxDiag > 0.0)) return false;
      final tol = 10.0 * m * 2.220446049250313e-16 * maxDiag;
      for (var k = 0; k < n; k++) {
        if (!(qr[k * n + k].abs() >= tol)) return false;
      }

      // Back-substitution: R[0:n, 0:n] * X = bx[0:n, :]
      for (var col = 0; col < nrhs; col++) {
        for (var i = n - 1; i >= 0; i--) {
          var sum = bx[i * nrhs + col];
          for (var j = i + 1; j < n; j++) {
            sum -= qr[i * n + j] * bx[j * nrhs + col];
          }
          bx[i * nrhs + col] = sum / qr[i * n + i];
        }
      }

      for (var i = 0; i < m; i++) {
        for (var col = 0; col < nrhs; col++) {
          b[bOffset + i * ldb + col] = bx[i * nrhs + col];
        }
      }
      return true;
    } else {
      // Underdetermined system: LQ factorization via Householder reflections.
      final lq = Float64List(m * n);
      for (var i = 0; i < m; i++) {
        for (var j = 0; j < n; j++) {
          lq[i * n + j] = a[aOffset + i * lda + j];
        }
      }

      final taus = Float64List(m);
      for (var k = 0; k < m; k++) {
        var scale = 0.0;
        for (var j = k; j < n; j++) {
          final absVal = lq[k * n + j].abs();
          if (absVal > scale) scale = absVal;
        }

        if (!(scale > 0.0)) {
          return false;
        }

        var sumsq = 0.0;
        for (var j = k; j < n; j++) {
          final val = lq[k * n + j] / scale;
          sumsq += val * val;
        }
        var nrm = scale * math.sqrt(sumsq);
        final alpha = lq[k * n + k];
        if (alpha > 0) {
          nrm = -nrm;
        }
        final beta = alpha - nrm;
        taus[k] = -beta / nrm;
        for (var j = k + 1; j < n; j++) {
          lq[k * n + j] /= beta;
        }

        // Apply H_k = I - tau * v * v^T on the right to lq[k+1:m, :]
        for (var i = k + 1; i < m; i++) {
          var w = lq[i * n + k];
          for (var j = k + 1; j < n; j++) {
            w += lq[i * n + j] * lq[k * n + j];
          }
          final tauW = taus[k] * w;
          lq[i * n + k] -= tauW;
          for (var j = k + 1; j < n; j++) {
            lq[i * n + j] -= tauW * lq[k * n + j];
          }
        }
        lq[k * n + k] = nrm;
      }

      var maxDiag = 0.0;
      for (var k = 0; k < m; k++) {
        final d = lq[k * n + k].abs();
        if (d > maxDiag) maxDiag = d;
      }
      if (!(maxDiag > 0.0)) return false;
      final tol = 10.0 * n * 2.220446049250313e-16 * maxDiag;
      for (var k = 0; k < m; k++) {
        if (!(lq[k * n + k].abs() >= tol)) return false;
      }

      // Forward-substitution: L[0:m, 0:m] * Y = B[0:m, :]
      final x = Float64List(n * nrhs);
      for (var col = 0; col < nrhs; col++) {
        for (var i = 0; i < m; i++) {
          var sum = b[bOffset + i * ldb + col];
          for (var j = 0; j < i; j++) {
            sum -= lq[i * n + j] * x[j * nrhs + col];
          }
          x[i * nrhs + col] = sum / lq[i * n + i];
        }
      }

      // Compute X = Q^T * [Y; 0] = H_0 * H_1 * ... * H_{m-1} * [Y; 0]
      for (var k = m - 1; k >= 0; k--) {
        final tau = taus[k];
        if (tau == 0.0) continue;
        for (var col = 0; col < nrhs; col++) {
          var w = x[k * nrhs + col];
          for (var j = k + 1; j < n; j++) {
            w += lq[k * n + j] * x[j * nrhs + col];
          }
          final tauW = tau * w;
          x[k * nrhs + col] -= tauW;
          for (var j = k + 1; j < n; j++) {
            x[j * nrhs + col] -= tauW * lq[k * n + j];
          }
        }
      }

      for (var i = 0; i < n; i++) {
        for (var col = 0; col < nrhs; col++) {
          b[bOffset + i * ldb + col] = x[i * nrhs + col];
        }
      }
      return true;
    }
  }

  /// Computes eigenvalues and optionally eigenvectors of a symmetric matrix.
  static bool dsyev({
    required String jobz,
    required int uplo,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List w,
    required int wOffset,
  }) {
    if (n == 0) return true;
    final computeVectors = jobz.toUpperCase() == 'V';
    var maxAbs = 0.0;
    for (var i = 0; i < n; i++) {
      if (uplo == cblasUpper) {
        for (var j = i; j < n; j++) {
          final val = a[aOffset + i * lda + j];
          if (!val.isFinite) return false;
          final absVal = val.abs();
          if (absVal > maxAbs) maxAbs = absVal;
        }
      } else {
        for (var j = 0; j <= i; j++) {
          final val = a[aOffset + i * lda + j];
          if (!val.isFinite) return false;
          final absVal = val.abs();
          if (absVal > maxAbs) maxAbs = absVal;
        }
      }
    }
    if (maxAbs == 0.0) {
      w.fillRange(wOffset, wOffset + n, 0.0);
      if (computeVectors) {
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            a[aOffset + i * lda + j] = i == j ? 1.0 : 0.0;
          }
        }
      }
      return true;
    }
    if (n == 1) {
      w[wOffset] = a[aOffset];
      if (computeVectors) a[aOffset] = 1.0;
      return true;
    }

    final d = Float64List(n);
    final e = Float64List(n);
    final v = Float64List(n * n);

    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final int r, c;
        if (uplo == cblasUpper) {
          r = i <= j ? i : j;
          c = i <= j ? j : i;
        } else {
          r = i >= j ? i : j;
          c = i >= j ? j : i;
        }
        v[i * n + j] = a[aOffset + r * lda + c] / maxAbs;
      }
    }

    // Tridiagonalization (Householder reduction)
    for (var i = n - 1; i > 0; i--) {
      final l = i - 1;
      var h = 0.0;
      var scale = 0.0;
      if (l > 0) {
        for (var k = 0; k <= l; k++) {
          scale += v[i * n + k].abs();
        }
        if (scale == 0.0) {
          e[i] = v[i * n + l];
        } else {
          for (var k = 0; k <= l; k++) {
            v[i * n + k] /= scale;
            h += v[i * n + k] * v[i * n + k];
          }
          var f = v[i * n + l];
          var g = math.sqrt(h);
          if (f > 0) g = -g;
          e[i] = scale * g;
          h -= f * g;
          v[i * n + l] = f - g;
          f = 0.0;
          for (var j = 0; j <= l; j++) {
            if (computeVectors) {
              v[j * n + i] = v[i * n + j] / h;
            }
            g = 0.0;
            for (var k = 0; k <= j; k++) {
              g += v[j * n + k] * v[i * n + k];
            }
            for (var k = j + 1; k <= l; k++) {
              g += v[k * n + j] * v[i * n + k];
            }
            e[j] = g / h;
            f += e[j] * v[i * n + j];
          }
          final hh = f / (h + h);
          for (var j = 0; j <= l; j++) {
            f = v[i * n + j];
            e[j] = g = e[j] - hh * f;
            for (var k = 0; k <= j; k++) {
              v[j * n + k] -= f * e[k] + g * v[i * n + k];
            }
          }
        }
      } else {
        e[i] = v[i * n + l];
      }
      d[i] = h;
    }

    d[0] = 0.0;
    e[0] = 0.0;
    if (computeVectors) {
      for (var i = 0; i < n; i++) {
        final l = i - 1;
        if (d[i] != 0.0) {
          for (var j = 0; j <= l; j++) {
            var g = 0.0;
            for (var k = 0; k <= l; k++) {
              g += v[i * n + k] * v[k * n + j];
            }
            for (var k = 0; k <= l; k++) {
              v[k * n + j] -= g * v[k * n + i];
            }
          }
        }
        d[i] = v[i * n + i];
        v[i * n + i] = 1.0;
        for (var j = 0; j <= l; j++) {
          v[j * n + i] = 0.0;
          v[i * n + j] = 0.0;
        }
      }
    } else {
      for (var i = 0; i < n; i++) {
        d[i] = v[i * n + i];
      }
    }

    // QL algorithm with implicit shifts
    for (var i = 1; i < n; i++) {
      e[i - 1] = e[i];
    }
    e[n - 1] = 0.0;

    var fVal = 0.0;
    var tst1 = 0.0;
    final eps = math.pow(2.0, -52).toDouble();

    for (var lIdx = 0; lIdx < n; lIdx++) {
      tst1 = math.max(tst1, d[lIdx].abs() + e[lIdx].abs());
      if (!tst1.isFinite) return false;
      var mIdx = lIdx;
      while (mIdx < n - 1) {
        if (e[mIdx].abs() <= eps * tst1) break;
        mIdx++;
      }

      if (mIdx > lIdx) {
        var iter = 0;
        do {
          if (++iter > 30) return false;
          var gVal = d[lIdx];
          var pVal = (d[lIdx + 1] - gVal) / (2.0 * e[lIdx]);
          var rVal = _hypot(pVal, 1.0);
          if (pVal < 0) rVal = -rVal;
          d[lIdx] = e[lIdx] / (pVal + rVal);
          d[lIdx + 1] = e[lIdx] * (pVal + rVal);
          final dl1 = d[lIdx + 1];
          var hVal = gVal - d[lIdx];
          for (var i = lIdx + 2; i < n; i++) {
            d[i] -= hVal;
          }
          fVal += hVal;

          pVal = d[mIdx];
          var cosVal = 1.0;
          var cos2Val = cosVal;
          var cos3Val = cosVal;
          final el1 = e[lIdx + 1];
          var sinVal = 0.0;
          var sin2Val = 0.0;
          for (var i = mIdx - 1; i >= lIdx; i--) {
            cos3Val = cos2Val;
            cos2Val = cosVal;
            sin2Val = sinVal;
            gVal = cosVal * e[i];
            hVal = cosVal * pVal;
            rVal = _hypot(pVal, e[i]);
            e[i + 1] = sinVal * rVal;
            sinVal = e[i] / rVal;
            cosVal = pVal / rVal;
            pVal = cosVal * d[i] - sinVal * gVal;
            d[i + 1] = hVal + sinVal * (cosVal * gVal + sinVal * d[i]);

            if (computeVectors) {
              for (var k = 0; k < n; k++) {
                hVal = v[k * n + (i + 1)];
                v[k * n + (i + 1)] = sinVal * v[k * n + i] + cosVal * hVal;
                v[k * n + i] = cosVal * v[k * n + i] - sinVal * hVal;
              }
            }
          }
          pVal = -sinVal * sin2Val * cos3Val * el1 * e[lIdx] / dl1;
          e[lIdx] = sinVal * pVal;
          d[lIdx] = cosVal * pVal;
        } while (e[lIdx].abs() > eps * tst1);
      }
      d[lIdx] += fVal;
      e[lIdx] = 0.0;
    }

    // Sort eigenvalues and permute eigenvectors
    for (var i = 0; i < n - 1; i++) {
      var k = i;
      var pVal = d[i];
      for (var j = i + 1; j < n; j++) {
        if (d[j] < pVal) {
          k = j;
          pVal = d[j];
        }
      }
      if (k != i) {
        d[k] = d[i];
        d[i] = pVal;
        if (computeVectors) {
          for (var j = 0; j < n; j++) {
            pVal = v[j * n + i];
            v[j * n + i] = v[j * n + k];
            v[j * n + k] = pVal;
          }
        }
      }
    }

    for (var i = 0; i < n; i++) {
      w[wOffset + i] = d[i] == 0.0 ? 0.0 : d[i] * maxAbs;
    }
    if (computeVectors) {
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          a[aOffset + i * lda + j] = v[i * n + j];
        }
      }
    }
    return true;
  }

  /// Single-precision symmetric eigenvalue solver in pure Dart.
  static bool ssyev({
    required String jobz,
    required int uplo,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List w,
    required int wOffset,
  }) {
    if (n == 0) return true;
    final a64 = Float64List(n * n);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final int r, c;
        if (uplo == cblasUpper) {
          r = i <= j ? i : j;
          c = i <= j ? j : i;
        } else {
          r = i >= j ? i : j;
          c = i >= j ? j : i;
        }
        a64[i * n + j] = a[aOffset + r * lda + c];
      }
    }
    final w64 = Float64List(n);
    final ok = dsyev(
      jobz: jobz,
      uplo: uplo,
      n: n,
      a: a64,
      aOffset: 0,
      lda: n,
      w: w64,
      wOffset: 0,
    );
    if (!ok) return false;
    for (var i = 0; i < n; i++) {
      w[wOffset + i] = w64[i];
    }
    if (jobz.toUpperCase() == 'V') {
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          a[aOffset + i * lda + j] = a64[i * n + j];
        }
      }
    }
    return true;
  }

  /// Computes the Singular Value Decomposition (SVD) of an `m x n` matrix
  /// for [Float64List].
  static bool dgesvd({
    required String jobu,
    required String jobvt,
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List s,
    required int sOffset,
    Float64List? u,
    int uOffset = 0,
    int? ldu,
    Float64List? vt,
    int vtOffset = 0,
    int? ldvt,
  }) {
    if (m < 0 || n < 0 || lda < n) return false;
    final normJobu = jobu.toUpperCase();
    final normJobvt = jobvt.toUpperCase();
    if (normJobu != 'A' && normJobu != 'S' && normJobu != 'N') return false;
    if (normJobvt != 'A' && normJobvt != 'S' && normJobvt != 'N') return false;
    final minMN = math.min(m, n);
    final computeU = normJobu != 'N';
    final computeVt = normJobvt != 'N';
    final uCols = normJobu == 'A' ? m : (normJobu == 'S' ? minMN : 0);
    final vtRows = normJobvt == 'A' ? n : (normJobvt == 'S' ? minMN : 0);
    final effLdu = ldu ?? uCols;
    final effLdvt = ldvt ?? n;
    if (computeU && (u == null || effLdu < uCols)) return false;
    if (computeVt && (vt == null || effLdvt < n)) return false;
    if (m == 0 || n == 0) return true;

    final aRequired = aOffset + (m - 1) * lda + n;
    final sRequired = sOffset + minMN;
    if (a.length < aRequired || s.length < sRequired) return false;
    if (computeU &&
        uCols > 0 &&
        u!.length < uOffset + (m - 1) * effLdu + uCols) {
      return false;
    }
    if (computeVt &&
        vtRows > 0 &&
        vt!.length < vtOffset + (vtRows - 1) * effLdvt + n) {
      return false;
    }

    var maxAbs = 0.0;
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        final val = a[aOffset + i * lda + j];
        if (!val.isFinite) return false;
        final absVal = val.abs();
        if (absVal > maxAbs) maxAbs = absVal;
      }
    }

    if (maxAbs == 0.0) {
      s.fillRange(sOffset, sOffset + minMN, 0.0);
      if (computeU) {
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < uCols; j++) {
            u![uOffset + i * effLdu + j] = i == j ? 1.0 : 0.0;
          }
        }
      }
      if (computeVt) {
        for (var i = 0; i < vtRows; i++) {
          for (var j = 0; j < n; j++) {
            vt![vtOffset + i * effLdvt + j] = i == j ? 1.0 : 0.0;
          }
        }
      }
      return true;
    }

    final aCol = Float64List(m * n);
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        aCol[j * m + i] = a[aOffset + i * lda + j] / maxAbs;
      }
    }

    final uCol = computeU ? Float64List(m * uCols) : Float64List(0);
    final vList = computeVt ? Float64List(n * n) : Float64List(0);
    final sVals = Float64List(minMN);

    final converged = _computeSvd(
      computeU: computeU,
      computeVt: computeVt,
      a: aCol,
      rowsA: m,
      colsA: n,
      uCols: uCols,
      sVals: sVals,
      uVals: uCol,
      vList: vList,
    );
    if (!converged) return false;

    for (var i = 0; i < minMN; i++) {
      final si = sVals[i] == 0.0 ? 0.0 : sVals[i] * maxAbs;
      if (!si.isFinite) return false;
      s[sOffset + i] = si;
    }
    if (computeU) {
      for (var i = 0; i < m; i++) {
        for (var j = 0; j < uCols; j++) {
          u![uOffset + i * effLdu + j] = uCol[j * m + i];
        }
      }
    }
    if (computeVt) {
      for (var i = 0; i < vtRows; i++) {
        for (var j = 0; j < n; j++) {
          vt![vtOffset + i * effLdvt + j] = vList[i * n + j];
        }
      }
    }
    return true;
  }

  static ({double da, double db, double cosVal, double sinVal}) _rotg(
    double da,
    double db,
  ) {
    final absda = da.abs();
    final absdb = db.abs();
    final roe = (absda > absdb) ? da : db;
    final scale = absda + absdb;

    double rVal, zVal, cosVal, sinVal;
    if (scale == 0.0) {
      cosVal = 1.0;
      sinVal = 0.0;
      rVal = 0.0;
      zVal = 0.0;
    } else {
      final sda = da / scale;
      final sdb = db / scale;
      rVal = scale * math.sqrt(sda * sda + sdb * sdb);
      if (roe < 0.0) rVal = -rVal;
      cosVal = da / rVal;
      sinVal = db / rVal;
      zVal = 1.0;
      if (absda > absdb) zVal = sinVal;
      if (absdb >= absda && cosVal != 0.0) zVal = 1.0 / cosVal;
    }
    return (da: rVal, db: zVal, cosVal: cosVal, sinVal: sinVal);
  }

  static bool _computeSvd({
    required bool computeU,
    required bool computeVt,
    required Float64List a,
    required int rowsA,
    required int colsA,
    required int uCols,
    required Float64List sVals,
    required Float64List uVals,
    required Float64List vList,
  }) {
    final work = Float64List(rowsA);
    final eList = Float64List(colsA);
    final stemp = Float64List(math.min(rowsA + 1, colsA));

    final ncu = uCols;
    final nct = math.min(rowsA - 1, colsA);
    final nrt = math.max(0, math.min(colsA - 2, rowsA));
    final lu = math.max(nct, nrt);

    for (var lIdx = 0; lIdx < lu; lIdx++) {
      final lp1 = lIdx + 1;
      if (lIdx < nct) {
        final colNorm = ScaledNormAccumulator();
        for (var i = lIdx; i < rowsA; i++) {
          colNorm.add(a[lIdx * rowsA + i]);
        }
        stemp[lIdx] = colNorm.norm;
        if (stemp[lIdx] != 0.0) {
          if (a[lIdx * rowsA + lIdx] != 0.0) {
            stemp[lIdx] =
                stemp[lIdx].abs() *
                (a[lIdx * rowsA + lIdx] / a[lIdx * rowsA + lIdx].abs());
          }
          for (var i = lIdx; i < rowsA; i++) {
            a[lIdx * rowsA + i] /= stemp[lIdx];
          }
          a[lIdx * rowsA + lIdx] += 1.0;
        }
        stemp[lIdx] = -stemp[lIdx];
      }

      for (var j = lp1; j < colsA; j++) {
        if (lIdx < nct && stemp[lIdx] != 0.0) {
          var tVal = 0.0;
          for (var i = lIdx; i < rowsA; i++) {
            tVal += a[j * rowsA + i] * a[lIdx * rowsA + i];
          }
          tVal = -tVal / a[lIdx * rowsA + lIdx];
          for (var ii = lIdx; ii < rowsA; ii++) {
            a[j * rowsA + ii] += tVal * a[lIdx * rowsA + ii];
          }
        }
        eList[j] = a[j * rowsA + lIdx];
      }

      if (computeU && lIdx < nct) {
        for (var i = lIdx; i < rowsA; i++) {
          uVals[lIdx * rowsA + i] = a[lIdx * rowsA + i];
        }
      }

      if (lIdx < nrt) {
        final rowNorm = ScaledNormAccumulator();
        for (var i = lp1; i < eList.length; i++) {
          rowNorm.add(eList[i]);
        }
        eList[lIdx] = rowNorm.norm;
        if (eList[lIdx] != 0.0) {
          if (eList[lp1] != 0.0) {
            eList[lIdx] = eList[lIdx].abs() * (eList[lp1] / eList[lp1].abs());
          }
          for (var i = lp1; i < eList.length; i++) {
            eList[i] /= eList[lIdx];
          }
          eList[lp1] += 1.0;
        }
        eList[lIdx] = -eList[lIdx];

        if (lp1 < rowsA && eList[lIdx] != 0.0) {
          for (var i = lp1; i < rowsA; i++) {
            work[i] = 0.0;
          }
          for (var j = lp1; j < colsA; j++) {
            for (var ii = lp1; ii < rowsA; ii++) {
              work[ii] += eList[j] * a[j * rowsA + ii];
            }
          }
          for (var j = lp1; j < colsA; j++) {
            final ww = -eList[j] / eList[lp1];
            for (var ii = lp1; ii < rowsA; ii++) {
              a[j * rowsA + ii] += ww * work[ii];
            }
          }
        }

        if (computeVt) {
          for (var i = lp1; i < colsA; i++) {
            vList[lIdx * colsA + i] = eList[i];
          }
        }
      }
    }

    var mDim = math.min(colsA, rowsA + 1);
    final nctp1 = nct + 1;
    final nrtp1 = nrt + 1;
    if (nct < colsA) {
      stemp[nctp1 - 1] = a[(nctp1 - 1) * rowsA + (nctp1 - 1)];
    }
    if (rowsA < mDim) {
      stemp[mDim - 1] = 0.0;
    }
    if (nrtp1 < mDim) {
      eList[nrtp1 - 1] = a[(mDim - 1) * rowsA + (nrtp1 - 1)];
    }
    eList[mDim - 1] = 0.0;

    if (computeU) {
      for (var j = nctp1 - 1; j < ncu; j++) {
        for (var i = 0; i < rowsA; i++) {
          uVals[j * rowsA + i] = 0.0;
        }
        uVals[j * rowsA + j] = 1.0;
      }
      for (var lIdx = nct - 1; lIdx >= 0; lIdx--) {
        if (stemp[lIdx] != 0.0) {
          for (var j = lIdx + 1; j < ncu; j++) {
            var tVal = 0.0;
            for (var i = lIdx; i < rowsA; i++) {
              tVal += uVals[j * rowsA + i] * uVals[lIdx * rowsA + i];
            }
            tVal = -tVal / uVals[lIdx * rowsA + lIdx];
            for (var ii = lIdx; ii < rowsA; ii++) {
              uVals[j * rowsA + ii] += tVal * uVals[lIdx * rowsA + ii];
            }
          }
          for (var i = lIdx; i < rowsA; i++) {
            uVals[lIdx * rowsA + i] = -uVals[lIdx * rowsA + i];
          }
          uVals[lIdx * rowsA + lIdx] = 1.0 + uVals[lIdx * rowsA + lIdx];
          for (var i = 0; i < lIdx; i++) {
            uVals[lIdx * rowsA + i] = 0.0;
          }
        } else {
          for (var i = 0; i < rowsA; i++) {
            uVals[lIdx * rowsA + i] = 0.0;
          }
          uVals[lIdx * rowsA + lIdx] = 1.0;
        }
      }
    }

    if (computeVt) {
      for (var lIdx = colsA - 1; lIdx >= 0; lIdx--) {
        final lp1 = lIdx + 1;
        if (lIdx < nrt && eList[lIdx] != 0.0) {
          for (var j = lp1; j < colsA; j++) {
            var tVal = 0.0;
            for (var i = lp1; i < colsA; i++) {
              tVal += vList[j * colsA + i] * vList[lIdx * colsA + i];
            }
            tVal = -tVal / vList[lIdx * colsA + lp1];
            for (var ii = lIdx; ii < colsA; ii++) {
              vList[j * colsA + ii] += tVal * vList[lIdx * colsA + ii];
            }
          }
        }
        for (var i = 0; i < colsA; i++) {
          vList[lIdx * colsA + i] = 0.0;
        }
        vList[lIdx * colsA + lIdx] = 1.0;
      }
    }

    final mn = mDim;
    var iter = 0;
    while (mDim > 0) {
      if (iter >= 1000) return false;

      int lIdx;
      for (lIdx = mDim - 2; lIdx >= 0; lIdx--) {
        final test = stemp[lIdx].abs() + stemp[lIdx + 1].abs();
        final ztest = test + eList[lIdx].abs();
        if (eList[lIdx] == 0.0 || (ztest - test).abs() <= 1e-15 * test) {
          eList[lIdx] = 0.0;
          break;
        }
      }

      int kase;
      if (lIdx == mDim - 2) {
        kase = 4;
      } else {
        int lsIdx;
        for (lsIdx = mDim - 1; lsIdx > lIdx; lsIdx--) {
          var test = 0.0;
          if (lsIdx != mDim - 1) test += eList[lsIdx].abs();
          if (lsIdx != lIdx + 1) test += eList[lsIdx - 1].abs();
          final ztest = test + stemp[lsIdx].abs();
          if (stemp[lsIdx] == 0.0 || (ztest - test).abs() <= 1e-15 * test) {
            stemp[lsIdx] = 0.0;
            break;
          }
        }
        if (lsIdx == lIdx) {
          kase = 3;
        } else if (lsIdx == mDim - 1) {
          kase = 1;
        } else {
          kase = 2;
          lIdx = lsIdx;
        }
      }
      lIdx = lIdx + 1;

      switch (kase) {
        case 1:
          var fVal = eList[mDim - 2];
          eList[mDim - 2] = 0.0;
          for (var kk = lIdx; kk < mDim - 1; kk++) {
            final k = mDim - 2 - kk + lIdx;
            var t1 = stemp[k];
            final rotg = _rotg(t1, fVal);
            t1 = rotg.da;
            fVal = rotg.db;
            final cs = rotg.cosVal;
            final sn = rotg.sinVal;
            stemp[k] = t1;
            if (k != lIdx) {
              fVal = -sn * eList[k - 1];
              eList[k - 1] = cs * eList[k - 1];
            }
            if (computeVt) {
              for (var i = 0; i < colsA; i++) {
                final z =
                    cs * vList[k * colsA + i] +
                    sn * vList[(mDim - 1) * colsA + i];
                vList[(mDim - 1) * colsA + i] =
                    cs * vList[(mDim - 1) * colsA + i] -
                    sn * vList[k * colsA + i];
                vList[k * colsA + i] = z;
              }
            }
          }
          iter++;
        case 2:
          var fVal = eList[lIdx - 1];
          eList[lIdx - 1] = 0.0;
          for (var k = lIdx; k < mDim; k++) {
            var t1 = stemp[k];
            final rotg = _rotg(t1, fVal);
            t1 = rotg.da;
            fVal = rotg.db;
            final cs = rotg.cosVal;
            final sn = rotg.sinVal;
            stemp[k] = t1;
            fVal = -sn * eList[k];
            eList[k] = cs * eList[k];
            if (computeU) {
              for (var i = 0; i < rowsA; i++) {
                final z =
                    cs * uVals[k * rowsA + i] +
                    sn * uVals[(lIdx - 1) * rowsA + i];
                uVals[(lIdx - 1) * rowsA + i] =
                    cs * uVals[(lIdx - 1) * rowsA + i] -
                    sn * uVals[k * rowsA + i];
                uVals[k * rowsA + i] = z;
              }
            }
          }
          iter++;
        case 3:
          var scale = 0.0;
          scale = math.max(scale, stemp[mDim - 1].abs());
          scale = math.max(scale, stemp[mDim - 2].abs());
          scale = math.max(scale, eList[mDim - 2].abs());
          scale = math.max(scale, stemp[lIdx].abs());
          scale = math.max(scale, eList[lIdx].abs());
          double fVal, gVal;
          if (scale == 0.0) {
            fVal = 0.0;
            gVal = 0.0;
          } else {
            final sm = stemp[mDim - 1] / scale;
            final smm1 = stemp[mDim - 2] / scale;
            final emm1 = eList[mDim - 2] / scale;
            final sl = stemp[lIdx] / scale;
            final el = eList[lIdx] / scale;
            final b = ((smm1 + sm) * (smm1 - sm) + emm1 * emm1) / 2.0;
            final cVal = (sm * emm1) * (sm * emm1);
            var shift = 0.0;
            if (b != 0.0 || cVal != 0.0) {
              shift = math.sqrt(b * b + cVal);
              if (b < 0.0) shift = -shift;
              shift = cVal / (b + shift);
            }
            fVal = (sl + sm) * (sl - sm) + shift;
            gVal = sl * el;
          }
          for (var k = lIdx; k < mDim - 1; k++) {
            var rotg = _rotg(fVal, gVal);
            fVal = rotg.da;
            gVal = rotg.db;
            var cs = rotg.cosVal;
            var sn = rotg.sinVal;
            if (k != lIdx) eList[k - 1] = fVal;
            fVal = cs * stemp[k] + sn * eList[k];
            eList[k] = cs * eList[k] - sn * stemp[k];
            gVal = sn * stemp[k + 1];
            stemp[k + 1] = cs * stemp[k + 1];
            if (computeVt) {
              for (var i = 0; i < colsA; i++) {
                final z =
                    cs * vList[k * colsA + i] + sn * vList[(k + 1) * colsA + i];
                vList[(k + 1) * colsA + i] =
                    cs * vList[(k + 1) * colsA + i] - sn * vList[k * colsA + i];
                vList[k * colsA + i] = z;
              }
            }
            rotg = _rotg(fVal, gVal);
            fVal = rotg.da;
            gVal = rotg.db;
            cs = rotg.cosVal;
            sn = rotg.sinVal;
            stemp[k] = fVal;
            fVal = cs * eList[k] + sn * stemp[k + 1];
            stemp[k + 1] = -sn * eList[k] + cs * stemp[k + 1];
            gVal = sn * eList[k + 1];
            eList[k + 1] = cs * eList[k + 1];
            if (computeU && k < rowsA - 1) {
              for (var i = 0; i < rowsA; i++) {
                final z =
                    cs * uVals[k * rowsA + i] + sn * uVals[(k + 1) * rowsA + i];
                uVals[(k + 1) * rowsA + i] =
                    cs * uVals[(k + 1) * rowsA + i] - sn * uVals[k * rowsA + i];
                uVals[k * rowsA + i] = z;
              }
            }
          }
          eList[mDim - 2] = fVal;
          iter++;
        case 4:
          if (stemp[lIdx] < 0.0) {
            stemp[lIdx] = -stemp[lIdx];
            if (computeVt) {
              for (var i = 0; i < colsA; i++) {
                vList[lIdx * colsA + i] = -vList[lIdx * colsA + i];
              }
            }
          }
          while (lIdx != mn - 1) {
            if (stemp[lIdx] >= stemp[lIdx + 1]) break;
            final temp = stemp[lIdx];
            stemp[lIdx] = stemp[lIdx + 1];
            stemp[lIdx + 1] = temp;
            if (computeVt && lIdx < colsA - 1) {
              for (var i = 0; i < colsA; i++) {
                final aVal = vList[(lIdx + 1) * colsA + i];
                final bVal = vList[lIdx * colsA + i];
                vList[lIdx * colsA + i] = aVal;
                vList[(lIdx + 1) * colsA + i] = bVal;
              }
            }
            if (computeU && lIdx < rowsA - 1) {
              for (var i = 0; i < rowsA; i++) {
                final aVal = uVals[(lIdx + 1) * rowsA + i];
                final bVal = uVals[lIdx * rowsA + i];
                uVals[lIdx * rowsA + i] = aVal;
                uVals[(lIdx + 1) * rowsA + i] = bVal;
              }
            }
            lIdx++;
          }
          iter = 0;
          mDim--;
      }
    }

    for (var i = 0; i < math.min(rowsA, colsA); i++) {
      sVals[i] = stemp[i] == 0.0 ? 0.0 : stemp[i];
    }
    return true;
  }

  /// Computes the LU factorization of an `m x n` matrix `A` in-place with
  /// partial pivoting: `P * A = L * U`, storing 0-based pivot indices in [ipiv].
  static bool dgetrf({
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) {
    if (m == 0 || n == 0) return true;
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }

    final minMN = math.min(m, n);
    var nonsingular = true;
    for (var k = 0; k < minMN; k++) {
      var pivot = k;
      var maxVal = a[aOffset + k * lda + k].abs();
      for (var i = k + 1; i < m; i++) {
        final val = a[aOffset + i * lda + k].abs();
        if (val > maxVal) {
          maxVal = val;
          pivot = i;
        }
      }
      ipiv[ipivOffset + k] = pivot;

      if (pivot != k) {
        final kOff = aOffset + k * lda;
        final pOff = aOffset + pivot * lda;
        for (var j = 0; j < n; j++) {
          final tmp = a[kOff + j];
          a[kOff + j] = a[pOff + j];
          a[pOff + j] = tmp;
        }
      }

      final diag = a[aOffset + k * lda + k];
      if (!diag.isFinite || diag == 0.0) {
        nonsingular = false;
        continue;
      }

      final kOff = aOffset + k * lda;
      for (var i = k + 1; i < m; i++) {
        final iOff = aOffset + i * lda;
        final factor = a[iOff + k] / diag;
        a[iOff + k] = factor;
        for (var j = k + 1; j < n; j++) {
          a[iOff + j] -= factor * a[kOff + j];
        }
      }
    }
    return nonsingular;
  }

  /// Computes the inverse of an `n x n` matrix `A` in-place from its LU
  /// factorization `(a, ipiv)` with 0-based [ipiv].
  static bool dgetri({
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) {
    if (n == 0) return true;
    for (var i = 0; i < n; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }
    for (var i = 0; i < n; i++) {
      if (a[aOffset + i * lda + i] == 0.0) return false;
    }

    // 1. Compute inv(U) in the upper triangle of A using right-looking
    // updates: X[0:j, j] = -X[j, j] * (X[0:j, 0:j] * U[0:j, j]).
    for (var j = 0; j < n; j++) {
      final invDiag = 1.0 / a[aOffset + j * lda + j];
      a[aOffset + j * lda + j] = invDiag;
      for (var i = 0; i < j; i++) {
        final iOff = aOffset + i * lda;
        var sum = 0.0;
        for (var k = i; k < j; k++) {
          sum += a[iOff + k] * a[aOffset + k * lda + j];
        }
        a[iOff + j] = -invDiag * sum;
      }
    }

    // 2. Solve X * L = inv(U) right-to-left using O(n) column workspace.
    final work = Float64List(n);
    for (var j = n - 1; j >= 0; j--) {
      for (var i = j + 1; i < n; i++) {
        work[i] = a[aOffset + i * lda + j];
        a[aOffset + i * lda + j] = 0.0;
      }
      if (j < n - 1) {
        for (var i = 0; i < n; i++) {
          final iOff = aOffset + i * lda;
          var sum = a[iOff + j];
          for (var k = j + 1; k < n; k++) {
            sum -= a[iOff + k] * work[k];
          }
          a[iOff + j] = sum;
        }
      }
    }

    // 3. Apply reverse column permutations from ipiv.
    for (var j = n - 2; j >= 0; j--) {
      final jp = ipiv[ipivOffset + j];
      if (jp != j) {
        for (var i = 0; i < n; i++) {
          final iOff = aOffset + i * lda;
          final tmp = a[iOff + j];
          a[iOff + j] = a[iOff + jp];
          a[iOff + jp] = tmp;
        }
      }
    }

    for (var i = 0; i < n; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }
    return true;
  }

  /// Computes the Householder QR factorization of an `m x n` matrix `A`
  /// in-place using LAPACK `dlarfg` reflector convention.
  static bool dgeqrf({
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List tau,
    required int tauOffset,
  }) {
    if (m == 0 || n == 0) return true;
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }

    final minMN = math.min(m, n);
    for (var k = 0; k < minMN; k++) {
      final normAcc = ScaledNormAccumulator();
      for (var i = k + 1; i < m; i++) {
        normAcc.add(a[aOffset + i * lda + k]);
      }
      final xNorm = normAcc.norm;
      final alpha = a[aOffset + k * lda + k];
      var tauK = 0.0;
      if (xNorm != 0.0) {
        final norm = _hypot(alpha, xNorm);
        final beta = alpha >= 0.0 ? -norm : norm;
        tauK = (beta - alpha) / beta;
        final scale = 1.0 / (alpha - beta);
        for (var i = k + 1; i < m; i++) {
          a[aOffset + i * lda + k] *= scale;
        }
        a[aOffset + k * lda + k] = beta;
      }
      tau[tauOffset + k] = tauK;

      if (tauK != 0.0 && k + 1 < n) {
        for (var j = k + 1; j < n; j++) {
          var dot = a[aOffset + k * lda + j];
          for (var i = k + 1; i < m; i++) {
            dot += a[aOffset + i * lda + k] * a[aOffset + i * lda + j];
          }
          final s = tauK * dot;
          a[aOffset + k * lda + j] -= s;
          for (var i = k + 1; i < m; i++) {
            a[aOffset + i * lda + j] -= s * a[aOffset + i * lda + k];
          }
        }
      }
    }
    return true;
  }

  /// Generates an `m x n` matrix `Q` with orthonormal columns in-place from the
  /// [k] elementary Householder reflectors `(a, tau)` computed by [dgeqrf].
  static bool dorgqr({
    required int m,
    required int n,
    required int k,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List tau,
    required int tauOffset,
  }) {
    if (m == 0 || n == 0) return true;
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }
    for (var j = 0; j < k; j++) {
      if (!tau[tauOffset + j].isFinite) return false;
    }

    for (var j = k; j < n; j++) {
      for (var i = 0; i < m; i++) {
        a[aOffset + i * lda + j] = i == j ? 1.0 : 0.0;
      }
    }

    for (var j = k - 1; j >= 0; j--) {
      final tauJ = tau[tauOffset + j];
      if (tauJ != 0.0) {
        for (var col = j + 1; col < n; col++) {
          var dot = a[aOffset + j * lda + col];
          for (var i = j + 1; i < m; i++) {
            dot += a[aOffset + i * lda + j] * a[aOffset + i * lda + col];
          }
          final s = tauJ * dot;
          a[aOffset + j * lda + col] -= s;
          for (var i = j + 1; i < m; i++) {
            a[aOffset + i * lda + col] -= s * a[aOffset + i * lda + j];
          }
        }
        a[aOffset + j * lda + j] = 1.0 - tauJ;
        for (var i = j + 1; i < m; i++) {
          a[aOffset + i * lda + j] *= -tauJ;
        }
      } else {
        a[aOffset + j * lda + j] = 1.0;
        for (var i = j + 1; i < m; i++) {
          a[aOffset + i * lda + j] = 0.0;
        }
      }
      for (var i = 0; i < j; i++) {
        a[aOffset + i * lda + j] = 0.0;
      }
    }
    return true;
  }

  /// Computes eigenvalues and optional left/right eigenvectors of a real
  /// nonsymmetric `n x n` matrix `A`.
  static bool dgeev({
    required String jobvl,
    required String jobvr,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List wr,
    required int wrOffset,
    required Float64List wi,
    required int wiOffset,
    Float64List? vl,
    int vlOffset = 0,
    int? ldvl,
    Float64List? vr,
    int vrOffset = 0,
    int? ldvr,
  }) {
    if (n == 0) return true;
    final normJobvl = jobvl.toUpperCase();
    final normJobvr = jobvr.toUpperCase();
    final wantVl = normJobvl == 'V';
    final wantVr = normJobvr == 'V';
    final effLdvl = ldvl ?? n;
    final effLdvr = ldvr ?? n;

    final h = Float64List(n * n);
    for (var i = 0; i < n; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        final v = a[rowOff + j];
        if (!v.isFinite) return false;
        h[i * n + j] = v;
      }
    }

    final wrBuf = Float64List(n);
    final wiBuf = Float64List(n);

    if (wantVr || !wantVl) {
      final vrBuf = wantVr ? Float64List(n * n) : Float64List(0);
      if (!_solveRealEigen(
        n: n,
        h: h,
        v: vrBuf,
        wr: wrBuf,
        wi: wiBuf,
        computeVectors: wantVr,
      )) {
        return false;
      }
      for (var i = 0; i < n; i++) {
        if (!wrBuf[i].isFinite || !wiBuf[i].isFinite) return false;
        wr[wrOffset + i] = wrBuf[i];
        wi[wiOffset + i] = wiBuf[i];
      }
      if (wantVr) {
        for (var i = 0; i < n; i++) {
          final dstOff = vrOffset + i * effLdvr;
          final srcOff = i * n;
          for (var j = 0; j < n; j++) {
            final val = vrBuf[srcOff + j];
            if (!val.isFinite) return false;
            vr![dstOff + j] = val;
          }
        }
      }
    }

    if (wantVl) {
      final hT = Float64List(n * n);
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          hT[i * n + j] = a[aOffset + j * lda + i];
        }
      }
      final wrL = Float64List(n);
      final wiL = Float64List(n);
      final vlBuf = Float64List(n * n);
      if (!_solveRealEigen(
        n: n,
        h: hT,
        v: vlBuf,
        wr: wrL,
        wi: wiL,
        computeVectors: true,
      )) {
        return false;
      }
      if (!wantVr) {
        for (var i = 0; i < n; i++) {
          if (!wrL[i].isFinite || !wiL[i].isFinite) return false;
          wr[wrOffset + i] = wrL[i];
          wi[wiOffset + i] = wiL[i];
        }
        var j = 0;
        while (j < n) {
          if (wiL[j] > 0.0 && j + 1 < n) {
            for (var i = 0; i < n; i++) {
              vl![vlOffset + i * effLdvl + j] = vlBuf[i * n + j];
              vl[vlOffset + i * effLdvl + j + 1] = -vlBuf[i * n + j + 1];
            }
            j += 2;
          } else {
            for (var i = 0; i < n; i++) {
              vl![vlOffset + i * effLdvl + j] = vlBuf[i * n + j];
            }
            j++;
          }
        }
      } else {
        final used = List<bool>.filled(n, false);
        var j = 0;
        while (j < n) {
          final targetRe = wrBuf[j];
          final targetIm = wiBuf[j];
          var bestIdx = -1;
          var bestDist = double.infinity;
          for (var k = 0; k < n; k++) {
            if (used[k]) continue;
            if (targetIm > 0.0 && wiL[k] <= 0.0) continue;
            if (targetIm == 0.0 && wiL[k] != 0.0) continue;
            final dist = (wrL[k] - targetRe).abs() + (wiL[k] - targetIm).abs();
            if (dist < bestDist) {
              bestDist = dist;
              bestIdx = k;
            }
          }
          if (bestIdx < 0) return false;
          if (targetIm > 0.0 && j + 1 < n && bestIdx + 1 < n) {
            used[bestIdx] = true;
            used[bestIdx + 1] = true;
            for (var i = 0; i < n; i++) {
              vl![vlOffset + i * effLdvl + j] = vlBuf[i * n + bestIdx];
              vl[vlOffset + i * effLdvl + j + 1] = -vlBuf[i * n + bestIdx + 1];
            }
            j += 2;
          } else {
            used[bestIdx] = true;
            for (var i = 0; i < n; i++) {
              vl![vlOffset + i * effLdvl + j] = vlBuf[i * n + bestIdx];
            }
            j++;
          }
        }
      }
    }

    return true;
  }

  static bool _solveRealEigen({
    required int n,
    required Float64List h,
    required Float64List v,
    required Float64List wr,
    required Float64List wi,
    required bool computeVectors,
  }) {
    final high = n - 1;
    final ort = Float64List(n);

    for (var mIdx = 1; mIdx <= high - 1; mIdx++) {
      var scale = 0.0;
      for (var i = mIdx; i <= high; i++) {
        scale += h[i * n + mIdx - 1].abs();
      }
      if (scale != 0.0) {
        var hVal = 0.0;
        for (var i = high; i >= mIdx; i--) {
          ort[i] = h[i * n + mIdx - 1] / scale;
          hVal += ort[i] * ort[i];
        }
        var gVal = math.sqrt(hVal);
        if (ort[mIdx] > 0) gVal = -gVal;
        hVal -= ort[mIdx] * gVal;
        ort[mIdx] -= gVal;

        for (var j = mIdx; j < n; j++) {
          var fVal = 0.0;
          for (var i = high; i >= mIdx; i--) {
            fVal += ort[i] * h[i * n + j];
          }
          fVal /= hVal;
          for (var i = mIdx; i <= high; i++) {
            h[i * n + j] -= fVal * ort[i];
          }
        }
        for (var i = 0; i <= high; i++) {
          var fVal = 0.0;
          for (var j = high; j >= mIdx; j--) {
            fVal += ort[j] * h[i * n + j];
          }
          fVal /= hVal;
          for (var j = mIdx; j <= high; j++) {
            h[i * n + j] -= fVal * ort[j];
          }
        }
        ort[mIdx] = scale * ort[mIdx];
        h[mIdx * n + mIdx - 1] = scale * gVal;
      }
    }

    if (computeVectors) {
      for (var i = 0; i < n; i++) {
        v[i * n + i] = 1.0;
      }
      for (var mIdx = high - 1; mIdx >= 1; mIdx--) {
        if (h[mIdx * n + mIdx - 1] != 0.0) {
          for (var i = mIdx + 1; i <= high; i++) {
            ort[i] = h[i * n + mIdx - 1];
          }
          for (var j = mIdx; j <= high; j++) {
            var gVal = 0.0;
            for (var i = mIdx; i <= high; i++) {
              gVal += ort[i] * v[i * n + j];
            }
            gVal = (gVal / ort[mIdx]) / h[mIdx * n + mIdx - 1];
            for (var i = mIdx; i <= high; i++) {
              v[i * n + j] += gVal * ort[i];
            }
          }
        }
      }
    }

    var nIdx = n - 1;
    const low = 0;
    const eps = 2.220446049250313e-16;
    var exshift = 0.0;
    var pVal = 0.0,
        qVal = 0.0,
        rVal = 0.0,
        sVal = 0.0,
        z = 0.0,
        tVal = 0.0,
        wVal = 0.0,
        x = 0.0,
        y = 0.0;

    var norm = 0.0;
    for (var i = 0; i < n; i++) {
      for (var j = math.max(i - 1, 0); j < n; j++) {
        norm += h[i * n + j].abs();
      }
    }

    var iter = 0;
    var totalIter = 0;
    final maxIter = 30 * n;
    while (nIdx >= low) {
      if (++totalIter > maxIter) return false;
      var lIdx = nIdx;
      while (lIdx > low) {
        sVal = h[(lIdx - 1) * n + lIdx - 1].abs() + h[lIdx * n + lIdx].abs();
        if (sVal == 0.0) sVal = norm;
        if (h[lIdx * n + lIdx - 1].abs() <= eps * sVal) break;
        lIdx--;
      }

      if (lIdx == nIdx) {
        h[nIdx * n + nIdx] += exshift;
        wr[nIdx] = h[nIdx * n + nIdx];
        wi[nIdx] = 0.0;
        nIdx--;
        iter = 0;
      } else if (lIdx == nIdx - 1) {
        wVal = h[nIdx * n + nIdx - 1] * h[(nIdx - 1) * n + nIdx];
        pVal = (h[(nIdx - 1) * n + nIdx - 1] - h[nIdx * n + nIdx]) / 2.0;
        qVal = pVal * pVal + wVal;
        z = math.sqrt(qVal.abs());
        h[nIdx * n + nIdx] += exshift;
        h[(nIdx - 1) * n + nIdx - 1] += exshift;
        x = h[nIdx * n + nIdx];

        if (qVal >= 0) {
          z = pVal >= 0 ? pVal + z : pVal - z;
          wr[nIdx - 1] = x + z;
          wr[nIdx] = wr[nIdx - 1];
          if (z != 0.0) wr[nIdx] = x - wVal / z;
          wi[nIdx - 1] = 0.0;
          wi[nIdx] = 0.0;
          if (computeVectors) {
            x = h[nIdx * n + nIdx - 1];
            sVal = x.abs() + z.abs();
            pVal = x / sVal;
            qVal = z / sVal;
            rVal = math.sqrt(pVal * pVal + qVal * qVal);
            pVal /= rVal;
            qVal /= rVal;

            for (var j = nIdx - 1; j < n; j++) {
              z = h[(nIdx - 1) * n + j];
              h[(nIdx - 1) * n + j] = qVal * z + pVal * h[nIdx * n + j];
              h[nIdx * n + j] = qVal * h[nIdx * n + j] - pVal * z;
            }
            for (var i = 0; i <= nIdx; i++) {
              z = h[i * n + nIdx - 1];
              h[i * n + nIdx - 1] = qVal * z + pVal * h[i * n + nIdx];
              h[i * n + nIdx] = qVal * h[i * n + nIdx] - pVal * z;
            }
            for (var i = low; i <= high; i++) {
              z = v[i * n + nIdx - 1];
              v[i * n + nIdx - 1] = qVal * z + pVal * v[i * n + nIdx];
              v[i * n + nIdx] = qVal * v[i * n + nIdx] - pVal * z;
            }
          }
        } else {
          wr[nIdx - 1] = x + pVal;
          wr[nIdx] = x + pVal;
          wi[nIdx - 1] = z;
          wi[nIdx] = -z;
        }
        nIdx -= 2;
        iter = 0;
      } else {
        x = h[nIdx * n + nIdx];
        y = 0.0;
        wVal = 0.0;
        if (lIdx < nIdx) {
          y = h[(nIdx - 1) * n + nIdx - 1];
          wVal = h[nIdx * n + nIdx - 1] * h[(nIdx - 1) * n + nIdx];
        }
        if (iter == 10) {
          exshift += x;
          for (var i = low; i <= nIdx; i++) {
            h[i * n + i] -= x;
          }
          sVal =
              h[nIdx * n + nIdx - 1].abs() + h[(nIdx - 1) * n + nIdx - 2].abs();
          x = y = 0.75 * sVal;
          wVal = -0.4375 * sVal * sVal;
        }
        if (iter == 30) {
          sVal = (y - x) / 2.0;
          sVal = sVal * sVal + wVal;
          if (sVal > 0) {
            sVal = math.sqrt(sVal);
            if (y < x) sVal = -sVal;
            sVal = x - wVal / ((y - x) / 2.0 + sVal);
            for (var i = low; i <= nIdx; i++) {
              h[i * n + i] -= sVal;
            }
            exshift += sVal;
            x = y = wVal = 0.964;
          }
        }
        iter++;
        var mIdx = nIdx - 2;
        while (mIdx >= lIdx) {
          z = h[mIdx * n + mIdx];
          rVal = x - z;
          sVal = y - z;
          pVal =
              (rVal * sVal - wVal) / h[(mIdx + 1) * n + mIdx] +
              h[mIdx * n + mIdx + 1];
          qVal = h[(mIdx + 1) * n + mIdx + 1] - z - rVal - sVal;
          rVal = h[(mIdx + 2) * n + mIdx + 1];
          sVal = pVal.abs() + qVal.abs() + rVal.abs();
          if (sVal == 0.0) break;
          pVal /= sVal;
          qVal /= sVal;
          rVal /= sVal;
          if (mIdx == lIdx) break;
          if (h[mIdx * n + mIdx - 1].abs() * (qVal.abs() + rVal.abs()) <
              eps *
                  (pVal.abs() *
                      (h[(mIdx - 1) * n + mIdx - 1].abs() +
                          z.abs() +
                          h[(mIdx + 1) * n + mIdx + 1].abs()))) {
            break;
          }
          mIdx--;
        }
        for (var i = mIdx + 2; i <= nIdx; i++) {
          h[i * n + i - 2] = 0.0;
          if (i > mIdx + 2) h[i * n + i - 3] = 0.0;
        }
        for (var k = mIdx; k <= nIdx - 1; k++) {
          final notlast = k != nIdx - 1;
          if (k != mIdx) {
            pVal = h[k * n + k - 1];
            qVal = h[(k + 1) * n + k - 1];
            rVal = notlast ? h[(k + 2) * n + k - 1] : 0.0;
            x = pVal.abs() + qVal.abs() + rVal.abs();
            if (x == 0.0) continue;
            pVal /= x;
            qVal /= x;
            rVal /= x;
          }
          sVal = math.sqrt(pVal * pVal + qVal * qVal + rVal * rVal);
          if (pVal < 0) sVal = -sVal;
          if (sVal != 0) {
            if (k != mIdx) {
              h[k * n + k - 1] = -sVal * x;
            } else if (lIdx != mIdx) {
              h[k * n + k - 1] = -h[k * n + k - 1];
            }
            pVal += sVal;
            x = pVal / sVal;
            y = qVal / sVal;
            z = rVal / sVal;
            qVal /= pVal;
            rVal /= pVal;
            for (var j = k; j < n; j++) {
              pVal = h[k * n + j] + qVal * h[(k + 1) * n + j];
              if (notlast) {
                pVal += rVal * h[(k + 2) * n + j];
                h[(k + 2) * n + j] -= pVal * z;
              }
              h[k * n + j] -= pVal * x;
              h[(k + 1) * n + j] -= pVal * y;
            }
            for (var i = 0; i <= math.min(nIdx, k + 3); i++) {
              pVal = x * h[i * n + k] + y * h[i * n + k + 1];
              if (notlast) {
                pVal += z * h[i * n + k + 2];
                h[i * n + k + 2] -= pVal * rVal;
              }
              h[i * n + k] -= pVal;
              h[i * n + k + 1] -= pVal * qVal;
            }
            if (computeVectors) {
              for (var i = low; i <= high; i++) {
                pVal = x * v[i * n + k] + y * v[i * n + k + 1];
                if (notlast) {
                  pVal += z * v[i * n + k + 2];
                  v[i * n + k + 2] -= pVal * rVal;
                }
                v[i * n + k] -= pVal;
                v[i * n + k + 1] -= pVal * qVal;
              }
            }
          }
        }
      }
    }

    if (!computeVectors || norm == 0.0) return true;

    for (nIdx = n - 1; nIdx >= 0; nIdx--) {
      pVal = wr[nIdx];
      qVal = wi[nIdx];
      if (qVal == 0.0) {
        var lIdx = nIdx;
        h[nIdx * n + nIdx] = 1.0;
        for (var i = nIdx - 1; i >= 0; i--) {
          wVal = h[i * n + i] - pVal;
          rVal = 0.0;
          for (var j = lIdx; j <= nIdx; j++) {
            rVal += h[i * n + j] * h[j * n + nIdx];
          }
          if (wi[i] < 0.0) {
            z = wVal;
            sVal = rVal;
          } else {
            lIdx = i;
            if (wi[i] == 0.0) {
              h[i * n + nIdx] = wVal != 0.0
                  ? -rVal / wVal
                  : -rVal / math.max(eps * norm, double.minPositive);
            } else {
              x = h[i * n + i + 1];
              y = h[(i + 1) * n + i];
              qVal = (wr[i] - pVal) * (wr[i] - pVal) + wi[i] * wi[i];
              tVal = (x * sVal - z * rVal) / qVal;
              h[i * n + nIdx] = tVal;
              if (x.abs() > z.abs()) {
                h[(i + 1) * n + nIdx] = (-rVal - wVal * tVal) / x;
              } else {
                h[(i + 1) * n + nIdx] = (-sVal - y * tVal) / z;
              }
            }
            tVal = h[i * n + nIdx].abs();
            if ((eps * tVal) * tVal > 1) {
              for (var j = i; j <= nIdx; j++) {
                h[j * n + nIdx] /= tVal;
              }
            }
          }
        }
      } else if (qVal < 0.0) {
        var lIdx = nIdx - 1;
        if (h[nIdx * n + nIdx - 1].abs() > h[(nIdx - 1) * n + nIdx].abs()) {
          h[(nIdx - 1) * n + nIdx - 1] = qVal / h[nIdx * n + nIdx - 1];
          h[(nIdx - 1) * n + nIdx] =
              -(h[nIdx * n + nIdx] - pVal) / h[nIdx * n + nIdx - 1];
        } else {
          final div = _cdiv(
            0.0,
            -h[(nIdx - 1) * n + nIdx],
            h[(nIdx - 1) * n + nIdx - 1] - pVal,
            qVal,
          );
          h[(nIdx - 1) * n + nIdx - 1] = div.re;
          h[(nIdx - 1) * n + nIdx] = div.im;
        }
        h[nIdx * n + nIdx - 1] = 0.0;
        h[nIdx * n + nIdx] = 1.0;
        for (var i = nIdx - 2; i >= 0; i--) {
          var ra = 0.0, sa = 0.0;
          for (var j = lIdx; j <= nIdx; j++) {
            ra += h[i * n + j] * h[j * n + nIdx - 1];
            sa += h[i * n + j] * h[j * n + nIdx];
          }
          wVal = h[i * n + i] - pVal;
          if (wi[i] < 0.0) {
            z = wVal;
            rVal = ra;
            sVal = sa;
          } else {
            lIdx = i;
            if (wi[i] == 0.0) {
              final div = _cdiv(-ra, -sa, wVal, qVal);
              h[i * n + nIdx - 1] = div.re;
              h[i * n + nIdx] = div.im;
            } else {
              x = h[i * n + i + 1];
              y = h[(i + 1) * n + i];
              var vr =
                  (wr[i] - pVal) * (wr[i] - pVal) + wi[i] * wi[i] - qVal * qVal;
              final vi = (wr[i] - pVal) * 2.0 * qVal;
              if (vr == 0.0 && vi == 0.0) {
                vr =
                    eps *
                    norm *
                    (wVal.abs() + qVal.abs() + x.abs() + y.abs() + z.abs());
              }
              final div = _cdiv(
                x * rVal - z * ra + qVal * sa,
                x * sVal - z * sa - qVal * ra,
                vr,
                vi,
              );
              h[i * n + nIdx - 1] = div.re;
              h[i * n + nIdx] = div.im;
              if (x.abs() > (z.abs() + qVal.abs())) {
                h[(i + 1) * n + nIdx - 1] =
                    (-ra -
                        wVal * h[i * n + nIdx - 1] +
                        qVal * h[i * n + nIdx]) /
                    x;
                h[(i + 1) * n + nIdx] =
                    (-sa -
                        wVal * h[i * n + nIdx] -
                        qVal * h[i * n + nIdx - 1]) /
                    x;
              } else {
                final div2 = _cdiv(
                  -rVal - y * h[i * n + nIdx - 1],
                  -sVal - y * h[i * n + nIdx],
                  z,
                  qVal,
                );
                h[(i + 1) * n + nIdx - 1] = div2.re;
                h[(i + 1) * n + nIdx] = div2.im;
              }
            }
            tVal = math.max(h[i * n + nIdx - 1].abs(), h[i * n + nIdx].abs());
            if ((eps * tVal) * tVal > 1) {
              for (var j = i; j <= nIdx; j++) {
                h[j * n + nIdx - 1] /= tVal;
                h[j * n + nIdx] /= tVal;
              }
            }
          }
        }
      }
    }

    for (var j = n - 1; j >= low; j--) {
      for (var i = low; i <= high; i++) {
        var acc = 0.0;
        for (var k = low; k <= math.min(j, high); k++) {
          acc += v[i * n + k] * h[k * n + j];
        }
        v[i * n + j] = acc;
      }
    }
    return true;
  }

  /// Single-precision Cholesky factorization in pure Dart.
  static bool spotrf({
    required int uplo,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
  }) {
    if (n == 0) return true;
    final isUpper = uplo == cblasUpper;
    final a64 = Float64List(n * n);
    for (var i = 0; i < n; i++) {
      final start = isUpper ? i : 0;
      final end = isUpper ? n : i + 1;
      for (var j = start; j < end; j++) {
        final v = a[aOffset + i * lda + j];
        if (!v.isFinite) return false;
        a64[i * n + j] = v;
      }
    }
    final ok = dpotrf(uplo: uplo, n: n, a: a64, aOffset: 0, lda: n);
    if (!ok) return false;
    for (var i = 0; i < n; i++) {
      final start = isUpper ? i : 0;
      final end = isUpper ? n : i + 1;
      for (var j = start; j < end; j++) {
        a[aOffset + i * lda + j] = a64[i * n + j];
      }
    }
    return true;
  }

  /// Single-precision LU factorization with partial pivoting in pure Dart.
  static bool sgetrf({
    required int m,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) {
    if (m == 0 || n == 0) return true;
    final a64 = Float64List(m * n);
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        final v = a[aOffset + i * lda + j];
        if (!v.isFinite) return false;
        a64[i * n + j] = v;
      }
    }
    final ok = dgetrf(
      m: m,
      n: n,
      a: a64,
      aOffset: 0,
      lda: n,
      ipiv: ipiv,
      ipivOffset: ipivOffset,
    );
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        a[aOffset + i * lda + j] = a64[i * n + j];
      }
    }
    return ok;
  }

  /// Single-precision linear system solver `A * X = B` in pure Dart.
  static bool sgesv({
    required int n,
    required int nrhs,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) {
    if (n == 0 || nrhs == 0) return true;
    final a64 = Float64List(n * n);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final v = a[aOffset + i * lda + j];
        if (!v.isFinite) return false;
        a64[i * n + j] = v;
      }
    }
    final b64 = Float64List(n * nrhs);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        final v = b[bOffset + i * ldb + j];
        if (!v.isFinite) return false;
        b64[i * nrhs + j] = v;
      }
    }
    final ok = dgesv(
      n: n,
      nrhs: nrhs,
      a: a64,
      aOffset: 0,
      lda: n,
      b: b64,
      bOffset: 0,
      ldb: nrhs,
    );
    if (!ok) return false;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        b[bOffset + i * ldb + j] = b64[i * nrhs + j];
      }
    }
    return true;
  }

  /// Single-precision linear least-squares solver in pure Dart.
  static bool sgels({
    required int m,
    required int n,
    required int nrhs,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) {
    if (m == 0 || n == 0 || nrhs == 0) return true;
    final maxMN = math.max(m, n);
    final a64 = Float64List(m * n);
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        final v = a[aOffset + i * lda + j];
        if (!v.isFinite) return false;
        a64[i * n + j] = v;
      }
    }
    final b64 = Float64List(maxMN * nrhs);
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < nrhs; j++) {
        final v = b[bOffset + i * ldb + j];
        if (!v.isFinite) return false;
        b64[i * nrhs + j] = v;
      }
    }
    final ok = dgels(
      m: m,
      n: n,
      nrhs: nrhs,
      a: a64,
      aOffset: 0,
      lda: n,
      b: b64,
      bOffset: 0,
      ldb: nrhs,
    );
    if (!ok) return false;
    for (var i = 0; i < maxMN; i++) {
      for (var j = 0; j < nrhs; j++) {
        b[bOffset + i * ldb + j] = b64[i * nrhs + j];
      }
    }
    return true;
  }

  /// Single-precision Singular Value Decomposition (SVD) in pure Dart.
  static bool sgesvd({
    required String jobu,
    required String jobvt,
    required int m,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List s,
    required int sOffset,
    Float32List? u,
    int uOffset = 0,
    int? ldu,
    Float32List? vt,
    int vtOffset = 0,
    int? ldvt,
  }) {
    if (m == 0 || n == 0) return true;
    final normJobu = jobu.toUpperCase();
    final normJobvt = jobvt.toUpperCase();
    final minMN = math.min(m, n);
    final uCols = normJobu == 'A' ? m : (normJobu == 'S' ? minMN : 0);
    final vtRows = normJobvt == 'A' ? n : (normJobvt == 'S' ? minMN : 0);
    final effLdu = ldu ?? uCols;
    final effLdvt = ldvt ?? n;

    final a64 = Float64List(m * n);
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        final v = a[aOffset + i * lda + j];
        if (!v.isFinite) return false;
        a64[i * n + j] = v;
      }
    }
    final s64 = Float64List(minMN);
    final u64 = normJobu != 'N' ? Float64List(m * uCols) : null;
    final vt64 = normJobvt != 'N' ? Float64List(vtRows * n) : null;

    final ok = dgesvd(
      jobu: normJobu,
      jobvt: normJobvt,
      m: m,
      n: n,
      a: a64,
      aOffset: 0,
      lda: n,
      s: s64,
      sOffset: 0,
      u: u64,
      uOffset: 0,
      ldu: uCols,
      vt: vt64,
      vtOffset: 0,
      ldvt: n,
    );
    if (!ok) return false;
    for (var i = 0; i < minMN; i++) {
      s[sOffset + i] = s64[i];
    }
    if (u64 != null) {
      for (var i = 0; i < m; i++) {
        for (var j = 0; j < uCols; j++) {
          u![uOffset + i * effLdu + j] = u64[i * uCols + j];
        }
      }
    }
    if (vt64 != null) {
      for (var i = 0; i < vtRows; i++) {
        for (var j = 0; j < n; j++) {
          vt![vtOffset + i * effLdvt + j] = vt64[i * n + j];
        }
      }
    }
    return true;
  }

  /// Complex double-precision linear system solver `A * X = B` in pure Dart.
  static bool zgesv({
    required int n,
    required int nrhs,
    required Float64ComplexList a,
    required int aOffset,
    required int lda,
    Int32List? ipiv,
    int ipivOffset = 0,
    required Float64ComplexList b,
    required int bOffset,
    required int ldb,
  }) {
    if (n == 0 || nrhs == 0) return true;
    final aRaw = a.data;
    final bRaw = b.data;
    final aWork = Float64List(2 * n * n);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final src = 2 * (aOffset + i * lda + j);
        final re = aRaw[src];
        final im = aRaw[src + 1];
        if (!re.isFinite || !im.isFinite) return false;
        final dst = 2 * (i * n + j);
        aWork[dst] = re;
        aWork[dst + 1] = im;
      }
    }
    final bWork = Float64List(2 * n * nrhs);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        final src = 2 * (bOffset + i * ldb + j);
        final re = bRaw[src];
        final im = bRaw[src + 1];
        if (!re.isFinite || !im.isFinite) return false;
        final dst = 2 * (i * nrhs + j);
        bWork[dst] = re;
        bWork[dst + 1] = im;
      }
    }

    for (var k = 0; k < n; k++) {
      var pivot = k;
      var maxMag = _hypot(aWork[2 * (k * n + k)], aWork[2 * (k * n + k) + 1]);
      for (var i = k + 1; i < n; i++) {
        final mag = _hypot(aWork[2 * (i * n + k)], aWork[2 * (i * n + k) + 1]);
        if (mag > maxMag) {
          maxMag = mag;
          pivot = i;
        }
      }
      if (!maxMag.isFinite || maxMag == 0.0) return false;
      if (ipiv != null) {
        ipiv[ipivOffset + k] = pivot;
      }
      if (pivot != k) {
        for (var j = 0; j < n; j++) {
          final pIdx = 2 * (pivot * n + j);
          final kIdx = 2 * (k * n + j);
          final tRe = aWork[pIdx];
          final tIm = aWork[pIdx + 1];
          aWork[pIdx] = aWork[kIdx];
          aWork[pIdx + 1] = aWork[kIdx + 1];
          aWork[kIdx] = tRe;
          aWork[kIdx + 1] = tIm;
        }
        for (var j = 0; j < nrhs; j++) {
          final pIdx = 2 * (pivot * nrhs + j);
          final kIdx = 2 * (k * nrhs + j);
          final tRe = bWork[pIdx];
          final tIm = bWork[pIdx + 1];
          bWork[pIdx] = bWork[kIdx];
          bWork[pIdx + 1] = bWork[kIdx + 1];
          bWork[kIdx] = tRe;
          bWork[kIdx + 1] = tIm;
        }
      }

      final kk = 2 * (k * n + k);
      final diagRe = aWork[kk];
      final diagIm = aWork[kk + 1];
      for (var i = k + 1; i < n; i++) {
        final ik = 2 * (i * n + k);
        final mult = _cdiv(aWork[ik], aWork[ik + 1], diagRe, diagIm);
        final mr = mult.re;
        final mi = mult.im;
        for (var j = k + 1; j < n; j++) {
          final kj = 2 * (k * n + j);
          final ij = 2 * (i * n + j);
          final kr = aWork[kj];
          final ki = aWork[kj + 1];
          aWork[ij] -= mr * kr - mi * ki;
          aWork[ij + 1] -= mr * ki + mi * kr;
        }
        for (var j = 0; j < nrhs; j++) {
          final kj = 2 * (k * nrhs + j);
          final ij = 2 * (i * nrhs + j);
          final kr = bWork[kj];
          final ki = bWork[kj + 1];
          bWork[ij] -= mr * kr - mi * ki;
          bWork[ij + 1] -= mr * ki + mi * kr;
        }
      }
    }

    for (var k = n - 1; k >= 0; k--) {
      final kk = 2 * (k * n + k);
      final diagRe = aWork[kk];
      final diagIm = aWork[kk + 1];
      for (var j = 0; j < nrhs; j++) {
        final kj = 2 * (k * nrhs + j);
        var sRe = bWork[kj];
        var sIm = bWork[kj + 1];
        for (var l = k + 1; l < n; l++) {
          final kl = 2 * (k * n + l);
          final lj = 2 * (l * nrhs + j);
          final ar = aWork[kl];
          final ai = aWork[kl + 1];
          final xr = bWork[lj];
          final xi = bWork[lj + 1];
          sRe -= ar * xr - ai * xi;
          sIm -= ar * xi + ai * xr;
        }
        final sol = _cdiv(sRe, sIm, diagRe, diagIm);
        if (!sol.re.isFinite || !sol.im.isFinite) return false;
        bWork[kj] = sol.re;
        bWork[kj + 1] = sol.im;
      }
    }

    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        final src = 2 * (i * nrhs + j);
        final dst = 2 * (bOffset + i * ldb + j);
        bRaw[dst] = bWork[src];
        bRaw[dst + 1] = bWork[src + 1];
      }
    }
    return true;
  }

  /// Complex double-precision general eigensolver in pure Dart.
  static bool zgeev({
    required String jobvl,
    required String jobvr,
    required int n,
    required Float64ComplexList a,
    required int aOffset,
    required int lda,
    required Float64ComplexList w,
    required int wOffset,
    Float64ComplexList? vl,
    int vlOffset = 0,
    int? ldvl,
    Float64ComplexList? vr,
    int vrOffset = 0,
    int? ldvr,
  }) {
    final normJobvl = jobvl.toUpperCase();
    final normJobvr = jobvr.toUpperCase();
    final wantVl = normJobvl == 'V';
    final wantVr = normJobvr == 'V';
    final effLdvl = ldvl ?? n;
    final effLdvr = ldvr ?? n;
    if (n == 0) return true;

    final aRaw = a.data;
    final wRaw = w.data;
    final h = Float64List(2 * n * n);
    var normAcc = 0.0;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final src = 2 * (aOffset + i * lda + j);
        final re = aRaw[src];
        final im = aRaw[src + 1];
        if (!re.isFinite || !im.isFinite) return false;
        final dst = 2 * (i * n + j);
        h[dst] = re;
        h[dst + 1] = im;
        normAcc += _hypot(re, im);
      }
    }

    if (n == 1) {
      wRaw[2 * wOffset] = h[0];
      wRaw[2 * wOffset + 1] = h[1];
      if (wantVl) {
        final vlRaw = vl!.data;
        vlRaw[2 * vlOffset] = 1.0;
        vlRaw[2 * vlOffset + 1] = 0.0;
      }
      if (wantVr) {
        final vrRaw = vr!.data;
        vrRaw[2 * vrOffset] = 1.0;
        vrRaw[2 * vrOffset + 1] = 0.0;
      }
      return true;
    }

    final wantVectors = wantVl || wantVr;
    final q = wantVectors ? Float64List(2 * n * n) : Float64List(0);
    if (wantVectors) {
      for (var i = 0; i < n; i++) {
        q[2 * (i * n + i)] = 1.0;
      }
    }

    // 1. Reduce H to upper Hessenberg form via unitary Householder reflectors.
    final vRe = Float64List(n);
    final vIm = Float64List(n);
    for (var k = 0; k < n - 2; k++) {
      var scale = 0.0;
      for (var i = k + 1; i < n; i++) {
        final mag = _hypot(h[2 * (i * n + k)], h[2 * (i * n + k) + 1]);
        if (mag > scale) scale = mag;
      }
      if (scale == 0.0) continue;

      var sqSum = 0.0;
      for (var i = k + 1; i < n; i++) {
        final r = h[2 * (i * n + k)] / scale;
        final im = h[2 * (i * n + k) + 1] / scale;
        sqSum += r * r + im * im;
      }
      final normX = scale * math.sqrt(sqSum);
      final x0Re = h[2 * ((k + 1) * n + k)];
      final x0Im = h[2 * ((k + 1) * n + k) + 1];
      final ax0 = _hypot(x0Re, x0Im);
      final uRe = ax0 == 0.0 ? 1.0 : x0Re / ax0;
      final uIm = ax0 == 0.0 ? 0.0 : x0Im / ax0;

      // alpha = -u * normX; vOrig[0] = x0 - alpha = u * (ax0 + normX)
      final v0Re = x0Re + uRe * normX;
      final v0Im = x0Im + uIm * normX;
      vRe[k + 1] = 1.0;
      vIm[k + 1] = 0.0;
      var vNormSq = 1.0;
      for (var i = k + 2; i < n; i++) {
        final div = _cdiv(
          h[2 * (i * n + k)],
          h[2 * (i * n + k) + 1],
          v0Re,
          v0Im,
        );
        vRe[i] = div.re;
        vIm[i] = div.im;
        vNormSq += div.re * div.re + div.im * div.im;
      }
      final tau = 2.0 / vNormSq;

      // H := P * H (left multiply rows k+1..n-1 across columns k..n-1)
      for (var j = k; j < n; j++) {
        var dotRe = 0.0;
        var dotIm = 0.0;
        for (var i = k + 1; i < n; i++) {
          final hIdx = 2 * (i * n + j);
          final hr = h[hIdx];
          final hi = h[hIdx + 1];
          // conj(v[i]) * H[i, j]
          dotRe += vRe[i] * hr + vIm[i] * hi;
          dotIm += vRe[i] * hi - vIm[i] * hr;
        }
        dotRe *= tau;
        dotIm *= tau;
        for (var i = k + 1; i < n; i++) {
          final hIdx = 2 * (i * n + j);
          h[hIdx] -= vRe[i] * dotRe - vIm[i] * dotIm;
          h[hIdx + 1] -= vRe[i] * dotIm + vIm[i] * dotRe;
        }
      }

      // H := H * P (right multiply columns k+1..n-1 across rows 0..n-1)
      for (var i = 0; i < n; i++) {
        var dotRe = 0.0;
        var dotIm = 0.0;
        for (var j = k + 1; j < n; j++) {
          final hIdx = 2 * (i * n + j);
          final hr = h[hIdx];
          final hi = h[hIdx + 1];
          // H[i, j] * v[j]
          dotRe += hr * vRe[j] - hi * vIm[j];
          dotIm += hr * vIm[j] + hi * vRe[j];
        }
        dotRe *= tau;
        dotIm *= tau;
        for (var j = k + 1; j < n; j++) {
          final hIdx = 2 * (i * n + j);
          // dot * conj(v[j])
          h[hIdx] -= dotRe * vRe[j] + dotIm * vIm[j];
          h[hIdx + 1] -= dotIm * vRe[j] - dotRe * vIm[j];
        }
      }

      // Clean subdiagonal entries below (k+1, k).
      for (var i = k + 2; i < n; i++) {
        final hIdx = 2 * (i * n + k);
        h[hIdx] = 0.0;
        h[hIdx + 1] = 0.0;
      }

      if (wantVectors) {
        for (var i = 0; i < n; i++) {
          var dotRe = 0.0;
          var dotIm = 0.0;
          for (var j = k + 1; j < n; j++) {
            final qIdx = 2 * (i * n + j);
            final qr = q[qIdx];
            final qi = q[qIdx + 1];
            dotRe += qr * vRe[j] - qi * vIm[j];
            dotIm += qr * vIm[j] + qi * vRe[j];
          }
          dotRe *= tau;
          dotIm *= tau;
          for (var j = k + 1; j < n; j++) {
            final qIdx = 2 * (i * n + j);
            q[qIdx] -= dotRe * vRe[j] + dotIm * vIm[j];
            q[qIdx + 1] -= dotIm * vRe[j] - dotRe * vIm[j];
          }
        }
      }
    }

    // 2. Shifted complex Hessenberg QR iteration to upper triangular Schur form.
    const eps = 2.220446049250313e-16;
    final rotC = Float64List(n);
    final rotSRe = Float64List(n);
    final rotSIm = Float64List(n);
    var m = n - 1;
    var iter = 0;
    final maxIter = math.max(60, 40 * n);
    var totalIter = 0;

    while (m > 0) {
      var l = m;
      while (l > 0) {
        final sub = _hypot(h[2 * (l * n + l - 1)], h[2 * (l * n + l - 1) + 1]);
        final diagSum =
            _hypot(
              h[2 * ((l - 1) * n + l - 1)],
              h[2 * ((l - 1) * n + l - 1) + 1],
            ) +
            _hypot(h[2 * (l * n + l)], h[2 * (l * n + l) + 1]);
        final tol = math.max(1e-300, eps * math.max(diagSum, normAcc));
        if (sub <= tol) {
          h[2 * (l * n + l - 1)] = 0.0;
          h[2 * (l * n + l - 1) + 1] = 0.0;
          break;
        }
        l--;
      }

      if (l == m) {
        m--;
        iter = 0;
        continue;
      }

      iter++;
      totalIter++;
      if (totalIter > maxIter * n) return false;

      // Compute Wilkinson shift (or ad-hoc exceptional shift every 10 iters).
      double muRe;
      double muIm;
      if (iter % 10 == 0) {
        final s1 = _hypot(h[2 * (m * n + m - 1)], h[2 * (m * n + m - 1) + 1]);
        final s2 = m - 2 >= l
            ? _hypot(
                h[2 * ((m - 1) * n + m - 2)],
                h[2 * ((m - 1) * n + m - 2) + 1],
              )
            : 0.0;
        final mag = s1 + s2;
        muRe = h[2 * (m * n + m)] + 0.75 * mag;
        muIm = h[2 * (m * n + m) + 1] + 0.4330127018922193 * mag;
      } else {
        final aIdx = 2 * ((m - 1) * n + m - 1);
        final bIdx = 2 * ((m - 1) * n + m);
        final cIdx = 2 * (m * n + m - 1);
        final dIdx = 2 * (m * n + m);
        final aRe = h[aIdx];
        final aIm = h[aIdx + 1];
        final bRe = h[bIdx];
        final bIm = h[bIdx + 1];
        final cRe = h[cIdx];
        final cIm = h[cIdx + 1];
        final dRe = h[dIdx];
        final dIm = h[dIdx + 1];

        final deltaRe = 0.5 * (aRe - dRe);
        final deltaIm = 0.5 * (aIm - dIm);
        final bcRe = bRe * cRe - bIm * cIm;
        final bcIm = bRe * cIm + bIm * cRe;
        final disc = _csqrt(
          deltaRe * deltaRe - deltaIm * deltaIm + bcRe,
          2.0 * deltaRe * deltaIm + bcIm,
        );
        final midRe = 0.5 * (aRe + dRe);
        final midIm = 0.5 * (aIm + dIm);
        final r1Re = midRe + disc.re;
        final r1Im = midIm + disc.im;
        final r2Re = midRe - disc.re;
        final r2Im = midIm - disc.im;
        final d1 = _hypot(r1Re - dRe, r1Im - dIm);
        final d2 = _hypot(r2Re - dRe, r2Im - dIm);
        if (d1 <= d2) {
          muRe = r1Re;
          muIm = r1Im;
        } else {
          muRe = r2Re;
          muIm = r2Im;
        }
      }

      // Shift active diagonal entries by -mu.
      for (var i = l; i <= m; i++) {
        final dIdx = 2 * (i * n + i);
        h[dIdx] -= muRe;
        h[dIdx + 1] -= muIm;
      }

      // Givens QR factorization of shifted Hessenberg block l..m.
      for (var i = l; i < m; i++) {
        final xIdx = 2 * (i * n + i);
        final yIdx = 2 * ((i + 1) * n + i);
        final xr = h[xIdx];
        final xi = h[xIdx + 1];
        final yr = h[yIdx];
        final yi = h[yIdx + 1];
        final ax = _hypot(xr, xi);
        final ay = _hypot(yr, yi);
        if (ay == 0.0) {
          rotC[i] = 1.0;
          rotSRe[i] = 0.0;
          rotSIm[i] = 0.0;
          continue;
        }
        final r = _hypot(ax, ay);
        final double c;
        final double sr;
        final double si;
        if (ax == 0.0) {
          c = 0.0;
          sr = yr / ay;
          si = -yi / ay;
        } else {
          c = ax / r;
          final ux = xr / ax;
          final uy = xi / ax;
          final cyr = yr / r;
          final cyi = -yi / r;
          // s = u * conj(y) / r
          sr = ux * cyr - uy * cyi;
          si = ux * cyi + uy * cyr;
        }
        rotC[i] = c;
        rotSRe[i] = sr;
        rotSIm[i] = si;

        // Apply G = [[c, s], [-conj(s), c]] from left to rows (i, i+1), cols i..n-1
        for (var j = i; j < n; j++) {
          final p1 = 2 * (i * n + j);
          final p2 = 2 * ((i + 1) * n + j);
          final a1r = h[p1];
          final a1i = h[p1 + 1];
          final a2r = h[p2];
          final a2i = h[p2 + 1];
          h[p1] = c * a1r + sr * a2r - si * a2i;
          h[p1 + 1] = c * a1i + sr * a2i + si * a2r;
          // -conj(s) * a1 + c * a2
          h[p2] = -sr * a1r - si * a1i + c * a2r;
          h[p2 + 1] = -sr * a1i + si * a1r + c * a2i;
        }
      }

      // Apply G^H = [[c, -s], [conj(s), c]] from right to cols (i, i+1), rows 0..min(m, i+1)
      for (var i = l; i < m; i++) {
        final c = rotC[i];
        final sr = rotSRe[i];
        final si = rotSIm[i];
        if (c == 1.0 && sr == 0.0 && si == 0.0) continue;
        final maxRow = math.min(m, i + 1);
        for (var row = 0; row <= maxRow; row++) {
          final p1 = 2 * (row * n + i);
          final p2 = 2 * (row * n + i + 1);
          final a1r = h[p1];
          final a1i = h[p1 + 1];
          final a2r = h[p2];
          final a2i = h[p2 + 1];
          // col i = c * a1 + conj(s) * a2
          h[p1] = c * a1r + sr * a2r + si * a2i;
          h[p1 + 1] = c * a1i + sr * a2i - si * a2r;
          // col i+1 = -s * a1 + c * a2
          h[p2] = -(sr * a1r - si * a1i) + c * a2r;
          h[p2 + 1] = -(sr * a1i + si * a1r) + c * a2i;
        }
        if (wantVectors) {
          for (var row = 0; row < n; row++) {
            final p1 = 2 * (row * n + i);
            final p2 = 2 * (row * n + i + 1);
            final q1r = q[p1];
            final q1i = q[p1 + 1];
            final q2r = q[p2];
            final q2i = q[p2 + 1];
            q[p1] = c * q1r + sr * q2r + si * q2i;
            q[p1 + 1] = c * q1i + sr * q2i - si * q2r;
            q[p2] = -(sr * q1r - si * q1i) + c * q2r;
            q[p2 + 1] = -(sr * q1i + si * q1r) + c * q2i;
          }
        }
      }

      // Restore shift +mu on diagonal entries.
      for (var i = l; i <= m; i++) {
        final dIdx = 2 * (i * n + i);
        h[dIdx] += muRe;
        h[dIdx + 1] += muIm;
      }
    }

    // 3. Extract eigenvalues from diagonal of Schur form T.
    for (var i = 0; i < n; i++) {
      final dIdx = 2 * (i * n + i);
      final wr = h[dIdx];
      final wi = h[dIdx + 1];
      if (!wr.isFinite || !wi.isFinite) return false;
      wRaw[2 * (wOffset + i)] = wr;
      wRaw[2 * (wOffset + i) + 1] = wi;
    }

    final smax = math.max(1e-300, eps * normAcc);

    // 4. Right eigenvectors: solve T * y = lambda * y, then vr[:, k] = Q * y.
    if (wantVr) {
      final vrRaw = vr!.data;
      final yRe = Float64List(n);
      final yIm = Float64List(n);
      for (var k = 0; k < n; k++) {
        final lamRe = h[2 * (k * n + k)];
        final lamIm = h[2 * (k * n + k) + 1];
        yRe[k] = 1.0;
        yIm[k] = 0.0;
        for (var i = k - 1; i >= 0; i--) {
          var sumRe = 0.0;
          var sumIm = 0.0;
          for (var j = i + 1; j <= k; j++) {
            final tIdx = 2 * (i * n + j);
            final tr = h[tIdx];
            final ti = h[tIdx + 1];
            sumRe += tr * yRe[j] - ti * yIm[j];
            sumIm += tr * yIm[j] + ti * yRe[j];
          }
          var dRe = lamRe - h[2 * (i * n + i)];
          var dIm = lamIm - h[2 * (i * n + i) + 1];
          if (_hypot(dRe, dIm) < smax) {
            dRe = smax;
            dIm = 0.0;
          }
          final div = _cdiv(sumRe, sumIm, dRe, dIm);
          yRe[i] = div.re;
          yIm[i] = div.im;
          final mag = _hypot(div.re, div.im);
          if (mag > 1e10) {
            final invScale = 1.0 / mag;
            for (var s = i; s <= k; s++) {
              yRe[s] *= invScale;
              yIm[s] *= invScale;
            }
          }
        }
        var normSq = 0.0;
        for (var i = 0; i < n; i++) {
          var xRe = 0.0;
          var xIm = 0.0;
          for (var j = 0; j <= k; j++) {
            final qIdx = 2 * (i * n + j);
            final qr = q[qIdx];
            final qi = q[qIdx + 1];
            xRe += qr * yRe[j] - qi * yIm[j];
            xIm += qr * yIm[j] + qi * yRe[j];
          }
          final dst = 2 * (vrOffset + i * effLdvr + k);
          vrRaw[dst] = xRe;
          vrRaw[dst + 1] = xIm;
          normSq += xRe * xRe + xIm * xIm;
        }
        if (normSq > 0.0) {
          final invNorm = 1.0 / math.sqrt(normSq);
          for (var i = 0; i < n; i++) {
            final dst = 2 * (vrOffset + i * effLdvr + k);
            vrRaw[dst] *= invNorm;
            vrRaw[dst + 1] *= invNorm;
          }
        }
      }
    }

    // 5. Left eigenvectors: solve T^H * y = conj(lambda) * y, vl[:, k] = Q * y.
    if (wantVl) {
      final vlRaw = vl!.data;
      final yRe = Float64List(n);
      final yIm = Float64List(n);
      for (var k = 0; k < n; k++) {
        final cLamRe = h[2 * (k * n + k)];
        final cLamIm = -h[2 * (k * n + k) + 1];
        yRe[k] = 1.0;
        yIm[k] = 0.0;
        for (var i = k + 1; i < n; i++) {
          var sumRe = 0.0;
          var sumIm = 0.0;
          for (var j = k; j < i; j++) {
            // (T^H)[i, j] = conj(T[j, i])
            final tIdx = 2 * (j * n + i);
            final tr = h[tIdx];
            final ti = -h[tIdx + 1];
            sumRe += tr * yRe[j] - ti * yIm[j];
            sumIm += tr * yIm[j] + ti * yRe[j];
          }
          var dRe = cLamRe - h[2 * (i * n + i)];
          var dIm = cLamIm + h[2 * (i * n + i) + 1];
          if (_hypot(dRe, dIm) < smax) {
            dRe = smax;
            dIm = 0.0;
          }
          final div = _cdiv(sumRe, sumIm, dRe, dIm);
          yRe[i] = div.re;
          yIm[i] = div.im;
          final mag = _hypot(div.re, div.im);
          if (mag > 1e10) {
            final invScale = 1.0 / mag;
            for (var s = k; s <= i; s++) {
              yRe[s] *= invScale;
              yIm[s] *= invScale;
            }
          }
        }
        var normSq = 0.0;
        for (var i = 0; i < n; i++) {
          var xRe = 0.0;
          var xIm = 0.0;
          for (var j = k; j < n; j++) {
            final qIdx = 2 * (i * n + j);
            final qr = q[qIdx];
            final qi = q[qIdx + 1];
            xRe += qr * yRe[j] - qi * yIm[j];
            xIm += qr * yIm[j] + qi * yRe[j];
          }
          final dst = 2 * (vlOffset + i * effLdvl + k);
          vlRaw[dst] = xRe;
          vlRaw[dst + 1] = xIm;
          normSq += xRe * xRe + xIm * xIm;
        }
        if (normSq > 0.0) {
          final invNorm = 1.0 / math.sqrt(normSq);
          for (var i = 0; i < n; i++) {
            final dst = 2 * (vlOffset + i * effLdvl + k);
            vlRaw[dst] *= invNorm;
            vlRaw[dst + 1] *= invNorm;
          }
        }
      }
    }

    return true;
  }

  static ({double re, double im}) _csqrt(double re, double im) {
    final mag = _hypot(re, im);
    if (mag == 0.0) return (re: 0.0, im: 0.0);
    if (re >= 0.0) {
      final r = math.sqrt(0.5 * (mag + re));
      return (re: r, im: im / (2.0 * r));
    } else {
      final iAbs = math.sqrt(0.5 * (mag - re));
      final i = im >= 0.0 ? iAbs : -iAbs;
      return (re: im / (2.0 * i), im: i);
    }
  }

  static ({double re, double im}) _cdiv(
    double xr,
    double xi,
    double yr,
    double yi,
  ) {
    if (yr.abs() > yi.abs()) {
      final ratio = yi / yr;
      final denom = yr + ratio * yi;
      return (re: (xr + ratio * xi) / denom, im: (xi - ratio * xr) / denom);
    } else {
      final ratio = yr / yi;
      final denom = yi + ratio * yr;
      return (re: (ratio * xr + xi) / denom, im: (ratio * xi - xr) / denom);
    }
  }

  static double _hypot(double a, double b) {
    if (a.abs() > b.abs()) {
      final ratio = b / a;
      return a.abs() * math.sqrt(1 + ratio * ratio);
    } else if (b != 0) {
      final ratio = a / b;
      return b.abs() * math.sqrt(1 + ratio * ratio);
    } else {
      return 0.0;
    }
  }
}
