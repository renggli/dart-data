import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';
import 'distributions.dart';

final List<Command> plotCommands = [
  Command(
    name: 'plot',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr', type: ParamType.any),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'x',
          type: ParamType.range,
          defaultValue: NumericRange(-10.0, 10.0),
        ),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('ylabel', type: ParamType.string),
        ParamSpec.named('y2label', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
        ParamSpec.named('grid', type: ParamType.boolean, defaultValue: true),
        ParamSpec.named(
          'xscale',
          type: ParamType.string,
          defaultValue: 'linear',
          enumValues: ['linear', 'log'],
        ),
        ParamSpec.named(
          'yscale',
          type: ParamType.string,
          defaultValue: 'linear',
          enumValues: ['linear', 'log'],
        ),
      ],
    ),
    doc: 'Plots expressions, composable plot layers, or univariate/multivariate probability distributions.',
    examples: [
      'plot(sin(x), x, x: -pi..pi)',
      "plot([sin(x), cos(x)], x, x: 0..2*pi, y: -1.5..1.5, title: 'Trig')",
      'plot(NormalDistribution(0, 1))',
    ],
    chipLabel: 'Plot',
    appliesTo: (v) =>
        (v is ExprValue && v.expr.freeVariables.length <= 1) ||
        v is DistributionValue,
    buildChipCall: (input, v) {
      if (v is DistributionValue) return 'plot($input)';
      final vName = inferVariable((v as ExprValue).expr);
      return 'plot($input, $vName)';
    },
    run: (args, _) {
      final rawTarget = args.raw('expr')! as CalcValue;
      final explicitX = args.raw('x') is RangeValue
          ? args.numericRange('x')
          : null;
      final yRange = args.numericRangeOrNull('y');

      if (rawTarget is DistributionValue &&
          rawTarget.family == DistributionFamily.multivariate) {
        return _buildMultivariateDistPlot(
          rawTarget,
          args,
          kind: PlotKind.heatmap2d,
          explicitX: explicitX,
          explicitY: yRange,
        );
      }

      if (rawTarget is PlotLayerValue ||
          (rawTarget is ListValue &&
              rawTarget.elements.any(
                (e) => e is PlotLayerValue || e is PlotValue,
              ))) {
        return _buildLayeredPlot(
          rawTarget,
          args,
          explicitX: explicitX,
          yRange: yRange,
        );
      }

      if (rawTarget is DistributionValue ||
          (rawTarget is ListValue &&
              rawTarget.elements.isNotEmpty &&
              rawTarget.elements.any((e) => e is DistributionValue))) {
        return _plotDistributions(
          rawTarget,
          args,
          explicitX: explicitX,
          yRange: yRange,
        );
      }

      final exprs = _extractPlotExprs(rawTarget);
      final v = inferVariable(exprs.first, args.symbolOrNull('var'));
      final xRange = args.numericRange('x');
      _validatePlot(exprs, {v}, kind: PlotKind.function2d, xVar: v);

      return PlotValue(
        expressions: exprs,
        variable: v,
        minX: xRange.start,
        maxX: xRange.end,
        minY: yRange?.start,
        maxY: yRange?.end,
        title: args.stringOrNull('title'),
        yLabel: args.stringOrNull('ylabel'),
        y2Label: args.stringOrNull('y2label'),
        showGrid: args.boolVal('grid', fallback: true),
        logX: args.stringVal('xscale') == 'log',
        logY: args.stringVal('yscale') == 'log',
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'parametric',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('xExpr'),
        ParamSpec.positional('yExpr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          't',
          type: ParamType.range,
          defaultValue: NumericRange(0.0, 6.283185307179586),
        ),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
        ParamSpec.named('grid', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Plots a 2D parametric curve `(x(t), y(t))`.',
    examples: ['parametric(cos(t), sin(t), t, t: 0..2*pi)'],
    run: (args, _) {
      final xExpr = args.expr('xExpr');
      final yExpr = args.expr('yExpr');
      final tVar = args.symbolOrNull('var') ?? inferVariable(xExpr);
      return _buildParametric2DPlot(args, [xExpr, yExpr], tVar);
    },
  ),
  Command(
    name: 'plot3d',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr', type: ParamType.any),
        ParamSpec.optional('xVar', type: ParamType.symbol),
        ParamSpec.optional('yVar', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'x',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named(
          'y',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 48),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
      ],
    ),
    doc: 'Plots a 3D surface `z = f(x, y)` or a 3D multivariate distribution density.',
    examples: ['plot3d(sin(x) * cos(y), x, y, x: -pi..pi, y: -pi..pi)'],
    appliesTo: (v) =>
        (v is ExprValue && v.expr.freeVariables.length == 2) ||
        (v is DistributionValue && v.family == DistributionFamily.multivariate),
    chipLabel: 'Plot 3D',
    buildChipCall: (input, _) => 'plot3d($input)',
    run: (args, _) {
      final raw = args.raw('expr')! as CalcValue;
      if (raw is DistributionValue) {
        return _buildMultivariateDistPlot(
          raw,
          args,
          kind: PlotKind.surface3d,
          explicitX: args.raw('x') is RangeValue
              ? args.numericRange('x')
              : null,
          explicitY: args.raw('y') is RangeValue
              ? args.numericRange('y')
              : null,
        );
      }
      if (raw is! ExprValue) {
        throw ArgumentBindingException(
          'plot3d() expects a 2-variable expression or multivariate distribution (got ${raw.kind})',
        );
      }
      return _buildGrid2DPlot(
        args,
        [raw.expr],
        kind: PlotKind.surface3d,
        minGrid: 12,
        maxGrid: 128,
      );
    },
  ),
  Command(
    name: 'plotcomplex',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          're',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named(
          'im',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named(
          'contours',
          type: ParamType.boolean,
          defaultValue: true,
        ),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
      ],
    ),
    doc: 'Renders a 2D domain-coloring plot of a complex function `f(z)` (hue = phase angle, brightness = modulus, contours = powers of 2).',
    examples: ['plotcomplex((z^2 - 1)/(z + 2), z, re: -3..3, im: -3..3)'],
    run: (args, _) {
      final expr = args.expr('expr');
      final zVar = args.symbolOrNull('var') ?? inferVariable(expr);
      final reRange = args.numericRange('re');
      final imRange = args.numericRange('im');
      _validatePlot([expr], {zVar}, kind: PlotKind.complex2d, xVar: zVar);

      return PlotValue(
        expressions: [expr],
        variable: zVar,
        minX: reRange.start,
        maxX: reRange.end,
        minY: imRange.start,
        maxY: imRange.end,
        showContours: args.boolVal('contours', fallback: true),
        title: args.stringOrNull('title'),
        plotKind: PlotKind.complex2d,
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'plotcomplex3d',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          're',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named(
          'im',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 64),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
      ],
    ),
    doc: 'Renders a 3D analytic landscape of `|f(z)|` colored by `arg(f(z))`.',
    examples: ['plotcomplex3d(1/(z^2 + 1), z, re: -2..2, im: -2..2)'],
    run: (args, _) {
      final expr = args.expr('expr');
      final zVar = args.symbolOrNull('var') ?? inferVariable(expr);
      final reRange = args.numericRange('re');
      final imRange = args.numericRange('im');
      final grid = args.intVal('grid').clamp(12, 128);
      _validatePlot([expr], {zVar}, kind: PlotKind.complex3d, xVar: zVar);

      return PlotValue(
        expressions: [expr],
        variable: zVar,
        minX: reRange.start,
        maxX: reRange.end,
        minY: imRange.start,
        maxY: imRange.end,
        title: args.stringOrNull('title'),
        plotKind: PlotKind.complex3d,
        gridSize: grid,
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'ode',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('rhs'),
        ParamSpec.optional('yVar', type: ParamType.symbol),
        ParamSpec.optional('tVar', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('y0', type: ParamType.number, defaultValue: 1.0),
        ParamSpec.named(
          't',
          type: ParamType.range,
          defaultValue: NumericRange(0.0, 10.0),
        ),
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'dormandPrince45',
          enumValues: ['dormandPrince45', 'rk4', 'bdf2', 'radau5'],
        ),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
        ParamSpec.named('grid', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Numerically solves and plots `dy/dt = rhs(t, y)` over the interval `t: t0..t1` from `y(t0) = y0`.',
    examples: ['ode(-y, y, t, y0: 1, t: 0..5)'],
    run: (args, _) {
      var rhs = args.expr('rhs');
      if (rhs case Relational(op: RelationalOp.equal, :final right)) {
        rhs = right;
      }
      final yVar = args.symbolOrNull('yVar') ?? 'y';
      final tVar = args.symbolOrNull('tVar') ?? 't';
      final y0 = args.doubleVal('y0');
      final tRange = args.numericRange('t');
      final method = args.stringVal('method');
      _validatePlot(
        [rhs],
        {tVar, yVar},
        kind: PlotKind.ode2d,
        xVar: tVar,
        yVar: yVar,
      );

      final f = rhs.toVectorFunction([tVar, yVar]);
      final odeMethod = switch (method) {
        'rk4' => OdeMethod.rk4,
        'bdf2' => OdeMethod.bdf2,
        'radau5' => OdeMethod.radau5,
        _ => OdeMethod.dormandPrince45,
      };
      const sampleCount = 400;
      final span = tRange.end - tRange.start;
      final tEval = span == 0.0
          ? null
          : [
              for (var i = 0; i < sampleCount; i++)
                tRange.start + span * (i / (sampleCount - 1)),
            ];
      final sol = solveOde(
        f: (double t, Vector<double> y) => Vector.fromList([
          f(Vector.fromList([t, y[0]])),
        ]),
        t0: tRange.start,
        tEnd: tRange.end,
        y0: Vector.fromList([y0]),
        method: odeMethod,
        maxStep: math.max(1e-6, span.abs() / 100),
        tEval: tEval,
      );

      return PlotValue(
        expressions: [rhs],
        variable: tVar,
        yVariable: yVar,
        minX: tRange.start,
        maxX: tRange.end,
        odeY0: y0,
        odeMethod: method,
        xs: sol.t,
        ys: [for (final row in sol.y) row[0]],
        showGrid: args.boolVal('grid', fallback: true),
        title: args.stringOrNull('title'),
        plotKind: PlotKind.ode2d,
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'vectorfield',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('uExpr'),
        ParamSpec.positional('vExpr'),
        ParamSpec.optional('xVar', type: ParamType.symbol),
        ParamSpec.optional('yVar', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'x',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named(
          'y',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 18),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
      ],
    ),
    doc: 'Plots a 2D vector field `(u(x, y), v(x, y))`.',
    examples: ['vectorfield(-y, x, x, y, x: -3..3, y: -3..3)'],
    run: (args, _) => _buildGrid2DPlot(
      args,
      [args.expr('uExpr'), args.expr('vExpr')],
      kind: PlotKind.vectorField2d,
      minGrid: 4,
      maxGrid: 32,
    ),
  ),
  Command(
    name: 'heatmap',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr', type: ParamType.any),
        ParamSpec.optional('xVar', type: ParamType.symbol),
        ParamSpec.optional('yVar', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'x',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named(
          'y',
          type: ParamType.range,
          defaultValue: NumericRange(-3.0, 3.0),
        ),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 64),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
      ],
    ),
    doc: 'Plots a 2D scalar heatmap `z = f(x, y)` or a multivariate distribution density heatmap.',
    examples: ['heatmap(sin(x)*cos(y), x, y, x: -pi..pi, y: -pi..pi)'],
    run: (args, _) {
      final raw = args.raw('expr')! as CalcValue;
      if (raw is DistributionValue) {
        return _buildMultivariateDistPlot(
          raw,
          args,
          kind: PlotKind.heatmap2d,
          explicitX: args.raw('x') is RangeValue
              ? args.numericRange('x')
              : null,
          explicitY: args.raw('y') is RangeValue
              ? args.numericRange('y')
              : null,
        );
      }
      if (raw is! ExprValue) {
        throw ArgumentBindingException(
          'heatmap() expects a 2-variable expression or multivariate distribution (got ${raw.kind})',
        );
      }
      return _buildGrid2DPlot(
        args,
        [raw.expr],
        kind: PlotKind.heatmap2d,
        minGrid: 16,
        maxGrid: 200,
      );
    },
  ),
  Command(
    name: 'vectorfield3d',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('vxExpr'),
        ParamSpec.positional('vyExpr'),
        ParamSpec.positional('vzExpr'),
        ParamSpec.optional('xVar', type: ParamType.symbol),
        ParamSpec.optional('yVar', type: ParamType.symbol),
        ParamSpec.optional('zVar', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'x',
          type: ParamType.range,
          defaultValue: NumericRange(-2.0, 2.0),
        ),
        ParamSpec.named(
          'y',
          type: ParamType.range,
          defaultValue: NumericRange(-2.0, 2.0),
        ),
        ParamSpec.named(
          'z',
          type: ParamType.range,
          defaultValue: NumericRange(-2.0, 2.0),
        ),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 6),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
      ],
    ),
    doc: 'Plots a 3D vector field `(vx, vy, vz)`.',
    examples: [
      'vectorfield3d(-y, x, z, x, y, z, x: -2..2, y: -2..2, z: -2..2)',
    ],
    run: (args, _) {
      final vxExpr = args.expr('vxExpr');
      final vyExpr = args.expr('vyExpr');
      final vzExpr = args.expr('vzExpr');
      final xVar = args.symbolOrNull('xVar') ?? 'x';
      final yVar = args.symbolOrNull('yVar') ?? 'y';
      final zVar = args.symbolOrNull('zVar') ?? 'z';
      final xRange = args.numericRange('x');
      final yRange = args.numericRange('y');
      final zRange = args.numericRange('z');
      final grid = args.intVal('grid').clamp(3, 10);
      _validatePlot(
        [vxExpr, vyExpr, vzExpr],
        {xVar, yVar, zVar},
        kind: PlotKind.vectorField3d,
        xVar: xVar,
        yVar: yVar,
        zVar: zVar,
      );

      return PlotValue(
        expressions: [vxExpr, vyExpr, vzExpr],
        variable: xVar,
        yVariable: yVar,
        zVariable: zVar,
        minX: xRange.start,
        maxX: xRange.end,
        minY: yRange.start,
        maxY: yRange.end,
        minZ: zRange.start,
        maxZ: zRange.end,
        title: args.stringOrNull('title'),
        plotKind: PlotKind.vectorField3d,
        gridSize: grid,
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'polarplot',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('rExpr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          't',
          type: ParamType.range,
          defaultValue: NumericRange(0.0, 6.283185307179586),
        ),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
        ParamSpec.named('grid', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Plots a polar curve `r = f(theta)`.',
    examples: ['polarplot(1 + cos(theta), theta, t: 0..2*pi)'],
    run: (args, _) {
      final rExpr = args.expr('rExpr');
      final thetaVar = args.symbolOrNull('var') ?? inferVariable(rExpr);
      final theta = Variable(thetaVar);
      return _buildParametric2DPlot(args, [
        rExpr * Fn.cos(theta),
        rExpr * Fn.sin(theta),
      ], thetaVar);
    },
  ),
  Command(
    name: 'scatter',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('xs', type: ParamType.any),
        ParamSpec.optional('ys', type: ParamType.any),
      ],
      named: [
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
        ParamSpec.named('grid', type: ParamType.boolean, defaultValue: true),
        ParamSpec.named(
          'xscale',
          type: ParamType.string,
          defaultValue: 'linear',
          enumValues: ['linear', 'log'],
        ),
        ParamSpec.named(
          'yscale',
          type: ParamType.string,
          defaultValue: 'linear',
          enumValues: ['linear', 'log'],
        ),
      ],
    ),
    doc: 'Plots a 2D scatter plot of `(xs[i], ys[i])` points or a list/matrix of 2D point vectors.',
    examples: ['scatter([1, 2, 3, 4], [1, 4, 9, 16])'],
    run: (args, _) {
      final rawXs = args.raw('xs')! as CalcValue;
      final rawYs = args.raw('ys');
      final List<double> xs;
      final List<double> ys;
      if (rawYs == null) {
        if (rawXs is ListValue &&
            rawXs.elements.isNotEmpty &&
            rawXs.elements.every(
              (e) => e is VectorValue && e.vector.length >= 2,
            )) {
          xs = <double>[];
          ys = <double>[];
          for (final el in rawXs.elements) {
            final v = (el as VectorValue).vector;
            final x = exprToDouble(v.getUnchecked(0));
            final y = exprToDouble(v.getUnchecked(1));
            if (x == null || y == null) {
              throw const ArgumentBindingException(
                'scatter() point coordinates must be real numbers',
              );
            }
            xs.add(x);
            ys.add(y);
          }
        } else if (rawXs is MatrixValue &&
            rawXs.matrix.rowCount > 0 &&
            rawXs.matrix.columnCount >= 2) {
          xs = <double>[];
          ys = <double>[];
          for (var r = 0; r < rawXs.matrix.rowCount; r++) {
            final x = exprToDouble(rawXs.matrix.getUnchecked(r, 0));
            final y = exprToDouble(rawXs.matrix.getUnchecked(r, 1));
            if (x == null || y == null) {
              throw const ArgumentBindingException(
                'scatter() matrix entries must be real numbers',
              );
            }
            xs.add(x);
            ys.add(y);
          }
        } else {
          throw const ArgumentBindingException(
            'scatter() expects either (xs, ys) vectors or a list/matrix of 2D points',
          );
        }
      } else {
        xs = valueToDoubleList(rawXs);
        ys = valueToDoubleList(rawYs as CalcValue);
      }
      if (xs.length != ys.length || xs.isEmpty) {
        throw const ArgumentBindingException(
          'scatter() requires non-empty xs and ys of equal length',
        );
      }
      var xMin = xs.first;
      var xMax = xs.first;
      var yMin = ys.first;
      var yMax = ys.first;
      for (var i = 1; i < xs.length; i++) {
        if (xs[i] < xMin) xMin = xs[i];
        if (xs[i] > xMax) xMax = xs[i];
        if (ys[i] < yMin) yMin = ys[i];
        if (ys[i] > yMax) yMax = ys[i];
      }
      return PlotValue(
        expressions: const [],
        variable: 'x',
        minX: xMin,
        maxX: xMax,
        minY: yMin,
        maxY: yMax,
        title: args.stringOrNull('title'),
        showGrid: args.boolVal('grid', fallback: true),
        plotKind: PlotKind.scatter2d,
        xs: xs,
        ys: ys,
        logX: args.stringVal('xscale') == 'log',
        logY: args.stringVal('yscale') == 'log',
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'histogram',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
      named: [
        ParamSpec.named('bins', type: ParamType.integer, defaultValue: 15),
        ParamSpec.named(
          'density',
          type: ParamType.boolean,
          defaultValue: false,
        ),
        ParamSpec.named('title', type: ParamType.string),
        ParamSpec.named('height', type: ParamType.number),
        ParamSpec.named('grid', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Plots a frequency or probability density histogram of a numeric vector or list.',
    examples: [
      'histogram([1, 2, 2, 3, 3, 3, 4, 5], bins: 5)',
      'histogram([1, 2, 2, 3, 3, 3, 4, 5], bins: 5, density: true)',
    ],
    run: (args, _) {
      final data = valueToDoubleList(args.raw('data')! as CalcValue);
      if (data.isEmpty) {
        throw const ArgumentBindingException(
          'histogram() requires a non-empty data sequence',
        );
      }
      final bins = args.intVal('bins').clamp(1, 200);
      final density = args.boolVal('density', fallback: false);
      var dMin = data.first;
      var dMax = data.first;
      for (final v in data) {
        if (v < dMin) dMin = v;
        if (v > dMax) dMax = v;
      }
      return PlotValue(
        expressions: const [],
        variable: 'x',
        minX: dMin,
        maxX: dMax,
        title: args.stringOrNull('title'),
        showGrid: args.boolVal('grid', fallback: true),
        plotKind: PlotKind.histogram2d,
        xs: data,
        bins: bins,
        density: density,
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'layer',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('target', type: ParamType.any)],
      named: [
        ParamSpec.named('label', type: ParamType.string),
        ParamSpec.named('color', type: ParamType.string),
        ParamSpec.named(
          'mode',
          type: ParamType.string,
          enumValues: ['continuous', 'step', 'stem', 'histogram', 'scatter'],
        ),
        ParamSpec.named(
          'curve',
          type: ParamType.string,
          defaultValue: 'pdf',
          enumValues: ['pdf', 'cdf', 'survival', 'logpdf', 'hazard'],
        ),
        ParamSpec.named('dashed', type: ParamType.boolean, defaultValue: false),
        ParamSpec.named('fill', type: ParamType.boolean, defaultValue: false),
        ParamSpec.named(
          'fillOpacity',
          type: ParamType.number,
          defaultValue: 0.2,
        ),
        ParamSpec.named(
          'axis',
          type: ParamType.string,
          defaultValue: 'left',
          enumValues: ['left', 'right'],
        ),
        ParamSpec.named('visible', type: ParamType.boolean, defaultValue: true),
        ParamSpec.named('width', type: ParamType.number, defaultValue: 2.0),
        ParamSpec.named('bins', type: ParamType.integer, defaultValue: 20),
        ParamSpec.named('density', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Creates a composable 2D plot layer from an expression, distribution, or sample vector for use inside `plot([...])`.',
    examples: [
      "plot([layer(sin(x), label: 'sin(x)', fill: true), layer(cos(x), label: 'cos(x)', dashed: true, visible: false)], x, x: -pi..pi)",
    ],
    run: (args, _) {
      final raw = args.raw('target')! as CalcValue;
      final label = args.stringOrNull('label');
      final color = args.stringOrNull('color');
      final explicitMode = args.stringOrNull('mode');
      final curve = args.stringVal('curve');
      final dashed = args.boolVal('dashed', fallback: false);
      final fill = args.boolVal('fill', fallback: false);
      final fillOpacity = args.doubleVal('fillOpacity').clamp(0.0, 1.0);
      final yAxis = args.stringVal('axis');
      final visible = args.boolVal('visible', fallback: true);
      final width = args.doubleVal('width').clamp(0.5, 8.0);
      final bins = args.intVal('bins').clamp(1, 200);
      final density = args.boolVal('density', fallback: true);

      if (raw is ExprValue) {
        return PlotLayerValue(
          PlotLayer(
            kind: PlotLayerKind.curve,
            expr: raw.expr,
            label: label ?? raw.expr.toString(),
            color: color,
            mode: explicitMode ?? 'continuous',
            dashed: dashed,
            fill: fill,
            fillOpacity: fillOpacity,
            yAxis: yAxis,
            visible: visible,
            width: width,
          ),
        );
      }
      if (raw is DistributionValue) {
        return PlotLayerValue(
          PlotLayer(
            kind: PlotLayerKind.curve,
            distribution: raw,
            distributionCurve: curve,
            label: label ?? '${raw.displayName} ($curve)',
            color: color,
            mode: explicitMode ?? 'auto',
            dashed: dashed,
            fill: fill,
            fillOpacity: fillOpacity,
            yAxis: yAxis,
            visible: visible,
            width: width,
          ),
        );
      }
      if (raw is VectorValue || raw is ListValue) {
        final data = valueToDoubleList(raw);
        return PlotLayerValue(
          PlotLayer(
            kind: PlotLayerKind.points,
            xs: data,
            label: label ?? (density ? 'Empirical Density' : 'Histogram'),
            color: color,
            mode: explicitMode ?? 'histogram',
            dashed: dashed,
            fill: true,
            fillOpacity: fillOpacity,
            yAxis: yAxis,
            visible: visible,
            width: width,
            bins: bins,
            density: density,
          ),
        );
      }
      throw ArgumentBindingException(
        'layer() expects an expression, distribution, or numeric sample vector (got ${raw.kind})',
      );
    },
  ),
  Command(
    name: 'markers',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('points', type: ParamType.any),
        ParamSpec.optional('ys', type: ParamType.any),
      ],
      named: [
        ParamSpec.named('label', type: ParamType.string),
        ParamSpec.named('color', type: ParamType.string),
        ParamSpec.named('visible', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Creates an annotated point-marker layer from `[[x, y], ...]` pairs, `(xs, ys)` vectors, or `extrema(...)` output for use inside `plot([...])`.',
    examples: [
      "plot([x^2 - 1, markers([[-1, 0], [1, 0]], label: 'Roots')], x, x: -3..3)",
    ],
    run: (args, _) {
      final rawPts = args.raw('points')! as CalcValue;
      final rawYs = args.raw('ys');
      final xs = <double>[];
      final ys = <double>[];
      final labels = <String?>[];
      if (rawYs != null) {
        final xList = valueToDoubleList(rawPts);
        final yList = valueToDoubleList(rawYs as CalcValue);
        final n = math.min(xList.length, yList.length);
        for (var i = 0; i < n; i++) {
          if (xList[i].isFinite && yList[i].isFinite) {
            xs.add(xList[i]);
            ys.add(yList[i]);
            labels.add(null);
          }
        }
      } else if (rawPts is MatrixValue && rawPts.matrix.columnCount >= 2) {
        for (var r = 0; r < rawPts.matrix.rowCount; r++) {
          final x = exprToDouble(rawPts.matrix.getUnchecked(r, 0));
          final y = exprToDouble(rawPts.matrix.getUnchecked(r, 1));
          if (x != null && y != null && x.isFinite && y.isFinite) {
            xs.add(x);
            ys.add(y);
            labels.add(null);
          }
        }
      } else if (rawPts is ListValue) {
        for (final el in rawPts.elements) {
          if (el is ListValue && el.elements.length >= 2) {
            final hasTag =
                el.elements[0] is StringValue && el.elements.length >= 3;
            final xVal = hasTag ? el.elements[1] : el.elements[0];
            final yVal = hasTag ? el.elements[2] : el.elements[1];
            final x = xVal is ExprValue ? exprToDouble(xVal.expr) : null;
            final y = yVal is ExprValue ? exprToDouble(yVal.expr) : null;
            if (x != null && y != null && x.isFinite && y.isFinite) {
              xs.add(x);
              ys.add(y);
              labels.add(hasTag ? (el.elements[0] as StringValue).value : null);
            }
          } else if (el is VectorValue && el.vector.length >= 2) {
            final x = exprToDouble(el.vector.getUnchecked(0));
            final y = exprToDouble(el.vector.getUnchecked(1));
            if (x != null && y != null && x.isFinite && y.isFinite) {
              xs.add(x);
              ys.add(y);
              labels.add(null);
            }
          } else if (el is ExprValue) {
            final x = exprToDouble(el.expr);
            if (x != null && x.isFinite) {
              xs.add(x);
              ys.add(0.0);
              labels.add(null);
            }
          }
        }
      } else if (rawPts is VectorValue) {
        if (rawPts.vector.length == 2) {
          final x = exprToDouble(rawPts.vector.getUnchecked(0));
          final y = exprToDouble(rawPts.vector.getUnchecked(1));
          if (x != null && y != null && x.isFinite && y.isFinite) {
            xs.add(x);
            ys.add(y);
            labels.add(null);
          }
        } else {
          for (var i = 0; i < rawPts.vector.length; i++) {
            final x = exprToDouble(rawPts.vector.getUnchecked(i));
            if (x != null && x.isFinite) {
              xs.add(x);
              ys.add(0.0);
              labels.add(null);
            }
          }
        }
      } else if (rawPts is ExprValue) {
        final x = exprToDouble(rawPts.expr);
        if (x != null && x.isFinite) {
          xs.add(x);
          ys.add(0.0);
          labels.add(null);
        }
      }
      return PlotLayerValue(
        PlotLayer(
          kind: PlotLayerKind.markers,
          xs: xs,
          ys: ys,
          markerLabels: labels,
          label: args.stringOrNull('label') ?? 'Points',
          color: args.stringOrNull('color'),
          visible: args.boolVal('visible', fallback: true),
        ),
      );
    },
  ),
  Command(
    name: 'vline',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('x', type: ParamType.any)],
      named: [
        ParamSpec.named('label', type: ParamType.string),
        ParamSpec.named('color', type: ParamType.string),
        ParamSpec.named('dashed', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Creates a vertical reference line `x = value` for use inside `plot([...])`.',
    examples: ["plot([sin(x), vline(pi/2, label: 'π/2')], x, x: 0..pi)"],
    run: (args, _) {
      final raw = args.raw('x')! as CalcValue;
      final val = raw is ExprValue ? exprToDouble(raw.expr) : null;
      return PlotLayerValue(
        PlotLayer(
          kind: PlotLayerKind.vline,
          refValue: val,
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          dashed: args.boolVal('dashed', fallback: true),
        ),
      );
    },
  ),
  Command(
    name: 'hline',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('y', type: ParamType.any)],
      named: [
        ParamSpec.named('label', type: ParamType.string),
        ParamSpec.named('color', type: ParamType.string),
        ParamSpec.named('dashed', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Creates a horizontal reference line `y = value` for use inside `plot([...])`.',
    examples: ["plot([exp(-x), hline(0.5, label: 'half')], x, x: 0..4)"],
    run: (args, _) {
      final raw = args.raw('y')! as CalcValue;
      final val = raw is ExprValue ? exprToDouble(raw.expr) : null;
      return PlotLayerValue(
        PlotLayer(
          kind: PlotLayerKind.hline,
          refValue: val,
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          dashed: args.boolVal('dashed', fallback: true),
        ),
      );
    },
  ),
];

PlotValue _buildGrid2DPlot(
  BoundArgs args,
  List<Expr> exprs, {
  required PlotKind kind,
  required int minGrid,
  required int maxGrid,
}) {
  final freeVars = <String>{for (final e in exprs) ...e.freeVariables};
  final inferred = _inferVars2D(
    freeVars,
    explicitX: args.symbolOrNull('xVar'),
    explicitY: args.symbolOrNull('yVar'),
  );
  final xVar = inferred.xVar;
  final yVar = inferred.yVar;
  final xRange = args.numericRange('x');
  final yRange = args.numericRange('y');
  final grid = args.intVal('grid').clamp(minGrid, maxGrid);
  _validatePlot(exprs, {xVar, yVar}, kind: kind, xVar: xVar, yVar: yVar);

  return PlotValue(
    expressions: exprs,
    variable: xVar,
    yVariable: yVar,
    minX: xRange.start,
    maxX: xRange.end,
    minY: yRange.start,
    maxY: yRange.end,
    title: args.stringOrNull('title'),
    plotKind: kind,
    gridSize: grid,
    height: _parsePlotHeight(args),
  );
}

PlotValue _buildParametric2DPlot(
  BoundArgs args,
  List<Expr> exprs,
  String tVar,
) {
  final tRange = args.numericRange('t');
  _validatePlot(exprs, {tVar}, kind: PlotKind.parametric2d, xVar: tVar);
  return PlotValue(
    expressions: exprs,
    variable: tVar,
    minX: -1.0,
    maxX: 1.0,
    minY: -1.0,
    maxY: 1.0,
    minT: tRange.start,
    maxT: tRange.end,
    title: args.stringOrNull('title'),
    showGrid: args.boolVal('grid', fallback: true),
    plotKind: PlotKind.parametric2d,
    height: _parsePlotHeight(args),
  );
}

void _validatePlot(
  List<Expr> exprs,
  Set<String> allowedVars, {
  required PlotKind kind,
  required String xVar,
  String? yVar,
  String? zVar,
}) {
  final unbound = <String>{};
  for (final expr in exprs) {
    unbound.addAll(expr.freeVariables.difference(allowedVars));
  }
  if (unbound.isNotEmpty) {
    final sorted = unbound.toList()..sort();
    final quoted = sorted.map((v) => "'$v'").join(', ');
    final noun = sorted.length == 1 ? 'variable' : 'variables';
    final pronoun = sorted.length == 1 ? 'it' : 'them';
    throw ArgumentBindingException(
      'Unbound $noun $quoted in plot expression. Define $pronoun first.',
    );
  }
  for (final expr in exprs) {
    switch (kind) {
      case PlotKind.function2d || PlotKind.parametric2d || PlotKind.layered2d:
        try {
          expr.toFunction1D(xVar);
        } on Object {
          expr.toComplexFunction1D(xVar);
        }
      case PlotKind.complex2d || PlotKind.complex3d:
        expr.toComplexFunction1D(xVar);
      case PlotKind.surface3d ||
          PlotKind.heatmap2d ||
          PlotKind.vectorField2d ||
          PlotKind.ode2d:
        expr.toVectorFunction([xVar, yVar ?? 'y']);
      case PlotKind.vectorField3d:
        expr.toVectorFunction([xVar, yVar ?? 'y', zVar ?? 'z']);
      case PlotKind.scatter2d || PlotKind.stem2d || PlotKind.histogram2d:
        break;
    }
  }
}

({String xVar, String yVar}) _inferVars2D(
  Set<String> vars, {
  String? explicitX,
  String? explicitY,
}) {
  if (explicitX != null && explicitY != null) {
    return (xVar: explicitX, yVar: explicitY);
  }
  final remaining = vars.toList()..sort();
  final xVar =
      explicitX ?? (vars.contains('x') ? 'x' : remaining.firstOrNull ?? 'x');
  remaining.remove(xVar);
  final yVar =
      explicitY ?? (vars.contains('y') ? 'y' : remaining.firstOrNull ?? 'y');
  return (xVar: xVar, yVar: yVar);
}

double? _parsePlotHeight(BoundArgs args) =>
    args.doubleOrNull('height')?.clamp(160.0, 900.0);

List<Expr> _extractPlotExprs(CalcValue target) => switch (target) {
  ExprValue(:final expr) => [expr],
  VectorValue(:final vector) => [
    for (var i = 0; i < vector.length; i++) vector.getUnchecked(i),
  ],
  ListValue(:final elements) when elements.isNotEmpty => [
    for (final el in elements)
      if (el case ExprValue(:final expr))
        expr
      else
        throw ArgumentBindingException(
          "All elements of 'expr' must be expressions (got ${el.kind})",
        ),
  ],
  _ => throw ArgumentBindingException(
    "Argument 'expr' must be an expression, distribution, or list (got ${target.kind})",
  ),
};

PlotValue _plotDistributions(
  CalcValue rawTarget,
  BoundArgs args, {
  ({double start, double end})? explicitX,
  ({double start, double end})? yRange,
}) {
  final v = args.symbolOrNull('var') ?? 'x';
  final targets = rawTarget is ListValue ? rawTarget.elements : [rawTarget];

  if (targets.length == 1 && targets.first is DistributionValue) {
    final dist = targets.first as DistributionValue;
    final spec = buildDistributionPlotSpec(dist, v, explicitRange: explicitX);
    if (spec.isDiscrete) {
      final xs = spec.xs!;
      final ys = spec.ys!;
      var yMax = 0.0;
      for (final y in ys) {
        if (y > yMax) yMax = y;
      }
      return PlotValue(
        expressions: const [],
        variable: v,
        minX: explicitX?.start ?? spec.minX,
        maxX: explicitX?.end ?? spec.maxX,
        minY: yRange?.start ?? 0.0,
        maxY: yRange?.end ?? (yMax > 0 ? yMax * 1.15 : 1.0),
        title: args.stringOrNull('title') ?? dist.toCanonicalText(),
        showGrid: args.boolVal('grid', fallback: true),
        plotKind: PlotKind.stem2d,
        xs: xs,
        ys: ys,
        logX: args.stringVal('xscale') == 'log',
        logY: args.stringVal('yscale') == 'log',
        height: _parsePlotHeight(args),
      );
    }
    final expr = spec.expr!;
    _validatePlot([expr], {v}, kind: PlotKind.function2d, xVar: v);
    return PlotValue(
      expressions: [expr],
      variable: v,
      minX: explicitX?.start ?? spec.minX,
      maxX: explicitX?.end ?? spec.maxX,
      minY: yRange?.start,
      maxY: yRange?.end,
      title: args.stringOrNull('title') ?? dist.toCanonicalText(),
      showGrid: args.boolVal('grid', fallback: true),
      logX: args.stringVal('xscale') == 'log',
      logY: args.stringVal('yscale') == 'log',
      height: _parsePlotHeight(args),
    );
  }

  final exprs = <Expr>[];
  double? minX;
  double? maxX;
  for (final item in targets) {
    if (item is DistributionValue) {
      final spec = buildDistributionPlotSpec(item, v, explicitRange: explicitX);
      if (spec.isDiscrete || spec.expr == null) {
        throw ArgumentBindingException(
          'Multi-curve plot() only supports continuous distributions and expressions (got ${item.displayName}).',
        );
      }
      exprs.add(spec.expr!);
      minX = minX == null ? spec.minX : math.min(minX, spec.minX);
      maxX = maxX == null ? spec.maxX : math.max(maxX, spec.maxX);
    } else if (item is ExprValue) {
      exprs.add(item.expr);
    } else {
      throw ArgumentBindingException(
        "All elements of 'expr' must be expressions or continuous distributions (got ${item.kind})",
      );
    }
  }
  final resolvedMinX = explicitX?.start ?? minX ?? -10.0;
  final resolvedMaxX = explicitX?.end ?? maxX ?? 10.0;
  _validatePlot(exprs, {v}, kind: PlotKind.function2d, xVar: v);
  return PlotValue(
    expressions: exprs,
    variable: v,
    minX: resolvedMinX,
    maxX: resolvedMaxX,
    minY: yRange?.start,
    maxY: yRange?.end,
    title: args.stringOrNull('title'),
    yLabel: args.stringOrNull('ylabel'),
    y2Label: args.stringOrNull('y2label'),
    showGrid: args.boolVal('grid', fallback: true),
    logX: args.stringVal('xscale') == 'log',
    logY: args.stringVal('yscale') == 'log',
    height: _parsePlotHeight(args),
  );
}

PlotValue _buildMultivariateDistPlot(
  DistributionValue dist,
  BoundArgs args, {
  required PlotKind kind,
  ({double start, double end})? explicitX,
  ({double start, double end})? explicitY,
}) {
  final field = buildMultivariateDistributionField(
    dist,
    xRange: explicitX,
    yRange: explicitY,
  );
  final grid = args.has('grid') && args.raw('grid') is ExprValue
      ? args.intVal('grid').clamp(16, 128)
      : (kind == PlotKind.surface3d ? 44 : 64);
  return PlotValue(
    expressions: const [],
    variable: field.xLabel,
    yVariable: field.yLabel,
    minX: field.minX,
    maxX: field.maxX,
    minY: field.minY,
    maxY: field.maxY,
    title: args.stringOrNull('title') ?? dist.toCanonicalText(),
    plotKind: kind,
    gridSize: grid,
    height: _parsePlotHeight(args),
    distribution: dist,
  );
}

PlotValue _buildLayeredPlot(
  CalcValue rawTarget,
  BoundArgs args, {
  ({double start, double end})? explicitX,
  ({double start, double end})? yRange,
}) {
  final items = rawTarget is ListValue ? rawTarget.elements : [rawTarget];
  final explicitVar = args.symbolOrNull('var');
  var inferredVar = explicitVar;
  final rawLayers = <PlotLayer>[];

  for (final item in items) {
    if (item is PlotLayerValue) {
      if (inferredVar == null &&
          item.layer.expr != null &&
          item.layer.expr!.freeVariables.isNotEmpty) {
        inferredVar = inferVariable(item.layer.expr!);
      }
      rawLayers.add(item.layer);
    } else if (item is ExprValue) {
      inferredVar ??= inferVariable(item.expr);
      rawLayers.add(
        PlotLayer(
          kind: PlotLayerKind.curve,
          expr: item.expr,
          label: item.expr.toString(),
        ),
      );
    } else if (item is DistributionValue) {
      rawLayers.add(
        PlotLayer(
          kind: PlotLayerKind.curve,
          distribution: item,
          label: item.displayName,
          mode: 'auto',
        ),
      );
    } else if (item is PlotValue) {
      if (item.plotKind == PlotKind.histogram2d && item.xs != null) {
        rawLayers.add(
          PlotLayer(
            kind: PlotLayerKind.points,
            xs: item.xs,
            label: item.title ?? (item.density ? 'Density' : 'Histogram'),
            mode: 'histogram',
            fill: true,
            bins: item.bins ?? 15,
            density: item.density,
          ),
        );
      } else if ((item.plotKind == PlotKind.scatter2d ||
              item.plotKind == PlotKind.stem2d) &&
          item.xs != null &&
          item.ys != null) {
        rawLayers.add(
          PlotLayer(
            kind: PlotLayerKind.points,
            xs: item.xs,
            ys: item.ys,
            label: item.title ?? 'Points',
            mode: item.plotKind == PlotKind.stem2d ? 'stem' : 'scatter',
          ),
        );
      } else {
        for (final e in item.expressions) {
          inferredVar ??= item.variable;
          rawLayers.add(
            PlotLayer(kind: PlotLayerKind.curve, expr: e, label: e.toString()),
          );
        }
      }
    } else if (item is StringValue && item.value.isEmpty) {
      // Allow conditional empty string placeholders in layered lists.
      continue;
    } else {
      throw ArgumentBindingException(
        'Unsupported plot layer element of type ${item.kind}',
      );
    }
  }

  final v = inferredVar ?? 'x';
  double? autoMinX;
  double? autoMaxX;
  final resolvedLayers = <PlotLayer>[];

  // First pass: find natural X bounds. Prefer distribution layers over raw
  // sample points so heavy-tailed empirical outliers (e.g. Cauchy, Pareto) do
  // not blow up the plot domain.
  final hasDistributionLayer = rawLayers.any((l) => l.distribution != null);
  var hasDiscreteDistribution = false;
  for (final l in rawLayers) {
    if (l.distribution != null) {
      final sampled = sampleDistributionCurve(
        l.distribution!,
        curve: l.distributionCurve,
        explicitRange: explicitX,
      );
      if (sampled.isDiscrete) hasDiscreteDistribution = true;
      autoMinX = autoMinX == null
          ? sampled.minX
          : math.min(autoMinX, sampled.minX);
      autoMaxX = autoMaxX == null
          ? sampled.maxX
          : math.max(autoMaxX, sampled.maxX);
    } else if (!hasDistributionLayer &&
        l.kind == PlotLayerKind.points &&
        l.xs != null &&
        l.xs!.isNotEmpty) {
      for (final x in l.xs!) {
        if (!x.isFinite) continue;
        autoMinX = autoMinX == null ? x : math.min(autoMinX, x);
        autoMaxX = autoMaxX == null ? x : math.max(autoMaxX, x);
      }
    }
  }

  final minX = explicitX?.start ?? autoMinX ?? -10.0;
  final maxX = explicitX?.end ?? autoMaxX ?? 10.0;
  final finalRange = (start: minX, end: maxX > minX ? maxX : minX + 1.0);

  // Second pass: resolve distribution curve layers over the unified X range
  // and validate symbolic curve expressions.
  final exprsToValidate = <Expr>[];
  Object? firstCurveError;
  var sawCurveLayer = false;
  for (final l in rawLayers) {
    if (l.distribution != null) {
      final sampled = sampleDistributionCurve(
        l.distribution!,
        curve: l.distributionCurve,
        explicitRange: finalRange,
      );
      resolvedLayers.add(
        PlotLayer(
          kind: PlotLayerKind.points,
          xs: sampled.xs,
          ys: sampled.ys,
          label: l.label,
          color: l.color,
          mode: l.mode == 'auto' ? sampled.defaultMode : l.mode,
          dashed: l.dashed,
          fill: l.fill,
          fillOpacity: l.fillOpacity,
          fillBaseline: l.fillBaseline,
          yAxis: l.yAxis,
          visible: l.visible,
          width: l.width,
          isIntegerX: sampled.isDiscrete,
        ),
      );
    } else if (hasDiscreteDistribution &&
        l.kind == PlotLayerKind.points &&
        l.mode == 'histogram' &&
        l.ys == null &&
        l.xs != null &&
        !l.isIntegerX) {
      final allInt = l.xs!
          .where((x) => x.isFinite)
          .every((x) => (x - x.roundToDouble()).abs() < 1e-9);
      resolvedLayers.add(
        allInt
            ? PlotLayer(
                kind: l.kind,
                xs: l.xs,
                label: l.label,
                color: l.color,
                mode: l.mode,
                dashed: l.dashed,
                fill: l.fill,
                fillOpacity: l.fillOpacity,
                fillBaseline: l.fillBaseline,
                yAxis: l.yAxis,
                visible: l.visible,
                width: l.width,
                bins: l.bins,
                density: l.density,
                isIntegerX: true,
              )
            : l,
      );
    } else if (l.kind == PlotLayerKind.curve && l.expr != null) {
      sawCurveLayer = true;
      try {
        _validatePlot([l.expr!], {v}, kind: PlotKind.layered2d, xVar: v);
        exprsToValidate.add(l.expr!);
        resolvedLayers.add(l);
      } on Object catch (e) {
        firstCurveError ??= e;
      }
    } else {
      resolvedLayers.add(l);
    }
  }

  if (sawCurveLayer && exprsToValidate.isEmpty && firstCurveError != null) {
    throw firstCurveError;
  }

  return PlotValue(
    expressions: exprsToValidate,
    variable: v,
    minX: finalRange.start,
    maxX: finalRange.end,
    minY: yRange?.start,
    maxY: yRange?.end,
    title: args.stringOrNull('title'),
    yLabel: args.stringOrNull('ylabel'),
    y2Label: args.stringOrNull('y2label'),
    showGrid: args.boolVal('grid', fallback: true),
    plotKind: PlotKind.layered2d,
    logX: args.stringVal('xscale') == 'log',
    logY: args.stringVal('yscale') == 'log',
    height: _parsePlotHeight(args),
    layers: resolvedLayers,
  );
}
