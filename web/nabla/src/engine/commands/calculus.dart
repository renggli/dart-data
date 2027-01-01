import 'package:data/numeric.dart' as num_lib;
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Symbolic calculus, series, transform, ODE, and vector calculus commands.
final List<Command> calculusCommands = [
  Command(
    name: 'diff',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 1),
      ],
    ),
    doc: 'Computes the symbolic derivative of an expression.',
    examples: ['diff(x^3 * sin(x), x)', 'diff(exp(-x^2), x, order: 2)'],
    chipLabel: 'd/dx',
    appliesTo: (v) => v is ExprValue,
    buildChipCall: (input, v) {
      final vName = inferVariable((v as ExprValue).expr);
      return 'diff($input, $vName)';
    },
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final order = args.integer('order');
      if (order < 1) {
        throw const ArgumentBindingException('diff order must be >= 1');
      }
      var cur = expr;
      for (var i = 0; i < order; i++) {
        cur = cur.derivative(v, assumptions: ctx.assumptions);
      }
      return ExprValue(cur.simplify(assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'D',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 1),
      ],
    ),
    doc: 'Constructs an unevaluated symbolic derivative for ODE specification.',
    examples: ['D(y, x)', 'solveOde(D(y, x) + 2*y = 0, y, x)'],
    preserveForm: true,
    run: (args, _) {
      final expr = args.expr('expression');
      final v = args.symbol('variable');
      final order = args.integer('order');
      if (order < 1) {
        throw const ArgumentBindingException('D order must be >= 1');
      }
      return ExprValue(Derivative(expr, v, order: order));
    },
  ),
  Command(
    name: 'integrate',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
        ParamSpec.optional('range', type: ParamType.range),
      ],
    ),
    doc: 'Computes the indefinite or definite symbolic integral.',
    examples: ['integrate(x * exp(x), x)', 'integrate(sin(x), x, 0..pi)'],
    chipLabel: '∫ dx',
    appliesTo: (v) => v is ExprValue,
    buildChipCall: (input, v) {
      final vName = inferVariable((v as ExprValue).expr);
      return 'integrate($input, $vName)';
    },
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final range = args.rangeOrNull('range');
      final res = range != null
          ? expr.integrate(
              v,
              from: range.start,
              to: range.end,
              assumptions: ctx.assumptions,
            )
          : expr.integrate(v, assumptions: ctx.assumptions);
      return ExprValue(res.simplify(assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'integrateMultiple',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional('variables', type: ParamType.symbolList),
        ParamSpec.optional('ranges', type: ParamType.rangeList),
      ],
    ),
    doc: 'Computes an iterated (multiple) indefinite or definite integral.',
    examples: [
      'integrateMultiple(x * y, [x, y])',
      'integrateMultiple(x * y, [y, x], [0..x, 0..1])',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final vars = args.symbolList('variables');
      final ranges = args.rangeListOrNull('ranges');
      if (ranges != null && ranges.length != vars.length) {
        throw ArgumentBindingException(
          'integrateMultiple ranges list must match variable count (${vars.length})',
        );
      }
      final bounds = <IntegrationBound>[
        for (var i = 0; i < vars.length; i++)
          (variable: vars[i], from: ranges?[i].start, to: ranges?[i].end),
      ];
      return ExprValue(
        expr
            .integrateMultiple(bounds, assumptions: ctx.assumptions)
            .simplify(assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'taylor',
    category: CommandCategory.calculus,
    signature: _seriesSignature,
    doc: 'Computes the truncated Taylor polynomial (without O-term).',
    examples: [
      'taylor(sin(x), x, order: 7)',
      'taylor(ln(x), x, at: 1, order: 4)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final at = args.exprOrNull('at') ?? IntegerNumber.zero;
      final order = args.integer('order');
      try {
        return ExprValue(
          expr.series(
            v,
            point: at,
            order: order,
            includeOrder: false,
            assumptions: ctx.assumptions,
          ),
        );
      } on Object {
        final ps = expr.toPuiseuxSeries(
          v,
          point: at,
          order: order,
          assumptions: ctx.assumptions,
        );
        return ExprValue(ps.toExpr(includeOrder: false));
      }
    },
  ),
  Command(
    name: 'series',
    category: CommandCategory.calculus,
    signature: _seriesSignature,
    doc: 'Computes a formal power, Laurent, or Puiseux series expansion with asymptotic O-term.',
    examples: [
      'series(exp(x), x, order: 5)',
      'series(sqrt(x) * exp(x), x, order: 3)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final at = args.exprOrNull('at') ?? IntegerNumber.zero;
      final order = args.integer('order');
      try {
        return SeriesValue(
          expr.toPuiseuxSeries(
            v,
            point: at,
            order: order,
            assumptions: ctx.assumptions,
          ),
        );
      } on Object {
        return SeriesValue(
          PuiseuxSeries.fromPowerSeries(
            expr.toPowerSeries(
              v,
              point: at,
              order: order,
              assumptions: ctx.assumptions,
            ),
          ),
        );
      }
    },
  ),
  Command(
    name: 'limit',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional('variable', type: ParamType.symbol),
        ParamSpec.positional('to', type: ParamType.expr),
      ],
      named: [
        ParamSpec.named(
          'direction',
          type: ParamType.string,
          defaultValue: 'both',
          enumValues: ['both', 'left', 'right'],
        ),
      ],
    ),
    doc: 'Computes the symbolic limit of an expression.',
    examples: ['limit(sin(x)/x, x, 0)', "limit(1/x, x, 0, direction: 'right')"],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = args.symbol('variable');
      final to = args.expr('to');
      final dir = switch (args.string('direction')) {
        'left' => LimitDirection.fromBelow,
        'right' => LimitDirection.fromAbove,
        _ => LimitDirection.both,
      };
      return ExprValue(
        expr.limit(v, to, direction: dir, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'sum',
    category: CommandCategory.calculus,
    signature: _indexedRangeSignature,
    doc: 'Evaluates a symbolic summation over `start..end`.',
    examples: ['sum(k^2, k, 1..n)'],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = args.symbol('variable');
      final range = args.range('range');
      return ExprValue(
        expr
            .sum(v, range.start, range.end, assumptions: ctx.assumptions)
            .simplify(assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'product',
    category: CommandCategory.calculus,
    signature: _indexedRangeSignature,
    doc: 'Represents or evaluates a symbolic product over `start..end`.',
    examples: ['product(k, k, 1..n)'],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = args.symbol('variable');
      final range = args.range('range');
      return ExprValue(
        expr.product(v, range.start, range.end, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'indefiniteSum',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the indefinite antidifference Δ⁻¹ f(x) for discrete summation.',
    examples: [
      'indefiniteSum(x * x!, x)',
      'indefiniteSum(1 / (x * (x + 1)), x)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final res = expr.indefiniteSum(v, assumptions: ctx.assumptions);
      if (res == null) {
        return const InfoValue('No closed-form antidifference found.');
      }
      return ExprValue(res.simplify(assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'solveOde',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equation', type: ParamType.equation),
        ParamSpec.positional('dependent', type: ParamType.symbol),
        ParamSpec.positional('independent', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('at', type: ParamType.expr),
        ParamSpec.named('initialValues', type: ParamType.exprList),
        ParamSpec.named('constant', type: ParamType.string, defaultValue: 'C1'),
      ],
    ),
    doc:
        'Solves first-order and constant-coefficient linear ODEs symbolically.',
    examples: [
      'solveOde(D(y, x) - 2*y = 0, y, x)',
      'solveOde(D(y, x, order: 2) + y = 0, y, x, at: 0, initialValues: [1, 0])',
    ],
    run: (args, ctx) {
      final eq = args.expr('equation');
      final dep = args.symbol('dependent');
      final ind = args.symbol('independent');
      final at = args.exprOrNull('at');
      final init = args.has('initialValues')
          ? args.exprList('initialValues')
          : const <Expr>[];
      final cName = args.string('constant');
      return ExprValue(
        eq.solveOde(
          dependent: dep,
          independent: ind,
          constant: cName,
          at: at,
          initialValues: init,
          assumptions: ctx.assumptions,
        ),
      );
    },
  ),
  Command(
    name: 'laplaceTransform',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('t', type: ParamType.symbol),
        ParamSpec.optional('s', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the unilateral Laplace transform L{f(t)}(s).',
    examples: [
      'laplaceTransform(sin(a*t), t, s)',
      'laplaceTransform(t^2 * exp(-3*t), t, s)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final (:from, :to) = _resolveTransformVars(
        expr,
        args,
        fromParam: 't',
        toParam: 's',
      );
      return ExprValue(
        expr.laplaceTransform(from, to, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'inverseLaplaceTransform',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('s', type: ParamType.symbol),
        ParamSpec.optional('t', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the inverse Laplace transform L⁻¹{F(s)}(t).',
    examples: [
      'inverseLaplaceTransform(1 / (s^2 + 1), s, t)',
      'inverseLaplaceTransform(1 / (s + 3), s, t)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final (:from, :to) = _resolveTransformVars(
        expr,
        args,
        fromParam: 's',
        toParam: 't',
      );
      return ExprValue(
        expr.inverseLaplaceTransform(from, to, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'fourierTransform',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('t', type: ParamType.symbol),
        ParamSpec.optional('w', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the continuous Fourier transform F{f(t)}(w).',
    examples: [
      'fourierTransform(exp(-t^2), t, w)',
      'fourierTransform(exp(-2*abs(t)), t, w)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final (:from, :to) = _resolveTransformVars(
        expr,
        args,
        fromParam: 't',
        toParam: 'w',
      );
      return ExprValue(
        expr.fourierTransform(from, to, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'inverseFourierTransform',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('w', type: ParamType.symbol),
        ParamSpec.optional('t', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the inverse continuous Fourier transform F⁻¹{F(w)}(t).',
    examples: ['inverseFourierTransform(exp(-w^2 / 4), w, t)'],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final (:from, :to) = _resolveTransformVars(
        expr,
        args,
        fromParam: 'w',
        toParam: 't',
      );
      return ExprValue(
        expr.inverseFourierTransform(from, to, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'extrema',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'range',
          type: ParamType.range,
          defaultValue: NumericRange(-10.0, 10.0),
        ),
        ParamSpec.named(
          'kind',
          type: ParamType.string,
          defaultValue: 'all',
          enumValues: ['all', 'min', 'max'],
        ),
      ],
    ),
    doc: 'Finds and classifies local minima and maxima of a univariate expression.',
    examples: ['extrema(x^3 - 3*x, x)', "extrema(x^4 - 4*x^2, x, kind: 'min')"],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final kind = args.string('kind');
      final range = args.numericRange('range');
      return _computeExtrema(
        expr,
        v,
        range: range,
        filterSymbolicToRange: args.has('range'),
        kind: kind,
        assumptions: ctx.assumptions,
      );
    },
  ),
  Command(
    name: 'gradient',
    category: CommandCategory.calculus,
    signature: _scalarFieldSignature,
    doc: 'Computes the gradient vector of a scalar field.',
    examples: ['gradient(x^2 + y^2 + z^2, [x, y, z])'],
    run: (args, ctx) => VectorValue(
      args
          .expr('expression')
          .gradient(args.symbolList('variables'), assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'hessian',
    category: CommandCategory.calculus,
    signature: _scalarFieldSignature,
    doc: 'Computes the Hessian matrix of second partial derivatives.',
    examples: ['hessian(x^2*y + sin(y), [x, y])'],
    run: (args, ctx) => MatrixValue(
      args
          .expr('expression')
          .hessian(args.symbolList('variables'), assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'jacobian',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expressions', type: ParamType.exprList),
        ParamSpec.positional('variables', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the Jacobian matrix of a vector-valued function.',
    examples: ['jacobian([r*cos(theta), r*sin(theta)], [r, theta])'],
    run: (args, ctx) => MatrixValue(
      args
          .exprList('expressions')
          .jacobian(args.symbolList('variables'), assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'laplacian',
    category: CommandCategory.calculus,
    signature: _scalarFieldSignature,
    doc: 'Computes the Laplacian (sum of unmixed second partial derivatives).',
    examples: ['laplacian(x^2 + y^2, [x, y])'],
    run: (args, ctx) => ExprValue(
      args
          .expr('expression')
          .laplacian(
            args.symbolList('variables'),
            assumptions: ctx.assumptions,
          ),
    ),
  ),
  Command(
    name: 'divergence',
    category: CommandCategory.calculus,
    signature: _vectorFieldSignature,
    doc: 'Computes the divergence of a vector field.',
    examples: ['divergence([x^2, y^2, z^2], [x, y, z])'],
    run: (args, ctx) => ExprValue(
      args
          .exprList('field')
          .divergence(
            args.symbolList('variables'),
            assumptions: ctx.assumptions,
          ),
    ),
  ),
  Command(
    name: 'curl',
    category: CommandCategory.calculus,
    signature: _vectorFieldSignature,
    doc: 'Computes the 3D curl of a 3-component vector field.',
    examples: ['curl([-y, x, 0], [x, y, z])'],
    run: (args, ctx) {
      final field = args.exprList('field');
      final vars = args.symbolList('variables');
      if (field.length != 3 || vars.length != 3) {
        throw const ArgumentBindingException(
          'curl requires a 3-component vector field and 3 variables',
        );
      }
      return VectorValue(field.curl(vars, assumptions: ctx.assumptions));
    },
  ),
];

CalcValue _computeExtrema(
  Expr expr,
  String v, {
  required ({double start, double end}) range,
  required bool filterSymbolicToRange,
  required String kind,
  required Assumptions assumptions,
}) {
  final df = expr
      .derivative(v, assumptions: assumptions)
      .simplify(assumptions: assumptions);
  final d2f = df
      .derivative(v, assumptions: assumptions)
      .simplify(assumptions: assumptions);

  final results = <({String cls, Expr x, Expr y, double? xNum})>[];
  final seenNumeric = <double>[];

  bool isDup(double? xNum) {
    if (xNum == null) return false;
    return seenNumeric.any((prev) => (prev - xNum).abs() < 1e-5);
  }

  void classifyCandidate(Expr xExpr) {
    final xNum = exprToDouble(xExpr);
    if (xNum != null) {
      if (!xNum.isFinite || isDup(xNum)) return;
      if (filterSymbolicToRange &&
          (xNum < range.start - 1e-9 || xNum > range.end + 1e-9)) {
        return;
      }
    }
    final yExpr = expr.substitute(v, xExpr).simplify(assumptions: assumptions);
    final d2Expr = d2f.substitute(v, xExpr).simplify(assumptions: assumptions);
    final d2Num = exprToDouble(d2Expr);
    String? cls;
    if (d2Num != null && d2Num.isFinite) {
      if (d2Num > 1e-9) {
        cls = 'min';
      } else if (d2Num < -1e-9) {
        cls = 'max';
      }
    }
    if (cls == null && xNum != null && expr.freeVariables.length <= 1) {
      // Fallback sign-change test of df around xNum.
      try {
        final dfFn = df.toFunction1D(v);
        const h = 1e-4;
        final left = dfFn(xNum - h);
        final right = dfFn(xNum + h);
        if (left.isFinite && right.isFinite) {
          if (left < 0 && right > 0) {
            cls = 'min';
          } else if (left > 0 && right < 0) {
            cls = 'max';
          }
        }
      } on Object {
        // Ignore non-numeric fallback failure.
      }
    }
    if (cls == null) return;
    if (xNum != null) seenNumeric.add(xNum);
    results.add((cls: cls, x: xExpr, y: yExpr, xNum: xNum));
  }

  // 1. Symbolic critical points
  try {
    final sols = df.solve(v, assumptions: assumptions);
    for (final s in sols) {
      if (s.anyNode((n) => n is ComplexNumber)) continue;
      classifyCandidate(s);
    }
  } on Object {
    // Fall through to numeric search.
  }

  // 2. Numeric bracketed root search within [range.start, range.end] to pick
  // up periodic or transcendental extrema missed by principal-branch symbolic
  // solvers (deduplicated against exact symbolic candidates above).
  if (expr.freeVariables.difference({v}).isEmpty) {
    try {
      final fFn = expr.toFunction1D(v);
      final dfFn = df.toFunction1D(v);
      final d2fFn = d2f.toFunction1D(v);
      const steps = 120;
      final step = (range.end - range.start) / steps;
      var prevX = range.start;
      var prevY = dfFn(prevX);
      for (var i = 1; i <= steps; i++) {
        final curX = range.start + i * step;
        final curY = dfFn(curX);
        if (prevY.isFinite &&
            curY.isFinite &&
            ((prevY < 0 && curY > 0) || (prevY > 0 && curY < 0))) {
          final root = num_lib.solve(dfFn, prevX, b: curX);
          if (root.isFinite && !isDup(root)) {
            final yVal = fFn(root);
            if (yVal.isFinite) {
              final d2 = d2fFn(root);
              final cls = d2.isFinite && d2.abs() > 1e-8
                  ? (d2 > 0 ? 'min' : 'max')
                  : (prevY < 0 ? 'min' : 'max');
              seenNumeric.add(root);
              results.add((
                cls: cls,
                x: RealNumber.fromDouble(root),
                y: RealNumber.fromDouble(yVal),
                xNum: root,
              ));
            }
          }
        }
        prevX = curX;
        prevY = curY;
      }
    } on Object {
      // No numeric extrema found.
    }
  }

  results.sort((a, b) {
    final ax = a.xNum ?? double.infinity;
    final bx = b.xNum ?? double.infinity;
    return ax.compareTo(bx);
  });

  if (kind == 'min' || kind == 'max') {
    return ListValue([
      for (final r in results)
        if (r.cls == kind) ListValue([ExprValue(r.x), ExprValue(r.y)]),
    ]);
  }
  return ListValue([
    for (final r in results)
      ListValue([StringValue(r.cls), ExprValue(r.x), ExprValue(r.y)]),
  ]);
}

const _seriesSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('expression'),
    ParamSpec.optional('variable', type: ParamType.symbol),
  ],
  named: [
    ParamSpec.named('at', type: ParamType.expr),
    ParamSpec.named('order', type: ParamType.integer, defaultValue: 5),
  ],
);

const _indexedRangeSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('expression'),
    ParamSpec.positional('variable', type: ParamType.symbol),
    ParamSpec.positional('range', type: ParamType.range),
  ],
);

const _scalarFieldSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('expression'),
    ParamSpec.positional('variables', type: ParamType.symbolList),
  ],
);

const _vectorFieldSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('field', type: ParamType.exprList),
    ParamSpec.positional('variables', type: ParamType.symbolList),
  ],
);

({String from, String to}) _resolveTransformVars(
  Expr expr,
  BoundArgs args, {
  required String fromParam,
  required String toParam,
}) {
  final vars = expr.freeVariables;
  final from =
      args.symbolOrNull(fromParam) ??
      (vars.isEmpty || vars.contains(fromParam)
          ? fromParam
          : inferVariable(expr));
  final to = args.symbolOrNull(toParam) ?? (from == toParam ? 'u' : toParam);
  return (from: from, to: to);
}
