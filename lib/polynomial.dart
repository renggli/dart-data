/// Univariate polynomial algebra, calculus, root isolation, rational functions,
/// orthogonal polynomial families, and Chebyshev spectral approximation.
///
/// Implements arithmetic in the univariate polynomial ring `K[x]` and rational
/// function field `K(x)` over any mathematical field (`DataType`), along with
/// interpolation, Padé approximation, exact differentiation and indefinite
/// integration, balanced companion-matrix root isolation, classical orthogonal
/// recurrences, and [ChebyshevSeries] approximation on `[a, b]`.
///
/// ## Scope vs. `package:data/symbolic.dart`
///
/// - `package:data/polynomial.dart` provides fast, typed univariate
///   representations (`Polynomial<T>`, `RationalFunction<T>`, [ChebyshevSeries])
///   over explicit `DataType` fields (including floating-point, `Complex`,
///   `Fraction`, and `BigInt`), FFT-accelerated multiplication, numerical root
///   finding, and Clenshaw recurrences. Orthogonal family factories live on
///   [Polynomial] (for example, [Polynomial.chebyshevT]).
/// - `package:data/symbolic.dart` provides exact multivariate symbolic
///   expression trees (`Expr`), exact factorization over Q, resultants,
///   Gröbner bases, and symbolic top-level orthogonal functions (`chebyshevT`,
///   `legendreP`, ...) returning `Expr`.
///
/// ## Core Features
///
/// - **Polynomial Ring Operations**: Exact addition, subtraction,
///   multiplication, Euclidean polynomial long division (`/`, `%`),
///   greatest common divisor (GCD), and Newton [Polynomial.interpolate].
/// - **Fast Evaluation**: Efficient O(n) Horner's rule via
///   [Polynomial.evaluate].
/// - **Calculus**: Analytical derivatives ([Polynomial.derivative]) and
///   anti-derivatives ([Polynomial.integrate]).
/// - **Root Finding**: Finds all real and complex roots of real and complex
///   polynomials via geometrically scaled, balanced companion matrix
///   eigenvalues ([Polynomial.roots]).
/// - **Rational Functions**: [RationalFunction] represents quotients
///   `P(x) / Q(x)` with exact simplification, arithmetic, powers,
///   evaluation, and [RationalFunction.pade] approximation.
/// - **Orthogonal Polynomials**: [Polynomial.chebyshevT],
///   [Polynomial.chebyshevU], [Polynomial.legendreP], [Polynomial.hermiteH],
///   [Polynomial.hermiteHe], and [Polynomial.laguerreL] with stable O(n)
///   recurrence point evaluation ([evaluateOrthogonal]) and Clenshaw series
///   evaluation ([evaluateOrthogonalSeries]).
/// - **Spectral Approximation**: [ChebyshevSeries] provides Chebfun-style
///   polynomial approximation on `[a, b]` via Chebyshev-Lobatto DCT, Clenshaw
///   evaluation, arithmetic, calculus, and colleague-matrix root finding.
///
/// ## Example
///
/// ```dart
/// import 'package:data/polynomial.dart';
///
/// void main() {
///   // Create polynomial p(x) = x^2 - 4
///   final p = Polynomial<double>.fromCoefficients([-4.0, 0.0, 1.0]);
///
///   // Differentiate: d/dx(p) = 2x
///   final dp = p.derivative();
///   print('Derivative: $dp');
///
///   // Evaluate at x = 3: p(3) = 9 - 4 = 5
///   print('p(3) = ${p.evaluate(3.0)}');
///
///   // Find roots: x = -2, 2
///   print('Roots: ${p.roots}');
/// }
/// ```
///
/// @docImport 'src/polynomial/chebyshev_series.dart';
/// @docImport 'src/polynomial/orthogonal.dart';
/// @docImport 'src/polynomial/polynomial.dart';
/// @docImport 'src/polynomial/rational.dart';
library;

export 'src/polynomial/chebyshev_series.dart';
export 'src/polynomial/orthogonal.dart'
    show OrthogonalFamily, evaluateOrthogonal, evaluateOrthogonalSeries;
export 'src/polynomial/polynomial.dart';
export 'src/polynomial/rational.dart';
