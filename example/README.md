# Data Examples

This directory contains executable command-line examples and sample datasets illustrating the capabilities of [Data](https://github.com/renggli/dart-data). A complete tutorial and documentation are available in the [package description](https://pub.dev/packages/data) and [API documentation](https://pub.dev/documentation/data/latest/).

## Command-Line Examples

Run any example directly from the project root using `dart run`:

### Quick Tour (`example/example.dart`)

Canonical pub.dev entrypoint demonstrating linear algebra, N-dimensional tensors, DataFrames, numerical integration, probability distributions, and symbolic calculus in one concise script:

```bash
dart run example/example.dart
```

### Columnar DataFrame, Arrow & Parquet Demo (`example/dataframe_demo.dart`)

Loads `example/data/iris.csv` and `example/data/tips.csv`, applies vectorized `Series` arithmetic and boolean filtering, runs `groupBy` aggregations, relational hash joins, and time-series `asofJoin` with nested `StructSeries`, and round-trips through Apache Arrow IPC and pure-Dart Apache Parquet with Zstandard compression:

```bash
dart run example/dataframe_demo.dart
```

### Multi-Dimensional Tensor Demo (`example/tensor_demo.dart`)

Demonstrates standard creation factories (`zeros`, `ones`, `identity`, `range`, `linearSpaced`, `select`), vectorized math and clamping, filtering, sorting and cumulative scans, unboxed `Float64Tensor` operations, zero-copy `asMatrixView`, and `einsum`:

```bash
dart run example/tensor_demo.dart
```

### Hardware Acceleration Demo (`example/acceleration_demo.dart`)

Reports runtime native backend availability (`Blas`, `Lapack`, `Fft`, `Vforce`) and exercises `AccelerationMode.dart` vs `AccelerationMode.auto` across `dgemm`, `dgesv`, `fft`, and `vForce`/`vDSP`:

```bash
dart run example/acceleration_demo.dart
```

### Magic Square & Spectral Decompositions (`example/magic_square.dart`)

Generates magic squares of various sizes (odd, doubly-even, and singly-even) and computes their structural properties, condition numbers, matrix norms, eigenvalue spectra, dense decompositions (LU, QR, SVD, real `SchurDecomposition`, `GeneralizedEigenvalueDecomposition`), and matrix-free sparse `eigs`/`svds` on a CSR Laplacian.

```bash
dart run example/magic_square.dart
```

### Numerical Algorithms Demo (`example/numeric_demo.dart`)

Demonstrates modern numerical computing algorithms:

- **Fast Fourier Transform (FFT)**: 1D complex forward and inverse FFT on time-domain signals.
- **Numerical Integration**: Adaptive Simpson and Gauss-Kronrod quadrature on `[0, π]`.
- **Root Finding**: Brent-Dekker root finding for non-linear equations (`cos(x) - x = 0`).
- **Non-Linear Optimization & Programming**: Quasi-Newton BFGS minimization on the 2D Rosenbrock banana function, active-set convex quadratic programming (`solveQuadraticProgram`), and Differential Evolution global optimization (`OptimizationMethod.differentialEvolution`) on the multimodal Rastrigin function.
- **Differential Equations (IVP, BVP & DAE)**: Adaptive Dormand-Prince 45 integration of a harmonic oscillator, two-point Lobatto IIIA collocation (`solveBvp`), and implicit `radau5` integration of a singular mass-matrix index-1 DAE (`solveOde(..., massMatrix: ...)`).
- **Non-Linear Curve Fitting**: Damped Gauss-Newton Levenberg-Marquardt parameter estimation (`fitNonlinear`).
- **Special Functions**: Airy functions (`airy`, `airyAi`, `airyBi`) with Wronskian verification and Jacobi elliptic functions (`jacobiSn`, `jacobiCn`, `jacobiDn`).

```bash
dart run example/numeric_demo.dart
```

### Signal Processing & Spectral Analysis Demo (`example/signal_demo.dart`)

Demonstrates real-valued spectral transforms, digital filter design, and power spectral density estimation:

- **Real FFT & Orthonormal DCT**: `rfft`/`irfft` and `dct`/`idct` (type 2) round-trip reconstruction.
- **Short-Time Fourier Transform**: `stft`/`istft` overlap-add synthesis with `WindowType.hann`.
- **Digital Filter Design & Zero-Phase Filtering**: `designButterworth` IIR, linear-phase windowed-sinc `designFir`, and `filterZeroPhase` separation of a two-tone sinusoid.
- **Welch Power Spectral Density**: `welchPsd` peak frequency detection and Parseval integrated power verification.

```bash
dart run example/signal_demo.dart
```

### Statistics & Analysis Demo (`example/stats_demo.dart`)

Demonstrates statistical analysis and probability workflows:

- **Descriptive Statistics & Covariance**: Sample mean, standard deviation, median, interquartile range (IQR), and Pearson/Spearman correlation coefficients.
- **Principal Component Analysis (PCA)**: Covariance-based dimensionality reduction, explained variance ratios, and 2D coordinate projections.
- **Hypothesis Testing**: Two-sample Welch t-test for unequal variances.
- **Parametric Distributions**: Normal, Student-t, and Fisher-Snedecor `F` distributions with PDF, CDF, survival, and quantile evaluation.
- **Non-Parametric Resampling**: Bootstrap resampling with standard error estimation, percentile intervals, and bias-corrected accelerated (BCa) confidence intervals.
- **Regression, GLMs & Diagnostics**: Benjamini-Hochberg p-value adjustment, OLS, Elastic Net regularization (`RegularizedRegression.fitElasticNet`), Binomial, Gamma (`GlmFamily.gamma`), and Negative Binomial (`GlmFamily.negativeBinomial`) GLMs, KDE, ACF/Ljung-Box tests, and Multivariate Student-t / Wishart distributions.

```bash
dart run example/stats_demo.dart
```

### Polynomial Algebra Demo (`example/polynomial_demo.dart`)

Demonstrates polynomial manipulation and approximation theory:

- **Polynomial Algebra**: Arithmetic operations, Horner polynomial evaluation, and degree analysis.
- **Polynomial Calculus**: Analytical differentiation and formal indefinite integration.
- **Root Finding**: Polynomial root isolation via companion matrix eigenvalues.
- **Orthogonal Polynomial Families**: Chebyshev `T_n(x)`, Legendre `P_n(x)`, and Hermite `H_n(x)` polynomials.
- **Clenshaw Algorithm**: Fast Clenshaw summation for evaluating orthogonal series expansions.

```bash
dart run example/polynomial_demo.dart
```

### Symbolic Computation & CAS Demo (`example/symbolic_demo.dart`)

Demonstrates exact symbolic computation and Computer Algebra System workflows:

- **Exact Arithmetic & Simplification**: Radical extraction, polynomial expansion, and exact integer/rational factorization.
- **Analytical Calculus**: Arbitrary-order derivatives, indefinite and definite integration, symbolic limits, and Maclaurin/Taylor power series.
- **Multivariable Vector Calculus**: Symbolic gradient, Hessian, Laplacian, divergence, and curl over `Vector<Expr>` and `Matrix<Expr>`.
- **Equation, Inequality & System Solving**: Univariate root solving, real inequality solving (`solveInequality`), multivariate polynomial systems, and symbolic ordinary differential equations (first-order linear, IVP, Bernoulli, and Euler-Cauchy).
- **Laplace & Fourier Transforms & Coupled ODE Systems**: Forward (`laplaceTransform`) and inverse (`inverseLaplaceTransform`) transforms including partial fractions and `Piecewise` time-shift steps, continuous Fourier transforms (`fourierTransform`), and coupled linear ODE systems (`solveOdeSystem`).
- **Bytecode Compilation**: Compiling symbolic expressions via `toFunction1D` for high-speed numeric evaluation.

```bash
dart run example/symbolic_demo.dart
```

## Sample Datasets (`example/data/`)

Standard datasets formatted as CSV files for exploring columnar DataFrames, relational operations, and statistical pipelines:

- `cars.csv`: Multi-attribute vehicle specifications, horsepower, weight, acceleration, and fuel economy.
- `cereal.csv`: Nutritional contents, calories, vitamins, sugars, and consumer ratings for breakfast cereals.
- `countries.csv`: Global demographic, economic, and geographic indicators across countries.
- `iris.csv`: Morphological measurements (sepal and petal length/width) across Iris flower species.
- `tips.csv`: Food server tips, total bills, party sizes, and dining metadata.

## Interactive Web Application

The interactive web showcase and standalone notebook application located in `web/` can be launched with `build_runner`:

```bash
dart run build_runner serve web
```

- **[Library Overview & Showcase](https://renggli.github.io/dart-data/)**: Subsystem overview and direct launchpad into the interactive notebook and presentation demos.
- **[Symbolic Mathematics Notebook](https://renggli.github.io/dart-data/notebook/)**: Standalone executable Markdown and symbolic mathematics notebook with live MathML rendering, 2D/3D/complex plotting, matrix algebra, symbolic ODEs, reactive controls, and 29 curated notebooks.
- **[Probability Distributions Explorer](https://renggli.github.io/dart-data/notebook/?open=notebooks/distributions.md)**: Presentation-mode notebook exploring 30 continuous, discrete, and multivariate probability distributions with live plots, quantile evaluation, sampling, and MLE fitting.
- **[Symbolic Expression Inspector](https://renggli.github.io/dart-data/notebook/?open=notebooks/expressions.md)**: Presentation-mode notebook for symbolic rewriting, exact calculus, transforms, series, limits, equation solving, multivariable calculus, and bytecode VM inspection.
