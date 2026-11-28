import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/symbolic/solver/transcendental_helpers.dart';
import 'package:data/symbolic.dart';
import 'package:more/number.dart' show Complex;
import 'package:test/scaffolding.dart';

void main() {
  group('Lambert W and product transcendental helpers', () {
    const x = Variable('x');

    test('handles complex Lambert W RHS and ln(expr)/expr product form', () {
      final complexRoots = solveLambertWEquation(
        x,
        ComplexNumber.i,
        'x',
        assumptions: Assumptions.none,
      );
      check(complexRoots).isNotNull().length.equals(1);
      final z = complexRoots!.first.evaluateComplex();
      check((z * z.exp() - const Complex(0.0, 1.0)).abs()).isLessThan(1e-12);

      final prodExpr = Mul.raw([
        Fn.ln(x),
        Pow.of(x, IntegerNumber.negativeOne),
      ]);
      final rhs = (IntegerNumber.one / (IntegerNumber.two * Constant.e))
          .simplify();
      final prodRoots = solveProductTranscendental(
        prodExpr,
        rhs,
        'x',
        assumptions: Assumptions.none,
      );
      check(prodRoots).isNotNull().length.equals(2);
      for (final r in prodRoots!) {
        final v = r.evaluate();
        check(math.log(v) / v - 1.0 / (2.0 * math.e)).isCloseTo(0.0, 1e-12);
      }
    });
  });

  group('Logarithm, radical, exponential, and harmonic helpers', () {
    const x = Variable('x');
    const a = Variable('a');

    test('tryCombineLogsAndSolve filters special-function negative args', () {
      final j0 = Fn.besselJ(IntegerNumber.zero, IntegerNumber.of(3));
      final besselLogs = tryCombineLogsAndSolve(
        [Fn.ln(x + j0), Fn.ln(x - j0)],
        'x',
        assumptions: Assumptions.none,
      );
      check(besselLogs).isNotNull().length.equals(1);
      check(besselLogs!.first.evaluate()).isGreaterThan(0.0);

      final invalidDomainLogs = tryCombineLogsAndSolve(
        [
          Fn.ln(x - Fn.atanh(IntegerNumber.two)),
          Fn.ln(x + Fn.atanh(IntegerNumber.two)),
        ],
        'x',
        assumptions: Assumptions.none,
      );
      check(invalidDomainLogs).isNotNull().isEmpty;

      final besselNegRoot = tryCombineLogsAndSolve(
        [
          Fn.ln(x),
          Fn.ln(x - Fn.besselJ(IntegerNumber.zero, IntegerNumber.two)),
        ],
        'x',
        assumptions: Assumptions.none,
      );
      check(besselNegRoot).isNotNull().length.equals(1);

      final symLogArg = Call.symbolic('f', [IntegerNumber.one]);
      final symLogFilter = tryCombineLogsAndSolve(
        [Fn.ln(x - symLogArg), Fn.ln(x + symLogArg)],
        'x',
        assumptions: Assumptions.none,
      );
      check(symLogFilter).isNotNull().isEmpty;

      // Static real constant where DomainOracle is unknown: positive vs negative branches
      final tinyPos = Fn.besselJ(IntegerNumber.of(20), IntegerNumber.one);
      final tinyPosLogs = tryCombineLogsAndSolve(
        [Fn.ln(x + tinyPos), Fn.ln(x + IntegerNumber.one / tinyPos)],
        'x',
        assumptions: Assumptions.none,
      );
      check(tinyPosLogs).isNotNull().length.equals(1);

      final tinyNegLogs = tryCombineLogsAndSolve(
        [Fn.ln(x - tinyPos), Fn.ln(x - IntegerNumber.one / tinyPos)],
        'x',
        assumptions: Assumptions.none,
      );
      check(tinyNegLogs).isNotNull().isEmpty;

      final complexLogs = tryCombineLogsAndSolve(
        [Fn.ln(x + ComplexNumber.i), Fn.ln(x - ComplexNumber.i)],
        'x',
        assumptions: Assumptions.none,
      );
      check(complexLogs).isNotNull().isEmpty;
    });

    test('tryIsolateRadicalAndSolve handles multi-factor coeffs and negative exponents', () {
      final multiFactor = tryIsolateRadicalAndSolve(
        [
          IntegerNumber.two *
              a *
              Pow.of(x + IntegerNumber.one, FractionNumber.half),
          IntegerNumber.of(-6),
          -a,
        ],
        'x',
        assumptions: Assumptions.none,
      );
      check(multiFactor).isNotNull().length.equals(1);

      final negExp = tryIsolateRadicalAndSolve(
        [
          IntegerNumber.of(3) * Pow.of(x, RationalNumber(-1, 2)),
          IntegerNumber.negativeOne,
        ],
        'x',
        assumptions: Assumptions.none,
      );
      check(negExp).isNotNull().deepEquals([IntegerNumber.of(9)]);
    });

    test('tryPolynomialInExponential handles shifted exponents and unsolvable bases', () {
      final shifted = tryPolynomialInExponential(
        Expr.parse('exp(2*x + 1) - 3*exp(x + 1) + 2').simplify(),
        'x',
        assumptions: Assumptions.none,
      );
      check(shifted).isNotNull().length.equals(2);
      for (final r in shifted!) {
        final v = r.evaluate();
        check(math.exp(2 * v + 1) - 3 * math.exp(v + 1) + 2)
            .isCloseTo(0.0, 1e-12);
      }

      final negBase = tryPolynomialInExponential(
        Expr.parse('a^(2*x) + a^x - 2').substitute('a', IntegerNumber.of(-2)),
        'x',
        assumptions: Assumptions.none,
      );
      check(negBase).isNull;

      final quarticTrig = tryPolynomialInFunction(
        Expr.parse('sin(x)^4 + cos(x) - 1'),
        'x',
        assumptions: Assumptions.none,
      );
      check(quarticTrig).isNotNull().isNotEmpty;

      final cosSqSin = tryPolynomialInFunction(
        Expr.parse('cos(x)^2 + sin(x) - 1'),
        'x',
        assumptions: Assumptions.none,
      );
      check(cosSqSin).isNotNull().isNotEmpty;
    });

    test('tryHarmonicAddition handles RealNumber coeffs and symbolic b with negative a', () {
      final realHarm = tryHarmonicAddition(
        Expr.parse('1.5*sin(x) + 2.0*cos(x) - 1.0'),
        'x',
        assumptions: Assumptions.none,
      );
      check(realHarm).isNotNull().length.equals(2);
      for (final r in realHarm!) {
        final v = r.evaluate();
        check(1.5 * math.sin(v) + 2.0 * math.cos(v) - 1.0)
            .isCloseTo(0.0, 1e-12);
      }

      const posC = Assumptions(domains: {'c': VariableDomain.positive});
      final symNegA = tryHarmonicAddition(
        Expr.parse('-sin(x) + c*cos(x) - 1'),
        'x',
        assumptions: posC,
      );
      check(symNegA).isNotNull().length.equals(2);
    });
  });
}
