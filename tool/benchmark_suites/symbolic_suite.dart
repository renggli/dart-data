/// Baseline benchmarks for the symbolic subsystem.
///
/// Measures execution time for algebraic expansion, Taylor series,
/// determinants, integration, simplification, polynomial factorization, and
/// multivariate polynomial system solving (Gröbner basis via Buchberger with
/// Sugar strategy and FGLM).
library;

import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:more/number.dart' show Complex;

import 'benchmark_suite.dart';

/// Symbolic mathematics benchmark suite.
final BenchmarkSuite symbolicSuite = BenchmarkSuite(
  name: 'symbolic',
  title: 'Symbolic Subsystem Benchmark',
  description: 'Evaluates exact AST manipulation, simplification, integration, and Gröbner basis solving.',
  buildSpecs: _buildSpecs,
);

/// Integrands that the symbolic integrator handles in closed form.
const List<String> integrals = [
  '1', 'x', 'x^2', 'x^5 + 3*x^2 - 7', '1/x', 'x^(-2)', 'sqrt(x)', //
  '1/sqrt(x)', 'sin(x)', 'cos(x)', 'tan(x)', 'exp(x)', 'exp(2*x+1)',
  'sin(3*x)', 'cos(2*x - 1)', 'x*exp(x)', 'x*sin(x)', 'x*cos(x)',
  'x^2*exp(x)', 'x^2*sin(x)', 'ln(x)', 'x*ln(x)', 'exp(x)*sin(x)',
  'exp(x)*cos(x)', '1/(1+x^2)', '1/(x+1)', '1/(2*x+3)', 'x/(x^2+1)',
  '1/sqrt(1-x^2)', 'sinh(x)', 'cosh(x)', 'tanh(x)', '2*x*exp(x^2)',
  'cos(x)*exp(sin(x))', '(x+1)^5', '(2*x+1)^3', '1/(x^2+4)', 'atan(x)',
  'asin(x)', 'exp(-x)', 'x*exp(-x)', '3^x', 'x/(x+1)', '(x^2+1)/(x-1)',
  'x*sqrt(x)',
];

/// Valid expressions drawn from the parser and simplifier test suites.
const List<String> simplifications = [
  '- -x', '-(x + 1)', '-3^2', '-sin(x)^2 - cos(x)^2', '(-3)^2', '(-x)^2', //
  '((x + 1) * (y - 2)) / (x + y)', '(1 + 2) * 3', '(2 * 3) ^ 2',
  '1 - cos(x)^2', '1 - sin(x)^2', '1 + 2 * 3', '1 + sinh(x)^2', '1/2',
  '10 - 3 - 2', '2 * 3 ^ 2', '2 * pi', '2 ^ (-3)', '2 ^ 3 ^ 2',
  '5 * cos(x)^2 + 5 * sin(x)^2', '5 * sin(x)^2 + 3 * cos(x)^2', '8 / 4 / 2',
  'abs(-5 * x)', 'abs(abs(x))', 'abs(exp(x))', 'acos(cos(x))',
  'asin(-x) + asin(x)', 'asin(sin(x))', 'atan(-x) + atan(x)', 'cos(-5 * x)',
  'cos(-x) - cos(x)', 'cos(acos(x))', 'cos(pi)', 'cos(x)^2 + sin(x)^2',
  'cosh(-x) - cosh(x)', 'cosh(2 * x + y)^2 - sinh(2 * x + y)^2',
  'cosh(x)^2 - 1', 'exp(-ln(x))', 'exp(5 * ln(x))', 'exp(ln(x))',
  'exp(x) * exp(y) / exp(z)', 'ln(a) - ln(b) - ln(c)', 'ln(a) + ln(b) + x',
  'ln(e)', 'ln(exp(x))', 'ln(x) + ln(y) - ln(z)', 'ln(x^3)', 'log(10, 1000)',
  'log(2, 2^x)', 'log(b, b^k)', 'log(x + 1, x^2 + 1)', 'pi / 2', 'pi + e',
  'piecewise(x < -1, -1, x > 1, 1, 0)', 'pow(pow(x, 2), 3)',
  'pow(sqrt(x), 2)', 'pow(x, -1 / 2)', 'root(3, x)', 'sin(-(5 * x))',
  'sin(asin(x))', 'sin(pi * x + 1)', 'sin(pi / 2)',
  'sin(x * y + 3)^2 + cos(x * y + 3)^2', 'sin(x)^2 + cos(x)^2 + abs(-x)',
  'sinh(-x) + sinh(x)', 'sqrt(1 / (1 - x ^ 2))', 'sqrt(sqrt(sqrt(16)))',
  'sqrt(x ^ (-2))', 'sqrt(x) * sqrt(y)', 'sqrt(x^2)', 'tan(-x) + tan(x)',
  'tan(x) + cosh(x) - sinh(x)', 'x * y + z - pi', 'x / y / z',
  'x + ln(a * b)', 'x^2 + 1', '(x + 1)^2 - x^2 - 2*x - 1',
  'x*y + 2*x*y - 3*y*x', '1/3 + 1/6 + 1/2', '0.5 * x + 0.25 * x',
];

List<BenchmarkSpec> _buildSpecs() {
  final expandExpr = Expr.parse('(x + y + z + 1)^12');
  final seriesExpr = Expr.parse('exp(sin(x))');
  final detMatrix = Matrix<Expr>.generate(
    6,
    6,
    (r, c) => Expr.parse('(${r + 1})^$c + x^${(r + c) % 3} * y'),
    type: ExprDataType.instance,
  );
  final parsedIntegrals = integrals.map(Expr.parse).toList();
  final parsedSimplifications = simplifications.map(Expr.parse).toList();
  final factorExpr = Expr.parse('x^24 - 1');
  final katsura2 = [
    'a + 2*b + 2*c - 1',
    'a^2 + 2*b^2 + 2*c^2 - a',
    '2*a*b + 2*b*c - b',
  ].map(Expr.parse).toList();
  final katsura3 = [
    'a + 2*b + 2*c + 2*d - 1',
    'a^2 + 2*b^2 + 2*c^2 + 2*d^2 - a',
    '2*a*b + 2*b*c + 2*c*d - b',
    'b^2 + 2*a*c + 2*b*d - c',
  ].map(Expr.parse).toList();
  final eval1DExpr = Expr.parse(
    'sin(x^2 + 1) * exp(-x / 3) + cos(2*x) / (1 + x^2) + ln(x + 2)',
  );
  final eval1DFn = eval1DExpr.toFunction1D('x');
  final eval1DComplexFn = eval1DExpr.toComplexFunction1D('x');
  final evalVecExpr = Expr.parse(
    '(sin(x * y) + cos(x * y)) * exp(-(x^2 + y^2 + z^2) / 4) + sqrt(x^2 + y^2 + 1)',
  );
  final evalVecFn = evalVecExpr.toVectorFunction(['x', 'y', 'z']);
  final evalVecArg = Vector<double>.fromList([0.7, -1.2, 0.5]);
  final parsedDifferentiations = [
    ...integrals,
    'exp(sin(x^2))',
    'ln(x + sqrt(x^2 + 1))',
    'atan(sin(x) / cos(x^2 + 1))',
    'x^x * sin(x)',
    'erf(x^2) + besselJ(0, x)',
  ].map(Expr.parse).toList();
  final parsedLimits = [
    (Expr.parse('exp(x) * (exp(1/x - exp(-x)) - exp(1/x))'), Constant.infinity),
    (Expr.parse('(exp(x) + x) / exp(x)'), Constant.infinity),
    (Expr.parse('x^3 / exp(x)'), Constant.infinity),
    (Expr.parse('ln(x)^2 / x'), Constant.infinity),
    (Expr.parse('(1 + 2/x)^(3*x)'), Constant.infinity),
    (Expr.parse('sqrt(x^2 + x) - x'), Constant.infinity),
    (Expr.parse('(exp(x) - 1) / x'), IntegerNumber.zero),
    (Expr.parse('ln(1 + x) / x'), IntegerNumber.zero),
    (Expr.parse('sin(x) / x'), IntegerNumber.zero),
    (Expr.parse('(sin(x) - x) / x^3'), IntegerNumber.zero),
    (Expr.parse('(1 - cos(x)) / x^2'), IntegerNumber.zero),
    (Expr.parse('(tan(x) - sin(x)) / x^3'), IntegerNumber.zero),
  ];

  return [
    BenchmarkSpec(
      name: 'expand((x+y+z+1)^12)',
      category: 'Algebraic Expansion',
      action: expandExpr.expand,
      runs: 21,
    ),
    BenchmarkSpec(
      name: 'series(exp(sin(x)), x, 0, 20)',
      category: 'Series & Calculus',
      action: () => seriesExpr.series('x', order: 20),
      runs: 21,
      inner: 50,
    ),
    BenchmarkSpec(
      name: 'det 6x6 symbolic',
      category: 'Symbolic Linear Algebra',
      action: detMatrix.determinant,
      runs: 9,
    ),
    BenchmarkSpec(
      name: 'differentiate corpus (${parsedDifferentiations.length})',
      category: 'Series & Calculus',
      action: () => [
        for (final input in parsedDifferentiations) input.derivative('x'),
      ],
      runs: 21,
      inner: 50,
    ),
    BenchmarkSpec(
      name: 'limit corpus (${parsedLimits.length})',
      category: 'Series & Calculus',
      action: () => [for (final (e, pt) in parsedLimits) e.limit('x', pt)],
      runs: 15,
      inner: 5,
    ),
    BenchmarkSpec(
      name: 'integrate corpus (${integrals.length})',
      category: 'Series & Calculus',
      action: () => [for (final input in parsedIntegrals) input.integrate('x')],
      runs: 21,
      inner: 20,
    ),
    BenchmarkSpec(
      name: 'simplify corpus (${simplifications.length})',
      category: 'Simplification',
      action: () => [
        for (final input in parsedSimplifications) input.simplify(),
      ],
      runs: 21,
      inner: 50,
    ),
    BenchmarkSpec(
      name: 'parse + format (${simplifications.length})',
      category: 'Parsing & Formatting',
      action: () => [for (final s in simplifications) '${Expr.parse(s)}'],
      runs: 21,
      inner: 10,
    ),
    BenchmarkSpec(
      name: 'bytecode eval1D real (100k)',
      category: 'Bytecode VM',
      action: () {
        var acc = 0.0;
        for (var i = 0; i < 100000; i++) {
          acc += eval1DFn(0.001 * i);
        }
        return acc;
      },
      runs: 15,
    ),
    BenchmarkSpec(
      name: 'bytecode eval1D complex (10k)',
      category: 'Bytecode VM',
      action: () {
        var acc = Complex.zero;
        for (var i = 0; i < 10000; i++) {
          acc += eval1DComplexFn(Complex(0.001 * i, 0.25));
        }
        return acc;
      },
      runs: 15,
    ),
    BenchmarkSpec(
      name: 'bytecode evalVector (10k)',
      category: 'Bytecode VM',
      action: () {
        var acc = 0.0;
        for (var i = 0; i < 10000; i++) {
          acc += evalVecFn(evalVecArg);
        }
        return acc;
      },
      runs: 15,
    ),
    BenchmarkSpec(
      name: 'factor(x^24 - 1)',
      category: 'Polynomial Factorization',
      action: factorExpr.factor,
      runs: 21,
      inner: 100,
    ),
    BenchmarkSpec(
      name: 'solvePolynomialSystem katsura-2',
      category: 'Gröbner Basis Systems',
      action: () => katsura2.solve(['a', 'b', 'c']),
      runs: 21,
      inner: 5,
    ),
    BenchmarkSpec(
      name: 'solvePolynomialSystem katsura-3',
      category: 'Gröbner Basis Systems',
      action: () => katsura3.solve(['a', 'b', 'c', 'd']),
      warmup: 1,
      runs: 5,
    ),
  ];
}
