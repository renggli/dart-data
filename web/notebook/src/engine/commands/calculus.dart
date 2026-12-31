import 'package:data/numeric.dart' as num_lib;
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

final List<Command> calculusCommands = [
  Command(
    name: 'diff',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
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
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final order = args.intVal('order');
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
        ParamSpec.positional('expr'),
        ParamSpec.positional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 1),
      ],
    ),
    doc: 'Constructs an unevaluated symbolic derivative for ODE specification.',
    examples: ['D(y, x)', 'dsolve(D(y, x) + 2*y = 0, y, x)'],
    preserveForm: true,
    run: (args, _) {
      final expr = args.expr('expr');
      final v = args.symbol('var');
      final order = args.intVal('order');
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
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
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
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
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
    name: 'mintegrate',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('vars', type: ParamType.symbolList),
        ParamSpec.optional('ranges', type: ParamType.rangeList),
      ],
    ),
    doc: 'Computes an iterated (multiple) indefinite or definite integral.',
    examples: [
      'mintegrate(x * y, [x, y])',
      'mintegrate(x * y, [y, x], [0..x, 0..1])',
    ],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = args.symbolList('vars');
      final ranges = args.rangeListOrNull('ranges');
      if (ranges != null && ranges.length != vars.length) {
        throw ArgumentBindingException(
          'mintegrate ranges list must match variable count (${vars.length})',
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
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('at', type: ParamType.expr),
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 5),
      ],
    ),
    doc: 'Computes the truncated Taylor polynomial (without O-term).',
    examples: [
      'taylor(sin(x), x, order: 7)',
      'taylor(ln(x), x, at: 1, order: 4)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final at = args.exprOrNull('at') ?? IntegerNumber.zero;
      final order = args.intVal('order');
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
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('at', type: ParamType.expr),
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 5),
      ],
    ),
    doc: 'Computes a formal power, Laurent, or Puiseux series expansion with asymptotic O-term.',
    examples: [
      'series(exp(x), x, order: 5)',
      'series(sqrt(x) * exp(x), x, order: 3)',
    ],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final at = args.exprOrNull('at') ?? IntegerNumber.zero;
      final order = args.intVal('order');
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
        ParamSpec.positional('expr'),
        ParamSpec.positional('var', type: ParamType.symbol),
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
      final expr = args.expr('expr');
      final v = args.symbol('var');
      final to = args.expr('to');
      final dir = switch (args.stringVal('direction')) {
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
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('var', type: ParamType.symbol),
        ParamSpec.positional('range', type: ParamType.range),
      ],
    ),
    doc: 'Evaluates a symbolic summation over `start..end`.',
    examples: ['sum(k^2, k, 1..n)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final v = args.symbol('var');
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
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('var', type: ParamType.symbol),
        ParamSpec.positional('range', type: ParamType.range),
      ],
    ),
    doc: 'Represents or evaluates a symbolic product over `start..end`.',
    examples: ['product(k, k, 1..n)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final v = args.symbol('var');
      final range = args.range('range');
      return ExprValue(
        expr.product(v, range.start, range.end, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'antidiff',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the indefinite antidifference Δ⁻¹ f(x) for discrete summation.',
    examples: ['antidiff(x * x!, x)', 'antidiff(1 / (x * (x + 1)), x)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final res = expr.indefiniteSum(v, assumptions: ctx.assumptions);
      if (res == null) {
        return const InfoValue('No closed-form antidifference found.');
      }
      return ExprValue(res.simplify(assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'dsolve',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('eq', type: ParamType.equation),
        ParamSpec.positional('y', type: ParamType.symbol),
        ParamSpec.positional('x', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('at', type: ParamType.expr),
        ParamSpec.named('init', type: ParamType.exprList),
        ParamSpec.named('constant', type: ParamType.string, defaultValue: 'C1'),
      ],
    ),
    doc:
        'Solves first-order and constant-coefficient linear ODEs symbolically.',
    examples: [
      'dsolve(D(y, x) - 2*y = 0, y, x)',
      'dsolve(D(y, x, order: 2) + y = 0, y, x, at: 0, init: [1, 0])',
    ],
    run: (args, ctx) {
      final eq = args.expr('eq');
      final dep = args.symbol('y');
      final ind = args.symbol('x');
      final at = args.exprOrNull('at');
      final init = args.has('init') ? args.exprList('init') : const <Expr>[];
      final cName = args.stringVal('constant');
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
    name: 'laplace',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('t', type: ParamType.symbol),
        ParamSpec.optional('s', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the unilateral Laplace transform L{f(t)}(s).',
    examples: ['laplace(sin(a*t), t, s)', 'laplace(t^2 * exp(-3*t), t, s)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = expr.freeVariables;
      final t =
          args.symbolOrNull('t') ??
          (vars.isEmpty || vars.contains('t') ? 't' : inferVariable(expr));
      final s = args.symbolOrNull('s') ?? (t == 's' ? 'u' : 's');
      return ExprValue(
        expr.laplaceTransform(t, s, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'ilaplace',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('s', type: ParamType.symbol),
        ParamSpec.optional('t', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the inverse Laplace transform L⁻¹{F(s)}(t).',
    examples: ['ilaplace(1 / (s^2 + 1), s, t)', 'ilaplace(1 / (s + 3), s, t)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = expr.freeVariables;
      final s =
          args.symbolOrNull('s') ??
          (vars.isEmpty || vars.contains('s') ? 's' : inferVariable(expr));
      final t = args.symbolOrNull('t') ?? (s == 't' ? 'u' : 't');
      return ExprValue(
        expr.inverseLaplaceTransform(s, t, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'fourier',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('t', type: ParamType.symbol),
        ParamSpec.optional('w', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the continuous Fourier transform F{f(t)}(w).',
    examples: ['fourier(exp(-t^2), t, w)', 'fourier(exp(-2*abs(t)), t, w)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = expr.freeVariables;
      final t =
          args.symbolOrNull('t') ??
          (vars.isEmpty || vars.contains('t') ? 't' : inferVariable(expr));
      final w = args.symbolOrNull('w') ?? (t == 'w' ? 'u' : 'w');
      return ExprValue(
        expr.fourierTransform(t, w, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'ifourier',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('w', type: ParamType.symbol),
        ParamSpec.optional('t', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the inverse continuous Fourier transform F⁻¹{F(w)}(t).',
    examples: ['ifourier(exp(-w^2 / 4), w, t)'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = expr.freeVariables;
      final w =
          args.symbolOrNull('w') ??
          (vars.isEmpty || vars.contains('w') ? 'w' : inferVariable(expr));
      final t = args.symbolOrNull('t') ?? (w == 't' ? 'u' : 't');
      return ExprValue(
        expr.inverseFourierTransform(w, t, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'extrema',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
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
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final kind = args.stringVal('kind');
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
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('vars', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the gradient vector of a scalar field.',
    examples: ['gradient(x^2 + y^2 + z^2, [x, y, z])'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = args.symbolList('vars');
      return VectorValue(expr.gradient(vars, assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'hessian',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('vars', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the Hessian matrix of second partial derivatives.',
    examples: ['hessian(x^2*y + sin(y), [x, y])'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = args.symbolList('vars');
      return MatrixValue(expr.hessian(vars, assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'jacobian',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('exprs', type: ParamType.exprList),
        ParamSpec.positional('vars', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the Jacobian matrix of a vector-valued function.',
    examples: ['jacobian([r*cos(theta), r*sin(theta)], [r, theta])'],
    run: (args, ctx) {
      final exprs = args.exprList('exprs');
      final vars = args.symbolList('vars');
      return MatrixValue(exprs.jacobian(vars, assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'laplacian',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('vars', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the Laplacian (sum of unmixed second partial derivatives).',
    examples: ['laplacian(x^2 + y^2, [x, y])'],
    run: (args, ctx) {
      final expr = args.expr('expr');
      final vars = args.symbolList('vars');
      return ExprValue(expr.laplacian(vars, assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'divergence',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('field', type: ParamType.exprList),
        ParamSpec.positional('vars', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the divergence of a vector field.',
    examples: ['divergence([x^2, y^2, z^2], [x, y, z])'],
    run: (args, ctx) {
      final field = args.exprList('field');
      final vars = args.symbolList('vars');
      return ExprValue(field.divergence(vars, assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'curl',
    category: CommandCategory.calculus,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('field', type: ParamType.exprList),
        ParamSpec.positional('vars', type: ParamType.symbolList),
      ],
    ),
    doc: 'Computes the 3D curl of a 3-component vector field.',
    examples: ['curl([-y, x, 0], [x, y, z])'],
    run: (args, ctx) {
      final field = args.exprList('field');
      final vars = args.symbolList('vars');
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
