import 'package:checks/checks.dart';
import 'package:data/src/symbolic/algebra/helpers.dart';
import 'package:data/src/symbolic/solver/polynomial.dart';
import 'package:data/symbolic.dart';
import 'package:more/number.dart' show Complex;
import 'package:test/scaffolding.dart';

void main() {
  group('Quadratic matching and solving', () {
    test(
      'matchQuadratic identifies degree-2 polynomials and rejects others',
      () {
        check(matchQuadratic(Expr.parse('sin(x)'), 'x')).isNull;
        check(matchQuadratic(Expr.parse('x^3 + x^2 - 1'), 'x')).isNull;
        check(matchQuadratic(Expr.parse('2*x + 1'), 'x')).isNull;

        final m = matchQuadratic(Expr.parse('3*x^2 - 4*x + 5'), 'x');
        check(m).isNotNull();
        check(m!.a).equals(IntegerNumber.of(3));
        check(m.b).equals(IntegerNumber.of(-4));
        check(m.c).equals(IntegerNumber.of(5));

        final unexpM = matchQuadratic(Expr.parse('(x + 1)^2 - 4'), 'x');
        check(unexpM).isNotNull();
        check(unexpM!.a).equals(IntegerNumber.one);
        check(unexpM.b).equals(IntegerNumber.two);
        check(unexpM.c).equals(IntegerNumber.of(-3));
      },
    );

    test('solveQuadratic handles rational, real, complex, and symbolic discriminants', () {
      // Rational discriminant < 0 with zero and non-zero real parts
      final pureImag = solveQuadratic(
        IntegerNumber.one,
        IntegerNumber.zero,
        IntegerNumber.of(4),
      );
      check(pureImag).unorderedEquals([
        ComplexNumber(IntegerNumber.zero, IntegerNumber.two),
        ComplexNumber(IntegerNumber.zero, IntegerNumber(BigInt.from(-2))),
      ]);

      final complexRational = solveQuadratic(
        IntegerNumber.one,
        IntegerNumber.two,
        IntegerNumber.of(5),
      );
      check(complexRational).unorderedEquals([
        ComplexNumber(IntegerNumber.negativeOne, IntegerNumber.two),
        ComplexNumber(
          IntegerNumber.negativeOne,
          IntegerNumber(BigInt.from(-2)),
        ),
      ]);

      // Rational discriminant == 0 (repeated root)
      final repeated = solveQuadratic(
        IntegerNumber.one,
        IntegerNumber.of(-6),
        IntegerNumber.of(9),
      );
      check(repeated).deepEquals([IntegerNumber.of(3)]);

      // Rational discriminant > 0 (exact and radical)
      final exact = solveQuadratic(
        IntegerNumber.one,
        IntegerNumber.of(-5),
        IntegerNumber.of(6),
      );
      check(exact).unorderedEquals([IntegerNumber.two, IntegerNumber.of(3)]);

      final radical = solveQuadratic(
        IntegerNumber.one,
        IntegerNumber.zero,
        IntegerNumber.of(-2),
      );
      check(radical.length).equals(2);

      // RealNumber discriminant < 0 with zero and non-zero real parts
      final realPureImag = solveQuadratic(
        IntegerNumber.one,
        IntegerNumber.zero,
        const RealNumber(2.25),
      );
      check(realPureImag.length).equals(2);

      final realComplex = solveQuadratic(
        IntegerNumber.one,
        const RealNumber(2.0),
        const RealNumber(2.25),
      );
      check(realComplex.length).equals(2);

      // Symbolic discriminant
      final symRoots = solveQuadratic(
        const Variable('a'),
        const Variable('b'),
        const Variable('c'),
      );
      check(symRoots.length).equals(2);
    });
  });

  group('Cubic matching and solving', () {
    test('solves casus irreducibilis (three real roots) via Viète formula', () {
      final poly = Expr.parse('4*x^3 - 8*x + 1');
      final roots = poly.solve('x');
      check(roots.length).equals(3);
      for (final r in roots) {
        final v = r.evaluateComplex();
        check(v.b.abs()).isLessThan(1e-10);
        check(poly.evaluateComplex(context: {'x': v}).abs()).isLessThan(1e-10);
      }
      final realVals = roots.map((r) => r.evaluateComplex().a).toList()..sort();
      check((realVals[0] - (-1.4729976)).abs()).isLessThan(1e-6);
      check((realVals[1] - 0.1260002).abs()).isLessThan(1e-6);
      check((realVals[2] - 1.3469974).abs()).isLessThan(1e-6);
    });

    test(
      'solves Cardano (one real + two complex roots) and depressed cubics',
      () {
        final cardano = Expr.parse('x^3 + x + 1');
        final roots = cardano.solve('x');
        check(roots.length).equals(3);
        for (final r in roots) {
          final v = r.evaluateComplex();
          check(cardano.evaluateComplex(context: {'x': v}).abs())
              .isLessThan(1e-10);
        }

        final pure = Expr.parse('x^3 - 2');
        final pureRoots = pure.solve('x');
        check(pureRoots.length).equals(3);
        for (final r in pureRoots) {
          final v = r.evaluateComplex();
          check(pure.evaluateComplex(context: {'x': v}).abs())
              .isLessThan(1e-10);
        }

        final shifted = Expr.parse('x^3 + 3*x^2 - 1');
        final shiftedRoots = shifted.solve('x');
        check(shiftedRoots.length).equals(3);
        for (final r in shiftedRoots) {
          final v = r.evaluateComplex();
          check(shifted.evaluateComplex(context: {'x': v}).abs())
              .isLessThan(1e-10);
        }

        // Triple root (p == 0, q == 0) and double root (delta == 0)
        final triple = solveCubic(
          IntegerNumber.one,
          IntegerNumber.of(-3),
          IntegerNumber.of(3),
          IntegerNumber.negativeOne,
        );
        check(triple).deepEquals([IntegerNumber.one]);

        final doubleRoot = solveCubic(
          IntegerNumber.one,
          IntegerNumber.zero,
          IntegerNumber.of(-3),
          IntegerNumber.two,
        );
        check(doubleRoot)
            .unorderedEquals([IntegerNumber.one, IntegerNumber.of(-2)]);

        // Rational sqrt(delta) and RealNumber coefficients in realCubeRoot
        final rationalDelta = solveCubic(
          IntegerNumber.one,
          IntegerNumber.zero,
          IntegerNumber.of(6),
          IntegerNumber.two,
        );
        check(rationalDelta.length).equals(3);
        for (final r in rationalDelta) {
          final z = r.evaluateComplex();
          check((z * z * z + z * const Complex(6.0) + const Complex(2.0)).abs())
              .isLessThan(1e-10);
        }

        final realDelta = solveCubic(
          IntegerNumber.one,
          IntegerNumber.zero,
          const RealNumber(1.0),
          const RealNumber(1.0),
        );
        check(realDelta.length).equals(3);
        for (final r in realDelta) {
          final z = r.evaluateComplex();
          check((z * z * z + z + Complex.one).abs()).isLessThan(1e-10);
        }

        // Symbolic delta in solveCubic
        final symCubic = solveCubic(
          IntegerNumber.one,
          IntegerNumber.zero,
          const Variable('p'),
          const Variable('q'),
        );
        check(symCubic.length).equals(3);
      },
    );
  });

  group('Biquadratic matching, coefficient extraction, and root helpers', () {
    test(
      'matchBiquadratic and solveBiquadratic handle variable collisions',
      () {
        check(matchBiquadratic(Expr.parse('sin(x)'), 'x')).isNull;
        check(matchBiquadratic(Expr.parse('x^4 + x^3 - 1'), 'x')).isNull;
        check(matchBiquadratic(Expr.parse('x^2 - 1'), 'x')).isNull;

        final bq = matchBiquadratic(Expr.parse('2*x^4 - 10*x^2 + 8'), 'x');
        check(bq).isNotNull();

        final unexpBq = matchBiquadratic(Expr.parse('(x^2 + 1)^2 - 9'), 'x');
        check(unexpBq).isNotNull();
        check(unexpBq!.a).equals(IntegerNumber.one);
        check(unexpBq.b).equals(IntegerNumber.two);
        check(unexpBq.c).equals(IntegerNumber.of(-8));

        // Variable named '_u' to exercise internal variable renaming
        final rootsU = solveBiquadratic(
          IntegerNumber.one,
          IntegerNumber.of(-5),
          IntegerNumber.of(4),
          '_u',
        );
        check(rootsU).unorderedEquals([
          IntegerNumber.of(-2),
          IntegerNumber.negativeOne,
          IntegerNumber.one,
          IntegerNumber.two,
        ]);
      },
    );

    test('extractPolynomialCoefficients handles constants and polynomials', () {
      check(extractPolynomialCoefficients(IntegerNumber.zero, 'x'))
          .isNotNull()
          .deepEquals({0: IntegerNumber.zero});
      check(extractPolynomialCoefficients(IntegerNumber.of(7), 'x'))
          .isNotNull()
          .deepEquals({0: IntegerNumber.of(7)});
      check(extractPolynomialCoefficients(Expr.parse('1 / x'), 'x')).isNull;
    });

    test('sqrtConstant and rootConstant cover all cases', () {
      check(sqrtConstant(RationalNumber(4, 9))).equals(RationalNumber(2, 3));
      check(sqrtConstant(RationalNumber(2, 3)))
          .equals(Pow.of(RationalNumber(2, 3), FractionNumber.half).simplify());

      check(rootConstant(RationalNumber(-8, 27), 3))
          .equals(RationalNumber(-2, 3));
      check(rootConstant(RationalNumber(8, 27), 3))
          .equals(RationalNumber(2, 3));
      check(rootConstant(IntegerNumber.of(5), 3))
          .equals(Pow.of(IntegerNumber.of(5), FractionNumber.third).simplify());
      check(rootConstant(const RealNumber(-8.0), 3))
          .equals(const RealNumber(-2.0));
      check(rootConstant(const Variable('a'), 3))
          .equals(Pow.of(const Variable('a'), FractionNumber.third));
    });
  });
}
