import 'package:checks/checks.dart';
import 'package:data/src/symbolic/algebra/helpers.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Algebra helper utilities', () {
    test('generates fresh variable names avoiding existing collisions', () {
      check(freshVariable('x', const {'y'})).equals('x');
      check(freshVariable('x', const {'x'})).equals('x_1');
      check(freshVariable('x', const {'x', 'x_1', 'x_2'})).equals('x_3');
    });

    test('checks AST node budget threshold', () {
      const x = Variable('x');
      check(exceedsNodeBudget(x, 5)).isFalse;
      check(exceedsNodeBudget(x + IntegerNumber.one, 3)).isTrue;
    });

    test(
      'extracts polynomial coefficients when variable cancels after expansion',
      () {
        final zeroAfterExpand = extractPolynomialCoefficients(
          Expr.parse('(x + 1)^2 - x^2 - 2*x - 1'),
          'x',
        );
        check(zeroAfterExpand).isNotNull().deepEquals({0: IntegerNumber.zero});

        final constAfterExpand = extractPolynomialCoefficients(
          Expr.parse('(x + 1)^2 - x^2 - 2*x'),
          'x',
        );
        check(constAfterExpand).isNotNull().deepEquals({0: IntegerNumber.one});
      },
    );

    test('computes max polynomial degree across non-zero coefficients', () {
      check(maxPolynomialDegree({0: IntegerNumber.zero})).equals(-1);
      check(
        maxPolynomialDegree({
          0: IntegerNumber.one,
          2: IntegerNumber.of(3),
          4: IntegerNumber.zero,
        }),
      ).equals(2);
    });
  });
}
