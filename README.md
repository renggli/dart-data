# Dart Data

[![Pub Package](https://img.shields.io/pub/v/data.svg)](https://pub.dev/packages/data)
[![Build Status](https://github.com/renggli/dart-data/actions/workflows/dart.yml/badge.svg?branch=main)](https://github.com/renggli/dart-data/actions/workflows/dart.yml)
[![Code Coverage](https://codecov.io/gh/renggli/dart-data/branch/main/graph/badge.svg?token=G8EBSJSR17)](https://codecov.io/gh/renggli/dart-data)
[![GitHub Issues](https://img.shields.io/github/issues/renggli/dart-data.svg)](https://github.com/renggli/dart-data/issues)
[![GitHub Forks](https://img.shields.io/github/forks/renggli/dart-data.svg)](https://github.com/renggli/dart-data/network)
[![GitHub Stars](https://img.shields.io/github/stars/renggli/dart-data.svg)](https://github.com/renggli/dart-data/stargazers)
[![GitHub License](https://img.shields.io/badge/license-MIT-blue.svg)](https://raw.githubusercontent.com/renggli/dart-data/main/LICENSE)

**Dart Data** is a modern, high-performance scientific computing, linear algebra, and data science toolkit for Dart and Flutter. Engineered for speed and memory efficiency, it features N-dimensional tensors with NumPy-style striding, dynamic BLAS/LAPACK/FFT hardware acceleration, Arrow-aligned columnar DataFrames with Arrow C Data / IPC interoperability, exact symbolic calculus, full matrix decompositions, and comprehensive probability distributions.

## Key Features

- **Tensors & Multi-dimensional Arrays**: Zero-copy strided layouts, standard factories (`zeros`, `ones`, `identity`, `range`, `linearSpaced`, conditional `select`), multidimensional slicing, broadcasting, vectorized trig/power/clamping/rounding, indexing & sorting (`filter`, `gather`, `scatter`, `take`, `repeat`, `sort`, `cumulativeSum`, `cumulativeProduct`), unboxed `Float64Tensor` `Vforce`/`Blas` kernels, zero-copy `asMatrixView`/`asVectorView` linear bridges, einsum, and tensor contraction.
- **Hardware Acceleration**: Dynamic native FFI discovery for real and complex BLAS (GEMM, GEMV, ZGEMM, ZGEMV, SYRK, SYMM, SYR2, TRMM, TRSM, TRMV, TRSV, AXPY, SCAL, DOT, NRM2), double/single/complex LAPACK (GESV, ZGESV, GELS, POTRF, GETRF, GETRI, GEQRF, ORGQR, SYEV, GEEV, ZGEEV, GESVD), cross-platform FFT (Apple Accelerate vDSP and FFTW3), and Apple vForce/vDSP vector math via direct leaf `@ffi.Native` bindings (and cached `DynamicLibrary.lookup` leaf bindings on Windows), with SIMD-accelerated pure Dart fallbacks.
- **Linear Algebra**: Vectors and Matrices, zero-cost `Float64Matrix`, `Float64Vector`, `Float32Matrix`, and `Float32Vector` extension types, full dense decompositions (Cholesky, LU, QR, SVD with `nullSpace`, real and complex Eigenvalue, real Schur `A = Q T Q^T`, generalized eigenvalue `A x = λ B x`), matrix functions (`expm`, `sqrtm`, `logm`), matrix norms and condition numbers, sparse CSR/CSC/COO multiplication and triangular solvers, fill-reducing RCM/AMD orderings with `SparseCholesky` and `SparseLu`, preconditioners (`Jacobi`, `SSOR`, `ILU(0)`, `IC(0)`), preconditioned iterative Krylov solvers (`Conjugate Gradient`, `GMRES`, `BiCGSTAB`, `MINRES`, `LSQR`), and matrix-free sparse eigensolver (`eigs`) and truncated SVD (`svds`).
- **Columnar DataFrames & Arrow**: Apache Arrow-aligned columnar tables with typed numeric, UTF-8 string, boolean, `DateTime`/`Duration`, dictionary-encoded `CategoricalSeries`, and nested `StructSeries` columns, eager vectorized expressions, rolling/expanding windows, relational joins (hash, sort-merge, and time-series `asofJoin`), `pivot`/`melt`, grouping, streaming CSV/TSV parser, JSON orientations, Arrow IPC streaming and `.arrow` file formats (with pure-Dart LZ4 Frame and Zstandard compression), pure-Dart Apache Parquet I/O (`toParquet`/`fromParquet`), and the Arrow C Data interface for zero-copy memory sharing with Python, C++, DuckDB, and Polars.
- **Exact Symbolic Mathematics**: Symbolic expression ASTs, exact numeric tower (`IntegerNumber`, `FractionNumber`, `RealNumber`, `ComplexNumber`), canonical simplification under domain assumptions, closed-form summation and products, exact calculus (derivatives, integration, limits, power/Puiseux series, Laplace and Fourier transforms), polynomial/transcendental equation, inequality, ODE (`solveOde`), and coupled linear ODE system (`expm`, `solveOdeSystem`) solving, Gröbner bases, multivariable calculus (`gradient`, `hessian`, `jacobian`, `laplacian`, `divergence`, `curl`), exact symbolic matrix algebra, LaTeX/MathML generation, and fast bytecode VM compilation to Dart closures (`toFunction1D`, `toComplexFunction1D`).
- **Probability & Statistics**: 30 continuous, discrete, and multivariate probability distributions with exact probability density, cumulative probability, and quantile calculations, random sampling, descriptive statistics, Pearson/Spearman/Kendall correlation, PCA, hypothesis testing (t-tests, ANOVA, Kruskal-Wallis, Chi-squared, Fisher's exact, Kolmogorov-Smirnov, Mann-Whitney U, Wilcoxon, Jarque-Bera, Shapiro-Wilk, multiple-testing p-value corrections via `adjustPValues`), applied regression (`OrdinaryLeastSquares`, `GeneralizedLinearModel.fit` with Gaussian/Binomial/Poisson/Gamma/Negative Binomial families, `RegularizedRegression.fitRidge`, `fitLasso`, `fitElasticNet`), `KernelDensity` estimation, time-series diagnostics (`autocorrelation`, `partialAutocorrelation`, `ljungBoxTest`), and Bootstrap & Jackknife resampling.
- **Numeric Algorithms, Polynomials & Special Functions**: Differential equations (`solveOde` with Dormand-Prince 45, RK4, BDF2, and L-stable 5th-order `radau5`, mass-matrix / index-1 DAE support, continuous dense output `OdeSolution.at`, root-finding `OdeEvent`s, and two-point BVP collocation `solveBvp`), nonlinear optimization (`minimize` with Nelder-Mead, BFGS, L-BFGS, native active-set L-BFGS-B, Brent, Differential Evolution global search, and augmented Lagrangian constraints), linear programming (`solveLinearProgram`) and convex quadratic programming (`solveQuadraticProgram`), numerical integration (`integrate` with adaptive Simpson and Gauss-Kronrod, `integrate2D`, and N-D cubature `integrateN`), root finding (`solve` with Brent-Dekker, Newton-Raphson, Bisection, and `solveSystem`), 1D/2D interpolation (Linear, Cubic Spline, PCHIP, Lagrange, Nearest/Step, Bilinear, Bicubic), curve fitting (`curveFit`, `leastSquares`, `linearRegression`, `polynomialRegression`, `fitNonlinear`), coordinate sampling & adaptive curve sampling (`linearSpaced`, `sampleCurve`), cross-platform 1D/2D FFT & signal processing (`rfft`/`irfft`, `dct`/`idct`, `window`, `stft`/`istft`, `welchPsd`, `designButterworth`, `designFir`, `convolve`, `correlate`, `filterSignal`, `filterZeroPhase`), typed univariate polynomials (`Polynomial` with Newton `interpolate`, FFT multiplication, and balanced real/complex companion roots), Padé approximation (`RationalFunction.pade`), spectral `ChebyshevSeries` approximation on `[a, b]`, and real/complex special functions (Γ, B, ψ, ζ, Li_s, erf/erfc/erfi, Fresnel S/C, exponential/trig/hyperbolic integrals, Bessel J_ν/Y_ν/I_ν/K_ν, Airy Ai/Bi, elliptic integrals K/E/F/Π and Jacobi sn/cn/dn, hypergeometric 1F1/2F1/pFq, and Lambert W).

## Targeted Imports & Bundle Size

For production, Web, and Flutter apps, import only the subsystem library you need (for example `package:data/linear.dart` or `package:data/stats.dart`) instead of the umbrella `package:data/data.dart` to minimize compile time and JavaScript/WebAssembly bundle size. Measured with `dart compile js -O2`:

| Entrypoint | Raw JS Size | Gzip JS Size |
| --- | ---: | ---: |
| `package:data/type.dart` | 5.0 KB | 1.8 KB |
| `package:data/stats.dart` | 34.2 KB | 11.7 KB |
| `package:data/special.dart` | 40.5 KB | 14.0 KB |
| `package:data/acceleration.dart` | 44.6 KB | 14.0 KB |
| `package:data/numeric.dart` | 50.3 KB | 16.8 KB |
| `package:data/tensor.dart` | 98.0 KB | 31.1 KB |
| `package:data/dataframe.dart` | 110.4 KB | 34.7 KB |
| `package:data/polynomial.dart` | 136.9 KB | 43.3 KB |
| `package:data/linear.dart` | 153.2 KB | 45.8 KB |
| `package:data/symbolic.dart` | 815.7 KB | 238.1 KB |
| `package:data/data.dart` *(umbrella)* | 859.1 KB | 251.3 KB |

## Interactive Web Examples

Explore the interactive web showcase hosted on [GitHub Pages](https://renggli.github.io/dart-data/):

- **[Library Overview & Showcase](https://renggli.github.io/dart-data/)**: Subsystem overview and direct launchpad into the interactive notebook and presentation demos.
- **[Symbolic Mathematics Notebook](https://renggli.github.io/dart-data/notebook/)**: Standalone executable Markdown and symbolic mathematics notebook with live MathML rendering, 2D/3D/complex plotting, matrix algebra, symbolic ODEs, reactive controls, and 29 curated notebooks.
- **[Probability Distributions Explorer](https://renggli.github.io/dart-data/notebook/?open=notebooks/distributions.md)**: Presentation-mode notebook exploring 30 continuous, discrete, and multivariate probability distributions with live plots, quantile evaluation, sampling, and MLE fitting.
- **[Symbolic Expression Inspector](https://renggli.github.io/dart-data/notebook/?open=notebooks/expressions.md)**: Presentation-mode notebook for symbolic rewriting, exact calculus, transforms, series, limits, equation solving, multivariable calculus, and bytecode VM inspection.

## Tutorial & Examples

### 1. Multi-Dimensional Tensors

Work with multi-dimensional arrays, zero-copy views, broadcasting, and matrix multiplication:

```dart
import 'package:data/tensor.dart';

void main() {
  // Create a 2x3 tensor from nested collections
  final a = Tensor<double>.fromObject([
    [1.0, 2.0, 3.0],
    [4.0, 5.0, 6.0],
  ]);

  // Transpose (swaps strides without copying data)
  final aT = a.transpose(); // shape [3, 2]

  // Matrix multiplication: [2, 3] x [3, 2] -> [2, 2]
  final product = a.matrixMultiply(aT);
  print(product.toNestedList()); // [[14.0, 32.0], [32.0, 77.0]]

  // Slicing along axes
  final slice = a.slice(const [Slice(start: 0, end: 1), Slice.all]); // row 0
  print(slice.shape); // [1, 3]
}
```

### 2. Linear Algebra & Decompositions

Solve linear systems and factorize matrices with numerical stability:

```dart
import 'package:data/linear.dart';

void main() {
  final matrix = Matrix<double>.fromRows([
    [4.0, 2.0],
    [2.0, 5.0],
  ]);
  final b = Vector<double>.fromList([10.0, 11.0]);

  // Solve Ax = b
  final x = matrix.solveVector(b);
  print(x); // Vector([1.75, 1.5])

  // Cholesky decomposition (for symmetric positive-definite matrices)
  final cholesky = matrix.cholesky;
  print(cholesky.l); // Lower triangular factor L

  // LU, QR, and SVD factorizations
  final lu = matrix.lu;
  final qr = matrix.qr;
  final svd = matrix.svd();
  print('Determinant (LU): ${lu.determinant}'); // 16.0
  print('Upper triangular R: ${qr.r}');
  print('Singular values: ${svd.s}'); // Vector([~6.5616, ~2.4384])
  print('Condition number: ${matrix.conditionNumber}'); // ~2.6909
}
```

### 3. Columnar DataFrames

Process, transform, and aggregate structured data:

```dart
import 'package:data/dataframe.dart';

void main() {
  // Parse CSV into columnar memory
  final df = DataFrame.fromCsv('''
name,age,salary,department
Alice,30,75000.0,Engineering
Bob,24,52000.0,Design
Charlie,38,98000.0,Engineering
Diana,29,61000.0,Design
''');

  // Filtering and querying
  final engineers = df.filter(
    (df['department'] as StringSeries).equalTo('Engineering'),
  );

  // Column operations & aggregations
  final salaries = engineers['salary'] as Series<double>;
  print('Average salary: ${salaries.mean}'); // 86500.0
  print('Max salary: ${salaries.max}'); // 98000.0
}
```

### 4. Symbolic Calculus & Compilation

Differentiate and simplify mathematical expressions symbolically, or compile them directly into high-speed evaluation functions:

```dart
import 'package:data/symbolic.dart';

void main() {
  const x = Variable('x');
  // Build f(x) = x^3 + sin(x)
  final f = x.pow(3) + Fn.sin(x);

  // Analytical derivative: df/dx = 3 * x^2 + cos(x)
  final df = f.derivative('x').simplify();
  print(df.toLatex()); // \cos(x) + 3 {x}^{2}

  // Compile to bytecode and wrap as a fast Dart closure
  final fastDf = df.toFunction1D('x');
  print(fastDf(0.0)); // 1.0 (since 3*(0)^2 + cos(0) = 1)
}
```

### 5. Probability Distributions

30 discrete, continuous, and multivariate probability distributions with statistics, probability density, cumulative probability, and quantiles:

```dart
import 'package:data/stats.dart';

void main() {
  // Standard Normal distribution N(0, 1)
  final normal = NormalDistribution(0.0, 1.0);
  print('Probability at 0: ${normal.probability(0.0)}'); // ~0.3989
  print(
    'Cumulative probability at 1.96: ${normal.cumulativeProbability(1.96)}',
  ); // ~0.9750
  print('95% quantile: ${normal.inverseCumulativeProbability(0.95)}'); // ~1.6449

  // Poisson distribution
  final poisson = PoissonDistribution(4.0);
  print('P(X = 3): ${poisson.probability(3)}'); // ~0.1954
  print('Samples: ${poisson.samples().take(5).toList()}');
}
```

### 6. Curve Fitting & Numeric Solvers

Fit non-linear curves using Levenberg-Marquardt or solve ordinary differential equations:

```dart
import 'dart:math' show exp;

import 'package:data/linear.dart';
import 'package:data/numeric.dart';

void main() {
  // Non-linear curve fitting: y = a * exp(b * x)
  final xs = Vector<double>.fromList([0.0, 1.0, 2.0, 3.0]);
  final ys = Vector<double>.fromList([2.5, 4.12, 6.80, 11.20]);

  final result = curveFit(
    xs: xs,
    ys: ys,
    model: (x, p) => p[0] * exp(p[1] * x),
    initialParams: Vector<double>.fromList([1.0, 1.0]),
  );
  print(
    'Fitted a: ${result.parameters[0]}, b: ${result.parameters[1]}',
  ); // ~2.5011, ~0.4998

  // Numerical ODE integration: dy/dt = -2 * y
  final solution = solveOde(
    f: (t, y) => Vector<double>.fromList([-2.0 * y[0]]),
    t0: 0.0,
    tEnd: 2.0,
    y0: Vector<double>.fromList([1.0]),
  );
  print('y(2.0) = ${solution.last[0]}'); // ~0.0183
}
```

## Interactive Web Demo

Experience the interactive web showcase and notebook directly in your browser:

```bash
dart run build_runner serve web
```

Then navigate to:

- `http://localhost:8080/` for the Library Overview & Showcase
- `http://localhost:8080/notebook/` for the Symbolic Mathematics Notebook
- `http://localhost:8080/notebook/?open=notebooks/distributions.md` for the Probability Distributions Explorer (presentation mode)
- `http://localhost:8080/notebook/?open=notebooks/expressions.md` for the Symbolic Expression Inspector (presentation mode)

## Hardware Acceleration

`package:data` runs out of the box with no C compiler or Native Assets build step required. At runtime, `Blas`, `Lapack`, `Fft`, and `Vforce` automatically use installed native libraries (`AccelerationMode.auto`) and fall back transparently to SIMD-accelerated pure Dart implementations when a native library is absent or when running on the web.

### Platform Setup

- **macOS & iOS**: Accelerated out of the box via the system `Accelerate.framework` (BLAS, LAPACK, vDSP FFT, and vForce). No installation required.
- **Linux**: Install OpenBLAS, LAPACKE, and FFTW3 development/runtime libraries via your package manager:
  - Debian / Ubuntu:

    ```bash
    sudo apt-get install libopenblas-dev liblapacke-dev libfftw3-dev
    ```

  - Fedora / RHEL:

    ```bash
    sudo dnf install openblas-devel lapack-devel fftw-devel
    ```

  - Arch Linux:

    ```bash
    sudo pacman -S openblas lapacke fftw
    ```

- **Windows**: Place `libopenblas.dll` (which includes LAPACK/LAPACKE) and `libfftw3-3.dll` (and any compiler runtime DLLs) on `PATH`:
  - MSYS2 UCRT64:

    ```bash
    pacman -S mingw-w64-ucrt-x86_64-openblas mingw-w64-ucrt-x86_64-fftw
    ```

    Add `<msys2>\ucrt64\bin` (e.g. `C:\msys64\ucrt64\bin`) to `PATH`.
  - vcpkg:

    ```bash
    vcpkg install openblas fftw3
    ```

    Add `<vcpkg>\installed\x64-windows\bin` to `PATH`.
- **Web (JS & WebAssembly)**: Automatically uses pure-Dart SIMD-aware fallbacks; no native libraries are needed or supported.

### Verifying Acceleration

Inspect runtime backend discovery and strictly verify native acceleration in your environment using `package:data/acceleration.dart`:

```dart
import 'dart:typed_data';

import 'package:data/acceleration.dart';

void main() {
  print('BLAS:   ${Blas.isAvailable}');
  print('LAPACK: ${Lapack.isAvailable}');
  print('FFT:    ${Fft.isAvailable}');
  print('vForce: ${Vforce.isAvailable}'); // true on macOS/iOS only

  // Optionally enforce native acceleration (throws AccelerationUnavailableError
  // if a required library is missing):
  final previousMode = AccelerationManager.mode;
  try {
    AccelerationManager.mode = AccelerationMode.accelerated;
    final c = Blas.ddot(
      n: 3,
      x: Float64List.fromList([1, 2, 3]),
      y: Float64List.fromList([4, 5, 6]),
    );
    print('Accelerated ddot = $c'); // 32.0
  } finally {
    AccelerationManager.mode = previousMode;
  }
}
```

## Agent Skills

`package:data` bundles five first-party AI coding agent skills (`data-overview`, `data-linear-tensor`, `data-dataframe`, `data-numeric-stats`, `data-symbolic`) in `skills/`. Downstream consumers can install them into their agent environment with `package:skills`:

```bash
dart run skills@ get
```

## Benchmarks

Run the performance and Computer Algebra System (CAS) benchmark suites from the project root:

```bash
# Run numeric hardware-acceleration and symbolic performance benchmarks
dart run tool/benchmark_runner.dart

# Run symbolic CAS diagnostic benchmark suites (Wester, Gruntz, SymPy)
dart run tool/cas_runner.dart -s "wester|gruntz|algebra|series|solvers"
```

See [tool/README.md](https://github.com/renggli/dart-data/blob/main/tool/README.md) for detailed baseline tables, confidence intervals, and suite breakdowns.

## Related Packages

- [**more**](https://pub.dev/packages/more): General data structures, collections, math utilities, and discrete graph algorithms (pathfinding, search, traversals, topological sorting, max flow).
- [**petitparser**](https://pub.dev/packages/petitparser): Dynamic and versatile parsing framework for Dart.

## License

The MIT License, see [LICENSE](https://raw.githubusercontent.com/renggli/dart-data/main/LICENSE).
