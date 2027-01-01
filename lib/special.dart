/// High-precision mathematical special functions of mathematical physics and
/// applied analysis.
///
/// Implements transcendental special functions essential in probability theory,
/// quantum mechanics, fluid dynamics, electromagnetism, and engineering across
/// both real and complex domains.
///
/// ## Implemented Function Families
///
/// - **Gamma & Factorial Functions** ([gamma], [gammaComplex], [logGamma],
///   [logGammaComplex], [gammaP], [gammaQ], [inverseGammaP], [inverseGammaQ],
///   [lowerGamma], [lowerGammaComplex], [upperGamma], [upperGammaComplex],
///   [factorial], [factorialComplex], [logFactorial], [binomial],
///   [binomialComplex], [logBinomial], [permutation], [permutationComplex],
///   [logPermutation]): The continuous extension of the factorial
///   `Γ(n) = (n - 1)!` and its regularized and unregularized incomplete forms,
///   evaluated via 15-term Lanczos approximation with 15-16 digits of precision.
/// - **Beta Functions** ([beta], [betaComplex], [logBeta], [logBetaComplex],
///   [incompleteBeta], [inverseIncompleteBeta]): Euler's integral of the first kind `B(a, b)`, and
///   the regularized incomplete beta function and its inverse.
/// - **Psi, Zeta & Polylogarithm Functions** ([digamma], [digammaComplex],
///   [polygamma], [polygammaComplex], [zeta], [zetaComplex], [hurwitzZeta],
///   [hurwitzZetaComplex], [polylog], [polylogComplex]): Logarithmic
///   derivatives of the gamma function `ψ^(m)(x)`, the Riemann and Hurwitz
///   zeta functions `ζ(s)` and `ζ(s, a)`, and the polylogarithm `Li_s(z)`.
/// - **Error & Fresnel Functions** ([erf], [erfComplex], [erfc],
///   [erfcComplex], [erfi], [erfiComplex], [inverseErf], [inverseErfc], [fresnelS],
///   [fresnelSComplex], [fresnelC], [fresnelCComplex]): Gaussian error
///   integrals and normalized Fresnel sine and cosine integrals.
/// - **Exponential, Trigonometric & Hyperbolic Integrals** ([expIntegral],
///   [expIntegralComplex], [expIntegralE], [expIntegralEComplex],
///   [logIntegral], [logIntegralComplex], [sinIntegral], [sinIntegralComplex],
///   [cosIntegral], [cosIntegralComplex], [sinhIntegral],
///   [sinhIntegralComplex], [coshIntegral], [coshIntegralComplex]): Classical
///   non-elementary integral functions.
/// - **Bessel & Airy Functions** ([besselJ], [besselJComplex], [besselY],
///   [besselYComplex], [besselI], [besselIComplex], [besselK],
///   [besselKComplex], [airy], [airyAi], [airyAiPrime], [airyBi],
///   [airyBiPrime]): Solutions to Bessel's and Airy's differential equations.
/// - **Elliptic Integrals & Jacobi Elliptic Functions** ([ellipticK],
///   [ellipticKComplex], [ellipticE], [ellipticEComplex], [ellipticF],
///   [ellipticFComplex], [ellipticPi], [ellipticPiComplex], [jacobiElliptic],
///   [jacobiSn], [jacobiCn], [jacobiDn]): Complete and incomplete Legendre
///   elliptic integrals of the 1st, 2nd, and 3rd kinds and Jacobi elliptic
///   functions `sn`, `cn`, `dn`.
/// - **Hypergeometric & Appell Functions** ([hypergeometric1F1],
///   [hypergeometric1F1Complex], [hypergeometric2F1],
///   [hypergeometric2F1Complex], [hypergeometricPFQ],
///   [hypergeometricPFQComplex], [appellF1], [appellF1Complex]):
///   Kummer's confluent series `1F1(a; b; z)`, Gauss's series `2F1(a, b; c; z)`,
///   the generalized series `pFq(a; b; z)`, and Appell's two-variable series
///   `F_1(a; b_1, b_2; c; x, y)`.
/// - **Lambert W** ([lambertW], [lambertWComplex]): The principal and secondary
///   branches of the product log function solving `W(z) * exp(W(z)) = z`.
///
/// ## Example
///
/// ```dart
/// import 'package:data/special.dart';
///
/// void main() {
///   // Gamma of half-integers: Gamma(0.5) = sqrt(pi) ~= 1.77245
///   print('Gamma(0.5) = ${gamma(0.5)}');
///
///   // Error function erf(1.0) ~= 0.84270
///   print('erf(1.0) = ${erf(1.0)}');
///
///   // Bessel J0(0.0) = 1.0
///   print('J_0(0.0) = ${besselJ(0, 0.0)}');
/// }
/// ```
///
/// @docImport 'src/special/airy.dart';
/// @docImport 'src/special/bessel.dart';
/// @docImport 'src/special/beta.dart';
/// @docImport 'src/special/binomial.dart';
/// @docImport 'src/special/digamma.dart';
/// @docImport 'src/special/elliptic.dart';
/// @docImport 'src/special/erf.dart';
/// @docImport 'src/special/exp_integral.dart';
/// @docImport 'src/special/factorial.dart';
/// @docImport 'src/special/fresnel.dart';
/// @docImport 'src/special/gamma.dart';
/// @docImport 'src/special/hypergeometric.dart';
/// @docImport 'src/special/lambert_w.dart';
/// @docImport 'src/special/permutation.dart';
/// @docImport 'src/special/polylog.dart';
/// @docImport 'src/special/trig_integral.dart';
/// @docImport 'src/special/zeta.dart';
library;

export 'src/special/airy.dart';
export 'src/special/bessel.dart';
export 'src/special/beta.dart';
export 'src/special/binomial.dart';
export 'src/special/digamma.dart';
export 'src/special/elliptic.dart';
export 'src/special/erf.dart';
export 'src/special/exp_integral.dart' hide expIntegralE1Complex;
export 'src/special/factorial.dart';
export 'src/special/fresnel.dart';
export 'src/special/gamma.dart' hide logAbsGammaWithSign;
export 'src/special/hypergeometric.dart';
export 'src/special/lambert_w.dart';
export 'src/special/permutation.dart';
export 'src/special/polylog.dart';
export 'src/special/trig_integral.dart';
export 'src/special/zeta.dart';
