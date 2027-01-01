import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void _verifyOdeSolution(
  Matrix<Expr> a,
  Vector<Expr> sol,
  String t, {
  Vector<Expr>? forcing,
}) {
  final n = a.rowCount;
  for (var i = 0; i < n; i++) {
    final lhs = sol.getUnchecked(i).derivative(t).simplify();
    var rhs = forcing?.getUnchecked(i) ?? IntegerNumber.zero;
    for (var j = 0; j < n; j++) {
      rhs = rhs + a.getUnchecked(i, j) * sol.getUnchecked(j);
    }
    final residual = (lhs - rhs).expand().simplify();
    check(
      residual,
      because: 'Row $i residual was $residual (lhs=$lhs, rhs=$rhs)',
    ).equals(IntegerNumber.zero);
  }
}

void main() {
  group('OdeSystemMatrixExtension.expm', () {
    test('computes exp(A * t) for distinct real eigenvalues', () {
      final a = Matrix<Expr>.fromRows([
        [IntegerNumber.one, IntegerNumber.two],
        [IntegerNumber.two, IntegerNumber.one],
      ], type: ExprDataType.instance);
      final phi = a.expm('t');
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 2; c++) {
          final at0 = phi
              .getUnchecked(r, c)
              .substitute('t', IntegerNumber.zero)
              .simplify();
          check(at0).equals(r == c ? IntegerNumber.one : IntegerNumber.zero);
        }
      }
      for (var c = 0; c < 2; c++) {
        final col = Vector<Expr>.generate(
          2,
          (r) => phi.getUnchecked(r, c),
          type: ExprDataType.instance,
        );
        _verifyOdeSolution(a, col, 't');
      }
    });

    test(
      'computes exp(A * t) for defective Jordan block (repeated eigenvalues)',
      () {
        final a = Matrix<Expr>.fromRows([
          [IntegerNumber.two, IntegerNumber.one, IntegerNumber.zero],
          [IntegerNumber.zero, IntegerNumber.two, IntegerNumber.one],
          [IntegerNumber.zero, IntegerNumber.zero, IntegerNumber.two],
        ], type: ExprDataType.instance);
        final phi = a.expm('t');
        final exp2t = Expr.parse('e^(2*t)');
        check(phi.getUnchecked(0, 0)).equals(exp2t);
        check((phi.getUnchecked(0, 1) - Expr.parse('t * e^(2*t)')).simplify())
            .equals(IntegerNumber.zero);
        check(
          (phi.getUnchecked(0, 2) - Expr.parse('t^2 * e^(2*t) / 2')).simplify(),
        ).equals(IntegerNumber.zero);
        check(phi.getUnchecked(1, 0)).equals(IntegerNumber.zero);
        check(phi.getUnchecked(2, 2)).equals(exp2t);
      },
    );

    test('computes real trigonometric exp(A * t) for complex-conjugate eigenvalues', () {
      final a = Matrix<Expr>.fromRows([
        [IntegerNumber.zero, IntegerNumber.negativeOne],
        [IntegerNumber.one, IntegerNumber.zero],
      ], type: ExprDataType.instance);
      final phi = a.expm('t');
      check((phi.getUnchecked(0, 0) - Expr.parse('cos(t)')).simplify())
          .equals(IntegerNumber.zero);
      check((phi.getUnchecked(0, 1) + Expr.parse('sin(t)')).simplify())
          .equals(IntegerNumber.zero);
      check((phi.getUnchecked(1, 0) - Expr.parse('sin(t)')).simplify())
          .equals(IntegerNumber.zero);
      check((phi.getUnchecked(1, 1) - Expr.parse('cos(t)')).simplify())
          .equals(IntegerNumber.zero);
    });
  });

  group('solveOdeSystem', () {
    test('solves homogeneous and forced matrix ODE systems with IVP', () {
      final a = Matrix<Expr>.fromRows([
        [IntegerNumber.zero, IntegerNumber.one],
        [IntegerNumber.negativeOne, IntegerNumber.zero],
      ], type: ExprDataType.instance);
      final forcing = Vector<Expr>.fromList([
        IntegerNumber.zero,
        IntegerNumber.one,
      ], type: ExprDataType.instance);
      final x0 = Vector<Expr>.fromList([
        IntegerNumber.zero,
        IntegerNumber.zero,
      ], type: ExprDataType.instance);
      final sol = a.solveOdeSystem(
        independent: 't',
        forcing: forcing,
        initialValues: x0,
      );
      _verifyOdeSolution(a, sol, 't', forcing: forcing);
      check(sol.getUnchecked(0).substitute('t', IntegerNumber.zero).simplify())
          .equals(IntegerNumber.zero);
      check(sol.getUnchecked(1).substitute('t', IntegerNumber.zero).simplify())
          .equals(IntegerNumber.zero);
      check((sol.getUnchecked(0) - Expr.parse('1 - cos(t)')).simplify())
          .equals(IntegerNumber.zero);
      check((sol.getUnchecked(1) - Expr.parse('sin(t)')).simplify())
          .equals(IntegerNumber.zero);
    });

    test(
      'solves coupled equation list with general constants and initial values',
      () {
        const x = Variable('x');
        const y = Variable('y');
        final eqs = [
          Relational.equal(Derivative(x, 't'), IntegerNumber.of(3) * x - y),
          Relational.equal(Derivative(y, 't'), x + y),
        ];

        final general = eqs.solveOdeSystem(
          dependents: const ['x', 'y'],
          independent: 't',
        );
        check(general.keys).unorderedEquals(['x', 'y']);
        final a = Matrix<Expr>.fromRows([
          [IntegerNumber.of(3), IntegerNumber.negativeOne],
          [IntegerNumber.one, IntegerNumber.one],
        ], type: ExprDataType.instance);
        _verifyOdeSolution(
          a,
          Vector<Expr>.fromList([
            general['x']!,
            general['y']!,
          ], type: ExprDataType.instance),
          't',
        );

        final ivp = eqs.solveOdeSystem(
          dependents: const ['x', 'y'],
          independent: 't',
          at: 0,
          initialValues: {'x': 1, 'y': 0},
        );
        check(ivp['x']!.substitute('t', IntegerNumber.zero).simplify())
            .equals(IntegerNumber.one);
        check(ivp['y']!.substitute('t', IntegerNumber.zero).simplify())
            .equals(IntegerNumber.zero);
        _verifyOdeSolution(
          a,
          Vector<Expr>.fromList([
            ivp['x']!,
            ivp['y']!,
          ], type: ExprDataType.instance),
          't',
        );
      },
    );

    test('validates arguments and rejects non-constant coefficients', () {
      final nonSquare = Matrix<Expr>.filled(
        1,
        2,
        IntegerNumber.one,
        type: ExprDataType.instance,
      );
      check(() => nonSquare.expm('t')).throws<ArgumentError>();

      final timeDep = Matrix<Expr>.fromRows([
        [const Variable('t')],
      ], type: ExprDataType.instance);
      check(() => timeDep.expm('t')).throws<ArgumentError>();

      // Empty 0x0 matrix expm and matrix ODE system.
      final emptyMat = Matrix<Expr>.filled(
        0,
        0,
        IntegerNumber.zero,
        type: ExprDataType.instance,
      );
      check(emptyMat.expm('t').rowCount).equals(0);
      check(emptyMat.solveOdeSystem(independent: 't').length).equals(0);

      // Non-square, forcing mismatch, initialValues mismatch on solveOdeSystem.
      check(() => nonSquare.solveOdeSystem(independent: 't'))
          .throws<ArgumentError>();
      final mat2 = Matrix<Expr>.identity(2, type: ExprDataType.instance);
      check(
        () => mat2.solveOdeSystem(
          independent: 't',
          forcing: Vector<Expr>.fromList([
            IntegerNumber.one,
          ], type: ExprDataType.instance),
        ),
      ).throws<ArgumentError>();
      check(
        () => mat2.solveOdeSystem(
          independent: 't',
          initialValues: Vector<Expr>.fromList([
            IntegerNumber.one,
          ], type: ExprDataType.instance),
        ),
      ).throws<ArgumentError>();
    });

    test(
      'computes expm for complex matrix and 3x3 mixed-multiplicity matrix',
      () {
        // Complex matrix triggers expandEuler = false branch.
        final cMat = Matrix<Expr>.fromRows([
          [ComplexNumber.i, IntegerNumber.zero],
          [IntegerNumber.zero, IntegerNumber.zero],
        ], type: ExprDataType.instance);
        final cExp = cMat.expm('t');
        check(cExp.getUnchecked(0, 0).simplify())
            .equals(Expr.parse('e^(i * t)').simplify());
        check(cExp.getUnchecked(1, 1).simplify()).equals(IntegerNumber.one);

        // 3x3 upper triangular with eigenvalues [1, 2, 1] merges Putzer terms.
        final tri = Matrix<Expr>.fromRows([
          [IntegerNumber.one, IntegerNumber.one, IntegerNumber.zero],
          [IntegerNumber.zero, IntegerNumber.two, IntegerNumber.one],
          [IntegerNumber.zero, IntegerNumber.zero, IntegerNumber.one],
        ], type: ExprDataType.instance);
        final triExp = tri.expm('t');
        // Verify d/dt exp(A*t) == A * exp(A*t) at t = 0.3.
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 3; c++) {
            final lhs = triExp.getUnchecked(r, c).derivative('t');
            Expr rhs = IntegerNumber.zero;
            for (var k = 0; k < 3; k++) {
              rhs = rhs + tri.getUnchecked(r, k) * triExp.getUnchecked(k, c);
            }
            final diff =
                (lhs - rhs)
                        .substitute('t', RealNumber.fromDouble(0.3))
                        .approximate()
                    as RealNumeric;
            check(diff.toDouble().abs()).isLessThan(1e-9);
          }
        }
      },
    );

    test('solves coupled equation systems with non-identity M, coerced initialValues, and validates errors', () {
      // Empty dependents returns empty map.
      check(
        const <Expr>[].solveOdeSystem(dependents: const [], independent: 't'),
      ).isEmpty;

      // Non-identity derivative matrix M: 2*dx/dt + dy/dt = x, dx/dt + dy/dt = y
      // plus implicit = 0 expression (not Relational) and BigInt/double/String initialValues.
      const x = Variable('x');
      const y = Variable('y');
      const t = Variable('t');
      final dx = Derivative(x, 't');
      final dy = Derivative(y, 't');
      final eqs = [
        Relational.equal(IntegerNumber.two * dx + dy, x),
        dx + dy - y,
      ];
      final sol = eqs.solveOdeSystem(
        dependents: const ['x', 'y'],
        independent: 't',
        at: BigInt.zero,
        initialValues: {'x': 1.0, 'y': '2'},
      );
      final x0 =
          sol['x']!.substitute('t', IntegerNumber.zero).approximate()
              as RealNumeric;
      final y0 =
          sol['y']!.substitute('t', IntegerNumber.zero).approximate()
              as RealNumeric;
      check(x0.toDouble()).isCloseTo(1.0, 1e-9);
      check(y0.toDouble()).isCloseTo(2.0, 1e-9);

      // Validation errors for solveOdeSystem.
      check(
        () =>
            [Relational.equal(dx, x)]
                .solveOdeSystem(dependents: const ['x', 'y'], independent: 't'),
      ).throws<ArgumentError>();
      check(
        () => [
          Relational.equal(dx, x),
          Relational.equal(dx, x),
        ].solveOdeSystem(dependents: const ['x', 'x'], independent: 't'),
      ).throws<ArgumentError>();
      check(
        () =>
            [Relational.equal(Derivative(t, 't'), t)]
                .solveOdeSystem(dependents: const ['t'], independent: 't'),
      ).throws<ArgumentError>();
      check(
        () =>
            [Relational.lessThan(dx, x)]
                .solveOdeSystem(dependents: const ['x'], independent: 't'),
      ).throws<ArgumentError>();
      check(
        () =>
            [Relational.equal(Pow.of(dx, IntegerNumber.two), x)]
                .solveOdeSystem(dependents: const ['x'], independent: 't'),
      ).throws<UnsupportedError>();
      check(
        () =>
            [Relational.equal(dx, Pow.of(x, IntegerNumber.two))]
                .solveOdeSystem(dependents: const ['x'], independent: 't'),
      ).throws<UnsupportedError>();
      check(
        () =>
            [Relational.equal(dx, t * x)]
                .solveOdeSystem(dependents: const ['x'], independent: 't'),
      ).throws<UnsupportedError>();
      check(
        () => [
          Relational.equal(dx + dy, x),
          Relational.equal(dx + dy, y),
        ].solveOdeSystem(dependents: const ['x', 'y'], independent: 't'),
      ).throws<UnsupportedError>();
      check(
        () =>
            [Relational.equal(Derivative(x, 't', order: 2), x)]
                .solveOdeSystem(dependents: const ['x'], independent: 't'),
      ).throws<UnsupportedError>();
      check(
        () => [Relational.equal(dx, x)].solveOdeSystem(
          dependents: const ['x'],
          independent: 't',
          initialValues: const {},
        ),
      ).throws<ArgumentError>();
      check(
        () => [Relational.equal(dx, x)].solveOdeSystem(
          dependents: const ['x'],
          independent: 't',
          initialValues: {'x': Object()},
        ),
      ).throws<ArgumentError>();
    });
  });
}
