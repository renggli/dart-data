/// Transparent acceleration via native BLAS/LAPACK, Apple vForce/vDSP, and
/// optimized pure Dart fallbacks.
///
/// Provides access to low-level hardware performance for compute-intensive
/// numerical operations. Automatically routes linear algebra, transforms, and
/// elementwise operations to native libraries via Dart FFI on desktop and server
/// platforms, and provides cache-tiled pure Dart fallbacks on platforms where
/// native FFI is unavailable (such as web environments).
///
/// Execution modes can be configured via [AccelerationMode]:
/// - [AccelerationMode.auto]: uses the fastest approach available (default).
/// - [AccelerationMode.accelerated]: forces native execution and throws
///   [AccelerationUnavailableError] if unavailable (no silent fallback).
/// - [AccelerationMode.dart]: forces pure Dart execution for benchmarking and
///   portability.
///
/// ## Core Components
///
/// - [Blas]: Basic Linear Algebra Subprograms covering vector-vector (Level 1),
///   matrix-vector (Level 2: GEMV, ZGEMV, SYR2, TRMV, TRSV), and matrix-matrix
///   (Level 3: GEMM, ZGEMM, SYRK, SYMM, TRMM, TRSM) routines.
/// - [Lapack]: Linear system solvers (`dgesv`, `sgesv`, `zgesv`, `dgels`,
///   `sgels`), Cholesky (`dpotrf`, `spotrf`), LU (`dgetrf`, `sgetrf`, `dgetri`),
///   QR (`dgeqrf`, `dorgqr`), general and symmetric eigensolvers (`dgeev`,
///   `zgeev`, `dsyev`, `ssyev`), and singular value decomposition (`dgesvd`,
///   `sgesvd`).
/// - [Fft]: In-place 1D and 2D complex Fourier transforms on [Float64ComplexList].
/// - [Vforce]: Elementwise transcendental functions (`vsin`, `vcos`, `vexp`,
///   `vlog`, `vsqrt`, `vpow`), vector reductions (`sum`, `mean`, `variance`),
///   and 1D convolution/correlation (`convolve`, `correlate`).
/// - [AccelerationManager]: Subsystem coordinator controlling [AccelerationMode]
///   and querying hardware acceleration availability flags.
/// - [Float64ComplexList]: Contiguous typed complex list backing zero-allocation
///   interleaved complex Fourier transforms.
/// - [AccelerationError]: Sealed base class for errors thrown when accelerated
///   execution fails or is unavailable ([AccelerationUnavailableError],
///   [AccelerationFailedError]).
///
/// ## Example
///
/// ```dart
/// import 'dart:typed_data';
/// import 'package:data/acceleration.dart';
///
/// void main() {
///   print('Native acceleration available: ${AccelerationManager.isAccelerated}');
///
///   final a = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
///   final b = Float64List.fromList([5.0, 6.0, 7.0, 8.0]);
///   final c = Float64List(4);
///
///   // Perform C = 1.0 * A * B + 0.0 * C
///   Blas.dgemm(
///     m: 2, n: 2, k: 2,
///     alpha: 1.0, a: a, lda: 2,
///     b: b, ldb: 2,
///     beta: 0.0, c: c, ldc: 2,
///   );
///   print(c);
/// }
/// ```
///
/// @docImport 'src/acceleration/acceleration_error.dart';
/// @docImport 'src/acceleration/acceleration_manager.dart';
/// @docImport 'src/acceleration/acceleration_mode.dart';
/// @docImport 'src/acceleration/blas/blas.dart';
/// @docImport 'src/acceleration/fft/fft.dart';
/// @docImport 'src/acceleration/lapack/lapack.dart';
/// @docImport 'src/acceleration/vforce/vforce.dart';
/// @docImport 'src/type/types/complex.dart';
library;

export 'src/acceleration/acceleration_error.dart';
export 'src/acceleration/acceleration_manager.dart';
export 'src/acceleration/acceleration_mode.dart';
export 'src/acceleration/blas/blas.dart';
export 'src/acceleration/blas/cblas_constants.dart'
    hide cblasColMajor, cblasRowMajor;
export 'src/acceleration/fft/fft.dart';
export 'src/acceleration/lapack/lapack.dart';
export 'src/acceleration/vforce/vforce.dart';
export 'src/type/types/complex.dart' show Float64ComplexList;
