/// Comprehensive scientific computing, data analysis, and mathematical modeling
/// library for Dart.
///
/// Designed to provide both an intuitive, accessible interface and
/// mathematically rigorous, high-performance algorithms for scientific
/// computing.
///
/// ## Subsystems
///
/// - **Tensors** (`tensor.dart`): Multi-dimensional arrays with generalized
///   stride layouts ([Layout]), creation factories ([Tensor.zeros],
///   [Tensor.ones], [Tensor.identity], [Tensor.range], [Tensor.linearSpaced],
///   [Tensor.select]), element-wise math & clamping, indexing & sorting
///   (`filter`, `gather`, `scatter`, `take`, `repeat`, `sort`, `cumulativeSum`),
///   unboxed [Float64Tensor] fast paths, contraction, and Einstein summation
///   ([einsum]).
/// - **Linear Algebra** (`linear.dart`): Vectors ([Vector]), matrices
///   ([Matrix]), zero-copy tensor views ([TensorLinearViewExtension]), iterative
///   solvers ([solveIterative]), matrix-free sparse eigensolvers ([sparseEigen],
///   [truncatedSvd]), and matrix factorizations ([LuDecomposition], [QrDecomposition],
///   [CholeskyDecomposition], [SingularValueDecomposition],
///   [EigenvalueDecomposition], [SchurDecomposition],
///   [GeneralizedEigenvalueDecomposition]).
/// - **DataFrames** (`dataframe.dart`): Apache Arrow-aligned columnar tabular
///   data engine with zero-allocation slicing, relational hash and `asofJoin`
///   joins, nested [StructSeries], grouping ([DataFrame], [Series], [GroupBy]),
///   Arrow IPC/C Data interoperability, and pure-Dart Apache Parquet I/O
///   ([ParquetCodec]).
/// - **Acceleration** (`acceleration.dart`): Transparent routing to native
///   BLAS/LAPACK/vDSP via FFI ([AccelerationManager]) and 128-bit SIMD vector
///   instructions.
/// - **Symbolic Computation** (`symbolic.dart`): Exact algebraic expressions
///   ([Expr]), analytical differentiation, Taylor expansions, LaTeX formatting,
///   and bytecode VM compilation.
/// - **Numerical Analysis** (`numeric.dart`): Numerical root-finding ([solve]),
///   numerical integration ([integrate]), ODE solvers ([solveOde]), and
///   linear/polynomial regression ([leastSquares], [linearRegression]).
/// - **Polynomials** (`polynomial.dart`): Polynomial algebra ([Polynomial],
///   [Polynomial.interpolate], balanced companion-matrix roots), rational
///   functions ([RationalFunction], [RationalFunction.pade]), orthogonal
///   polynomials ([Polynomial.chebyshevT], [Polynomial.legendreP],
///   [Polynomial.hermiteH], [Polynomial.laguerreL]), and spectral
///   [ChebyshevSeries] approximation.
/// - **Special Functions** (`special.dart`): Accurate implementations of
///   `Γ(z)` ([gamma]), `B(a, b)` ([beta]), Bessel `J_ν, Y_ν, I_ν, K_ν`
///   ([besselJ], [besselY], [besselI], [besselK]), error function `erf(z)`
///   ([erf]), and Lambert `W` ([lambertW]).
/// - **Statistics** (`stats.dart`): Parametric univariate and multivariate
///   probability distributions ([NormalDistribution], [StudentDistribution],
///   [WishartDistribution]), hypothesis testing ([oneSampleTTest],
///   [twoSampleTTest], [oneWayAnovaTest], [chiSquaredTest], [adjustPValues]),
///   regression ([OrdinaryLeastSquares], [GeneralizedLinearModel],
///   [RegularizedRegression]), nonparametric density estimation
///   ([KernelDensity]), time-series diagnostics ([autocorrelation],
///   [partialAutocorrelation], [ljungBoxTest]), and bootstrap resampling
///   ([Bootstrap]).
/// - **Type System** (`type.dart`): Algebraic fields ([Field]), data type
///   descriptors ([DataType]), and equality models ([Equality]).
///
/// ## Quick Start
///
/// ```dart
/// import 'package:data/data.dart';
///
/// void main() {
///   // Solve linear system A x = b
///   final a = Matrix<double>.fromRows([
///     [2.0, 1.0],
///     [1.0, 3.0],
///   ]);
///   final b = Vector<double>.fromList([4.0, 7.0]);
///   final x = a.solveVector(b);
///   print(x);
///
///   // Columnar DataFrames
///   final df = DataFrame.fromColumns({
///     'name': ['Alice', 'Bob', 'Charlie'],
///     'score': [95.0, 82.5, 91.0],
///   });
///   print(df['score'].mean);
/// }
/// ```
///
/// @docImport 'acceleration.dart';
/// @docImport 'dataframe.dart';
/// @docImport 'linear.dart';
/// @docImport 'numeric.dart';
/// @docImport 'polynomial.dart';
/// @docImport 'special.dart';
/// @docImport 'stats.dart';
/// @docImport 'symbolic.dart';
/// @docImport 'tensor.dart';
/// @docImport 'type.dart';
library;

export 'acceleration.dart';
export 'dataframe.dart';
export 'linear.dart';
export 'numeric.dart';
export 'polynomial.dart';
export 'special.dart';
export 'stats.dart';
export 'symbolic.dart';
export 'tensor.dart';
export 'type.dart';
