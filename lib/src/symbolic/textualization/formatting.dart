import '../ast.dart';
import '../functions/fn.dart';

/// Strips a leading negative sign from [term] for subtraction reconstruction in
/// additive sums (`a + (-b) -> a - b`), returning the positive remainder or
/// `null` if [term] does not start with a negative factor.
Expr? stripLeadingNegative(Expr term) => switch (term) {
  final RealNumeric n when n.isNegative => n.neg(),
  ComplexNumber(real: RealNumeric(isZero: true), :final imaginary)
      when imaginary.isNegative =>
    ComplexNumber.of(IntegerNumber.zero, imaginary.neg()),
  Mul(factors: [final RealNumeric first, ...final rest])
      when first.isNegative =>
    Mul.of([first.neg(), ...rest]),
  Mul(
    factors: [
      ComplexNumber(real: RealNumeric(isZero: true), :final imaginary),
      ...final rest,
    ],
  )
      when imaginary.isNegative =>
    Mul.of([ComplexNumber.of(IntegerNumber.zero, imaginary.neg()), ...rest]),
  _ => null,
};

/// Partitions multiplicative [factors] into an overall sign flag, numerator
/// factors, and denominator factors for 2D fraction formatting (`\frac`, `<mfrac>`).
({bool isNegative, List<Expr> numerator, List<Expr> denominator})
partitionMulFraction(List<Expr> factors) {
  var isNegative = false;
  final numFactors = <Expr>[];
  final denFactors = <Expr>[];

  for (final f in factors) {
    switch (f) {
      case FractionNumber(
        isNegative: final fracNeg,
        :final numerator,
        :final denominator,
      ):
        if (fracNeg) {
          isNegative = !isNegative;
        }
        final absNum = numerator.abs();
        if (absNum != BigInt.one) {
          numFactors.add(IntegerNumber(absNum));
        }
        denFactors.add(IntegerNumber(denominator));
      case Pow(:final base, exponent: final IntegerNumber exp)
          when exp.isNegative:
        denFactors.add(exp.isNegativeOne ? base : Pow.raw(base, exp.neg()));
      default:
        numFactors.add(f);
    }
  }

  if (denFactors.isNotEmpty) {
    if (numFactors case [final RealNumeric first, ...] when first.isNegative) {
      isNegative = !isNegative;
      final posFirst = first.neg();
      if (posFirst.isOne) {
        numFactors.removeAt(0);
      } else {
        numFactors[0] = posFirst;
      }
    }
  }

  return (
    isNegative: isNegative,
    numerator: numFactors,
    denominator: denFactors,
  );
}

/// Matches positive integer powers (`k >= 2`) of standard elementary functions
/// (`sin^k(x)`, `cos^k(x)`, `tan^k(x)`, `sinh^k(x)`, `cosh^k(x)`, `tanh^k(x)`, `ln^k(x)`).
({String name, String latexCmd, Expr argument})? matchFunctionPower(
  Expr base,
  Expr exponent,
) {
  if (exponent is! IntegerNumber || exponent.value < _two) {
    return null;
  }
  if (base case Call(:final spec, args: [final inner])) {
    return switch (spec.id) {
      FunctionId.sin ||
      FunctionId.cos ||
      FunctionId.tan ||
      FunctionId.sinh ||
      FunctionId.cosh ||
      FunctionId.tanh ||
      FunctionId.ln => (
        name: spec.name,
        latexCmd: spec.latexName ?? '\\${spec.name}',
        argument: inner,
      ),
      _ => null,
    };
  }
  return null;
}

final BigInt _two = BigInt.two;

/// Whether the explicit multiplication dot (`\cdot`, `&#x22c5;`) can be omitted
/// in favor of a thin space between adjacent factors [left] and [right].
bool canOmitMulDot(Expr left, Expr right) {
  final r = leftmostMulFactor(right);
  if (startsWithNegative(r)) return false;
  if (!needsMulRightParens(right) && startsWithNumber(r)) return false;
  if (r is Pow && r.exponent == IntegerNumber.negativeOne) return false;
  return true;
}

/// Whether [expr] begins with a negative sign when formatted.
bool startsWithNegative(Expr expr) => switch (expr) {
  RealNumeric(:final isNegative) => isNegative,
  ComplexNumber(:final real, :final imaginary) =>
    real.isZero ? imaginary.isNegative : real.isNegative,
  Mul(factors: [final first, ...]) => startsWithNegative(first),
  _ => false,
};

/// Whether [expr] begins with a numeric digit when formatted.
bool startsWithNumber(Expr expr) => switch (expr) {
  RealNumeric() => true,
  ComplexNumber(:final real, :final imaginary) =>
    !real.isZero || !imaginary.isOne,
  Pow(:final base, :final exponent) =>
    base != Constant.e &&
        !(exponent is RationalNumber &&
            exponent.numerator == BigInt.one &&
            exponent.denominator >= _two) &&
        startsWithNumber(base),
  Call(id: FunctionId.factorial, args: [final inner]) => startsWithNumber(
    inner,
  ),
  _ => false,
};

/// Returns the leftmost leaf factor of a product [expr].
Expr leftmostMulFactor(Expr expr) => switch (expr) {
  Mul(factors: [final first, ...]) => leftmostMulFactor(first),
  _ => expr,
};

/// Whether [expr] is a `Call` to [Fn.mod].
bool isModCall(Expr expr) => expr is Call && expr.id == FunctionId.mod;

/// Whether [right] requires parentheses when appearing after a binary `-` sign.
bool needsSubRightParens(Expr right) => switch (right) {
  Add() || Relational() || Piecewise() || BinderExpr() => true,
  Call(id: FunctionId.mod) => true,
  ComplexNumber(:final real) when !real.isZero => true,
  _ when startsWithNegative(right) => true,
  _ => false,
};

/// Whether [left] requires parentheses as the first factor of a product.
bool needsMulLeftParens(Expr left) => switch (left) {
  Add() || Relational() || Piecewise() || BinderExpr() => true,
  Call(id: FunctionId.mod) => true,
  ComplexNumber(:final real) when !real.isZero => true,
  _ => false,
};

/// Whether [right] requires parentheses as a subsequent factor of a product.
bool needsMulRightParens(Expr right) => switch (right) {
  Add() || Relational() || Piecewise() => true,
  Call(id: FunctionId.mod) => true,
  ComplexNumber(:final real) when !real.isZero => true,
  _ when startsWithNegative(right) => true,
  _ => false,
};

/// Whether [base] requires parentheses when raised to an exponent.
bool needsPowBaseParens(Expr base) => switch (base) {
  Add() ||
  Mul() ||
  Relational() ||
  FractionNumber() ||
  Piecewise() ||
  BinderExpr() ||
  RealNumeric(isNegative: true) => true,
  Call(id: FunctionId.mod || FunctionId.factorial) => true,
  ComplexNumber(:final real, :final imaginary)
      when !real.isZero || !imaginary.isOne =>
    true,
  Pow(base: != Constant.e) => true,
  Pow(:final exponent) when exponent == IntegerNumber.negativeOne => true,
  _ => false,
};

/// Whether [expr] requires parentheses when preceded by a unary `-` sign.
bool needsNegOperandParens(Expr expr) => switch (expr) {
  Add() || Relational() || Piecewise() || BinderExpr() => true,
  Call(id: FunctionId.mod) => true,
  ComplexNumber(:final real) when !real.isZero => true,
  _ when startsWithNegative(expr) => true,
  _ => false,
};

/// Wraps rendered expressions in target-specific parentheses ([open]/[close])
/// according to operator precedence rules.
final class ParenFormatter {
  /// Creates a [ParenFormatter] delegating to [render] with delimiters
  /// [open] and [close].
  const new({required this.render, required this.open, required this.close});

  /// Underlying expression renderer.
  final String Function(Expr, int) render;

  /// Opening parenthesis markup.
  final String open;

  /// Closing parenthesis markup.
  final String close;

  String _wrap(Expr expr, int decimalPlaces, bool Function(Expr) needs) {
    final text = render(expr, decimalPlaces);
    return needs(expr) ? '$open$text$close' : text;
  }

  /// Formats the right-hand operand of a subtraction.
  String subRight(Expr right, int decimalPlaces) =>
      _wrap(right, decimalPlaces, needsSubRightParens);

  /// Formats the left-hand factor of a product.
  String mulLeft(Expr left, int decimalPlaces) =>
      _wrap(left, decimalPlaces, needsMulLeftParens);

  /// Formats a trailing factor of a product or binder body.
  String mulRight(Expr right, int decimalPlaces) =>
      _wrap(right, decimalPlaces, needsMulRightParens);

  /// Formats the base of a power expression.
  String powBase(Expr base, int decimalPlaces) =>
      _wrap(base, decimalPlaces, needsPowBaseParens);

  /// Formats the operand of a unary negation.
  String negOperand(Expr expr, int decimalPlaces) =>
      _wrap(expr, decimalPlaces, needsNegOperandParens);
}

/// Formats a finite floating-point [value] to [decimalPlaces], trimming
/// redundant trailing zeros while preserving at least one decimal digit for
/// integer-valued doubles (e.g. `2.0`).
String formatDouble(double value, int decimalPlaces) {
  final fixed = value.toStringAsFixed(decimalPlaces);
  if (fixed.contains('e') || fixed.contains('E')) {
    return fixed;
  }
  if (fixed.contains('.')) {
    var end = fixed.length;
    while (end > 0 && fixed[end - 1] == '0') {
      end--;
    }
    if (end > 0 && fixed[end - 1] == '.') {
      final withZero = '${fixed.substring(0, end)}0';
      return withZero == '-0.0' ? '0.0' : withZero;
    }
    final trimmed = fixed.substring(0, end);
    return trimmed == '-0.0' ? '0.0' : trimmed;
  }
  return fixed == '-0' ? '0' : fixed;
}
