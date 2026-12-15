import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../type/types/complex.dart';
import '../utils/dispatcher.dart';
import 'blas_dart.dart';
import 'blas_stub.dart' if (dart.library.ffi) 'blas_native.dart';
import 'blas_validation.dart';
import 'cblas_constants.dart';

/// Matrix transposition option for [Blas] operations.
enum BlasTranspose {
  /// No transposition (`A`).
  none(cblasNoTrans),

  /// Matrix transpose (`A^T`).
  transpose(cblasTrans),

  /// Conjugate transpose (`A^H`).
  conjugateTranspose(cblasConjTrans);

  new(this.cblasValue);

  /// Underlying CBLAS integer constant value.
  final int cblasValue;
}

/// Triangular matrix storage part for [Blas] and LAPACK operations.
enum MatrixTriangle {
  /// Upper triangular part.
  upper(cblasUpper),

  /// Lower triangular part.
  lower(cblasLower);

  new(this.cblasValue);

  /// Underlying CBLAS integer constant value.
  final int cblasValue;
}

/// Diagonal assumption for triangular [Blas] operations.
enum MatrixDiagonal {
  /// General (non-unit) diagonal entries stored in the matrix.
  nonUnit(cblasNonUnit),

  /// Unit diagonal (all diagonal entries assumed equal to 1).
  unit(cblasUnit);

  new(this.cblasValue);

  /// Underlying CBLAS integer constant value.
  final int cblasValue;
}

/// Side on which a symmetric or triangular matrix multiplies in Level-3 [Blas].
enum BlasSide {
  /// Multiply on the left (`A * X` or `op(A) * X = alpha * B`).
  left(cblasLeft),

  /// Multiply on the right (`X * A` or `X * op(A) = alpha * B`).
  right(cblasRight);

  new(this.cblasValue);

  /// Underlying CBLAS integer constant value.
  final int cblasValue;
}

/// Basic Linear Algebra Subprograms (BLAS) covering vector-vector (Level 1),
/// matrix-vector (Level 2), and matrix-matrix (Level 3) routines.
///
/// Automatically dispatches between native CBLAS (via FFI) and optimized pure
/// Dart implementations depending on acceleration mode.
abstract final class Blas {
  /// Whether native CBLAS acceleration is available on the current platform.
  static bool get isAvailable => BlasNative.isAvailable;

  // --- BLAS Level 1: Vector-Vector Operations ---

  /// Computes dot product of two [Float64List] vectors: `x · y`.
  static double ddot({
    required int n,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
    required Float64List y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, n, yOffset, incY, 'y');
    return executeAccelerated(
      feature: 'BLAS',
      operation: 'ddot',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.ddot(
        n: n,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.ddot(
        n: n,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Computes dot product of two [Float32List] vectors: `x · y`.
  static double sdot({
    required int n,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
    required Float32List y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, n, yOffset, incY, 'y');
    return executeAccelerated(
      feature: 'BLAS',
      operation: 'sdot',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.sdot(
        n: n,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.sdot(
        n: n,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Computes Euclidean norm of [Float64List] vector: `||x||_2`.
  ///
  /// Throws [ArgumentError] if [incX] is `0`. Conforming to CBLAS
  /// specification, negative strides ([incX] < 0) return `0.0`.
  static double dnrm2({
    required int n,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAccelerated(
      feature: 'BLAS',
      operation: 'dnrm2',
      isAvailable: isAvailable,
      accelerate: () =>
          BlasNative.dnrm2(n: n, x: x, xOffset: xOffset, incX: incX),
      fallback: () => BlasDart.dnrm2(n: n, x: x, xOffset: xOffset, incX: incX),
    );
  }

  /// Computes Euclidean norm of [Float32List] vector: `||x||_2`.
  ///
  /// Throws [ArgumentError] if [incX] is `0`. Conforming to CBLAS
  /// specification, negative strides ([incX] < 0) return `0.0`.
  static double snrm2({
    required int n,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAccelerated(
      feature: 'BLAS',
      operation: 'snrm2',
      isAvailable: isAvailable,
      accelerate: () =>
          BlasNative.snrm2(n: n, x: x, xOffset: xOffset, incX: incX),
      fallback: () => BlasDart.snrm2(n: n, x: x, xOffset: xOffset, incX: incX),
    );
  }

  /// Computes `y := alpha * x + y` for [Float64List] vectors.
  static bool daxpy({
    required int n,
    required double alpha,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
    required Float64List y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, n, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'daxpy',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.daxpy(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.daxpy(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Computes `y := alpha * x + y` for [Float32List] vectors.
  static bool saxpy({
    required int n,
    required double alpha,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
    required Float32List y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, n, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'saxpy',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.saxpy(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.saxpy(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Scales [Float64List] vector: `x := alpha * x`.
  ///
  /// Throws [ArgumentError] if [incX] is `0`. Conforming to CBLAS
  /// specification, negative strides ([incX] < 0) are a no-op.
  static bool dscal({
    required int n,
    required double alpha,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dscal',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dscal(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
      fallback: () => BlasDart.dscal(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
    );
  }

  /// Scales [Float32List] vector: `x := alpha * x`.
  ///
  /// Throws [ArgumentError] if [incX] is `0`. Conforming to CBLAS
  /// specification, negative strides ([incX] < 0) are a no-op.
  static bool sscal({
    required int n,
    required double alpha,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'sscal',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.sscal(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
      fallback: () => BlasDart.sscal(
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
    );
  }

  // --- BLAS Level 2: Matrix-Vector Operations ---

  /// Computes matrix-vector product `y := alpha * op(A) * x + beta * y` for
  /// [Float64List].
  static bool dgemv({
    BlasTranspose transA = BlasTranspose.none,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
    double beta = 0.0,
    required Float64List y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    final isTransA = transA != BlasTranspose.none;
    final lenY = isTransA ? n : m;
    final lenX = isTransA ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, lenX, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, lenY, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dgemv',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dgemv(
        transA: transA.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
        beta: beta,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.dgemv(
        transA: transA.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
        beta: beta,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Computes matrix-vector product `y := alpha * op(A) * x + beta * y` for
  /// [Float32List].
  static bool sgemv({
    BlasTranspose transA = BlasTranspose.none,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
    double beta = 0.0,
    required Float32List y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    final isTransA = transA != BlasTranspose.none;
    final lenY = isTransA ? n : m;
    final lenX = isTransA ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, lenX, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, lenY, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'sgemv',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.sgemv(
        transA: transA.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
        beta: beta,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.sgemv(
        transA: transA.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
        beta: beta,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Performs symmetric rank-2 update `A := alpha * x * y^T + alpha * y * x^T + A`
  /// for [Float64List] and mirrors the updated triangle across the diagonal.
  static bool dsyr2({
    MatrixTriangle uplo = MatrixTriangle.upper,
    required int n,
    required double alpha,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
    required Float64List y,
    int yOffset = 0,
    int incY = 1,
    required Float64List a,
    int aOffset = 0,
    required int lda,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, n, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dsyr2',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dsyr2(
        uplo: uplo.cblasValue,
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
        a: a,
        aOffset: aOffset,
        lda: lda,
      ),
      fallback: () => BlasDart.dsyr2(
        uplo: uplo.cblasValue,
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
        a: a,
        aOffset: aOffset,
        lda: lda,
      ),
    );
  }

  /// Performs symmetric rank-2 update `A := alpha * x * y^T + alpha * y * x^T + A`
  /// for [Float32List] and mirrors the updated triangle across the diagonal.
  static bool ssyr2({
    MatrixTriangle uplo = MatrixTriangle.upper,
    required int n,
    required double alpha,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
    required Float32List y,
    int yOffset = 0,
    int incY = 1,
    required Float32List a,
    int aOffset = 0,
    required int lda,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, n, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'ssyr2',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.ssyr2(
        uplo: uplo.cblasValue,
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
        a: a,
        aOffset: aOffset,
        lda: lda,
      ),
      fallback: () => BlasDart.ssyr2(
        uplo: uplo.cblasValue,
        n: n,
        alpha: alpha,
        x: x,
        xOffset: xOffset,
        incX: incX,
        y: y,
        yOffset: yOffset,
        incY: incY,
        a: a,
        aOffset: aOffset,
        lda: lda,
      ),
    );
  }

  /// Computes triangular matrix-vector multiplication `x := op(A) * x` for
  /// [Float64List].
  static bool dtrmv({
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose trans = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dtrmv',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dtrmv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
      fallback: () => BlasDart.dtrmv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
    );
  }

  /// Computes triangular matrix-vector multiplication `x := op(A) * x` for
  /// [Float32List].
  static bool strmv({
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose trans = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int n,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'strmv',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.strmv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
      fallback: () => BlasDart.strmv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
    );
  }

  /// Solves the triangular linear system `op(A) * x = b` in-place for
  /// [Float64List].
  static bool dtrsv({
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose trans = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int n,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dtrsv',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dtrsv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
      fallback: () => BlasDart.dtrsv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
    );
  }

  /// Solves the triangular linear system `op(A) * x = b` in-place for
  /// [Float32List].
  static bool strsv({
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose trans = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int n,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List x,
    int xOffset = 0,
    int incX = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, n, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, n, xOffset, incX, 'x');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'strsv',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.strsv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
      fallback: () => BlasDart.strsv(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        diag: diag.cblasValue,
        n: n,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
      ),
    );
  }

  // --- BLAS Level 3: Matrix-Matrix Operations ---

  /// Computes general matrix multiplication `C := alpha * op(A) * op(B) + beta * C`
  /// for [Float64List].
  static bool dgemm({
    BlasTranspose transA = BlasTranspose.none,
    BlasTranspose transB = BlasTranspose.none,
    required int m,
    required int n,
    required int k,
    double alpha = 1.0,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List b,
    int bOffset = 0,
    required int ldb,
    double beta = 0.0,
    required Float64List c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aCols = transA == BlasTranspose.none ? k : m;
    final aRows = transA == BlasTranspose.none ? m : k;
    final bCols = transB == BlasTranspose.none ? n : k;
    final bRows = transB == BlasTranspose.none ? k : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aCols);
    checkBlasMatrixLeadingDim(ldb, 'ldb', bCols);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aRows, aCols, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, bRows, bCols, bOffset, ldb, 'b');
    checkBlasMatrixBounds(c.length, m, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dgemm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dgemm(
        transA: transA.cblasValue,
        transB: transB.cblasValue,
        m: m,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.dgemm(
        transA: transA.cblasValue,
        transB: transB.cblasValue,
        m: m,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }

  /// Computes general matrix multiplication `C := alpha * op(A) * op(B) + beta * C`
  /// for [Float32List].
  static bool sgemm({
    BlasTranspose transA = BlasTranspose.none,
    BlasTranspose transB = BlasTranspose.none,
    required int m,
    required int n,
    required int k,
    double alpha = 1.0,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List b,
    int bOffset = 0,
    required int ldb,
    double beta = 0.0,
    required Float32List c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aCols = transA == BlasTranspose.none ? k : m;
    final aRows = transA == BlasTranspose.none ? m : k;
    final bCols = transB == BlasTranspose.none ? n : k;
    final bRows = transB == BlasTranspose.none ? k : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aCols);
    checkBlasMatrixLeadingDim(ldb, 'ldb', bCols);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aRows, aCols, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, bRows, bCols, bOffset, ldb, 'b');
    checkBlasMatrixBounds(c.length, m, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'sgemm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.sgemm(
        transA: transA.cblasValue,
        transB: transB.cblasValue,
        m: m,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.sgemm(
        transA: transA.cblasValue,
        transB: transB.cblasValue,
        m: m,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }

  /// Performs symmetric rank-k update `C := alpha * A * A^T + beta * C`
  /// or `C := alpha * A^T * A + beta * C` for [Float64List] and mirrors the
  /// updated triangle across the diagonal.
  static bool dsyrk({
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose trans = BlasTranspose.none,
    required int n,
    required int k,
    double alpha = 1.0,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    double beta = 0.0,
    required Float64List c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aCols = trans == BlasTranspose.none ? k : n;
    final aRows = trans == BlasTranspose.none ? n : k;
    checkBlasMatrixLeadingDim(lda, 'lda', aCols);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aRows, aCols, aOffset, lda, 'a');
    checkBlasMatrixBounds(c.length, n, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dsyrk',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dsyrk(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.dsyrk(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }

  /// Performs symmetric rank-k update `C := alpha * A * A^T + beta * C`
  /// or `C := alpha * A^T * A + beta * C` for [Float32List] and mirrors the
  /// updated triangle across the diagonal.
  static bool ssyrk({
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose trans = BlasTranspose.none,
    required int n,
    required int k,
    double alpha = 1.0,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    double beta = 0.0,
    required Float32List c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aCols = trans == BlasTranspose.none ? k : n;
    final aRows = trans == BlasTranspose.none ? n : k;
    checkBlasMatrixLeadingDim(lda, 'lda', aCols);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aRows, aCols, aOffset, lda, 'a');
    checkBlasMatrixBounds(c.length, n, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'ssyrk',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.ssyrk(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.ssyrk(
        uplo: uplo.cblasValue,
        trans: trans.cblasValue,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }

  /// Computes symmetric matrix multiplication `C := alpha * A * B + beta * C`
  /// or `C := alpha * B * A + beta * C` for [Float64List].
  static bool dsymm({
    BlasSide side = BlasSide.left,
    MatrixTriangle uplo = MatrixTriangle.upper,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List b,
    int bOffset = 0,
    required int ldb,
    double beta = 0.0,
    required Float64List c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aDim = side == BlasSide.left ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aDim);
    checkBlasMatrixLeadingDim(ldb, 'ldb', n);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aDim, aDim, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, m, n, bOffset, ldb, 'b');
    checkBlasMatrixBounds(c.length, m, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dsymm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dsymm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.dsymm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }

  /// Computes symmetric matrix multiplication `C := alpha * A * B + beta * C`
  /// or `C := alpha * B * A + beta * C` for [Float32List].
  static bool ssymm({
    BlasSide side = BlasSide.left,
    MatrixTriangle uplo = MatrixTriangle.upper,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List b,
    int bOffset = 0,
    required int ldb,
    double beta = 0.0,
    required Float32List c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aDim = side == BlasSide.left ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aDim);
    checkBlasMatrixLeadingDim(ldb, 'ldb', n);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aDim, aDim, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, m, n, bOffset, ldb, 'b');
    checkBlasMatrixBounds(c.length, m, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'ssymm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.ssymm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.ssymm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }

  /// Computes triangular matrix-matrix multiplication `B := alpha * op(A) * B`
  /// or `B := alpha * B * op(A)` in-place for [Float64List].
  static bool dtrmm({
    BlasSide side = BlasSide.left,
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose transA = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List b,
    int bOffset = 0,
    required int ldb,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    final aDim = side == BlasSide.left ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aDim);
    checkBlasMatrixLeadingDim(ldb, 'ldb', n);
    checkBlasMatrixBounds(a.length, aDim, aDim, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, m, n, bOffset, ldb, 'b');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dtrmm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dtrmm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => BlasDart.dtrmm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Computes triangular matrix-matrix multiplication `B := alpha * op(A) * B`
  /// or `B := alpha * B * op(A)` in-place for [Float32List].
  static bool strmm({
    BlasSide side = BlasSide.left,
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose transA = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List b,
    int bOffset = 0,
    required int ldb,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    final aDim = side == BlasSide.left ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aDim);
    checkBlasMatrixLeadingDim(ldb, 'ldb', n);
    checkBlasMatrixBounds(a.length, aDim, aDim, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, m, n, bOffset, ldb, 'b');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'strmm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.strmm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => BlasDart.strmm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Solves triangular matrix equations `op(A) * X = alpha * B` or
  /// `X * op(A) = alpha * B` in-place for [Float64List].
  static bool dtrsm({
    BlasSide side = BlasSide.left,
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose transA = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float64List a,
    int aOffset = 0,
    required int lda,
    required Float64List b,
    int bOffset = 0,
    required int ldb,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    final aDim = side == BlasSide.left ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aDim);
    checkBlasMatrixLeadingDim(ldb, 'ldb', n);
    checkBlasMatrixBounds(a.length, aDim, aDim, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, m, n, bOffset, ldb, 'b');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'dtrsm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.dtrsm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => BlasDart.dtrsm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Solves triangular matrix equations `op(A) * X = alpha * B` or
  /// `X * op(A) = alpha * B` in-place for [Float32List].
  static bool strsm({
    BlasSide side = BlasSide.left,
    MatrixTriangle uplo = MatrixTriangle.upper,
    BlasTranspose transA = BlasTranspose.none,
    MatrixDiagonal diag = MatrixDiagonal.nonUnit,
    required int m,
    required int n,
    double alpha = 1.0,
    required Float32List a,
    int aOffset = 0,
    required int lda,
    required Float32List b,
    int bOffset = 0,
    required int ldb,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    final aDim = side == BlasSide.left ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aDim);
    checkBlasMatrixLeadingDim(ldb, 'ldb', n);
    checkBlasMatrixBounds(a.length, aDim, aDim, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, m, n, bOffset, ldb, 'b');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'strsm',
      isAvailable: isAvailable,
      accelerate: () => BlasNative.strsm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
      fallback: () => BlasDart.strsm(
        side: side.cblasValue,
        uplo: uplo.cblasValue,
        transA: transA.cblasValue,
        diag: diag.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
      ),
    );
  }

  /// Computes complex matrix-vector product `y := alpha * op(A) * x + beta * y`
  /// for [Float64ComplexList] buffers.
  ///
  /// [aOffset], [lda], [xOffset], [incX], [yOffset], and [incY] are measured in
  /// complex elements. Supports [BlasTranspose.none], [BlasTranspose.transpose],
  /// and [BlasTranspose.conjugateTranspose] for [transA].
  static bool zgemv({
    BlasTranspose transA = BlasTranspose.none,
    required int m,
    required int n,
    Complex alpha = Complex.one,
    required Float64ComplexList a,
    int aOffset = 0,
    required int lda,
    required Float64ComplexList x,
    int xOffset = 0,
    int incX = 1,
    Complex beta = Complex.zero,
    required Float64ComplexList y,
    int yOffset = 0,
    int incY = 1,
  }) {
    checkBlasInc(incX, 'incX');
    checkBlasInc(incY, 'incY');
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(xOffset, x.length, 'xOffset');
    checkBlasOffset(yOffset, y.length, 'yOffset');
    final isTransA = transA != BlasTranspose.none;
    final lenY = isTransA ? n : m;
    final lenX = isTransA ? m : n;
    checkBlasMatrixLeadingDim(lda, 'lda', n);
    checkBlasMatrixBounds(a.length, m, n, aOffset, lda, 'a');
    checkBlasVectorBounds(x.length, lenX, xOffset, incX, 'x');
    checkBlasVectorBounds(y.length, lenY, yOffset, incY, 'y');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'zgemv',
      isAvailable: isAvailable && BlasNative.hasZgemv,
      accelerate: () => BlasNative.zgemv(
        transA: transA.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
        beta: beta,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
      fallback: () => BlasDart.zgemv(
        transA: transA.cblasValue,
        m: m,
        n: n,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        x: x,
        xOffset: xOffset,
        incX: incX,
        beta: beta,
        y: y,
        yOffset: yOffset,
        incY: incY,
      ),
    );
  }

  /// Computes complex general matrix multiplication
  /// `C := alpha * op(A) * op(B) + beta * C` for [Float64ComplexList] buffers.
  ///
  /// Offsets and leading dimensions are measured in complex elements. Supports
  /// [BlasTranspose.none], [BlasTranspose.transpose], and
  /// [BlasTranspose.conjugateTranspose] for [transA] and
  /// [transB].
  static bool zgemm({
    BlasTranspose transA = BlasTranspose.none,
    BlasTranspose transB = BlasTranspose.none,
    required int m,
    required int n,
    required int k,
    Complex alpha = Complex.one,
    required Float64ComplexList a,
    int aOffset = 0,
    required int lda,
    required Float64ComplexList b,
    int bOffset = 0,
    required int ldb,
    Complex beta = Complex.zero,
    required Float64ComplexList c,
    int cOffset = 0,
    required int ldc,
  }) {
    checkBlasOffset(aOffset, a.length, 'aOffset');
    checkBlasOffset(bOffset, b.length, 'bOffset');
    checkBlasOffset(cOffset, c.length, 'cOffset');
    final aCols = transA == BlasTranspose.none ? k : m;
    final aRows = transA == BlasTranspose.none ? m : k;
    final bCols = transB == BlasTranspose.none ? n : k;
    final bRows = transB == BlasTranspose.none ? k : n;
    checkBlasMatrixLeadingDim(lda, 'lda', aCols);
    checkBlasMatrixLeadingDim(ldb, 'ldb', bCols);
    checkBlasMatrixLeadingDim(ldc, 'ldc', n);
    checkBlasMatrixBounds(a.length, aRows, aCols, aOffset, lda, 'a');
    checkBlasMatrixBounds(b.length, bRows, bCols, bOffset, ldb, 'b');
    checkBlasMatrixBounds(c.length, m, n, cOffset, ldc, 'c');
    return executeAcceleratedOperation(
      feature: 'BLAS',
      operation: 'zgemm',
      isAvailable: isAvailable && BlasNative.hasZgemm,
      accelerate: () => BlasNative.zgemm(
        transA: transA.cblasValue,
        transB: transB.cblasValue,
        m: m,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
      fallback: () => BlasDart.zgemm(
        transA: transA.cblasValue,
        transB: transB.cblasValue,
        m: m,
        n: n,
        k: k,
        alpha: alpha,
        a: a,
        aOffset: aOffset,
        lda: lda,
        b: b,
        bOffset: bOffset,
        ldb: ldb,
        beta: beta,
        c: c,
        cOffset: cOffset,
        ldc: ldc,
      ),
    );
  }
}
