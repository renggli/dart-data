import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';
import 'distributions.dart';

/// Unified 2D (`plot`) and 3D (`plot3D`) scene commands plus dedicated 2D and
/// 3D composable plot layer constructors.
final List<Command> plotCommands = [
  // ---------------------------------------------------------------------------
  // Top-level scene commands (2)
  // ---------------------------------------------------------------------------
  Command(
    name: 'plot',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('target', type: ParamType.any)],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        _titleParam,
        ParamSpec.named('xLabel', type: ParamType.string),
        ParamSpec.named('yLabel', type: ParamType.string),
        ParamSpec.named('y2Label', type: ParamType.string),
        _heightParam,
        _gridBoolParam,
        _xScaleParam,
        _yScaleParam,
        ParamSpec.named('equalAspect', type: ParamType.boolean),
      ],
    ),
    doc: 'Builds a 2D interactive plot from expressions, distributions, or composable 2D plot layers.',
    examples: [
      'plot(sin(x), x: -pi..pi)',
      "plot([curve(sin(x), x, label: 'sin'), vertical(pi/2, label: 'π/2')], x: 0..pi)",
      'plot(NormalDistribution(0, 1))',
    ],
    chipLabel: 'Plot',
    appliesTo: (v) =>
        (v is ExprValue && v.expr.freeVariables.length <= 1) ||
        v is DistributionValue ||
        (v is PlotLayerValue && !v.is3d),
    buildChipCall: (input, _) => 'plot($input)',
    run: (args, _) => _buildScene2DCommand(args),
  ),
  Command(
    name: 'plot3D',
    category: CommandCategory.plot,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('target', type: ParamType.any)],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('z', type: ParamType.range),
        _titleParam,
        ParamSpec.named('xLabel', type: ParamType.string),
        ParamSpec.named('yLabel', type: ParamType.string),
        ParamSpec.named('zLabel', type: ParamType.string),
        _heightParam,
        ParamSpec.named('equalAspect', type: ParamType.boolean),
      ],
    ),
    doc: 'Builds a 3D interactive WebGL2 plot from 2-variable expressions, multivariate distributions, or composable 3D plot layers.',
    examples: [
      'plot3D(sin(x) * cos(y), x: -pi..pi, y: -pi..pi)',
      'plot3D([surface(x^2 + y^2, [x, y]), plane(z = 2, opacity: 0.35)], x: -2..2, y: -2..2)',
    ],
    chipLabel: 'Plot 3D',
    appliesTo: (v) =>
        (v is ExprValue && v.expr.freeVariables.length == 2) ||
        (v is DistributionValue &&
            v.family == DistributionFamily.multivariate) ||
        (v is PlotLayerValue && v.is3d),
    buildChipCall: (input, _) => 'plot3D($input)',
    run: (args, _) => _buildScene3DCommand(args),
  ),

  // ---------------------------------------------------------------------------
  // 2D Layer Commands (14)
  // ---------------------------------------------------------------------------
  Command(
    name: 'curve',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        _labelParam,
        _colorStrParam,
        ParamSpec.named(
          'mode',
          type: ParamType.string,
          enumValues: ['continuous', 'step', 'stem'],
        ),
        ParamSpec.named(
          'curve',
          type: ParamType.string,
          defaultValue: 'pdf',
          enumValues: ['pdf', 'cdf', 'survival', 'logPdf', 'hazard'],
        ),
        _dashedParam,
        ParamSpec.named('fill', type: ParamType.boolean, defaultValue: false),
        ParamSpec.named('fillColor', type: ParamType.string),
        ParamSpec.named(
          'fillOpacity',
          type: ParamType.number,
          defaultValue: 0.2,
        ),
        _widthParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D explicit curve y = f(x) or univariate probability distribution layer for plot(...).',
    examples: [
      "plot([curve(sin(x), x, label: 'sin', fill: true), curve(cos(x), x, label: 'cos', dashed: true)], x: -pi..pi)",
    ],
    run: (args, _) {
      final raw = args.raw('target')! as NablaValue;
      final xr = args.numericRangeOrNull('x');
      final label = args.stringOrNull('label');
      final color = args.stringOrNull('color');
      final explicitMode = args.stringOrNull('mode');
      final curve = args.string('curve');
      final dashed = args.boolean('dashed');
      final fill = args.boolean('fill');
      final fillColor = args.stringOrNull('fillColor');
      final fillOpacity = args.number('fillOpacity').clamp(0.0, 1.0);
      final width = args.number('width').clamp(0.5, 10.0);
      final opacity = args.number('opacity').clamp(0.0, 1.0);
      final yAxis = args.string('axis');
      final visible = args.boolean('visible');

      if (raw is ExprValue) {
        final v = args.symbolOrNull('variable') ?? inferVariable(raw.expr);
        _validateExprs([raw.expr], {v}, complexOk: true);
        return PlotLayerValue(
          CurvePlotLayer(
            expr: raw.expr,
            variable: v,
            minX: xr?.start,
            maxX: xr?.end,
            label: label ?? raw.expr.toString(),
            color: color,
            mode: explicitMode ?? 'continuous',
            dashed: dashed,
            fill: fill,
            fillColor: fillColor,
            fillOpacity: fillOpacity,
            width: width,
            opacity: opacity,
            yAxis: yAxis,
            visible: visible,
          ),
        );
      }
      if (raw is DistributionValue) {
        if (raw.family == DistributionFamily.multivariate) {
          throw ArgumentBindingException(
            'curve() does not support multivariate distribution ${raw.displayName}; use scalarField() or surface() instead',
          );
        }
        sampleDistributionCurve(
          raw,
          curve: curve,
          explicitRange: xr,
          samples: 32,
        );
        return PlotLayerValue(
          CurvePlotLayer(
            distribution: raw,
            distributionCurve: curve,
            minX: xr?.start,
            maxX: xr?.end,
            label: label ?? '${raw.displayName} ($curve)',
            color: color,
            mode: explicitMode ?? 'auto',
            dashed: dashed,
            fill: fill,
            fillColor: fillColor,
            fillOpacity: fillOpacity,
            width: width,
            opacity: opacity,
            yAxis: yAxis,
            visible: visible,
          ),
        );
      }
      throw ArgumentBindingException(
        'curve() expects an expression or univariate distribution (got ${raw.kind})',
      );
    },
  ),
  Command(
    name: 'parametric',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expressions', type: ParamType.exprList),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        _range2PiParam,
        _labelParam,
        _colorStrParam,
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D parametric curve layer [x(t), y(t)] for plot(...).',
    examples: ['plot(parametric([cos(t), sin(t)], t, range: 0..2*pi))'],
    run: (args, _) {
      final exprs = args.exprList('expressions');
      if (exprs.length != 2) {
        throw ArgumentBindingException(
          'parametric() expects exactly 2 expressions [x(t), y(t)] (got ${exprs.length})',
        );
      }
      final tVar = args.symbolOrNull('variable') ?? _infer1DVariable(exprs);
      final r = args.numericRange('range');
      _validateExprs(exprs, {tVar});
      return PlotLayerValue(
        ParametricPlotLayer(
          is3d: false,
          expressions: exprs,
          variables: [tVar],
          rangeMins: [r.start],
          rangeMaxs: [r.end],
          width: args.number('width').clamp(0.5, 10.0),
          dashed: args.boolean('dashed'),
          yAxis: args.string('axis'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'polar',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('radius'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        _range2PiParam,
        _labelParam,
        _colorStrParam,
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D polar curve layer r(theta) for plot(...).',
    examples: ['plot(polar(1 + cos(theta), theta, range: 0..2*pi))'],
    run: (args, _) {
      final rExpr = args.expr('radius');
      final thetaVar = args.symbolOrNull('variable') ?? inferVariable(rExpr);
      final r = args.numericRange('range');
      _validateExprs([rExpr], {thetaVar});
      return PlotLayerValue(
        PolarPlotLayer(
          is3d: false,
          radius: rExpr,
          variables: [thetaVar],
          rangeMins: [r.start],
          rangeMaxs: [r.end],
          width: args.number('width').clamp(0.5, 10.0),
          dashed: args.boolean('dashed'),
          yAxis: args.string('axis'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'scatter',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: _scatter2DNamedParams,
    ),
    doc: 'Creates a 2D scatter/marker layer supporting (x, y) vectors, [[x, y], ...], matrices, extrema(...) triples, 1D roots, and per-point color/size/opacity as values, lists, or functions.',
    examples: [
      'plot(scatter([1, 2, 3, 4], [1, 4, 9, 16]))',
      "plot([x^2 - 1, scatter([[-1, 0], [1, 0]], label: 'Roots', color: '#ef4444')], x: -3..3)",
    ],
    run: (args, ctx) => _buildScatterLayer(args, ctx, is3d: false),
  ),
  Command(
    name: 'line',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [
        _labelParam,
        _colorStrParam,
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D polyline layer connecting ordered (x, y) points for plot(...).',
    examples: ['plot(line([[0, 0], [1, 2], [3, 1], [4, 3]]))'],
    run: (args, _) => _buildLineLayer(args, is3d: false),
  ),
  Command(
    name: 'histogram',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
      named: [
        ParamSpec.named('bins', type: ParamType.integer, defaultValue: 15),
        ParamSpec.named(
          'density',
          type: ParamType.boolean,
          defaultValue: false,
        ),
        _labelParam,
        _colorStrParam,
        ParamSpec.named('opacity', type: ParamType.number, defaultValue: 0.75),
        ParamSpec.named('stroke', type: ParamType.string),
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 1D frequency or density histogram layer for plot(...).',
    examples: ['plot(histogram([1, 2, 2, 3, 3, 3, 4, 5], bins: 5))'],
    run: (args, _) {
      final data = valueToDoubleList(args.raw('data')! as NablaValue);
      if (data.isEmpty) {
        throw const ArgumentBindingException(
          'histogram() requires a non-empty data sequence',
        );
      }
      final density = args.boolean('density');
      return PlotLayerValue(
        HistogramPlotLayer(
          is3d: false,
          xs: data,
          bins: args.integer('bins').clamp(1, 200),
          density: density,
          label:
              args.stringOrNull('label') ?? (density ? 'Density' : 'Histogram'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          stroke: args.stringOrNull('stroke'),
          yAxis: args.string('axis'),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'vectorField',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('components', type: ParamType.exprList),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 18),
        _colormapPlasmaParam,
        _colorStrParam,
        ParamSpec.named('scale', type: ParamType.number, defaultValue: 1.0),
        _opacityOneParam,
        _labelParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D vector field layer [vx(x, y), vy(x, y)] for plot(...).',
    examples: ['plot(vectorField([-y, x], [x, y]), x: -3..3, y: -3..3)'],
    run: (args, _) => _buildVectorFieldLayer(args, is3d: false),
  ),
  Command(
    name: 'scalarField',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 64),
        _colormapViridisParam,
        _opacityOneParam,
        _labelParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D scalar field/heatmap layer from z = f(x, y), a multivariate distribution, or 2D empirical samples.',
    examples: [
      'plot(scalarField(sin(x)*cos(y), [x, y]), x: -pi..pi, y: -pi..pi)',
    ],
    run: (args, _) => _buildScalarFieldLayer(args),
  ),
  Command(
    name: 'complex',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named(
          'contours',
          type: ParamType.boolean,
          defaultValue: true,
        ),
        _opacityOneParam,
        _labelParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D complex domain-coloring layer f(z) for plot(...).',
    examples: ['plot(complex((z^2 - 1)/(z + 2), z), x: -3..3, y: -3..3)'],
    run: (args, _) => _buildComplexLayer(args, is3d: false),
  ),
  Command(
    name: 'ode',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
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
        _odeMethodParam,
        ParamSpec.named('stepSize', type: ParamType.number),
        ParamSpec.named(
          'showSteps',
          type: ParamType.boolean,
          defaultValue: false,
        ),
        _labelParam,
        _colorStrParam,
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Solves dy/dt = f(t, y) and returns a composable 2D ODE trajectory layer for plot(...).',
    examples: ['plot(ode(-y, y, t, initialValue: 1, range: 0..5))'],
    run: (args, _) => _buildOde2DLayer(args),
  ),
  Command(
    name: 'vertical',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('value', type: ParamType.any)],
      named: _refNamedParams,
    ),
    doc: 'Creates a vertical reference line x = v or shaded band x in a..b for plot(...).',
    examples: [
      "plot([sin(x), vertical(pi/2, label: 'π/2')], x: 0..pi)",
      "plot([NormalDistribution(0, 1), vertical(-1..1, label: '±1σ')], x: -4..4)",
    ],
    run: (args, _) => _buildRefLayer(args, isVertical: true),
  ),
  Command(
    name: 'horizontal',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('value', type: ParamType.any)],
      named: _horizontalRefNamedParams,
    ),
    doc: 'Creates a horizontal reference line y = v or shaded band y in a..b for plot(...).',
    examples: ["plot([exp(-x), horizontal(0.5, label: 'half')], x: 0..4)"],
    run: (args, _) => _buildRefLayer(args, isVertical: false),
  ),
  Command(
    name: 'rectangle',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.range),
        ParamSpec.positional('y', type: ParamType.range),
      ],
      named: [
        _labelParam,
        _colorStrParam,
        ParamSpec.named('fill', type: ParamType.boolean, defaultValue: true),
        ParamSpec.named(
          'fillOpacity',
          type: ParamType.number,
          defaultValue: 0.2,
        ),
        ParamSpec.named('stroke', type: ParamType.string),
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D rectangle layer spanning x and y ranges for plot(...).',
    examples: ['plot(rectangle(0..2, 1..3))'],
    run: (args, _) {
      final xr = args.numericRange('x');
      final yr = args.numericRange('y');
      return PlotLayerValue(
        RectanglePlotLayer(
          xMin: math.min(xr.start, xr.end),
          xMax: math.max(xr.start, xr.end),
          yMin: math.min(yr.start, yr.end),
          yMax: math.max(yr.start, yr.end),
          fill: args.boolean('fill'),
          fillOpacity: args.number('fillOpacity').clamp(0.0, 1.0),
          stroke: args.stringOrNull('stroke'),
          width: args.number('width').clamp(0.0, 10.0),
          dashed: args.boolean('dashed'),
          yAxis: args.string('axis'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'circle',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d2,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('radius', type: ParamType.number, defaultValue: 1.0),
      ],
      named: [
        ParamSpec.named('center', type: ParamType.any),
        ParamSpec.named('segments', type: ParamType.integer, defaultValue: 96),
        _labelParam,
        _colorStrParam,
        ParamSpec.named('fill', type: ParamType.boolean, defaultValue: false),
        ParamSpec.named(
          'fillOpacity',
          type: ParamType.number,
          defaultValue: 0.2,
        ),
        ParamSpec.named('stroke', type: ParamType.string),
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _axisParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 2D circle layer of given radius and center for plot(...).',
    examples: ['plot(circle(2, center: [1, -1]))'],
    run: (args, _) {
      final radius = args.number('radius');
      if (!radius.isFinite || radius <= 0) {
        throw const ArgumentBindingException(
          'circle() radius must be positive and finite',
        );
      }
      final center = _parseCenter(args.raw('center'), dim: 2, name: 'circle');
      return PlotLayerValue(
        CirclePlotLayer(
          cx: center[0],
          cy: center[1],
          radius: radius,
          segments: args.integer('segments').clamp(12, 512),
          fill: args.boolean('fill'),
          fillOpacity: args.number('fillOpacity').clamp(0.0, 1.0),
          stroke: args.stringOrNull('stroke'),
          width: args.number('width').clamp(0.0, 10.0),
          dashed: args.boolean('dashed'),
          yAxis: args.string('axis'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),

  // ---------------------------------------------------------------------------
  // 3D Layer Commands (12)
  // ---------------------------------------------------------------------------
  Command(
    name: 'surface',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 48),
        _colormapViridisParam,
        _colorStrParam,
        _opacityOneParam,
        _wireframeParam,
        _labelParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D heightfield surface z = f(x, y) or multivariate distribution density layer for plot3D(...).',
    examples: [
      'plot3D(surface(sin(x)*cos(y), [x, y]), x: -pi..pi, y: -pi..pi)',
    ],
    run: (args, _) {
      final raw = args.raw('target')! as NablaValue;
      final xr = args.numericRangeOrNull('x');
      final yr = args.numericRangeOrNull('y');
      final grid = args.integer('grid').clamp(12, 128);
      final colormap = args.string('colormap');
      final color = args.stringOrNull('color');
      final opacity = args.number('opacity').clamp(0.0, 1.0);
      final wireframe = args.boolean('wireframe');
      final label = args.stringOrNull('label');
      final visible = args.boolean('visible');

      if (raw is DistributionValue) {
        if (raw.family != DistributionFamily.multivariate) {
          throw ArgumentBindingException(
            'surface() requires a multivariate distribution (got ${raw.displayName}); use curve() in plot()',
          );
        }
        buildMultivariateDistributionField(raw, xRange: xr, yRange: yr);
        return PlotLayerValue(
          SurfacePlotLayer(
            distribution: raw,
            minX: xr?.start,
            maxX: xr?.end,
            minY: yr?.start,
            maxY: yr?.end,
            grid: grid,
            colormap: colormap,
            wireframe: wireframe,
            label: label ?? raw.displayName,
            color: color,
            opacity: opacity,
            visible: visible,
          ),
        );
      }
      if (raw is ExprValue) {
        final explicitVars = args.has('variables')
            ? args.symbolList('variables')
            : null;
        final (xVar, yVar) = _resolve2DVariables(
          raw.expr,
          explicitVars,
          commandName: 'surface',
        );
        _validateExprs([raw.expr], {xVar, yVar});
        return PlotLayerValue(
          SurfacePlotLayer(
            expr: raw.expr,
            xVariable: xVar,
            yVariable: yVar,
            minX: xr?.start,
            maxX: xr?.end,
            minY: yr?.start,
            maxY: yr?.end,
            grid: grid,
            colormap: colormap,
            wireframe: wireframe,
            label: label ?? raw.expr.toString(),
            color: color,
            opacity: opacity,
            visible: visible,
          ),
        );
      }
      throw ArgumentBindingException(
        'surface() expects a 2-variable expression or multivariate distribution (got ${raw.kind})',
      );
    },
  ),
  Command(
    name: 'parametric3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expressions', type: ParamType.exprList),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('range', type: ParamType.any),
        ParamSpec.named('grid', type: ParamType.integer),
        _labelParam,
        _colorStrParam,
        ParamSpec.named(
          'colormap',
          type: ParamType.string,
          enumValues: ['viridis', 'plasma', 'inferno', 'coolwarm'],
        ),
        ParamSpec.named('width', type: ParamType.number),
        ParamSpec.named('dashed', type: ParamType.boolean),
        _opacityOneParam,
        ParamSpec.named('wireframe', type: ParamType.boolean),
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D parametric curve (1 parameter) or surface (2 parameters) layer for plot3D(...).',
    examples: [
      'plot3D(parametric3D([cos(t), sin(t), t/4], t, range: 0..4*pi))',
    ],
    run: (args, _) {
      final exprs = args.exprList('expressions');
      if (exprs.length != 3) {
        throw ArgumentBindingException(
          'parametric3D() expects exactly 3 expressions [x, y, z] (got ${exprs.length})',
        );
      }
      final rawVars = args.has('variables')
          ? args.symbolList('variables')
          : null;
      final inferred = <String>{
        for (final e in exprs) ...e.freeVariables,
      }.toList()..sort();
      final List<String> vars;
      if (rawVars != null) {
        if (rawVars.isEmpty || rawVars.length > 2) {
          throw const ArgumentBindingException(
            'parametric3D() accepts 1 parameter (curve) or 2 parameters (surface)',
          );
        }
        _checkUniqueVars(rawVars, commandName: 'parametric3D');
        vars = rawVars;
      } else {
        vars = inferred.isNotEmpty ? inferred.take(2).toList() : const ['t'];
      }
      final isSurface = vars.length == 2;
      if (!isSurface &&
          (args.has('grid') || args.has('colormap') || args.has('wireframe'))) {
        throw const ArgumentBindingException(
          'grid, colormap, and wireframe apply only to 2-parameter parametric3D() surfaces',
        );
      }
      if (isSurface && (args.has('width') || args.has('dashed'))) {
        throw const ArgumentBindingException(
          'width and dashed apply only to 1-parameter parametric3D() curves',
        );
      }
      _validateExprs(exprs, vars.toSet());

      final ranges = _parseRangeOrList(
        args.raw('range'),
        count: vars.length,
        defaults: isSurface
            ? const [(0.0, 2 * math.pi), (0.0, math.pi)]
            : const [(0.0, 2 * math.pi)],
        commandName: 'parametric3D',
      );
      return PlotLayerValue(
        ParametricPlotLayer(
          is3d: true,
          expressions: exprs,
          variables: vars,
          rangeMins: [for (final r in ranges) r.start],
          rangeMaxs: [for (final r in ranges) r.end],
          grid: (args.integerOrNull('grid') ?? 48).clamp(8, 96),
          colormap: args.stringOrNull('colormap') ?? 'viridis',
          width: (args.numberOrNull('width') ?? 2.0).clamp(0.5, 10.0),
          dashed: args.booleanOrNull('dashed') ?? false,
          wireframe: args.booleanOrNull('wireframe') ?? false,
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'polar3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('radius'),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('range', type: ParamType.any),
        ParamSpec.named(
          'coords',
          type: ParamType.string,
          defaultValue: 'spherical',
          enumValues: ['spherical', 'cylindrical'],
        ),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 48),
        _labelParam,
        _colorStrParam,
        _colormapViridisParam,
        _opacityOneParam,
        _wireframeParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D spherical rho(theta, phi) or cylindrical r(theta, z) surface layer for plot3D(...).',
    examples: [
      'plot3D(polar3D(1 + 0.3*sin(4*phi)*cos(3*theta), [theta, phi]))',
      "plot3D(polar3D(1 + 0.25*sin(3*z), [theta, z], coords: 'cylindrical'))",
    ],
    run: (args, _) {
      final rExpr = args.expr('radius');
      final spherical = args.string('coords') == 'spherical';
      final rawVars = args.has('variables')
          ? args.symbolList('variables')
          : null;
      final vars = _resolveExplicitVars(
        rawVars,
        expected: 2,
        defaults: spherical ? const ['theta', 'phi'] : const ['theta', 'z'],
        commandName: 'polar3D',
      );
      _validateExprs([rExpr], vars.toSet());
      final ranges = _parseRangeOrList(
        args.raw('range'),
        count: 2,
        defaults: spherical
            ? const [(0.0, 2 * math.pi), (0.0, math.pi)]
            : const [(0.0, 2 * math.pi), (-2.0, 2.0)],
        commandName: 'polar3D',
      );
      return PlotLayerValue(
        PolarPlotLayer(
          is3d: true,
          radius: rExpr,
          variables: vars,
          rangeMins: [ranges[0].start, ranges[1].start],
          rangeMaxs: [ranges[0].end, ranges[1].end],
          spherical: spherical,
          grid: args.integer('grid').clamp(12, 96),
          colormap: args.string('colormap'),
          wireframe: args.boolean('wireframe'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'scatter3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
        ParamSpec.optional('z', type: ParamType.any),
      ],
      named: _scatter3DNamedParams,
    ),
    doc: 'Creates a 3D scatter/marker layer supporting (x, y, z) vectors, [[x, y, z], ...], tagged 4-tuples, N×3 matrices, and per-point color/size/opacity as values, lists, or functions.',
    examples: [
      'plot3D(scatter3D([[0, 0, 0], [1, 1, 1], [1, -1, 0.5]], size: 6))',
    ],
    run: (args, ctx) => _buildScatterLayer(args, ctx, is3d: true),
  ),
  Command(
    name: 'line3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
        ParamSpec.optional('z', type: ParamType.any),
      ],
      named: [
        _labelParam,
        _colorStrParam,
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D polyline layer connecting ordered (x, y, z) points for plot3D(...).',
    examples: ['plot3D(line3D([[0, 0, 0], [1, 0, 1], [1, 1, 2]]))'],
    run: (args, _) => _buildLineLayer(args, is3d: true),
  ),
  Command(
    name: 'histogram3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [
        ParamSpec.named('bins', type: ParamType.integer, defaultValue: 12),
        ParamSpec.named(
          'density',
          type: ParamType.boolean,
          defaultValue: false,
        ),
        _labelParam,
        _colorStrParam,
        _colormapViridisParam,
        ParamSpec.named('opacity', type: ParamType.number, defaultValue: 0.85),
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D extruded 2D-binned histogram layer for plot3D(...).',
    examples: [
      'plot3D(histogram3D([0, 0, 1, 2, 2], [0, 1, 1, 2, 2], bins: 4))',
    ],
    run: (args, _) {
      final pts = _extractPoints2D(
        args.raw('x')! as NablaValue,
        args.raw('y') as NablaValue?,
        commandName: 'histogram3D',
        allow1DRoots: false,
      );
      if (pts.xs.isEmpty) {
        throw const ArgumentBindingException(
          'histogram3D() requires non-empty 2D sample data',
        );
      }
      final density = args.boolean('density');
      return PlotLayerValue(
        HistogramPlotLayer(
          is3d: true,
          xs: pts.xs,
          ys: pts.ys,
          bins: args.integer('bins').clamp(2, 48),
          density: density,
          colormap: args.string('colormap'),
          label:
              args.stringOrNull('label') ??
              (density ? 'Density 3D' : 'Histogram 3D'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'vectorField3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('components', type: ParamType.exprList),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('z', type: ParamType.range),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 6),
        _colormapPlasmaParam,
        _colorStrParam,
        ParamSpec.named('scale', type: ParamType.number, defaultValue: 1.0),
        _opacityOneParam,
        _labelParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D vector field layer [vx, vy, vz] for plot3D(...).',
    examples: [
      'plot3D(vectorField3D([-y, x, z], [x, y, z]), x: -2..2, y: -2..2, z: -2..2)',
    ],
    run: (args, _) => _buildVectorFieldLayer(args, is3d: true),
  ),
  Command(
    name: 'complex3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('x', type: ParamType.range),
        ParamSpec.named('y', type: ParamType.range),
        ParamSpec.named('grid', type: ParamType.integer, defaultValue: 64),
        ParamSpec.named(
          'maxHeight',
          type: ParamType.number,
          defaultValue: 25.0,
        ),
        _opacityOneParam,
        _wireframeParam,
        _labelParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D analytic landscape |f(z)| colored by OKLCH phase arg(f(z)) for plot3D(...).',
    examples: ['plot3D(complex3D(1/(z^2 + 1), z), x: -2..2, y: -2..2)'],
    run: (args, _) => _buildComplexLayer(args, is3d: true),
  ),
  Command(
    name: 'ode3D',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expressions', type: ParamType.exprList),
        ParamSpec.optional('dependent', type: ParamType.symbolList),
        ParamSpec.optional('independent', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('initialValue', type: ParamType.any),
        ParamSpec.named(
          'range',
          type: ParamType.range,
          defaultValue: NumericRange(0.0, 10.0),
        ),
        _odeMethodParam,
        ParamSpec.named('stepSize', type: ParamType.number),
        _labelParam,
        _colorStrParam,
        _widthParam,
        _dashedParam,
        _opacityOneParam,
        _visibleParam,
      ],
    ),
    doc: 'Solves a 3D ODE system d[x, y, z]/dt = [fx, fy, fz] and returns a 3D trajectory layer for plot3D(...).',
    examples: [
      'plot3D(ode3D([10*(y - x), x*(28 - z) - y, x*y - 8/3*z], [x, y, z], t, initialValue: [1, 1, 1], range: 0..20))',
    ],
    run: (args, _) => _buildOde3DLayer(args),
  ),
  Command(
    name: 'plane',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equationOrNormal', type: ParamType.any),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named('point', type: ParamType.any),
        _labelParam,
        _colorStrParam,
        ParamSpec.named('opacity', type: ParamType.number, defaultValue: 0.35),
        _wireframeParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D plane clipped to scene bounds from a linear equation (e.g. x + y + z = 1) or normal vector [a, b, c] and point.',
    examples: [
      'plot3D([surface(x^2 + y^2, [x, y]), plane(z = 2, opacity: 0.35)], x: -2..2, y: -2..2)',
    ],
    run: (args, _) => _buildPlaneLayer(args),
  ),
  Command(
    name: 'box',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.range),
        ParamSpec.positional('y', type: ParamType.range),
        ParamSpec.positional('z', type: ParamType.range),
      ],
      named: [
        _labelParam,
        _colorStrParam,
        ParamSpec.named('opacity', type: ParamType.number, defaultValue: 0.85),
        _wireframeParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D axis-aligned cuboid/box spanning x, y, and z ranges for plot3D(...).',
    examples: ['plot3D(box(-1..1, -1..1, 0..2, wireframe: true))'],
    run: (args, _) {
      final xr = args.numericRange('x');
      final yr = args.numericRange('y');
      final zr = args.numericRange('z');
      return PlotLayerValue(
        BoxPlotLayer(
          xMin: math.min(xr.start, xr.end),
          xMax: math.max(xr.start, xr.end),
          yMin: math.min(yr.start, yr.end),
          yMax: math.max(yr.start, yr.end),
          zMin: math.min(zr.start, zr.end),
          zMax: math.max(zr.start, zr.end),
          wireframe: args.boolean('wireframe'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
  Command(
    name: 'sphere',
    category: CommandCategory.plot,
    plotLayerDim: PlotLayerDim.d3,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('radius', type: ParamType.number, defaultValue: 1.0),
      ],
      named: [
        ParamSpec.named('center', type: ParamType.any),
        ParamSpec.named('segments', type: ParamType.integer, defaultValue: 32),
        _labelParam,
        _colorStrParam,
        ParamSpec.named('opacity', type: ParamType.number, defaultValue: 0.85),
        _wireframeParam,
        _visibleParam,
      ],
    ),
    doc: 'Creates a 3D UV-sphere layer of given radius and center for plot3D(...).',
    examples: ['plot3D(sphere(1.5, center: [0, 0, 1]))'],
    run: (args, _) {
      final radius = args.number('radius');
      if (!radius.isFinite || radius <= 0) {
        throw const ArgumentBindingException(
          'sphere() radius must be positive and finite',
        );
      }
      final center = _parseCenter(args.raw('center'), dim: 3, name: 'sphere');
      return PlotLayerValue(
        SpherePlotLayer(
          cx: center[0],
          cy: center[1],
          cz: center[2],
          radius: radius,
          segments: args.integer('segments').clamp(12, 96),
          wireframe: args.boolean('wireframe'),
          label: args.stringOrNull('label'),
          color: args.stringOrNull('color'),
          opacity: args.number('opacity').clamp(0.0, 1.0),
          visible: args.boolean('visible'),
        ),
      );
    },
  ),
];

// -----------------------------------------------------------------------------
// Top-level scene builders
// -----------------------------------------------------------------------------

PlotValue _buildScene2DCommand(BoundArgs args) {
  final rawTarget = args.raw('target')! as NablaValue;
  final explicitX = args.numericRangeOrNull('x');
  final explicitY = args.numericRangeOrNull('y');
  final List<NablaValue> items;
  if (rawTarget is ListValue) {
    items = rawTarget.elements;
  } else if (rawTarget is VectorValue) {
    items = [
      for (var i = 0; i < rawTarget.vector.length; i++)
        ExprValue(rawTarget.vector.getUnchecked(i)),
    ];
  } else {
    items = [rawTarget];
  }

  // Single multivariate distribution shorthand renders as a 2D density heatmap.
  if (items.length == 1 &&
      items.first is DistributionValue &&
      (items.first as DistributionValue).family ==
          DistributionFamily.multivariate) {
    final dist = items.first as DistributionValue;
    final field = buildMultivariateDistributionField(
      dist,
      xRange: explicitX,
      yRange: explicitY,
    );
    return PlotValue(
      is3d: false,
      layers: [
        ScalarFieldPlotLayer(
          distribution: dist,
          minX: field.minX,
          maxX: field.maxX,
          minY: field.minY,
          maxY: field.maxY,
          label: args.stringOrNull('title') ?? dist.displayName,
        ),
      ],
      variable: field.xLabel,
      yVariable: field.yLabel,
      minX: field.minX,
      maxX: field.maxX,
      minY: field.minY,
      maxY: field.maxY,
      title: args.stringOrNull('title') ?? dist.toCanonicalText(),
      xLabel: args.stringOrNull('xLabel') ?? field.xLabel,
      yLabel: args.stringOrNull('yLabel') ?? field.yLabel,
      y2Label: args.stringOrNull('y2Label'),
      showGrid: args.boolean('grid'),
      logX: args.string('xScale') == 'log',
      logY: args.string('yScale') == 'log',
      equalAspect: args.booleanOrNull('equalAspect'),
      height: _parsePlotHeight(args),
    );
  }

  final layers = <PlotLayer>[];
  String? inferredVar;
  for (final item in items) {
    if (item is StringValue && item.value.isEmpty) continue;
    if (item is PlotLayerValue) {
      if (item.is3d) {
        throw ArgumentBindingException(
          '${item.layer.commandName}() is a 3D layer; use plot3D(...) instead of plot(...)',
        );
      }
      if (inferredVar == null && item.layer is CurvePlotLayer) {
        final cl = item.layer as CurvePlotLayer;
        if (cl.variable != null) {
          inferredVar = cl.variable;
        } else if (cl.expr != null && cl.expr!.freeVariables.isNotEmpty) {
          inferredVar = inferVariable(cl.expr!);
        }
      }
      layers.add(item.layer);
    } else if (item is ExprValue) {
      final exprVar = item.expr.freeVariables.isNotEmpty
          ? inferVariable(item.expr)
          : null;
      inferredVar ??= exprVar;
      layers.add(
        CurvePlotLayer(
          expr: item.expr,
          variable: exprVar,
          label: item.expr.toString(),
        ),
      );
    } else if (item is DistributionValue) {
      if (item.family == DistributionFamily.multivariate) {
        layers.add(
          ScalarFieldPlotLayer(distribution: item, label: item.displayName),
        );
      } else {
        layers.add(
          CurvePlotLayer(
            distribution: item,
            label: item.toCanonicalText(),
            mode: 'auto',
          ),
        );
      }
    } else {
      throw ArgumentBindingException(
        'Unsupported plot() element of type ${item.kind}',
      );
    }
  }

  if (layers.isEmpty) {
    throw const ArgumentBindingException(
      'plot() requires at least one expression, distribution, or 2D layer',
    );
  }

  final v = inferredVar ?? 'x';
  // Determine default X/Y bounds: distribution bounds take precedence over
  // empirical samples so heavy-tailed outliers do not blow up the domain.
  double? autoMinX;
  double? autoMaxX;
  double? autoMinY;
  double? autoMaxY;
  void growX(double lo, double hi) {
    if (!lo.isFinite || !hi.isFinite) return;
    autoMinX = autoMinX == null ? lo : math.min(autoMinX!, lo);
    autoMaxX = autoMaxX == null ? hi : math.max(autoMaxX!, hi);
  }

  void growY(double lo, double hi) {
    if (!lo.isFinite || !hi.isFinite) return;
    autoMinY = autoMinY == null ? lo : math.min(autoMinY!, lo);
    autoMaxY = autoMaxY == null ? hi : math.max(autoMaxY!, hi);
  }

  final hasDist = layers.any(
    (l) =>
        (l is CurvePlotLayer && l.distribution != null) ||
        (l is ScalarFieldPlotLayer && l.distribution != null),
  );
  var hasOnlyFieldLike = true;
  for (final l in layers) {
    if (l is ReferencePlotLayer) continue;
    if (l is! VectorFieldPlotLayer &&
        l is! ScalarFieldPlotLayer &&
        l is! ComplexPlotLayer) {
      hasOnlyFieldLike = false;
    }
    switch (l) {
      case CurvePlotLayer():
        final layerX = (l.minX != null && l.maxX != null)
            ? (start: l.minX!, end: l.maxX!)
            : null;
        if (l.distribution != null) {
          final s = sampleDistributionCurve(
            l.distribution!,
            curve: l.distributionCurve,
            explicitRange: explicitX ?? layerX,
            samples: 32,
          );
          growX(s.minX, s.maxX);
        } else if (layerX != null) {
          growX(layerX.start, layerX.end);
        }
      case ScalarFieldPlotLayer():
        final layerX = (l.minX != null && l.maxX != null)
            ? (start: l.minX!, end: l.maxX!)
            : null;
        final layerY = (l.minY != null && l.maxY != null)
            ? (start: l.minY!, end: l.maxY!)
            : null;
        if (l.distribution != null) {
          final f = buildMultivariateDistributionField(
            l.distribution!,
            xRange: explicitX ?? layerX,
            yRange: explicitY ?? layerY,
          );
          growX(f.minX, f.maxX);
          growY(f.minY, f.maxY);
        } else {
          if (layerX != null) {
            growX(layerX.start, layerX.end);
          } else if (!hasDist && l.xs != null) {
            final xb = _finiteBounds(l.xs!);
            if (xb.hasFinite) growX(xb.min, xb.max);
          }
          if (layerY != null) {
            growY(layerY.start, layerY.end);
          } else if (!hasDist && l.ys != null) {
            final yb = _finiteBounds(l.ys!);
            if (yb.hasFinite) growY(yb.min, yb.max);
          }
        }
      case VectorFieldPlotLayer():
        if (l.minX != null && l.maxX != null) growX(l.minX!, l.maxX!);
        if (l.minY != null && l.maxY != null) growY(l.minY!, l.maxY!);
      case ComplexPlotLayer():
        if (l.minX != null && l.maxX != null) growX(l.minX!, l.maxX!);
        if (l.minY != null && l.maxY != null) growY(l.minY!, l.maxY!);
      case ParametricPlotLayer():
        if (!hasDist) {
          final fx = l.expressions[0].toFunction1D(l.variables.first);
          final fy = l.expressions[1].toFunction1D(l.variables.first);
          final t0 = l.rangeMins.first;
          final t1 = l.rangeMaxs.first;
          for (var i = 0; i <= 64; i++) {
            final t = t0 + (t1 - t0) * (i / 64);
            final x = fx(t);
            final y = fy(t);
            if (x.isFinite && y.isFinite) {
              growX(x, x);
              growY(y, y);
            }
          }
        }
      case PolarPlotLayer():
        if (!hasDist) {
          final rf = l.radius.toFunction1D(l.variables.first);
          final t0 = l.rangeMins.first;
          final t1 = l.rangeMaxs.first;
          for (var i = 0; i <= 64; i++) {
            final t = t0 + (t1 - t0) * (i / 64);
            final r = rf(t);
            if (r.isFinite) {
              growX(r * math.cos(t), r * math.cos(t));
              growY(r * math.sin(t), r * math.sin(t));
            }
          }
        }
      case OdePlotLayer():
        if (!hasDist) {
          final xb = _finiteBounds(l.xs);
          final yb = _finiteBounds(l.ys);
          if (xb.hasFinite) growX(xb.min, xb.max);
          if (yb.hasFinite) growY(yb.min, yb.max);
        }
      case ScatterPlotLayer():
        if (!hasDist) {
          final xb = _finiteBounds(l.xs);
          final yb = _finiteBounds(l.ys);
          if (xb.hasFinite) growX(xb.min, xb.max);
          if (yb.hasFinite) growY(yb.min, yb.max);
        }
      case LinePlotLayer():
        if (!hasDist) {
          final xb = _finiteBounds(l.xs);
          final yb = _finiteBounds(l.ys);
          if (xb.hasFinite) growX(xb.min, xb.max);
          if (yb.hasFinite) growY(yb.min, yb.max);
        }
      case HistogramPlotLayer():
        if (!hasDist) {
          final xb = _finiteBounds(l.xs);
          if (xb.hasFinite) growX(xb.min, xb.max);
        }
      case RectanglePlotLayer():
        if (!hasDist) {
          growX(l.xMin, l.xMax);
          growY(l.yMin, l.yMax);
        }
      case CirclePlotLayer():
        if (!hasDist) {
          growX(l.cx - l.radius, l.cx + l.radius);
          growY(l.cy - l.radius, l.cy + l.radius);
        }
      default:
        break;
    }
  }

  final defaultSpan = hasOnlyFieldLike ? 3.0 : 10.0;
  var minX = explicitX?.start ?? autoMinX ?? -defaultSpan;
  var maxX = explicitX?.end ?? autoMaxX ?? defaultSpan;
  if (maxX <= minX) {
    minX -= 0.5;
    maxX += 0.5;
  }

  var minY = explicitY?.start;
  var maxY = explicitY?.end;
  if (minY == null || maxY == null) {
    if (hasOnlyFieldLike) {
      minY ??= autoMinY ?? -3.0;
      maxY ??= autoMaxY ?? 3.0;
    }
  }
  if (minY != null && maxY != null && maxY <= minY) {
    minY -= 0.5;
    maxY += 0.5;
  }

  // Validate symbolic curve layers, preserving graceful drop of uncompilable
  // secondary curves (e.g. unevaluated Integral in expressions.md).
  final validatedLayers = <PlotLayer>[];
  Object? firstCurveError;
  var sawCurveExpr = false;
  var validCurveCount = 0;
  for (final l in layers) {
    if (l is CurvePlotLayer && l.expr != null) {
      sawCurveExpr = true;
      final lv = l.variable ?? v;
      try {
        _validateExprs([l.expr!], {lv}, complexOk: true);
        validCurveCount++;
        validatedLayers.add(l);
      } on Object catch (e) {
        firstCurveError ??= e;
      }
    } else {
      validatedLayers.add(l);
    }
  }
  if (sawCurveExpr && validCurveCount == 0 && firstCurveError != null) {
    throw firstCurveError;
  }

  var title = args.stringOrNull('title');
  if (title == null &&
      validatedLayers.length == 1 &&
      validatedLayers.first is CurvePlotLayer) {
    final dist = (validatedLayers.first as CurvePlotLayer).distribution;
    if (dist != null) title = dist.toCanonicalText();
  }

  final needsFixedXDomain = validatedLayers.any(
    (l) =>
        l is CurvePlotLayer ||
        l is ScalarFieldPlotLayer ||
        l is VectorFieldPlotLayer ||
        l is ComplexPlotLayer ||
        l is HistogramPlotLayer,
  );

  return PlotValue(
    is3d: false,
    layers: validatedLayers,
    variable: v,
    minX: minX,
    maxX: maxX,
    minY: minY,
    maxY: maxY,
    autoX: explicitX == null && !needsFixedXDomain,
    title: title,
    xLabel: args.stringOrNull('xLabel'),
    yLabel: args.stringOrNull('yLabel'),
    y2Label: args.stringOrNull('y2Label'),
    showGrid: args.boolean('grid'),
    logX: args.string('xScale') == 'log',
    logY: args.string('yScale') == 'log',
    equalAspect: args.booleanOrNull('equalAspect'),
    height: _parsePlotHeight(args),
  );
}

PlotValue _buildScene3DCommand(BoundArgs args) {
  final rawTarget = args.raw('target')! as NablaValue;
  final explicitX = args.numericRangeOrNull('x');
  final explicitY = args.numericRangeOrNull('y');
  final explicitZ = args.numericRangeOrNull('z');

  final List<NablaValue> items;
  if (rawTarget is ListValue) {
    items = rawTarget.elements;
  } else if (rawTarget is VectorValue) {
    items = [
      for (var i = 0; i < rawTarget.vector.length; i++)
        ExprValue(rawTarget.vector.getUnchecked(i)),
    ];
  } else {
    items = [rawTarget];
  }
  final layers = <PlotLayer>[];
  String? xVar;
  String? yVar;

  for (final item in items) {
    if (item is StringValue && item.value.isEmpty) continue;
    if (item is PlotLayerValue) {
      if (!item.is3d) {
        throw ArgumentBindingException(
          '${item.layer.commandName}() is a 2D layer; use plot(...) instead of plot3D(...)',
        );
      }
      if (item.layer case SurfacePlotLayer(
        :final xVariable,
        :final yVariable,
      )) {
        xVar ??= xVariable;
        yVar ??= yVariable;
      }
      layers.add(item.layer);
    } else if (item is ExprValue) {
      final (xv, yv) = _resolve2DVariables(
        item.expr,
        null,
        commandName: 'plot3D',
      );
      xVar ??= xv;
      yVar ??= yv;
      _validateExprs([item.expr], {xv, yv});
      layers.add(
        SurfacePlotLayer(
          expr: item.expr,
          xVariable: xv,
          yVariable: yv,
          label: item.expr.toString(),
        ),
      );
    } else if (item is DistributionValue) {
      if (item.family != DistributionFamily.multivariate) {
        throw ArgumentBindingException(
          'plot3D() requires a multivariate distribution (got ${item.displayName}); use plot() instead',
        );
      }
      layers.add(
        SurfacePlotLayer(distribution: item, label: item.toCanonicalText()),
      );
    } else {
      throw ArgumentBindingException(
        'Unsupported plot3D() element of type ${item.kind}',
      );
    }
  }

  if (layers.isEmpty) {
    throw const ArgumentBindingException(
      'plot3D() requires at least one expression, multivariate distribution, or 3D layer',
    );
  }

  double? layerMinX;
  double? layerMaxX;
  double? layerMinY;
  double? layerMaxY;
  double? layerMinZ;
  double? layerMaxZ;

  void growX(double lo, double hi) {
    if (!lo.isFinite || !hi.isFinite) return;
    layerMinX = layerMinX == null ? lo : math.min(layerMinX!, lo);
    layerMaxX = layerMaxX == null ? hi : math.max(layerMaxX!, hi);
  }

  void growY(double lo, double hi) {
    if (!lo.isFinite || !hi.isFinite) return;
    layerMinY = layerMinY == null ? lo : math.min(layerMinY!, lo);
    layerMaxY = layerMaxY == null ? hi : math.max(layerMaxY!, hi);
  }

  void growZ(double lo, double hi) {
    if (!lo.isFinite || !hi.isFinite) return;
    layerMinZ = layerMinZ == null ? lo : math.min(layerMinZ!, lo);
    layerMaxZ = layerMaxZ == null ? hi : math.max(layerMaxZ!, hi);
  }

  for (final l in layers) {
    if (l is SurfacePlotLayer) {
      final layerX = (l.minX != null && l.maxX != null)
          ? (start: l.minX!, end: l.maxX!)
          : null;
      final layerY = (l.minY != null && l.maxY != null)
          ? (start: l.minY!, end: l.maxY!)
          : null;
      if (l.distribution != null) {
        final f = buildMultivariateDistributionField(
          l.distribution!,
          xRange: explicitX ?? layerX,
          yRange: explicitY ?? layerY,
        );
        growX(f.minX, f.maxX);
        growY(f.minY, f.maxY);
      } else {
        if (layerX != null) growX(layerX.start, layerX.end);
        if (layerY != null) growY(layerY.start, layerY.end);
      }
    } else if (l is VectorFieldPlotLayer) {
      if (l.minX != null && l.maxX != null) growX(l.minX!, l.maxX!);
      if (l.minY != null && l.maxY != null) growY(l.minY!, l.maxY!);
      if (l.minZ != null && l.maxZ != null) growZ(l.minZ!, l.maxZ!);
    } else if (l is ComplexPlotLayer) {
      if (l.minX != null && l.maxX != null) growX(l.minX!, l.maxX!);
      if (l.minY != null && l.maxY != null) growY(l.minY!, l.maxY!);
    }
  }

  final minX = explicitX?.start ?? layerMinX ?? -3.0;
  final maxX = explicitX?.end ?? layerMaxX ?? 3.0;
  final minY = explicitY?.start ?? layerMinY ?? -3.0;
  final maxY = explicitY?.end ?? layerMaxY ?? 3.0;
  final minZ = explicitZ?.start ?? layerMinZ;
  final maxZ = explicitZ?.end ?? layerMaxZ;

  var title = args.stringOrNull('title');
  if (title == null && layers.length == 1 && layers.first is SurfacePlotLayer) {
    final dist = (layers.first as SurfacePlotLayer).distribution;
    if (dist != null) title = dist.toCanonicalText();
  }

  return PlotValue(
    is3d: true,
    layers: layers,
    variable: xVar ?? 'x',
    yVariable: yVar ?? 'y',
    zVariable: 'z',
    minX: minX,
    maxX: maxX > minX ? maxX : minX + 1.0,
    minY: minY,
    maxY: maxY > minY ? maxY : minY + 1.0,
    minZ: minZ,
    maxZ: maxZ,
    autoX: explicitX == null,
    autoY: explicitY == null,
    autoZ: explicitZ == null,
    title: title,
    xLabel: args.stringOrNull('xLabel'),
    yLabel: args.stringOrNull('yLabel'),
    zLabel: args.stringOrNull('zLabel'),
    equalAspect: args.booleanOrNull('equalAspect'),
    height: _parsePlotHeight(args),
  );
}

// -----------------------------------------------------------------------------
// Shared layer builders
// -----------------------------------------------------------------------------

PlotLayerValue _buildScatterLayer(
  BoundArgs args,
  EvaluatorContext ctx, {
  required bool is3d,
}) {
  final rawX = args.raw('x')! as NablaValue;
  final rawY = args.raw('y') as NablaValue?;
  final rawZ = is3d ? args.raw('z') as NablaValue? : null;

  final List<double> xs;
  final List<double> ys;
  final List<double>? zs;
  List<String?>? autoLabels;

  if (is3d) {
    final pts = _extractPoints3D(rawX, rawY, rawZ, commandName: 'scatter3D');
    xs = pts.xs;
    ys = pts.ys;
    zs = pts.zs;
    autoLabels = pts.labels;
  } else {
    final pts = _extractPoints2D(
      rawX,
      rawY,
      commandName: 'scatter',
      allow1DRoots: true,
    );
    xs = pts.xs;
    ys = pts.ys;
    zs = null;
    autoLabels = pts.labels;
  }

  final n = xs.length;
  final cmdName = is3d ? 'scatter3D' : 'scatter';
  final colormapName = args.stringOrNull('colormap') ?? 'viridis';

  // Color: string, list of strings, numeric vector/list, UserFunction, or Expr.
  String? singleColor;
  List<String>? perPointColors;
  List<double>? colorValues;
  String? usedColormap;
  final rawColor = args.raw('color') as NablaValue?;
  if (rawColor is StringValue) {
    singleColor = rawColor.value;
  } else if (rawColor is ListValue &&
      rawColor.elements.isNotEmpty &&
      rawColor.elements.every((e) => e is StringValue)) {
    if (rawColor.elements.length != n) {
      throw ArgumentBindingException(
        '$cmdName() color length (${rawColor.elements.length}) must match point count ($n)',
      );
    }
    perPointColors = [
      for (final e in rawColor.elements) (e as StringValue).value,
    ];
  } else if (rawColor is ExprValue &&
      rawColor.expr is Variable &&
      _isCallbackFunction((rawColor.expr as Variable).name, ctx)) {
    final fnName = (rawColor.expr as Variable).name;
    final resolved = _evalColorCallbackPerPoint(
      fnName,
      xs: xs,
      ys: ys,
      zs: zs,
      ctx: ctx,
      commandName: cmdName,
    );
    if (resolved.colors != null) {
      perPointColors = resolved.colors;
    } else {
      colorValues = resolved.values;
      usedColormap = colormapName;
    }
  } else if (rawColor != null) {
    colorValues = _resolvePerPointNumeric(
      rawColor,
      xs: xs,
      ys: ys,
      zs: zs,
      ctx: ctx,
      paramName: 'color',
      commandName: cmdName,
    );
    usedColormap = colormapName;
  }

  // Size: scalar, numeric vector/list, UserFunction, or Expr.
  var baseSize = 4.0;
  List<double>? perPointSizes;
  final rawSize = args.raw('size') as NablaValue?;
  if (rawSize != null) {
    final resolved = _resolvePerPointNumericOrScalar(
      rawSize,
      xs: xs,
      ys: ys,
      zs: zs,
      ctx: ctx,
      paramName: 'size',
      commandName: is3d ? 'scatter3D' : 'scatter',
    );
    if (resolved.scalar != null) {
      baseSize = resolved.scalar!.clamp(0.5, 48.0);
    } else {
      perPointSizes = [
        for (final v in resolved.list!)
          if (v.isFinite) v.clamp(0.5, 48.0) else 4.0,
      ];
    }
  }

  // Opacity: scalar, numeric vector/list, UserFunction, or Expr.
  var baseOpacity = 0.9;
  List<double>? perPointOpacities;
  final rawOpacity = args.raw('opacity') as NablaValue?;
  if (rawOpacity != null) {
    final resolved = _resolvePerPointNumericOrScalar(
      rawOpacity,
      xs: xs,
      ys: ys,
      zs: zs,
      ctx: ctx,
      paramName: 'opacity',
      commandName: is3d ? 'scatter3D' : 'scatter',
    );
    if (resolved.scalar != null) {
      baseOpacity = resolved.scalar!.clamp(0.0, 1.0);
    } else {
      perPointOpacities = [
        for (final v in resolved.list!)
          if (v.isFinite) v.clamp(0.0, 1.0) else 0.9,
      ];
    }
  }

  // Explicit per-point labels override extracted tag labels.
  var labels = autoLabels;
  final rawLabels = args.raw('labels') as NablaValue?;
  if (rawLabels is ListValue) {
    labels = [
      for (var i = 0; i < n; i++)
        if (i < rawLabels.elements.length)
          if (rawLabels.elements[i] case StringValue(:final value))
            value
          else
            rawLabels.elements[i].toCanonicalText()
        else
          null,
    ];
  } else if (rawLabels is StringValue && n == 1) {
    labels = [rawLabels.value];
  }

  return PlotLayerValue(
    ScatterPlotLayer(
      is3d: is3d,
      xs: xs,
      ys: ys,
      zs: zs,
      color: singleColor,
      colors: perPointColors,
      colormap: usedColormap,
      colorValues: colorValues,
      size: baseSize,
      sizes: perPointSizes,
      opacity: baseOpacity,
      opacities: perPointOpacities,
      shape: args.string('shape'),
      stroke: args.stringOrNull('stroke'),
      labels: labels,
      yAxis: is3d ? 'left' : args.string('axis'),
      label: args.stringOrNull('label'),
      visible: args.boolean('visible'),
    ),
  );
}

PlotLayerValue _buildLineLayer(BoundArgs args, {required bool is3d}) {
  final rawX = args.raw('x')! as NablaValue;
  final rawY = args.raw('y') as NablaValue?;
  final rawZ = is3d ? args.raw('z') as NablaValue? : null;
  final name = is3d ? 'line3D' : 'line';

  final List<double> xs;
  final List<double> ys;
  final List<double>? zs;
  if (is3d) {
    final pts = _extractPoints3D(rawX, rawY, rawZ, commandName: name);
    xs = pts.xs;
    ys = pts.ys;
    zs = pts.zs;
  } else {
    final pts = _extractPoints2D(
      rawX,
      rawY,
      commandName: name,
      allow1DRoots: false,
    );
    xs = pts.xs;
    ys = pts.ys;
    zs = null;
  }
  return PlotLayerValue(
    LinePlotLayer(
      is3d: is3d,
      xs: xs,
      ys: ys,
      zs: zs,
      width: args.number('width').clamp(0.5, 10.0),
      dashed: args.boolean('dashed'),
      yAxis: is3d ? 'left' : args.string('axis'),
      label: args.stringOrNull('label'),
      color: args.stringOrNull('color'),
      opacity: args.number('opacity').clamp(0.0, 1.0),
      visible: args.boolean('visible'),
    ),
  );
}

PlotLayerValue _buildVectorFieldLayer(BoundArgs args, {required bool is3d}) {
  final cmdName = is3d ? 'vectorField3D' : 'vectorField';
  final exprs = args.exprList('components');
  final expected = is3d ? 3 : 2;
  if (exprs.length != expected) {
    throw ArgumentBindingException(
      '$cmdName() expects exactly $expected components (got ${exprs.length})',
    );
  }
  final rawVars = args.has('variables') ? args.symbolList('variables') : null;
  final vars = _resolveExplicitVars(
    rawVars,
    expected: expected,
    defaults: is3d ? const ['x', 'y', 'z'] : const ['x', 'y'],
    commandName: cmdName,
  );
  _validateExprs(exprs, vars.toSet());

  final xr = args.numericRangeOrNull('x');
  final yr = args.numericRangeOrNull('y');
  final zr = is3d ? args.numericRangeOrNull('z') : null;
  final grid = args.integer('grid').clamp(is3d ? 3 : 4, is3d ? 10 : 32);

  return PlotLayerValue(
    VectorFieldPlotLayer(
      is3d: is3d,
      expressions: exprs,
      variables: vars,
      minX: xr?.start,
      maxX: xr?.end,
      minY: yr?.start,
      maxY: yr?.end,
      minZ: zr?.start,
      maxZ: zr?.end,
      grid: grid,
      colormap: args.string('colormap'),
      color: args.stringOrNull('color'),
      scale: args.number('scale').clamp(0.1, 5.0),
      opacity: args.number('opacity').clamp(0.0, 1.0),
      label: args.stringOrNull('label'),
      visible: args.boolean('visible'),
    ),
  );
}

PlotLayerValue _buildScalarFieldLayer(BoundArgs args) {
  final raw = args.raw('target')! as NablaValue;
  final xr = args.numericRangeOrNull('x');
  final yr = args.numericRangeOrNull('y');
  final grid = args.integer('grid').clamp(16, 200);
  final colormap = args.string('colormap');
  final opacity = args.number('opacity').clamp(0.0, 1.0);
  final label = args.stringOrNull('label');
  final visible = args.boolean('visible');

  if (raw is DistributionValue) {
    if (raw.family != DistributionFamily.multivariate) {
      throw ArgumentBindingException(
        'scalarField() requires a multivariate distribution (got ${raw.displayName}); use curve() instead',
      );
    }
    buildMultivariateDistributionField(raw, xRange: xr, yRange: yr);
    return PlotLayerValue(
      ScalarFieldPlotLayer(
        distribution: raw,
        minX: xr?.start,
        maxX: xr?.end,
        minY: yr?.start,
        maxY: yr?.end,
        grid: grid,
        colormap: colormap,
        opacity: opacity,
        label: label ?? raw.displayName,
        visible: visible,
      ),
    );
  }
  if (raw is ListValue || raw is MatrixValue) {
    final pts = _extractPoints2D(
      raw,
      null,
      commandName: 'scalarField',
      allow1DRoots: false,
    );
    final xb = _finiteBounds(pts.xs);
    final yb = _finiteBounds(pts.ys);
    final allInt =
        pts.xs.every(
          (v) => !v.isFinite || (v - v.roundToDouble()).abs() < 1e-9,
        ) &&
        pts.ys.every(
          (v) => !v.isFinite || (v - v.roundToDouble()).abs() < 1e-9,
        );
    return PlotLayerValue(
      ScalarFieldPlotLayer(
        xs: pts.xs,
        ys: pts.ys,
        minX: xr?.start ?? (allInt ? xb.min - 0.5 : xb.min),
        maxX: xr?.end ?? (allInt ? xb.max + 0.5 : xb.max),
        minY: yr?.start ?? (allInt ? yb.min - 0.5 : yb.min),
        maxY: yr?.end ?? (allInt ? yb.max + 0.5 : yb.max),
        grid: grid,
        colormap: colormap,
        opacity: opacity,
        label: label ?? 'Empirical Density',
        visible: visible,
      ),
    );
  }
  if (raw is ExprValue) {
    final rawVars = args.has('variables') ? args.symbolList('variables') : null;
    final (xVar, yVar) = _resolve2DVariables(
      raw.expr,
      rawVars,
      commandName: 'scalarField',
    );
    _validateExprs([raw.expr], {xVar, yVar});
    return PlotLayerValue(
      ScalarFieldPlotLayer(
        expr: raw.expr,
        xVariable: xVar,
        yVariable: yVar,
        minX: xr?.start,
        maxX: xr?.end,
        minY: yr?.start,
        maxY: yr?.end,
        grid: grid,
        colormap: colormap,
        opacity: opacity,
        label: label ?? raw.expr.toString(),
        visible: visible,
      ),
    );
  }
  throw ArgumentBindingException(
    'scalarField() expects a 2-variable expression, multivariate distribution, or 2D sample list (got ${raw.kind})',
  );
}

PlotLayerValue _buildComplexLayer(BoundArgs args, {required bool is3d}) {
  final expr = args.expr('expression');
  final zVar = args.symbolOrNull('variable') ?? inferVariable(expr);
  final xr = args.numericRangeOrNull('x');
  final yr = args.numericRangeOrNull('y');
  _validateExprs([expr], {zVar}, complexOnly: true);

  return PlotLayerValue(
    ComplexPlotLayer(
      is3d: is3d,
      expr: expr,
      variable: zVar,
      minX: xr?.start,
      maxX: xr?.end,
      minY: yr?.start,
      maxY: yr?.end,
      grid: is3d ? args.integer('grid').clamp(16, 128) : 64,
      contours: is3d ? false : args.boolean('contours'),
      maxHeight: is3d ? args.number('maxHeight').clamp(0.5, 500.0) : 25.0,
      wireframe: is3d && args.boolean('wireframe'),
      label: args.stringOrNull('label'),
      opacity: args.number('opacity').clamp(0.0, 1.0),
      visible: args.boolean('visible'),
    ),
  );
}

PlotLayerValue _buildOde2DLayer(BoundArgs args) {
  var rhs = args.expr('expression');
  if (rhs case Relational(op: RelationalOp.equal, :final right)) {
    rhs = right;
  }
  final yVar = args.symbolOrNull('dependent') ?? 'y';
  final tVar = args.symbolOrNull('independent') ?? 't';
  if (yVar == tVar) {
    throw ArgumentBindingException(
      "ode() dependent and independent variables must be distinct (got '$yVar')",
    );
  }
  final y0 = args.number('initialValue');
  final tRange = args.numericRange('range');
  final method = args.string('method');
  final stepSize = args.numberOrNull('stepSize') ?? 0.01;
  if (!stepSize.isFinite || stepSize <= 0) {
    throw const ArgumentBindingException(
      'ode() stepSize must be positive and finite',
    );
  }
  _validateExprs([rhs], {tVar, yVar});

  final f = rhs.toVectorFunction([tVar, yVar]);
  final odeMethod = _parseOdeMethod(method);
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

  return PlotLayerValue(
    OdePlotLayer(
      is3d: false,
      xs: curveXs,
      ys: curveYs,
      stepXs: stepXs,
      stepYs: stepYs,
      showSteps: args.boolean('showSteps'),
      method: method,
      width: args.number('width').clamp(0.5, 10.0),
      dashed: args.boolean('dashed'),
      yAxis: args.string('axis'),
      label: args.stringOrNull('label'),
      color: args.stringOrNull('color'),
      opacity: args.number('opacity').clamp(0.0, 1.0),
      visible: args.boolean('visible'),
    ),
  );
}

PlotLayerValue _buildOde3DLayer(BoundArgs args) {
  final exprs = args.exprList('expressions');
  if (exprs.length != 3) {
    throw ArgumentBindingException(
      'ode3D() expects exactly 3 expressions [fx, fy, fz] (got ${exprs.length})',
    );
  }
  final rawDep = args.has('dependent') ? args.symbolList('dependent') : null;
  final depVars = _resolveExplicitVars(
    rawDep,
    expected: 3,
    defaults: const ['x', 'y', 'z'],
    commandName: 'ode3D',
  );
  final tVar = args.symbolOrNull('independent') ?? 't';
  if (depVars.contains(tVar)) {
    throw ArgumentBindingException(
      "ode3D() independent variable '$tVar' must be distinct from dependent variables",
    );
  }
  final allVars = [tVar, depVars[0], depVars[1], depVars[2]];
  _validateExprs(exprs, allVars.toSet());

  final y0List = args.raw('initialValue') == null
      ? const [1.0, 1.0, 1.0]
      : valueToDoubleList(args.raw('initialValue')! as NablaValue);
  if (y0List.length != 3) {
    throw const ArgumentBindingException(
      'ode3D() initialValue must be a 3-element vector [x0, y0, z0]',
    );
  }
  final tRange = args.numericRange('range');
  final method = args.string('method');
  final stepSize = args.numberOrNull('stepSize') ?? 0.01;
  if (!stepSize.isFinite || stepSize <= 0) {
    throw const ArgumentBindingException(
      'ode3D() stepSize must be positive and finite',
    );
  }

  final f0 = exprs[0].toVectorFunction(allVars);
  final f1 = exprs[1].toVectorFunction(allVars);
  final f2 = exprs[2].toVectorFunction(allVars);
  final odeMethod = _parseOdeMethod(method);
  const sampleCount = 800;
  final span = tRange.end - tRange.start;
  final sol = solveOde(
    f: (double t, Vector<double> y) {
      final v = Vector.fromList([t, y[0], y[1], y[2]]);
      return Vector.fromList([f0(v), f1(v), f2(v)]);
    },
    t0: tRange.start,
    tEnd: tRange.end,
    y0: Vector.fromList(y0List),
    method: odeMethod,
    stepSize: stepSize,
    maxStep: math.max(1e-6, span.abs()),
    denseOutput: true,
  );

  final ts = <double>[];
  final xs = <double>[];
  final ys = <double>[];
  final zs = <double>[];
  if (sol.t.length >= 2 && sol.t.first != sol.t.last) {
    final tStart = sol.t.first;
    final tSpan = sol.t.last - tStart;
    for (var i = 0; i < sampleCount; i++) {
      final t = tStart + tSpan * (i / (sampleCount - 1));
      final pt = sol.at(t);
      ts.add(t);
      xs.add(pt[0]);
      ys.add(pt[1]);
      zs.add(pt[2]);
    }
  } else {
    for (var i = 0; i < sol.t.length; i++) {
      ts.add(sol.t[i]);
      xs.add(sol.y[i][0]);
      ys.add(sol.y[i][1]);
      zs.add(sol.y[i][2]);
    }
  }

  return PlotLayerValue(
    OdePlotLayer(
      is3d: true,
      xs: xs,
      ys: ys,
      zs: zs,
      ts: ts,
      method: method,
      width: args.number('width').clamp(0.5, 10.0),
      dashed: args.boolean('dashed'),
      label: args.stringOrNull('label'),
      color: args.stringOrNull('color'),
      opacity: args.number('opacity').clamp(0.0, 1.0),
      visible: args.boolean('visible'),
    ),
  );
}

PlotLayerValue _buildRefLayer(BoundArgs args, {required bool isVertical}) {
  final raw = args.raw('value')! as NablaValue;
  final label = args.stringOrNull('label');
  final color = args.stringOrNull('color');
  final dashed = args.boolean('dashed');
  final width = args.number('width').clamp(0.0, 10.0);
  final yAxis = isVertical ? 'left' : args.string('axis');
  final visible = args.boolean('visible');
  final rawOpacity = args.raw('opacity');

  if (raw is RangeValue) {
    final bounds = raw.toNumericBounds();
    if (bounds != null) {
      final op = rawOpacity is num
          ? rawOpacity.toDouble().clamp(0.0, 1.0)
          : 0.15;
      return PlotLayerValue(
        ReferencePlotLayer(
          isVertical: isVertical,
          min: math.min(bounds.start, bounds.end),
          max: math.max(bounds.start, bounds.end),
          dashed: dashed,
          width: width,
          yAxis: yAxis,
          label: label,
          color: color,
          opacity: op,
          visible: visible,
        ),
      );
    }
  }
  final val = raw is ExprValue ? exprToDouble(raw.expr) : null;
  final op = rawOpacity is num ? rawOpacity.toDouble().clamp(0.0, 1.0) : 1.0;
  return PlotLayerValue(
    ReferencePlotLayer(
      isVertical: isVertical,
      value: val,
      dashed: dashed,
      width: width,
      yAxis: yAxis,
      label: label,
      color: color,
      opacity: op,
      visible: visible,
    ),
  );
}

PlotLayerValue _buildPlaneLayer(BoundArgs args) {
  final raw = args.raw('equationOrNormal')! as NablaValue;
  final rawVars = args.has('variables') ? args.symbolList('variables') : null;
  final vars = _resolveExplicitVars(
    rawVars,
    expected: 3,
    defaults: const ['x', 'y', 'z'],
    commandName: 'plane',
  );
  final xVar = vars[0];
  final yVar = vars[1];
  final zVar = vars[2];

  var a = 0.0;
  var b = 0.0;
  var c = 0.0;
  var d = 0.0;

  if (raw is ExprValue && raw.expr is Relational) {
    final rel = raw.expr as Relational;
    if (rel.op != RelationalOp.equal) {
      throw const ArgumentBindingException(
        'plane() equation must be an equality (e.g. x + y + z = 1)',
      );
    }
    final f = (rel.left - rel.right).simplify();
    final extraVars = f.freeVariables.difference({xVar, yVar, zVar});
    if (extraVars.isNotEmpty) {
      throw ArgumentBindingException(
        'plane() equation contains unexpected variable(s): ${extraVars.join(', ')}',
      );
    }
    final da = f.derivative(xVar).simplify();
    final db = f.derivative(yVar).simplify();
    final dc = f.derivative(zVar).simplify();
    final aVal = exprToDouble(da);
    final bVal = exprToDouble(db);
    final cVal = exprToDouble(dc);
    if (aVal == null || bVal == null || cVal == null) {
      throw const ArgumentBindingException(
        'plane() equation must be linear in (x, y, z)',
      );
    }
    final residual = f
        .substitute(xVar, IntegerNumber.zero)
        .substitute(yVar, IntegerNumber.zero)
        .substitute(zVar, IntegerNumber.zero)
        .simplify();
    final rVal = exprToDouble(residual);
    if (rVal == null) {
      throw const ArgumentBindingException(
        'plane() equation must have a finite constant offset',
      );
    }
    a = aVal;
    b = bVal;
    c = cVal;
    d = -rVal;
  } else if (raw is VectorValue || raw is ListValue) {
    final normal = valueToDoubleList(raw);
    if (normal.length != 3) {
      throw const ArgumentBindingException(
        'plane() normal vector must have exactly 3 numeric entries [a, b, c]',
      );
    }
    a = normal[0];
    b = normal[1];
    c = normal[2];
    final pt = _parseCenter(args.raw('point'), dim: 3, name: 'plane');
    d = a * pt[0] + b * pt[1] + c * pt[2];
  } else {
    throw ArgumentBindingException(
      'plane() expects a linear equation or a 3D normal vector (got ${raw.kind})',
    );
  }

  final nLen = math.sqrt(a * a + b * b + c * c);
  if (!nLen.isFinite || nLen < 1e-12) {
    throw const ArgumentBindingException(
      'plane() normal vector must be non-zero',
    );
  }

  return PlotLayerValue(
    PlanePlotLayer(
      a: a,
      b: b,
      c: c,
      d: d,
      wireframe: args.boolean('wireframe'),
      label: args.stringOrNull('label'),
      color: args.stringOrNull('color'),
      opacity: args.number('opacity').clamp(0.0, 1.0),
      visible: args.boolean('visible'),
    ),
  );
}

// -----------------------------------------------------------------------------
// Extraction & per-point styling helpers
// -----------------------------------------------------------------------------

List<double> _parseCenter(
  Object? raw, {
  required int dim,
  required String name,
}) {
  if (raw == null) return List<double>.filled(dim, 0.0);
  if (raw is NablaValue) {
    final list = valueToDoubleList(raw);
    if (list.length == dim && list.every((v) => v.isFinite)) return list;
  }
  throw ArgumentBindingException(
    '$name() center/point must be a $dim-element numeric vector',
  );
}

List<({double start, double end})> _parseRangeOrList(
  Object? raw, {
  required int count,
  required List<(double, double)> defaults,
  required String commandName,
}) {
  if (raw == null) {
    return [for (final (s, e) in defaults) (start: s, end: e)];
  }
  if (raw is RangeValue) {
    final b = raw.toNumericBounds();
    if (b == null) {
      throw ArgumentBindingException(
        '$commandName() range endpoints must be finite numbers',
      );
    }
    return List.filled(count, b);
  }
  if (raw is ListValue) {
    final out = <({double start, double end})>[];
    for (final el in raw.elements) {
      if (el is RangeValue) {
        final b = el.toNumericBounds();
        if (b != null) {
          out.add(b);
          continue;
        }
      }
      throw ArgumentBindingException(
        '$commandName() range list must contain numeric a..b ranges',
      );
    }
    if (out.length != count) {
      throw ArgumentBindingException(
        '$commandName() expected $count range(s) (got ${out.length})',
      );
    }
    return out;
  }
  throw ArgumentBindingException(
    '$commandName() range must be a..b or a list of ranges',
  );
}

({List<double> xs, List<double> ys, List<String?>? labels}) _extractPoints2D(
  NablaValue rawPts,
  NablaValue? rawYs, {
  required String commandName,
  required bool allow1DRoots,
}) {
  final xs = <double>[];
  final ys = <double>[];
  final labels = <String?>[];
  var hasLabels = false;

  void addPoint(double? x, double? y, [String? lbl]) {
    if (x != null && y != null && x.isFinite && y.isFinite) {
      xs.add(x);
      ys.add(y);
      labels.add(lbl);
      if (lbl != null) hasLabels = true;
    }
  }

  if (rawYs != null) {
    final xList = valueToDoubleList(rawPts);
    final yList = valueToDoubleList(rawYs);
    if (xList.length != yList.length || xList.isEmpty) {
      throw ArgumentBindingException(
        '$commandName() requires non-empty x and y vectors of equal length',
      );
    }
    for (var i = 0; i < xList.length; i++) {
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
        final hasTag = el.elements[0] is StringValue && el.elements.length >= 3;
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
      } else if (el is MatrixValue &&
          el.matrix.rowCount >= 2 &&
          el.matrix.columnCount >= 2) {
        // Wishart diagonal entries (W_11, W_22)
        final d0 = exprToDouble(el.matrix.getUnchecked(0, 0));
        final d1 = exprToDouble(el.matrix.getUnchecked(1, 1));
        if (d0 == null || d1 == null) {
          throw ArgumentBindingException(
            '$commandName() requires numeric matrix entries',
          );
        }
        addPoint(d0, d1);
      } else if (allow1DRoots && el is ExprValue) {
        addPoint(exprToDouble(el.expr), 0.0);
      } else if (allow1DRoots && el is ListValue && el.elements.isEmpty) {
        continue;
      } else {
        throw ArgumentBindingException(
          '$commandName() could not parse point element of type ${el.kind}',
        );
      }
    }
  } else if (rawPts is VectorValue) {
    if (rawPts.vector.length == 2) {
      addPoint(
        exprToDouble(rawPts.vector.getUnchecked(0)),
        exprToDouble(rawPts.vector.getUnchecked(1)),
      );
    } else if (allow1DRoots) {
      for (var i = 0; i < rawPts.vector.length; i++) {
        addPoint(exprToDouble(rawPts.vector.getUnchecked(i)), 0.0);
      }
    } else {
      throw ArgumentBindingException(
        '$commandName() expects (x, y) vectors, a list of 2D points, or an N×2 matrix',
      );
    }
  } else {
    throw ArgumentBindingException(
      '$commandName() expects (x, y) vectors, a list of 2D points, or an N×2 matrix',
    );
  }

  return (xs: xs, ys: ys, labels: hasLabels ? labels : null);
}

({List<double> xs, List<double> ys, List<double> zs, List<String?>? labels})
_extractPoints3D(
  NablaValue rawPts,
  NablaValue? rawYs,
  NablaValue? rawZs, {
  required String commandName,
}) {
  final xs = <double>[];
  final ys = <double>[];
  final zs = <double>[];
  final labels = <String?>[];
  var hasLabels = false;

  void addPoint(double? x, double? y, double? z, [String? lbl]) {
    if (x != null &&
        y != null &&
        z != null &&
        x.isFinite &&
        y.isFinite &&
        z.isFinite) {
      xs.add(x);
      ys.add(y);
      zs.add(z);
      labels.add(lbl);
      if (lbl != null) hasLabels = true;
    }
  }

  if (rawYs != null && rawZs != null) {
    final xList = valueToDoubleList(rawPts);
    final yList = valueToDoubleList(rawYs);
    final zList = valueToDoubleList(rawZs);
    if (xList.length != yList.length ||
        xList.length != zList.length ||
        xList.isEmpty) {
      throw ArgumentBindingException(
        '$commandName() requires non-empty x, y, and z vectors of equal length',
      );
    }
    for (var i = 0; i < xList.length; i++) {
      addPoint(xList[i], yList[i], zList[i]);
    }
  } else if (rawPts is MatrixValue && rawPts.matrix.columnCount >= 3) {
    for (var r = 0; r < rawPts.matrix.rowCount; r++) {
      addPoint(
        exprToDouble(rawPts.matrix.getUnchecked(r, 0)),
        exprToDouble(rawPts.matrix.getUnchecked(r, 1)),
        exprToDouble(rawPts.matrix.getUnchecked(r, 2)),
      );
    }
  } else if (rawPts is ListValue) {
    for (final el in rawPts.elements) {
      if (el is ListValue && el.elements.length >= 3) {
        final hasTag = el.elements[0] is StringValue && el.elements.length >= 4;
        final xVal = hasTag ? el.elements[1] : el.elements[0];
        final yVal = hasTag ? el.elements[2] : el.elements[1];
        final zVal = hasTag ? el.elements[3] : el.elements[2];
        addPoint(
          xVal is ExprValue ? exprToDouble(xVal.expr) : null,
          yVal is ExprValue ? exprToDouble(yVal.expr) : null,
          zVal is ExprValue ? exprToDouble(zVal.expr) : null,
          hasTag ? (el.elements[0] as StringValue).value : null,
        );
      } else if (el is VectorValue && el.vector.length >= 3) {
        addPoint(
          exprToDouble(el.vector.getUnchecked(0)),
          exprToDouble(el.vector.getUnchecked(1)),
          exprToDouble(el.vector.getUnchecked(2)),
        );
      } else {
        throw ArgumentBindingException(
          '$commandName() expects 3D points [x, y, z] or tagged 4-tuples',
        );
      }
    }
  } else if (rawPts is VectorValue && rawPts.vector.length == 3) {
    addPoint(
      exprToDouble(rawPts.vector.getUnchecked(0)),
      exprToDouble(rawPts.vector.getUnchecked(1)),
      exprToDouble(rawPts.vector.getUnchecked(2)),
    );
  } else {
    throw ArgumentBindingException(
      '$commandName() expects (x, y, z) vectors, a list of 3D points, or an N×3 matrix',
    );
  }

  return (xs: xs, ys: ys, zs: zs, labels: hasLabels ? labels : null);
}

({double? scalar, List<double>? list}) _resolvePerPointNumericOrScalar(
  NablaValue raw, {
  required List<double> xs,
  required List<double> ys,
  required List<double>? zs,
  required EvaluatorContext ctx,
  required String paramName,
  required String commandName,
}) {
  if (raw is ExprValue) {
    if (raw.expr is Variable) {
      final name = (raw.expr as Variable).name;
      if (_isCallbackFunction(name, ctx)) {
        return (
          scalar: null,
          list: _evalFunctionPerPoint(
            name,
            xs,
            ys,
            zs,
            ctx,
            paramName: paramName,
            commandName: commandName,
          ),
        );
      }
    }
    final constant = exprToDouble(raw.expr);
    if (constant != null) return (scalar: constant, list: null);
  }
  return (
    scalar: null,
    list: _resolvePerPointNumeric(
      raw,
      xs: xs,
      ys: ys,
      zs: zs,
      ctx: ctx,
      paramName: paramName,
      commandName: commandName,
    ),
  );
}

List<double> _resolvePerPointNumeric(
  NablaValue raw, {
  required List<double> xs,
  required List<double> ys,
  required List<double>? zs,
  required EvaluatorContext ctx,
  required String paramName,
  required String commandName,
}) {
  final n = xs.length;
  if (raw is VectorValue || raw is ListValue) {
    final values = valueToDoubleList(raw);
    if (values.isEmpty) {
      throw ArgumentBindingException(
        '$commandName() $paramName list must be non-empty',
      );
    }
    if (values.length != n) {
      throw ArgumentBindingException(
        '$commandName() $paramName length (${values.length}) must match point count ($n)',
      );
    }
    return values;
  }
  if (raw is ExprValue) {
    if (raw.expr is Variable) {
      final name = (raw.expr as Variable).name;
      if (_isCallbackFunction(name, ctx)) {
        return _evalFunctionPerPoint(
          name,
          xs,
          ys,
          zs,
          ctx,
          paramName: paramName,
          commandName: commandName,
        );
      }
    }
    final vars = zs != null ? const ['x', 'y', 'z'] : const ['x', 'y'];
    final free = raw.expr.freeVariables;
    final unknown = free.difference(vars.toSet());
    if (unknown.isNotEmpty) {
      throw ArgumentBindingException(
        '$commandName() $paramName expression has unbound variable(s): ${unknown.join(', ')} (expected ${vars.join(', ')} or a function name)',
      );
    }
    final fn = raw.expr.toVectorFunction(vars);
    return [
      for (var i = 0; i < n; i++)
        fn(
          Vector.fromList(zs != null ? [xs[i], ys[i], zs[i]] : [xs[i], ys[i]]),
        ),
    ];
  }
  throw ArgumentBindingException(
    '$commandName() $paramName must be a numeric value, list/vector, user function, or expression in (x, y${zs != null ? ', z' : ''})',
  );
}

bool _isCallbackFunction(String name, EvaluatorContext ctx) =>
    ctx.environment.functions.containsKey(name) ||
    ExprSyntax.standardUnaryFunctions.containsKey(name) ||
    ExprSyntax.standardBinaryFunctions.containsKey(name);

({List<String>? colors, List<double>? values}) _evalColorCallbackPerPoint(
  String fnName, {
  required List<double> xs,
  required List<double> ys,
  required List<double>? zs,
  required EvaluatorContext ctx,
  required String commandName,
}) {
  final n = xs.length;
  final rawResults = [
    for (var i = 0; i < n; i++)
      ctx.evalCallbackFunction(
        fnName,
        zs != null ? [xs[i], ys[i], zs[i]] : [xs[i], ys[i]],
      ),
  ];
  var sawString = false;
  var sawExpr = false;
  for (final val in rawResults) {
    if (val == null) continue;
    if (val is StringValue) {
      sawString = true;
    } else if (val is ExprValue) {
      sawExpr = true;
    } else {
      throw ArgumentBindingException(
        "$commandName() color callback '$fnName' must return numeric values or CSS color strings (got ${val.kind})",
      );
    }
  }
  if (sawString && sawExpr) {
    throw ArgumentBindingException(
      "$commandName() color callback '$fnName' must consistently return either numeric values or CSS color strings",
    );
  }
  if (sawString) {
    return (
      colors: [
        for (final val in rawResults)
          if (val case StringValue(:final value)) value else '#60a5fa',
      ],
      values: null,
    );
  }
  return (
    colors: null,
    values: [
      for (final val in rawResults)
        if (val case ExprValue(:final expr))
          exprToDouble(expr) ?? double.nan
        else
          double.nan,
    ],
  );
}

List<double> _evalFunctionPerPoint(
  String fnName,
  List<double> xs,
  List<double> ys,
  List<double>? zs,
  EvaluatorContext ctx, {
  required String paramName,
  required String commandName,
}) {
  final n = xs.length;
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    final val = ctx.evalCallbackFunction(
      fnName,
      zs != null ? [xs[i], ys[i], zs[i]] : [xs[i], ys[i]],
    );
    if (val == null) {
      out.add(double.nan);
    } else if (val is ExprValue) {
      out.add(exprToDouble(val.expr) ?? double.nan);
    } else {
      throw ArgumentBindingException(
        "$commandName() $paramName callback '$fnName' must return a numeric value (got ${val.kind})",
      );
    }
  }
  return out;
}

String _infer1DVariable(List<Expr> exprs) {
  final free = <String>{for (final e in exprs) ...e.freeVariables};
  if (free.isEmpty) return 't';
  for (final preferred in const ['t', 'theta', 'x', 'z']) {
    if (free.contains(preferred)) return preferred;
  }
  final sorted = free.toList()..sort();
  return sorted.first;
}

void _checkUniqueVars(List<String> vars, {required String commandName}) {
  final seen = <String>{};
  for (final v in vars) {
    if (!seen.add(v)) {
      throw ArgumentBindingException(
        "$commandName() variables must be distinct (duplicate '$v')",
      );
    }
  }
}

List<String> _resolveExplicitVars(
  List<String>? explicit, {
  required int expected,
  required List<String> defaults,
  required String commandName,
}) {
  if (explicit == null) return defaults;
  if (explicit.length != expected) {
    throw ArgumentBindingException(
      '$commandName() expects exactly $expected variables (got ${explicit.length})',
    );
  }
  _checkUniqueVars(explicit, commandName: commandName);
  return explicit;
}

(String, String) _resolve2DVariables(
  Expr expr,
  List<String>? explicit, {
  required String commandName,
}) {
  if (explicit != null) {
    final vars = _resolveExplicitVars(
      explicit,
      expected: 2,
      defaults: const ['x', 'y'],
      commandName: commandName,
    );
    return (vars[0], vars[1]);
  }
  final free = expr.freeVariables;
  if (free.isEmpty || free.every((v) => v == 'x' || v == 'y')) {
    return ('x', 'y');
  }
  final sorted = free.toList()..sort();
  final xVar = free.contains('x') ? 'x' : sorted.first;
  final yVar = free.contains('y') && xVar != 'y'
      ? 'y'
      : sorted.firstWhere((v) => v != xVar, orElse: () => 'y');
  return (xVar, yVar);
}

void _validateExprs(
  List<Expr> exprs,
  Set<String> allowedVars, {
  bool complexOk = false,
  bool complexOnly = false,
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
  final varList = allowedVars.toList();
  for (final expr in exprs) {
    if (complexOnly) {
      expr.toComplexFunction1D(varList.first);
    } else if (varList.length <= 1) {
      final v = varList.isEmpty ? 'x' : varList.first;
      if (complexOk) {
        try {
          expr.toFunction1D(v);
        } on Object {
          expr.toComplexFunction1D(v);
        }
      } else {
        expr.toFunction1D(v);
      }
    } else {
      expr.toVectorFunction(varList);
    }
  }
}

OdeMethod _parseOdeMethod(String method) => switch (method) {
  'rk4' => OdeMethod.rk4,
  'bdf2' => OdeMethod.bdf2,
  'radau5' => OdeMethod.radau5,
  _ => OdeMethod.dormandPrince45,
};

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

double? _parsePlotHeight(BoundArgs args) {
  final raw = args.numberOrNull('height');
  if (raw == null) return null;
  if (!raw.isFinite || raw < 160 || raw > 900) {
    throw const ArgumentBindingException(
      'height must be a finite number between 160 and 900 pixels',
    );
  }
  return raw;
}

const _titleParam = ParamSpec.named('title', type: ParamType.string);
const _labelParam = ParamSpec.named('label', type: ParamType.string);
const _colorStrParam = ParamSpec.named('color', type: ParamType.string);
const _heightParam = ParamSpec.named('height', type: ParamType.number);
const _gridBoolParam = ParamSpec.named(
  'grid',
  type: ParamType.boolean,
  defaultValue: true,
);
const _visibleParam = ParamSpec.named(
  'visible',
  type: ParamType.boolean,
  defaultValue: true,
);
const _dashedParam = ParamSpec.named(
  'dashed',
  type: ParamType.boolean,
  defaultValue: false,
);
const _wireframeParam = ParamSpec.named(
  'wireframe',
  type: ParamType.boolean,
  defaultValue: false,
);
const _widthParam = ParamSpec.named(
  'width',
  type: ParamType.number,
  defaultValue: 2.0,
);
const _opacityOneParam = ParamSpec.named(
  'opacity',
  type: ParamType.number,
  defaultValue: 1.0,
);
const _axisParam = ParamSpec.named(
  'axis',
  type: ParamType.string,
  defaultValue: 'left',
  enumValues: ['left', 'right'],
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
const _colormapViridisParam = ParamSpec.named(
  'colormap',
  type: ParamType.string,
  defaultValue: 'viridis',
  enumValues: ['viridis', 'plasma', 'inferno', 'coolwarm'],
);
const _colormapPlasmaParam = ParamSpec.named(
  'colormap',
  type: ParamType.string,
  defaultValue: 'plasma',
  enumValues: ['viridis', 'plasma', 'inferno', 'coolwarm'],
);
const _range2PiParam = ParamSpec.named(
  'range',
  type: ParamType.range,
  defaultValue: NumericRange(0.0, 6.283185307179586, label: '0..2*pi'),
);
const _odeMethodParam = ParamSpec.named(
  'method',
  type: ParamType.string,
  defaultValue: 'dormandPrince45',
  enumValues: ['dormandPrince45', 'rk4', 'bdf2', 'radau5'],
);
const _refNamedParams = [
  _labelParam,
  _colorStrParam,
  ParamSpec.named('dashed', type: ParamType.boolean, defaultValue: true),
  ParamSpec.named('width', type: ParamType.number, defaultValue: 1.5),
  ParamSpec.named('opacity', type: ParamType.number),
  _visibleParam,
];
const _horizontalRefNamedParams = [
  _labelParam,
  _colorStrParam,
  ParamSpec.named('dashed', type: ParamType.boolean, defaultValue: true),
  ParamSpec.named('width', type: ParamType.number, defaultValue: 1.5),
  ParamSpec.named('opacity', type: ParamType.number),
  _axisParam,
  _visibleParam,
];
const _scatter2DNamedParams = [
  _labelParam,
  ParamSpec.named('color', type: ParamType.any, scopedSymbols: ['x', 'y']),
  _colormapViridisParam,
  ParamSpec.named('size', type: ParamType.any, scopedSymbols: ['x', 'y']),
  ParamSpec.named(
    'shape',
    type: ParamType.string,
    defaultValue: 'circle',
    enumValues: ['circle', 'square', 'diamond', 'triangle', 'cross'],
  ),
  ParamSpec.named('opacity', type: ParamType.any, scopedSymbols: ['x', 'y']),
  ParamSpec.named('stroke', type: ParamType.string),
  ParamSpec.named('labels', type: ParamType.any),
  _axisParam,
  _visibleParam,
];
const _scatter3DNamedParams = [
  _labelParam,
  ParamSpec.named('color', type: ParamType.any, scopedSymbols: ['x', 'y', 'z']),
  _colormapViridisParam,
  ParamSpec.named('size', type: ParamType.any, scopedSymbols: ['x', 'y', 'z']),
  ParamSpec.named(
    'shape',
    type: ParamType.string,
    defaultValue: 'circle',
    enumValues: ['circle', 'square', 'diamond', 'triangle', 'cross'],
  ),
  ParamSpec.named(
    'opacity',
    type: ParamType.any,
    scopedSymbols: ['x', 'y', 'z'],
  ),
  ParamSpec.named('stroke', type: ParamType.string),
  ParamSpec.named('labels', type: ParamType.any),
  _visibleParam,
];
