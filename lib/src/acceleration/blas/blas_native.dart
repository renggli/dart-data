// coverage:ignore-file
import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:more/number.dart' show Complex;

import '../../type/types/complex.dart';
import '../utils/library_loader_ffi.dart';
import 'blas_validation.dart';
import 'cblas_constants.dart';

/// Native CBLAS bindings via dart:ffi using leaf native calls.
abstract final class BlasNative {
  static final List<ffi.DynamicLibrary> _libs = platformBlasLibraries;

  static final bool _hasDdot = hasSymbol('cblas_ddot', _libs);
  static final bool _hasSdot = hasSymbol('cblas_sdot', _libs);
  static final bool _hasDnrm2 = hasSymbol('cblas_dnrm2', _libs);
  static final bool _hasSnrm2 = hasSymbol('cblas_snrm2', _libs);
  static final bool _hasDaxpy = hasSymbol('cblas_daxpy', _libs);
  static final bool _hasSaxpy = hasSymbol('cblas_saxpy', _libs);
  static final bool _hasDscal = hasSymbol('cblas_dscal', _libs);
  static final bool _hasSscal = hasSymbol('cblas_sscal', _libs);

  static final bool _hasDgemv = hasSymbol('cblas_dgemv', _libs);
  static final bool _hasSgemv = hasSymbol('cblas_sgemv', _libs);
  static final bool _hasDsyr2 = hasSymbol('cblas_dsyr2', _libs);
  static final bool _hasSsyr2 = hasSymbol('cblas_ssyr2', _libs);
  static final bool _hasDtrmv = hasSymbol('cblas_dtrmv', _libs);
  static final bool _hasStrmv = hasSymbol('cblas_strmv', _libs);
  static final bool _hasDtrsv = hasSymbol('cblas_dtrsv', _libs);
  static final bool _hasStrsv = hasSymbol('cblas_strsv', _libs);

  static final bool _hasDgemm = hasSymbol('cblas_dgemm', _libs);
  static final bool _hasSgemm = hasSymbol('cblas_sgemm', _libs);
  static final bool _hasDsyrk = hasSymbol('cblas_dsyrk', _libs);
  static final bool _hasSsyrk = hasSymbol('cblas_ssyrk', _libs);
  static final bool _hasDsymm = hasSymbol('cblas_dsymm', _libs);
  static final bool _hasSsymm = hasSymbol('cblas_ssymm', _libs);
  static final bool _hasDtrmm = hasSymbol('cblas_dtrmm', _libs);
  static final bool _hasStrmm = hasSymbol('cblas_strmm', _libs);
  static final bool _hasDtrsm = hasSymbol('cblas_dtrsm', _libs);
  static final bool _hasStrsm = hasSymbol('cblas_strsm', _libs);
  static final bool _hasZgemv = hasSymbol('cblas_zgemv', _libs);
  static final bool _hasZgemm = hasSymbol('cblas_zgemm', _libs);

  /// Whether native BLAS is loaded and available.
  static bool get isAvailable => _libs.isNotEmpty && _hasDgemm;
  static bool get hasZgemv => _hasZgemv;
  static bool get hasZgemm => _hasZgemm;

  // --- BLAS Level 1 ---

  static double? ddot({
    required int n,
    required Float64List x,
    required int xOffset,
    required int incX,
    required Float64List y,
    required int yOffset,
    required int incY,
  }) {
    if (n <= 0) return 0.0;
    if (!_hasDdot) return null;
    if (useDynamicLookup) {
      final fn = _dynDdot;
      if (fn == null) return null;
      final xSpan = 1 + (n - 1) * incX.abs();
      final ySpan = 1 + (n - 1) * incY.abs();
      return using((arena) {
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat64ToArena(arena, y, yOffset, ySpan);
        return fn(n, xPtr, incX, yPtr, incY);
      });
    }
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float64List.sublistView(y, yOffset);
    return _cblasDdot(n, xView.address, incX, yView.address, incY);
  }

  static double? sdot({
    required int n,
    required Float32List x,
    required int xOffset,
    required int incX,
    required Float32List y,
    required int yOffset,
    required int incY,
  }) {
    if (n <= 0) return 0.0;
    if (!_hasSdot) return null;
    if (useDynamicLookup) {
      final fn = _dynSdot;
      if (fn == null) return null;
      final xSpan = 1 + (n - 1) * incX.abs();
      final ySpan = 1 + (n - 1) * incY.abs();
      return using((arena) {
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat32ToArena(arena, y, yOffset, ySpan);
        return fn(n, xPtr, incX, yPtr, incY);
      });
    }
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float32List.sublistView(y, yOffset);
    return _cblasSdot(n, xView.address, incX, yView.address, incY);
  }

  static double? dnrm2({
    required int n,
    required Float64List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0 || incX <= 0) return 0.0;
    if (!_hasDnrm2) return null;
    if (useDynamicLookup) {
      final fn = _dynDnrm2;
      if (fn == null) return null;
      final xSpan = 1 + (n - 1) * incX.abs();
      return using((arena) {
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        return fn(n, xPtr, incX);
      });
    }
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    return _cblasDnrm2(n, xView.address, incX);
  }

  static double? snrm2({
    required int n,
    required Float32List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0 || incX <= 0) return 0.0;
    if (!_hasSnrm2) return null;
    if (useDynamicLookup) {
      final fn = _dynSnrm2;
      if (fn == null) return null;
      final xSpan = 1 + (n - 1) * incX.abs();
      return using((arena) {
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        return fn(n, xPtr, incX);
      });
    }
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    return _cblasSnrm2(n, xView.address, incX);
  }

  static bool daxpy({
    required int n,
    required double alpha,
    required Float64List x,
    required int xOffset,
    required int incX,
    required Float64List y,
    required int yOffset,
    required int incY,
  }) {
    if (n <= 0 || alpha == 0.0) return true;
    if (!_hasDaxpy) return false;
    if (useDynamicLookup) {
      final fn = _dynDaxpy;
      if (fn == null) return false;
      final xSpan = 1 + (n - 1) * incX.abs();
      final ySpan = 1 + (n - 1) * incY.abs();
      using((arena) {
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat64ToArena(arena, y, yOffset, ySpan);
        fn(n, alpha, xPtr, incX, yPtr, incY);
        copyFloat64FromArena(yPtr, y, yOffset, ySpan);
      });
      return true;
    }
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float64List.sublistView(y, yOffset);
    _cblasDaxpy(n, alpha, xView.address, incX, yView.address, incY);
    return true;
  }

  static bool saxpy({
    required int n,
    required double alpha,
    required Float32List x,
    required int xOffset,
    required int incX,
    required Float32List y,
    required int yOffset,
    required int incY,
  }) {
    if (n <= 0 || alpha == 0.0) return true;
    if (!_hasSaxpy) return false;
    if (useDynamicLookup) {
      final fn = _dynSaxpy;
      if (fn == null) return false;
      final xSpan = 1 + (n - 1) * incX.abs();
      final ySpan = 1 + (n - 1) * incY.abs();
      using((arena) {
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat32ToArena(arena, y, yOffset, ySpan);
        fn(n, alpha, xPtr, incX, yPtr, incY);
        copyFloat32FromArena(yPtr, y, yOffset, ySpan);
      });
      return true;
    }
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float32List.sublistView(y, yOffset);
    _cblasSaxpy(n, alpha, xView.address, incX, yView.address, incY);
    return true;
  }

  static bool dscal({
    required int n,
    required double alpha,
    required Float64List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0 || incX <= 0) return true;
    if (!_hasDscal) return false;
    if (useDynamicLookup) {
      final fn = _dynDscal;
      if (fn == null) return false;
      final xSpan = 1 + (n - 1) * incX.abs();
      using((arena) {
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        fn(n, alpha, xPtr, incX);
        copyFloat64FromArena(xPtr, x, xOffset, xSpan);
      });
      return true;
    }
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    _cblasDscal(n, alpha, xView.address, incX);
    return true;
  }

  static bool sscal({
    required int n,
    required double alpha,
    required Float32List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0 || incX <= 0) return true;
    if (!_hasSscal) return false;
    if (useDynamicLookup) {
      final fn = _dynSscal;
      if (fn == null) return false;
      final xSpan = 1 + (n - 1) * incX.abs();
      using((arena) {
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        fn(n, alpha, xPtr, incX);
        copyFloat32FromArena(xPtr, x, xOffset, xSpan);
      });
      return true;
    }
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    _cblasSscal(n, alpha, xView.address, incX);
    return true;
  }

  // --- BLAS Level 2 ---

  static bool dgemv({
    required int transA,
    required int m,
    required int n,
    required double alpha,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List x,
    required int xOffset,
    required int incX,
    required double beta,
    required Float64List y,
    required int yOffset,
    required int incY,
  }) {
    final lenY = (transA == cblasTrans || transA == cblasConjTrans) ? n : m;
    if (m <= 0 || n <= 0 || alpha == 0.0) {
      if (lenY > 0) {
        final startY = yOffset + (incY < 0 ? (1 - lenY) * incY : 0);
        if (beta == 0.0) {
          for (var i = 0; i < lenY; i++) {
            y[startY + i * incY] = 0.0;
          }
        } else if (beta != 1.0) {
          for (var i = 0; i < lenY; i++) {
            y[startY + i * incY] *= beta;
          }
        }
      }
      return true;
    }
    if (!_hasDgemv) return false;
    if (useDynamicLookup) {
      final fn = _dynDgemv;
      if (fn == null) return false;
      final lenX = (transA == cblasTrans || transA == cblasConjTrans) ? m : n;
      final aSpan = (m - 1) * lda + n;
      final xSpan = 1 + (lenX - 1) * incX.abs();
      final ySpan = 1 + (lenY - 1) * incY.abs();
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat64ToArena(arena, y, yOffset, ySpan);
        fn(
          cblasRowMajor,
          transA,
          m,
          n,
          alpha,
          aPtr,
          lda,
          xPtr,
          incX,
          beta,
          yPtr,
          incY,
        );
        copyFloat64FromArena(yPtr, y, yOffset, ySpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float64List.sublistView(y, yOffset);
    _cblasDgemv(
      cblasRowMajor,
      transA,
      m,
      n,
      alpha,
      aView.address,
      lda,
      xView.address,
      incX,
      beta,
      yView.address,
      incY,
    );
    return true;
  }

  static bool sgemv({
    required int transA,
    required int m,
    required int n,
    required double alpha,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List x,
    required int xOffset,
    required int incX,
    required double beta,
    required Float32List y,
    required int yOffset,
    required int incY,
  }) {
    final lenY = (transA == cblasTrans || transA == cblasConjTrans) ? n : m;
    if (m <= 0 || n <= 0 || alpha == 0.0) {
      if (lenY > 0) {
        final startY = yOffset + (incY < 0 ? (1 - lenY) * incY : 0);
        if (beta == 0.0) {
          for (var i = 0; i < lenY; i++) {
            y[startY + i * incY] = 0.0;
          }
        } else if (beta != 1.0) {
          for (var i = 0; i < lenY; i++) {
            y[startY + i * incY] *= beta;
          }
        }
      }
      return true;
    }
    if (!_hasSgemv) return false;
    if (useDynamicLookup) {
      final fn = _dynSgemv;
      if (fn == null) return false;
      final lenX = (transA == cblasTrans || transA == cblasConjTrans) ? m : n;
      final aSpan = (m - 1) * lda + n;
      final xSpan = 1 + (lenX - 1) * incX.abs();
      final ySpan = 1 + (lenY - 1) * incY.abs();
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat32ToArena(arena, y, yOffset, ySpan);
        fn(
          cblasRowMajor,
          transA,
          m,
          n,
          alpha,
          aPtr,
          lda,
          xPtr,
          incX,
          beta,
          yPtr,
          incY,
        );
        copyFloat32FromArena(yPtr, y, yOffset, ySpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float32List.sublistView(y, yOffset);
    _cblasSgemv(
      cblasRowMajor,
      transA,
      m,
      n,
      alpha,
      aView.address,
      lda,
      xView.address,
      incX,
      beta,
      yView.address,
      incY,
    );
    return true;
  }

  static bool dsyr2({
    required int uplo,
    required int n,
    required double alpha,
    required Float64List x,
    required int xOffset,
    required int incX,
    required Float64List y,
    required int yOffset,
    required int incY,
    required Float64List a,
    required int aOffset,
    required int lda,
  }) {
    if (n <= 0) return true;
    if (alpha == 0.0) {
      mirrorSymmetricDouble(a, aOffset, n, lda, uplo);
      return true;
    }
    if (!_hasDsyr2) return false;
    if (useDynamicLookup) {
      final fn = _dynDsyr2;
      if (fn == null) return false;
      final xSpan = 1 + (n - 1) * incX.abs();
      final ySpan = 1 + (n - 1) * incY.abs();
      final aSpan = (n - 1) * lda + n;
      using((arena) {
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat64ToArena(arena, y, yOffset, ySpan);
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        fn(cblasRowMajor, uplo, n, alpha, xPtr, incX, yPtr, incY, aPtr, lda);
        copyFloat64FromArena(aPtr, a, aOffset, aSpan);
      });
      mirrorSymmetricDouble(a, aOffset, n, lda, uplo);
      return true;
    }
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float64List.sublistView(y, yOffset);
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    _cblasDsyr2(
      cblasRowMajor,
      uplo,
      n,
      alpha,
      xView.address,
      incX,
      yView.address,
      incY,
      aView.address,
      lda,
    );
    mirrorSymmetricDouble(a, aOffset, n, lda, uplo);
    return true;
  }

  static bool ssyr2({
    required int uplo,
    required int n,
    required double alpha,
    required Float32List x,
    required int xOffset,
    required int incX,
    required Float32List y,
    required int yOffset,
    required int incY,
    required Float32List a,
    required int aOffset,
    required int lda,
  }) {
    if (n <= 0) return true;
    if (alpha == 0.0) {
      mirrorSymmetricFloat(a, aOffset, n, lda, uplo);
      return true;
    }
    if (!_hasSsyr2) return false;
    if (useDynamicLookup) {
      final fn = _dynSsyr2;
      if (fn == null) return false;
      final xSpan = 1 + (n - 1) * incX.abs();
      final ySpan = 1 + (n - 1) * incY.abs();
      final aSpan = (n - 1) * lda + n;
      using((arena) {
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        final yPtr = copyFloat32ToArena(arena, y, yOffset, ySpan);
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        fn(cblasRowMajor, uplo, n, alpha, xPtr, incX, yPtr, incY, aPtr, lda);
        copyFloat32FromArena(aPtr, a, aOffset, aSpan);
      });
      mirrorSymmetricFloat(a, aOffset, n, lda, uplo);
      return true;
    }
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    final yView = yOffset == 0 ? y : Float32List.sublistView(y, yOffset);
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    _cblasSsyr2(
      cblasRowMajor,
      uplo,
      n,
      alpha,
      xView.address,
      incX,
      yView.address,
      incY,
      aView.address,
      lda,
    );
    mirrorSymmetricFloat(a, aOffset, n, lda, uplo);
    return true;
  }

  static bool dtrmv({
    required int uplo,
    required int trans,
    required int diag,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0) return true;
    if (!_hasDtrmv) return false;
    if (useDynamicLookup) {
      final fn = _dynDtrmv;
      if (fn == null) return false;
      final aSpan = (n - 1) * lda + n;
      final xSpan = 1 + (n - 1) * incX.abs();
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        fn(cblasRowMajor, uplo, trans, diag, n, aPtr, lda, xPtr, incX);
        copyFloat64FromArena(xPtr, x, xOffset, xSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    _cblasDtrmv(
      cblasRowMajor,
      uplo,
      trans,
      diag,
      n,
      aView.address,
      lda,
      xView.address,
      incX,
    );
    return true;
  }

  static bool strmv({
    required int uplo,
    required int trans,
    required int diag,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0) return true;
    if (!_hasStrmv) return false;
    if (useDynamicLookup) {
      final fn = _dynStrmv;
      if (fn == null) return false;
      final aSpan = (n - 1) * lda + n;
      final xSpan = 1 + (n - 1) * incX.abs();
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        fn(cblasRowMajor, uplo, trans, diag, n, aPtr, lda, xPtr, incX);
        copyFloat32FromArena(xPtr, x, xOffset, xSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    _cblasStrmv(
      cblasRowMajor,
      uplo,
      trans,
      diag,
      n,
      aView.address,
      lda,
      xView.address,
      incX,
    );
    return true;
  }

  static bool dtrsv({
    required int uplo,
    required int trans,
    required int diag,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0) return true;
    if (!_hasDtrsv) return false;
    if (useDynamicLookup) {
      final fn = _dynDtrsv;
      if (fn == null) return false;
      final aSpan = (n - 1) * lda + n;
      final xSpan = 1 + (n - 1) * incX.abs();
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final xPtr = copyFloat64ToArena(arena, x, xOffset, xSpan);
        fn(cblasRowMajor, uplo, trans, diag, n, aPtr, lda, xPtr, incX);
        copyFloat64FromArena(xPtr, x, xOffset, xSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final xView = xOffset == 0 ? x : Float64List.sublistView(x, xOffset);
    _cblasDtrsv(
      cblasRowMajor,
      uplo,
      trans,
      diag,
      n,
      aView.address,
      lda,
      xView.address,
      incX,
    );
    return true;
  }

  static bool strsv({
    required int uplo,
    required int trans,
    required int diag,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List x,
    required int xOffset,
    required int incX,
  }) {
    if (n <= 0) return true;
    if (!_hasStrsv) return false;
    if (useDynamicLookup) {
      final fn = _dynStrsv;
      if (fn == null) return false;
      final aSpan = (n - 1) * lda + n;
      final xSpan = 1 + (n - 1) * incX.abs();
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final xPtr = copyFloat32ToArena(arena, x, xOffset, xSpan);
        fn(cblasRowMajor, uplo, trans, diag, n, aPtr, lda, xPtr, incX);
        copyFloat32FromArena(xPtr, x, xOffset, xSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final xView = xOffset == 0 ? x : Float32List.sublistView(x, xOffset);
    _cblasStrsv(
      cblasRowMajor,
      uplo,
      trans,
      diag,
      n,
      aView.address,
      lda,
      xView.address,
      incX,
    );
    return true;
  }

  // --- BLAS Level 3 ---

  static bool dgemm({
    required int transA,
    required int transB,
    required int m,
    required int n,
    required int k,
    required double alpha,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
    required double beta,
    required Float64List c,
    required int cOffset,
    required int ldc,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (k <= 0 || alpha == 0.0) {
      if (beta == 0.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          c.fillRange(cRow, cRow + n, 0.0);
        }
      } else if (beta != 1.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          for (var j = 0; j < n; j++) {
            c[cRow + j] *= beta;
          }
        }
      }
      return true;
    }
    if (!_hasDgemm) return false;
    if (useDynamicLookup) {
      final fn = _dynDgemm;
      if (fn == null) return false;
      final aRows = transA == cblasNoTrans ? m : k;
      final aCols = transA == cblasNoTrans ? k : m;
      final bRows = transB == cblasNoTrans ? k : n;
      final bCols = transB == cblasNoTrans ? n : k;
      final aSpan = (aRows - 1) * lda + aCols;
      final bSpan = (bRows - 1) * ldb + bCols;
      final cSpan = (m - 1) * ldc + n;
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat64ToArena(arena, b, bOffset, bSpan);
        final cPtr = copyFloat64ToArena(arena, c, cOffset, cSpan);
        fn(
          cblasRowMajor,
          transA,
          transB,
          m,
          n,
          k,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
          beta,
          cPtr,
          ldc,
        );
        copyFloat64FromArena(cPtr, c, cOffset, cSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float64List.sublistView(b, bOffset);
    final cView = cOffset == 0 ? c : Float64List.sublistView(c, cOffset);
    _cblasDgemm(
      cblasRowMajor,
      transA,
      transB,
      m,
      n,
      k,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
      beta,
      cView.address,
      ldc,
    );
    return true;
  }

  static bool sgemm({
    required int transA,
    required int transB,
    required int m,
    required int n,
    required int k,
    required double alpha,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
    required double beta,
    required Float32List c,
    required int cOffset,
    required int ldc,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (k <= 0 || alpha == 0.0) {
      if (beta == 0.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          c.fillRange(cRow, cRow + n, 0.0);
        }
      } else if (beta != 1.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          for (var j = 0; j < n; j++) {
            c[cRow + j] *= beta;
          }
        }
      }
      return true;
    }
    if (!_hasSgemm) return false;
    if (useDynamicLookup) {
      final fn = _dynSgemm;
      if (fn == null) return false;
      final aRows = transA == cblasNoTrans ? m : k;
      final aCols = transA == cblasNoTrans ? k : m;
      final bRows = transB == cblasNoTrans ? k : n;
      final bCols = transB == cblasNoTrans ? n : k;
      final aSpan = (aRows - 1) * lda + aCols;
      final bSpan = (bRows - 1) * ldb + bCols;
      final cSpan = (m - 1) * ldc + n;
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat32ToArena(arena, b, bOffset, bSpan);
        final cPtr = copyFloat32ToArena(arena, c, cOffset, cSpan);
        fn(
          cblasRowMajor,
          transA,
          transB,
          m,
          n,
          k,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
          beta,
          cPtr,
          ldc,
        );
        copyFloat32FromArena(cPtr, c, cOffset, cSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float32List.sublistView(b, bOffset);
    final cView = cOffset == 0 ? c : Float32List.sublistView(c, cOffset);
    _cblasSgemm(
      cblasRowMajor,
      transA,
      transB,
      m,
      n,
      k,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
      beta,
      cView.address,
      ldc,
    );
    return true;
  }

  static bool dsyrk({
    required int uplo,
    required int trans,
    required int n,
    required int k,
    required double alpha,
    required Float64List a,
    required int aOffset,
    required int lda,
    required double beta,
    required Float64List c,
    required int cOffset,
    required int ldc,
  }) {
    if (n <= 0) return true;
    if (k <= 0 || alpha == 0.0) {
      final isUpper = uplo == cblasUpper;
      for (var i = 0; i < n; i++) {
        final jStart = isUpper ? i : 0;
        final jEnd = isUpper ? n : i + 1;
        for (var j = jStart; j < jEnd; j++) {
          final cIdx = cOffset + i * ldc + j;
          c[cIdx] = (beta == 0.0 ? 0.0 : beta * c[cIdx]);
        }
      }
      mirrorSymmetricDouble(c, cOffset, n, ldc, uplo);
      return true;
    }
    if (!_hasDsyrk) return false;
    if (useDynamicLookup) {
      final fn = _dynDsyrk;
      if (fn == null) return false;
      final aRows = trans == cblasNoTrans ? n : k;
      final aCols = trans == cblasNoTrans ? k : n;
      final aSpan = (aRows - 1) * lda + aCols;
      final cSpan = (n - 1) * ldc + n;
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final cPtr = copyFloat64ToArena(arena, c, cOffset, cSpan);
        fn(cblasRowMajor, uplo, trans, n, k, alpha, aPtr, lda, beta, cPtr, ldc);
        copyFloat64FromArena(cPtr, c, cOffset, cSpan);
      });
      mirrorSymmetricDouble(c, cOffset, n, ldc, uplo);
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final cView = cOffset == 0 ? c : Float64List.sublistView(c, cOffset);
    _cblasDsyrk(
      cblasRowMajor,
      uplo,
      trans,
      n,
      k,
      alpha,
      aView.address,
      lda,
      beta,
      cView.address,
      ldc,
    );
    mirrorSymmetricDouble(c, cOffset, n, ldc, uplo);
    return true;
  }

  static bool ssyrk({
    required int uplo,
    required int trans,
    required int n,
    required int k,
    required double alpha,
    required Float32List a,
    required int aOffset,
    required int lda,
    required double beta,
    required Float32List c,
    required int cOffset,
    required int ldc,
  }) {
    if (n <= 0) return true;
    if (k <= 0 || alpha == 0.0) {
      final isUpper = uplo == cblasUpper;
      for (var i = 0; i < n; i++) {
        final jStart = isUpper ? i : 0;
        final jEnd = isUpper ? n : i + 1;
        for (var j = jStart; j < jEnd; j++) {
          final cIdx = cOffset + i * ldc + j;
          c[cIdx] = (beta == 0.0 ? 0.0 : beta * c[cIdx]);
        }
      }
      mirrorSymmetricFloat(c, cOffset, n, ldc, uplo);
      return true;
    }
    if (!_hasSsyrk) return false;
    if (useDynamicLookup) {
      final fn = _dynSsyrk;
      if (fn == null) return false;
      final aRows = trans == cblasNoTrans ? n : k;
      final aCols = trans == cblasNoTrans ? k : n;
      final aSpan = (aRows - 1) * lda + aCols;
      final cSpan = (n - 1) * ldc + n;
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final cPtr = copyFloat32ToArena(arena, c, cOffset, cSpan);
        fn(cblasRowMajor, uplo, trans, n, k, alpha, aPtr, lda, beta, cPtr, ldc);
        copyFloat32FromArena(cPtr, c, cOffset, cSpan);
      });
      mirrorSymmetricFloat(c, cOffset, n, ldc, uplo);
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final cView = cOffset == 0 ? c : Float32List.sublistView(c, cOffset);
    _cblasSsyrk(
      cblasRowMajor,
      uplo,
      trans,
      n,
      k,
      alpha,
      aView.address,
      lda,
      beta,
      cView.address,
      ldc,
    );
    mirrorSymmetricFloat(c, cOffset, n, ldc, uplo);
    return true;
  }

  static bool dsymm({
    required int side,
    required int uplo,
    required int m,
    required int n,
    required double alpha,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
    required double beta,
    required Float64List c,
    required int cOffset,
    required int ldc,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (alpha == 0.0) {
      if (beta == 0.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          c.fillRange(cRow, cRow + n, 0.0);
        }
      } else if (beta != 1.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          for (var j = 0; j < n; j++) {
            c[cRow + j] *= beta;
          }
        }
      }
      return true;
    }
    if (!_hasDsymm) return false;
    if (useDynamicLookup) {
      final fn = _dynDsymm;
      if (fn == null) return false;
      final aDim = side == cblasLeft ? m : n;
      final aSpan = (aDim - 1) * lda + aDim;
      final bSpan = (m - 1) * ldb + n;
      final cSpan = (m - 1) * ldc + n;
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat64ToArena(arena, b, bOffset, bSpan);
        final cPtr = copyFloat64ToArena(arena, c, cOffset, cSpan);
        fn(
          cblasRowMajor,
          side,
          uplo,
          m,
          n,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
          beta,
          cPtr,
          ldc,
        );
        copyFloat64FromArena(cPtr, c, cOffset, cSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float64List.sublistView(b, bOffset);
    final cView = cOffset == 0 ? c : Float64List.sublistView(c, cOffset);
    _cblasDsymm(
      cblasRowMajor,
      side,
      uplo,
      m,
      n,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
      beta,
      cView.address,
      ldc,
    );
    return true;
  }

  static bool ssymm({
    required int side,
    required int uplo,
    required int m,
    required int n,
    required double alpha,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
    required double beta,
    required Float32List c,
    required int cOffset,
    required int ldc,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (alpha == 0.0) {
      if (beta == 0.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          c.fillRange(cRow, cRow + n, 0.0);
        }
      } else if (beta != 1.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          for (var j = 0; j < n; j++) {
            c[cRow + j] *= beta;
          }
        }
      }
      return true;
    }
    if (!_hasSsymm) return false;
    if (useDynamicLookup) {
      final fn = _dynSsymm;
      if (fn == null) return false;
      final aDim = side == cblasLeft ? m : n;
      final aSpan = (aDim - 1) * lda + aDim;
      final bSpan = (m - 1) * ldb + n;
      final cSpan = (m - 1) * ldc + n;
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat32ToArena(arena, b, bOffset, bSpan);
        final cPtr = copyFloat32ToArena(arena, c, cOffset, cSpan);
        fn(
          cblasRowMajor,
          side,
          uplo,
          m,
          n,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
          beta,
          cPtr,
          ldc,
        );
        copyFloat32FromArena(cPtr, c, cOffset, cSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float32List.sublistView(b, bOffset);
    final cView = cOffset == 0 ? c : Float32List.sublistView(c, cOffset);
    _cblasSsymm(
      cblasRowMajor,
      side,
      uplo,
      m,
      n,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
      beta,
      cView.address,
      ldc,
    );
    return true;
  }

  static bool dtrmm({
    required int side,
    required int uplo,
    required int transA,
    required int diag,
    required int m,
    required int n,
    required double alpha,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (alpha == 0.0) {
      for (var i = 0; i < m; i++) {
        final bRow = bOffset + i * ldb;
        b.fillRange(bRow, bRow + n, 0.0);
      }
      return true;
    }
    if (!_hasDtrmm) return false;
    if (useDynamicLookup) {
      final fn = _dynDtrmm;
      if (fn == null) return false;
      final aDim = side == cblasLeft ? m : n;
      final aSpan = (aDim - 1) * lda + aDim;
      final bSpan = (m - 1) * ldb + n;
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat64ToArena(arena, b, bOffset, bSpan);
        fn(
          cblasRowMajor,
          side,
          uplo,
          transA,
          diag,
          m,
          n,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
        );
        copyFloat64FromArena(bPtr, b, bOffset, bSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float64List.sublistView(b, bOffset);
    _cblasDtrmm(
      cblasRowMajor,
      side,
      uplo,
      transA,
      diag,
      m,
      n,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
    );
    return true;
  }

  static bool strmm({
    required int side,
    required int uplo,
    required int transA,
    required int diag,
    required int m,
    required int n,
    required double alpha,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (alpha == 0.0) {
      for (var i = 0; i < m; i++) {
        final bRow = bOffset + i * ldb;
        b.fillRange(bRow, bRow + n, 0.0);
      }
      return true;
    }
    if (!_hasStrmm) return false;
    if (useDynamicLookup) {
      final fn = _dynStrmm;
      if (fn == null) return false;
      final aDim = side == cblasLeft ? m : n;
      final aSpan = (aDim - 1) * lda + aDim;
      final bSpan = (m - 1) * ldb + n;
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat32ToArena(arena, b, bOffset, bSpan);
        fn(
          cblasRowMajor,
          side,
          uplo,
          transA,
          diag,
          m,
          n,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
        );
        copyFloat32FromArena(bPtr, b, bOffset, bSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float32List.sublistView(b, bOffset);
    _cblasStrmm(
      cblasRowMajor,
      side,
      uplo,
      transA,
      diag,
      m,
      n,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
    );
    return true;
  }

  static bool dtrsm({
    required int side,
    required int uplo,
    required int transA,
    required int diag,
    required int m,
    required int n,
    required double alpha,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (alpha == 0.0) {
      for (var i = 0; i < m; i++) {
        final bRow = bOffset + i * ldb;
        b.fillRange(bRow, bRow + n, 0.0);
      }
      return true;
    }
    if (!_hasDtrsm) return false;
    if (useDynamicLookup) {
      final fn = _dynDtrsm;
      if (fn == null) return false;
      final aDim = side == cblasLeft ? m : n;
      final aSpan = (aDim - 1) * lda + aDim;
      final bSpan = (m - 1) * ldb + n;
      using((arena) {
        final aPtr = copyFloat64ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat64ToArena(arena, b, bOffset, bSpan);
        fn(
          cblasRowMajor,
          side,
          uplo,
          transA,
          diag,
          m,
          n,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
        );
        copyFloat64FromArena(bPtr, b, bOffset, bSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float64List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float64List.sublistView(b, bOffset);
    _cblasDtrsm(
      cblasRowMajor,
      side,
      uplo,
      transA,
      diag,
      m,
      n,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
    );
    return true;
  }

  static bool strsm({
    required int side,
    required int uplo,
    required int transA,
    required int diag,
    required int m,
    required int n,
    required double alpha,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) {
    if (m <= 0 || n <= 0) return true;
    if (alpha == 0.0) {
      for (var i = 0; i < m; i++) {
        final bRow = bOffset + i * ldb;
        b.fillRange(bRow, bRow + n, 0.0);
      }
      return true;
    }
    if (!_hasStrsm) return false;
    if (useDynamicLookup) {
      final fn = _dynStrsm;
      if (fn == null) return false;
      final aDim = side == cblasLeft ? m : n;
      final aSpan = (aDim - 1) * lda + aDim;
      final bSpan = (m - 1) * ldb + n;
      using((arena) {
        final aPtr = copyFloat32ToArena(arena, a, aOffset, aSpan);
        final bPtr = copyFloat32ToArena(arena, b, bOffset, bSpan);
        fn(
          cblasRowMajor,
          side,
          uplo,
          transA,
          diag,
          m,
          n,
          alpha,
          aPtr,
          lda,
          bPtr,
          ldb,
        );
        copyFloat32FromArena(bPtr, b, bOffset, bSpan);
      });
      return true;
    }
    final aView = aOffset == 0 ? a : Float32List.sublistView(a, aOffset);
    final bView = bOffset == 0 ? b : Float32List.sublistView(b, bOffset);
    _cblasStrsm(
      cblasRowMajor,
      side,
      uplo,
      transA,
      diag,
      m,
      n,
      alpha,
      aView.address,
      lda,
      bView.address,
      ldb,
    );
    return true;
  }

  static bool zgemv({
    required int transA,
    required int m,
    required int n,
    required Complex alpha,
    required Float64ComplexList a,
    required int aOffset,
    required int lda,
    required Float64ComplexList x,
    required int xOffset,
    required int incX,
    required Complex beta,
    required Float64ComplexList y,
    required int yOffset,
    required int incY,
  }) {
    final lenY = (transA == cblasTrans || transA == cblasConjTrans) ? n : m;
    final yData = y.data;
    final br = beta.a.toDouble();
    final bi = beta.b.toDouble();
    final betaIsZero = br == 0.0 && bi == 0.0;
    final ar = alpha.a.toDouble();
    final ai = alpha.b.toDouble();
    if (m <= 0 || n <= 0 || (ar == 0.0 && ai == 0.0)) {
      if (lenY > 0) {
        final startY = yOffset + (incY < 0 ? (1 - lenY) * incY : 0);
        if (betaIsZero) {
          for (var i = 0; i < lenY; i++) {
            final p = 2 * (startY + i * incY);
            yData[p] = 0.0;
            yData[p + 1] = 0.0;
          }
        } else if (br != 1.0 || bi != 0.0) {
          for (var i = 0; i < lenY; i++) {
            final p = 2 * (startY + i * incY);
            final yr = yData[p];
            final yi = yData[p + 1];
            yData[p] = br * yr - bi * yi;
            yData[p + 1] = br * yi + bi * yr;
          }
        }
      }
      return true;
    }
    if (!_hasZgemv) return false;
    if (betaIsZero) {
      final startY = yOffset + (incY < 0 ? (1 - lenY) * incY : 0);
      for (var i = 0; i < lenY; i++) {
        final p = 2 * (startY + i * incY);
        yData[p] = 0.0;
        yData[p + 1] = 0.0;
      }
    }
    return using((arena) {
      final alphaPtr = arena<ffi.Double>(2)
        ..[0] = ar
        ..[1] = ai;
      final betaPtr = arena<ffi.Double>(2)
        ..[0] = br
        ..[1] = bi;
      if (useDynamicLookup) {
        final fn = _dynZgemv;
        if (fn == null) return false;
        final lenX = (transA == cblasTrans || transA == cblasConjTrans) ? m : n;
        final aSpan = (m - 1) * lda + n;
        final xSpan = 1 + (lenX - 1) * incX.abs();
        final ySpan = 1 + (lenY - 1) * incY.abs();
        final aPtr = copyFloat64ToArena(arena, a.data, 2 * aOffset, 2 * aSpan);
        final xPtr = copyFloat64ToArena(arena, x.data, 2 * xOffset, 2 * xSpan);
        final yPtr = copyFloat64ToArena(arena, yData, 2 * yOffset, 2 * ySpan);
        fn(
          cblasRowMajor,
          transA,
          m,
          n,
          alphaPtr,
          aPtr,
          lda,
          xPtr,
          incX,
          betaPtr,
          yPtr,
          incY,
        );
        copyFloat64FromArena(yPtr, yData, 2 * yOffset, 2 * ySpan);
        return true;
      }
      final aData = a.data;
      final xData = x.data;
      final aView = aOffset == 0
          ? aData
          : Float64List.sublistView(aData, 2 * aOffset);
      final xView = xOffset == 0
          ? xData
          : Float64List.sublistView(xData, 2 * xOffset);
      final yView = yOffset == 0
          ? yData
          : Float64List.sublistView(yData, 2 * yOffset);
      _cblasZgemv(
        cblasRowMajor,
        transA,
        m,
        n,
        alphaPtr,
        aView.address,
        lda,
        xView.address,
        incX,
        betaPtr,
        yView.address,
        incY,
      );
      return true;
    });
  }

  static bool zgemm({
    required int transA,
    required int transB,
    required int m,
    required int n,
    required int k,
    required Complex alpha,
    required Float64ComplexList a,
    required int aOffset,
    required int lda,
    required Float64ComplexList b,
    required int bOffset,
    required int ldb,
    required Complex beta,
    required Float64ComplexList c,
    required int cOffset,
    required int ldc,
  }) {
    if (m <= 0 || n <= 0) return true;
    final cData = c.data;
    final ar = alpha.a.toDouble();
    final ai = alpha.b.toDouble();
    final br = beta.a.toDouble();
    final bi = beta.b.toDouble();
    final betaIsZero = br == 0.0 && bi == 0.0;
    if (k <= 0 || (ar == 0.0 && ai == 0.0)) {
      if (betaIsZero) {
        for (var i = 0; i < m; i++) {
          final cRow = 2 * (cOffset + i * ldc);
          cData.fillRange(cRow, cRow + 2 * n, 0.0);
        }
      } else if (br != 1.0 || bi != 0.0) {
        for (var i = 0; i < m; i++) {
          final cRow = cOffset + i * ldc;
          for (var j = 0; j < n; j++) {
            final p = 2 * (cRow + j);
            final cr = cData[p];
            final ci = cData[p + 1];
            cData[p] = br * cr - bi * ci;
            cData[p + 1] = br * ci + bi * cr;
          }
        }
      }
      return true;
    }
    if (!_hasZgemm) return false;
    if (betaIsZero) {
      for (var i = 0; i < m; i++) {
        final cRow = 2 * (cOffset + i * ldc);
        cData.fillRange(cRow, cRow + 2 * n, 0.0);
      }
    }
    return using((arena) {
      final alphaPtr = arena<ffi.Double>(2)
        ..[0] = ar
        ..[1] = ai;
      final betaPtr = arena<ffi.Double>(2)
        ..[0] = br
        ..[1] = bi;
      if (useDynamicLookup) {
        final fn = _dynZgemm;
        if (fn == null) return false;
        final aRows = transA == cblasNoTrans ? m : k;
        final aCols = transA == cblasNoTrans ? k : m;
        final bRows = transB == cblasNoTrans ? k : n;
        final bCols = transB == cblasNoTrans ? n : k;
        final aSpan = (aRows - 1) * lda + aCols;
        final bSpan = (bRows - 1) * ldb + bCols;
        final cSpan = (m - 1) * ldc + n;
        final aPtr = copyFloat64ToArena(arena, a.data, 2 * aOffset, 2 * aSpan);
        final bPtr = copyFloat64ToArena(arena, b.data, 2 * bOffset, 2 * bSpan);
        final cPtr = copyFloat64ToArena(arena, cData, 2 * cOffset, 2 * cSpan);
        fn(
          cblasRowMajor,
          transA,
          transB,
          m,
          n,
          k,
          alphaPtr,
          aPtr,
          lda,
          bPtr,
          ldb,
          betaPtr,
          cPtr,
          ldc,
        );
        copyFloat64FromArena(cPtr, cData, 2 * cOffset, 2 * cSpan);
        return true;
      }
      final aData = a.data;
      final bData = b.data;
      final aView = aOffset == 0
          ? aData
          : Float64List.sublistView(aData, 2 * aOffset);
      final bView = bOffset == 0
          ? bData
          : Float64List.sublistView(bData, 2 * bOffset);
      final cView = cOffset == 0
          ? cData
          : Float64List.sublistView(cData, 2 * cOffset);
      _cblasZgemm(
        cblasRowMajor,
        transA,
        transB,
        m,
        n,
        k,
        alphaPtr,
        aView.address,
        lda,
        bView.address,
        ldb,
        betaPtr,
        cView.address,
        ldc,
      );
      return true;
    });
  }

  // --- Cached DynamicLibrary Lookup Closures (Windows) ---

  static final _dynDdot = lookupSymbol<ffi.NativeFunction<_CblasDdotNative>>(
    'cblas_ddot',
    _libs,
  )?.asFunction<_CblasDdotDart>(isLeaf: true);
  static final _dynSdot = lookupSymbol<ffi.NativeFunction<_CblasSdotNative>>(
    'cblas_sdot',
    _libs,
  )?.asFunction<_CblasSdotDart>(isLeaf: true);
  static final _dynDnrm2 = lookupSymbol<ffi.NativeFunction<_CblasDnrm2Native>>(
    'cblas_dnrm2',
    _libs,
  )?.asFunction<_CblasDnrm2Dart>(isLeaf: true);
  static final _dynSnrm2 = lookupSymbol<ffi.NativeFunction<_CblasSnrm2Native>>(
    'cblas_snrm2',
    _libs,
  )?.asFunction<_CblasSnrm2Dart>(isLeaf: true);
  static final _dynDaxpy = lookupSymbol<ffi.NativeFunction<_CblasDaxpyNative>>(
    'cblas_daxpy',
    _libs,
  )?.asFunction<_CblasDaxpyDart>(isLeaf: true);
  static final _dynSaxpy = lookupSymbol<ffi.NativeFunction<_CblasSaxpyNative>>(
    'cblas_saxpy',
    _libs,
  )?.asFunction<_CblasSaxpyDart>(isLeaf: true);
  static final _dynDscal = lookupSymbol<ffi.NativeFunction<_CblasDscalNative>>(
    'cblas_dscal',
    _libs,
  )?.asFunction<_CblasDscalDart>(isLeaf: true);
  static final _dynSscal = lookupSymbol<ffi.NativeFunction<_CblasSscalNative>>(
    'cblas_sscal',
    _libs,
  )?.asFunction<_CblasSscalDart>(isLeaf: true);
  static final _dynDgemv = lookupSymbol<ffi.NativeFunction<_CblasDgemvNative>>(
    'cblas_dgemv',
    _libs,
  )?.asFunction<_CblasDgemvDart>(isLeaf: true);
  static final _dynSgemv = lookupSymbol<ffi.NativeFunction<_CblasSgemvNative>>(
    'cblas_sgemv',
    _libs,
  )?.asFunction<_CblasSgemvDart>(isLeaf: true);
  static final _dynDsyr2 = lookupSymbol<ffi.NativeFunction<_CblasDsyr2Native>>(
    'cblas_dsyr2',
    _libs,
  )?.asFunction<_CblasDsyr2Dart>(isLeaf: true);
  static final _dynSsyr2 = lookupSymbol<ffi.NativeFunction<_CblasSsyr2Native>>(
    'cblas_ssyr2',
    _libs,
  )?.asFunction<_CblasSsyr2Dart>(isLeaf: true);
  static final _dynDtrmv = lookupSymbol<ffi.NativeFunction<_CblasDtrmvNative>>(
    'cblas_dtrmv',
    _libs,
  )?.asFunction<_CblasDtrmvDart>(isLeaf: true);
  static final _dynStrmv = lookupSymbol<ffi.NativeFunction<_CblasStrmvNative>>(
    'cblas_strmv',
    _libs,
  )?.asFunction<_CblasStrmvDart>(isLeaf: true);
  static final _dynDtrsv = lookupSymbol<ffi.NativeFunction<_CblasDtrsvNative>>(
    'cblas_dtrsv',
    _libs,
  )?.asFunction<_CblasDtrsvDart>(isLeaf: true);
  static final _dynStrsv = lookupSymbol<ffi.NativeFunction<_CblasStrsvNative>>(
    'cblas_strsv',
    _libs,
  )?.asFunction<_CblasStrsvDart>(isLeaf: true);
  static final _dynDgemm = lookupSymbol<ffi.NativeFunction<_CblasDgemmNative>>(
    'cblas_dgemm',
    _libs,
  )?.asFunction<_CblasDgemmDart>(isLeaf: true);
  static final _dynSgemm = lookupSymbol<ffi.NativeFunction<_CblasSgemmNative>>(
    'cblas_sgemm',
    _libs,
  )?.asFunction<_CblasSgemmDart>(isLeaf: true);
  static final _dynDsyrk = lookupSymbol<ffi.NativeFunction<_CblasDsyrkNative>>(
    'cblas_dsyrk',
    _libs,
  )?.asFunction<_CblasDsyrkDart>(isLeaf: true);
  static final _dynSsyrk = lookupSymbol<ffi.NativeFunction<_CblasSsyrkNative>>(
    'cblas_ssyrk',
    _libs,
  )?.asFunction<_CblasSsyrkDart>(isLeaf: true);
  static final _dynDsymm = lookupSymbol<ffi.NativeFunction<_CblasDsymmNative>>(
    'cblas_dsymm',
    _libs,
  )?.asFunction<_CblasDsymmDart>(isLeaf: true);
  static final _dynSsymm = lookupSymbol<ffi.NativeFunction<_CblasSsymmNative>>(
    'cblas_ssymm',
    _libs,
  )?.asFunction<_CblasSsymmDart>(isLeaf: true);
  static final _dynDtrmm = lookupSymbol<ffi.NativeFunction<_CblasDtrmmNative>>(
    'cblas_dtrmm',
    _libs,
  )?.asFunction<_CblasDtrmmDart>(isLeaf: true);
  static final _dynStrmm = lookupSymbol<ffi.NativeFunction<_CblasStrmmNative>>(
    'cblas_strmm',
    _libs,
  )?.asFunction<_CblasStrmmDart>(isLeaf: true);
  static final _dynDtrsm = lookupSymbol<ffi.NativeFunction<_CblasDtrsmNative>>(
    'cblas_dtrsm',
    _libs,
  )?.asFunction<_CblasDtrsmDart>(isLeaf: true);
  static final _dynStrsm = lookupSymbol<ffi.NativeFunction<_CblasStrsmNative>>(
    'cblas_strsm',
    _libs,
  )?.asFunction<_CblasStrsmDart>(isLeaf: true);
  static final _dynZgemv = lookupSymbol<ffi.NativeFunction<_CblasZgemvNative>>(
    'cblas_zgemv',
    _libs,
  )?.asFunction<_CblasZgemvDart>(isLeaf: true);
  static final _dynZgemm = lookupSymbol<ffi.NativeFunction<_CblasZgemmNative>>(
    'cblas_zgemm',
    _libs,
  )?.asFunction<_CblasZgemmDart>(isLeaf: true);
}

// --- CBLAS Typedefs for Dynamic Lookup ---

typedef _CblasDdotNative = ffi.Double Function(
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDdotDart = double Function(
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSdotNative = ffi.Float Function(
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSdotDart = double Function(
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDnrm2Native = ffi.Double Function(
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDnrm2Dart = double Function(int, ffi.Pointer<ffi.Double>, int);

typedef _CblasSnrm2Native = ffi.Float Function(
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSnrm2Dart = double Function(int, ffi.Pointer<ffi.Float>, int);

typedef _CblasDaxpyNative = ffi.Void Function(
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDaxpyDart = void Function(
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSaxpyNative = ffi.Void Function(
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSaxpyDart = void Function(
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDscalNative = ffi.Void Function(
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDscalDart = void Function(
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSscalNative = ffi.Void Function(
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSscalDart = void Function(
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDgemvNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDgemvDart = void Function(
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSgemvNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSgemvDart = void Function(
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDsyr2Native = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDsyr2Dart = void Function(
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSsyr2Native = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSsyr2Dart = void Function(
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDtrmvNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDtrmvDart = void Function(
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

typedef _CblasStrmvNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasStrmvDart = void Function(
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

typedef _CblasDtrsvNative = _CblasDtrmvNative;
typedef _CblasDtrsvDart = _CblasDtrmvDart;
typedef _CblasStrsvNative = _CblasStrmvNative;
typedef _CblasStrsvDart = _CblasStrmvDart;

typedef _CblasDgemmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDgemmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSgemmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSgemmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDsyrkNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDsyrkDart = void Function(
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSsyrkNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSsyrkDart = void Function(
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDsymmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDsymmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasSsymmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasSsymmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDtrmmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Double,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasDtrmmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasStrmmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Float,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
  ffi.Pointer<ffi.Float>,
  ffi.Int32,
);
typedef _CblasStrmmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  int,
  int,
  double,
  ffi.Pointer<ffi.Float>,
  int,
  ffi.Pointer<ffi.Float>,
  int,
);

typedef _CblasDtrsmNative = _CblasDtrmmNative;
typedef _CblasDtrsmDart = _CblasDtrmmDart;
typedef _CblasStrsmNative = _CblasStrmmNative;
typedef _CblasStrsmDart = _CblasStrmmDart;

typedef _CblasZgemvNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasZgemvDart = void Function(
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
);

typedef _CblasZgemmNative = ffi.Void Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
);
typedef _CblasZgemmDart = void Function(
  int,
  int,
  int,
  int,
  int,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
);

// --- CBLAS Native FFI Declarations ---

@ffi.Native<_CblasDdotNative>(symbol: 'cblas_ddot', isLeaf: true)
external double _cblasDdot(
  int n,
  ffi.Pointer<ffi.Double> x,
  int incX,
  ffi.Pointer<ffi.Double> y,
  int incY,
);

@ffi.Native<_CblasSdotNative>(symbol: 'cblas_sdot', isLeaf: true)
external double _cblasSdot(
  int n,
  ffi.Pointer<ffi.Float> x,
  int incX,
  ffi.Pointer<ffi.Float> y,
  int incY,
);

@ffi.Native<_CblasDnrm2Native>(symbol: 'cblas_dnrm2', isLeaf: true)
external double _cblasDnrm2(int n, ffi.Pointer<ffi.Double> x, int incX);

@ffi.Native<_CblasSnrm2Native>(symbol: 'cblas_snrm2', isLeaf: true)
external double _cblasSnrm2(int n, ffi.Pointer<ffi.Float> x, int incX);

@ffi.Native<_CblasDaxpyNative>(symbol: 'cblas_daxpy', isLeaf: true)
external void _cblasDaxpy(
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> x,
  int incX,
  ffi.Pointer<ffi.Double> y,
  int incY,
);

@ffi.Native<_CblasSaxpyNative>(symbol: 'cblas_saxpy', isLeaf: true)
external void _cblasSaxpy(
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> x,
  int incX,
  ffi.Pointer<ffi.Float> y,
  int incY,
);

@ffi.Native<_CblasDscalNative>(symbol: 'cblas_dscal', isLeaf: true)
external void _cblasDscal(
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> x,
  int incX,
);

@ffi.Native<_CblasSscalNative>(symbol: 'cblas_sscal', isLeaf: true)
external void _cblasSscal(
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> x,
  int incX,
);

@ffi.Native<_CblasDgemvNative>(symbol: 'cblas_dgemv', isLeaf: true)
external void _cblasDgemv(
  int layout,
  int transA,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> x,
  int incX,
  double beta,
  ffi.Pointer<ffi.Double> y,
  int incY,
);

@ffi.Native<_CblasSgemvNative>(symbol: 'cblas_sgemv', isLeaf: true)
external void _cblasSgemv(
  int layout,
  int transA,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> x,
  int incX,
  double beta,
  ffi.Pointer<ffi.Float> y,
  int incY,
);

@ffi.Native<_CblasDsyr2Native>(symbol: 'cblas_dsyr2', isLeaf: true)
external void _cblasDsyr2(
  int layout,
  int uplo,
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> x,
  int incX,
  ffi.Pointer<ffi.Double> y,
  int incY,
  ffi.Pointer<ffi.Double> a,
  int lda,
);

@ffi.Native<_CblasSsyr2Native>(symbol: 'cblas_ssyr2', isLeaf: true)
external void _cblasSsyr2(
  int layout,
  int uplo,
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> x,
  int incX,
  ffi.Pointer<ffi.Float> y,
  int incY,
  ffi.Pointer<ffi.Float> a,
  int lda,
);

@ffi.Native<_CblasDtrmvNative>(symbol: 'cblas_dtrmv', isLeaf: true)
external void _cblasDtrmv(
  int layout,
  int uplo,
  int trans,
  int diag,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> x,
  int incX,
);

@ffi.Native<_CblasStrmvNative>(symbol: 'cblas_strmv', isLeaf: true)
external void _cblasStrmv(
  int layout,
  int uplo,
  int trans,
  int diag,
  int n,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> x,
  int incX,
);

@ffi.Native<_CblasDgemmNative>(symbol: 'cblas_dgemm', isLeaf: true)
external void _cblasDgemm(
  int layout,
  int transA,
  int transB,
  int m,
  int n,
  int k,
  double alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> b,
  int ldb,
  double beta,
  ffi.Pointer<ffi.Double> c,
  int ldc,
);

@ffi.Native<_CblasSgemmNative>(symbol: 'cblas_sgemm', isLeaf: true)
external void _cblasSgemm(
  int layout,
  int transA,
  int transB,
  int m,
  int n,
  int k,
  double alpha,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> b,
  int ldb,
  double beta,
  ffi.Pointer<ffi.Float> c,
  int ldc,
);

@ffi.Native<_CblasDsyrkNative>(symbol: 'cblas_dsyrk', isLeaf: true)
external void _cblasDsyrk(
  int layout,
  int uplo,
  int trans,
  int n,
  int k,
  double alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  double beta,
  ffi.Pointer<ffi.Double> c,
  int ldc,
);

@ffi.Native<_CblasSsyrkNative>(symbol: 'cblas_ssyrk', isLeaf: true)
external void _cblasSsyrk(
  int layout,
  int uplo,
  int trans,
  int n,
  int k,
  double alpha,
  ffi.Pointer<ffi.Float> a,
  int lda,
  double beta,
  ffi.Pointer<ffi.Float> c,
  int ldc,
);

@ffi.Native<_CblasDsymmNative>(symbol: 'cblas_dsymm', isLeaf: true)
external void _cblasDsymm(
  int layout,
  int side,
  int uplo,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> b,
  int ldb,
  double beta,
  ffi.Pointer<ffi.Double> c,
  int ldc,
);

@ffi.Native<_CblasSsymmNative>(symbol: 'cblas_ssymm', isLeaf: true)
external void _cblasSsymm(
  int layout,
  int side,
  int uplo,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> b,
  int ldb,
  double beta,
  ffi.Pointer<ffi.Float> c,
  int ldc,
);

@ffi.Native<_CblasDtrmmNative>(symbol: 'cblas_dtrmm', isLeaf: true)
external void _cblasDtrmm(
  int layout,
  int side,
  int uplo,
  int transA,
  int diag,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> b,
  int ldb,
);

@ffi.Native<_CblasStrmmNative>(symbol: 'cblas_strmm', isLeaf: true)
external void _cblasStrmm(
  int layout,
  int side,
  int uplo,
  int transA,
  int diag,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> b,
  int ldb,
);

@ffi.Native<_CblasDtrsvNative>(symbol: 'cblas_dtrsv', isLeaf: true)
external void _cblasDtrsv(
  int layout,
  int uplo,
  int trans,
  int diag,
  int n,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> x,
  int incX,
);

@ffi.Native<_CblasStrsvNative>(symbol: 'cblas_strsv', isLeaf: true)
external void _cblasStrsv(
  int layout,
  int uplo,
  int trans,
  int diag,
  int n,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> x,
  int incX,
);

@ffi.Native<_CblasDtrsmNative>(symbol: 'cblas_dtrsm', isLeaf: true)
external void _cblasDtrsm(
  int layout,
  int side,
  int uplo,
  int transA,
  int diag,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> b,
  int ldb,
);

@ffi.Native<_CblasStrsmNative>(symbol: 'cblas_strsm', isLeaf: true)
external void _cblasStrsm(
  int layout,
  int side,
  int uplo,
  int transA,
  int diag,
  int m,
  int n,
  double alpha,
  ffi.Pointer<ffi.Float> a,
  int lda,
  ffi.Pointer<ffi.Float> b,
  int ldb,
);

@ffi.Native<_CblasZgemvNative>(symbol: 'cblas_zgemv', isLeaf: true)
external void _cblasZgemv(
  int layout,
  int transA,
  int m,
  int n,
  ffi.Pointer<ffi.Double> alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> x,
  int incX,
  ffi.Pointer<ffi.Double> beta,
  ffi.Pointer<ffi.Double> y,
  int incY,
);

@ffi.Native<_CblasZgemmNative>(symbol: 'cblas_zgemm', isLeaf: true)
external void _cblasZgemm(
  int layout,
  int transA,
  int transB,
  int m,
  int n,
  int k,
  ffi.Pointer<ffi.Double> alpha,
  ffi.Pointer<ffi.Double> a,
  int lda,
  ffi.Pointer<ffi.Double> b,
  int ldb,
  ffi.Pointer<ffi.Double> beta,
  ffi.Pointer<ffi.Double> c,
  int ldc,
);
