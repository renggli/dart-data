import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Numeric approximation, rationalization, divisibility, combinatorics, and
/// grid generation commands.
final List<Command> numbersCommands = [
  Command(
    name: 'approximate',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('expression')],
      named: [ParamSpec.named('digits', type: ParamType.integer)],
    ),
    doc: 'Evaluates an expression numerically to floating-point precision, optionally rounded to significant digits.',
    examples: ['approximate(pi)', 'approximate(sqrt(2), digits: 5)'],
    chipLabel: 'Approximate',
    appliesTo: (v) => v is ExprValue && v.isExact,
    buildChipCall: (input, _) => 'approximate($input)',
    run: (args, _) {
      final approx = args.expr('expression').approximate();
      final digits = args.integerOrNull('digits');
      if (digits == null) return ExprValue(approx);
      if (digits < 1 || digits > 15) {
        throw const ArgumentBindingException(
          'approximate() digits must be between 1 and 15',
        );
      }
      return ExprValue(_roundSignificantDigits(approx, digits));
    },
  ),
  Command(
    name: 'rationalize',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('expression')],
    ),
    doc: 'Converts floating-point numbers in an expression to exact rationals.',
    examples: ['rationalize(0.75)', 'rationalize(1.25 * x)'],
    run: (args, ctx) => ExprValue(
      args
          .expr('expression')
          .rationalize()
          .simplify(assumptions: ctx.assumptions),
    ),
  ),
  _variadicExprCommand(
    name: 'gcd',
    doc: 'Computes the greatest common divisor.',
    examples: const ['gcd(48, 180)'],
    build: Fn.gcd.call,
  ),
  _variadicExprCommand(
    name: 'lcm',
    doc: 'Computes the least common multiple.',
    examples: const ['lcm(12, 18)'],
    build: Fn.lcm.call,
  ),
  _variadicExprCommand(
    name: 'min',
    doc: 'Computes the minimum of expressions.',
    examples: const ['min(3, -1, 7)'],
    build: Fn.min.call,
  ),
  _variadicExprCommand(
    name: 'max',
    doc: 'Computes the maximum of expressions.',
    examples: const ['max(3, -1, 7)'],
    build: Fn.max.call,
  ),
  Command(
    name: 'mod',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('a'), ParamSpec.positional('b')],
    ),
    doc: 'Computes the modulo remainder a mod b.',
    examples: ['mod(17, 5)'],
    run: (args, ctx) => ExprValue(
      Fn.mod(
        args.expr('a'),
        args.expr('b'),
      ).simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'isPrime',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('n', type: ParamType.integer)],
    ),
    doc: 'Tests whether an integer is prime.',
    examples: ['isPrime(97)', 'isPrime(91)'],
    run: (args, _) => BoolValue(_isPrime(args.integer('n'))),
  ),
  Command(
    name: 'factorial',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(positional: [ParamSpec.positional('n')]),
    doc: 'Computes the factorial n!.',
    examples: ['factorial(10)'],
    run: (args, ctx) => ExprValue(
      Fn.factorial(args.expr('n')).simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'binomial',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('n'), ParamSpec.positional('k')],
    ),
    doc: 'Computes the binomial coefficient C(n, k).',
    examples: ['binomial(10, 3)'],
    run: (args, ctx) => ExprValue(
      Fn.binomial(
        args.expr('n'),
        args.expr('k'),
      ).simplify(assumptions: ctx.assumptions),
    ),
  ),
  _unaryExprCommand(
    name: 'floor',
    doc: 'Computes the floor (greatest integer <= x).',
    examples: const ['floor(3.7)'],
    build: Fn.floor.call,
  ),
  _unaryExprCommand(
    name: 'ceil',
    doc: 'Computes the ceiling (smallest integer >= x).',
    examples: const ['ceil(3.2)'],
    build: Fn.ceil.call,
  ),
  _unaryExprCommand(
    name: 'round',
    doc: 'Rounds to the nearest integer.',
    examples: const ['round(3.6)'],
    build: Fn.round.call,
  ),
  _unaryExprCommand(
    name: 'sign',
    doc: 'Computes the signum (-1, 0, or 1).',
    examples: const ['sign(-42)'],
    build: Fn.sign.call,
  ),
  Command(
    name: 'length',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('value', type: ParamType.any)],
    ),
    doc: 'Returns the element count of a vector, list, string, or matrix/table row count.',
    examples: ['length([1, 2, 3])', 'length([[1, 2], [3, 4]])'],
    run: (args, _) {
      final raw = args.raw('value');
      final len = switch (raw) {
        VectorValue(:final vector) => vector.length,
        ListValue(:final elements) => elements.length,
        MatrixValue(:final matrix) => matrix.rowCount,
        StringValue(:final value) => value.length,
        TableValue(:final dataFrame) => dataFrame.rowCount,
        _ => throw ArgumentBindingException(
          "length() does not support value of type '${raw is CalcValue ? raw.kind : raw.runtimeType}'",
        ),
      };
      return ExprValue(IntegerNumber.of(len));
    },
  ),
  Command(
    name: 'linearSpaced',
    category: CommandCategory.numbers,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('range', type: ParamType.range),
        ParamSpec.optional('count', type: ParamType.integer, defaultValue: 50),
      ],
    ),
    doc: 'Generates evenly spaced numbers over `start..end`.',
    examples: ['linearSpaced(0..1, 5)', 'linearSpaced(-pi..pi, 11)'],
    run: (args, _) {
      final range = args.numericRange('range', requireOrdered: false);
      final n = args.integer('count');
      if (n < 1) {
        throw const ArgumentBindingException(
          'linearSpaced() count must be >= 1',
        );
      }
      final vals = linearSpaced(range.start, range.end, count: n);
      return VectorValue(
        Vector<Expr>.generate(
          vals.length,
          (i) => RealNumber.fromDouble(vals[i]),
          type: exprDataType,
        ),
      );
    },
  ),
];

double _roundDoubleSignificant(double value, int digits) {
  if (!value.isFinite || value == 0.0) return value;
  return double.parse(value.toStringAsPrecision(digits));
}

Expr _roundSignificantDigits(Expr expr, int digits) => switch (expr) {
  RealNumber(:final value) => RealNumber.fromDouble(
    _roundDoubleSignificant(value, digits),
  ),
  ComplexNumber(:final real, :final imaginary) => () {
    final re = _roundDoubleSignificant(real.toDouble(), digits);
    final im = _roundDoubleSignificant(imaginary.toDouble(), digits);
    if (!re.isFinite || !im.isFinite) return Constant.undefined;
    return ComplexNumber.of(RealNumber(re), RealNumber(im));
  }(),
  RationalNumber() || Constant() || Variable() || OrderTerm() => expr,
  _ =>
    expr
        .mapChildren((child) => _roundSignificantDigits(child, digits))
        .simplify(),
};

bool _isPrime(int n) {
  if (n < 2) return false;
  if (n < 4) return true;
  if (n.isEven || n % 3 == 0) return false;
  for (var i = 5; i * i <= n; i += 6) {
    if (n % i == 0 || n % (i + 2) == 0) return false;
  }
  return true;
}

Command _unaryExprCommand({
  required String name,
  required String doc,
  required List<String> examples,
  required Expr Function(Expr) build,
}) => Command(
  name: name,
  category: CommandCategory.numbers,
  signature: const FunctionSignature(positional: [ParamSpec.positional('x')]),
  doc: doc,
  examples: examples,
  run: (args, ctx) =>
      ExprValue(build(args.expr('x')).simplify(assumptions: ctx.assumptions)),
);

Command _variadicExprCommand({
  required String name,
  required String doc,
  required List<String> examples,
  required Expr Function(List<Expr>) build,
}) => Command(
  name: name,
  category: CommandCategory.numbers,
  signature: const FunctionSignature(
    positional: [ParamSpec.positional('a')],
    variadic: true,
    variadicType: ParamType.expr,
  ),
  doc: doc,
  examples: examples,
  run: (args, ctx) => ExprValue(
    build([args.expr('a'), ...args.rest.cast<Expr>()])
        .simplify(assumptions: ctx.assumptions),
  ),
);
