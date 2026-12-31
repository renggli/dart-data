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
      ], type: exprDataType);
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
          type: exprDataType,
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
        ], type: exprDataType);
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
      ], type: exprDataType);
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
      ], type: exprDataType);
      final forcing = Vector<Expr>.fromList([
        IntegerNumber.zero,
        IntegerNumber.one,
      ], type: exprDataType);
      final x0 = Vector<Expr>.fromList([
        IntegerNumber.zero,
        IntegerNumber.zero,
      ], type: exprDataType);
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
        ], type: exprDataType);
        _verifyOdeSolution(
          a,
          Vector<Expr>.fromList([
            general['x']!,
            general['y']!,
          ], type: exprDataType),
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
          Vector<Expr>.fromList([ivp['x']!, ivp['y']!], type: exprDataType),
          't',
        );
      },
    );

    test('validates arguments and rejects non-constant coefficients', () {
      final nonSquare = Matrix<Expr>.filled(
        1,
        2,
        IntegerNumber.one,
        type: exprDataType,
      );
      check(() => nonSquare.expm('t')).throws<ArgumentError>();

      final timeDep = Matrix<Expr>.fromRows([
        [const Variable('t')],
      ], type: exprDataType);
      check(() => timeDep.expm('t')).throws<ArgumentError>();
    });
  });
}
