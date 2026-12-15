// coverage:ignore-file
import 'dart:ffi' as ffi;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../type/types/complex.dart';
import '../blas/cblas_constants.dart';
import '../utils/library_loader_ffi.dart';

/// Native LAPACK bindings via dart:ffi.
abstract final class LapackNative {
  static final List<ffi.DynamicLibrary> _libs = platformBlasLibraries;

  static final bool _hasLapackeDpotrf = hasSymbol('LAPACKE_dpotrf', _libs);
  static final bool _hasDpotrf = hasSymbol('dpotrf_', _libs);
  static final bool _hasLapackeDgesv = hasSymbol('LAPACKE_dgesv', _libs);
  static final bool _hasClapackDgesv = hasSymbol('clapack_dgesv', _libs);
  static final bool _hasDgesv = hasSymbol('dgesv_', _libs);
  static final bool _hasLapackeDgels = hasSymbol('LAPACKE_dgels', _libs);
  static final bool _hasDgels = hasSymbol('dgels_', _libs);
  static final bool _hasLapackeDsyevd = hasSymbol('LAPACKE_dsyevd', _libs);
  static final bool _hasDsyevd = hasSymbol('dsyevd_', _libs);
  static final bool _hasLapackeDsyev = hasSymbol('LAPACKE_dsyev', _libs);
  static final bool _hasDsyev = hasSymbol('dsyev_', _libs);
  static final bool _hasLapackeSsyev = hasSymbol('LAPACKE_ssyev', _libs);
  static final bool _hasSsyev = hasSymbol('ssyev_', _libs);
  static final bool _hasLapackeDgesdd = hasSymbol('LAPACKE_dgesdd', _libs);
  static final bool _hasDgesdd = hasSymbol('dgesdd_', _libs);
  static final bool _hasLapackeDgesvd = hasSymbol('LAPACKE_dgesvd', _libs);
  static final bool _hasDgesvd = hasSymbol('dgesvd_', _libs);
  static final bool _hasLapackeDgetrf = hasSymbol('LAPACKE_dgetrf', _libs);
  static final bool _hasDgetrf = hasSymbol('dgetrf_', _libs);
  static final bool _hasLapackeDgetri = hasSymbol('LAPACKE_dgetri', _libs);
  static final bool _hasDgetri = hasSymbol('dgetri_', _libs);
  static final bool _hasLapackeDgeqrf = hasSymbol('LAPACKE_dgeqrf', _libs);
  static final bool _hasDgeqrf = hasSymbol('dgeqrf_', _libs);
  static final bool _hasLapackeDorgqr = hasSymbol('LAPACKE_dorgqr', _libs);
  static final bool _hasDorgqr = hasSymbol('dorgqr_', _libs);
  static final bool _hasLapackeDgeev = hasSymbol('LAPACKE_dgeev', _libs);
  static final bool _hasDgeev = hasSymbol('dgeev_', _libs);
  static final bool _hasLapackeSpotrf = hasSymbol('LAPACKE_spotrf', _libs);
  static final bool _hasSpotrf = hasSymbol('spotrf_', _libs);
  static final bool _hasLapackeSgetrf = hasSymbol('LAPACKE_sgetrf', _libs);
  static final bool _hasSgetrf = hasSymbol('sgetrf_', _libs);
  static final bool _hasLapackeSgesv = hasSymbol('LAPACKE_sgesv', _libs);
  static final bool _hasClapackSgesv = hasSymbol('clapack_sgesv', _libs);
  static final bool _hasSgesv = hasSymbol('sgesv_', _libs);
  static final bool _hasLapackeSgels = hasSymbol('LAPACKE_sgels', _libs);
  static final bool _hasSgels = hasSymbol('sgels_', _libs);
  static final bool _hasLapackeSgesvd = hasSymbol('LAPACKE_sgesvd', _libs);
  static final bool _hasSgesvd = hasSymbol('sgesvd_', _libs);
  static final bool _hasLapackeZgesv = hasSymbol('LAPACKE_zgesv', _libs);
  static final bool _hasZgesv = hasSymbol('zgesv_', _libs);
  static final bool _hasLapackeZgeev = hasSymbol('LAPACKE_zgeev', _libs);
  static final bool _hasZgeev = hasSymbol('zgeev_', _libs);

  /// Whether native LAPACK is available.
  static bool get isAvailable =>
      _libs.isNotEmpty &&
      (_hasLapackeDpotrf ||
          _hasDpotrf ||
          _hasDgesv ||
          _hasLapackeDgesv ||
          _hasClapackDgesv ||
          _hasLapackeDgesdd ||
          _hasDgesdd ||
          _hasLapackeDgesvd ||
          _hasDgesvd ||
          _hasLapackeDsyevd ||
          _hasDsyevd ||
          _hasLapackeDgetrf ||
          _hasDgetrf ||
          _hasLapackeDgeqrf ||
          _hasDgeqrf ||
          _hasLapackeDgeev ||
          _hasDgeev ||
          _hasLapackeSpotrf ||
          _hasSpotrf ||
          _hasLapackeSgetrf ||
          _hasSgetrf ||
          _hasLapackeSgesv ||
          _hasClapackSgesv ||
          _hasSgesv ||
          _hasLapackeSgels ||
          _hasSgels ||
          _hasLapackeSgesvd ||
          _hasSgesvd ||
          _hasLapackeZgesv ||
          _hasZgesv ||
          _hasLapackeZgeev ||
          _hasZgeev);

  static bool get hasDpotrf => _hasLapackeDpotrf || _hasDpotrf;
  static bool get hasDgesv => _hasLapackeDgesv || _hasClapackDgesv || _hasDgesv;
  static bool get hasDgels => _hasLapackeDgels || _hasDgels;
  static bool get hasDsyev =>
      _hasLapackeDsyevd || _hasDsyevd || _hasLapackeDsyev || _hasDsyev;
  static bool get hasSsyev => _hasLapackeSsyev || _hasSsyev;
  static bool get hasDgesvd =>
      _hasLapackeDgesdd || _hasDgesdd || _hasLapackeDgesvd || _hasDgesvd;
  static bool get hasDgetrf => _hasLapackeDgetrf || _hasDgetrf;
  static bool get hasDgetri => _hasLapackeDgetri || _hasDgetri;
  static bool get hasDgeqrf => _hasLapackeDgeqrf || _hasDgeqrf;
  static bool get hasDorgqr => _hasLapackeDorgqr || _hasDorgqr;
  static bool get hasDgeev => _hasLapackeDgeev || _hasDgeev;
  static bool get hasSpotrf => _hasLapackeSpotrf || _hasSpotrf;
  static bool get hasSgetrf => _hasLapackeSgetrf || _hasSgetrf;
  static bool get hasSgesv => _hasLapackeSgesv || _hasClapackSgesv || _hasSgesv;
  static bool get hasSgels => _hasLapackeSgels || _hasSgels;
  static bool get hasSgesvd => _hasLapackeSgesvd || _hasSgesvd;
  static bool get hasZgesv => _hasLapackeZgesv || _hasZgesv;
  static bool get hasZgeev => _hasLapackeZgeev || _hasZgeev;

  static bool? dpotrf({
    required int uplo,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
  }) {
    if (!hasDpotrf) return null;
    if (n < 0 || lda < n) return false;
    if (uplo != cblasUpper && uplo != cblasLower) return false;
    if (n == 0) return true;
    final isUpper = uplo == cblasUpper;
    for (var i = 0; i < n; i++) {
      final start = isUpper ? i : 0;
      final end = isUpper ? n : i + 1;
      for (var j = start; j < end; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    final aRequired = aOffset + (n - 1) * lda + n;
    if (a.length < aRequired) return false;

    if (_hasLapackeDpotrf) {
      if (useDynamicLookup) {
        final fn = _dynLapackeDpotrf;
        if (fn == null) return null;
        final aSpan = (n - 1) * lda + n;
        return using((arena) {
          final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
          final info = fn(
            cblasRowMajor,
            isUpper ? _asciiUpper : _asciiLower,
            n,
            aPtr,
            lda,
          );
          if (info != 0) return false;
          for (var i = 0; i < n; i++) {
            final d = aPtr[i * lda + i];
            if (!d.isFinite || !(d > 0.0)) return false;
          }
          copyFloat64FromArena(aPtr, a, aOffset, aSpan);
          return true;
        });
      }
      final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
      final info = _lapackeDpotrf(
        cblasRowMajor,
        isUpper ? _asciiUpper : _asciiLower,
        n,
        aView.address,
        lda,
      );
      if (info != 0) return false;
      for (var i = 0; i < n; i++) {
        final d = aView[i * lda + i];
        if (!d.isFinite || !(d > 0.0)) return false;
      }
      return true;
    }

    if (_hasDpotrf) {
      return using((arena) {
        final fortranUplo = isUpper ? 76 : 85;
        final uploPtr = arena<ffi.Uint8>()..value = fortranUplo;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = lda;
        final info = arena<ffi.Int32>();

        if (useDynamicLookup) {
          final fn = _dynFortranDpotrf;
          if (fn == null) return null;
          final aSpan = (n - 1) * lda + n;
          final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
          fn(uploPtr, nPtr, aPtr, ldaPtr, info);
          if (info.value != 0) return false;
          for (var i = 0; i < n; i++) {
            final d = aPtr[i * lda + i];
            if (!d.isFinite || !(d > 0.0)) return false;
          }
          copyFloat64FromArena(aPtr, a, aOffset, aSpan);
          return true;
        }

        final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
        _fortranDpotrf(uploPtr, nPtr, aView.address, ldaPtr, info);
        if (info.value != 0) return false;
        for (var i = 0; i < n; i++) {
          final d = aView[i * lda + i];
          if (!d.isFinite || !(d > 0.0)) return false;
        }
        return true;
      });
    }

    return false;
  }

  static bool? dgesv({
    required int n,
    required int nrhs,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) {
    if (!hasDgesv) return null;
    if (n < 0 || nrhs < 0 || lda < n || (nrhs > 0 && ldb < nrhs)) return false;
    if (n == 0 || nrhs == 0) return true;
    final aRequired = aOffset + (n - 1) * lda + n;
    final bRequired = bOffset + (n - 1) * ldb + nrhs;
    if (a.length < aRequired || b.length < bRequired) return false;

    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        if (!b[bOffset + i * ldb + j].isFinite) return false;
      }
    }

    if (_hasLapackeDgesv || _hasClapackDgesv) {
      return using((arena) {
        final aLen = n * lda;
        final aPtr = arena<ffi.Double>(aLen);
        if (lda == n) {
          aPtr.asTypedList(n * n).setRange(0, n * n, a, aOffset);
        } else {
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < n; j++) {
              aPtr[i * lda + j] = a[aOffset + i * lda + j];
            }
          }
        }

        final isContiguous1D = nrhs == 1 && ldb == 1 && !useDynamicLookup;
        final ipiv = arena<ffi.Int32>(n);

        if (isContiguous1D) {
          final bView = bOffset == 0 ? b : Float64List.sublistView(b, bOffset);
          final info = _hasLapackeDgesv
              ? _lapackeDgesv(
                  cblasRowMajor,
                  n,
                  nrhs,
                  aPtr,
                  lda,
                  ipiv,
                  bView.address,
                  ldb,
                )
              : _clapackDgesv(
                  cblasRowMajor,
                  n,
                  nrhs,
                  aPtr,
                  lda,
                  ipiv,
                  bView.address,
                  ldb,
                );
          if (info != 0) return false;
          for (var i = 0; i < n; i++) {
            if (aPtr[i * lda + i].isNaN) return false;
          }
          return true;
        } else {
          final bLen = n * ldb;
          final bPtr = arena<ffi.Double>(bLen);
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < nrhs; j++) {
              bPtr[i * ldb + j] = b[bOffset + i * ldb + j];
            }
          }
          final lapackeFn = useDynamicLookup ? _dynLapackeDgesv : _lapackeDgesv;
          final clapackFn = useDynamicLookup ? _dynClapackDgesv : _clapackDgesv;
          final fn = _hasLapackeDgesv ? lapackeFn : clapackFn;
          if (fn == null) return null;
          final info = fn(cblasRowMajor, n, nrhs, aPtr, lda, ipiv, bPtr, ldb);
          if (info == 0) {
            for (var i = 0; i < n; i++) {
              if (aPtr[i * lda + i].isNaN) return false;
            }
            for (var i = 0; i < n; i++) {
              for (var j = 0; j < nrhs; j++) {
                b[bOffset + i * ldb + j] = bPtr[i * ldb + j];
              }
            }
            return true;
          }
          return false;
        }
      });
    }

    if (_hasDgesv) {
      return using((arena) {
        final aFortran = arena<ffi.Double>(n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            aFortran[j * n + i] = a[aOffset + i * lda + j];
          }
        }

        final bFortran = arena<ffi.Double>(n * nrhs);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < nrhs; j++) {
            bFortran[j * n + i] = b[bOffset + i * ldb + j];
          }
        }

        final nPtr = arena<ffi.Int32>()..value = n;
        final nrhsPtr = arena<ffi.Int32>()..value = nrhs;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final ldbPtr = arena<ffi.Int32>()..value = n;
        final ipiv = arena<ffi.Int32>(n);
        final info = arena<ffi.Int32>();

        final fn = useDynamicLookup ? _dynFortranDgesv : _fortranDgesv;
        if (fn == null) return null;
        fn(nPtr, nrhsPtr, aFortran, ldaPtr, ipiv, bFortran, ldbPtr, info);

        if (info.value == 0) {
          for (var i = 0; i < n; i++) {
            if (aFortran[i * n + i].isNaN) return false;
          }
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < nrhs; j++) {
              b[bOffset + i * ldb + j] = bFortran[j * n + i];
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? dgels({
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
    if (!hasDgels) return null;
    if (m == 0 || n == 0 || nrhs == 0) return true;

    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < nrhs; j++) {
        if (!b[bOffset + i * ldb + j].isFinite) return false;
      }
    }

    if (_hasLapackeDgels) {
      if (useDynamicLookup) {
        final fn = _dynLapackeDgels;
        if (fn == null) return null;
        final maxMN = m > n ? m : n;
        final bSpan = (maxMN - 1) * ldb + nrhs;
        return using((arena) {
          final aCopy = arena<ffi.Double>(m * n);
          for (var i = 0; i < m; i++) {
            for (var j = 0; j < n; j++) {
              aCopy[i * n + j] = a[aOffset + i * lda + j];
            }
          }
          final bPtr = copyFloat64ToArena(arena, b, bOffset, bSpan);
          final info = fn(cblasRowMajor, 78, m, n, nrhs, aCopy, n, bPtr, ldb);
          if (info == 0) {
            final minMN = m < n ? m : n;
            var maxDiag = 0.0;
            for (var k = 0; k < minMN; k++) {
              final d = aCopy[k * n + k].abs();
              if (d > maxDiag) maxDiag = d;
            }
            if (!(maxDiag > 0.0)) return false;
            final tol = 10.0 * maxMN * 2.220446049250313e-16 * maxDiag;
            for (var k = 0; k < minMN; k++) {
              if (!(aCopy[k * n + k].abs() >= tol)) return false;
            }
            copyFloat64FromArena(bPtr, b, bOffset, bSpan);
            return true;
          }
          return false;
        });
      }
      final bView = bOffset == 0 ? b : Float64List.sublistView(b, bOffset);
      final aCopy = Float64List(m * n);
      for (var i = 0; i < m; i++) {
        for (var j = 0; j < n; j++) {
          aCopy[i * n + j] = a[aOffset + i * lda + j];
        }
      }
      final info = _lapackeDgels(
        cblasRowMajor,
        78, // 'N'
        m,
        n,
        nrhs,
        aCopy.address,
        n,
        bView.address,
        ldb,
      );
      if (info == 0) {
        final minMN = m < n ? m : n;
        final maxMN = m > n ? m : n;
        var maxDiag = 0.0;
        for (var k = 0; k < minMN; k++) {
          final d = aCopy[k * n + k].abs();
          if (d > maxDiag) maxDiag = d;
        }
        if (!(maxDiag > 0.0)) return false;
        final tol = 10.0 * maxMN * 2.220446049250313e-16 * maxDiag;
        for (var k = 0; k < minMN; k++) {
          if (!(aCopy[k * n + k].abs() >= tol)) return false;
        }
        return true;
      }
      return false;
    }

    if (_hasDgels) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDgels : _fortranDgels;
        if (fn == null) return null;
        final maxMN = m > n ? m : n;
        final fA = arena<ffi.Double>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }

        final fB = arena<ffi.Double>(maxMN * nrhs);
        for (var i = 0; i < maxMN; i++) {
          for (var j = 0; j < nrhs; j++) {
            fB[j * maxMN + i] = i < m ? b[bOffset + i * ldb + j] : 0.0;
          }
        }

        final trans = arena<ffi.Uint8>()..value = _asciiNoTrans;
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final nrhsPtr = arena<ffi.Int32>()..value = nrhs;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final ldbPtr = arena<ffi.Int32>()..value = maxMN;
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(
          trans,
          mPtr,
          nPtr,
          nrhsPtr,
          fA,
          ldaPtr,
          fB,
          ldbPtr,
          workQuery,
          lworkQuery,
          info,
        );
        if (info.value != 0) return false;

        final optLwork = workQuery[0].toInt();
        final lworkVal = optLwork > 0 ? optLwork : 1;
        final work = arena<ffi.Double>(lworkVal);
        final lwork = arena<ffi.Int32>()..value = lworkVal;

        fn(
          trans,
          mPtr,
          nPtr,
          nrhsPtr,
          fA,
          ldaPtr,
          fB,
          ldbPtr,
          work,
          lwork,
          info,
        );
        if (info.value == 0) {
          final minMN = m < n ? m : n;
          final maxMN = m > n ? m : n;
          var maxDiag = 0.0;
          for (var k = 0; k < minMN; k++) {
            final d = fA[k * m + k].abs();
            if (d > maxDiag) maxDiag = d;
          }
          if (!(maxDiag > 0.0)) return false;
          final tol = 10.0 * maxMN * 2.220446049250313e-16 * maxDiag;
          for (var k = 0; k < minMN; k++) {
            if (!(fA[k * m + k].abs() >= tol)) return false;
          }
          for (var i = 0; i < maxMN; i++) {
            for (var j = 0; j < nrhs; j++) {
              b[bOffset + i * ldb + j] = fB[j * maxMN + i];
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? dsyev({
    required String jobz,
    required int uplo,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List w,
    required int wOffset,
  }) {
    if (!hasDsyev) return null;
    if (n < 0 || lda < n) return false;
    if (n == 0) return true;
    final normJobz = jobz.toUpperCase();
    if (normJobz != 'V' && normJobz != 'N') return false;
    if (uplo != cblasUpper && uplo != cblasLower) return false;
    final aRequired = aOffset + (n - 1) * lda + n;
    final wRequired = wOffset + n;
    if (a.length < aRequired || w.length < wRequired) return false;

    for (var i = 0; i < n; i++) {
      if (uplo == cblasUpper) {
        for (var j = i; j < n; j++) {
          final v = a[aOffset + i * lda + j];
          if (v.isNaN || v.isInfinite) return false;
        }
      } else {
        for (var j = 0; j <= i; j++) {
          final v = a[aOffset + i * lda + j];
          if (v.isNaN || v.isInfinite) return false;
        }
      }
    }

    if (_hasLapackeDsyevd) {
      final ok = using((arena) {
        final aSpan = (n - 1) * lda + n;
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final wPtr = arena<ffi.Double>(n);
        final fn = useDynamicLookup ? _dynLapackeDsyevd : _lapackeDsyevd;
        if (fn == null) return null;
        final info = fn(
          cblasRowMajor,
          normJobz.codeUnitAt(0),
          uplo == cblasUpper ? _asciiUpper : _asciiLower,
          n,
          aPtr,
          lda,
          wPtr,
        );
        if (info == 0) {
          for (var i = 0; i < n; i++) {
            final wi = wPtr[i];
            if (wi.isNaN || wi.isInfinite) return false;
          }
          copyFloat64FromArena(wPtr, w, wOffset, n);
          if (normJobz == 'V') {
            copyFloat64FromArena(aPtr, a, aOffset, aSpan);
          }
          return true;
        }
        return false;
      });
      if (ok == true) return true;
    }

    if (_hasDsyevd && !_hasLapackeDsyevd) {
      final ok = using((arena) {
        final fn = useDynamicLookup ? _dynFortranDsyevd : _fortranDsyevd;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(n * n);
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
            fA[j * n + i] = a[aOffset + r * lda + c];
          }
        }
        final jobzPtr = arena<ffi.Uint8>()..value = normJobz.codeUnitAt(0);
        final uploPtr = arena<ffi.Uint8>()
          ..value = uplo == cblasUpper ? _asciiUpper : _asciiLower;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final info = arena<ffi.Int32>();
        final fW = arena<ffi.Double>(n);

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        final liworkQuery = arena<ffi.Int32>()..value = -1;
        final iworkQuery = arena<ffi.Int32>(1);
        fn(
          jobzPtr,
          uploPtr,
          nPtr,
          fA,
          ldaPtr,
          fW,
          workQuery,
          lworkQuery,
          iworkQuery,
          liworkQuery,
          info,
        );
        if (info.value != 0) return false;

        final optLwork = math.max(1, workQuery[0].toInt());
        final optLiwork = math.max(1, iworkQuery[0]);
        final work = arena<ffi.Double>(optLwork);
        final lwork = arena<ffi.Int32>()..value = optLwork;
        final iwork = arena<ffi.Int32>(optLiwork);
        final liwork = arena<ffi.Int32>()..value = optLiwork;

        fn(
          jobzPtr,
          uploPtr,
          nPtr,
          fA,
          ldaPtr,
          fW,
          work,
          lwork,
          iwork,
          liwork,
          info,
        );
        if (info.value == 0) {
          for (var i = 0; i < n; i++) {
            final wi = fW[i];
            if (wi.isNaN || wi.isInfinite) return false;
          }
          copyFloat64FromArena(fW, w, wOffset, n);
          if (normJobz == 'V') {
            for (var i = 0; i < n; i++) {
              for (var j = 0; j < n; j++) {
                a[aOffset + i * lda + j] = fA[j * n + i];
              }
            }
          }
          return true;
        }
        return false;
      });
      if (ok == true) return true;
    }

    if (_hasLapackeDsyev) {
      if (useDynamicLookup) {
        final fn = _dynLapackeDsyev;
        if (fn == null) return null;
        final aSpan = (n - 1) * lda + n;
        return using((arena) {
          final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
          final wPtr = arena<ffi.Double>(n);
          final info = fn(
            cblasRowMajor,
            normJobz.codeUnitAt(0),
            uplo == cblasUpper ? _asciiUpper : _asciiLower,
            n,
            aPtr,
            lda,
            wPtr,
          );
          if (info == 0) {
            for (var i = 0; i < n; i++) {
              final wi = wPtr[i];
              if (wi.isNaN || wi.isInfinite) return false;
            }
            copyFloat64FromArena(wPtr, w, wOffset, n);
            if (normJobz == 'V') {
              copyFloat64FromArena(aPtr, a, aOffset, aSpan);
            }
            return true;
          }
          return false;
        });
      }
      final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
      final wView = wOffset == 0 ? w : Float64List.sublistView(w, wOffset);
      final info = _lapackeDsyev(
        cblasRowMajor,
        normJobz.codeUnitAt(0),
        uplo == cblasUpper ? _asciiUpper : _asciiLower,
        n,
        aView.address,
        lda,
        wView.address,
      );
      if (info == 0) {
        for (var i = 0; i < n; i++) {
          final wi = w[wOffset + i];
          if (wi.isNaN || wi.isInfinite) return false;
        }
        return true;
      }
      return false;
    }

    if (_hasDsyev) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDsyev : _fortranDsyev;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(n * n);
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
            fA[j * n + i] = a[aOffset + r * lda + c];
          }
        }
        final jobzPtr = arena<ffi.Uint8>()..value = normJobz.codeUnitAt(0);
        final uploPtr = arena<ffi.Uint8>()
          ..value = uplo == cblasUpper ? _asciiUpper : _asciiLower;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final info = arena<ffi.Int32>();
        final fW = arena<ffi.Double>(n);

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(jobzPtr, uploPtr, nPtr, fA, ldaPtr, fW, workQuery, lworkQuery, info);
        if (info.value != 0) return false;

        final optLwork = workQuery[0].toInt();
        final lworkVal = optLwork > 0
            ? optLwork
            : (3 * n - 1 > 0 ? 3 * n - 1 : 1);
        final work = arena<ffi.Double>(lworkVal);
        final lwork = arena<ffi.Int32>()..value = lworkVal;

        fn(jobzPtr, uploPtr, nPtr, fA, ldaPtr, fW, work, lwork, info);
        if (info.value == 0) {
          for (var i = 0; i < n; i++) {
            final wi = fW[i];
            if (wi.isNaN || wi.isInfinite) return false;
          }
          copyFloat64FromArena(fW, w, wOffset, n);
          if (normJobz == 'V') {
            for (var i = 0; i < n; i++) {
              for (var j = 0; j < n; j++) {
                a[aOffset + i * lda + j] = fA[j * n + i];
              }
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? ssyev({
    required String jobz,
    required int uplo,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List w,
    required int wOffset,
  }) {
    if (!hasSsyev) return null;
    if (n < 0 || lda < n) return false;
    if (n == 0) return true;
    final normJobz = jobz.toUpperCase();
    if (normJobz != 'V' && normJobz != 'N') return false;
    if (uplo != cblasUpper && uplo != cblasLower) return false;
    final aRequired = aOffset + (n - 1) * lda + n;
    final wRequired = wOffset + n;
    if (a.length < aRequired || w.length < wRequired) return false;

    for (var i = 0; i < n; i++) {
      if (uplo == cblasUpper) {
        for (var j = i; j < n; j++) {
          final v = a[aOffset + i * lda + j];
          if (v.isNaN || v.isInfinite) return false;
        }
      } else {
        for (var j = 0; j <= i; j++) {
          final v = a[aOffset + i * lda + j];
          if (v.isNaN || v.isInfinite) return false;
        }
      }
    }

    if (_hasLapackeSsyev) {
      if (useDynamicLookup) {
        final fn = _dynLapackeSsyev;
        if (fn == null) return null;
        final aSpan = (n - 1) * lda + n;
        return using((arena) {
          final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
          final wPtr = arena<ffi.Float>(n);
          final info = fn(
            cblasRowMajor,
            normJobz.codeUnitAt(0),
            uplo == cblasUpper ? _asciiUpper : _asciiLower,
            n,
            aPtr,
            lda,
            wPtr,
          );
          if (info == 0) {
            for (var i = 0; i < n; i++) {
              final wi = wPtr[i];
              if (wi.isNaN || wi.isInfinite) return false;
            }
            copyFloat32FromArena(wPtr, w, wOffset, n);
            if (normJobz == 'V') {
              copyFloat32FromArena(aPtr, a, aOffset, aSpan);
            }
            return true;
          }
          return false;
        });
      }
      final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
      final wView = wOffset == 0 ? w : Float32List.sublistView(w, wOffset);
      final info = _lapackeSsyev(
        cblasRowMajor,
        normJobz.codeUnitAt(0),
        uplo == cblasUpper ? _asciiUpper : _asciiLower,
        n,
        aView.address,
        lda,
        wView.address,
      );
      if (info == 0) {
        for (var i = 0; i < n; i++) {
          final wi = w[wOffset + i];
          if (wi.isNaN || wi.isInfinite) return false;
        }
        return true;
      }
      return false;
    }

    if (_hasSsyev) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranSsyev : _fortranSsyev;
        if (fn == null) return null;
        final fA = arena<ffi.Float>(n * n);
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
            fA[j * n + i] = a[aOffset + r * lda + c];
          }
        }
        final jobzPtr = arena<ffi.Uint8>()..value = normJobz.codeUnitAt(0);
        final uploPtr = arena<ffi.Uint8>()
          ..value = uplo == cblasUpper ? _asciiUpper : _asciiLower;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final info = arena<ffi.Int32>();
        final fW = arena<ffi.Float>(n);

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Float>(1);
        fn(jobzPtr, uploPtr, nPtr, fA, ldaPtr, fW, workQuery, lworkQuery, info);
        if (info.value != 0) return false;

        final optLwork = workQuery[0].toInt();
        final lworkVal = optLwork > 0
            ? optLwork
            : (3 * n - 1 > 0 ? 3 * n - 1 : 1);
        final work = arena<ffi.Float>(lworkVal);
        final lwork = arena<ffi.Int32>()..value = lworkVal;

        fn(jobzPtr, uploPtr, nPtr, fA, ldaPtr, fW, work, lwork, info);
        if (info.value == 0) {
          for (var i = 0; i < n; i++) {
            final wi = fW[i];
            if (wi.isNaN || wi.isInfinite) return false;
          }
          copyFloat32FromArena(fW, w, wOffset, n);
          if (normJobz == 'V') {
            for (var i = 0; i < n; i++) {
              for (var j = 0; j < n; j++) {
                a[aOffset + i * lda + j] = fA[j * n + i];
              }
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? dgesvd({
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
    if (!hasDgesvd) return null;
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

    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        final v = a[aOffset + i * lda + j];
        if (v.isNaN || v.isInfinite) return false;
      }
    }

    if (normJobu == normJobvt) {
      if (_hasLapackeDgesdd) {
        final ok = using((arena) {
          final aCopy = arena<ffi.Double>(m * n);
          for (var i = 0; i < m; i++) {
            for (var j = 0; j < n; j++) {
              aCopy[i * n + j] = a[aOffset + i * lda + j];
            }
          }
          if (useDynamicLookup) {
            final fn = _dynLapackeDgesdd;
            if (fn == null) return null;
            final sPtr = arena<ffi.Double>(minMN);
            final uPtr = arena<ffi.Double>(computeU ? m * uCols : 1);
            final vtPtr = arena<ffi.Double>(computeVt ? vtRows * n : 1);
            final info = fn(
              cblasRowMajor,
              normJobu.codeUnitAt(0),
              m,
              n,
              aCopy,
              n,
              sPtr,
              uPtr,
              computeU ? uCols : 1,
              vtPtr,
              computeVt ? n : 1,
            );
            if (info == 0) {
              for (var i = 0; i < minMN; i++) {
                final si = sPtr[i];
                if (si.isNaN || si.isInfinite) return false;
              }
              copyFloat64FromArena(sPtr, s, sOffset, minMN);
              if (computeU) {
                _copyFloat64MatrixFromArena(
                  uPtr,
                  u!,
                  uOffset,
                  m,
                  uCols,
                  effLdu,
                );
              }
              if (computeVt) {
                _copyFloat64MatrixFromArena(
                  vtPtr,
                  vt!,
                  vtOffset,
                  vtRows,
                  n,
                  effLdvt,
                );
              }
              return true;
            }
            return false;
          }

          final sView = sOffset == 0 ? s : Float64List.sublistView(s, sOffset);
          final dummy = Float64List(1);
          final uView = computeU
              ? (uOffset == 0 ? u! : Float64List.sublistView(u!, uOffset))
              : dummy;
          final vtView = computeVt
              ? (vtOffset == 0 ? vt! : Float64List.sublistView(vt!, vtOffset))
              : dummy;

          final info = _lapackeDgesdd(
            cblasRowMajor,
            normJobu.codeUnitAt(0),
            m,
            n,
            aCopy,
            n,
            sView.address,
            uView.address,
            computeU ? effLdu : 1,
            vtView.address,
            computeVt ? effLdvt : 1,
          );
          if (info == 0) {
            for (var i = 0; i < minMN; i++) {
              final si = s[sOffset + i];
              if (si.isNaN || si.isInfinite) return false;
            }
            return true;
          }
          return false;
        });
        if (ok == true) return true;
      }

      if (_hasDgesdd && !_hasLapackeDgesdd) {
        final ok = using((arena) {
          final fn = useDynamicLookup ? _dynFortranDgesdd : _fortranDgesdd;
          if (fn == null) return null;
          final fA = arena<ffi.Double>(m * n);
          for (var i = 0; i < m; i++) {
            for (var j = 0; j < n; j++) {
              fA[j * m + i] = a[aOffset + i * lda + j];
            }
          }
          final jobzPtr = arena<ffi.Uint8>()..value = normJobu.codeUnitAt(0);
          final mPtr = arena<ffi.Int32>()..value = m;
          final nPtr = arena<ffi.Int32>()..value = n;
          final ldaPtr = arena<ffi.Int32>()..value = m;
          final fS = arena<ffi.Double>(minMN);
          final fU = computeU
              ? arena<ffi.Double>(m * uCols)
              : arena<ffi.Double>(1);
          final lduPtr = arena<ffi.Int32>()..value = computeU ? m : 1;
          final fVt = computeVt
              ? arena<ffi.Double>(vtRows * n)
              : arena<ffi.Double>(1);
          final ldvtPtr = arena<ffi.Int32>()..value = computeVt ? vtRows : 1;
          final iwork = arena<ffi.Int32>(math.max(1, 8 * minMN));
          final info = arena<ffi.Int32>();

          final lworkQuery = arena<ffi.Int32>()..value = -1;
          final workQuery = arena<ffi.Double>(1);
          fn(
            jobzPtr,
            mPtr,
            nPtr,
            fA,
            ldaPtr,
            fS,
            fU,
            lduPtr,
            fVt,
            ldvtPtr,
            workQuery,
            lworkQuery,
            iwork,
            info,
          );
          if (info.value != 0) return false;
          final optLwork = math.max(1, workQuery[0].toInt());
          final work = arena<ffi.Double>(optLwork);
          final lworkPtr = arena<ffi.Int32>()..value = optLwork;

          fn(
            jobzPtr,
            mPtr,
            nPtr,
            fA,
            ldaPtr,
            fS,
            fU,
            lduPtr,
            fVt,
            ldvtPtr,
            work,
            lworkPtr,
            iwork,
            info,
          );

          if (info.value == 0) {
            for (var i = 0; i < minMN; i++) {
              final si = fS[i];
              if (si.isNaN || si.isInfinite) return false;
            }
            copyFloat64FromArena(fS, s, sOffset, minMN);
            if (computeU) {
              for (var i = 0; i < m; i++) {
                for (var j = 0; j < uCols; j++) {
                  u![uOffset + i * effLdu + j] = fU[j * m + i];
                }
              }
            }
            if (computeVt) {
              for (var i = 0; i < vtRows; i++) {
                for (var j = 0; j < n; j++) {
                  vt![vtOffset + i * effLdvt + j] = fVt[j * vtRows + i];
                }
              }
            }
            return true;
          }
          return false;
        });
        if (ok == true) return true;
      }
    }

    if (_hasLapackeDgesvd) {
      return using((arena) {
        final aCopy = arena<ffi.Double>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            aCopy[i * n + j] = a[aOffset + i * lda + j];
          }
        }
        final superb = arena<ffi.Double>(math.max(1, minMN));

        if (useDynamicLookup) {
          final fn = _dynLapackeDgesvd;
          if (fn == null) return null;
          final sPtr = arena<ffi.Double>(minMN);
          final uPtr = arena<ffi.Double>(computeU ? m * uCols : 1);
          final vtPtr = arena<ffi.Double>(computeVt ? vtRows * n : 1);
          final info = fn(
            cblasRowMajor,
            normJobu.codeUnitAt(0),
            normJobvt.codeUnitAt(0),
            m,
            n,
            aCopy,
            n,
            sPtr,
            uPtr,
            computeU ? uCols : 1,
            vtPtr,
            computeVt ? n : 1,
            superb,
          );
          if (info == 0) {
            for (var i = 0; i < minMN; i++) {
              final si = sPtr[i];
              if (si.isNaN || si.isInfinite) return false;
            }
            copyFloat64FromArena(sPtr, s, sOffset, minMN);
            if (computeU) {
              _copyFloat64MatrixFromArena(uPtr, u!, uOffset, m, uCols, effLdu);
            }
            if (computeVt) {
              _copyFloat64MatrixFromArena(
                vtPtr,
                vt!,
                vtOffset,
                vtRows,
                n,
                effLdvt,
              );
            }
            return true;
          }
          return false;
        }

        final sView = sOffset == 0 ? s : Float64List.sublistView(s, sOffset);
        final dummy = Float64List(1);
        final uView = computeU
            ? (uOffset == 0 ? u! : Float64List.sublistView(u!, uOffset))
            : dummy;
        final vtView = computeVt
            ? (vtOffset == 0 ? vt! : Float64List.sublistView(vt!, vtOffset))
            : dummy;

        final info = _lapackeDgesvd(
          cblasRowMajor,
          normJobu.codeUnitAt(0),
          normJobvt.codeUnitAt(0),
          m,
          n,
          aCopy,
          n,
          sView.address,
          uView.address,
          computeU ? effLdu : 1,
          vtView.address,
          computeVt ? effLdvt : 1,
          superb,
        );

        if (info == 0) {
          for (var i = 0; i < minMN; i++) {
            final si = s[sOffset + i];
            if (si.isNaN || si.isInfinite) return false;
          }
          return true;
        }
        return false;
      });
    }

    if (_hasDgesvd) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDgesvd : _fortranDgesvd;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }
        final jobuPtr = arena<ffi.Uint8>()..value = normJobu.codeUnitAt(0);
        final jobvtPtr = arena<ffi.Uint8>()..value = normJobvt.codeUnitAt(0);
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final fS = arena<ffi.Double>(minMN);
        final fU = computeU
            ? arena<ffi.Double>(m * uCols)
            : arena<ffi.Double>(1);
        final lduPtr = arena<ffi.Int32>()..value = computeU ? m : 1;
        final fVt = computeVt
            ? arena<ffi.Double>(vtRows * n)
            : arena<ffi.Double>(1);
        final ldvtPtr = arena<ffi.Int32>()..value = computeVt ? vtRows : 1;
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(
          jobuPtr,
          jobvtPtr,
          mPtr,
          nPtr,
          fA,
          ldaPtr,
          fS,
          fU,
          lduPtr,
          fVt,
          ldvtPtr,
          workQuery,
          lworkQuery,
          info,
        );
        final optLwork = math.max(1, workQuery[0].toInt());
        final work = arena<ffi.Double>(optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;

        fn(
          jobuPtr,
          jobvtPtr,
          mPtr,
          nPtr,
          fA,
          ldaPtr,
          fS,
          fU,
          lduPtr,
          fVt,
          ldvtPtr,
          work,
          lworkPtr,
          info,
        );

        if (info.value == 0) {
          for (var i = 0; i < minMN; i++) {
            final si = fS[i];
            if (si.isNaN || si.isInfinite) return false;
          }
          copyFloat64FromArena(fS, s, sOffset, minMN);
          if (computeU) {
            for (var i = 0; i < m; i++) {
              for (var j = 0; j < uCols; j++) {
                u![uOffset + i * effLdu + j] = fU[j * m + i];
              }
            }
          }
          if (computeVt) {
            for (var i = 0; i < vtRows; i++) {
              for (var j = 0; j < n; j++) {
                vt![vtOffset + i * effLdvt + j] = fVt[j * vtRows + i];
              }
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? dgetrf({
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) {
    if (!hasDgetrf) return null;
    if (m < 0 || n < 0 || lda < n) return false;
    if (m == 0 || n == 0) return true;
    final minMN = math.min(m, n);
    if (a.length < aOffset + (m - 1) * lda + n ||
        ipiv.length < ipivOffset + minMN) {
      return false;
    }
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }

    if (_hasLapackeDgetrf) {
      return using((arena) {
        final ipivPtr = arena<ffi.Int32>(minMN);
        final int info;
        if (useDynamicLookup) {
          final fn = _dynLapackeDgetrf;
          if (fn == null) return null;
          final aSpan = (m - 1) * lda + n;
          final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
          info = fn(cblasRowMajor, m, n, aPtr, lda, ipivPtr);
          if (info < 0) return false;
          copyFloat64FromArena(aPtr, a, aOffset, aSpan);
        } else {
          final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
          info = _lapackeDgetrf(
            cblasRowMajor,
            m,
            n,
            aView.address,
            lda,
            ipivPtr,
          );
          if (info < 0) return false;
        }
        for (var k = 0; k < minMN; k++) {
          ipiv[ipivOffset + k] = ipivPtr[k] - 1;
        }
        if (info != 0) return false;
        for (var k = 0; k < minMN; k++) {
          final d = a[aOffset + k * lda + k];
          if (!d.isFinite || d == 0.0) return false;
        }
        return true;
      });
    }

    if (_hasDgetrf) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDgetrf : _fortranDgetrf;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final ipivPtr = arena<ffi.Int32>(minMN);
        final info = arena<ffi.Int32>();
        fn(mPtr, nPtr, fA, ldaPtr, ipivPtr, info);
        if (info.value < 0) return false;
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            a[aOffset + i * lda + j] = fA[j * m + i];
          }
        }
        for (var k = 0; k < minMN; k++) {
          ipiv[ipivOffset + k] = ipivPtr[k] - 1;
        }
        if (info.value != 0) return false;
        for (var k = 0; k < minMN; k++) {
          final d = a[aOffset + k * lda + k];
          if (!d.isFinite || d == 0.0) return false;
        }
        return true;
      });
    }

    return false;
  }

  static bool? dgetri({
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) {
    if (!hasDgetri) return null;
    if (n < 0 || lda < n) return false;
    if (n == 0) return true;
    if (a.length < aOffset + (n - 1) * lda + n ||
        ipiv.length < ipivOffset + n) {
      return false;
    }
    for (var i = 0; i < n; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
      if (a[rowOff + i] == 0.0) return false;
    }

    if (_hasLapackeDgetri) {
      return using((arena) {
        final ipivPtr = arena<ffi.Int32>(n);
        for (var k = 0; k < n; k++) {
          ipivPtr[k] = ipiv[ipivOffset + k] + 1;
        }
        final aSpan = (n - 1) * lda + n;
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final fn = useDynamicLookup ? _dynLapackeDgetri : _lapackeDgetri;
        if (fn == null) return null;
        final info = fn(cblasRowMajor, n, aPtr, lda, ipivPtr);
        if (info != 0) return false;
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            if (!aPtr[i * lda + j].isFinite) return false;
          }
        }
        copyFloat64FromArena(aPtr, a, aOffset, aSpan);
        return true;
      });
    }

    if (_hasDgetri) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDgetri : _fortranDgetri;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * n + i] = a[aOffset + i * lda + j];
          }
        }
        final ipivPtr = arena<ffi.Int32>(n);
        for (var k = 0; k < n; k++) {
          ipivPtr[k] = ipiv[ipivOffset + k] + 1;
        }
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final info = arena<ffi.Int32>();
        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(nPtr, fA, ldaPtr, ipivPtr, workQuery, lworkQuery, info);
        if (info.value != 0) return false;

        final optLwork = math.max(n, workQuery[0].toInt());
        final work = arena<ffi.Double>(optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;
        fn(nPtr, fA, ldaPtr, ipivPtr, work, lworkPtr, info);
        if (info.value != 0) return false;
        for (var i = 0; i < n * n; i++) {
          if (!fA[i].isFinite) return false;
        }
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            a[aOffset + i * lda + j] = fA[j * n + i];
          }
        }
        return true;
      });
    }

    return false;
  }

  static bool? dgeqrf({
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List tau,
    required int tauOffset,
  }) {
    if (!hasDgeqrf) return null;
    if (m < 0 || n < 0 || lda < n) return false;
    if (m == 0 || n == 0) return true;
    final minMN = math.min(m, n);
    if (a.length < aOffset + (m - 1) * lda + n ||
        tau.length < tauOffset + minMN) {
      return false;
    }
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }

    if (_hasLapackeDgeqrf) {
      return using((arena) {
        final aSpan = (m - 1) * lda + n;
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final tauPtr = arena<ffi.Double>(minMN);
        final fn = useDynamicLookup ? _dynLapackeDgeqrf : _lapackeDgeqrf;
        if (fn == null) return null;
        final info = fn(cblasRowMajor, m, n, aPtr, lda, tauPtr);
        if (info != 0) return false;
        copyFloat64FromArena(aPtr, a, aOffset, aSpan);
        copyFloat64FromArena(tauPtr, tau, tauOffset, minMN);
        return true;
      });
    }

    if (_hasDgeqrf) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDgeqrf : _fortranDgeqrf;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final tauPtr = arena<ffi.Double>(minMN);
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(mPtr, nPtr, fA, ldaPtr, tauPtr, workQuery, lworkQuery, info);
        if (info.value != 0) return false;

        final optLwork = math.max(1, workQuery[0].toInt());
        final work = arena<ffi.Double>(optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;
        fn(mPtr, nPtr, fA, ldaPtr, tauPtr, work, lworkPtr, info);
        if (info.value != 0) return false;
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            a[aOffset + i * lda + j] = fA[j * m + i];
          }
        }
        copyFloat64FromArena(tauPtr, tau, tauOffset, minMN);
        return true;
      });
    }

    return false;
  }

  static bool? dorgqr({
    required int m,
    required int n,
    required int k,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List tau,
    required int tauOffset,
  }) {
    if (!hasDorgqr) return null;
    if (m < 0 || n < 0 || n > m || k < 0 || k > n || lda < n) return false;
    if (m == 0 || n == 0) return true;
    if (a.length < aOffset + (m - 1) * lda + n || tau.length < tauOffset + k) {
      return false;
    }
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }
    for (var j = 0; j < k; j++) {
      if (!tau[tauOffset + j].isFinite) return false;
    }

    if (_hasLapackeDorgqr) {
      return using((arena) {
        final aSpan = (m - 1) * lda + n;
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final tauPtr = copyFloat64ToArena(arena, tau, tauOffset, k);
        final fn = useDynamicLookup ? _dynLapackeDorgqr : _lapackeDorgqr;
        if (fn == null) return null;
        final info = fn(cblasRowMajor, m, n, k, aPtr, lda, tauPtr);
        if (info != 0) return false;
        copyFloat64FromArena(aPtr, a, aOffset, aSpan);
        return true;
      });
    }

    if (_hasDorgqr) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDorgqr : _fortranDorgqr;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final kPtr = arena<ffi.Int32>()..value = k;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final tauPtr = copyFloat64ToArena(arena, tau, tauOffset, k);
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(mPtr, nPtr, kPtr, fA, ldaPtr, tauPtr, workQuery, lworkQuery, info);
        if (info.value != 0) return false;

        final optLwork = math.max(1, workQuery[0].toInt());
        final work = arena<ffi.Double>(optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;
        fn(mPtr, nPtr, kPtr, fA, ldaPtr, tauPtr, work, lworkPtr, info);
        if (info.value != 0) return false;
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            a[aOffset + i * lda + j] = fA[j * m + i];
          }
        }
        return true;
      });
    }

    return false;
  }

  static bool? dgeev({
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
    if (!hasDgeev) return null;
    if (n < 0 || lda < n) return false;
    final normJobvl = jobvl.toUpperCase();
    final normJobvr = jobvr.toUpperCase();
    if (normJobvl != 'V' && normJobvl != 'N') return false;
    if (normJobvr != 'V' && normJobvr != 'N') return false;
    final wantVl = normJobvl == 'V';
    final wantVr = normJobvr == 'V';
    final effLdvl = ldvl ?? n;
    final effLdvr = ldvr ?? n;
    if (wantVl && (vl == null || effLdvl < n)) return false;
    if (wantVr && (vr == null || effLdvr < n)) return false;
    if (n == 0) return true;

    if (a.length < aOffset + (n - 1) * lda + n ||
        wr.length < wrOffset + n ||
        wi.length < wiOffset + n) {
      return false;
    }
    if (wantVl && vl!.length < vlOffset + (n - 1) * effLdvl + n) return false;
    if (wantVr && vr!.length < vrOffset + (n - 1) * effLdvr + n) return false;

    for (var i = 0; i < n; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }

    if (_hasLapackeDgeev) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynLapackeDgeev : _lapackeDgeev;
        if (fn == null) return null;
        final aCopy = arena<ffi.Double>(n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            aCopy[i * n + j] = a[aOffset + i * lda + j];
          }
        }
        final wrPtr = arena<ffi.Double>(n);
        final wiPtr = arena<ffi.Double>(n);
        final vlSpan = wantVl ? (n - 1) * effLdvl + n : 1;
        final vrSpan = wantVr ? (n - 1) * effLdvr + n : 1;
        final vlPtr = arena<ffi.Double>(vlSpan);
        final vrPtr = arena<ffi.Double>(vrSpan);
        final info = fn(
          cblasRowMajor,
          normJobvl.codeUnitAt(0),
          normJobvr.codeUnitAt(0),
          n,
          aCopy,
          n,
          wrPtr,
          wiPtr,
          vlPtr,
          wantVl ? effLdvl : 1,
          vrPtr,
          wantVr ? effLdvr : 1,
        );
        if (info != 0) return false;
        for (var i = 0; i < n; i++) {
          if (!wrPtr[i].isFinite || !wiPtr[i].isFinite) return false;
        }
        copyFloat64FromArena(wrPtr, wr, wrOffset, n);
        copyFloat64FromArena(wiPtr, wi, wiOffset, n);
        if (wantVl) copyFloat64FromArena(vlPtr, vl!, vlOffset, vlSpan);
        if (wantVr) copyFloat64FromArena(vrPtr, vr!, vrOffset, vrSpan);
        return true;
      });
    }

    if (_hasDgeev) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranDgeev : _fortranDgeev;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * n + i] = a[aOffset + i * lda + j];
          }
        }
        final jobvlPtr = arena<ffi.Uint8>()..value = normJobvl.codeUnitAt(0);
        final jobvrPtr = arena<ffi.Uint8>()..value = normJobvr.codeUnitAt(0);
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final wrPtr = arena<ffi.Double>(n);
        final wiPtr = arena<ffi.Double>(n);
        final fVl = wantVl ? arena<ffi.Double>(n * n) : arena<ffi.Double>(1);
        final ldvlPtr = arena<ffi.Int32>()..value = wantVl ? n : 1;
        final fVr = wantVr ? arena<ffi.Double>(n * n) : arena<ffi.Double>(1);
        final ldvrPtr = arena<ffi.Int32>()..value = wantVr ? n : 1;
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(1);
        fn(
          jobvlPtr,
          jobvrPtr,
          nPtr,
          fA,
          ldaPtr,
          wrPtr,
          wiPtr,
          fVl,
          ldvlPtr,
          fVr,
          ldvrPtr,
          workQuery,
          lworkQuery,
          info,
        );
        if (info.value != 0) return false;

        final optLwork = math.max(1, workQuery[0].toInt());
        final work = arena<ffi.Double>(optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;
        fn(
          jobvlPtr,
          jobvrPtr,
          nPtr,
          fA,
          ldaPtr,
          wrPtr,
          wiPtr,
          fVl,
          ldvlPtr,
          fVr,
          ldvrPtr,
          work,
          lworkPtr,
          info,
        );
        if (info.value != 0) return false;
        for (var i = 0; i < n; i++) {
          if (!wrPtr[i].isFinite || !wiPtr[i].isFinite) return false;
        }
        copyFloat64FromArena(wrPtr, wr, wrOffset, n);
        copyFloat64FromArena(wiPtr, wi, wiOffset, n);
        if (wantVl) {
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < n; j++) {
              vl![vlOffset + i * effLdvl + j] = fVl[j * n + i];
            }
          }
        }
        if (wantVr) {
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < n; j++) {
              vr![vrOffset + i * effLdvr + j] = fVr[j * n + i];
            }
          }
        }
        return true;
      });
    }

    return false;
  }

  static bool? spotrf({
    required int uplo,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
  }) {
    if (!hasSpotrf) return null;
    if (n < 0 || lda < n) return false;
    if (uplo != cblasUpper && uplo != cblasLower) return false;
    if (n == 0) return true;
    final isUpper = uplo == cblasUpper;
    for (var i = 0; i < n; i++) {
      final start = isUpper ? i : 0;
      final end = isUpper ? n : i + 1;
      for (var j = start; j < end; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    final aRequired = aOffset + (n - 1) * lda + n;
    if (a.length < aRequired) return false;

    if (_hasLapackeSpotrf) {
      if (useDynamicLookup) {
        final fn = _dynLapackeSpotrf;
        if (fn == null) return null;
        final aSpan = (n - 1) * lda + n;
        return using((arena) {
          final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
          final info = fn(
            cblasRowMajor,
            isUpper ? _asciiUpper : _asciiLower,
            n,
            aPtr,
            lda,
          );
          if (info != 0) return false;
          for (var i = 0; i < n; i++) {
            final d = aPtr[i * lda + i];
            if (!d.isFinite || !(d > 0.0)) return false;
          }
          copyFloat32FromArena(aPtr, a, aOffset, aSpan);
          return true;
        });
      }
      final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
      final info = _lapackeSpotrf(
        cblasRowMajor,
        isUpper ? _asciiUpper : _asciiLower,
        n,
        aView.address,
        lda,
      );
      if (info != 0) return false;
      for (var i = 0; i < n; i++) {
        final d = aView[i * lda + i];
        if (!d.isFinite || !(d > 0.0)) return false;
      }
      return true;
    }

    if (_hasSpotrf) {
      return using((arena) {
        final fortranUplo = isUpper ? 76 : 85;
        final uploPtr = arena<ffi.Uint8>()..value = fortranUplo;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = lda;
        final info = arena<ffi.Int32>();

        if (useDynamicLookup) {
          final fn = _dynFortranSpotrf;
          if (fn == null) return null;
          final aSpan = (n - 1) * lda + n;
          final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
          fn(uploPtr, nPtr, aPtr, ldaPtr, info);
          if (info.value != 0) return false;
          for (var i = 0; i < n; i++) {
            final d = aPtr[i * lda + i];
            if (!d.isFinite || !(d > 0.0)) return false;
          }
          copyFloat32FromArena(aPtr, a, aOffset, aSpan);
          return true;
        }

        final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
        _fortranSpotrf(uploPtr, nPtr, aView.address, ldaPtr, info);
        if (info.value != 0) return false;
        for (var i = 0; i < n; i++) {
          final d = aView[i * lda + i];
          if (!d.isFinite || !(d > 0.0)) return false;
        }
        return true;
      });
    }

    return false;
  }

  static bool? sgetrf({
    required int m,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) {
    if (!hasSgetrf) return null;
    if (m < 0 || n < 0 || lda < n) return false;
    if (m == 0 || n == 0) return true;
    final minMN = math.min(m, n);
    if (a.length < aOffset + (m - 1) * lda + n ||
        ipiv.length < ipivOffset + minMN) {
      return false;
    }
    for (var i = 0; i < m; i++) {
      final rowOff = aOffset + i * lda;
      for (var j = 0; j < n; j++) {
        if (!a[rowOff + j].isFinite) return false;
      }
    }

    if (_hasLapackeSgetrf) {
      return using((arena) {
        final ipivPtr = arena<ffi.Int32>(minMN);
        final int info;
        if (useDynamicLookup) {
          final fn = _dynLapackeSgetrf;
          if (fn == null) return null;
          final aSpan = (m - 1) * lda + n;
          final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
          info = fn(cblasRowMajor, m, n, aPtr, lda, ipivPtr);
          if (info < 0) return false;
          copyFloat32FromArena(aPtr, a, aOffset, aSpan);
        } else {
          final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
          info = _lapackeSgetrf(
            cblasRowMajor,
            m,
            n,
            aView.address,
            lda,
            ipivPtr,
          );
          if (info < 0) return false;
        }
        for (var k = 0; k < minMN; k++) {
          ipiv[ipivOffset + k] = ipivPtr[k] - 1;
        }
        if (info != 0) return false;
        for (var k = 0; k < minMN; k++) {
          final d = a[aOffset + k * lda + k];
          if (!d.isFinite || d == 0.0) return false;
        }
        return true;
      });
    }

    if (_hasSgetrf) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranSgetrf : _fortranSgetrf;
        if (fn == null) return null;
        final fA = arena<ffi.Float>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final ipivPtr = arena<ffi.Int32>(minMN);
        final info = arena<ffi.Int32>();
        fn(mPtr, nPtr, fA, ldaPtr, ipivPtr, info);
        if (info.value < 0) return false;
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            a[aOffset + i * lda + j] = fA[j * m + i];
          }
        }
        for (var k = 0; k < minMN; k++) {
          ipiv[ipivOffset + k] = ipivPtr[k] - 1;
        }
        if (info.value != 0) return false;
        for (var k = 0; k < minMN; k++) {
          final d = a[aOffset + k * lda + k];
          if (!d.isFinite || d == 0.0) return false;
        }
        return true;
      });
    }

    return false;
  }

  static bool? sgesv({
    required int n,
    required int nrhs,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) {
    if (!hasSgesv) return null;
    if (n < 0 || nrhs < 0 || lda < n || (nrhs > 0 && ldb < nrhs)) return false;
    if (n == 0 || nrhs == 0) return true;
    final aRequired = aOffset + (n - 1) * lda + n;
    final bRequired = bOffset + (n - 1) * ldb + nrhs;
    if (a.length < aRequired || b.length < bRequired) return false;

    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        if (!b[bOffset + i * ldb + j].isFinite) return false;
      }
    }

    if (_hasLapackeSgesv || _hasClapackSgesv) {
      return using((arena) {
        final aLen = n * lda;
        final aPtr = arena<ffi.Float>(aLen);
        if (lda == n) {
          aPtr.asTypedList(n * n).setRange(0, n * n, a, aOffset);
        } else {
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < n; j++) {
              aPtr[i * lda + j] = a[aOffset + i * lda + j];
            }
          }
        }

        final isContiguous1D = nrhs == 1 && ldb == 1 && !useDynamicLookup;
        final ipiv = arena<ffi.Int32>(n);

        if (isContiguous1D) {
          final bView = bOffset == 0 ? b : Float32List.sublistView(b, bOffset);
          final info = _hasLapackeSgesv
              ? _lapackeSgesv(
                  cblasRowMajor,
                  n,
                  nrhs,
                  aPtr,
                  lda,
                  ipiv,
                  bView.address,
                  ldb,
                )
              : _clapackSgesv(
                  cblasRowMajor,
                  n,
                  nrhs,
                  aPtr,
                  lda,
                  ipiv,
                  bView.address,
                  ldb,
                );
          if (info != 0) return false;
          for (var i = 0; i < n; i++) {
            if (aPtr[i * lda + i].isNaN) return false;
          }
          return true;
        } else {
          final bLen = n * ldb;
          final bPtr = arena<ffi.Float>(bLen);
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < nrhs; j++) {
              bPtr[i * ldb + j] = b[bOffset + i * ldb + j];
            }
          }
          final lapackeFn = useDynamicLookup ? _dynLapackeSgesv : _lapackeSgesv;
          final clapackFn = useDynamicLookup ? _dynClapackSgesv : _clapackSgesv;
          final fn = _hasLapackeSgesv ? lapackeFn : clapackFn;
          if (fn == null) return null;
          final info = fn(cblasRowMajor, n, nrhs, aPtr, lda, ipiv, bPtr, ldb);
          if (info == 0) {
            for (var i = 0; i < n; i++) {
              if (aPtr[i * lda + i].isNaN) return false;
            }
            for (var i = 0; i < n; i++) {
              for (var j = 0; j < nrhs; j++) {
                b[bOffset + i * ldb + j] = bPtr[i * ldb + j];
              }
            }
            return true;
          }
          return false;
        }
      });
    }

    if (_hasSgesv) {
      return using((arena) {
        final aFortran = arena<ffi.Float>(n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            aFortran[j * n + i] = a[aOffset + i * lda + j];
          }
        }

        final bFortran = arena<ffi.Float>(n * nrhs);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < nrhs; j++) {
            bFortran[j * n + i] = b[bOffset + i * ldb + j];
          }
        }

        final nPtr = arena<ffi.Int32>()..value = n;
        final nrhsPtr = arena<ffi.Int32>()..value = nrhs;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final ldbPtr = arena<ffi.Int32>()..value = n;
        final ipiv = arena<ffi.Int32>(n);
        final info = arena<ffi.Int32>();

        final fn = useDynamicLookup ? _dynFortranSgesv : _fortranSgesv;
        if (fn == null) return null;
        fn(nPtr, nrhsPtr, aFortran, ldaPtr, ipiv, bFortran, ldbPtr, info);

        if (info.value == 0) {
          for (var i = 0; i < n; i++) {
            if (aFortran[i * n + i].isNaN) return false;
          }
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < nrhs; j++) {
              b[bOffset + i * ldb + j] = bFortran[j * n + i];
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? sgels({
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
    if (!hasSgels) return null;
    if (m == 0 || n == 0 || nrhs == 0) return true;

    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < nrhs; j++) {
        if (!b[bOffset + i * ldb + j].isFinite) return false;
      }
    }

    if (_hasLapackeSgels) {
      if (useDynamicLookup) {
        final fn = _dynLapackeSgels;
        if (fn == null) return null;
        final maxMN = m > n ? m : n;
        final bSpan = (maxMN - 1) * ldb + nrhs;
        return using((arena) {
          final aCopy = arena<ffi.Float>(m * n);
          for (var i = 0; i < m; i++) {
            for (var j = 0; j < n; j++) {
              aCopy[i * n + j] = a[aOffset + i * lda + j];
            }
          }
          final bPtr = copyFloat32ToArena(arena, b, bOffset, bSpan);
          final info = fn(cblasRowMajor, 78, m, n, nrhs, aCopy, n, bPtr, ldb);
          if (info == 0) {
            final minMN = m < n ? m : n;
            var maxDiag = 0.0;
            for (var k = 0; k < minMN; k++) {
              final d = aCopy[k * n + k].abs();
              if (d > maxDiag) maxDiag = d;
            }
            if (!(maxDiag > 0.0)) return false;
            final tol = 10.0 * maxMN * 1.1920929e-7 * maxDiag;
            for (var k = 0; k < minMN; k++) {
              if (!(aCopy[k * n + k].abs() >= tol)) return false;
            }
            copyFloat32FromArena(bPtr, b, bOffset, bSpan);
            return true;
          }
          return false;
        });
      }
      final bView = bOffset == 0 ? b : Float32List.sublistView(b, bOffset);
      final aCopy = Float32List(m * n);
      for (var i = 0; i < m; i++) {
        for (var j = 0; j < n; j++) {
          aCopy[i * n + j] = a[aOffset + i * lda + j];
        }
      }
      final info = _lapackeSgels(
        cblasRowMajor,
        78,
        m,
        n,
        nrhs,
        aCopy.address,
        n,
        bView.address,
        ldb,
      );
      if (info == 0) {
        final minMN = m < n ? m : n;
        final maxMN = m > n ? m : n;
        var maxDiag = 0.0;
        for (var k = 0; k < minMN; k++) {
          final d = aCopy[k * n + k].abs();
          if (d > maxDiag) maxDiag = d;
        }
        if (!(maxDiag > 0.0)) return false;
        final tol = 10.0 * maxMN * 1.1920929e-7 * maxDiag;
        for (var k = 0; k < minMN; k++) {
          if (!(aCopy[k * n + k].abs() >= tol)) return false;
        }
        return true;
      }
      return false;
    }

    if (_hasSgels) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranSgels : _fortranSgels;
        if (fn == null) return null;
        final fA = arena<ffi.Float>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fA[j * m + i] = a[aOffset + i * lda + j];
          }
        }
        final maxMN = m > n ? m : n;
        final fB = arena<ffi.Float>(maxMN * nrhs);
        for (var i = 0; i < maxMN; i++) {
          for (var j = 0; j < nrhs; j++) {
            fB[j * maxMN + i] = i < m ? b[bOffset + i * ldb + j] : 0.0;
          }
        }

        final trans = arena<ffi.Uint8>()..value = _asciiNoTrans;
        final mPtr = arena<ffi.Int32>()..value = m;
        final nPtr = arena<ffi.Int32>()..value = n;
        final nrhsPtr = arena<ffi.Int32>()..value = nrhs;
        final ldaPtr = arena<ffi.Int32>()..value = m;
        final ldbPtr = arena<ffi.Int32>()..value = maxMN;
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Float>(1);
        fn(
          trans,
          mPtr,
          nPtr,
          nrhsPtr,
          fA,
          ldaPtr,
          fB,
          ldbPtr,
          workQuery,
          lworkQuery,
          info,
        );
        if (info.value != 0) return false;

        final optLwork = workQuery[0].toInt();
        final lworkVal = optLwork > 0 ? optLwork : 1;
        final work = arena<ffi.Float>(lworkVal);
        final lwork = arena<ffi.Int32>()..value = lworkVal;

        fn(
          trans,
          mPtr,
          nPtr,
          nrhsPtr,
          fA,
          ldaPtr,
          fB,
          ldbPtr,
          work,
          lwork,
          info,
        );
        if (info.value == 0) {
          final minMN = m < n ? m : n;
          var maxDiag = 0.0;
          for (var k = 0; k < minMN; k++) {
            final d = fA[k * m + k].abs();
            if (d > maxDiag) maxDiag = d;
          }
          if (!(maxDiag > 0.0)) return false;
          final tol = 10.0 * maxMN * 1.1920929e-7 * maxDiag;
          for (var k = 0; k < minMN; k++) {
            if (!(fA[k * m + k].abs() >= tol)) return false;
          }
          for (var i = 0; i < maxMN; i++) {
            for (var j = 0; j < nrhs; j++) {
              b[bOffset + i * ldb + j] = fB[j * maxMN + i];
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? sgesvd({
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
    if (!hasSgesvd) return null;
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

    for (var i = 0; i < m; i++) {
      for (var j = 0; j < n; j++) {
        if (!a[aOffset + i * lda + j].isFinite) return false;
      }
    }

    if (_hasLapackeSgesvd) {
      return using((arena) {
        final aCopy = arena<ffi.Float>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            aCopy[i * n + j] = a[aOffset + i * lda + j];
          }
        }
        final superb = arena<ffi.Float>(math.max(1, minMN));

        if (useDynamicLookup) {
          final fn = _dynLapackeSgesvd;
          if (fn == null) return null;
          final sPtr = arena<ffi.Float>(minMN);
          final uPtr = arena<ffi.Float>(computeU ? m * uCols : 1);
          final vtPtr = arena<ffi.Float>(computeVt ? vtRows * n : 1);
          final info = fn(
            cblasRowMajor,
            normJobu.codeUnitAt(0),
            normJobvt.codeUnitAt(0),
            m,
            n,
            aCopy,
            n,
            sPtr,
            uPtr,
            computeU ? uCols : 1,
            vtPtr,
            computeVt ? n : 1,
            superb,
          );
          if (info == 0) {
            for (var i = 0; i < minMN; i++) {
              final si = sPtr[i];
              if (!si.isFinite) return false;
            }
            copyFloat32FromArena(sPtr, s, sOffset, minMN);
            if (computeU) {
              _copyFloat32MatrixFromArena(uPtr, u!, uOffset, m, uCols, effLdu);
            }
            if (computeVt) {
              _copyFloat32MatrixFromArena(
                vtPtr,
                vt!,
                vtOffset,
                vtRows,
                n,
                effLdvt,
              );
            }
            return true;
          }
          return false;
        }

        final sView = sOffset == 0 ? s : Float32List.sublistView(s, sOffset);
        final dummy = Float32List(1);
        final uView = computeU
            ? (uOffset == 0 ? u! : Float32List.sublistView(u!, uOffset))
            : dummy;
        final vtView = computeVt
            ? (vtOffset == 0 ? vt! : Float32List.sublistView(vt!, vtOffset))
            : dummy;

        final info = _lapackeSgesvd(
          cblasRowMajor,
          normJobu.codeUnitAt(0),
          normJobvt.codeUnitAt(0),
          m,
          n,
          aCopy,
          n,
          sView.address,
          uView.address,
          computeU ? effLdu : 1,
          vtView.address,
          computeVt ? effLdvt : 1,
          superb,
        );

        if (info == 0) {
          for (var i = 0; i < minMN; i++) {
            if (!sView[i].isFinite) return false;
          }
          return true;
        }
        return false;
      });
    }

    if (_hasSgesvd) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranSgesvd : _fortranSgesvd;
        if (fn == null) return null;
        final fS = arena<ffi.Float>(minMN);
        final info = arena<ffi.Int32>();

        final fACopy = arena<ffi.Float>(m * n);
        for (var i = 0; i < m; i++) {
          for (var j = 0; j < n; j++) {
            fACopy[j * m + i] = a[aOffset + i * lda + j];
          }
        }

        final mRealPtr = arena<ffi.Int32>()..value = m;
        final nRealPtr = arena<ffi.Int32>()..value = n;
        final ldaRealPtr = arena<ffi.Int32>()..value = m;
        final realJobuPtr = arena<ffi.Uint8>()..value = normJobu.codeUnitAt(0);
        final realJobvtPtr = arena<ffi.Uint8>()
          ..value = normJobvt.codeUnitAt(0);
        final realU = computeU
            ? arena<ffi.Float>(m * uCols)
            : arena<ffi.Float>(1);
        final realLduPtr = arena<ffi.Int32>()..value = computeU ? m : 1;
        final realVt = computeVt
            ? arena<ffi.Float>(vtRows * n)
            : arena<ffi.Float>(1);
        final realLdvtPtr = arena<ffi.Int32>()..value = computeVt ? vtRows : 1;

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Float>(1);
        fn(
          realJobuPtr,
          realJobvtPtr,
          mRealPtr,
          nRealPtr,
          fACopy,
          ldaRealPtr,
          fS,
          realU,
          realLduPtr,
          realVt,
          realLdvtPtr,
          workQuery,
          lworkQuery,
          info,
        );
        final optLwork = math.max(1, workQuery[0].toInt());
        final work = arena<ffi.Float>(optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;

        fn(
          realJobuPtr,
          realJobvtPtr,
          mRealPtr,
          nRealPtr,
          fACopy,
          ldaRealPtr,
          fS,
          realU,
          realLduPtr,
          realVt,
          realLdvtPtr,
          work,
          lworkPtr,
          info,
        );

        if (info.value == 0) {
          for (var i = 0; i < minMN; i++) {
            final si = fS[i];
            if (!si.isFinite) return false;
          }
          copyFloat32FromArena(fS, s, sOffset, minMN);
          if (computeU) {
            for (var i = 0; i < m; i++) {
              for (var j = 0; j < uCols; j++) {
                u![uOffset + i * effLdu + j] = realU[j * m + i];
              }
            }
          }
          if (computeVt) {
            for (var i = 0; i < vtRows; i++) {
              for (var j = 0; j < n; j++) {
                vt![vtOffset + i * effLdvt + j] = realVt[j * vtRows + i];
              }
            }
          }
          return true;
        }
        return false;
      });
    }

    return false;
  }

  static bool? zgesv({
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
    if (!hasZgesv) return null;
    if (n < 0 || nrhs < 0 || lda < n || (nrhs > 0 && ldb < nrhs)) return false;
    if (n == 0 || nrhs == 0) return true;
    final aRaw = a.data;
    final bRaw = b.data;
    if (a.length < aOffset + (n - 1) * lda + n ||
        b.length < bOffset + (n - 1) * ldb + nrhs) {
      return false;
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final p = 2 * (aOffset + i * lda + j);
        if (!aRaw[p].isFinite || !aRaw[p + 1].isFinite) return false;
      }
    }
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < nrhs; j++) {
        final p = 2 * (bOffset + i * ldb + j);
        if (!bRaw[p].isFinite || !bRaw[p + 1].isFinite) return false;
      }
    }

    if (_hasLapackeZgesv) {
      return using((arena) {
        final aPtr = arena<ffi.Double>(2 * n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            final src = 2 * (aOffset + i * lda + j);
            final dst = 2 * (i * n + j);
            aPtr[dst] = aRaw[src];
            aPtr[dst + 1] = aRaw[src + 1];
          }
        }
        final ipivPtr = arena<ffi.Int32>(n);
        final int info;
        if (useDynamicLookup) {
          final fn = _dynLapackeZgesv;
          if (fn == null) return null;
          final bSpan = (n - 1) * ldb + nrhs;
          final bPtr = copyFloat64ToArena(arena, bRaw, 2 * bOffset, 2 * bSpan);
          info = fn(cblasRowMajor, n, nrhs, aPtr, n, ipivPtr, bPtr, ldb);
          if (info < 0) return false;
          if (ipiv != null) {
            for (var k = 0; k < n; k++) {
              ipiv[ipivOffset + k] = ipivPtr[k] - 1;
            }
          }
          if (info != 0) return false;
          for (var i = 0; i < 2 * n * n; i++) {
            if (!aPtr[i].isFinite) return false;
          }
          copyFloat64FromArena(bPtr, bRaw, 2 * bOffset, 2 * bSpan);
          return true;
        }
        final bView = bOffset == 0
            ? bRaw
            : Float64List.sublistView(bRaw, 2 * bOffset);
        info = _lapackeZgesv(
          cblasRowMajor,
          n,
          nrhs,
          aPtr,
          n,
          ipivPtr,
          bView.address,
          ldb,
        );
        if (info < 0) return false;
        if (ipiv != null) {
          for (var k = 0; k < n; k++) {
            ipiv[ipivOffset + k] = ipivPtr[k] - 1;
          }
        }
        if (info != 0) return false;
        for (var i = 0; i < 2 * n * n; i++) {
          if (!aPtr[i].isFinite) return false;
        }
        return true;
      });
    }

    if (_hasZgesv) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranZgesv : _fortranZgesv;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(2 * n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            final src = 2 * (aOffset + i * lda + j);
            final dst = 2 * (j * n + i);
            fA[dst] = aRaw[src];
            fA[dst + 1] = aRaw[src + 1];
          }
        }
        final fB = arena<ffi.Double>(2 * n * nrhs);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < nrhs; j++) {
            final src = 2 * (bOffset + i * ldb + j);
            final dst = 2 * (j * n + i);
            fB[dst] = bRaw[src];
            fB[dst + 1] = bRaw[src + 1];
          }
        }
        final nPtr = arena<ffi.Int32>()..value = n;
        final nrhsPtr = arena<ffi.Int32>()..value = nrhs;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final ldbPtr = arena<ffi.Int32>()..value = n;
        final ipivPtr = arena<ffi.Int32>(n);
        final info = arena<ffi.Int32>();
        fn(nPtr, nrhsPtr, fA, ldaPtr, ipivPtr, fB, ldbPtr, info);
        if (info.value < 0) return false;
        if (ipiv != null) {
          for (var k = 0; k < n; k++) {
            ipiv[ipivOffset + k] = ipivPtr[k] - 1;
          }
        }
        if (info.value != 0) return false;
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < nrhs; j++) {
            final src = 2 * (j * n + i);
            final dst = 2 * (bOffset + i * ldb + j);
            bRaw[dst] = fB[src];
            bRaw[dst + 1] = fB[src + 1];
          }
        }
        return true;
      });
    }

    return false;
  }

  static bool? zgeev({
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
    if (!hasZgeev) return null;
    final normJobvl = jobvl.toUpperCase();
    final normJobvr = jobvr.toUpperCase();
    final wantVl = normJobvl == 'V';
    final wantVr = normJobvr == 'V';
    final effLdvl = ldvl ?? n;
    final effLdvr = ldvr ?? n;
    if (n < 0 || lda < n) return false;
    if (normJobvl != 'V' && normJobvl != 'N') return false;
    if (normJobvr != 'V' && normJobvr != 'N') return false;
    if (wantVl && (vl == null || effLdvl < n)) return false;
    if (wantVr && (vr == null || effLdvr < n)) return false;
    if (n == 0) return true;

    final aRaw = a.data;
    final wRaw = w.data;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final p = 2 * (aOffset + i * lda + j);
        if (!aRaw[p].isFinite || !aRaw[p + 1].isFinite) return false;
      }
    }

    if (_hasLapackeZgeev) {
      return using((arena) {
        final aCopy = arena<ffi.Double>(2 * n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            final src = 2 * (aOffset + i * lda + j);
            final dst = 2 * (i * n + j);
            aCopy[dst] = aRaw[src];
            aCopy[dst + 1] = aRaw[src + 1];
          }
        }
        final wPtr = arena<ffi.Double>(2 * n);
        final vlSpan = wantVl ? (n - 1) * effLdvl + n : 1;
        final vrSpan = wantVr ? (n - 1) * effLdvr + n : 1;
        final vlPtr = arena<ffi.Double>(2 * vlSpan);
        final vrPtr = arena<ffi.Double>(2 * vrSpan);
        final fn = useDynamicLookup ? _dynLapackeZgeev : _lapackeZgeev;
        if (fn == null) return null;
        final info = fn(
          cblasRowMajor,
          normJobvl.codeUnitAt(0),
          normJobvr.codeUnitAt(0),
          n,
          aCopy,
          n,
          wPtr,
          vlPtr,
          wantVl ? effLdvl : 1,
          vrPtr,
          wantVr ? effLdvr : 1,
        );
        if (info != 0) return false;
        for (var i = 0; i < 2 * n; i++) {
          if (!wPtr[i].isFinite) return false;
        }
        copyFloat64FromArena(wPtr, wRaw, 2 * wOffset, 2 * n);
        if (wantVl) {
          copyFloat64FromArena(vlPtr, vl!.data, 2 * vlOffset, 2 * vlSpan);
        }
        if (wantVr) {
          copyFloat64FromArena(vrPtr, vr!.data, 2 * vrOffset, 2 * vrSpan);
        }
        return true;
      });
    }

    if (_hasZgeev) {
      return using((arena) {
        final fn = useDynamicLookup ? _dynFortranZgeev : _fortranZgeev;
        if (fn == null) return null;
        final fA = arena<ffi.Double>(2 * n * n);
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            final src = 2 * (aOffset + i * lda + j);
            final dst = 2 * (j * n + i);
            fA[dst] = aRaw[src];
            fA[dst + 1] = aRaw[src + 1];
          }
        }
        final jobvlPtr = arena<ffi.Uint8>()..value = normJobvl.codeUnitAt(0);
        final jobvrPtr = arena<ffi.Uint8>()..value = normJobvr.codeUnitAt(0);
        final nPtr = arena<ffi.Int32>()..value = n;
        final ldaPtr = arena<ffi.Int32>()..value = n;
        final wPtr = arena<ffi.Double>(2 * n);
        final fVl = wantVl
            ? arena<ffi.Double>(2 * n * n)
            : arena<ffi.Double>(2);
        final ldvlPtr = arena<ffi.Int32>()..value = wantVl ? n : 1;
        final fVr = wantVr
            ? arena<ffi.Double>(2 * n * n)
            : arena<ffi.Double>(2);
        final ldvrPtr = arena<ffi.Int32>()..value = wantVr ? n : 1;
        final rwork = arena<ffi.Double>(2 * n);
        final info = arena<ffi.Int32>();

        final lworkQuery = arena<ffi.Int32>()..value = -1;
        final workQuery = arena<ffi.Double>(2);
        fn(
          jobvlPtr,
          jobvrPtr,
          nPtr,
          fA,
          ldaPtr,
          wPtr,
          fVl,
          ldvlPtr,
          fVr,
          ldvrPtr,
          workQuery,
          lworkQuery,
          rwork,
          info,
        );
        if (info.value != 0) return false;

        final optLwork = math.max(1, workQuery[0].toInt());
        final work = arena<ffi.Double>(2 * optLwork);
        final lworkPtr = arena<ffi.Int32>()..value = optLwork;
        fn(
          jobvlPtr,
          jobvrPtr,
          nPtr,
          fA,
          ldaPtr,
          wPtr,
          fVl,
          ldvlPtr,
          fVr,
          ldvrPtr,
          work,
          lworkPtr,
          rwork,
          info,
        );
        if (info.value != 0) return false;
        for (var i = 0; i < 2 * n; i++) {
          if (!wPtr[i].isFinite) return false;
        }
        copyFloat64FromArena(wPtr, wRaw, 2 * wOffset, 2 * n);
        if (wantVl) {
          final vlRaw = vl!.data;
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < n; j++) {
              final src = 2 * (j * n + i);
              final dst = 2 * (vlOffset + i * effLdvl + j);
              vlRaw[dst] = fVl[src];
              vlRaw[dst + 1] = fVl[src + 1];
            }
          }
        }
        if (wantVr) {
          final vrRaw = vr!.data;
          for (var i = 0; i < n; i++) {
            for (var j = 0; j < n; j++) {
              final src = 2 * (j * n + i);
              final dst = 2 * (vrOffset + i * effLdvr + j);
              vrRaw[dst] = fVr[src];
              vrRaw[dst + 1] = fVr[src + 1];
            }
          }
        }
        return true;
      });
    }

    return false;
  }

  // --- Cached DynamicLibrary Lookup Closures (Windows) ---

  static final _dynLapackeDpotrf =
      lookupSymbol<ffi.NativeFunction<_LapackeDpotrfNative>>(
        'LAPACKE_dpotrf',
        _libs,
      )?.asFunction<_LapackeDpotrfDart>(isLeaf: true);
  static final _dynFortranDpotrf =
      lookupSymbol<ffi.NativeFunction<_FortranDpotrfNative>>(
        'dpotrf_',
        _libs,
      )?.asFunction<_FortranDpotrfDart>(isLeaf: true);
  static final _dynLapackeDgesv =
      lookupSymbol<ffi.NativeFunction<_LapackeDgesvNative>>(
        'LAPACKE_dgesv',
        _libs,
      )?.asFunction<_LapackeDgesvDart>(isLeaf: true);
  static final _dynClapackDgesv =
      lookupSymbol<ffi.NativeFunction<_LapackeDgesvNative>>(
        'clapack_dgesv',
        _libs,
      )?.asFunction<_LapackeDgesvDart>(isLeaf: true);
  static final _dynFortranDgesv =
      lookupSymbol<ffi.NativeFunction<_FortranDgesvNative>>(
        'dgesv_',
        _libs,
      )?.asFunction<_FortranDgesvDart>(isLeaf: true);
  static final _dynLapackeDgels =
      lookupSymbol<ffi.NativeFunction<_LapackeDgelsNative>>(
        'LAPACKE_dgels',
        _libs,
      )?.asFunction<_LapackeDgelsDart>(isLeaf: true);
  static final _dynFortranDgels =
      lookupSymbol<ffi.NativeFunction<_FortranDgelsNative>>(
        'dgels_',
        _libs,
      )?.asFunction<_FortranDgelsDart>(isLeaf: true);
  static final _dynLapackeDsyevd =
      lookupSymbol<ffi.NativeFunction<_LapackeDsyevNative>>(
        'LAPACKE_dsyevd',
        _libs,
      )?.asFunction<_LapackeDsyevDart>(isLeaf: true);
  static final _dynFortranDsyevd =
      lookupSymbol<ffi.NativeFunction<_FortranDsyevdNative>>(
        'dsyevd_',
        _libs,
      )?.asFunction<_FortranDsyevdDart>(isLeaf: true);
  static final _dynLapackeDsyev =
      lookupSymbol<ffi.NativeFunction<_LapackeDsyevNative>>(
        'LAPACKE_dsyev',
        _libs,
      )?.asFunction<_LapackeDsyevDart>(isLeaf: true);
  static final _dynFortranDsyev =
      lookupSymbol<ffi.NativeFunction<_FortranDsyevNative>>(
        'dsyev_',
        _libs,
      )?.asFunction<_FortranDsyevDart>(isLeaf: true);
  static final _dynLapackeSsyev =
      lookupSymbol<ffi.NativeFunction<_LapackeSsyevNative>>(
        'LAPACKE_ssyev',
        _libs,
      )?.asFunction<_LapackeSsyevDart>(isLeaf: true);
  static final _dynFortranSsyev =
      lookupSymbol<ffi.NativeFunction<_FortranSsyevNative>>(
        'ssyev_',
        _libs,
      )?.asFunction<_FortranSsyevDart>(isLeaf: true);
  static final _dynLapackeDgesdd =
      lookupSymbol<ffi.NativeFunction<_LapackeDgesddNative>>(
        'LAPACKE_dgesdd',
        _libs,
      )?.asFunction<_LapackeDgesddDart>(isLeaf: true);
  static final _dynFortranDgesdd =
      lookupSymbol<ffi.NativeFunction<_FortranDgesddNative>>(
        'dgesdd_',
        _libs,
      )?.asFunction<_FortranDgesddDart>(isLeaf: true);
  static final _dynLapackeDgesvd =
      lookupSymbol<ffi.NativeFunction<_LapackeDgesvdNative>>(
        'LAPACKE_dgesvd',
        _libs,
      )?.asFunction<_LapackeDgesvdDart>(isLeaf: true);
  static final _dynFortranDgesvd =
      lookupSymbol<ffi.NativeFunction<_FortranDgesvdNative>>(
        'dgesvd_',
        _libs,
      )?.asFunction<_FortranDgesvdDart>(isLeaf: true);
  static final _dynLapackeDgetrf =
      lookupSymbol<ffi.NativeFunction<_LapackeDgetrfNative>>(
        'LAPACKE_dgetrf',
        _libs,
      )?.asFunction<_LapackeDgetrfDart>(isLeaf: true);
  static final _dynFortranDgetrf =
      lookupSymbol<ffi.NativeFunction<_FortranDgetrfNative>>(
        'dgetrf_',
        _libs,
      )?.asFunction<_FortranDgetrfDart>(isLeaf: true);
  static final _dynLapackeDgetri =
      lookupSymbol<ffi.NativeFunction<_LapackeDgetriNative>>(
        'LAPACKE_dgetri',
        _libs,
      )?.asFunction<_LapackeDgetriDart>(isLeaf: true);
  static final _dynFortranDgetri =
      lookupSymbol<ffi.NativeFunction<_FortranDgetriNative>>(
        'dgetri_',
        _libs,
      )?.asFunction<_FortranDgetriDart>(isLeaf: true);
  static final _dynLapackeDgeqrf =
      lookupSymbol<ffi.NativeFunction<_LapackeDgeqrfNative>>(
        'LAPACKE_dgeqrf',
        _libs,
      )?.asFunction<_LapackeDgeqrfDart>(isLeaf: true);
  static final _dynFortranDgeqrf =
      lookupSymbol<ffi.NativeFunction<_FortranDgeqrfNative>>(
        'dgeqrf_',
        _libs,
      )?.asFunction<_FortranDgeqrfDart>(isLeaf: true);
  static final _dynLapackeDorgqr =
      lookupSymbol<ffi.NativeFunction<_LapackeDorgqrNative>>(
        'LAPACKE_dorgqr',
        _libs,
      )?.asFunction<_LapackeDorgqrDart>(isLeaf: true);
  static final _dynFortranDorgqr =
      lookupSymbol<ffi.NativeFunction<_FortranDorgqrNative>>(
        'dorgqr_',
        _libs,
      )?.asFunction<_FortranDorgqrDart>(isLeaf: true);
  static final _dynLapackeDgeev =
      lookupSymbol<ffi.NativeFunction<_LapackeDgeevNative>>(
        'LAPACKE_dgeev',
        _libs,
      )?.asFunction<_LapackeDgeevDart>(isLeaf: true);
  static final _dynFortranDgeev =
      lookupSymbol<ffi.NativeFunction<_FortranDgeevNative>>(
        'dgeev_',
        _libs,
      )?.asFunction<_FortranDgeevDart>(isLeaf: true);
  static final _dynLapackeSpotrf =
      lookupSymbol<ffi.NativeFunction<_LapackeSpotrfNative>>(
        'LAPACKE_spotrf',
        _libs,
      )?.asFunction<_LapackeSpotrfDart>(isLeaf: true);
  static final _dynFortranSpotrf =
      lookupSymbol<ffi.NativeFunction<_FortranSpotrfNative>>(
        'spotrf_',
        _libs,
      )?.asFunction<_FortranSpotrfDart>(isLeaf: true);
  static final _dynLapackeSgetrf =
      lookupSymbol<ffi.NativeFunction<_LapackeSgetrfNative>>(
        'LAPACKE_sgetrf',
        _libs,
      )?.asFunction<_LapackeSgetrfDart>(isLeaf: true);
  static final _dynFortranSgetrf =
      lookupSymbol<ffi.NativeFunction<_FortranSgetrfNative>>(
        'sgetrf_',
        _libs,
      )?.asFunction<_FortranSgetrfDart>(isLeaf: true);
  static final _dynLapackeSgesv =
      lookupSymbol<ffi.NativeFunction<_LapackeSgesvNative>>(
        'LAPACKE_sgesv',
        _libs,
      )?.asFunction<_LapackeSgesvDart>(isLeaf: true);
  static final _dynClapackSgesv =
      lookupSymbol<ffi.NativeFunction<_LapackeSgesvNative>>(
        'clapack_sgesv',
        _libs,
      )?.asFunction<_LapackeSgesvDart>(isLeaf: true);
  static final _dynFortranSgesv =
      lookupSymbol<ffi.NativeFunction<_FortranSgesvNative>>(
        'sgesv_',
        _libs,
      )?.asFunction<_FortranSgesvDart>(isLeaf: true);
  static final _dynLapackeSgels =
      lookupSymbol<ffi.NativeFunction<_LapackeSgelsNative>>(
        'LAPACKE_sgels',
        _libs,
      )?.asFunction<_LapackeSgelsDart>(isLeaf: true);
  static final _dynFortranSgels =
      lookupSymbol<ffi.NativeFunction<_FortranSgelsNative>>(
        'sgels_',
        _libs,
      )?.asFunction<_FortranSgelsDart>(isLeaf: true);
  static final _dynLapackeSgesvd =
      lookupSymbol<ffi.NativeFunction<_LapackeSgesvdNative>>(
        'LAPACKE_sgesvd',
        _libs,
      )?.asFunction<_LapackeSgesvdDart>(isLeaf: true);
  static final _dynFortranSgesvd =
      lookupSymbol<ffi.NativeFunction<_FortranSgesvdNative>>(
        'sgesvd_',
        _libs,
      )?.asFunction<_FortranSgesvdDart>(isLeaf: true);
  static final _dynLapackeZgesv =
      lookupSymbol<ffi.NativeFunction<_LapackeZgesvNative>>(
        'LAPACKE_zgesv',
        _libs,
      )?.asFunction<_LapackeZgesvDart>(isLeaf: true);
  static final _dynFortranZgesv =
      lookupSymbol<ffi.NativeFunction<_FortranZgesvNative>>(
        'zgesv_',
        _libs,
      )?.asFunction<_FortranZgesvDart>(isLeaf: true);
  static final _dynLapackeZgeev =
      lookupSymbol<ffi.NativeFunction<_LapackeZgeevNative>>(
        'LAPACKE_zgeev',
        _libs,
      )?.asFunction<_LapackeZgeevDart>(isLeaf: true);
  static final _dynFortranZgeev =
      lookupSymbol<ffi.NativeFunction<_FortranZgeevNative>>(
        'zgeev_',
        _libs,
      )?.asFunction<_FortranZgeevDart>(isLeaf: true);
}

// --- LAPACK Typedefs for Dynamic Lookup ---

typedef _LapackeDpotrfNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _LapackeDpotrfDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _FortranDpotrfNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDpotrfDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgesvNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _LapackeDgesvDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _FortranDgesvNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgesvDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgelsNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _LapackeDgelsDart = int Function(
  int,
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _FortranDgelsNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgelsDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDsyevNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Uint8,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
);
typedef _LapackeDsyevDart = int Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
);

typedef _FortranDsyevNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDsyevDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeSsyevNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Uint8,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
);
typedef _LapackeSsyevDart = int Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
);

typedef _FortranSsyevNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranSsyevDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _FortranDsyevdNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDsyevdDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgesddNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _LapackeDgesddDart = int Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _FortranDgesddNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgesddDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgesvdNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Uint8,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
);
typedef _LapackeDgesvdDart = int Function(
  int,
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
);

typedef _FortranDgesvdNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgesvdDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

// --- LAPACK Native FFI Declarations ---

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
  )
>(symbol: 'LAPACKE_dpotrf', isLeaf: true)
external int _lapackeDpotrf(
  int matrixLayout,
  int uplo,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dpotrf_', isLeaf: true)
external void _fortranDpotrf(
  ffi.Pointer<ffi.Uint8> uplo,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Int32,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
  )
>(symbol: 'LAPACKE_dgesv', isLeaf: true)
external int _lapackeDgesv(
  int matrixLayout,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Double> b,
  int ldb,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Int32,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
  )
>(symbol: 'clapack_dgesv', isLeaf: true)
external int _clapackDgesv(
  int matrixLayout,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Double> b,
  int ldb,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dgesv_', isLeaf: true)
external void _fortranDgesv(
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Int32> nrhs,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Double> b,
  ffi.Pointer<ffi.Int32> ldb,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Int32,
    ffi.Int32,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
  )
>(symbol: 'LAPACKE_dgels', isLeaf: true)
external int _lapackeDgels(
  int matrixLayout,
  int trans,
  int m,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> b,
  int ldb,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dgels_', isLeaf: true)
external void _fortranDgels(
  ffi.Pointer<ffi.Uint8> trans,
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Int32> nrhs,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> b,
  ffi.Pointer<ffi.Int32> ldb,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Uint8,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
  )
>(symbol: 'LAPACKE_dsyevd', isLeaf: true)
external int _lapackeDsyevd(
  int matrixLayout,
  int jobz,
  int uplo,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> w,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dsyevd_', isLeaf: true)
external void _fortranDsyevd(
  ffi.Pointer<ffi.Uint8> jobz,
  ffi.Pointer<ffi.Uint8> uplo,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> w,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> iwork,
  ffi.Pointer<ffi.Int32> liwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Uint8,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
  )
>(symbol: 'LAPACKE_dsyev', isLeaf: true)
external int _lapackeDsyev(
  int matrixLayout,
  int jobz,
  int uplo,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> w,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dsyev_', isLeaf: true)
external void _fortranDsyev(
  ffi.Pointer<ffi.Uint8> jobz,
  ffi.Pointer<ffi.Uint8> uplo,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> w,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Uint8,
    ffi.Int32,
    ffi.Pointer<ffi.Float>,
    ffi.Int32,
    ffi.Pointer<ffi.Float>,
  )
>(symbol: 'LAPACKE_ssyev', isLeaf: true)
external int _lapackeSsyev(
  int matrixLayout,
  int jobz,
  int uplo,
  int n,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> w,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Float>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Float>,
    ffi.Pointer<ffi.Float>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'ssyev_', isLeaf: true)
external void _fortranSsyev(
  ffi.Pointer<ffi.Uint8> jobz,
  ffi.Pointer<ffi.Uint8> uplo,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Float> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Float> w,
  ffi.Pointer<ffi.Float> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Int32,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
  )
>(symbol: 'LAPACKE_dgesdd', isLeaf: true)
external int _lapackeDgesdd(
  int matrixLayout,
  int jobz,
  int m,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> s,
  ffi.Pointer<ffi.Double> u,
  int ldu,
  ffi.Pointer<ffi.Double> vt,
  int ldvt,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dgesdd_', isLeaf: true)
external void _fortranDgesdd(
  ffi.Pointer<ffi.Uint8> jobz,
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> s,
  ffi.Pointer<ffi.Double> u,
  ffi.Pointer<ffi.Int32> ldu,
  ffi.Pointer<ffi.Double> vt,
  ffi.Pointer<ffi.Int32> ldvt,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> iwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Int32,
    ffi.Uint8,
    ffi.Uint8,
    ffi.Int32,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
  )
>(symbol: 'LAPACKE_dgesvd', isLeaf: true)
external int _lapackeDgesvd(
  int matrixLayout,
  int jobu,
  int jobvt,
  int m,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> s,
  ffi.Pointer<ffi.Double> u,
  int ldu,
  ffi.Pointer<ffi.Double> vt,
  int ldvt,
  ffi.Pointer<ffi.Double> superb,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Int32>,
    ffi.Pointer<ffi.Int32>,
  )
>(symbol: 'dgesvd_', isLeaf: true)
external void _fortranDgesvd(
  ffi.Pointer<ffi.Uint8> jobu,
  ffi.Pointer<ffi.Uint8> jobvt,
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> s,
  ffi.Pointer<ffi.Double> u,
  ffi.Pointer<ffi.Int32> ldu,
  ffi.Pointer<ffi.Double> vt,
  ffi.Pointer<ffi.Int32> ldvt,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

typedef _LapackeDgetrfNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Int32>,
);
typedef _LapackeDgetrfDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Int32>,
);

typedef _FortranDgetrfNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgetrfDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgetriNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Int32>,
);
typedef _LapackeDgetriDart = int Function(
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Int32>,
);

typedef _FortranDgetriNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgetriDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgeqrfNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
);
typedef _LapackeDgeqrfDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
);

typedef _FortranDgeqrfNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgeqrfDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDorgqrNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
);
typedef _LapackeDorgqrDart = int Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
);

typedef _FortranDorgqrNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDorgqrDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeDgeevNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Uint8,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _LapackeDgeevDart = int Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _FortranDgeevNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranDgeevDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeSpotrfNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _LapackeSpotrfDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _FortranSpotrfNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranSpotrfDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeSgetrfNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Int32>,
);
typedef _LapackeSgetrfDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Int32>,
);

typedef _FortranSgetrfNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranSgetrfDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeSgesvNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _LapackeSgesvDart = int Function(
  int,
  int,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _FortranSgesvNative = ffi.Void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranSgesvDart = void Function(
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeSgelsNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _LapackeSgelsDart = int Function(
  int,
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _FortranSgelsNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranSgelsDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeSgesvdNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Uint8,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
);
typedef _LapackeSgesvdDart = int Function(
  int,
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
);

typedef _FortranSgesvdNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranSgesvdDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Float>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Int32>,
);

typedef _LapackeZgesvNative = _LapackeDgesvNative;
typedef _LapackeZgesvDart = _LapackeDgesvDart;
typedef _FortranZgesvNative = _FortranDgesvNative;
typedef _FortranZgesvDart = _FortranDgesvDart;

typedef _LapackeZgeevNative = ffi.Int32 Function(
  ffi.Int32,
  ffi.Uint8,
  ffi.Uint8,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _LapackeZgeevDart = int Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _FortranZgeevNative = ffi.Void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
);
typedef _FortranZgeevDart = void Function(
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Uint8>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Int32>,
);

@ffi.Native<_LapackeDgetrfNative>(symbol: 'LAPACKE_dgetrf', isLeaf: true)
external int _lapackeDgetrf(
  int matrixLayout,
  int m,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
);

@ffi.Native<_FortranDgetrfNative>(symbol: 'dgetrf_', isLeaf: true)
external void _fortranDgetrf(
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeDgetriNative>(symbol: 'LAPACKE_dgetri', isLeaf: true)
external int _lapackeDgetri(
  int matrixLayout,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
);

@ffi.Native<_FortranDgetriNative>(symbol: 'dgetri_', isLeaf: true)
external void _fortranDgetri(
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeDgeqrfNative>(symbol: 'LAPACKE_dgeqrf', isLeaf: true)
external int _lapackeDgeqrf(
  int matrixLayout,
  int m,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> tau,
);

@ffi.Native<_FortranDgeqrfNative>(symbol: 'dgeqrf_', isLeaf: true)
external void _fortranDgeqrf(
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> tau,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeDorgqrNative>(symbol: 'LAPACKE_dorgqr', isLeaf: true)
external int _lapackeDorgqr(
  int matrixLayout,
  int m,
  int n,
  int k,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> tau,
);

@ffi.Native<_FortranDorgqrNative>(symbol: 'dorgqr_', isLeaf: true)
external void _fortranDorgqr(
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Int32> k,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> tau,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeDgeevNative>(symbol: 'LAPACKE_dgeev', isLeaf: true)
external int _lapackeDgeev(
  int matrixLayout,
  int jobvl,
  int jobvr,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> wr,
  ffi.Pointer<ffi.Double> wi,
  ffi.Pointer<ffi.Double> vl,
  int ldvl,
  ffi.Pointer<ffi.Double> vr,
  int ldvr,
);

@ffi.Native<_FortranDgeevNative>(symbol: 'dgeev_', isLeaf: true)
external void _fortranDgeev(
  ffi.Pointer<ffi.Uint8> jobvl,
  ffi.Pointer<ffi.Uint8> jobvr,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> wr,
  ffi.Pointer<ffi.Double> wi,
  ffi.Pointer<ffi.Double> vl,
  ffi.Pointer<ffi.Int32> ldvl,
  ffi.Pointer<ffi.Double> vr,
  ffi.Pointer<ffi.Int32> ldvr,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeSpotrfNative>(symbol: 'LAPACKE_spotrf', isLeaf: true)
external int _lapackeSpotrf(
  int matrixLayout,
  int uplo,
  int n,
  ffi.Pointer<ffi.Float> a,
  int lda,
);

@ffi.Native<_FortranSpotrfNative>(symbol: 'spotrf_', isLeaf: true)
external void _fortranSpotrf(
  ffi.Pointer<ffi.Uint8> uplo,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Float> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeSgetrfNative>(symbol: 'LAPACKE_sgetrf', isLeaf: true)
external int _lapackeSgetrf(
  int matrixLayout,
  int m,
  int n,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
);

@ffi.Native<_FortranSgetrfNative>(symbol: 'sgetrf_', isLeaf: true)
external void _fortranSgetrf(
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Float> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeSgesvNative>(symbol: 'LAPACKE_sgesv', isLeaf: true)
external int _lapackeSgesv(
  int matrixLayout,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Float> b,
  int ldb,
);

@ffi.Native<_LapackeSgesvNative>(symbol: 'clapack_sgesv', isLeaf: true)
external int _clapackSgesv(
  int matrixLayout,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Float> b,
  int ldb,
);

@ffi.Native<_FortranSgesvNative>(symbol: 'sgesv_', isLeaf: true)
external void _fortranSgesv(
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Int32> nrhs,
  ffi.Pointer<ffi.Float> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Float> b,
  ffi.Pointer<ffi.Int32> ldb,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeSgelsNative>(symbol: 'LAPACKE_sgels', isLeaf: true)
external int _lapackeSgels(
  int matrixLayout,
  int trans,
  int m,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> b,
  int ldb,
);

@ffi.Native<_FortranSgelsNative>(symbol: 'sgels_', isLeaf: true)
external void _fortranSgels(
  ffi.Pointer<ffi.Uint8> trans,
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Int32> nrhs,
  ffi.Pointer<ffi.Float> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Float> b,
  ffi.Pointer<ffi.Int32> ldb,
  ffi.Pointer<ffi.Float> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeSgesvdNative>(symbol: 'LAPACKE_sgesvd', isLeaf: true)
external int _lapackeSgesvd(
  int matrixLayout,
  int jobu,
  int jobvt,
  int m,
  int n,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> s,
  ffi.Pointer<ffi.Float> u,
  int ldu,
  ffi.Pointer<ffi.Float> vt,
  int ldvt,
  ffi.Pointer<ffi.Float> superb,
);

@ffi.Native<_FortranSgesvdNative>(symbol: 'sgesvd_', isLeaf: true)
external void _fortranSgesvd(
  ffi.Pointer<ffi.Uint8> jobu,
  ffi.Pointer<ffi.Uint8> jobvt,
  ffi.Pointer<ffi.Int32> m,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Float> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Float> s,
  ffi.Pointer<ffi.Float> u,
  ffi.Pointer<ffi.Int32> ldu,
  ffi.Pointer<ffi.Float> vt,
  ffi.Pointer<ffi.Int32> ldvt,
  ffi.Pointer<ffi.Float> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeZgesvNative>(symbol: 'LAPACKE_zgesv', isLeaf: true)
external int _lapackeZgesv(
  int matrixLayout,
  int n,
  int nrhs,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Double> b,
  int ldb,
);

@ffi.Native<_FortranZgesvNative>(symbol: 'zgesv_', isLeaf: true)
external void _fortranZgesv(
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Int32> nrhs,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Int32> ipiv,
  ffi.Pointer<ffi.Double> b,
  ffi.Pointer<ffi.Int32> ldb,
  ffi.Pointer<ffi.Int32> info,
);

@ffi.Native<_LapackeZgeevNative>(symbol: 'LAPACKE_zgeev', isLeaf: true)
external int _lapackeZgeev(
  int matrixLayout,
  int jobvl,
  int jobvr,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> w,
  ffi.Pointer<ffi.Double> vl,
  int ldvl,
  ffi.Pointer<ffi.Double> vr,
  int ldvr,
);

@ffi.Native<_FortranZgeevNative>(symbol: 'zgeev_', isLeaf: true)
external void _fortranZgeev(
  ffi.Pointer<ffi.Uint8> jobvl,
  ffi.Pointer<ffi.Uint8> jobvr,
  ffi.Pointer<ffi.Int32> n,
  ffi.Pointer<ffi.Double> a,
  ffi.Pointer<ffi.Int32> lda,
  ffi.Pointer<ffi.Double> w,
  ffi.Pointer<ffi.Double> vl,
  ffi.Pointer<ffi.Int32> ldvl,
  ffi.Pointer<ffi.Double> vr,
  ffi.Pointer<ffi.Int32> ldvr,
  ffi.Pointer<ffi.Double> work,
  ffi.Pointer<ffi.Int32> lwork,
  ffi.Pointer<ffi.Double> rwork,
  ffi.Pointer<ffi.Int32> info,
);

const int _asciiUpper = 0x55; // 'U'
const int _asciiLower = 0x4C; // 'L'
const int _asciiNoTrans = 0x4E; // 'N'

void _copyFloat64MatrixFromArena(
  ffi.Pointer<ffi.Double> src,
  Float64List dst,
  int dstOffset,
  int rows,
  int cols,
  int ldd,
) {
  if (ldd == cols) {
    copyFloat64FromArena(src, dst, dstOffset, rows * cols);
  } else {
    for (var i = 0; i < rows; i++) {
      final dstRow = dstOffset + i * ldd;
      final srcRow = i * cols;
      for (var j = 0; j < cols; j++) {
        dst[dstRow + j] = src[srcRow + j];
      }
    }
  }
}

void _copyFloat32MatrixFromArena(
  ffi.Pointer<ffi.Float> src,
  Float32List dst,
  int dstOffset,
  int rows,
  int cols,
  int ldd,
) {
  if (ldd == cols) {
    copyFloat32FromArena(src, dst, dstOffset, rows * cols);
  } else {
    for (var i = 0; i < rows; i++) {
      final dstRow = dstOffset + i * ldd;
      final srcRow = i * cols;
      for (var j = 0; j < cols; j++) {
        dst[dstRow + j] = src[srcRow + j];
      }
    }
  }
}
