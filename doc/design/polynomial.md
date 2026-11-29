# Design: Polynomial Scope, Symbolic Boundary & Numerical Approximation

## 1. Context & Current State

`package:data/polynomial.dart` (`lib/src/polynomial/`) implements univariate algebraic polynomials and rational functions over any `Field<T>`:

- Core types: `Polynomial<T>` (`lib/src/polynomial/polynomial.dart`), `DensePolynomial<T>` (`impl/dense_polynomial.dart`), `CompressedPolynomial<T>` (`impl/compressed_polynomial.dart`), and `RationalFunction<T>` (`lib/src/polynomial/rational.dart`).
- Operations: ring arithmetic (`+`, `-`, `*`, `/`, `%`, `gcd`), FFT-accelerated multiplication for high-degree dense polynomials, Horner evaluation, analytical `derivative()` and `integrate()`, companion-matrix eigenvalue `roots`, and `monic()`.
- Orthogonal families (`lib/src/polynomial/orthogonal.dart`): `OrthogonalFamily` (`chebyshevT`, `chebyshevU`, `legendreP`, `hermiteH`, `hermiteHe`, `laguerreL`), `evaluateOrthogonal`, `evaluateOrthogonalSeries` (Clenshaw algorithm), and `Polynomial.chebyshevT` / `chebyshevU` / `legendreP` / `hermiteH` / `hermiteHe` / `laguerreL` static factories.

Meanwhile, `package:data/symbolic.dart` has its own polynomial engine (`lib/src/symbolic/poly/univariate.dart`, `multivariate.dart`, `factor.dart`, `bridge.dart`) and exports top-level `chebyshevT`, `chebyshevU`, `legendreP`, `hermiteH`, `hermiteHe`, `laguerreL` (`lib/src/symbolic/algebra/orthogonal.dart`) returning `Expr`.

## 2. Problem & Gaps

1. **Overlapping API surface with `symbolic` before 1.0 freeze**:
   - Importing `package:data/data.dart` brings in both `lib/polynomial.dart` (where `chebyshevT` lives as `Polynomial.chebyshevT`) and `lib/symbolic.dart` (where `chebyshevT` is a top-level function returning `Expr`). Users switching between numeric/polynomial and symbolic APIs face inconsistent entrypoints and subtle conversion friction.
   - `lib/polynomial.dart` exports `DensePolynomial` and `CompressedPolynomial` concrete classes alongside `Polynomial` (even though `Polynomial.fromCoefficients` and `Polynomial.sparse`/`compressed` already construct them). Exposing concrete subclasses locks down internal representation details across SemVer 1.0.
2. **Numerical approximation gaps**:
   - Orthogonal polynomials are only converted to power-basis `Polynomial<double>` or evaluated via `evaluateOrthogonalSeries(coeffs, ...)`; there is no first-class `ChebyshevSeries` (Chebfun-style approximation on `[a, b]` with DCT interpolation, arithmetic, calculus, and colleague-matrix root finding without ill-conditioned monomial conversion).
   - No polynomial interpolation helpers returning `Polynomial<double>` (Newton/barycentric form) and no Padé rational approximation (`RationalFunction.pade`).
3. **Companion matrix root scaling**:
   - High-degree monomial `Polynomial.roots` suffers from inherent Wilkinson conditioning unless balanced or operated in Chebyshev basis.

## 3. Proposed API & Architecture

### 3.1 Clean 1.0 Boundary Between `polynomial` and `symbolic`

- **Scope definition**:
  - `package:data/polynomial.dart` owns **univariate rings `K[x]` and `K(x)` over typed `DataType<T>` fields** (numeric `double`/`Complex`, `BigInt`/`Fraction`, sparse high-degree polynomials, orthogonal recurrences, numerical companion/colleague root finding, and Padé/Chebyshev approximation).
  - `package:data/symbolic.dart` owns **exact multivariate symbolic expressions (`Expr`)**, exact factorization over ℚ, resultants, and Gröbner bases.
- **Export hygiene in `lib/polynomial.dart`**:
  - Audit whether `DensePolynomial` / `CompressedPolynomial` need direct public export or should be hidden (`hide` or kept internal) with `Polynomial.fromCoefficients`, `Polynomial.sparse`, `Polynomial.compressed` as the canonical constructors.
  - Keep `Polynomial.chebyshevT(...)` etc. on `Polynomial` (or align `symbolic` under an `Orthogonal` namespace if changed pre-1.0) and document the distinction explicitly in `lib/polynomial.dart` and `lib/symbolic.dart`.

### 3.2 `ChebyshevSeries` & Rational Padé Approximation (`lib/src/polynomial/`)

```dart
class ChebyshevSeries {
  factory ChebyshevSeries.fromFunction(
    double Function(double) f,
    int degree, {
    double a = -1.0,
    double b = 1.0,
  }); // via Chebyshev points + DCT / FFT

  factory ChebyshevSeries.fromCoefficients(
    List<double> coefficients, {
    double a = -1.0,
    double b = 1.0,
  });

  double evaluate(double x); // Clenshaw recurrence
  ChebyshevSeries derivative();
  ChebyshevSeries integrate();
  List<double> realRoots({double tolerance = 1e-12}); // colleague matrix eigenvalues
  Polynomial<double> toPolynomial();
}
```

And on `RationalFunction`:

```dart
static RationalFunction<double> pade(
  List<double> taylorCoefficients,
  int numeratorDegree,
  int denominatorDegree,
);
```

And on `Polynomial<T>`:

```dart
factory Polynomial.interpolate(List<T> xs, List<T> ys, {DataType<T>? type});
```

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have — API Freeze & Cleanup)**:
  1. Audit `lib/polynomial.dart` exports (`DensePolynomial`, `CompressedPolynomial`) and align `Polynomial` ↔ `symbolic` documentation & bridge notes.
  2. Add `Polynomial.interpolate` (Newton divided differences in `Field<T>`) and `RationalFunction.pade`.
- **Phase 2 (Spectral Polynomial Approximation)**:
  1. Implement `ChebyshevSeries` with DCT-based `fromFunction`, Clenshaw evaluation, arithmetic, calculus, and colleague-matrix `realRoots`.

## 5. Verification & Benchmarks

- Mirror tests in `test/polynomial/` verifying `Polynomial.interpolate` over `double`, `Fraction`, and `Complex`, `RationalFunction.pade` against `exp(x)`/`tan(x)` Taylor series, and `ChebyshevSeries` accuracy near machine epsilon (`1e-14`) on Runge's function `1 / (1 + 25x²)`.
- Verify zero dependency cycle (`test/deps_test.dart`): `polynomial` depends only on `type`, `linear`, `acceleration`.

## 6. Open Decisions / Risks

- **Hiding `DensePolynomial` / `CompressedPolynomial`**: Check if any external code, examples (`example/polynomial_demo.dart`), or `symbolic` (`lib/src/symbolic/poly/`) relies on `DensePolynomial` / `CompressedPolynomial` being exported from `lib/polynomial.dart` vs imported internally from `lib/src/polynomial/impl/`.
- **Naming of symbolic `chebyshevT` vs `Polynomial.chebyshevT`**: Changing `lib/symbolic.dart` top-level `chebyshevT` is breaking; deciding before `1.0.0` avoids a post-1.0 deprecation cycle.
