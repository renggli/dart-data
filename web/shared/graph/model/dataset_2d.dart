import 'dart:math' as math;
import 'dart:typed_data';

import '../../safe_eval.dart';
import 'axis.dart';
import 'dataset.dart';
import 'style.dart';

/// Rendering style for 1D-over-X curves and discrete series.
enum CurveRenderMode { continuous, step, stem, histogram }

/// Area fill configuration under or toward a baseline for a 2D curve.
class AreaFill {
  /// Creates an area fill specification.
  const new({this.baseline = 0.0, required this.color, this.opacity = 0.2});

  /// Horizontal baseline Y value.
  final double baseline;

  /// CSS fill color.
  final String color;

  /// Fill opacity in `[0, 1]`.
  final double opacity;
}

/// Horizontal or vertical reference rule rendered across a 2D plot.
class ReferenceLine {
  /// Creates a reference line.
  const new({
    required this.value,
    this.isVertical = false,
    this.label,
    this.color = '#94a3b8',
    this.dashed = true,
    this.width = 1.5,
    this.opacity = 1.0,
    this.yAxis = YAxisSide.left,
  });

  /// Coordinate value along X (when [isVertical]) or Y.
  final double value;

  /// Whether the line is vertical (`x = value`) instead of horizontal.
  final bool isVertical;

  /// Optional text label.
  final String? label;

  /// CSS stroke color.
  final String color;

  /// Whether the rule is dashed.
  final bool dashed;

  /// Stroke width in CSS pixels.
  final double width;

  /// Opacity in `[0, 1]`.
  final double opacity;

  /// Vertical axis this horizontal reference line is bound to.
  final YAxisSide yAxis;
}

/// Shaded horizontal or vertical reference band rendered across a 2D plot.
class ReferenceBand {
  /// Creates a reference band spanning `[min, max]`.
  const new({
    required this.min,
    required this.max,
    this.isVertical = false,
    this.label,
    this.color = '#94a3b8',
    this.opacity = 0.15,
    this.dashed = false,
    this.width = 1.0,
    this.yAxis = YAxisSide.left,
  });

  /// Lower coordinate bound along X (when [isVertical]) or Y.
  final double min;

  /// Upper coordinate bound along X (when [isVertical]) or Y.
  final double max;

  /// Whether the band spans vertically (`x in [min, max]`) instead of horizontally.
  final bool isVertical;

  /// Optional text label.
  final String? label;

  /// CSS fill and border color.
  final String color;

  /// Fill opacity in `[0, 1]`.
  final double opacity;

  /// Whether the band boundary edges are dashed.
  final bool dashed;

  /// Boundary edge stroke width in CSS pixels.
  final double width;

  /// Vertical axis this horizontal reference band is bound to.
  final YAxisSide yAxis;
}

/// Base class for all 2D datasets.
sealed class Dataset2D extends GraphDataset {
  /// Creates a 2D dataset.
  const new({
    required super.id,
    required super.label,
    super.visible = true,
    this.yAxis = YAxisSide.left,
  });

  /// Vertical axis this dataset is bound to.
  final YAxisSide yAxis;

  /// Enclosing data bounds, or `null` if no finite points exist.
  Bounds2D? get bounds;
}

/// Explicit `y = f(x)` or discrete `(x_i, y_i)` 2D dataset.
final class Function2DDataset extends Dataset2D {
  /// Creates a 2D function/series dataset.
  const new({
    required super.id,
    required super.label,
    required this.xs,
    required this.ys,
    required this.color,
    super.visible = true,
    super.yAxis = YAxisSide.left,
    this.width = 2.0,
    this.dashed = false,
    this.opacity = 1.0,
    this.mode = CurveRenderMode.continuous,
    this.fill,
    this.stroke,
    this.evaluator,
  });

  /// Sampled X coordinates.
  final List<double> xs;

  /// Sampled Y coordinates (`NaN` breaks continuous segments).
  final List<double> ys;

  /// CSS stroke/marker color.
  final String color;

  /// Stroke width in CSS pixels.
  final double width;

  /// Whether the stroke is dashed.
  final bool dashed;

  /// Stroke opacity in `[0, 1]`.
  final double opacity;

  /// Curve rendering mode.
  final CurveRenderMode mode;

  /// Optional area fill.
  final AreaFill? fill;

  /// Optional bar outline CSS color (used by [CurveRenderMode.histogram]).
  final String? stroke;

  /// Optional evaluator used to resample when the viewport bounds change.
  final double Function(double x)? evaluator;

  @override
  LegendSwatch get swatch => mode == CurveRenderMode.stem
      ? MarkerSwatch(color: color)
      : LineSwatch(color: color, dashed: dashed);

  @override
  Bounds2D? get bounds => boundsFromPoints(xs, ys, yAxis: yAxis);

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe2D) return null;
    final y = evaluateAt(probe.x);
    if (y == null || !y.isFinite) return null;
    return LegendReadout(valueText: formatGraphNumber(y));
  }

  /// Evaluates or interpolates the series at [x], or returns `null` if out of range.
  double? evaluateAt(double x) {
    if (!x.isFinite) return null;
    if (evaluator != null) {
      final y = safeEval(() => evaluator!(x));
      return y != null && y.isFinite ? y : null;
    }
    final n = math.min(xs.length, ys.length);
    if (n == 0) return null;

    if (mode == CurveRenderMode.stem) {
      var bestIdx = -1;
      var bestDist = double.infinity;
      for (var i = 0; i < n; i++) {
        if (!xs[i].isFinite || !ys[i].isFinite) continue;
        final d = (xs[i] - x).abs();
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      return bestIdx >= 0 ? ys[bestIdx] : null;
    }

    // Binary search assuming monotonic X; fall back to linear scan if needed.
    if (n >= 2 && xs.first <= xs.last) {
      if (x < xs.first || x > xs.last) return null;
      var lo = 0;
      var hi = n - 1;
      while (hi - lo > 1) {
        final mid = (lo + hi) >> 1;
        if (xs[mid] <= x) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final x0 = xs[lo];
      final x1 = xs[hi];
      final y0 = ys[lo];
      final y1 = ys[hi];
      if (!y0.isFinite || !y1.isFinite) {
        if ((x - x0).abs() <= (x1 - x).abs() && y0.isFinite) return y0;
        return y1.isFinite ? y1 : null;
      }
      if (mode == CurveRenderMode.step || mode == CurveRenderMode.histogram) {
        return y0;
      }
      final dx = x1 - x0;
      if (dx == 0) return y0;
      return y0 + (y1 - y0) * ((x - x0) / dx);
    }

    return null;
  }
}

/// Parametric 2D curve `(x(t), y(t))`.
final class Parametric2DDataset extends Dataset2D {
  /// Creates a parametric 2D curve dataset.
  const new({
    required super.id,
    required super.label,
    required this.ts,
    required this.xs,
    required this.ys,
    required this.color,
    super.visible = true,
    super.yAxis = YAxisSide.left,
    this.width = 2.0,
    this.dashed = false,
    this.opacity = 1.0,
  });

  /// Parameter values.
  final List<double> ts;

  /// Sampled X coordinates.
  final List<double> xs;

  /// Sampled Y coordinates.
  final List<double> ys;

  /// CSS stroke color.
  final String color;

  /// Stroke width in CSS pixels.
  final double width;

  /// Whether the stroke is dashed.
  final bool dashed;

  /// Stroke opacity in `[0, 1]`.
  final double opacity;

  @override
  LegendSwatch get swatch => LineSwatch(color: color, dashed: dashed);

  @override
  Bounds2D? get bounds => boundsFromPoints(xs, ys, yAxis: yAxis);

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe2D) return null;
    final n = math.min(ts.length, math.min(xs.length, ys.length));
    var bestIdx = -1;
    var bestD2 = double.infinity;
    for (var i = 0; i < n; i++) {
      final x = xs[i];
      final y = ys[i];
      if (!x.isFinite || !y.isFinite) continue;
      final dx = x - probe.x;
      final dy = y - probe.y;
      final d2 = dx * dx + dy * dy;
      if (d2 < bestD2) {
        bestD2 = d2;
        bestIdx = i;
      }
    }
    if (bestIdx < 0) return null;
    return LegendReadout(
      valueText:
          '(${formatGraphNumber(xs[bestIdx])}, ${formatGraphNumber(ys[bestIdx])})',
      detailText: 't = ${formatGraphNumber(ts[bestIdx])}',
    );
  }
}

/// Single sample of a 2D scalar or vector field.
class Field2DSample {
  /// Creates a 2D field sample.
  const new({
    required this.x,
    required this.y,
    this.u = 0.0,
    this.v = 0.0,
    this.scalar = 0.0,
  });

  /// Sample X coordinate.
  final double x;

  /// Sample Y coordinate.
  final double y;

  /// Horizontal vector component.
  final double u;

  /// Vertical vector component.
  final double v;

  /// Scalar magnitude or field value.
  final double scalar;
}

/// 2D raster/heatmap, vector field, or complex domain-coloring dataset.
final class Field2DDataset extends Dataset2D {
  /// Creates a 2D field dataset.
  const new({
    required super.id,
    required super.label,
    required this.cols,
    required this.rows,
    required this.domain,
    this.samples = const <Field2DSample>[],
    this.colormap = Colormap.viridis,
    this.color,
    this.opacity = 1.0,
    this.scale = 1.0,
    this.showVectors = false,
    this.showRaster = true,
    this.rgbaPixels,
    this.resampler,
    this.evaluator,
    super.visible = true,
    super.yAxis = YAxisSide.left,
  });

  /// Creates a lazy raster [Field2DDataset] whose pixels are populated on
  /// demand via [resampler].
  const new lazy({
    required super.id,
    required super.label,
    required this.domain,
    required this.colormap,
    this.color,
    this.opacity = 1.0,
    required this.evaluator,
    required this.resampler,
    super.visible = true,
    super.yAxis = YAxisSide.left,
  }) : cols = 0,
       rows = 0,
       samples = const <Field2DSample>[],
       scale = 1.0,
       showVectors = false,
       showRaster = true,
       rgbaPixels = null;

  /// Grid width in columns.
  final int cols;

  /// Grid height in rows.
  final int rows;

  /// Spatial domain of the field.
  final Bounds2D domain;

  /// Grid samples (length `cols * rows` when populated).
  final List<Field2DSample> samples;

  /// Colormap for scalar fields or phase coloring.
  final Colormap colormap;

  /// Optional solid CSS color override for vector arrows.
  final String? color;

  /// Layer opacity in `[0, 1]`.
  final double opacity;

  /// Arrow length scale multiplier for vector fields.
  final double scale;

  /// Whether to render vector arrows.
  final bool showVectors;

  /// Whether to render the RGBA raster underlay.
  final bool showRaster;

  /// Optional precomputed RGBA pixel buffer (`4 * cols * rows` bytes).
  final Uint8List? rgbaPixels;

  /// Optional callback to resample this field when viewport bounds or size change.
  final Field2DDataset Function(Bounds2D domain, {int? cols, int? rows})?
  resampler;

  /// Optional exact evaluator for hover readouts without storing all grid samples.
  final Field2DSample Function(double x, double y)? evaluator;

  @override
  LegendSwatch get swatch => colormap == Colormap.oklchPhase
      ? const PhaseSwatch()
      : (color != null
            ? LineSwatch(color: color!)
            : GradientSwatch(colormap: colormap));

  @override
  Bounds2D? get bounds => domain.isValid ? domain : null;

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe2D) return null;
    if (probe.x < domain.xMin ||
        probe.x > domain.xMax ||
        probe.y < domain.yMin ||
        probe.y > domain.yMax) {
      return null;
    }
    final Field2DSample s;
    if (evaluator != null) {
      s = evaluator!(probe.x, probe.y);
    } else {
      if (cols <= 0 || rows <= 0 || samples.isEmpty) return null;
      final fx = (probe.x - domain.xMin) / domain.xSpan;
      final fy = (probe.y - domain.yMin) / domain.ySpan;
      final col = (fx * (cols - 1)).round().clamp(0, cols - 1);
      final row = (fy * (rows - 1)).round().clamp(0, rows - 1);
      final idx = row * cols + col;
      if (idx < 0 || idx >= samples.length) return null;
      s = samples[idx];
    }
    if (showVectors || colormap == Colormap.oklchPhase) {
      return LegendReadout(
        valueText: '(${formatGraphNumber(s.u)}, ${formatGraphNumber(s.v)})',
        detailText: '|v| = ${formatGraphNumber(s.scalar)}',
      );
    }
    return LegendReadout(valueText: formatGraphNumber(s.scalar));
  }
}

/// 2D scatter or marker cloud supporting per-point styling.
final class Points2DDataset extends Dataset2D {
  /// Creates a 2D point cloud dataset.
  const new({
    required super.id,
    required super.label,
    required this.xs,
    required this.ys,
    required this.color,
    this.colors,
    this.colormap,
    this.colorValues,
    this.radius = 4.0,
    this.radii,
    this.opacity = 0.9,
    this.opacities,
    this.shape = PointShape.circle,
    this.stroke,
    this.labels,
    super.visible = true,
    super.yAxis = YAxisSide.left,
  });

  /// Point X coordinates.
  final List<double> xs;

  /// Point Y coordinates.
  final List<double> ys;

  /// Default CSS fill color (and legend swatch fallback).
  final String color;

  /// Optional per-point CSS fill color overrides.
  final List<String>? colors;

  /// Optional colormap used when [colorValues] is provided.
  final Colormap? colormap;

  /// Optional per-point numeric values mapped through [colormap].
  final List<double>? colorValues;

  /// Default point radius in CSS pixels.
  final double radius;

  /// Optional per-point radius overrides in CSS pixels.
  final List<double>? radii;

  /// Default point opacity in `[0, 1]`.
  final double opacity;

  /// Optional per-point opacity overrides in `[0, 1]`.
  final List<double>? opacities;

  /// Marker glyph shape.
  final PointShape shape;

  /// Optional CSS outline stroke color.
  final String? stroke;

  /// Optional per-point annotation labels.
  final List<String?>? labels;

  /// Resolves the CSS fill color for point index [i].
  String colorAt(int i, {({double min, double span})? valueRange}) {
    if (colors != null && i < colors!.length) return colors![i];
    if (colormap != null && colorValues != null && i < colorValues!.length) {
      final range = valueRange ?? finiteValueRange(colorValues);
      if (range != null && colorValues![i].isFinite) {
        final t = ((colorValues![i] - range.min) / range.span).clamp(0.0, 1.0);
        return colormap!.sampleCss(t);
      }
    }
    return color;
  }

  /// Resolves the radius in CSS pixels for point index [i].
  double radiusAt(int i) =>
      (radii != null && i < radii!.length && radii![i].isFinite)
      ? math.max(0.5, radii![i])
      : radius;

  /// Resolves the opacity in `[0, 1]` for point index [i].
  double opacityAt(int i) =>
      (opacities != null && i < opacities!.length && opacities![i].isFinite)
      ? opacities![i].clamp(0.0, 1.0)
      : opacity;

  @override
  LegendSwatch get swatch => colormap != null && colorValues != null
      ? GradientSwatch(colormap: colormap!)
      : MarkerSwatch(color: color);

  @override
  Bounds2D? get bounds => boundsFromPoints(xs, ys, yAxis: yAxis);

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe2D) return null;
    final n = math.min(xs.length, ys.length);
    var bestIdx = -1;
    var bestD2 = double.infinity;
    for (var i = 0; i < n; i++) {
      final x = xs[i];
      final y = ys[i];
      if (!x.isFinite || !y.isFinite) continue;
      final dx = x - probe.x;
      final dy = y - probe.y;
      final d2 = dx * dx + dy * dy;
      if (d2 < bestD2) {
        bestD2 = d2;
        bestIdx = i;
      }
    }
    if (bestIdx < 0) return null;
    final details = <String>[];
    if (labels != null &&
        bestIdx < labels!.length &&
        labels![bestIdx] != null) {
      details.add(labels![bestIdx]!);
    }
    if (colorValues != null &&
        bestIdx < colorValues!.length &&
        colorValues![bestIdx].isFinite) {
      details.add('c = ${formatGraphNumber(colorValues![bestIdx])}');
    }
    return LegendReadout(
      valueText:
          '(${formatGraphNumber(xs[bestIdx])}, ${formatGraphNumber(ys[bestIdx])})',
      detailText: details.isEmpty ? null : details.join(', '),
    );
  }
}

/// Closed 2D polygon primitive (e.g. rectangle/box or circle).
final class Shape2DDataset extends Dataset2D {
  /// Creates a closed 2D shape dataset.
  const new({
    required super.id,
    required super.label,
    required this.xs,
    required this.ys,
    required this.color,
    this.fill = true,
    this.fillOpacity = 0.2,
    this.stroke,
    this.width = 2.0,
    this.dashed = false,
    this.opacity = 1.0,
    super.visible = true,
    super.yAxis = YAxisSide.left,
  });

  /// Ordered polygon vertex X coordinates.
  final List<double> xs;

  /// Ordered polygon vertex Y coordinates.
  final List<double> ys;

  /// CSS fill/default stroke color.
  final String color;

  /// Whether the interior is filled.
  final bool fill;

  /// Fill opacity in `[0, 1]`.
  final double fillOpacity;

  /// Optional outline stroke color (defaults to [color]).
  final String? stroke;

  /// Outline stroke width in CSS pixels.
  final double width;

  /// Whether the outline is dashed.
  final bool dashed;

  /// Stroke opacity in `[0, 1]`.
  final double opacity;

  @override
  LegendSwatch get swatch => LineSwatch(color: stroke ?? color, dashed: dashed);

  @override
  Bounds2D? get bounds => boundsFromPoints(xs, ys, yAxis: yAxis);

  @override
  LegendReadout? readout(GraphProbe? probe) => null;
}

/// Complete 2D scene specification passed to `Renderer2D` and `GraphWidget`.
class Scene2D {
  /// Creates a 2D scene.
  const new({
    required this.datasets,
    this.xAxis = const AxisConfig(),
    this.yAxis = const AxisConfig(),
    this.y2Axis,
    this.initialBounds,
    this.equalAspect = false,
    this.showGrid = true,
    this.references = const <ReferenceLine>[],
    this.bands = const <ReferenceBand>[],
  });

  /// Ordered datasets to display.
  final List<Dataset2D> datasets;

  /// Horizontal axis configuration.
  final AxisConfig xAxis;

  /// Primary vertical axis configuration.
  final AxisConfig yAxis;

  /// Optional secondary vertical axis configuration.
  final AxisConfig? y2Axis;

  /// Optional explicit initial viewport bounds.
  final Bounds2D? initialBounds;

  /// Whether X and Y scales should preserve 1:1 aspect ratio.
  final bool equalAspect;

  /// Whether background grid lines are rendered.
  final bool showGrid;

  /// Scene-level reference lines independent of dataset visibility.
  final List<ReferenceLine> references;

  /// Scene-level shaded reference bands independent of dataset visibility.
  final List<ReferenceBand> bands;

  /// Computes effective data bounds from [initialBounds] and visible datasets.
  Bounds2D? computeBounds() {
    if (initialBounds != null && initialBounds!.isValid) {
      return initialBounds;
    }
    final visible = datasets.where((d) => d.visible).toList(growable: false);
    if (visible.isEmpty) return null;

    final leftBounds = Bounds2D.union(
      visible.where((d) => d.yAxis == YAxisSide.left).map((d) => d.bounds),
    );
    final rightBounds = Bounds2D.union(
      visible.where((d) => d.yAxis == YAxisSide.right).map((d) => d.bounds),
    );

    final xMin =
        xAxis.min ?? leftBounds?.xMin ?? rightBounds?.xMin ?? double.nan;
    final xMax =
        xAxis.max ?? leftBounds?.xMax ?? rightBounds?.xMax ?? double.nan;
    final yMin = yAxis.min ?? leftBounds?.yMin ?? 0.0;
    final yMax = yAxis.max ?? leftBounds?.yMax ?? 1.0;

    if (!xMin.isFinite || !xMax.isFinite || !yMin.isFinite || !yMax.isFinite) {
      return null;
    }

    return Bounds2D(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
      y2Min: y2Axis?.min ?? rightBounds?.y2Min,
      y2Max: y2Axis?.max ?? rightBounds?.y2Max,
    );
  }
}

/// Computes enclosing [Bounds2D] from finite `(xs[i], ys[i])` pairs,
/// expanding degenerate zero-span axes by `±0.5` and mapping to secondary Y
/// bounds when [yAxis] is [YAxisSide.right].
Bounds2D? boundsFromPoints(
  List<double> xs,
  List<double> ys, {
  YAxisSide yAxis = YAxisSide.left,
}) {
  final n = math.min(xs.length, ys.length);
  var xMin = double.infinity;
  var xMax = double.negativeInfinity;
  var yMin = double.infinity;
  var yMax = double.negativeInfinity;
  var count = 0;

  for (var i = 0; i < n; i++) {
    final x = xs[i];
    final y = ys[i];
    if (!x.isFinite || !y.isFinite) continue;
    count++;
    if (x < xMin) xMin = x;
    if (x > xMax) xMax = x;
    if (y < yMin) yMin = y;
    if (y > yMax) yMax = y;
  }
  if (count == 0) return null;
  if (xMin == xMax) {
    xMin -= 0.5;
    xMax += 0.5;
  }
  if (yMin == yMax) {
    yMin -= 0.5;
    yMax += 0.5;
  }
  if (yAxis == YAxisSide.right) {
    return Bounds2D(
      xMin: xMin,
      xMax: xMax,
      yMin: 0.0,
      yMax: 1.0,
      y2Min: yMin,
      y2Max: yMax,
    );
  }
  return Bounds2D(xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax);
}
