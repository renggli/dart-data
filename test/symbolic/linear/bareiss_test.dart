import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/src/symbolic/linear/bareiss.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('BareissEngine base cases and pivoting', () {
    test('handles 0x0, 1x1, 2x2, non-square error, row swaps, and singular matrices', () {
      const x = Variable('x');
      final m0 = Matrix<Expr>.filled(
        0,
        0,
        IntegerNumber.zero,
        type: ExprDataType.instance,
      );
      check(m0.determinant()).equals(IntegerNumber.one);

      final m1 = Matrix<Expr>.fromRows([
        [x + IntegerNumber.two],
      ], type: ExprDataType.instance);
      check(m1.determinant()).equals((x + IntegerNumber.two).simplify());

      final m2 = Matrix<Expr>.fromRows([
        [x, IntegerNumber.one],
        [IntegerNumber.two, x],
      ], type: ExprDataType.instance);
      check(m2.determinant().toString()).equals('-2 + x ^ 2');

      final rect = Matrix<Expr>.filled(
        2,
        3,
        IntegerNumber.one,
        type: ExprDataType.instance,
      );
      check(rect.determinant).throws<ArgumentError>();

      // 3x3 matrix requiring row swap (zero at (0,0))
      final swapMat = Matrix<Expr>.fromRows([
        [IntegerNumber.zero, IntegerNumber.one, IntegerNumber.two],
        [IntegerNumber.one, IntegerNumber.two, IntegerNumber.of(3)],
        [IntegerNumber.of(3), IntegerNumber.of(4), IntegerNumber.of(6)],
      ], type: ExprDataType.instance);
      check(swapMat.determinant()).equals(IntegerNumber.negativeOne);

      // 3x3 singular matrix with zero column
      final zeroCol = Matrix<Expr>.fromRows([
        [IntegerNumber.zero, IntegerNumber.one, IntegerNumber.two],
        [IntegerNumber.zero, IntegerNumber.two, IntegerNumber.of(3)],
        [IntegerNumber.zero, IntegerNumber.of(3), IntegerNumber.of(4)],
      ], type: ExprDataType.instance);
      check(zeroCol.determinant()).equals(IntegerNumber.zero);
    });
  });

  group('BareissEngine fraction-free division paths (3x3 and 4x4)', () {
    test(
      'divides by 1, -1, numeric, monomial, and factored univariate pivots',
      () {
        const x = Variable('x');
        const y = Variable('y');
        const z = Variable('z');

        // Pivot = -1
        final mNegOne = Matrix<Expr>.fromRows([
          [IntegerNumber.negativeOne, IntegerNumber.two, IntegerNumber.one],
          [IntegerNumber.two, IntegerNumber.of(3), IntegerNumber.of(4)],
          [IntegerNumber.one, IntegerNumber.of(5), IntegerNumber.of(6)],
        ], type: ExprDataType.instance);
        check(mNegOne.determinant()).equals(IntegerNumber.of(-7));

        // Pivot = x (monomial division path on multivariate terms)
        final mMonomial = Matrix<Expr>.fromRows([
          [x, y, z],
          [IntegerNumber.one, x + y, z],
          [IntegerNumber.two, y, x + z],
        ], type: ExprDataType.instance);
        final expectedMon =
            (x * (x + y) * (x + z) +
                    IntegerNumber.two * y * z +
                    y * z -
                    IntegerNumber.two * z * (x + y) -
                    x * y * z -
                    y * (x + z))
                .expand()
                .simplify();
        check((mMonomial.determinant() - expectedMon).expand().simplify())
            .equals(IntegerNumber.zero);

        // Pivot = x + 1 (univariate factored cancellation path)
        final mFactored = Matrix<Expr>.fromRows([
          [x + IntegerNumber.one, IntegerNumber.two, IntegerNumber.one],
          [IntegerNumber.one, x + IntegerNumber.two, IntegerNumber.one],
          [IntegerNumber.one, IntegerNumber.one, x + IntegerNumber.of(3)],
        ], type: ExprDataType.instance);
        check(mFactored.determinant().toString())
            .equals('7 * x + 6 * x ^ 2 + x ^ 3');

        // Pivot = x * (x + 1) (sequential factor division path on multivariate 3x3)
        final pSeq = x * (y + IntegerNumber.one);
        final mSeq = Matrix<Expr>.fromRows([
          [pSeq, y, z],
          [x, y + z, IntegerNumber.one],
          [IntegerNumber.one, z, x + y],
        ], type: ExprDataType.instance);
        final expectedSeq =
            (pSeq * ((y + z) * (x + y) - z) -
                    y * (x * (x + y) - IntegerNumber.one) +
                    z * (x * z - (y + z)))
                .expand()
                .simplify();
        check((mSeq.determinant() - expectedSeq).expand().simplify())
            .equals(IntegerNumber.zero);
      },
    );

    test('executes polynomial long division for monic, rational, constant, and symbolic leading coefficients', () {
      const x = Variable('x');
      const y = Variable('y');
      const z = Variable('z');

      for (final pivot in <Expr>[
        x + y + IntegerNumber.one,
        -x + y + IntegerNumber.one,
        IntegerNumber.two * x + IntegerNumber.of(3) * y + IntegerNumber.one,
        Constant.pi * x + Constant.e * y + IntegerNumber.one,
        (y + IntegerNumber.one) * Pow.of(x, IntegerNumber.two) + z,
        Pow.of(x + y + IntegerNumber.one, IntegerNumber.two),
      ]) {
        final m = Matrix<Expr>.fromRows([
          [pivot, x + IntegerNumber.one, y + IntegerNumber.one],
          [y, z + IntegerNumber.one, x],
          [z, x, y + IntegerNumber.two],
        ], type: ExprDataType.instance);
        final det = m.determinant();
        final expected =
            (pivot *
                        ((z + IntegerNumber.one) * (y + IntegerNumber.two) -
                            x * x) -
                    (x + IntegerNumber.one) *
                        (y * (y + IntegerNumber.two) - x * z) +
                    (y + IntegerNumber.one) *
                        (x * y - z * (z + IntegerNumber.one)))
                .expand()
                .simplify();
        check((det - expected).expand().simplify()).equals(IntegerNumber.zero);
      }

      // 4x4 symbolic matrix exercising multi-step Bareiss elimination
      final m4 = Matrix<Expr>.fromRows([
        [x + y, IntegerNumber.one, IntegerNumber.zero, IntegerNumber.zero],
        [IntegerNumber.one, x + y, IntegerNumber.one, IntegerNumber.zero],
        [IntegerNumber.zero, IntegerNumber.one, x + z, IntegerNumber.one],
        [IntegerNumber.zero, IntegerNumber.zero, IntegerNumber.one, y + z],
      ], type: ExprDataType.instance);
      final det4 = m4.determinant();
      check(det4.freeVariables).unorderedEquals({'x', 'y', 'z'});
    });

    test('BareissEngine.solve handles consistent, inconsistent, and singular systems', () {
      const engine = BareissEngine();
      final syntax = ExprSyntax.standard;
      final a = syntax.parseMatrix('[[2, 1], [1, 3]]');
      final b = syntax.parseVector('[5, 5]');
      check(engine.solve(a, b)!.format()).equals('[2, 1]');

      final singular = syntax.parseMatrix('[[1, 2], [2, 4]]');
      check(engine.solve(singular, b)).isNull;
      check(() => engine.solve(a, syntax.parseVector('[1, 2, 3]')))
          .throws<ArgumentError>();
      check(() => engine.solve(a, syntax.parseMatrix('[[1], [2], [3]]')))
          .throws<ArgumentError>();
      check(() => engine.solve(a, 'invalid')).throws<ArgumentError>();
    });

    test('detects zero rational pivots and evaluates rank and rowEchelon', () {
      const x = Variable('x');
      const engine = BareissEngine();

      // Matrix with rational function entries where row 3 is row 1 + row 2
      final r1 = [IntegerNumber.one, x, IntegerNumber.two];
      final r2 = [
        (IntegerNumber.two * x + IntegerNumber.one) / x,
        IntegerNumber.of(3),
        IntegerNumber.of(4),
      ];
      final r3 = [
        (r1[0] + r2[0]).simplify(),
        (r1[1] + r2[1]).simplify(),
        (r1[2] + r2[2]).simplify(),
      ];
      final m = Matrix<Expr>.fromRows([
        r1,
        r2,
        r3,
      ], type: ExprDataType.instance);

      final rref = engine.rowEchelonWithPivots(m);
      check(rref.pivotColumns).deepEquals([0, 1]);
      check(m.rank()).equals(2);
      check(m.nullSpace().length).equals(1);

      // Algebraic zero rational pivot directly
      final zeroRat = Expr.parse(
        '4 - (2*x + 1)/x - (3 - (2*x + 1)/x)*(2*x - 1)/(x - 1)',
      );
      final mZeroPivot = Matrix<Expr>.fromRows([
        [IntegerNumber.one, IntegerNumber.zero, IntegerNumber.one],
        [IntegerNumber.zero, IntegerNumber.one, IntegerNumber.one],
        [IntegerNumber.zero, IntegerNumber.zero, zeroRat],
      ], type: ExprDataType.instance);
      final rrefZero = engine.rowEchelonWithPivots(mZeroPivot);
      check(rrefZero.pivotColumns).deepEquals([0, 1]);
      check(mZeroPivot.rank()).equals(2);
      check(mZeroPivot.nullSpace().length).equals(1);
    });

    test(
      'preserves empty 0xn and nx0 matrix shapes and forwards assumptions',
      () {
        final zeroByThree = Matrix<Expr>.filled(
          0,
          3,
          IntegerNumber.zero,
          type: ExprDataType.instance,
        );
        check(zeroByThree.rowEchelon().rowCount).equals(0);
        check(zeroByThree.rowEchelon().columnCount).equals(3);
        check(zeroByThree.rank()).equals(0);

        const posX = Assumptions(domains: {'x': VariableDomain.positive});
        final m = Matrix<Expr>.fromRows([
          [Expr.parse('sqrt(x^2)'), Expr.parse('-abs(x)')],
          [IntegerNumber.one, IntegerNumber.negativeOne],
        ], type: ExprDataType.instance);
        check(m.rank(assumptions: posX)).equals(1);
        check(m.nullSpace(assumptions: posX).length).equals(1);
      },
    );

    test('BareissEngine.solveBounded matches solve on small systems and bails out under tight node bounds', () {
      const engine = BareissEngine();
      final syntax = ExprSyntax.standard;
      final a = syntax.parseMatrix('[[a, b], [c, d]]');
      final b = syntax.parseMatrix('[[1], [0]]');
      final solved = engine.solveBounded(a, b);
      final expected = engine.solve<Matrix<Expr>>(a, b);
      check(solved).isNotNull();
      check(solved!.format()).equals(expected!.format());

      final bailed = engine.solveBounded(a, b, maxCellNodes: 3);
      check(bailed).isNull;
      check(engine.solveBounded(a, b, maxOperations: 1)).isNull;

      check(
        () => engine.solve<Matrix<Expr>>(
          Matrix.identity(2, type: ExprDataType.instance),
          Matrix.identity(3, type: ExprDataType.instance),
        ),
      ).throws<ArgumentError>();

      final mPos = syntax.parseMatrix('[[-1, x], [x, x + 1]]');
      final rPos = syntax.parseMatrix('[[1], [x]]');
      final solPos = engine.solve<Matrix<Expr>>(
        mPos,
        rPos,
        assumptions: Assumptions.positive,
      );
      check(solPos).isNotNull();

      check(
        () => engine.solveBounded(
          a,
          Matrix.identity(3, type: ExprDataType.instance),
        ),
      ).throws<ArgumentError>();

      const x = Variable('x');
      const y = Variable('y');
      const z = Variable('z');
      for (final pivot in <Expr>[
        -x + y + IntegerNumber.one,
        IntegerNumber.two * x + IntegerNumber.of(3) * y + IntegerNumber.one,
      ]) {
        final mAssumed = Matrix<Expr>.fromRows([
          [pivot, x + IntegerNumber.one, y + IntegerNumber.one],
          [y, z + IntegerNumber.one, x],
          [z, x, y + IntegerNumber.two],
        ], type: ExprDataType.instance);
        final detAssumed = mAssumed.determinant(
          assumptions: Assumptions.positive,
        );
        check(detAssumed.freeVariables.isNotEmpty).isTrue;
      }

      // Constant quotient in polynomial long division (qCoeffs.length == 1 && key 0)
      final mConstQuot = Matrix<Expr>.fromRows([
        [x + IntegerNumber.one, x, IntegerNumber.one],
        [IntegerNumber.one, IntegerNumber.one, IntegerNumber.zero],
        [IntegerNumber.zero, IntegerNumber.one, y],
      ], type: ExprDataType.instance);
      check(mConstQuot.determinant())
          .equals((y + IntegerNumber.one).simplify());

      // Non-polynomial factored & non-factorable transcendental pivots
      final mTrigSeq2 = Matrix<Expr>.fromRows([
        [
          Fn.sin(x) * (x + IntegerNumber.one),
          IntegerNumber.of(3) * Fn.sin(x),
          y + Fn.cos(z),
        ],
        [x + IntegerNumber.one, IntegerNumber.two, IntegerNumber.one],
        [x + IntegerNumber.one, IntegerNumber.one, IntegerNumber.two],
      ], type: ExprDataType.instance);
      check(mTrigSeq2.determinant().freeVariables)
          .unorderedEquals({'x', 'y', 'z'});

      // Rational entries inducing _hasDiv inside _divideByVariable
      final mDivCoeff = Matrix<Expr>.fromRows([
        [x + IntegerNumber.one, IntegerNumber.one / y, IntegerNumber.one],
        [IntegerNumber.one / y, x + IntegerNumber.two, IntegerNumber.one],
        [IntegerNumber.one, IntegerNumber.one, x + IntegerNumber.of(3)],
      ], type: ExprDataType.instance);
      check(mDivCoeff.determinant().freeVariables).unorderedEquals({'x', 'y'});

      // Non-polynomial factored & non-factorable transcendental pivots
      final mTrigSeq = Matrix<Expr>.fromRows([
        [
          Fn.sin(x) * (x + IntegerNumber.one),
          x + IntegerNumber.one,
          IntegerNumber.one,
        ],
        [Fn.sin(x), Fn.cos(x), IntegerNumber.one],
        [IntegerNumber.one, IntegerNumber.one, Fn.cos(x) + IntegerNumber.one],
      ], type: ExprDataType.instance);
      check(mTrigSeq.determinant().freeVariables).unorderedEquals({'x'});

      final mTrigFallback = Matrix<Expr>.fromRows([
        [Fn.sin(x) + IntegerNumber.one, IntegerNumber.one, IntegerNumber.zero],
        [IntegerNumber.one, Fn.cos(x), IntegerNumber.one],
        [IntegerNumber.zero, IntegerNumber.one, Fn.sin(x) + IntegerNumber.two],
      ], type: ExprDataType.instance);
      check(mTrigFallback.determinant().freeVariables).unorderedEquals({'x'});

      // Sequential factor division fallback when num.factor() leaves bivariate poly+trig unfactored
      final mSeqDiv = Matrix<Expr>.fromRows([
        [
          (y + IntegerNumber.one) * (Fn.sin(x) + IntegerNumber.one),
          y + IntegerNumber.one,
          Fn.sin(x) + IntegerNumber.one,
        ],
        [IntegerNumber.one, IntegerNumber.two, IntegerNumber.of(3)],
        [IntegerNumber.one, IntegerNumber.of(3), IntegerNumber.of(5)],
      ], type: ExprDataType.instance);
      final detSeqDiv = mSeqDiv.determinant();
      check(detSeqDiv.freeVariables).unorderedEquals({'x', 'y'});
      check(detSeqDiv.evaluate(context: {'x': 0.5, 'y': 2.0})).isCloseTo(
        ((2.0 + 1.0) * (math.sin(0.5) + 1.0)) * (2 * 5 - 3 * 3) -
            (2.0 + 1.0) * (1 * 5 - 3 * 1) +
            (math.sin(0.5) + 1.0) * (1 * 3 - 2 * 1),
        1e-12,
      );
    });
  });
}
