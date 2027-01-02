import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../../shared/graph/model/axis.dart';
import '../../../shared/graph/model/dataset.dart';
import '../../../shared/graph/model/dataset_2d.dart';
import '../../../shared/graph/model/dataset_3d.dart';
import '../../../shared/graph/model/style.dart';
import '../../../shared/graph/sampling/oklch.dart';
import '../../../shared/graph/sampling/sampler_2d.dart';
import '../../../shared/graph/sampling/sampler_3d.dart';
import '../../../shared/html.dart';
import '../engine/commands/distributions.dart';
import 'value.dart';

/// Print-friendly high-contrast curve palette for light-background SVG export.
const List<String> _svgPalette = <String>[
  '#2563eb',
  '#db2777',
  '#059669',
  '#d97706',
  '#7c3aed',
  '#e11d48',
  '#0891b2',
  '#ea580c',
];

/// Reconstructs a [Scene3D] for 3D [PlotValue] kinds, or returns `null` for 2D
/// plots.
Scene3D? buildPlotScene3D(PlotValue plot, {int? maxGrid}) {
  final yMin = plot.minY ?? -3.0;
  final yMax = plot.maxY ?? 3.0;
  switch (plot.plotKind) {
    case PlotKind.surface3d:
      if (plot.distribution != null) {
        final field = buildMultivariateDistributionField(
          plot.distribution!,
          xRange: (start: plot.minX, end: plot.maxX),
          yRange: (start: yMin, end: yMax),
        );
        final grid = math.min(plot.gridSize.clamp(16, 128), maxGrid ?? 128);
        return Scene3D(
          datasets: [
            sampleSurface3D(
              id: 's0',
              label: plot.title ?? plot.distribution!.displayName,
              fn: field.fn,
              xMin: field.minX,
              xMax: field.maxX,
              yMin: field.minY,
              yMax: field.maxY,
              nx: grid,
              ny: grid,
            ),
          ],
          xAxis: AxisConfig(label: field.xLabel),
          yAxis: AxisConfig(label: field.yLabel),
          zAxis: AxisConfig(label: field.zLabel),
        );
      }
      if (plot.expressions.isEmpty) return null;
      final expr = plot.expressions.first;
      final xVar = plot.variable;
      final yVar =
          plot.yVariable ??
          expr.freeVariables.firstWhere((v) => v != xVar, orElse: () => 'y');
      final fn = expr.toVectorFunction([xVar, yVar]);
      final grid = math.min(plot.gridSize.clamp(12, 128), maxGrid ?? 128);
      return Scene3D(
        datasets: [
          sampleSurface3D(
            id: 's0',
            label: expr.toString(),
            fn: (x, y) => fn(Vector.fromList([x, y])),
            xMin: plot.minX,
            xMax: plot.maxX,
            yMin: yMin,
            yMax: yMax,
            nx: grid,
            ny: grid,
          ),
        ],
        xAxis: AxisConfig(label: xVar),
        yAxis: AxisConfig(label: yVar),
        zAxis: const AxisConfig(label: 'z'),
      );
    case PlotKind.complex3d:
      if (plot.expressions.isEmpty) return null;
      final expr = plot.expressions.first;
      final fn = expr.toComplexFunction1D(plot.variable);
      final grid = math.min(plot.gridSize.clamp(12, 128), maxGrid ?? 128);
      return Scene3D(
        datasets: [
          sampleSurface3D(
            id: 'c3d',
            label: '|$expr|',
            fn: (x, y) {
              final w = fn(Complex(x, y));
              final mag = math.sqrt(w.a * w.a + w.b * w.b);
              return mag.isFinite ? math.min(mag, 25.0) : double.nan;
            },
            xMin: plot.minX,
            xMax: plot.maxX,
            yMin: yMin,
            yMax: yMax,
            nx: grid,
            ny: grid,
            colormap: Colormap.plasma,
          ),
        ],
        xAxis: const AxisConfig(label: 'Re(z)'),
        yAxis: const AxisConfig(label: 'Im(z)'),
        zAxis: const AxisConfig(label: '|f(z)|'),
      );
    case PlotKind.vectorField3d:
      if (plot.expressions.length < 3) return null;
      final xVar = plot.variable;
      final yVar = plot.yVariable ?? 'y';
      final zVar = plot.zVariable ?? 'z';
      final vxFn = plot.expressions[0].toVectorFunction([xVar, yVar, zVar]);
      final vyFn = plot.expressions[1].toVectorFunction([xVar, yVar, zVar]);
      final vzFn = plot.expressions[2].toVectorFunction([xVar, yVar, zVar]);
      final grid = math.min(plot.gridSize.clamp(3, 10), maxGrid ?? 10);
      return Scene3D(
        datasets: [
          sampleVectorField3D(
            id: 'vf3d',
            label:
                '(${plot.expressions[0]}, ${plot.expressions[1]}, ${plot.expressions[2]})',
            fn: (x, y, z) => (
              vx: vxFn(Vector.fromList([x, y, z])),
              vy: vyFn(Vector.fromList([x, y, z])),
              vz: vzFn(Vector.fromList([x, y, z])),
            ),
            xMin: plot.minX,
            xMax: plot.maxX,
            yMin: yMin,
            yMax: yMax,
            zMin: plot.minZ ?? plot.minX,
            zMax: plot.maxZ ?? plot.maxX,
            nx: grid,
            ny: grid,
            nz: grid,
          ),
        ],
        xAxis: AxisConfig(label: xVar),
        yAxis: AxisConfig(label: yVar),
        zAxis: AxisConfig(label: zVar),
      );
    default:
      return null;
  }
}

/// Reconstructs a [Scene2D] for 2D [PlotValue] kinds.
///
/// When [lazyFields] is `false`, complex domain and heatmap fields are eagerly
/// rasterized at [fieldCols] x [fieldRows] so static exporters can render them
/// directly.
Scene2D buildPlotScene2D(
  PlotValue plot, {
  bool lazyFields = true,
  int fieldCols = 48,
  int fieldRows = 36,
  List<String> palette = defaultGraphPalette,
}) {
  final yMin = plot.minY ?? -3.0;
  final yMax = plot.maxY ?? 3.0;

  if (plot.plotKind == PlotKind.complex2d && plot.expressions.isNotEmpty) {
    final expr = plot.expressions.first;
    final fn = expr.toComplexFunction1D(plot.variable);
    final ds = sampleComplexDomainGrid(
      id: 'c0',
      label: expr.toString(),
      fn: (x, y) {
        final w = fn(Complex(x, y));
        return (re: w.a.toDouble(), im: w.b.toDouble());
      },
      domain: Bounds2D(
        xMin: plot.minX,
        xMax: plot.maxX,
        yMin: yMin,
        yMax: yMax,
      ),
      cols: fieldCols,
      rows: fieldRows,
      showContours: plot.showContours,
      lazy: lazyFields,
    );
    return Scene2D(
      datasets: [ds],
      xAxis: const AxisConfig(label: 'Re(z)'),
      yAxis: const AxisConfig(label: 'Im(z)'),
      equalAspect: true,
      showGrid: plot.showGrid,
    );
  }

  if (plot.plotKind == PlotKind.parametric2d && plot.expressions.length >= 2) {
    final xFn = plot.expressions[0].toFunction1D(plot.variable);
    final yFn = plot.expressions[1].toFunction1D(plot.variable);
    final ds = sampleParametric2D(
      id: 'p0',
      label: '(${plot.expressions[0]}, ${plot.expressions[1]})',
      fn: (t) => (x: xFn(t), y: yFn(t)),
      tMin: plot.minT ?? plot.minX,
      tMax: plot.maxT ?? plot.maxX,
      color: palette[0],
      samples: 720,
    );
    return Scene2D(datasets: [ds], equalAspect: true, showGrid: plot.showGrid);
  }

  if (plot.plotKind == PlotKind.vectorField2d && plot.expressions.length >= 2) {
    final xVar = plot.variable;
    final yVar = plot.yVariable ?? 'y';
    final uFn = plot.expressions[0].toVectorFunction([xVar, yVar]);
    final vFn = plot.expressions[1].toVectorFunction([xVar, yVar]);
    final grid = plot.gridSize.clamp(4, 32);
    final ds = sampleVectorField2D(
      id: 'vf2d',
      label: '(${plot.expressions[0]}, ${plot.expressions[1]})',
      fn: (x, y) =>
          (u: uFn(Vector.fromList([x, y])), v: vFn(Vector.fromList([x, y]))),
      domain: Bounds2D(
        xMin: plot.minX,
        xMax: plot.maxX,
        yMin: yMin,
        yMax: yMax,
      ),
      cols: grid,
      rows: grid,
    );
    return Scene2D(
      datasets: [ds],
      xAxis: AxisConfig(label: xVar),
      yAxis: AxisConfig(label: yVar),
      equalAspect: true,
      showGrid: plot.showGrid,
    );
  }

  if (plot.plotKind == PlotKind.heatmap2d &&
      (plot.distribution != null ||
          plot.expressions.isNotEmpty ||
          (plot.xs != null && plot.ys != null))) {
    final double Function(double x, double y) fn;
    final Bounds2D domain;
    final String label;
    final String xLabel;
    final String yLabel;
    var isIntegerAxes = false;
    if (plot.distribution != null) {
      final field = buildMultivariateDistributionField(
        plot.distribution!,
        xRange: (start: plot.minX, end: plot.maxX),
        yRange: (start: yMin, end: yMax),
      );
      fn = field.fn;
      domain = Bounds2D(
        xMin: field.minX,
        xMax: field.maxX,
        yMin: field.minY,
        yMax: field.maxY,
      );
      label = plot.title ?? plot.distribution!.displayName;
      xLabel = field.xLabel;
      yLabel = field.yLabel;
      isIntegerAxes =
          plot.distribution!.distribution == DistributionKind.multinomial;
    } else if (plot.xs != null && plot.ys != null) {
      xLabel = plot.variable;
      yLabel = plot.yVariable ?? 'y';
      domain = Bounds2D(
        xMin: plot.minX,
        xMax: plot.maxX,
        yMin: yMin,
        yMax: yMax,
      );
      final sampleField = _buildSampleHeatmapField(
        plot.xs!,
        plot.ys!,
        domain: domain,
        maxBins: plot.gridSize,
      );
      fn = sampleField.fn;
      isIntegerAxes = sampleField.isInteger;
      label = plot.title ?? 'Empirical Density';
    } else {
      xLabel = plot.variable;
      yLabel = plot.yVariable ?? 'y';
      final compiled = plot.expressions.first.toVectorFunction([
        xLabel,
        yLabel,
      ]);
      fn = (x, y) => compiled(Vector.fromList([x, y]));
      domain = Bounds2D(
        xMin: plot.minX,
        xMax: plot.maxX,
        yMin: yMin,
        yMax: yMax,
      );
      label = plot.expressions.first.toString();
    }
    final grid = lazyFields
        ? plot.gridSize.clamp(16, 200)
        : math.min(
            plot.gridSize.clamp(16, 200),
            math.max(fieldCols, fieldRows),
          );
    final ds = sampleScalarField2D(
      id: 'hm2d',
      label: label,
      fn: fn,
      domain: domain,
      cols: lazyFields ? grid : fieldCols,
      rows: lazyFields ? grid : fieldRows,
      lazy: lazyFields,
    );
    return Scene2D(
      datasets: [ds],
      xAxis: AxisConfig(label: xLabel, isInteger: isIntegerAxes),
      yAxis: AxisConfig(label: yLabel, isInteger: isIntegerAxes),
      showGrid: plot.showGrid,
    );
  }

  if ((plot.plotKind == PlotKind.scatter2d ||
          plot.plotKind == PlotKind.stem2d) &&
      plot.xs != null &&
      plot.ys != null) {
    final isStem = plot.plotKind == PlotKind.stem2d;
    final allIntX =
        isStem &&
        plot.xs!.isNotEmpty &&
        plot.xs!.every(
          (x) => x.isFinite && (x - x.roundToDouble()).abs() < 1e-9,
        );
    return Scene2D(
      datasets: [
        Function2DDataset(
          id: isStem ? 'st0' : 'sc0',
          label: plot.title ?? (isStem ? 'PMF' : 'Points'),
          xs: plot.xs!,
          ys: plot.ys!,
          color: palette[0],
          mode: isStem ? CurveRenderMode.stem : CurveRenderMode.scatter,
        ),
      ],
      xAxis: AxisConfig(
        label: plot.variable,
        min: isStem ? plot.minX : null,
        max: isStem ? plot.maxX : null,
        isInteger: allIntX,
        scale: plot.logX ? AxisScale.log10 : AxisScale.linear,
      ),
      yAxis: AxisConfig(
        label: plot.yLabel ?? '',
        min: isStem ? (plot.minY ?? 0.0) : null,
        max: isStem ? plot.maxY : null,
        scale: plot.logY ? AxisScale.log10 : AxisScale.linear,
      ),
      showGrid: plot.showGrid,
    );
  }

  if (plot.plotKind == PlotKind.histogram2d && plot.xs != null) {
    final values = plot.xs!.where((v) => v.isFinite).toList();
    if (values.isEmpty) {
      return Scene2D(datasets: const [], showGrid: plot.showGrid);
    }
    final (:centers, :heights) = _binContinuousHistogram(
      values,
      bins: plot.bins ?? 15,
      density: plot.density,
    );
    return Scene2D(
      datasets: [
        Function2DDataset(
          id: 'hist0',
          label: plot.title ?? (plot.density ? 'Density' : 'Count'),
          xs: centers,
          ys: heights,
          color: palette[0],
          mode: CurveRenderMode.histogram,
          fill: AreaFill(color: palette[0]),
        ),
      ],
      xAxis: AxisConfig(label: plot.variable),
      yAxis: AxisConfig(label: plot.density ? 'Density' : 'Count'),
      showGrid: plot.showGrid,
    );
  }

  if (plot.plotKind == PlotKind.layered2d) {
    return _buildLayeredScene2D(plot, palette: palette);
  }

  if (plot.plotKind == PlotKind.ode2d && plot.xs != null && plot.ys != null) {
    final tVar = plot.variable;
    final yVar = plot.yVariable ?? 'y';
    final stepCount = (plot.odeStepXs != null && plot.odeStepXs!.isNotEmpty)
        ? plot.odeStepXs!.length - 1
        : null;
    final label = plot.odeMethod != null && stepCount != null
        ? '$yVar($tVar) · ${_odeMethodLabel(plot.odeMethod!)} ($stepCount steps)'
        : plot.odeMethod != null
        ? '$yVar($tVar) · ${_odeMethodLabel(plot.odeMethod!)}'
        : '$yVar($tVar)';
    final datasets = <Dataset2D>[
      Function2DDataset(
        id: 'ode0',
        label: label,
        xs: plot.xs!,
        ys: plot.ys!,
        color: palette[0],
      ),
      if (plot.showSteps && plot.odeStepXs != null && plot.odeStepYs != null)
        Function2DDataset(
          id: 'ode0-steps',
          label: 'Solver steps (${plot.odeStepXs!.length - 1})',
          xs: plot.odeStepXs!,
          ys: plot.odeStepYs!,
          color: palette[1],
          mode: CurveRenderMode.scatter,
          width: 2.2,
        ),
    ];
    return Scene2D(
      datasets: datasets,
      xAxis: AxisConfig(label: tVar),
      yAxis: AxisConfig(label: yVar),
      showGrid: plot.showGrid,
    );
  }

  final datasets = <Dataset2D>[];
  var colorIdx = 0;
  for (var i = 0; i < plot.expressions.length; i++) {
    final expr = plot.expressions[i];
    final added = _sampleExpressionDatasets(
      idPrefix: 'f$i',
      expr: expr,
      variable: plot.variable,
      label: expr.toString(),
      xMin: plot.minX,
      xMax: plot.maxX,
      primaryColor: palette[colorIdx % palette.length],
      imagColor: palette[(colorIdx + 1) % palette.length],
    );
    colorIdx += added.length;
    datasets.addAll(added);
  }

  final robustY = (plot.minY == null || plot.maxY == null)
      ? _computeRobustYBounds(datasets, plot.minX, plot.maxX)
      : null;

  return Scene2D(
    datasets: datasets,
    xAxis: AxisConfig(
      label: plot.variable,
      min: plot.minX,
      max: plot.maxX,
      scale: plot.logX ? AxisScale.log10 : AxisScale.linear,
    ),
    yAxis: AxisConfig(
      label: plot.yLabel ?? '',
      min: plot.minY ?? robustY?.min,
      max: plot.maxY ?? robustY?.max,
      scale: plot.logY ? AxisScale.log10 : AxisScale.linear,
    ),
    showGrid: plot.showGrid,
  );
}

Scene2D _buildLayeredScene2D(PlotValue plot, {required List<String> palette}) {
  final datasets = <Dataset2D>[];
  final references = <ReferenceLine>[];
  var hasY2 = false;
  var allDiscrete = true;
  var anyPoints = false;
  var colorIdx = 0;

  for (var i = 0; i < plot.layers.length; i++) {
    final layer = plot.layers[i];
    if (layer.kind == PlotLayerKind.verticalLine ||
        layer.kind == PlotLayerKind.horizontalLine) {
      if (!layer.visible) continue;
      final v = layer.refValue;
      if (v != null && v.isFinite) {
        references.add(
          ReferenceLine(
            value: v,
            isVertical: layer.kind == PlotLayerKind.verticalLine,
            label: layer.label,
            color: layer.color ?? '#94a3b8',
            dashed: layer.dashed,
          ),
        );
      }
      continue;
    }

    final yAxisSide = layer.yAxis == 'right' ? YAxisSide.right : YAxisSide.left;
    if (yAxisSide == YAxisSide.right) hasY2 = true;
    final color = layer.color ?? palette[colorIdx % palette.length];
    final imagColor = palette[(colorIdx + 1) % palette.length];
    colorIdx++;

    if (layer.kind == PlotLayerKind.curve && layer.expr != null) {
      allDiscrete = false;
      final added = _sampleExpressionDatasets(
        idPrefix: 'l$i',
        expr: layer.expr!,
        variable: plot.variable,
        label: layer.label ?? layer.expr!.toString(),
        xMin: plot.minX,
        xMax: plot.maxX,
        primaryColor: color,
        imagColor: imagColor,
        visible: layer.visible,
        dashed: layer.dashed,
        width: layer.width,
        yAxis: yAxisSide,
        fill: layer.fill
            ? AreaFill(
                color: color,
                opacity: layer.fillOpacity,
                baseline: layer.fillBaseline,
              )
            : null,
        mode: _parseCurveMode(layer.mode),
      );
      if (added.length > 1) colorIdx++;
      datasets.addAll(added);
      continue;
    }

    if (layer.kind == PlotLayerKind.markers) {
      final xs = layer.xs ?? const <double>[];
      final ys = layer.ys ?? const <double>[];
      final labels = layer.markerLabels;
      final pts = <PointMarker>[
        for (var j = 0; j < math.min(xs.length, ys.length); j++)
          PointMarker(
            x: xs[j],
            y: ys[j],
            label: labels != null && j < labels.length ? labels[j] : null,
            color: color,
          ),
      ];
      if (pts.isEmpty) continue;
      datasets.add(
        Function2DDataset(
          id: 'm$i',
          label: layer.label ?? 'Points',
          xs: xs,
          ys: ys,
          color: color,
          visible: layer.visible,
          yAxis: yAxisSide,
          mode: CurveRenderMode.scatter,
          markers: pts,
        ),
      );
      continue;
    }

    if (layer.kind == PlotLayerKind.points && layer.xs != null) {
      anyPoints = true;
      if (!layer.isIntegerX) allDiscrete = false;
      if (layer.mode == 'histogram' && layer.ys == null) {
        final values = layer.xs!.where((v) => v.isFinite).toList();
        if (values.isEmpty) continue;
        final hasRefCurve = plot.layers.any(
          (l) =>
              l.kind == PlotLayerKind.curve ||
              (l.kind == PlotLayerKind.points && l.ys != null),
        );
        var lo = values.first;
        var hi = values.first;
        for (final v in values) {
          if (v < lo) lo = v;
          if (v > hi) hi = v;
        }
        final List<double> centers;
        final List<double> heights;
        if (lo == hi) {
          // Single-point / degenerate sample: emit one unit-width bar so
          // density = 1.0 aligns with a degenerate point mass.
          centers = [lo];
          heights = [if (layer.density) 1.0 else values.length.toDouble()];
        } else if (layer.isIntegerX) {
          // Discrete integer-valued sample: bin on integer grid so density
          // equals empirical probability mass count / N aligned with PMF stems.
          var kLo = lo.floor();
          var kHi = hi.ceil();
          if (hasRefCurve && plot.minX < plot.maxX) {
            final boundLo = plot.minX.ceil();
            final boundHi = plot.maxX.floor();
            if (kLo < boundLo) kLo = boundLo;
            if (kHi > boundHi) kHi = boundHi;
            if (kLo > kHi) {
              kLo = boundLo;
              kHi = math.max(boundLo, boundHi);
            }
          }
          final span = kHi - kLo + 1;
          final intStep = span > 200 ? (span / 200).ceil() : 1;
          final binCount = ((span + intStep - 1) ~/ intStep).clamp(1, 200);
          final counts = List<int>.filled(binCount, 0);
          for (final v in values) {
            final k = v.round();
            if (k < kLo || k > kHi) continue;
            final idx = ((k - kLo) ~/ intStep).clamp(0, binCount - 1);
            counts[idx]++;
          }
          final scale = layer.density ? 1.0 / (values.length * intStep) : 1.0;
          centers = [
            for (var b = 0; b < binCount; b++)
              kLo + b * intStep + 0.5 * (intStep - 1),
          ];
          heights = [for (final c in counts) c.toDouble() * scale];
        } else {
          final clampRange = hasRefCurve && plot.minX < plot.maxX
              ? (min: plot.minX, max: plot.maxX)
              : null;
          final binned = _binContinuousHistogram(
            values,
            bins: layer.bins ?? 20,
            density: layer.density,
            clampTo: clampRange,
          );
          centers = binned.centers;
          heights = binned.heights;
        }
        datasets.add(
          Function2DDataset(
            id: 'l$i',
            label: layer.label ?? (layer.density ? 'Density' : 'Histogram'),
            xs: centers,
            ys: heights,
            color: color,
            visible: layer.visible,
            yAxis: yAxisSide,
            mode: CurveRenderMode.histogram,
            fill: AreaFill(color: color, opacity: layer.fillOpacity),
          ),
        );
      } else if (layer.ys != null) {
        final mode = _parseCurveMode(layer.mode);
        datasets.add(
          Function2DDataset(
            id: 'l$i',
            label: layer.label ?? 'Series $i',
            xs: layer.xs!,
            ys: layer.ys!,
            color: color,
            visible: layer.visible,
            yAxis: yAxisSide,
            width: layer.width,
            dashed: layer.dashed,
            mode: mode,
            fill: layer.fill
                ? AreaFill(
                    color: color,
                    opacity: layer.fillOpacity,
                    baseline: layer.fillBaseline,
                  )
                : null,
          ),
        );
      }
    }
  }

  // Drop completely empty secondary layers (e.g. unevaluated Integral or
  // out-of-domain overlay) when at least one valid dataset exists.
  if (datasets.length > 1 && datasets.any((d) => d.bounds != null)) {
    datasets.removeWhere((d) => d.bounds == null);
    hasY2 = datasets.any(
      (d) => d is Function2DDataset && d.yAxis == YAxisSide.right,
    );
  }

  // Attach reference lines to the first Function2DDataset (or create a host).
  if (references.isNotEmpty) {
    final hostIdx = datasets.indexWhere((d) => d is Function2DDataset);
    if (hostIdx >= 0) {
      final host = datasets[hostIdx] as Function2DDataset;
      datasets[hostIdx] = Function2DDataset(
        id: host.id,
        label: host.label,
        xs: host.xs,
        ys: host.ys,
        color: host.color,
        visible: host.visible,
        yAxis: host.yAxis,
        width: host.width,
        dashed: host.dashed,
        mode: host.mode,
        fill: host.fill,
        markers: host.markers,
        references: [...host.references, ...references],
        evaluator: host.evaluator,
      );
    } else {
      datasets.add(
        Function2DDataset(
          id: 'refs',
          label: 'Reference',
          xs: const [],
          ys: const [],
          color: '#94a3b8',
          references: references,
        ),
      );
    }
  }

  final autoY = (plot.minY == null || plot.maxY == null)
      ? (_computeRobustYBounds(datasets, plot.minX, plot.maxX) ??
            _computeCleanYBounds(datasets))
      : null;

  AxisConfig? y2Axis;
  if (hasY2) {
    var y2Min = double.infinity;
    var y2Max = double.negativeInfinity;
    for (final d in datasets) {
      if (d is Function2DDataset && d.yAxis == YAxisSide.right) {
        for (final y in d.ys) {
          if (!y.isFinite) continue;
          if (y < y2Min) y2Min = y;
          if (y > y2Max) y2Max = y;
        }
      }
    }
    final isProbLike = y2Min >= -0.05 && y2Max <= 1.05;
    y2Axis = AxisConfig(
      label: plot.y2Label ?? (isProbLike ? 'Probability' : 'y₂'),
      min: isProbLike ? 0.0 : null,
      max: isProbLike ? 1.0 : null,
    );
  }

  return Scene2D(
    datasets: datasets,
    xAxis: AxisConfig(
      label: plot.variable,
      min: plot.minX,
      max: plot.maxX,
      isInteger: anyPoints && allDiscrete,
      scale: plot.logX ? AxisScale.log10 : AxisScale.linear,
    ),
    yAxis: AxisConfig(
      label: plot.yLabel ?? '',
      min: plot.minY ?? autoY?.min,
      max: plot.maxY ?? autoY?.max,
      scale: plot.logY ? AxisScale.log10 : AxisScale.linear,
    ),
    y2Axis: y2Axis,
    showGrid: plot.showGrid,
  );
}

CurveRenderMode _parseCurveMode(String mode) => switch (mode) {
  'step' => CurveRenderMode.step,
  'stem' => CurveRenderMode.stem,
  'histogram' => CurveRenderMode.histogram,
  'scatter' => CurveRenderMode.scatter,
  _ => CurveRenderMode.continuous,
};

List<Function2DDataset> _sampleExpressionDatasets({
  required String idPrefix,
  required Expr expr,
  required String variable,
  required String label,
  required double xMin,
  required double xMax,
  required String primaryColor,
  required String imagColor,
  bool visible = true,
  bool dashed = false,
  double width = 2.0,
  YAxisSide yAxis = YAxisSide.left,
  AreaFill? fill,
  CurveRenderMode mode = CurveRenderMode.continuous,
}) {
  var needsComplex = expr.anyNode((n) => n is ComplexNumber);
  double Function(double)? realFn;
  if (!needsComplex) {
    try {
      realFn = expr.toFunction1D(variable);
    } on Object {
      needsComplex = true;
    }
  }
  Complex Function(Complex)? complexFn;
  if (!needsComplex && realFn != null) {
    // Probe for NaN regions where complex evaluation yields non-zero Im(f)
    // (e.g. sqrt(x) or ln(x) for x < 0).
    var sawNan = false;
    const probes = 25;
    for (var i = 0; i <= probes; i++) {
      final x = xMin + (xMax - xMin) * (i / probes);
      final y = realFn(x);
      if (y.isNaN) {
        sawNan = true;
        break;
      }
    }
    if (sawNan) {
      try {
        final cFn = expr.toComplexFunction1D(variable);
        for (var i = 0; i <= probes; i++) {
          final x = xMin + (xMax - xMin) * (i / probes);
          final w = cFn(Complex(x, 0));
          if (w.b.isFinite && w.b.abs() > 1e-7) {
            needsComplex = true;
            complexFn = cFn;
            break;
          }
        }
      } on Object {
        // Stay with real evaluator.
      }
    }
  }

  if (needsComplex) {
    if (complexFn == null) {
      try {
        complexFn = expr.toComplexFunction1D(variable);
      } on Object {
        return const [];
      }
    }
    final cFn = complexFn;
    final reDs = sampleFunction2D(
      id: '${idPrefix}_re',
      label: 'Re($label)',
      fn: (x) => cFn(Complex(x, 0)).a.toDouble(),
      xMin: xMin,
      xMax: xMax,
      color: primaryColor,
      visible: visible,
      dashed: dashed,
      width: width,
      yAxis: yAxis,
      fill: fill,
    );
    final imDs = sampleFunction2D(
      id: '${idPrefix}_im',
      label: 'Im($label)',
      fn: (x) => cFn(Complex(x, 0)).b.toDouble(),
      xMin: xMin,
      xMax: xMax,
      color: imagColor,
      visible: visible,
      dashed: true,
      width: width,
      yAxis: yAxis,
    );
    return [reDs, imDs];
  }

  return [
    sampleFunction2D(
      id: idPrefix,
      label: label,
      fn: realFn!,
      xMin: xMin,
      xMax: xMax,
      color: primaryColor,
      visible: visible,
      dashed: dashed,
      width: width,
      mode: mode,
      yAxis: yAxis,
      fill: fill,
    ),
  ];
}

({List<double> centers, List<double> heights}) _binContinuousHistogram(
  List<double> values, {
  required int bins,
  required bool density,
  ({double min, double max})? clampTo,
}) {
  var lo = values.first;
  var hi = values.first;
  for (final v in values) {
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  if (clampTo != null) {
    if (lo < clampTo.min) lo = clampTo.min;
    if (hi > clampTo.max) hi = clampTo.max;
    if (lo >= hi) {
      lo = clampTo.min;
      hi = clampTo.max;
    }
  }
  if (lo == hi) {
    lo -= 0.5;
    hi += 0.5;
  }
  final binCount = bins.clamp(1, 200);
  final width = (hi - lo) / binCount;
  final counts = List<int>.filled(binCount, 0);
  for (final v in values) {
    if (v < lo || v > hi) continue;
    final idx = ((v - lo) / width).floor().clamp(0, binCount - 1);
    counts[idx]++;
  }
  final scale = density ? 1.0 / (values.length * width) : 1.0;
  return (
    centers: [for (var i = 0; i < binCount; i++) lo + (i + 0.5) * width],
    heights: [for (final c in counts) c.toDouble() * scale],
  );
}

/// Computes percentile-clamped Y bounds when curves exhibit extreme pole spikes
/// (e.g. `tan(x)` or `1/x`), returning `null` for smooth well-behaved curves.
({double min, double max})? _computeRobustYBounds(
  List<Dataset2D> datasets,
  double xMin,
  double xMax,
) {
  final uniformYs = <double>[];
  var rawMin = double.infinity;
  var rawMax = double.negativeInfinity;
  for (final d in datasets) {
    if (d is! Function2DDataset ||
        !d.visible ||
        d.yAxis != YAxisSide.left ||
        d.mode == CurveRenderMode.histogram ||
        d.mode == CurveRenderMode.stem) {
      continue;
    }
    for (final y in d.ys) {
      if (!y.isFinite) continue;
      if (y < rawMin) rawMin = y;
      if (y > rawMax) rawMax = y;
    }
    if (d.evaluator != null && xMax > xMin) {
      const n = 100;
      for (var i = 0; i <= n; i++) {
        final y = d.evaluator!(xMin + (xMax - xMin) * (i / n));
        if (y.isFinite) uniformYs.add(y);
      }
    } else {
      for (final y in d.ys) {
        if (y.isFinite) uniformYs.add(y);
      }
    }
  }
  if (uniformYs.length < 20 || !rawMin.isFinite || !rawMax.isFinite) {
    return null;
  }
  uniformYs.sort();
  final fullSpan = rawMax - rawMin;
  if (fullSpan <= 0) return null;

  final p05 = uniformYs[(uniformYs.length * 0.05).floor()];
  final p95 = uniformYs[((uniformYs.length - 1) * 0.95).ceil()];
  final coreSpan = p95 - p05;
  if (coreSpan <= 1e-9) return null;
  if (fullSpan <= coreSpan * 4.0) return null;

  final pad = coreSpan * 1.25;
  final lo = rawMin >= 0.0 ? 0.0 : math.max(rawMin, p05 - pad);
  final hi = math.min(rawMax, p95 + pad);
  return (min: lo, max: hi);
}

/// Computes tight finite Y bounds across visible left-axis datasets so
/// single-point marker layers do not inject `±0.5` artificial padding onto
/// probability plots (e.g. Binomial PMF `[0, 0.25]`).
({double min, double max})? _computeCleanYBounds(List<Dataset2D> datasets) {
  var yMin = double.infinity;
  var yMax = double.negativeInfinity;
  var hasNonNegativeBase = false;
  for (final d in datasets) {
    if (d is! Function2DDataset || !d.visible || d.yAxis != YAxisSide.left) {
      continue;
    }
    if (d.mode == CurveRenderMode.histogram || d.mode == CurveRenderMode.stem) {
      hasNonNegativeBase = true;
    }
    for (final y in d.ys) {
      if (!y.isFinite) continue;
      if (y < yMin) yMin = y;
      if (y > yMax) yMax = y;
    }
  }
  if (!yMin.isFinite || !yMax.isFinite) return null;
  if (hasNonNegativeBase && yMin >= 0.0) {
    yMin = 0.0;
  }
  if (yMin == yMax) {
    final pad = yMax == 0.0 ? 1.0 : yMax.abs() * 0.2;
    return (
      min: hasNonNegativeBase && yMin >= 0.0 ? 0.0 : yMin - pad,
      max: yMax + pad,
    );
  }
  return (min: yMin, max: yMax);
}

/// Renders [plot] into a self-contained pure-vector `<svg>` string suitable for
/// standalone HTML export and print output.
String renderPlotToSvg(
  PlotValue plot, {
  double width = 680,
  double? height,
  String clipIdPrefix = 'nb-plot',
}) {
  final h = (height ?? plot.height ?? (plot.is3d ? 360.0 : 320.0)).clamp(
    180.0,
    900.0,
  );
  if (plot.is3d) {
    final scene3d = buildPlotScene3D(plot, maxGrid: 28);
    if (scene3d != null) {
      return _renderScene3DToSvg(scene3d, plot.title, width, h);
    }
  }
  final scene2d = buildPlotScene2D(
    plot,
    lazyFields: false,
    fieldCols: 48,
    fieldRows: 36,
    palette: _svgPalette,
  );
  return _renderScene2DToSvg(scene2d, plot.title, width, h, clipIdPrefix);
}

String _renderScene2DToSvg(
  Scene2D scene,
  String? title,
  double width,
  double height,
  String clipIdPrefix,
) {
  final hasTitle = title != null && title.isNotEmpty;
  final visibleDatasets = [
    for (final d in scene.datasets)
      if (d.visible) d,
  ];
  final hasY2 =
      scene.y2Axis != null &&
      visibleDatasets.any((d) => d.yAxis == YAxisSide.right);
  final showLegend =
      visibleDatasets.length > 1 &&
      visibleDatasets.every((d) => d is Function2DDataset);
  const padLeft = 58.0;
  final padRight = hasY2 ? 56.0 : 20.0;
  final padTop = (hasTitle ? 34.0 : 16.0) + (showLegend ? 20.0 : 0.0);
  final padBottom = scene.xAxis.label.isNotEmpty ? 44.0 : 32.0;
  final plotW = math.max(40.0, width - padLeft - padRight);
  final plotH = math.max(40.0, height - padTop - padBottom);

  var bounds = _computePaddedBounds2D(scene, plotW, plotH);
  final xLog = scene.xAxis.scale == AxisScale.log10;
  final yLog = scene.yAxis.scale == AxisScale.log10;
  final y2Min = scene.y2Axis?.min ?? bounds.y2Min ?? 0.0;
  final y2Max = scene.y2Axis?.max ?? bounds.y2Max ?? 1.0;
  final y2Span = math.max(1e-12, y2Max - y2Min);

  if (xLog && bounds.xMin <= 0) {
    bounds = bounds.copyWith(xMin: 1e-6, xMax: math.max(1.0, bounds.xMax));
  }
  if (yLog && bounds.yMin <= 0) {
    bounds = bounds.copyWith(yMin: 1e-6, yMax: math.max(1.0, bounds.yMax));
  }

  double mapX(double x) {
    if (xLog) {
      final lx = math.log(x) / math.ln10;
      final lMin = math.log(bounds.xMin) / math.ln10;
      final lMax = math.log(bounds.xMax) / math.ln10;
      return padLeft + ((lx - lMin) / math.max(1e-12, lMax - lMin)) * plotW;
    }
    return padLeft + ((x - bounds.xMin) / bounds.xSpan) * plotW;
  }

  double mapY(double y) {
    if (yLog) {
      final ly = math.log(y) / math.ln10;
      final lMin = math.log(bounds.yMin) / math.ln10;
      final lMax = math.log(bounds.yMax) / math.ln10;
      return padTop +
          plotH -
          ((ly - lMin) / math.max(1e-12, lMax - lMin)) * plotH;
    }
    return padTop + plotH - ((y - bounds.yMin) / bounds.ySpan) * plotH;
  }

  double mapY2(double y) => padTop + plotH - ((y - y2Min) / y2Span) * plotH;

  final clipId = '$clipIdPrefix-${scene.hashCode & 0x7fffffff}';
  final buf = StringBuffer()
    ..writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${_f(width)} ${_f(height)}" '
      'width="${_f(width)}" height="${_f(height)}" role="img" '
      'aria-label="${escapeHtml(title ?? 'Plot')}">',
    )
    ..writeln(
      '  <defs><clipPath id="$clipId">'
      '<rect x="${_f(padLeft)}" y="${_f(padTop)}" width="${_f(plotW)}" height="${_f(plotH)}"/>'
      '</clipPath></defs>',
    )
    ..writeln(
      '  <rect x="0.5" y="0.5" width="${_f(width - 1)}" height="${_f(height - 1)}" '
      'rx="8" fill="#ffffff" stroke="#e4e4e7"/>',
    )
    ..writeln(
      '  <rect x="${_f(padLeft)}" y="${_f(padTop)}" width="${_f(plotW)}" height="${_f(plotH)}" '
      'fill="#fafafa"/>',
    );

  if (hasTitle) {
    buf.writeln(
      '  <text x="${_f(width / 2)}" y="22" text-anchor="middle" '
      'font-family="system-ui, -apple-system, sans-serif" font-size="13" '
      'font-weight="600" fill="#18181b">${escapeHtml(title)}</text>',
    );
  }

  if (showLegend) {
    final legendY = hasTitle ? 42.0 : 22.0;
    var cursorX = padLeft;
    for (final ds in visibleDatasets) {
      if (ds is! Function2DDataset) continue;
      final dashAttr = ds.dashed ? ' stroke-dasharray="5 3"' : '';
      buf
        ..writeln(
          '  <line x1="${_f(cursorX)}" y1="${_f(legendY - 4)}" '
          'x2="${_f(cursorX + 16)}" y2="${_f(legendY - 4)}" '
          'stroke="${ds.color}" stroke-width="2.5"$dashAttr/>',
        )
        ..writeln(
          '  <text x="${_f(cursorX + 21)}" y="${_f(legendY)}" '
          'font-family="system-ui, -apple-system, sans-serif" font-size="11" '
          'fill="#3f3f46">${escapeHtml(ds.label)}</text>',
        );
      cursorX += 34.0 + math.min(ds.label.length, 28) * 6.5;
      if (cursorX > width - padRight - 60) break;
    }
  }

  final xTicks = computeNiceTicks(
    bounds.xMin,
    bounds.xMax,
    6,
    scale: xLog ? AxisScale.log10 : AxisScale.linear,
    maxTicks: 20,
    includeLogSubticks: false,
  );
  final yTicks = computeNiceTicks(
    bounds.yMin,
    bounds.yMax,
    5,
    scale: yLog ? AxisScale.log10 : AxisScale.linear,
    maxTicks: 20,
    includeLogSubticks: false,
  );

  // Raster underlays (complex domain / heatmap) go below grid and curves.
  buf.writeln('  <g clip-path="url(#$clipId)">');
  for (final ds in scene.datasets) {
    if (ds is Field2DDataset && ds.showRaster) {
      _writeRasterFieldSvg(buf, ds, mapX, mapY);
    }
  }

  // Grid lines and zero axes.
  if (scene.showGrid) {
    for (final tx in xTicks) {
      final px = mapX(tx);
      buf.writeln(
        '    <line x1="${_f(px)}" y1="${_f(padTop)}" x2="${_f(px)}" y2="${_f(padTop + plotH)}" '
        'stroke="#e4e4e7" stroke-width="1"/>',
      );
    }
    for (final ty in yTicks) {
      final py = mapY(ty);
      buf.writeln(
        '    <line x1="${_f(padLeft)}" y1="${_f(py)}" x2="${_f(padLeft + plotW)}" y2="${_f(py)}" '
        'stroke="#e4e4e7" stroke-width="1"/>',
      );
    }
  }

  if (!xLog && bounds.xMin < 0 && bounds.xMax > 0) {
    final x0 = mapX(0.0);
    buf.writeln(
      '    <line x1="${_f(x0)}" y1="${_f(padTop)}" x2="${_f(x0)}" y2="${_f(padTop + plotH)}" '
      'stroke="#a1a1aa" stroke-width="1.2"/>',
    );
  }
  if (!yLog && bounds.yMin < 0 && bounds.yMax > 0) {
    final y0 = mapY(0.0);
    buf.writeln(
      '    <line x1="${_f(padLeft)}" y1="${_f(y0)}" x2="${_f(padLeft + plotW)}" y2="${_f(y0)}" '
      'stroke="#a1a1aa" stroke-width="1.2"/>',
    );
  }

  // Foreground datasets (curves, scatter, histogram, parametric, vector fields).
  for (final ds in visibleDatasets) {
    switch (ds) {
      case Function2DDataset():
        final yMapper = ds.yAxis == YAxisSide.right ? mapY2 : mapY;
        _writeFunction2DSvg(
          buf,
          ds,
          mapX,
          yMapper,
          xLog: xLog,
          yLog: ds.yAxis == YAxisSide.right ? false : yLog,
          plotLeft: padLeft,
          plotRight: padLeft + plotW,
          plotTop: padTop,
          plotBottom: padTop + plotH,
          bounds: bounds,
        );
      case Parametric2DDataset():
        _writeParametric2DSvg(buf, ds, mapX, mapY);
      case Field2DDataset():
        if (ds.showVectors) {
          _writeVectorField2DSvg(buf, ds, mapX, mapY, plotW, plotH);
        }
    }
  }
  buf.writeln('  </g>');

  // Plot frame border.
  buf.writeln(
    '  <rect x="${_f(padLeft)}" y="${_f(padTop)}" width="${_f(plotW)}" height="${_f(plotH)}" '
    'fill="none" stroke="#d4d4d8" stroke-width="1"/>',
  );

  // X ticks and labels.
  for (final tx in xTicks) {
    final px = mapX(tx);
    if (px < padLeft - 1 || px > padLeft + plotW + 1) continue;
    buf
      ..writeln(
        '  <line x1="${_f(px)}" y1="${_f(padTop + plotH)}" x2="${_f(px)}" y2="${_f(padTop + plotH + 5)}" '
        'stroke="#71717a" stroke-width="1"/>',
      )
      ..writeln(
        '  <text x="${_f(px)}" y="${_f(padTop + plotH + 18)}" text-anchor="middle" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="11" '
        'fill="#52525b">${escapeHtml(formatGraphNumber(tx))}</text>',
      );
  }

  // Y ticks and labels.
  for (final ty in yTicks) {
    final py = mapY(ty);
    if (py < padTop - 1 || py > padTop + plotH + 1) continue;
    buf
      ..writeln(
        '  <line x1="${_f(padLeft - 5)}" y1="${_f(py)}" x2="${_f(padLeft)}" y2="${_f(py)}" '
        'stroke="#71717a" stroke-width="1"/>',
      )
      ..writeln(
        '  <text x="${_f(padLeft - 8)}" y="${_f(py + 3.5)}" text-anchor="end" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="11" '
        'fill="#52525b">${escapeHtml(formatGraphNumber(ty))}</text>',
      );
  }

  // Axis labels.
  if (scene.xAxis.label.isNotEmpty) {
    buf.writeln(
      '  <text x="${_f(padLeft + plotW / 2)}" y="${_f(height - 8)}" text-anchor="middle" '
      'font-family="system-ui, -apple-system, sans-serif" font-size="12" '
      'fill="#3f3f46">${escapeHtml(scene.xAxis.label)}</text>',
    );
  }
  if (scene.yAxis.label.isNotEmpty) {
    final cy = padTop + plotH / 2;
    buf.writeln(
      '  <text x="16" y="${_f(cy)}" text-anchor="middle" '
      'transform="rotate(-90 16 ${_f(cy)})" '
      'font-family="system-ui, -apple-system, sans-serif" font-size="12" '
      'fill="#3f3f46">${escapeHtml(scene.yAxis.label)}</text>',
    );
  }

  // Y2 ticks and labels (right axis).
  if (hasY2) {
    final y2Ticks = computeNiceTicks(
      y2Min,
      y2Max,
      5,
      scale: AxisScale.linear,
      maxTicks: 20,
      includeLogSubticks: false,
    );
    for (final ty in y2Ticks) {
      final py = mapY2(ty);
      if (py < padTop - 1 || py > padTop + plotH + 1) continue;
      buf
        ..writeln(
          '  <line x1="${_f(padLeft + plotW)}" y1="${_f(py)}" x2="${_f(padLeft + plotW + 5)}" y2="${_f(py)}" '
          'stroke="#71717a" stroke-width="1"/>',
        )
        ..writeln(
          '  <text x="${_f(padLeft + plotW + 8)}" y="${_f(py + 3.5)}" text-anchor="start" '
          'font-family="system-ui, -apple-system, sans-serif" font-size="11" '
          'fill="#52525b">${escapeHtml(formatGraphNumber(ty))}</text>',
        );
    }
    if (scene.y2Axis!.label.isNotEmpty) {
      final cy = padTop + plotH / 2;
      final rx = width - 12;
      buf.writeln(
        '  <text x="${_f(rx)}" y="${_f(cy)}" text-anchor="middle" '
        'transform="rotate(90 ${_f(rx)} ${_f(cy)})" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="12" '
        'fill="#3f3f46">${escapeHtml(scene.y2Axis!.label)}</text>',
      );
    }
  }

  buf.writeln('</svg>');
  return buf.toString();
}

void _writeFunction2DSvg(
  StringBuffer buf,
  Function2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY, {
  required bool xLog,
  required bool yLog,
  required double plotLeft,
  required double plotRight,
  required double plotTop,
  required double plotBottom,
  required Bounds2D bounds,
}) {
  // Reference lines (vertical / horizontal rules)
  for (final ref in ds.references) {
    if (!ref.value.isFinite) continue;
    final dashAttr = ref.dashed ? ' stroke-dasharray="5 4"' : '';
    if (ref.isVertical) {
      final px = mapX(ref.value);
      if (px.isFinite) {
        buf.writeln(
          '    <line x1="${_f(px)}" y1="${_f(plotTop)}" x2="${_f(px)}" y2="${_f(plotBottom)}" '
          'stroke="${ref.color}" stroke-width="1.3"$dashAttr/>',
        );
        if (ref.label != null && ref.label!.isNotEmpty) {
          buf.writeln(
            '    <text x="${_f(px + 4)}" y="${_f(plotTop + 12)}" '
            'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
            'fill="${ref.color}">${escapeHtml(ref.label!)}</text>',
          );
        }
      }
    } else {
      final py = mapY(ref.value);
      if (py.isFinite) {
        buf.writeln(
          '    <line x1="${_f(plotLeft)}" y1="${_f(py)}" x2="${_f(plotRight)}" y2="${_f(py)}" '
          'stroke="${ref.color}" stroke-width="1.3"$dashAttr/>',
        );
        if (ref.label != null && ref.label!.isNotEmpty) {
          buf.writeln(
            '    <text x="${_f(plotRight - 4)}" y="${_f(py - 4)}" text-anchor="end" '
            'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
            'fill="${ref.color}">${escapeHtml(ref.label!)}</text>',
          );
        }
      }
    }
  }

  final n = math.min(ds.xs.length, ds.ys.length);
  if (n > 0) {
    if (ds.mode == CurveRenderMode.scatter) {
      final radius = n > 500 ? '2.2' : '3.5';
      final opacity = n > 500 ? '0.45' : (n > 150 ? '0.65' : '0.85');
      final strokeAttr = n > 500 ? '' : ' stroke="#ffffff" stroke-width="0.8"';
      for (var i = 0; i < n; i++) {
        final x = ds.xs[i];
        final y = ds.ys[i];
        if (!x.isFinite || !y.isFinite) continue;
        if ((xLog && x <= 0) || (yLog && y <= 0)) continue;
        buf.writeln(
          '    <circle cx="${_f(mapX(x))}" cy="${_f(mapY(y))}" r="$radius" '
          'fill="${ds.color}" fill-opacity="$opacity"$strokeAttr/>',
        );
      }
    } else if (ds.mode == CurveRenderMode.stem) {
      final yBase = math.min(plotBottom, mapY(0.0));
      for (var i = 0; i < n; i++) {
        final x = ds.xs[i];
        final y = ds.ys[i];
        if (!x.isFinite || !y.isFinite) continue;
        if ((xLog && x <= 0) || (yLog && y <= 0)) continue;
        final px = mapX(x);
        final py = mapY(y);
        buf
          ..writeln(
            '    <line x1="${_f(px)}" y1="${_f(yBase)}" x2="${_f(px)}" y2="${_f(py)}" '
            'stroke="${ds.color}" stroke-width="${_f(ds.width)}" stroke-linecap="round"/>',
          )
          ..writeln(
            '    <circle cx="${_f(px)}" cy="${_f(py)}" r="3.6" '
            'fill="${ds.color}" stroke="#ffffff" stroke-width="0.9"/>',
          );
      }
    } else if (ds.mode == CurveRenderMode.histogram) {
      final spacing = n >= 2
          ? (ds.xs[1] - ds.xs[0]).abs()
          : math.max(1e-6, bounds.xSpan / math.max(1, n));
      final yBase = math.min(plotBottom, mapY(0.0));
      for (var i = 0; i < n; i++) {
        final x = ds.xs[i];
        final y = ds.ys[i];
        if (!x.isFinite || !y.isFinite) continue;
        final x0 = mapX(x - spacing * 0.48);
        final x1 = mapX(x + spacing * 0.48);
        final py = mapY(y);
        final top = math.min(py, yBase);
        final barH = (yBase - py).abs();
        final opacity = ds.fill?.opacity ?? 0.35;
        buf.writeln(
          '    <rect x="${_f(x0)}" y="${_f(top)}" width="${_f(math.max(1.0, x1 - x0))}" '
          'height="${_f(barH)}" fill="${ds.color}" fill-opacity="${_f(opacity)}" '
          'stroke="${ds.color}" stroke-width="1.2"/>',
        );
      }
    } else {
      // Continuous or step curve path (+ optional AreaFill)
      final isStep = ds.mode == CurveRenderMode.step;
      final path = StringBuffer();
      final fillPath = ds.fill != null ? StringBuffer() : null;
      final fillBaseY = ds.fill != null ? mapY(ds.fill!.baseline) : plotBottom;
      var open = false;
      double? prevPx;
      double? prevPy;
      double? segStartPx;
      const jumpLimit = 400.0;

      void closeFillSegment() {
        if (fillPath != null && open && segStartPx != null && prevPx != null) {
          fillPath.write(
            ' L${_f(prevPx)} ${_f(fillBaseY)} L${_f(segStartPx)} ${_f(fillBaseY)} Z',
          );
        }
      }

      for (var i = 0; i < n; i++) {
        final x = ds.xs[i];
        final y = ds.ys[i];
        if (!x.isFinite ||
            !y.isFinite ||
            (xLog && x <= 0) ||
            (yLog && y <= 0)) {
          closeFillSegment();
          open = false;
          prevPx = null;
          prevPy = null;
          segStartPx = null;
          continue;
        }
        final px = mapX(x);
        final py = mapY(y);
        if (!px.isFinite || !py.isFinite) {
          closeFillSegment();
          open = false;
          prevPx = null;
          prevPy = null;
          segStartPx = null;
          continue;
        }
        if (open &&
            !isStep &&
            prevPy != null &&
            (py - prevPy).abs() > jumpLimit) {
          closeFillSegment();
          open = false;
        }
        if (!open) {
          path.write('M${_f(px)} ${_f(py)}');
          fillPath?.write('M${_f(px)} ${_f(py)}');
          segStartPx = px;
          open = true;
        } else if (isStep && prevPy != null) {
          path.write(' L${_f(px)} ${_f(prevPy)} L${_f(px)} ${_f(py)}');
          fillPath?.write(' L${_f(px)} ${_f(prevPy)} L${_f(px)} ${_f(py)}');
        } else {
          path.write(' L${_f(px)} ${_f(py)}');
          fillPath?.write(' L${_f(px)} ${_f(py)}');
        }
        prevPx = px;
        prevPy = py;
      }
      closeFillSegment();

      if (fillPath != null && fillPath.isNotEmpty) {
        buf.writeln(
          '    <path d="$fillPath" fill="${ds.fill!.color}" '
          'fill-opacity="${_f(ds.fill!.opacity)}" stroke="none"/>',
        );
      }
      if (path.isNotEmpty) {
        final dashAttr = ds.dashed ? ' stroke-dasharray="6 4"' : '';
        buf.writeln(
          '    <path d="$path" fill="none" stroke="${ds.color}" '
          'stroke-width="${_f(ds.width)}" stroke-linejoin="round" '
          'stroke-linecap="round"$dashAttr/>',
        );
      }
    }
  }

  // Annotated point markers
  for (final m in ds.markers) {
    if (!m.x.isFinite || !m.y.isFinite) continue;
    final px = mapX(m.x);
    final py = mapY(m.y);
    final mc = m.color ?? ds.color;
    buf.writeln(
      '    <circle cx="${_f(px)}" cy="${_f(py)}" r="${_f(m.radius)}" '
      'fill="$mc" stroke="#ffffff" stroke-width="1.2"/>',
    );
    if (m.label != null && m.label!.isNotEmpty) {
      buf.writeln(
        '    <text x="${_f(px + m.radius + 3)}" y="${_f(py - 3)}" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
        'fill="$mc">${escapeHtml(m.label!)}</text>',
      );
    }
  }
}

void _writeParametric2DSvg(
  StringBuffer buf,
  Parametric2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY,
) {
  final n = math.min(ds.xs.length, ds.ys.length);
  final path = StringBuffer();
  var open = false;
  for (var i = 0; i < n; i++) {
    final x = ds.xs[i];
    final y = ds.ys[i];
    if (!x.isFinite || !y.isFinite) {
      open = false;
      continue;
    }
    final px = mapX(x);
    final py = mapY(y);
    if (!open) {
      path.write('M${_f(px)} ${_f(py)}');
      open = true;
    } else {
      path.write(' L${_f(px)} ${_f(py)}');
    }
  }
  if (path.isNotEmpty) {
    buf.writeln(
      '    <path d="$path" fill="none" stroke="${ds.color}" '
      'stroke-width="${_f(ds.width)}" stroke-linejoin="round" stroke-linecap="round"/>',
    );
  }
}

void _writeRasterFieldSvg(
  StringBuffer buf,
  Field2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY,
) {
  final pixels = ds.rgbaPixels;
  if (pixels == null || ds.cols <= 0 || ds.rows <= 0) return;
  final x0 = mapX(ds.domain.xMin);
  final x1 = mapX(ds.domain.xMax);
  final y0 = mapY(ds.domain.yMax);
  final y1 = mapY(ds.domain.yMin);
  final cellW = (x1 - x0) / ds.cols;
  final cellH = (y1 - y0) / ds.rows;
  for (var row = 0; row < ds.rows; row++) {
    final py = y0 + row * cellH;
    for (var col = 0; col < ds.cols; col++) {
      final offset = (row * ds.cols + col) * 4;
      if (offset + 3 >= pixels.length) continue;
      final r = pixels[offset];
      final g = pixels[offset + 1];
      final b = pixels[offset + 2];
      final a = pixels[offset + 3];
      if (a == 0) continue;
      final px = x0 + col * cellW;
      buf.writeln(
        '    <rect x="${_f(px)}" y="${_f(py)}" width="${_f(cellW + 0.5)}" '
        'height="${_f(cellH + 0.5)}" fill="rgb($r,$g,$b)"/>',
      );
    }
  }
}

void _writeVectorField2DSvg(
  StringBuffer buf,
  Field2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY,
  double plotW,
  double plotH,
) {
  if (ds.samples.isEmpty || ds.cols <= 0 || ds.rows <= 0) return;
  var maxMag = 0.0;
  for (final s in ds.samples) {
    if (s.scalar.isFinite && s.scalar > maxMag) maxMag = s.scalar;
  }
  if (maxMag <= 0) return;
  final maxLen = 0.72 * math.min(plotW / ds.cols, plotH / ds.rows);
  for (final s in ds.samples) {
    if (!s.u.isFinite || !s.v.isFinite || s.scalar <= 1e-12) continue;
    final norm = (s.scalar / maxMag).clamp(0.0, 1.0);
    final len = maxLen * (0.3 + 0.7 * norm);
    final angle = math.atan2(-s.v, s.u); // SVG Y increases downward.
    final cx = mapX(s.x);
    final cy = mapY(s.y);
    final dx = math.cos(angle) * len * 0.5;
    final dy = math.sin(angle) * len * 0.5;
    final x1 = cx - dx;
    final y1 = cy - dy;
    final x2 = cx + dx;
    final y2 = cy + dy;
    final color = ds.colormap.sampleCss(norm);
    final headLen = math.max(3.5, len * 0.32);
    final h1x = x2 - headLen * math.cos(angle - 0.45);
    final h1y = y2 - headLen * math.sin(angle - 0.45);
    final h2x = x2 - headLen * math.cos(angle + 0.45);
    final h2y = y2 - headLen * math.sin(angle + 0.45);
    buf
      ..writeln(
        '    <line x1="${_f(x1)}" y1="${_f(y1)}" x2="${_f(x2)}" y2="${_f(y2)}" '
        'stroke="$color" stroke-width="1.3" stroke-linecap="round"/>',
      )
      ..writeln(
        '    <polygon points="${_f(x2)},${_f(y2)} ${_f(h1x)},${_f(h1y)} ${_f(h2x)},${_f(h2y)}" '
        'fill="$color"/>',
      );
  }
}

String _renderScene3DToSvg(
  Scene3D scene,
  String? title,
  double width,
  double height,
) {
  final bounds = scene.computeBounds();
  final hasTitle = title != null && title.isNotEmpty;
  final buf = StringBuffer()
    ..writeln(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${_f(width)} ${_f(height)}" '
      'width="${_f(width)}" height="${_f(height)}" role="img" '
      'aria-label="${escapeHtml(title ?? '3D Plot')}">',
    )
    ..writeln(
      '  <rect x="0.5" y="0.5" width="${_f(width - 1)}" height="${_f(height - 1)}" '
      'rx="8" fill="#ffffff" stroke="#e4e4e7"/>',
    );

  if (hasTitle) {
    buf.writeln(
      '  <text x="${_f(width / 2)}" y="22" text-anchor="middle" '
      'font-family="system-ui, -apple-system, sans-serif" font-size="13" '
      'font-weight="600" fill="#18181b">${escapeHtml(title)}</text>',
    );
  }

  if (bounds == null) {
    buf.writeln('</svg>');
    return buf.toString();
  }

  // Isometric-style orthographic projection (yaw = 40°, pitch = 28°).
  const yaw = 0.70;
  const pitch = 0.49;
  final cosY = math.cos(yaw);
  final sinY = math.sin(yaw);
  final cosP = math.cos(pitch);
  final sinP = math.sin(pitch);

  final topOffset = hasTitle ? 28.0 : 12.0;
  final scale = math.min(width * 0.34, (height - topOffset) * 0.40);
  final cx = width * 0.5;
  final cy = topOffset + (height - topOffset) * 0.54;

  ({double sx, double sy, double depth}) project(double x, double y, double z) {
    final nx = (x - bounds.xMin) / math.max(1e-12, bounds.xSpan) * 2.0 - 1.0;
    final ny = (y - bounds.yMin) / math.max(1e-12, bounds.ySpan) * 2.0 - 1.0;
    final nz = (z - bounds.zMin) / math.max(1e-12, bounds.zSpan) * 2.0 - 1.0;
    final rx = nx * cosY - ny * sinY;
    final ry = nx * sinY + ny * cosY;
    final sx = cx + rx * scale;
    final sy = cy - (nz * cosP - ry * sinP) * scale;
    final depth = ry * cosP + nz * sinP;
    return (sx: sx, sy: sy, depth: depth);
  }

  // Bounding box back edges.
  final corners = [
    project(bounds.xMin, bounds.yMin, bounds.zMin),
    project(bounds.xMax, bounds.yMin, bounds.zMin),
    project(bounds.xMax, bounds.yMax, bounds.zMin),
    project(bounds.xMin, bounds.yMax, bounds.zMin),
    project(bounds.xMin, bounds.yMin, bounds.zMax),
    project(bounds.xMax, bounds.yMin, bounds.zMax),
    project(bounds.xMax, bounds.yMax, bounds.zMax),
    project(bounds.xMin, bounds.yMax, bounds.zMax),
  ];
  const edges = [
    (0, 1),
    (1, 2),
    (2, 3),
    (3, 0),
    (4, 5),
    (5, 6),
    (6, 7),
    (7, 4),
    (0, 4),
    (1, 5),
    (2, 6),
    (3, 7),
  ];
  for (final (i, j) in edges) {
    final a = corners[i];
    final b = corners[j];
    buf.writeln(
      '  <line x1="${_f(a.sx)}" y1="${_f(a.sy)}" x2="${_f(b.sx)}" y2="${_f(b.sy)}" '
      'stroke="#d4d4d8" stroke-width="1"/>',
    );
  }

  // Render datasets with painter's sorting.
  for (final ds in scene.datasets) {
    switch (ds) {
      case Surface3DDataset():
        final quads = <({double depth, String points, String fill})>[];
        final zSpan = math.max(1e-12, bounds.zSpan);
        for (var iy = 0; iy < ds.ny - 1; iy++) {
          for (var ix = 0; ix < ds.nx - 1; ix++) {
            final z00 = ds.zs[iy * ds.nx + ix];
            final z10 = ds.zs[iy * ds.nx + ix + 1];
            final z11 = ds.zs[(iy + 1) * ds.nx + ix + 1];
            final z01 = ds.zs[(iy + 1) * ds.nx + ix];
            if (!z00.isFinite ||
                !z10.isFinite ||
                !z11.isFinite ||
                !z01.isFinite) {
              continue;
            }
            final p00 = project(ds.xs[ix], ds.ys[iy], z00);
            final p10 = project(ds.xs[ix + 1], ds.ys[iy], z10);
            final p11 = project(ds.xs[ix + 1], ds.ys[iy + 1], z11);
            final p01 = project(ds.xs[ix], ds.ys[iy + 1], z01);
            final depth =
                0.25 * (p00.depth + p10.depth + p11.depth + p01.depth);
            final t = ((0.25 * (z00 + z10 + z11 + z01) - bounds.zMin) / zSpan)
                .clamp(0.0, 1.0);
            quads.add((
              depth: depth,
              points:
                  '${_f(p00.sx)},${_f(p00.sy)} ${_f(p10.sx)},${_f(p10.sy)} '
                  '${_f(p11.sx)},${_f(p11.sy)} ${_f(p01.sx)},${_f(p01.sy)}',
              fill: ds.colormap.sampleCss(t),
            ));
          }
        }
        quads.sort((a, b) => a.depth.compareTo(b.depth));
        for (final q in quads) {
          buf.writeln(
            '  <polygon points="${q.points}" fill="${q.fill}" '
            'fill-opacity="0.92" stroke="#18181b" stroke-opacity="0.14" stroke-width="0.5"/>',
          );
        }
      case VectorField3DDataset():
        var maxMag = 0.0;
        for (final s in ds.samples) {
          if (s.magnitude.isFinite && s.magnitude > maxMag) {
            maxMag = s.magnitude;
          }
        }
        if (maxMag > 0) {
          final step =
              0.14 *
              math.min(math.min(bounds.xSpan, bounds.ySpan), bounds.zSpan);
          final arrows = <({double depth, String svg})>[];
          for (final s in ds.samples) {
            final mag = s.magnitude;
            if (!mag.isFinite || mag <= 1e-12) continue;
            final norm = (mag / maxMag).clamp(0.0, 1.0);
            final f = step * (0.35 + 0.65 * norm) / mag;
            final p0 = project(s.x, s.y, s.z);
            final p1 = project(s.x + s.vx * f, s.y + s.vy * f, s.z + s.vz * f);
            final color = ds.colormap.sampleCss(norm);
            arrows.add((
              depth: 0.5 * (p0.depth + p1.depth),
              svg:
                  '  <line x1="${_f(p0.sx)}" y1="${_f(p0.sy)}" '
                  'x2="${_f(p1.sx)}" y2="${_f(p1.sy)}" '
                  'stroke="$color" stroke-width="1.4" stroke-linecap="round"/>',
            ));
          }
          arrows.sort((a, b) => a.depth.compareTo(b.depth));
          for (final a in arrows) {
            buf.writeln(a.svg);
          }
        }
    }
  }

  // Axis labels at midpoint of box edges.
  final xMid = project(
    0.5 * (bounds.xMin + bounds.xMax),
    bounds.yMin,
    bounds.zMin,
  );
  final yMid = project(
    bounds.xMax,
    0.5 * (bounds.yMin + bounds.yMax),
    bounds.zMin,
  );
  final zMid = project(
    bounds.xMin,
    bounds.yMax,
    0.5 * (bounds.zMin + bounds.zMax),
  );
  for (final (pos, label) in [
    (xMid, scene.xAxis.label),
    (yMid, scene.yAxis.label),
    (zMid, scene.zAxis.label),
  ]) {
    if (label.isEmpty) continue;
    buf.writeln(
      '  <text x="${_f(pos.sx)}" y="${_f(pos.sy + 14)}" text-anchor="middle" '
      'font-family="system-ui, -apple-system, sans-serif" font-size="11" '
      'fill="#3f3f46">${escapeHtml(label)}</text>',
    );
  }

  buf.writeln('</svg>');
  return buf.toString();
}

Bounds2D _computePaddedBounds2D(Scene2D scene, double plotW, double plotH) {
  final raw = scene.computeBounds();
  if (raw == null) {
    return const Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1);
  }
  var xMin = raw.xMin;
  var xMax = raw.xMax;
  var yMin = raw.yMin;
  var yMax = raw.yMax;

  if (xMin == xMax) {
    xMin -= 1.0;
    xMax += 1.0;
  }
  if (yMin == yMax) {
    yMin -= 1.0;
    yMax += 1.0;
  }

  final hasField = scene.datasets.any((d) => d is Field2DDataset);
  if (!hasField) {
    if (scene.yAxis.min == null || scene.yAxis.max == null) {
      final pad = (yMax - yMin) * 0.06;
      if (scene.yAxis.min == null) {
        final isZeroBaseline = scene.datasets.any(
          (d) =>
              d is Function2DDataset &&
              (d.mode == CurveRenderMode.histogram ||
                  d.mode == CurveRenderMode.stem),
        );
        yMin = isZeroBaseline ? math.min(0.0, yMin) : yMin - pad;
      }
      if (scene.yAxis.max == null) yMax += pad;
    }
  }

  if (scene.equalAspect &&
      scene.xAxis.scale == AxisScale.linear &&
      scene.yAxis.scale == AxisScale.linear &&
      !hasField) {
    final xSpan = xMax - xMin;
    final ySpan = yMax - yMin;
    final targetRatio = plotW / plotH;
    final currentRatio = xSpan / ySpan;
    if (currentRatio < targetRatio) {
      final newXSpan = ySpan * targetRatio;
      final cx = 0.5 * (xMin + xMax);
      xMin = cx - 0.5 * newXSpan;
      xMax = cx + 0.5 * newXSpan;
    } else if (currentRatio > targetRatio) {
      final newYSpan = xSpan / targetRatio;
      final cy = 0.5 * (yMin + yMax);
      yMin = cy - 0.5 * newYSpan;
      yMax = cy + 0.5 * newYSpan;
    }
  }

  return Bounds2D(xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax);
}

({double Function(double x, double y) fn, bool isInteger})
_buildSampleHeatmapField(
  List<double> xs,
  List<double> ys, {
  required Bounds2D domain,
  required int maxBins,
}) {
  final n = math.min(xs.length, ys.length);
  var finiteCount = 0;
  var allInt = true;
  for (var i = 0; i < n; i++) {
    final x = xs[i];
    final y = ys[i];
    if (!x.isFinite || !y.isFinite) continue;
    finiteCount++;
    if ((x - x.roundToDouble()).abs() >= 1e-9 ||
        (y - y.roundToDouble()).abs() >= 1e-9) {
      allInt = false;
    }
  }
  if (finiteCount == 0 || domain.xSpan <= 0 || domain.ySpan <= 0) {
    return (fn: (x, y) => 0.0, isInteger: false);
  }

  if (allInt && domain.xSpan <= 100 && domain.ySpan <= 100) {
    final counts = <({int k1, int k2}), int>{};
    for (var i = 0; i < n; i++) {
      final x = xs[i];
      final y = ys[i];
      if (!x.isFinite || !y.isFinite) continue;
      final key = (k1: x.round(), k2: y.round());
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final invN = 1.0 / finiteCount;
    return (
      fn: (x, y) => (counts[(k1: x.round(), k2: y.round())] ?? 0) * invN,
      isInteger: true,
    );
  }

  final bins = math.min(
    maxBins.clamp(8, 128),
    math.max(8, math.sqrt(finiteCount / 2).round()),
  );
  final grid = List<int>.filled(bins * bins, 0);
  final dx = domain.xSpan / bins;
  final dy = domain.ySpan / bins;
  for (var i = 0; i < n; i++) {
    final x = xs[i];
    final y = ys[i];
    if (!x.isFinite || !y.isFinite) continue;
    if (x < domain.xMin ||
        x > domain.xMax ||
        y < domain.yMin ||
        y > domain.yMax) {
      continue;
    }
    final bx = ((x - domain.xMin) / dx).floor().clamp(0, bins - 1);
    final by = ((y - domain.yMin) / dy).floor().clamp(0, bins - 1);
    grid[by * bins + bx]++;
  }
  final scale = 1.0 / (finiteCount * dx * dy);
  return (
    fn: (x, y) {
      if (x < domain.xMin ||
          x > domain.xMax ||
          y < domain.yMin ||
          y > domain.yMax) {
        return 0.0;
      }
      final bx = ((x - domain.xMin) / dx).floor().clamp(0, bins - 1);
      final by = ((y - domain.yMin) / dy).floor().clamp(0, bins - 1);
      return grid[by * bins + bx] * scale;
    },
    isInteger: false,
  );
}

String _odeMethodLabel(String method) => switch (method) {
  'dormandPrince45' => 'Dormand-Prince 45',
  'rk4' => 'RK4',
  'bdf2' => 'BDF2',
  'radau5' => 'Radau5',
  _ => method,
};

String _f(double v) => v.toStringAsFixed(1);
