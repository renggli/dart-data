import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/integration/integration_helpers.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');

  group('ExprPolyRing', () {
    final ring = ExprPolyRing.simple(Assumptions.none);
    final p = <int, Expr>{0: IntegerNumber.of(-1), 2: IntegerNumber.one};
    final q = <int, Expr>{0: IntegerNumber.of(-1), 1: IntegerNumber.one};

    test('computes degree, addition, subtraction, derivative, and shift', () {
      check(ring.degree(p)).equals(2);
      check(ring.degree(const {})).equals(-1);
      check(ring.add(p, q)).isNotNull().deepEquals({
        0: IntegerNumber.of(-2),
        1: IntegerNumber.one,
        2: IntegerNumber.one,
      });
      check(ring.subtract(p, p)).isNotNull().isEmpty;
      check(ring.derivative(p)).isNotNull().deepEquals({1: IntegerNumber.two});
      check(ring.shift(q, 1))
          .deepEquals({1: IntegerNumber.negativeOne, 2: IntegerNumber.one});
    });

    test('computes power, Euclidean division, gcd, and extendedGcd', () {
      final sq = ring.power(q, 2)!;
      check(ring.toExpr(sq, x, assumptions: Assumptions.none))
          .equals(Expr.parse('1 - 2*x + x^2').simplify());

      final div = ring.divRem(p, q)!;
      check(div.quotient)
          .deepEquals({0: IntegerNumber.one, 1: IntegerNumber.one});
      check(div.remainder).isEmpty;

      final g = ring.gcd(p, q)!;
      check(g).deepEquals(q);

      final ext = ring.extendedGcd(<int, Expr>{
        0: IntegerNumber.one,
        1: IntegerNumber.one,
      }, q)!;
      check(ring.degree(ext.gcd)).equals(0);
    });
  });

  group('TranscendentalAtomAbstractor', () {
    test('scans constant e-power GCD across expressions', () {
      final e4 = Pow.of(Constant.e, IntegerNumber.of(4));
      final e8 = Pow.of(Constant.e, IntegerNumber.of(8));
      final gcd = TranscendentalAtomAbstractor.scanConstantEPowerGcd([
        e4 + x,
        e8 + Fn.ln(IntegerNumber.two),
      ], 'x');
      check(gcd).equals(4);
    });

    test(
      'abstracts constant transcendental atoms without collisions and restores',
      () {
        final e4 = Pow.of(Constant.e, IntegerNumber.of(4));
        final e8 = Pow.of(Constant.e, IntegerNumber.of(8));
        final abs = TranscendentalAtomAbstractor(
          prefix: '_t',
          usedVars: {'x', '_t0'},
          variable: 'x',
          abstractVariableAtoms: false,
          ePowerGcd: 4,
        );
        final abstracted = abs.abstract(e8 + e4 * x + Fn.ln(IntegerNumber.two));
        check(abs.nameToAtom.containsKey('_t0')).isFalse;
        check(abs.atomCount).equals(2);
        check(abs.restore(abstracted, assumptions: Assumptions.none))
            .equals((e8 + e4 * x + Fn.ln(IntegerNumber.two)).simplify());
      },
    );
  });

  group('Polynomial and monomial matchers', () {
    test('matchPerfectPowerPolynomial detects expanded (x + c)^d forms', () {
      final expanded = Expr.parse('4 - 4*x + x^2');
      final matched = matchPerfectPowerPolynomial(
        expanded,
        'x',
        assumptions: Assumptions.none,
      );
      check(matched).isNotNull();
      check(matched!.degree).equals(2);
      check(matched.lead).equals(IntegerNumber.one);
      check(matched.linearBase).equals(Expr.parse('-2 + x').simplify());
      check(
        matchPerfectPowerPolynomial(
          Expr.parse('1 + x + x^2'),
          'x',
          assumptions: Assumptions.none,
        ),
      ).isNull;
    });

    test('matchMonomialPower matches monomial powers and rejects sums', () {
      final mono = matchMonomialPower(Expr.parse('3 * x^2 * x'), 'x');
      check(mono).isNotNull();
      check(mono!.coeff).equals(IntegerNumber.of(3));
      check(mono.power).equals(IntegerNumber.of(3));
      check(matchMonomialPower(Expr.parse('1 + x'), 'x')).isNull;
    });

    test('matchScaledLinearPower extracts scale, slope, and exponent', () {
      final linPow = matchScaledLinearPower(Expr.parse('5 * (2*x + 1)^3'), 'x');
      check(linPow).isNotNull();
      check(linPow!.scale).equals(IntegerNumber.of(5));
      check(linPow.slope).equals(IntegerNumber.two);
      check(linPow.exponent).equals(IntegerNumber.of(3));
    });
  });

  group('solveTwoScalarLinearSystem', () {
    test('solves consistent overdetermined rank-2 systems and rejects inconsistent ones', () {
      final sol2 = solveTwoScalarLinearSystem<int>(
        [0, 1, 2],
        (k) => [IntegerNumber.one, IntegerNumber.two, IntegerNumber.of(3)][k],
        (k) => [
          IntegerNumber.one,
          IntegerNumber.negativeOne,
          IntegerNumber.zero,
        ][k],
        (k) => [IntegerNumber.of(5), IntegerNumber.one, IntegerNumber.of(6)][k],
      );
      check(sol2).isNotNull();
      check(sol2!.c0).equals(IntegerNumber.two);
      check(sol2.c1).equals(IntegerNumber.of(3));

      final inconsistent = solveTwoScalarLinearSystem<int>(
        [0, 1, 2],
        (k) => [IntegerNumber.one, IntegerNumber.two, IntegerNumber.of(3)][k],
        (k) => [
          IntegerNumber.one,
          IntegerNumber.negativeOne,
          IntegerNumber.zero,
        ][k],
        (k) => [IntegerNumber.of(5), IntegerNumber.one, IntegerNumber.of(7)][k],
      );
      check(inconsistent).isNull;
    });

    test('handles rank-1 systems when allowRankOne is enabled', () {
      final rank1 = solveTwoScalarLinearSystem<int>(
        [0, 1],
        (k) => [IntegerNumber.two, IntegerNumber.of(4)][k],
        (k) => [IntegerNumber.zero, IntegerNumber.zero][k],
        (k) => [IntegerNumber.of(6), IntegerNumber.of(12)][k],
        allowRankOne: true,
      );
      check(rank1).isNotNull();
      check(rank1!.c0).equals(IntegerNumber.of(3));
      check(rank1.c1).equals(IntegerNumber.zero);

      final rejected = solveTwoScalarLinearSystem<int>(
        [0, 1],
        (k) => [IntegerNumber.two, IntegerNumber.of(4)][k],
        (k) => [IntegerNumber.zero, IntegerNumber.zero][k],
        (k) => [IntegerNumber.of(6), IntegerNumber.of(12)][k],
        allowRankOne: false,
      );
      check(rejected).isNull;
    });
  });
}
