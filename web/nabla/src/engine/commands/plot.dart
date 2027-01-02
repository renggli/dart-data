import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';
import 'distributions.dart';

/// Interactive 2D/3D plotting, vector field, complex domain-coloring, ODE,
/// scatter, histogram, and composable plot layer commands.
final List<Command> plotCommands = [
  Command(
    name: 'plot',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'x',
          type: ParamType.range,
          defaultValue: NumericRange(-10.0, 10.0),
        ),
        ParamSpec.named('y', type: ParamType.range),
        _titleParam,
        ParamSpec.named('yLabel', type: ParamType.string),
        ParamSpec.named('y2Label', type: ParamType.string),
        _heightParam,
        _gridBoolParam,
        _xScaleParam,
        _yScaleParam,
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
      final rawTarget = args.raw('target')! as NablaValue;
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
      final v = inferVariable(exprs.first, args.symbolOrNull('variable'));
      final xRange = args.numericRange('x');
      _validatePlot(exprs, {v}, kind: PlotKind.function2d, xVar: v);

      return _build2DPlotValue(
        args,
        expressions: exprs,
        variable: v,
        minX: xRange.start,
        maxX: xRange.end,
        minY: yRange?.start,
        maxY: yRange?.end,
      );
    },
  ),
  Command(
    name: 'plotParametric',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x'),
        ParamSpec.positional('y'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [_range2PiParam, _titleParam, _heightParam, _gridBoolParam],
    ),
    doc: 'Plots a 2D parametric curve (x(t), y(t)).',
    examples: ['plotParametric(cos(t), sin(t), t, range: 0..2*pi)'],
    run: (args, _) {
      final xExpr = args.expr('x');
      final yExpr = args.expr('y');
      final tVar = args.symbolOrNull('variable') ?? inferVariable(xExpr);
      return _buildParametric2DPlot(args, [xExpr, yExpr], tVar);
    },
  ),
  Command(
    name: 'plot3D',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional('xVariable', type: ParamType.symbol),
        ParamSpec.optional('yVariable', type: ParamType.symbol),
      ],
      named: [
        _range3XParam,
        _range3YParam,
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 48),
        _titleParam,
        _heightParam,
      ],
    ),
    doc: 'Plots a 3D surface z = f(x, y) or a 3D multivariate distribution density.',
    examples: ['plot3D(sin(x) * cos(y), x, y, x: -pi..pi, y: -pi..pi)'],
    appliesTo: (v) =>
        (v is ExprValue && v.expr.freeVariables.length == 2) ||
        (v is DistributionValue && v.family == DistributionFamily.multivariate),
    chipLabel: 'Plot 3D',
    buildChipCall: (input, _) => 'plot3D($input)',
    run: (args, _) => _runSurfaceOrHeatmap(
      args,
      commandName: 'plot3D',
      kind: PlotKind.surface3d,
      minGrid: 12,
      maxGrid: 128,
    ),
  ),
  Command(
    name: 'plotComplex',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        _rangeRealParam,
        _rangeImaginaryParam,
        ParamSpec.named(
          'contours',
          type: ParamType.boolean,
          defaultValue: true,
        ),
        _titleParam,
        _heightParam,
      ],
    ),
    doc: 'Renders a 2D domain-coloring plot of a complex function f(z) (hue = phase angle, brightness = modulus, contours = powers of 2).',
    examples: [
      'plotComplex((z^2 - 1)/(z + 2), z, real: -3..3, imaginary: -3..3)',
    ],
    run: (args, _) => _buildComplexPlot(args, kind: PlotKind.complex2d),
  ),
  Command(
    name: 'plotComplex3D',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        _rangeRealParam,
        _rangeImaginaryParam,
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 64),
        _titleParam,
        _heightParam,
      ],
    ),
    doc: 'Renders a 3D analytic landscape of |f(z)| colored by arg(f(z)).',
    examples: ['plotComplex3D(1/(z^2 + 1), z, real: -2..2, imaginary: -2..2)'],
    run: (args, _) => _buildComplexPlot(args, kind: PlotKind.complex3d),
  ),
  Command(
    name: 'plotOde',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('dependent', type: ParamType.symbol),
        ParamSpec.optional('independent', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'initialValue',
          type: ParamType.number,
          defaultValue: 1.0,
        ),
        ParamSpec.named(
          'range',
          type: ParamType.range,
          defaultValue: NumericRange(0.0, 10.0),
        ),
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'dormandPrince45',
          enumValues: ['dormandPrince45', 'rk4', 'bdf2', 'radau5'],
        ),
        ParamSpec.named('stepSize', type: ParamType.number),
        ParamSpec.named(
          'showSteps',
          type: ParamType.boolean,
          defaultValue: false,
        ),
        _titleParam,
        _heightParam,
        _gridBoolParam,
      ],
    ),
    doc: 'Numerically solves and plots dy/dt = expression(t, y) over range: t0..t1 from y(t0) = initialValue.',
    examples: ['plotOde(-y, y, t, initialValue: 1, range: 0..5)'],
    run: (args, _) {
      var rhs = args.expr('expression');
      if (rhs case Relational(op: RelationalOp.equal, :final right)) {
        rhs = right;
      }
      final yVar = args.symbolOrNull('dependent') ?? 'y';
      final tVar = args.symbolOrNull('independent') ?? 't';
      final y0 = args.number('initialValue');
      final tRange = args.numericRange('range');
      final method = args.string('method');
      final stepSize = args.numberOrNull('stepSize') ?? 0.01;
      if (!stepSize.isFinite || stepSize <= 0) {
        throw const ArgumentBindingException(
          'plotOde() stepSize must be positive and finite',
        );
      }
      final showSteps = args.boolean('showSteps');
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
      final sol = solveOde(
        f: (double t, Vector<double> y) => Vector.fromList([
          f(Vector.fromList([t, y[0]])),
        ]),
        t0: tRange.start,
        tEnd: tRange.end,
        y0: Vector.fromList([y0]),
        method: odeMethod,
        stepSize: stepSize,
        maxStep: math.max(1e-6, span.abs()),
        denseOutput: true,
      );

      final stepXs = sol.t;
      final stepYs = [for (final row in sol.y) row[0]];
      final List<double> curveXs;
      final List<double> curveYs;
      if (stepXs.length >= 2 && stepXs.first != stepXs.last) {
        final tStart = stepXs.first;
        final tSpan = stepXs.last - tStart;
        curveXs = [
          for (var i = 0; i < sampleCount; i++)
            tStart + tSpan * (i / (sampleCount - 1)),
        ];
        curveYs = [for (final t in curveXs) sol.at(t)[0]];
      } else {
        curveXs = stepXs;
        curveYs = stepYs;
      }

      return PlotValue(
        expressions: [rhs],
        variable: tVar,
        yVariable: yVar,
        minX: tRange.start,
        maxX: tRange.end,
        odeY0: y0,
        odeMethod: method,
        odeStepXs: stepXs,
        odeStepYs: stepYs,
        showSteps: showSteps,
        xs: curveXs,
        ys: curveYs,
        showGrid: args.boolean('grid'),
        title: args.stringOrNull('title'),
        plotKind: PlotKind.ode2d,
        height: _parsePlotHeight(args),
      );
    },
  ),
  Command(
    name: 'plotVectorField',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('vx'),
        ParamSpec.positional('vy'),
        ParamSpec.optional('xVariable', type: ParamType.symbol),
        ParamSpec.optional('yVariable', type: ParamType.symbol),
      ],
      named: [
        _range3XParam,
        _range3YParam,
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 18),
        _titleParam,
        _heightParam,
      ],
    ),
    doc: 'Plots a 2D vector field (vx(x, y), vy(x, y)).',
    examples: ['plotVectorField(-y, x, x, y, x: -3..3, y: -3..3)'],
    run: (args, _) => _buildGrid2DPlot(
      args,
      [args.expr('vx'), args.expr('vy')],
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
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional('xVariable', type: ParamType.symbol),
        ParamSpec.optional('yVariable', type: ParamType.symbol),
      ],
      named: [
        _range3XParam,
        _range3YParam,
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 64),
        _titleParam,
        ParamSpec.named('xLabel', type: ParamType.string),
        ParamSpec.named('yLabel', type: ParamType.string),
        _heightParam,
      ],
    ),
    doc: 'Plots a 2D scalar heatmap z = f(x, y), a multivariate distribution density heatmap, or a 2D empirical sample frequency/density heatmap.',
    examples: ['heatmap(sin(x)*cos(y), x, y, x: -pi..pi, y: -pi..pi)'],
    run: (args, _) => _runSurfaceOrHeatmap(
      args,
      commandName: 'heatmap',
      kind: PlotKind.heatmap2d,
      minGrid: 16,
      maxGrid: 200,
    ),
  ),
  Command(
    name: 'plotVectorField3D',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('vx'),
        ParamSpec.positional('vy'),
        ParamSpec.positional('vz'),
        ParamSpec.optional('xVariable', type: ParamType.symbol),
        ParamSpec.optional('yVariable', type: ParamType.symbol),
        ParamSpec.optional('zVariable', type: ParamType.symbol),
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
        _titleParam,
        _heightParam,
      ],
    ),
    doc: 'Plots a 3D vector field (vx, vy, vz).',
    examples: [
      'plotVectorField3D(-y, x, z, x, y, z, x: -2..2, y: -2..2, z: -2..2)',
    ],
    run: (args, _) {
      final vxExpr = args.expr('vx');
      final vyExpr = args.expr('vy');
      final vzExpr = args.expr('vz');
      final xVar = args.symbolOrNull('xVariable') ?? 'x';
      final yVar = args.symbolOrNull('yVariable') ?? 'y';
      final zVar = args.symbolOrNull('zVariable') ?? 'z';
      final xRange = args.numericRange('x');
      final yRange = args.numericRange('y');
      final zRange = args.numericRange('z');
      final grid = args.integer('grid').clamp(3, 10);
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
    name: 'plotPolar',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('radius'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [_range2PiParam, _titleParam, _heightParam, _gridBoolParam],
    ),
    doc: 'Plots a polar curve r = radius(theta).',
    examples: ['plotPolar(1 + cos(theta), theta, range: 0..2*pi)'],
    run: (args, _) {
      final rExpr = args.expr('radius');
      final thetaVar = args.symbolOrNull('variable') ?? inferVariable(rExpr);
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
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [
        _titleParam,
        ParamSpec.named('xLabel', type: ParamType.string),
        ParamSpec.named('yLabel', type: ParamType.string),
        _heightParam,
        _gridBoolParam,
        _xScaleParam,
        _yScaleParam,
      ],
    ),
    doc: 'Plots a 2D scatter plot of (x[i], y[i]) points, a list/matrix of point vectors, or a list of 2×2+ matrices (plotting diagonal entries).',
    examples: ['scatter([1, 2, 3, 4], [1, 4, 9, 16])'],
    run: (args, _) {
      final rawXs = args.raw('x')! as NablaValue;
      final rawYs = args.raw('y');
      final List<double> xs;
      final List<double> ys;
      if (rawYs == null) {
        final extracted = _extractSamplePoints2D(rawXs, commandName: 'scatter');
        if (extracted == null) {
          throw const ArgumentBindingException(
            'scatter() expects either (x, y) vectors, a list/matrix of 2D points, or a list of 2×2+ matrices',
          );
        }
        xs = extracted.xs;
        ys = extracted.ys;
      } else {
        xs = valueToDoubleList(rawXs);
        ys = valueToDoubleList(rawYs as NablaValue);
      }
      if (xs.length != ys.length || xs.isEmpty) {
        throw const ArgumentBindingException(
          'scatter() requires non-empty x and y vectors of equal length',
        );
      }
      final xBounds = _finiteBounds(xs);
      final yBounds = _finiteBounds(ys);
      return PlotValue(
        expressions: const [],
        variable: args.stringOrNull('xLabel') ?? 'x',
        yLabel: args.stringOrNull('yLabel'),
        minX: xBounds.min,
        maxX: xBounds.max,
        minY: yBounds.min,
        maxY: yBounds.max,
        title: args.stringOrNull('title'),
        showGrid: args.boolean('grid'),
        plotKind: PlotKind.scatter2d,
        xs: xs,
        ys: ys,
        logX: args.string('xScale') == 'log',
        logY: args.string('yScale') == 'log',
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
        _titleParam,
        _heightParam,
        _gridBoolParam,
      ],
    ),
    doc: 'Plots a frequency or probability density histogram of a numeric vector or list.',
    examples: [
      'histogram([1, 2, 2, 3, 3, 3, 4, 5], bins: 5)',
      'histogram([1, 2, 2, 3, 3, 3, 4, 5], bins: 5, density: true)',
    ],
    run: (args, _) {
      final data = valueToDoubleList(args.raw('data')! as NablaValue);
      if (data.isEmpty) {
        throw const ArgumentBindingException(
          'histogram() requires a non-empty data sequence',
        );
      }
      final bins = args.integer('bins').clamp(1, 200);
      final density = args.boolean('density');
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
        showGrid: args.boolean('grid'),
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
          enumValues: ['pdf', 'cdf', 'survival', 'logPdf', 'hazard'],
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
    doc: 'Creates a composable 2D plot layer from an expression, distribution, or sample vector for use inside plot([...]).',
    examples: [
      "plot([layer(sin(x), label: 'sin(x)', fill: true), layer(cos(x), label: 'cos(x)', dashed: true, visible: false)], x, x: -pi..pi)",
    ],
    run: (args, _) {
      final raw = args.raw('target')! as NablaValue;
      final label = args.stringOrNull('label');
      final color = args.stringOrNull('color');
      final explicitMode = args.stringOrNull('mode');
      final curve = args.string('curve');
      final dashed = args.boolean('dashed');
      final fill = args.boolean('fill');
      final fillOpacity = args.number('fillOpacity').clamp(0.0, 1.0);
      final yAxis = args.string('axis');
      final visible = args.boolean('visible');
      final width = args.number('width').clamp(0.5, 8.0);
      final bins = args.integer('bins').clamp(1, 200);
      final density = args.boolean('density');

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
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [
        ParamSpec.named('label', type: ParamType.string),
        ParamSpec.named('color', type: ParamType.string),
        ParamSpec.named('visible', type: ParamType.boolean, defaultValue: true),
      ],
    ),
    doc: 'Creates an annotated point-marker layer from [[x, y], ...] pairs, (x, y) vectors, or extrema(...) output for use inside plot([...]).',
    examples: [
      "plot([x^2 - 1, markers([[-1, 0], [1, 0]], label: 'Roots')], x, x: -3..3)",
    ],
    run: (args, _) {
      final rawPts = args.raw('points')! as NablaValue;
      final rawYs = args.raw('y');
      final xs = <double>[];
      final ys = <double>[];
      final labels = <String?>[];
      void addPoint(double? x, double? y, [String? label]) {
        if (x != null && y != null && x.isFinite && y.isFinite) {
          xs.add(x);
          ys.add(y);
          labels.add(label);
        }
      }

      if (rawYs != null) {
        final xList = valueToDoubleList(rawPts);
        final yList = valueToDoubleList(rawYs as NablaValue);
        final n = math.min(xList.length, yList.length);
        for (var i = 0; i < n; i++) {
          addPoint(xList[i], yList[i]);
        }
      } else if (rawPts is MatrixValue && rawPts.matrix.columnCount >= 2) {
        for (var r = 0; r < rawPts.matrix.rowCount; r++) {
          addPoint(
            exprToDouble(rawPts.matrix.getUnchecked(r, 0)),
            exprToDouble(rawPts.matrix.getUnchecked(r, 1)),
          );
        }
      } else if (rawPts is ListValue) {
        for (final el in rawPts.elements) {
          if (el is ListValue && el.elements.length >= 2) {
            final hasTag =
                el.elements[0] is StringValue && el.elements.length >= 3;
            final xVal = hasTag ? el.elements[1] : el.elements[0];
            final yVal = hasTag ? el.elements[2] : el.elements[1];
            addPoint(
              xVal is ExprValue ? exprToDouble(xVal.expr) : null,
              yVal is ExprValue ? exprToDouble(yVal.expr) : null,
              hasTag ? (el.elements[0] as StringValue).value : null,
            );
          } else if (el is VectorValue && el.vector.length >= 2) {
            addPoint(
              exprToDouble(el.vector.getUnchecked(0)),
              exprToDouble(el.vector.getUnchecked(1)),
            );
          } else if (el is ExprValue) {
            addPoint(exprToDouble(el.expr), 0.0);
          }
        }
      } else if (rawPts is VectorValue) {
        if (rawPts.vector.length == 2) {
          addPoint(
            exprToDouble(rawPts.vector.getUnchecked(0)),
            exprToDouble(rawPts.vector.getUnchecked(1)),
          );
        } else {
          for (var i = 0; i < rawPts.vector.length; i++) {
            addPoint(exprToDouble(rawPts.vector.getUnchecked(i)), 0.0);
          }
        }
      } else if (rawPts is ExprValue) {
        addPoint(exprToDouble(rawPts.expr), 0.0);
      }
      return PlotLayerValue(
        PlotLayer(
          kind: PlotLayerKind.markers,
          xs: xs,
          ys: ys,
          markerLabels: labels,
          label: args.stringOrNull('label') ?? 'Points',
          color: args.stringOrNull('color'),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'verticalLine',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('x', type: ParamType.any)],
      named: _refLineNamedParams,
    ),
    doc: 'Creates a vertical reference line x = value for use inside plot([...]).',
    examples: ["plot([sin(x), verticalLine(pi/2, label: 'π/2')], x, x: 0..pi)"],
    run: (args, _) => _buildRefLine(args, 'x', PlotLayerKind.verticalLine),
  ),
  Command(
    name: 'horizontalLine',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('y', type: ParamType.any)],
      named: _refLineNamedParams,
    ),
    doc: 'Creates a horizontal reference line y = value for use inside plot([...]).',
    examples: [
      "plot([exp(-x), horizontalLine(0.5, label: 'half')], x, x: 0..4)",
    ],
    run: (args, _) => _buildRefLine(args, 'y', PlotLayerKind.horizontalLine),
  ),
];

PlotLayerValue _buildRefLine(BoundArgs args, String param, PlotLayerKind kind) {
  final raw = args.raw(param)! as NablaValue;
  final val = raw is ExprValue ? exprToDouble(raw.expr) : null;
  return PlotLayerValue(
    PlotLayer(
      kind: kind,
      refValue: val,
      label: args.stringOrNull('label'),
      color: args.stringOrNull('color'),
      dashed: args.boolean('dashed'),
    ),
  );
}

PlotValue _build2DPlotValue(
  BoundArgs args, {
  required List<Expr> expressions,
  required String variable,
  required double minX,
  required double maxX,
  double? minY,
  double? maxY,
  String? titleOverride,
  PlotKind plotKind = PlotKind.function2d,
  List<double>? xs,
  List<double>? ys,
  List<PlotLayer> layers = const [],
  DistributionValue? distribution,
  bool includeYLabels = true,
}) => PlotValue(
  expressions: expressions,
  variable: variable,
  minX: minX,
  maxX: maxX,
  minY: minY,
  maxY: maxY,
  title: args.stringOrNull('title') ?? titleOverride,
  yLabel: includeYLabels ? args.stringOrNull('yLabel') : null,
  y2Label: includeYLabels ? args.stringOrNull('y2Label') : null,
  showGrid: args.boolean('grid'),
  plotKind: plotKind,
  xs: xs,
  ys: ys,
  logX: args.string('xScale') == 'log',
  logY: args.string('yScale') == 'log',
  height: _parsePlotHeight(args),
  layers: layers,
  distribution: distribution,
);

PlotValue _runSurfaceOrHeatmap(
  BoundArgs args, {
  required String commandName,
  required PlotKind kind,
  required int minGrid,
  required int maxGrid,
}) {
  final raw = args.raw('target')! as NablaValue;
  if (raw is DistributionValue) {
    return _buildMultivariateDistPlot(
      raw,
      args,
      kind: kind,
      explicitX: args.raw('x') is RangeValue ? args.numericRange('x') : null,
      explicitY: args.raw('y') is RangeValue ? args.numericRange('y') : null,
    );
  }
  if (kind == PlotKind.heatmap2d && (raw is ListValue || raw is MatrixValue)) {
    final extracted = _extractSamplePoints2D(raw, commandName: commandName);
    if (extracted == null || extracted.xs.isEmpty) {
      throw ArgumentBindingException(
        '$commandName() expects a 2-variable expression, multivariate distribution, or list/matrix of 2D samples',
      );
    }
    return _buildSampleHeatmapPlot(
      extracted.xs,
      extracted.ys,
      args,
      explicitX: args.raw('x') is RangeValue ? args.numericRange('x') : null,
      explicitY: args.raw('y') is RangeValue ? args.numericRange('y') : null,
      minGrid: minGrid,
      maxGrid: maxGrid,
    );
  }
  if (raw is! ExprValue) {
    throw ArgumentBindingException(
      '$commandName() expects a 2-variable expression or multivariate distribution (got ${raw.kind})',
    );
  }
  return _buildGrid2DPlot(
    args,
    [raw.expr],
    kind: kind,
    minGrid: minGrid,
    maxGrid: maxGrid,
  );
}

PlotValue _buildComplexPlot(BoundArgs args, {required PlotKind kind}) {
  final expr = args.expr('expression');
  final zVar = args.symbolOrNull('variable') ?? inferVariable(expr);
  final reRange = args.numericRange('real');
  final imRange = args.numericRange('imaginary');
  _validatePlot([expr], {zVar}, kind: kind, xVar: zVar);

  return PlotValue(
    expressions: [expr],
    variable: zVar,
    minX: reRange.start,
    maxX: reRange.end,
    minY: imRange.start,
    maxY: imRange.end,
    showContours: kind == PlotKind.complex2d ? args.boolean('contours') : true,
    title: args.stringOrNull('title'),
    plotKind: kind,
    gridSize: kind == PlotKind.complex3d
        ? args.integer('grid').clamp(12, 128)
        : 48,
    height: _parsePlotHeight(args),
  );
}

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
    explicitX: args.symbolOrNull('xVariable'),
    explicitY: args.symbolOrNull('yVariable'),
  );
  final xVar = inferred.xVar;
  final yVar = inferred.yVar;
  final xRange = args.numericRange('x');
  final yRange = args.numericRange('y');
  final grid = args.integer('grid').clamp(minGrid, maxGrid);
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
  final tRange = args.numericRange('range');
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
    showGrid: args.boolean('grid'),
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
    args.numberOrNull('height')?.clamp(160.0, 900.0);

List<Expr> _extractPlotExprs(NablaValue target) => switch (target) {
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
          "All elements of 'target' must be expressions (got ${el.kind})",
        ),
  ],
  _ => throw ArgumentBindingException(
    "Argument 'target' must be an expression, distribution, or list (got ${target.kind})",
  ),
};

PlotValue _plotDistributions(
  NablaValue rawTarget,
  BoundArgs args, {
  ({double start, double end})? explicitX,
  ({double start, double end})? yRange,
}) {
  final v = args.symbolOrNull('variable') ?? 'x';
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
      return _build2DPlotValue(
        args,
        expressions: const [],
        variable: v,
        minX: explicitX?.start ?? spec.minX,
        maxX: explicitX?.end ?? spec.maxX,
        minY: yRange?.start ?? 0.0,
        maxY: yRange?.end ?? (yMax > 0 ? yMax * 1.15 : 1.0),
        titleOverride: dist.toCanonicalText(),
        plotKind: PlotKind.stem2d,
        xs: xs,
        ys: ys,
        distribution: dist,
        includeYLabels: false,
      );
    }
    final expr = spec.expr!;
    _validatePlot([expr], {v}, kind: PlotKind.function2d, xVar: v);
    return _build2DPlotValue(
      args,
      expressions: [expr],
      variable: v,
      minX: explicitX?.start ?? spec.minX,
      maxX: explicitX?.end ?? spec.maxX,
      minY: yRange?.start,
      maxY: yRange?.end,
      titleOverride: dist.toCanonicalText(),
      includeYLabels: false,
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
        "All elements of 'target' must be expressions or continuous distributions (got ${item.kind})",
      );
    }
  }
  final resolvedMinX = explicitX?.start ?? minX ?? -10.0;
  final resolvedMaxX = explicitX?.end ?? maxX ?? 10.0;
  _validatePlot(exprs, {v}, kind: PlotKind.function2d, xVar: v);
  return _build2DPlotValue(
    args,
    expressions: exprs,
    variable: v,
    minX: resolvedMinX,
    maxX: resolvedMaxX,
    minY: yRange?.start,
    maxY: yRange?.end,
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
  final rawGrid = args.raw('grid');
  final grid = rawGrid is int
      ? rawGrid.clamp(16, 128)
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
  NablaValue rawTarget,
  BoundArgs args, {
  ({double start, double end})? explicitX,
  ({double start, double end})? yRange,
}) {
  final items = rawTarget is ListValue ? rawTarget.elements : [rawTarget];
  final explicitVar = args.symbolOrNull('variable');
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

  return _build2DPlotValue(
    args,
    expressions: exprsToValidate,
    variable: v,
    minX: finalRange.start,
    maxX: finalRange.end,
    minY: yRange?.start,
    maxY: yRange?.end,
    plotKind: PlotKind.layered2d,
    layers: resolvedLayers,
  );
}

({List<double> xs, List<double> ys})? _extractSamplePoints2D(
  NablaValue raw, {
  required String commandName,
}) {
  if (raw is ListValue &&
      raw.elements.isNotEmpty &&
      raw.elements.every((e) => e is VectorValue && e.vector.length >= 2)) {
    final xs = <double>[];
    final ys = <double>[];
    for (final el in raw.elements) {
      final v = (el as VectorValue).vector;
      final x = exprToDouble(v.getUnchecked(0));
      final y = exprToDouble(v.getUnchecked(1));
      if (x == null || y == null) {
        throw ArgumentBindingException(
          '$commandName() point coordinates must be real numbers',
        );
      }
      xs.add(x);
      ys.add(y);
    }
    return (xs: xs, ys: ys);
  }
  if (raw is ListValue &&
      raw.elements.isNotEmpty &&
      raw.elements.every(
        (e) =>
            e is MatrixValue &&
            e.matrix.rowCount >= 2 &&
            e.matrix.columnCount >= 2,
      )) {
    final xs = <double>[];
    final ys = <double>[];
    for (final el in raw.elements) {
      final m = (el as MatrixValue).matrix;
      final x = exprToDouble(m.getUnchecked(0, 0));
      final y = exprToDouble(m.getUnchecked(1, 1));
      if (x == null || y == null) {
        throw ArgumentBindingException(
          '$commandName() matrix entries must be real numbers',
        );
      }
      xs.add(x);
      ys.add(y);
    }
    return (xs: xs, ys: ys);
  }
  if (raw is MatrixValue &&
      raw.matrix.rowCount > 0 &&
      raw.matrix.columnCount >= 2) {
    final xs = <double>[];
    final ys = <double>[];
    for (var r = 0; r < raw.matrix.rowCount; r++) {
      final x = exprToDouble(raw.matrix.getUnchecked(r, 0));
      final y = exprToDouble(raw.matrix.getUnchecked(r, 1));
      if (x == null || y == null) {
        throw ArgumentBindingException(
          '$commandName() matrix entries must be real numbers',
        );
      }
      xs.add(x);
      ys.add(y);
    }
    return (xs: xs, ys: ys);
  }
  return null;
}

({double min, double max, bool hasFinite}) _finiteBounds(List<double> values) {
  var lo = double.infinity;
  var hi = double.negativeInfinity;
  for (final v in values) {
    if (!v.isFinite) continue;
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  if (!lo.isFinite || !hi.isFinite) {
    return (min: -1.0, max: 1.0, hasFinite: false);
  }
  return (min: lo, max: hi, hasFinite: true);
}

PlotValue _buildSampleHeatmapPlot(
  List<double> xs,
  List<double> ys,
  BoundArgs args, {
  required int minGrid,
  required int maxGrid,
  ({double start, double end})? explicitX,
  ({double start, double end})? explicitY,
}) {
  final xBounds = _finiteBounds(xs);
  final yBounds = _finiteBounds(ys);
  if (!xBounds.hasFinite || !yBounds.hasFinite) {
    throw const ArgumentBindingException(
      'heatmap() requires at least one finite 2D sample point',
    );
  }
  final allInt =
      xs.every((v) => !v.isFinite || (v - v.roundToDouble()).abs() < 1e-9) &&
      ys.every((v) => !v.isFinite || (v - v.roundToDouble()).abs() < 1e-9);

  var minX = explicitX?.start ?? (allInt ? xBounds.min - 0.5 : xBounds.min);
  var maxX = explicitX?.end ?? (allInt ? xBounds.max + 0.5 : xBounds.max);
  var minY = explicitY?.start ?? (allInt ? yBounds.min - 0.5 : yBounds.min);
  var maxY = explicitY?.end ?? (allInt ? yBounds.max + 0.5 : yBounds.max);
  if (minX == maxX) {
    minX -= 0.5;
    maxX += 0.5;
  }
  if (minY == maxY) {
    minY -= 0.5;
    maxY += 0.5;
  }

  return PlotValue(
    expressions: const [],
    variable: args.stringOrNull('xLabel') ?? 'x',
    yVariable: args.stringOrNull('yLabel') ?? 'y',
    minX: minX,
    maxX: maxX,
    minY: minY,
    maxY: maxY,
    title: args.stringOrNull('title'),
    plotKind: PlotKind.heatmap2d,
    gridSize: args.integer('grid').clamp(minGrid, maxGrid),
    xs: xs,
    ys: ys,
    height: _parsePlotHeight(args),
  );
}

const _titleParam = ParamSpec.named('title', type: ParamType.string);
const _heightParam = ParamSpec.named('height', type: ParamType.number);
const _gridBoolParam = ParamSpec.named(
  'grid',
  type: ParamType.boolean,
  defaultValue: true,
);
const _xScaleParam = ParamSpec.named(
  'xScale',
  type: ParamType.string,
  defaultValue: 'linear',
  enumValues: ['linear', 'log'],
);
const _yScaleParam = ParamSpec.named(
  'yScale',
  type: ParamType.string,
  defaultValue: 'linear',
  enumValues: ['linear', 'log'],
);
const _range3XParam = ParamSpec.named(
  'x',
  type: ParamType.range,
  defaultValue: NumericRange(-3.0, 3.0),
);
const _range3YParam = ParamSpec.named(
  'y',
  type: ParamType.range,
  defaultValue: NumericRange(-3.0, 3.0),
);
const _rangeRealParam = ParamSpec.named(
  'real',
  type: ParamType.range,
  defaultValue: NumericRange(-3.0, 3.0),
);
const _rangeImaginaryParam = ParamSpec.named(
  'imaginary',
  type: ParamType.range,
  defaultValue: NumericRange(-3.0, 3.0),
);
const _range2PiParam = ParamSpec.named(
  'range',
  type: ParamType.range,
  defaultValue: NumericRange(0.0, 6.283185307179586, label: '0..2*pi'),
);
const _refLineNamedParams = [
  ParamSpec.named('label', type: ParamType.string),
  ParamSpec.named('color', type: ParamType.string),
  ParamSpec.named('dashed', type: ParamType.boolean, defaultValue: true),
];
