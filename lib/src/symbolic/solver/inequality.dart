import '../algebra/approximate.dart';
import '../algebra/helpers.dart';
import '../algebra/rational.dart';
import '../algebra/simplify.dart';
import '../assumptions.dart';
import '../ast.dart';
import '../calculus/linear_form.dart';
import '../compiler.dart';
import '../oracle/domain_oracle.dart';
import 'univariate.dart';

/// Extension providing real univariate inequality solving on [Relational].
extension InequalitySolverExtension on Relational {
  /// Solves this real-valued univariate relation (`<`, `<=`, `>`, `>=`, `==`,
  /// `!=`) for [variable], returning minimal disjoint [VariableBounds]
  /// intervals.
  ///
  /// Handles constant relations, parametric linear inequalities whose leading
  /// coefficient has a known sign under [assumptions], polynomial and rational
  /// inequalities (excluding denominator poles), and algebraic expressions
  /// involving `abs`, `ln`, and even-index roots.
  ///
  /// ```dart
  /// final rel = Expr.parse('x^2 - 4 < 0') as Relational;
  /// final intervals = rel.solveInequality('x');
  /// // [VariableBounds(lower: -2, lowerInclusive: false, upper: 2, upperInclusive: false)]
  /// ```
  List<VariableBounds> solveInequality(
    String variable, {
    Assumptions assumptions = Assumptions.none,
  }) => _solveInequality(this, variable, assumptions: assumptions);
}

List<VariableBounds> _solveInequality(
  Relational relation,
  String variable, {
  required Assumptions assumptions,
}) {
  final realAssumptions = assumptions.isReal(variable)
      ? assumptions
      : assumptions.withReal(variable);
  final rootAssumptions = assumptions.without(variable).withReal(variable);
  final oracle = DomainOracle(realAssumptions);
  final domainIntervals = _domainIntervalsFromAssumptions(
    variable,
    relation,
    assumptions,
    rootAssumptions,
    oracle,
    realAssumptions,
  );
  if (domainIntervals.isEmpty) return const [];

  final op = relation.op;
  final diff = (relation.left - relation.right).simplify(
    assumptions: realAssumptions,
  );

  // Constant relation independent of [variable].
  if (!diff.dependsOn(variable)) {
    final sign = _signOfExpr(diff, oracle, realAssumptions);
    if (sign == Sign.unknown) {
      throw UnsupportedError(
        'Cannot determine truth value of constant relation $relation.',
      );
    }
    return _satisfiesOp(op, sign) ? domainIntervals : const [];
  }

  // Parametric linear fast path when the leading coefficient has a known sign.
  if (diff.matchLinear(variable) case (:final a, :final b)) {
    final signA = _signOfExpr(a, oracle, realAssumptions);
    if (signA == Sign.positive || signA == Sign.negative) {
      final bound = ((-b) / a).simplify(assumptions: realAssumptions);
      final effectiveOp = signA == Sign.negative ? _flipOp(op) : op;
      final raw = switch (effectiveOp) {
        RelationalOp.lessThan => [VariableBounds(upper: bound)],
        RelationalOp.lessEqual => [
          VariableBounds(upper: bound, upperInclusive: true),
        ],
        RelationalOp.greaterThan => [VariableBounds(lower: bound)],
        RelationalOp.greaterEqual => [
          VariableBounds(lower: bound, lowerInclusive: true),
        ],
        RelationalOp.equal => [
          VariableBounds(
            lower: bound,
            lowerInclusive: true,
            upper: bound,
            upperInclusive: true,
          ),
        ],
        RelationalOp.notEqual => [
          VariableBounds(upper: bound),
          VariableBounds(lower: bound),
        ],
      };
      return _intersectIntervalLists(
        raw,
        domainIntervals,
        oracle,
        realAssumptions,
      );
    }
  }

  // General case: partition the real line by roots, poles, and domain kinks.
  final combined = diff
      .together(assumptions: realAssumptions)
      .simplify(assumptions: realAssumptions);
  final (numExpr, denExpr) = splitNumeratorDenominator(combined);

  final candidateExprs = <Expr>[
    ...solveEquation(diff, variable, assumptions: rootAssumptions),
    ...solveEquation(numExpr, variable, assumptions: rootAssumptions),
  ];
  final poleExprs = denExpr.dependsOn(variable)
      ? solveEquation(denExpr, variable, assumptions: rootAssumptions)
      : const <Expr>[];
  final kinkExprs = _collectDomainBoundaries(diff, variable, rootAssumptions);

  final allCritical = <({Expr expr, double value})>[];
  void addCritical(Expr pt) {
    final val = _tryRealValue(pt, oracle, realAssumptions);
    if (val == null || !val.isFinite) return;
    allCritical.add((
      expr: pt.simplify(assumptions: realAssumptions),
      value: val,
    ));
  }

  for (final e in candidateExprs) {
    addCritical(e);
  }
  for (final e in poleExprs) {
    addCritical(e);
  }
  for (final e in kinkExprs) {
    addCritical(e);
  }

  final critical = _sortAndDedupeCritical(allCritical);
  final poleValues = <double>[
    for (final p in poleExprs)
      if (_tryRealValue(p, oracle, realAssumptions) case final v?
          when v.isFinite)
        v,
  ];

  // Build compiled evaluator fallback for fast interval sign checks.
  double Function(double)? compiled;
  try {
    compiled = diff.toFunction1D(variable);
  } on Object {
    compiled = null;
  }

  bool isPoleValue(double v) => poleValues.any((p) => (p - v).abs() <= 1e-10);

  Sign? sampleOpenInterval(int index) {
    final double sample;
    if (critical.isEmpty) {
      sample = 0.0;
    } else if (index == 0) {
      sample = critical.first.value - 1.0;
    } else if (index == critical.length) {
      sample = critical.last.value + 1.0;
    } else {
      sample = 0.5 * (critical[index - 1].value + critical[index].value);
    }

    if (compiled != null) {
      final y = compiled(sample);
      if (!y.isFinite) return null;
      if (y.abs() <= 1e-12) return Sign.zero;
      return y > 0.0 ? Sign.positive : Sign.negative;
    }
    final sub = diff
        .substitute(variable, RealNumber.fromDouble(sample))
        .simplify(assumptions: realAssumptions);
    final v = _tryRealValue(sub, oracle, realAssumptions);
    if (v == null || !v.isFinite) return null;
    if (v.abs() <= 1e-12) return Sign.zero;
    return v > 0.0 ? Sign.positive : Sign.negative;
  }

  Sign? samplePoint(int index) {
    final pt = critical[index];
    if (isPoleValue(pt.value)) return null;
    final sub = diff
        .substitute(variable, pt.expr)
        .simplify(assumptions: realAssumptions);
    final sign = _signOfExpr(sub, oracle, realAssumptions);
    if (sign != Sign.unknown) return sign;
    if (compiled != null) {
      final y = compiled(pt.value);
      if (!y.isFinite) return null;
      if (y.abs() <= 1e-12) return Sign.zero;
      return y > 0.0 ? Sign.positive : Sign.negative;
    }
    return null;
  }

  final openSatisfied = <bool>[
    for (var i = 0; i <= critical.length; i++)
      () {
        final s = sampleOpenInterval(i);
        return s != null && _satisfiesOp(op, s);
      }(),
  ];
  final pointSatisfied = <bool>[
    for (var i = 0; i < critical.length; i++)
      () {
        final s = samplePoint(i);
        return s != null && _satisfiesOp(op, s);
      }(),
  ];

  // Merge contiguous satisfied open intervals and boundary points.
  final intervals = <VariableBounds>[];
  var hasCurrent = false;
  Expr? curLower;
  var curLowerInc = false;

  for (var i = 0; i <= critical.length; i++) {
    if (openSatisfied[i] && !hasCurrent) {
      hasCurrent = true;
      curLower = i == 0 ? null : critical[i - 1].expr;
      curLowerInc = false;
    }
    if (i == critical.length) break;

    final ptExpr = critical[i].expr;
    final ptOk = pointSatisfied[i];
    final nextOpenOk = openSatisfied[i + 1];

    if (ptOk) {
      if (hasCurrent) {
        if (!nextOpenOk) {
          intervals.add(
            VariableBounds(
              lower: curLower,
              lowerInclusive: curLowerInc,
              upper: ptExpr,
              upperInclusive: true,
            ),
          );
          hasCurrent = false;
          curLower = null;
          curLowerInc = false;
        }
      } else if (nextOpenOk) {
        hasCurrent = true;
        curLower = ptExpr;
        curLowerInc = true;
      } else {
        intervals.add(
          VariableBounds(
            lower: ptExpr,
            lowerInclusive: true,
            upper: ptExpr,
            upperInclusive: true,
          ),
        );
      }
    } else if (hasCurrent) {
      intervals.add(
        VariableBounds(
          lower: curLower,
          lowerInclusive: curLowerInc,
          upper: ptExpr,
        ),
      );
      hasCurrent = false;
      curLower = null;
      curLowerInc = false;
    }
  }

  if (hasCurrent) {
    intervals.add(VariableBounds(lower: curLower, lowerInclusive: curLowerInc));
  }

  return _intersectIntervalLists(
    intervals,
    domainIntervals,
    oracle,
    realAssumptions,
  );
}

List<VariableBounds> _domainIntervalsFromAssumptions(
  String variable,
  Relational relation,
  Assumptions assumptions,
  Assumptions rootAssumptions,
  DomainOracle oracle,
  Assumptions realAssumptions,
) {
  var intervals = <VariableBounds>[assumptions.boundsOf(variable)];

  if (assumptions.isPositive(variable)) {
    intervals = _intersectWithBounds(
      intervals,
      VariableBounds(lower: IntegerNumber.zero),
      oracle,
      realAssumptions,
    );
  } else if (assumptions.isNonNegative(variable)) {
    intervals = _intersectWithBounds(
      intervals,
      VariableBounds(lower: IntegerNumber.zero, lowerInclusive: true),
      oracle,
      realAssumptions,
    );
  }

  if (assumptions.isNegative(variable)) {
    intervals = _intersectWithBounds(
      intervals,
      VariableBounds(upper: IntegerNumber.zero),
      oracle,
      realAssumptions,
    );
  } else if (assumptions.isNonPositive(variable)) {
    intervals = _intersectWithBounds(
      intervals,
      VariableBounds(upper: IntegerNumber.zero, upperInclusive: true),
      oracle,
      realAssumptions,
    );
  }

  if (assumptions.isNonZero(variable) &&
      !assumptions.isPositive(variable) &&
      !assumptions.isNegative(variable)) {
    intervals = _intersectIntervalLists(
      intervals,
      [
        VariableBounds(upper: IntegerNumber.zero),
        VariableBounds(lower: IntegerNumber.zero),
      ],
      oracle,
      realAssumptions,
    );
  }

  for (final rel in assumptions.relations) {
    if (intervals.isEmpty) break;
    if (!rel.dependsOn(variable)) continue;
    final relFree = rel.freeVariables;
    if (relFree.any(
      (v) => v != variable && !relation.freeVariables.contains(v),
    )) {
      continue;
    }
    try {
      final relIntervals = _solveInequality(
        rel,
        variable,
        assumptions: rootAssumptions,
      );
      intervals = _intersectIntervalLists(
        intervals,
        relIntervals,
        oracle,
        realAssumptions,
      );
    } on UnsupportedError {
      // Ignore indeterminate relational assumptions.
    }
  }

  return intervals;
}

List<VariableBounds> _intersectIntervalLists(
  List<VariableBounds> left,
  List<VariableBounds> right,
  DomainOracle oracle,
  Assumptions assumptions,
) {
  if (left.isEmpty || right.isEmpty) return const [];
  if (right.length == 1) {
    return _intersectWithBounds(left, right.first, oracle, assumptions);
  }
  final out = <VariableBounds>[];
  for (final mask in right) {
    out.addAll(_intersectWithBounds(left, mask, oracle, assumptions));
  }
  return out;
}

List<Expr> _collectDomainBoundaries(
  Expr expr,
  String variable,
  Assumptions assumptions,
) {
  final boundaries = <Expr>[];
  void visit(Expr node) {
    if (!node.dependsOn(variable)) return;
    switch (node) {
      case Call(id: FunctionId.abs || FunctionId.ln, args: [final arg]):
        boundaries.addAll(
          solveEquation(arg, variable, assumptions: assumptions),
        );
        visit(arg);
      case Pow(:final base, exponent: FractionNumber(:final denominator))
          when denominator.isEven:
        boundaries.addAll(
          solveEquation(base, variable, assumptions: assumptions),
        );
        visit(base);
      default:
        node.mapChildren((child) {
          visit(child);
          return child;
        });
    }
  }

  visit(expr);
  return boundaries;
}

List<({Expr expr, double value})> _sortAndDedupeCritical(
  List<({Expr expr, double value})> raw,
) {
  if (raw.isEmpty) return const [];
  final sorted = List<({Expr expr, double value})>.of(raw)
    ..sort((a, b) => a.value.compareTo(b.value));
  final unique = <({Expr expr, double value})>[sorted.first];
  for (var i = 1; i < sorted.length; i++) {
    final prev = unique.last;
    final cur = sorted[i];
    final scale = prev.value.abs() > cur.value.abs()
        ? prev.value.abs()
        : cur.value.abs();
    final tol = 1e-11 * (scale > 1.0 ? scale : 1.0);
    if ((cur.value - prev.value).abs() <= tol) {
      if (prev.expr is! RationalNumber && cur.expr is RationalNumber) {
        unique[unique.length - 1] = cur;
      }
      continue;
    }
    unique.add(cur);
  }
  return unique;
}

RelationalOp _flipOp(RelationalOp op) => switch (op) {
  RelationalOp.lessThan => RelationalOp.greaterThan,
  RelationalOp.lessEqual => RelationalOp.greaterEqual,
  RelationalOp.greaterThan => RelationalOp.lessThan,
  RelationalOp.greaterEqual => RelationalOp.lessEqual,
  RelationalOp.equal => RelationalOp.equal,
  RelationalOp.notEqual => RelationalOp.notEqual,
};

bool _satisfiesOp(RelationalOp op, Sign sign) => switch (op) {
  RelationalOp.lessThan => sign == Sign.negative,
  RelationalOp.lessEqual => sign == Sign.negative || sign == Sign.zero,
  RelationalOp.greaterThan => sign == Sign.positive,
  RelationalOp.greaterEqual => sign == Sign.positive || sign == Sign.zero,
  RelationalOp.equal => sign == Sign.zero,
  RelationalOp.notEqual => sign != Sign.zero,
};

Sign _signOfExpr(Expr expr, DomainOracle oracle, Assumptions assumptions) {
  final sign = oracle.signOf(expr);
  if (sign != Sign.unknown) return sign;
  final v = _tryRealValue(expr, oracle, assumptions);
  if (v == null || !v.isFinite) return Sign.unknown;
  if (v.abs() <= 1e-12) return Sign.zero;
  return v > 0.0 ? Sign.positive : Sign.negative;
}

double? _tryRealValue(Expr expr, DomainOracle oracle, Assumptions assumptions) {
  final staticVal = oracle.tryStaticRealValue(expr);
  if (staticVal != null) return staticVal;
  if (expr.freeVariables.isNotEmpty) return null;
  final approx = expr.approximate();
  if (approx is RealNumeric) return approx.toDouble();
  return null;
}

List<VariableBounds> _intersectWithBounds(
  List<VariableBounds> intervals,
  VariableBounds mask,
  DomainOracle oracle,
  Assumptions assumptions,
) {
  if (mask.isUnbounded) return intervals;
  final out = <VariableBounds>[];
  for (final iv in intervals) {
    final (lower, lowerInc) = _maxEndpoint(
      iv.lower,
      iv.lowerInclusive,
      mask.lower,
      mask.lowerInclusive,
      oracle,
      assumptions,
    );
    final (upper, upperInc) = _minEndpoint(
      iv.upper,
      iv.upperInclusive,
      mask.upper,
      mask.upperInclusive,
      oracle,
      assumptions,
    );
    if (lower != null && upper != null) {
      final diff = (upper - lower).simplify(assumptions: assumptions);
      final sign = _signOfExpr(diff, oracle, assumptions);
      if (sign == Sign.negative) continue;
      if (sign == Sign.zero && !(lowerInc && upperInc)) continue;
    }
    out.add(
      VariableBounds(
        lower: lower,
        lowerInclusive: lowerInc,
        upper: upper,
        upperInclusive: upperInc,
      ),
    );
  }
  return out;
}

(Expr?, bool) _maxEndpoint(
  Expr? a,
  bool aInc,
  Expr? b,
  bool bInc,
  DomainOracle oracle,
  Assumptions assumptions,
) {
  if (a == null) return (b, bInc);
  if (b == null) return (a, aInc);
  final sign = _signOfExpr(
    (a - b).simplify(assumptions: assumptions),
    oracle,
    assumptions,
  );
  if (sign == Sign.positive) return (a, aInc);
  if (sign == Sign.negative) return (b, bInc);
  return (a, aInc && bInc);
}

(Expr?, bool) _minEndpoint(
  Expr? a,
  bool aInc,
  Expr? b,
  bool bInc,
  DomainOracle oracle,
  Assumptions assumptions,
) {
  if (a == null) return (b, bInc);
  if (b == null) return (a, aInc);
  final sign = _signOfExpr(
    (a - b).simplify(assumptions: assumptions),
    oracle,
    assumptions,
  );
  if (sign == Sign.negative) return (a, aInc);
  if (sign == Sign.positive) return (b, bInc);
  return (a, aInc && bInc);
}
