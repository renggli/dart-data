import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

/// Integrates [f] with respect to [variable], checks that the result is not an
/// unevaluated [Integral], and verifies `d/dx(antideriv) == f` numerically at
/// each point in [points] (merged with optional [params]).
void verifyAntiderivative(
  Expr f, {
  String variable = 'x',
  List<double> points = const [0.4, 0.7, 1.3],
  Map<String, double> params = const {},
  double tolerance = 1e-8,
  Assumptions assumptions = Assumptions.none,
}) {
  final antideriv = f.integrate(variable, assumptions: assumptions);
  check(antideriv).isNotA<Integral>();
  final diff = antideriv.derivative(variable);
  for (final pt in points) {
    final env = params.isEmpty ? {variable: pt} : {...params, variable: pt};
    check(diff.evaluate(context: env))
        .isCloseTo(f.evaluate(context: env), tolerance);
  }
}

/// Integrates [expr] with respect to [variable], checks that no [Integral] node
/// remains anywhere in the AST, and verifies `d/dx(antideriv) == expr` at [env].
void verifyIndefinite(
  Expr expr, {
  String variable = 'x',
  Map<String, double> env = const {'x': 0.5},
  Assumptions assumptions = Assumptions.none,
  double tol = 1e-7,
}) {
  final anti = expr.integrate(variable, assumptions: assumptions);
  check(anti.anyNode((n) => n is Integral)).isFalse;
  check(
    (anti.derivative(variable).evaluate(context: env) -
            expr.evaluate(context: env))
        .abs(),
  ).isCloseTo(0.0, tol);
}

/// Parses [source], integrates with respect to [variable], checks that no
/// [Integral] node remains, and verifies the derivative at [realEnv] (and
/// optionally [complexEnv]).
void verifyNoIntegralAndDerivative(
  String source, {
  String variable = 'x',
  required Map<String, Object> realEnv,
  Map<String, Object>? complexEnv,
  double tolerance = 1e-7,
  Assumptions assumptions = Assumptions.none,
}) {
  final integrand = Expr.parse(source);
  final antideriv = integrand.integrate(variable, assumptions: assumptions);
  check(antideriv.anyNode((n) => n is Integral)).isFalse;
  final deriv = antideriv.derivative(variable);
  final realMap = realEnv.map((k, v) => MapEntry(k, (v as num).toDouble()));
  check(
    (deriv.evaluate(context: realMap) - integrand.evaluate(context: realMap))
        .abs(),
  ).isCloseTo(0.0, tolerance);
  if (complexEnv != null) {
    final cMap = complexEnv.map(
      (k, v) => MapEntry(k, v is Complex ? v : Complex((v as num).toDouble())),
    );
    check(
      (deriv.evaluateComplex(context: cMap) -
              integrand.evaluateComplex(context: cMap))
          .abs(),
    ).isCloseTo(0.0, tolerance);
  }
}
