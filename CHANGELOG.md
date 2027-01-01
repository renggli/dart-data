# Changelog

## 1.0.0 (Unpublished)

- **Packaging & API Stabilization**:
  - Hid internal bytecode VM `Op` enum, internal AST helpers, and `FunctionSpec` formatting/derivative hooks from `package:data/symbolic.dart`, and removed the redundant top-level `exprDataType` alias in favor of `ExprDataType.instance`.
  - Standardized public naming across subsystems: `CubicSplineInterpolation`, `SparseCholeskyDecomposition`, `SparseLuDecomposition`, `IntegrationWarning`/`IntegrationError`, `sparseEigen`/`truncatedSvd`, `inverseErf`/`inverseErfc`/`inverseGammaP`/`inverseGammaQ`, `rank`, unified `point`/`value` fields on LP/QP results, and descriptive unabbreviated parameter and distribution field names.
  - Added canonical `example/example.dart`, subsystem demos (`dataframe_demo.dart`, `tensor_demo.dart`, `acceleration_demo.dart`, `signal_demo.dart`), and bundled AI agent skills under `skills/`.
- **Tensors (`package:data/tensor.dart`, `package:data/linear.dart`)**:
  - Multi-dimensional `Tensor` subsystem with strided layouts, broadcasting, slicing, contractions, and Einstein summation (`einsum`).
  - Zero-cost `Float64Tensor` extension type with direct unboxed buffer access, `matrixMultiply`, scalar/axis reductions, and `Vforce` math fast paths.
  - Standard factories `Tensor.zeros`, `Tensor.ones`, `Tensor.identity`, `Tensor.range`, `Tensor.linearSpaced`, and `Tensor.select`.
  - Elementwise `sin`, `cos`, `tan`, `pow`, `powTensor`, `clamp`, `floor`, `ceil`, `round` with `Vforce` dispatch.
  - Indexing and scans `filter`, `gather`, `scatter`, `take`, `repeat`, `sort`, `sortIndices`, `cumulativeSum`, `cumulativeProduct`.
  - Zero-copy `asMatrixView()` / `asVectorView()` extensions in `package:data/linear.dart`.
- **Hardware Acceleration (`package:data/acceleration.dart`)**:
  - Hardware acceleration engine for BLAS, LAPACK, FFT, and vector math (`Blas`, `Lapack`, `Fft`, `Vforce`) with transparent pure Dart fallbacks.
- **Linear Algebra (`package:data/linear.dart`)**:
  - Dense decompositions (Cholesky, LU, QR, SVD, real and complex Eigenvalue, real `SchurDecomposition`, `GeneralizedEigenvalueDecomposition`), `Float64Matrix`/`Float64Vector`/`Float32Matrix`/`Float32Vector` extension types, matrix functions (`expm`, `sqrtm`, `logm`), and matrix norms (`norm1`, `norm2`, `normFrobenius`, `normInfinity`, `conditionNumber`, `rank`, `nullSpace`).
  - Sparse direct solvers `SparseCholeskyDecomposition` and `SparseLuDecomposition`, fill-reducing orderings (`SparseOrdering.rcm`, `amd`), preconditioners (`JacobiPreconditioner`, `SsorPreconditioner`, `IncompleteLuPreconditioner`, `IncompleteCholeskyPreconditioner`), iterative Krylov solvers (`solveIterative`), and matrix-free sparse `sparseEigen` / `truncatedSvd`.
  - `Vector.fromString` / `Matrix.fromString` (plus float extension type `.fromString` constructors) with `{DataType<T>? type}`, `Vector.distanceTo`, `Matrix.fromPackedRows` (replacing `Matrix.fromList`), `Matrix.fromPackedColumns`, and `IterableMatrixExtension` (with offset `Matrix.diagonal`).
- **DataFrames (`package:data/dataframe.dart`)**:
  - Apache Arrow columnar `DataFrame` engine with streaming CSV/TSV/JSON parsing (keeping hexadecimal-looking CSV fields as strings, thanks to Saiyam Verma, #17), relational hash/sort-merge and time-series `asofJoin`, grouping, sealed `TemporalSeries` (`DateTimeSeries`, `DurationSeries`), `CategoricalSeries`, nested `StructSeries`, eager vectorized `Series` operators, `RollingSeries`/`ExpandingSeries` windows, `DataFrame.filter(BoolSeries)`, and `explode`.
  - Apache Arrow IPC with pure-Dart `ArrowCompression.lz4Frame` and `ArrowCompression.zstd` compression, pure-Dart Apache Parquet I/O (`ParquetCodec`, `toParquet` / `fromParquet`), and Arrow C Data interface (`exportTo` / `importFrom`).
- **Symbolic Mathematics (`package:data/symbolic.dart`)**:
  - Exact symbolic mathematics and computer algebra engine with analytical calculus, Laplace and Fourier transforms (`laplaceTransform` / `inverseLaplaceTransform`, `fourierTransform` / `inverseFourierTransform`), equation/system solving, univariate inequality solving (`solveInequality`), symbolic ODEs and coupled linear ODE systems (`expm`, `solveOdeSystem`), LaTeX/MathML formatting, and bytecode VM compilation.
- **Numeric, Polynomials & Special Functions (`package:data/numeric.dart`, `package:data/polynomial.dart`, `package:data/special.dart`)**:
  - ODE/DAE/BVP solvers (`solveOde` with `OdeMethod.radau5`, `OdeEvent`, `OdeSolution.at`, mass-matrix / index-1 DAE support, and `solveBvp`), optimization (active-set L-BFGS-B, `OptimizationMethod.differentialEvolution`, revised simplex `solveLinearProgram`, and active-set convex `solveQuadraticProgram`), root finding, curve fitting, 1D/2D interpolation, N-D cubature `integrateN`, `linearSpaced` / `sampleCurve`, and FFT/signal processing (`rfft` / `dct` / `stft` / `designButterworth` / `designFir` / `welchPsd` / `filterSignal` / `filterZeroPhase`).
  - Typed univariate polynomials (`Polynomial.interpolate`, balanced companion roots), `RationalFunction.pade`, and spectral `ChebyshevSeries`.
  - Expanded `package:data/special.dart` with Airy functions (`airy`, `airyAi` / `airyBi`) and Jacobi elliptic functions (`jacobiElliptic`, `jacobiSn` / `jacobiCn` / `jacobiDn`).
- **Statistics (`package:data/stats.dart`)**:
  - Expanded to 30 probability distributions (adding `CategoricalDistribution`, `MultivariateStudentDistribution`, `WishartDistribution`, and `.fit` factories for `MultivariateNormalDistribution` / `DirichletDistribution`; returning the upper bound for discrete quantile `1`, thanks to Saiyam Verma, #18), hypothesis testing, `adjustPValues` (`MultipleTestingMethod`), `OrdinaryLeastSquares`, `GeneralizedLinearModel.fit` (including `GlmFamily.gamma` and `GlmFamily.negativeBinomial`), `RegularizedRegression.fitRidge` / `fitLasso` / `fitElasticNet`, `KernelDensity`, FFT-accelerated `autocorrelation` / `partialAutocorrelation` / `ljungBoxTest`, and Bootstrap/Jackknife resampling.
- **Interactive Web Applications**:
  - Library Overview & Showcase and Nabla (symbolic math, plotting, and probability notebook with interactive Distributions and Expressions presentations).

### Breaking Changes & Migration

- **Unified Linear Algebra Entrypoint**: `package:data/matrix.dart` and `package:data/vector.dart` barrels have been removed. Import `package:data/linear.dart` directly instead.
- **Removed Constructors & Methods**:
  - `Vector.fromTensor` and `Matrix.fromTensor`: Use zero-copy views (`tensor.asVectorView()`, `tensor.asMatrixView()`) via `TensorLinearViewExtension` / `Float64TensorLinearViewExtension`, or zero-cost extension types (`Float64Matrix`, `Float64Vector`) directly.
  - `Vector.distance` and `Vector.distanceSquared`: Replaced by `Vector.distanceTo` in `package:data/linear.dart`.
  - `Matrix.fromList`: Replaced by `Matrix.fromPackedRows` (and `Matrix.fromPackedColumns`) in `package:data/linear.dart`.

## 0.15.2

- Add `distance` and `distanceSquared` operators to vectors.

## 0.15.1

- Dart and Flutter 3.9 compatibility.

## 0.15.0

- Dart 3.8 requirement.
- Bugfixes and resolved compatibility issues.

## 0.14.0

- Add `Vector.fromString` and `Matrix.fromString`.
- Make matrix iterators return row, column, and value tuples.

## 0.13.0

- Cleanup API of distributions.
- Add cross product support to vectors.
- Add `Vector.fromTensor` and `Matrix.fromTensor`.

## 0.12.0

- Dart 3.0 support and requirement.
- Experimental `Tensor` library.

## 0.11.0

- Dart 2.18 requirement.
- Add fast FFT polynomial multiplication operator.
- Add more distributions (rademacher, inverse weibull, negative binomial) and more properties (kurtosis, bounds).
- Add support for curve fitting (Levenberg Marquardt, Polynomial Regression).
- More and better accessors for numeric limits, including also floating point numbers.
- Operators are lazy now and create views. Use `toVector()` or `copyInto(target)` to evaluate the data. This uniformly applies to `Matrix`, `Vector` and `Polynomial` now.
- Various improvements to singular value decomposition, thanks to Jong Hyun Kim.

## 0.10.0

- Dart 2.16 requirement.
- More distributions: exponential, gamma, inverse gamma, student-t.
- Add a Jackknife estimator to compute confidence intervals of samples.
- Countless fixes, improved tests, and other improvements.

## 0.9.0

- Dart 2.14 requirement.
- Strong typing support across all code.

## 0.7.0

- Dart 2.12 requirement and null-safety.
- Added numeric derivative, integration, and solver.

## 0.6.0

- Support for vectors, matrices, and polynomials.
