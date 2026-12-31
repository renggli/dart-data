import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

/// Integrates [f] with respect to [variable], checks that no unevaluated
/// [Integral] node remains anywhere in the AST, and verifies numerically that
/// the derivative of the antiderivative with respect to [variable] matches [f].
///
/// Evaluates at [env] when provided, or at each point in [points] merged with
/// optional [params]. When [complexEnv] is provided, also checks complex
/// evaluation at [complexEnv].
void verifyAntiderivative(
  Expr f, {
  String variable = 'x',
  List<double> points = const [0.4, 0.7, 1.3],
  Map<String, double> params = const {},
  Map<String, num>? env,
  Map<String, Object>? complexEnv,
  double tolerance = 1e-8,
  Assumptions assumptions = Assumptions.none,
}) {
  if (env == null && points.isEmpty) {
    throw ArgumentError.value(
      points,
      'points',
      'Must provide at least one evaluation point when env is null.',
    );
  }
  final antideriv = f.integrate(variable, assumptions: assumptions);
  check(antideriv.anyNode((n) => n is Integral)).isFalse;
  final diff = antideriv.derivative(variable);
  if (env != null) {
    final realMap = env.map((k, v) => MapEntry(k, v.toDouble()));
    check(diff.evaluate(context: realMap))
        .isCloseTo(f.evaluate(context: realMap), tolerance);
  } else {
    for (final pt in points) {
      final ctx = params.isEmpty ? {variable: pt} : {...params, variable: pt};
      check(diff.evaluate(context: ctx))
          .isCloseTo(f.evaluate(context: ctx), tolerance);
    }
  }
  if (complexEnv != null) {
    final cMap = complexEnv.map(
      (k, v) => MapEntry(k, v is Complex ? v : Complex((v as num).toDouble())),
    );
    check(
      (diff.evaluateComplex(context: cMap) - f.evaluateComplex(context: cMap))
          .abs(),
    ).isCloseTo(0.0, tolerance);
  }
}
