import 'package:data/symbolic.dart';

/// Runnable, syntactically valid example calls for standard symbolic functions
/// shown in the notebook reference sidebar.
const Map<String, String> mathFunctionExamples = {
  // Elementary & trigonometric
  'sin': 'sin(pi / 6)',
  'cos': 'cos(pi / 3)',
  'tan': 'tan(pi / 4)',
  'sec': 'sec(pi / 3)',
  'csc': 'csc(pi / 6)',
  'cot': 'cot(pi / 4)',
  'asin': 'asin(1 / 2)',
  'acos': 'acos(1 / 2)',
  'atan': 'atan(1)',
  'atan2': 'atan2(1, 1)',
  'asec': 'asec(2)',
  'acsc': 'acsc(2)',
  'acot': 'acot(1)',
  // Hyperbolic
  'sinh': 'sinh(0)',
  'cosh': 'cosh(0)',
  'tanh': 'tanh(x)',
  'sech': 'sech(0)',
  'csch': 'csch(x)',
  'coth': 'coth(x)',
  'asinh': 'asinh(0)',
  'acosh': 'acosh(1)',
  'atanh': 'atanh(0)',
  'asech': 'asech(1)',
  'acsch': 'acsch(x)',
  'acoth': 'acoth(x)',
  // Powers, roots, and logarithms
  'sqrt': 'sqrt(12)',
  'cbrt': 'cbrt(27)',
  'root': 'root(16, 4)',
  'pow': 'pow(2, 10)',
  'exp': 'exp(i * pi)',
  'ln': 'ln(e^3)',
  'log': 'log(2, 8)',
  'log2': 'log2(32)',
  'log10': 'log10(1000)',
  // Error, Fresnel, and exponential/trig integrals
  'erf': 'erf(1)',
  'erfc': 'erfc(0)',
  'erfi': 'erfi(x)',
  'fresnelS': 'fresnelS(1)',
  'fresnelC': 'fresnelC(1)',
  'Ei': 'Ei(1)',
  'expIntegralE': 'expIntegralE(1, 2)',
  'li': 'li(2)',
  'Si': 'Si(pi)',
  'Ci': 'Ci(pi)',
  'Shi': 'Shi(1)',
  'Chi': 'Chi(1)',
  // Gamma, zeta, beta, polylog, Lambert W
  'gamma': 'gamma(5)',
  'upperGamma': 'upperGamma(2, 1)',
  'lowerGamma': 'lowerGamma(2, 1)',
  'logGamma': 'logGamma(5)',
  'digamma': 'digamma(1)',
  'polygamma': 'polygamma(1, 1)',
  'zeta': 'zeta(2)',
  'beta': 'beta(2, 3)',
  'polylog': 'polylog(2, 1)',
  'lambertW': 'lambertW(1)',
  // Bessel functions
  'besselJ': 'besselJ(0, 1)',
  'besselY': 'besselY(0, 1)',
  'besselI': 'besselI(0, 1)',
  'besselK': 'besselK(0, 1)',
  // Elliptic and hypergeometric
  'ellipticK': 'ellipticK(0.5)',
  'ellipticE': 'ellipticE(0.5)',
  'ellipticF': 'ellipticF(pi / 4, 0.5)',
  'ellipticPi': 'ellipticPi(0.5, pi / 4, 0.5)',
  'hypergeometric': 'hypergeometric(tuple(1, 2), tuple(3), x)',
  'appellF1': 'appellF1(1, 1, 1, 2, 0.2, 0.3)',
  // Orthogonal polynomials
  'chebyshevT': 'chebyshevT(4, x)',
  'chebyshevU': 'chebyshevU(3, x)',
  'legendreP': 'legendreP(3, x)',
  'hermiteH': 'hermiteH(3, x)',
  'hermiteHe': 'hermiteHe(3, x)',
  'laguerreL': 'laguerreL(3, x)',
  // Piecewise, tuple, and asymptotic order
  'piecewise': 'piecewise(x < 0, -x, x)',
  'tuple': 'tuple(1, 2, 3)',
  'O': 'O(x^4)',
  // Discrete & complex helpers (in case not shadowed by commands)
  'abs': 'abs(-3 + 4*i)',
  'sign': 'sign(-5)',
  'floor': 'floor(3.7)',
  'ceil': 'ceil(3.2)',
  'round': 'round(3.6)',
  're': 're(3 + 4*i)',
  'im': 'im(3 + 4*i)',
  'conj': 'conj(3 + 4*i)',
  'arg': 'arg(1 + i)',
  'factorial': 'factorial(6)',
  'binomial': 'binomial(10, 3)',
  'mod': 'mod(17, 5)',
  'gcd': 'gcd(48, 18)',
  'lcm': 'lcm(12, 18)',
  'min': 'min(3, 1, 4)',
  'max': 'max(3, 1, 4)',
};

/// Returns a syntactically valid, runnable example call for [fn].
String mathFunctionExample(ExprFunctionInfo fn) =>
    mathFunctionExamples[fn.name] ??
    '${fn.name}(${fn.params.where((p) => !p.startsWith('[') && p != '...').join(', ')})';

/// Self-contained starter snippets shown in the Guide tab. Each entry is a
/// list of one or more math/markdown cells inserted sequentially.
const List<List<({bool isMarkdown, String source})>> guideStarterExamples = [
  [(isMarkdown: false, source: 'integrate(exp(-x) * sin(2 * x), x)')],
  [
    (
      isMarkdown: false,
      source: 'plot3d(sin(sqrt(x^2 + y^2)), x: -6..6, y: -6..6)',
    ),
  ],
  [
    (
      isMarkdown: false,
      source: "a := slider(1..5, default: 2, step: 1, label: 'frequency')",
    ),
    (
      isMarkdown: true,
      source: 'At frequency {{a}}, the antiderivative is {{integrate(sin(a * x) * exp(-x / 3), x)}}.',
    ),
    (
      isMarkdown: false,
      source: 'plot([sin(a * x) * exp(-x / 3), exp(-x / 3)], x: 0..4*pi)',
    ),
  ],
];
