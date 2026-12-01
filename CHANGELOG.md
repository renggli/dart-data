# Changelog

## 1.0.0

- **Packaging & API Stabilization**:
  - Moved `args` from `dependencies` to `dev_dependencies`.
  - Hid internal bytecode VM `Op` enum from `package:data/symbolic.dart`.
  - Added canonical `example/example.dart` and subsystem demos (`dataframe_demo.dart`, `tensor_demo.dart`, `acceleration_demo.dart`).
  - Added bundled first-party AI agent skills under `skills/`.
- **Tensors (`package:data/tensor.dart`, `package:data/linear.dart`)**:
  - Standard factories `Tensor.zeros`, `Tensor.ones`, `Tensor.identity`, `Tensor.range`, `Tensor.linearSpaced`, and `Tensor.select`.
  - Elementwise `sin`, `cos`, `tan`, `pow`, `powTensor`, `clamp`, `floor`, `ceil`, `round` with `Vforce` dispatch.
  - Indexing and scans `filter`, `gather`, `scatter`, `take`, `repeat`, `sort`, `sortIndices`, `cumsum`, `cumprod`.
  - Completed unboxed `Float64Tensor` `matmul`, scalar/axis reductions, and `Vforce` math fast paths.
  - Added zero-copy `asMatrixView()` / `asVectorView()` extensions in `package:data/linear.dart`.
- **Linear Algebra (`package:data/linear.dart`)**:
  - Sparse direct solvers `SparseCholesky` and `SparseLU`, fill-reducing orderings (`SparseOrdering.rcm`, `amd`), preconditioners (`JacobiPreconditioner`, `SsorPreconditioner`, `IncompleteLuPreconditioner`, `IncompleteCholeskyPreconditioner`), and iterative Krylov solvers (`solveIterative`).
  - Matrix functions `expm`, `sqrtm`, `logm`, matrix norms (`norm1`, `norm2`, `normFrobenius`, `normInfinity`, `cond`, `rank`, `nullSpace`), complex `EigenvalueDecomposition`, `Float32Matrix` / `Float32Vector` extension types, `Vector.fromString` / `Matrix.fromString` (plus float extension type `.fromString` constructors) with `{DataType<T>? type}`, `Vector.distanceTo`, `Matrix.fromPackedRows` (replacing `Matrix.fromList`), `Matrix.fromPackedColumns`, and `IterableMatrixExtension` (with offset `Matrix.diagonal`).
- **DataFrames (`package:data/dataframe.dart`)**:
  - Added `DateTimeSeries`, `DurationSeries`, `CategoricalSeries`, eager vectorized `Series` operators, `RollingSeries`/`ExpandingSeries` windows, `DataFrame.filter(BoolSeries)`, `explode`, Apache Arrow IPC with pure-Dart `ArrowCompression.lz4Frame`, and Arrow C Data interface (`exportTo` / `importFrom`).
- **Numeric & Polynomials (`package:data/numeric.dart`, `package:data/polynomial.dart`)**:
  - Added `OdeMethod.radau5`, `OdeEvent`, `OdeSolution.at`, native active-set L-BFGS-B, simplex `solveLinearProgram`, N-D cubature `integrateN`, `linearSpaced`/`sampleCurve`, `rfft`/`dct`/`stft`/`filterSignal`/`filtfilt`, `Polynomial.interpolate`, `RationalFunction.pade`, and spectral `ChebyshevSeries`.
- **Statistics (`package:data/stats.dart`)**:
  - Expanded to 30 probability distributions (adding `CategoricalDistribution`, `MultivariateStudentDistribution`, `WishartDistribution`, and `.fit` factories for `MultivariateNormalDistribution` / `DirichletDistribution`), `adjustPValues` (`MultipleTestingMethod`), `OrdinaryLeastSquares`, `fitGlm`, `fitRidge`, `fitLasso`, `KernelDensity`, and FFT-accelerated `acf`/`pacf`/`ljungBoxTest`.

## 0.16.0

- Multi-dimensional `Tensor` subsystem with strided layouts, broadcasting, slicing, contractions, and Einstein summation.
- Zero-cost `Float64Tensor`, `Float64Matrix`, and `Float64Vector` extension types with direct unboxed buffer access.
- Hardware acceleration engine for BLAS, LAPACK, FFT, and vector math with transparent pure Dart fallbacks.
- Apache Arrow columnar `DataFrame` engine with streaming CSV parsing, relational joins, Arrow IPC, and Arrow C Data interoperability.
- Exact symbolic mathematics and computer algebra engine with analytical calculus, equation and system solving, LaTeX/MathML formatting, and compiled evaluation.
- Full linear algebra decompositions (Cholesky, LU, QR, SVD, Eigenvalue), condition numbers, and iterative Krylov solvers.
- Numerical algorithms for ODE solving, optimization, root finding, curve fitting, 1D/2D interpolation, and adaptive curve sampling.
- Comprehensive statistics toolkit with 25+ probability distributions, hypothesis testing, and Bootstrap/Jackknife resampling.
- Interactive web applications: Library Showcase, Symbolic Calculator PWA, Expressions Explorer, and Distributions Dashboard.

### Breaking Changes & Migration

- **Unified Linear Algebra Entrypoint**: `package:data/matrix.dart` and `package:data/vector.dart` barrels have been removed. Import `package:data/linear.dart` directly instead.
- **Removed Constructors & Methods**:
  - `Vector.fromTensor` and `Matrix.fromTensor`: Use zero-copy views (`tensor.asVectorView()`, `tensor.asMatrixView()`) via `TensorLinearViewExtension` / `Float64TensorLinearViewExtension`, or zero-cost extension types (`Float64Matrix`, `Float64Vector`) directly.
  - `Vector.distance` and `Vector.distanceSquared`: Replaced by `Vector.distanceTo` in `package:data/linear.dart`.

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
