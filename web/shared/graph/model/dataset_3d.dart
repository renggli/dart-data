import 'dart:math' as math;
import 'dart:typed_data';

import 'axis.dart';
import 'dataset.dart';
import 'style.dart';

/// Base class for all 3D datasets.
sealed class Dataset3D extends GraphDataset {
  /// Creates a 3D dataset.
  const new({required super.id, required super.label, super.visible = true});

  /// Whether this dataset contributes to automatic scene bounds.
  bool get contributesToBounds => true;

  /// Enclosing 3D data bounds, or `null` if no finite geometry exists.
  Bounds3D? get bounds;
}

/// 3D heightfield surface `z = f(x, y)` on a rectilinear `(nx, ny)` grid.
final class Surface3DDataset extends Dataset3D {
  /// Creates a 3D surface dataset.
  const new({
    required super.id,
    required super.label,
    required this.nx,
    required this.ny,
    required this.xs,
    required this.ys,
    required this.zs,
    this.colormap = Colormap.viridis,
    this.solidColor,
    this.opacity = 1.0,
    this.wireframe = false,
    super.visible = true,
  });

  /// Grid count along X.
  final int nx;

  /// Grid count along Y.
  final int ny;

  /// X coordinates of length [nx].
  final List<double> xs;

  /// Y coordinates of length [ny].
  final List<double> ys;

  /// Row-major height values (`iy * nx + ix`) of length `nx * ny`.
  final List<double> zs;

  /// Height-based colormap.
  final Colormap colormap;

  /// Optional solid CSS color override.
  final String? solidColor;

  /// Surface opacity in `[0, 1]`.
  final double opacity;

  /// Whether to overlay a wireframe grid.
  final bool wireframe;

  @override
  LegendSwatch get swatch => solidColor != null
      ? LineSwatch(color: solidColor!)
      : GradientSwatch(colormap: colormap);

  @override
  Bounds3D? get bounds {
    if (nx <= 0 || ny <= 0 || xs.length < nx || ys.length < ny) return null;
    final xRange = _finiteRange(xs, nx);
    final yRange = _finiteRange(ys, ny);
    final zRange = _finiteRange(zs, math.min(nx * ny, zs.length));
    if (xRange == null || yRange == null || zRange == null) return null;
    return Bounds3D.padded(
      xMin: xRange.min,
      xMax: xRange.max,
      yMin: yRange.min,
      yMax: yRange.max,
      zMin: zRange.min,
      zMax: zRange.max,
    );
  }

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe3D || nx <= 0 || ny <= 0 || zs.isEmpty) return null;
    final b = bounds;
    if (b == null) return null;
    if (probe.x < b.xMin ||
        probe.x > b.xMax ||
        probe.y < b.yMin ||
        probe.y > b.yMax) {
      return null;
    }
    final ix = (((probe.x - b.xMin) / b.xSpan) * (nx - 1)).round().clamp(
      0,
      nx - 1,
    );
    final iy = (((probe.y - b.yMin) / b.ySpan) * (ny - 1)).round().clamp(
      0,
      ny - 1,
    );
    final idx = iy * nx + ix;
    if (idx < 0 || idx >= zs.length) return null;
    final z = zs[idx];
    if (!z.isFinite) return null;
    return LegendReadout(valueText: 'z = ${formatGraphNumber(z)}');
  }
}

/// Single sample in a 3D vector field.
class Field3DSample {
  /// Creates a 3D vector field sample.
  const new({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
  });

  /// Origin X coordinate.
  final double x;

  /// Origin Y coordinate.
  final double y;

  /// Origin Z coordinate.
  final double z;

  /// Vector X component.
  final double vx;

  /// Vector Y component.
  final double vy;

  /// Vector Z component.
  final double vz;

  /// Euclidean vector magnitude.
  double get magnitude => math.sqrt(vx * vx + vy * vy + vz * vz);
}

/// 3D vector field rendered as instanced arrows colored by magnitude.
final class VectorField3DDataset extends Dataset3D {
  /// Creates a 3D vector field dataset.
  const new({
    required super.id,
    required super.label,
    required this.samples,
    this.colormap = Colormap.plasma,
    this.color,
    this.opacity = 1.0,
    this.scale = 1.0,
    super.visible = true,
  });

  /// Vector field samples.
  final List<Field3DSample> samples;

  /// Colormap mapped to vector magnitude.
  final Colormap colormap;

  /// Optional solid CSS color override.
  final String? color;

  /// Arrow opacity in `[0, 1]`.
  final double opacity;

  /// Arrow length scale multiplier.
  final double scale;

  @override
  LegendSwatch get swatch => color != null
      ? LineSwatch(color: color!)
      : GradientSwatch(colormap: colormap);

  @override
  Bounds3D? get bounds {
    var xMin = double.infinity;
    var xMax = double.negativeInfinity;
    var yMin = double.infinity;
    var yMax = double.negativeInfinity;
    var zMin = double.infinity;
    var zMax = double.negativeInfinity;
    var finiteCount = 0;
    for (final s in samples) {
      if (!s.x.isFinite || !s.y.isFinite || !s.z.isFinite) continue;
      finiteCount++;
      if (s.x < xMin) xMin = s.x;
      if (s.x > xMax) xMax = s.x;
      if (s.y < yMin) yMin = s.y;
      if (s.y > yMax) yMax = s.y;
      if (s.z < zMin) zMin = s.z;
      if (s.z > zMax) zMax = s.z;
    }
    if (finiteCount == 0) return null;
    return Bounds3D.padded(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
      zMin: zMin,
      zMax: zMax,
    );
  }

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe3D || samples.isEmpty) return null;
    Field3DSample? best;
    var bestD2 = double.infinity;
    for (final s in samples) {
      final dx = s.x - probe.x;
      final dy = s.y - probe.y;
      final dz = s.z - probe.z;
      final d2 = dx * dx + dy * dy + dz * dz;
      if (d2 < bestD2) {
        bestD2 = d2;
        best = s;
      }
    }
    if (best == null) return null;
    return LegendReadout(
      valueText:
          '(${formatGraphNumber(best.vx)}, ${formatGraphNumber(best.vy)}, ${formatGraphNumber(best.vz)})',
      detailText: '|v| = ${formatGraphNumber(best.magnitude)}',
    );
  }
}

/// Indexed 3D triangle mesh for parametric surfaces, spheres, boxes, planes,
/// 3D histograms, and phase-colored complex landscapes.
final class Mesh3DDataset extends Dataset3D {
  /// Creates a 3D indexed triangle mesh dataset.
  const new({
    required super.id,
    required super.label,
    required this.positions,
    required this.normals,
    required this.colors,
    required this.indices,
    required this.swatch,
    this.wireframePositions,
    this.wireframeColor,
    this.opacity = 1.0,
    this.contributesToBounds = true,
    this.probeLabel,
    super.visible = true,
  });

  /// Packed vertex world positions (`3 * vertexCount`).
  final Float32List positions;

  /// Packed vertex world normals (`3 * vertexCount`).
  final Float32List normals;

  /// Packed vertex RGB colors in `[0, 1]` (`3 * vertexCount`).
  final Float32List colors;

  /// Triangle vertex indices (`3 * triangleCount`).
  final Uint32List indices;

  /// Optional line-segment endpoint pairs (`6 * edgeCount`) for wireframe overlay.
  final Float32List? wireframePositions;

  /// Optional CSS color for [wireframePositions].
  final String? wireframeColor;

  /// Mesh opacity in `[0, 1]`.
  final double opacity;

  @override
  final LegendSwatch swatch;

  @override
  final bool contributesToBounds;

  /// Optional label shown on probe readout when hovering near this mesh.
  final String? probeLabel;

  @override
  Bounds3D? get bounds {
    var xMin = double.infinity;
    var xMax = double.negativeInfinity;
    var yMin = double.infinity;
    var yMax = double.negativeInfinity;
    var zMin = double.infinity;
    var zMax = double.negativeInfinity;
    var count = 0;
    for (var i = 0; i + 2 < positions.length; i += 3) {
      final x = positions[i];
      final y = positions[i + 1];
      final z = positions[i + 2];
      if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
      count++;
      if (x < xMin) xMin = x;
      if (x > xMax) xMax = x;
      if (y < yMin) yMin = y;
      if (y > yMax) yMax = y;
      if (z < zMin) zMin = z;
      if (z > zMax) zMax = z;
    }
    if (count == 0) return null;
    return Bounds3D.padded(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
      zMin: zMin,
      zMax: zMax,
    );
  }

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe3D || positions.length < 3) return null;
    var bestIdx = -1;
    var bestD2 = double.infinity;
    for (var i = 0; i + 2 < positions.length; i += 3) {
      final dx = positions[i] - probe.x;
      final dy = positions[i + 1] - probe.y;
      final dz = positions[i + 2] - probe.z;
      final d2 = dx * dx + dy * dy + dz * dz;
      if (d2 < bestD2) {
        bestD2 = d2;
        bestIdx = i;
      }
    }
    if (bestIdx < 0) return null;
    return LegendReadout(
      valueText:
          '(${formatGraphNumber(positions[bestIdx])}, ${formatGraphNumber(positions[bestIdx + 1])}, ${formatGraphNumber(positions[bestIdx + 2])})',
      detailText: probeLabel,
    );
  }
}

/// 3D polyline dataset for parametric space curves and 3D ODE trajectories.
final class Curve3DDataset extends Dataset3D {
  /// Creates a 3D curve dataset.
  const new({
    required super.id,
    required super.label,
    required this.xs,
    required this.ys,
    required this.zs,
    required this.color,
    this.ts,
    this.width = 2.0,
    this.dashed = false,
    this.opacity = 1.0,
    super.visible = true,
  });

  /// Sampled X coordinates (`NaN` breaks segments).
  final List<double> xs;

  /// Sampled Y coordinates.
  final List<double> ys;

  /// Sampled Z coordinates.
  final List<double> zs;

  /// Optional parameter values matching each vertex.
  final List<double>? ts;

  /// CSS stroke color.
  final String color;

  /// Stroke width in CSS pixels (used by SVG export).
  final double width;

  /// Whether the stroke is dashed (used by SVG export).
  final bool dashed;

  /// Line opacity in `[0, 1]`.
  final double opacity;

  @override
  LegendSwatch get swatch => LineSwatch(color: color, dashed: dashed);

  @override
  Bounds3D? get bounds => _boundsFromCoords3D(xs, ys, zs);

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe3D) return null;
    final n = math.min(xs.length, math.min(ys.length, zs.length));
    var bestIdx = -1;
    var bestD2 = double.infinity;
    for (var i = 0; i < n; i++) {
      final x = xs[i];
      final y = ys[i];
      final z = zs[i];
      if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
      final dx = x - probe.x;
      final dy = y - probe.y;
      final dz = z - probe.z;
      final d2 = dx * dx + dy * dy + dz * dz;
      if (d2 < bestD2) {
        bestD2 = d2;
        bestIdx = i;
      }
    }
    if (bestIdx < 0) return null;
    final detail = (ts != null && bestIdx < ts!.length && ts![bestIdx].isFinite)
        ? 't = ${formatGraphNumber(ts![bestIdx])}'
        : null;
    return LegendReadout(
      valueText:
          '(${formatGraphNumber(xs[bestIdx])}, ${formatGraphNumber(ys[bestIdx])}, ${formatGraphNumber(zs[bestIdx])})',
      detailText: detail,
    );
  }
}

/// 3D scatter or marker cloud supporting per-point styling.
final class Points3DDataset extends Dataset3D {
  /// Creates a 3D point cloud dataset.
  const new({
    required super.id,
    required super.label,
    required this.xs,
    required this.ys,
    required this.zs,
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
  });

  /// Point X coordinates.
  final List<double> xs;

  /// Point Y coordinates.
  final List<double> ys;

  /// Point Z coordinates.
  final List<double> zs;

  /// Default CSS fill color.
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
  Bounds3D? get bounds => _boundsFromCoords3D(xs, ys, zs);

  @override
  LegendReadout? readout(GraphProbe? probe) {
    if (probe is! Probe3D) return null;
    final n = math.min(xs.length, math.min(ys.length, zs.length));
    var bestIdx = -1;
    var bestD2 = double.infinity;
    for (var i = 0; i < n; i++) {
      final x = xs[i];
      final y = ys[i];
      final z = zs[i];
      if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
      final dx = x - probe.x;
      final dy = y - probe.y;
      final dz = z - probe.z;
      final d2 = dx * dx + dy * dy + dz * dz;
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
          '(${formatGraphNumber(xs[bestIdx])}, ${formatGraphNumber(ys[bestIdx])}, ${formatGraphNumber(zs[bestIdx])})',
      detailText: details.isEmpty ? null : details.join(', '),
    );
  }
}

/// Complete 3D scene specification passed to `Renderer3D` and `GraphWidget`.
class Scene3D {
  /// Creates a 3D scene.
  const new({
    required this.datasets,
    this.xAxis = const AxisConfig(label: 'x'),
    this.yAxis = const AxisConfig(label: 'y'),
    this.zAxis = const AxisConfig(label: 'z'),
    this.initialBounds,
    this.equalAspect = false,
  });

  /// Ordered 3D datasets to display.
  final List<Dataset3D> datasets;

  /// X axis configuration.
  final AxisConfig xAxis;

  /// Y axis configuration.
  final AxisConfig yAxis;

  /// Z axis configuration.
  final AxisConfig zAxis;

  /// Optional explicit initial bounding box.
  final Bounds3D? initialBounds;

  /// Whether X, Y, and Z axes share a uniform world-to-view scale.
  final bool equalAspect;

  /// Computes effective 3D bounds from [initialBounds], per-axis explicit
  /// limits on [xAxis]/[yAxis]/[zAxis], and visible datasets, excluding
  /// datasets with `contributesToBounds == false` unless no bounded dataset is
  /// visible.
  Bounds3D? computeBounds() {
    if (initialBounds != null && initialBounds!.isValid) {
      return initialBounds;
    }
    final bounded = Bounds3D.union(
      datasets
          .where((d) => d.visible && d.contributesToBounds)
          .map((d) => d.bounds),
    );
    final base =
        bounded ??
        Bounds3D.union(datasets.where((d) => d.visible).map((d) => d.bounds));
    final hasAxisOverride =
        xAxis.min != null ||
        xAxis.max != null ||
        yAxis.min != null ||
        yAxis.max != null ||
        zAxis.min != null ||
        zAxis.max != null;
    if (!hasAxisOverride) return base;
    if (base == null &&
        (xAxis.min == null ||
            xAxis.max == null ||
            yAxis.min == null ||
            yAxis.max == null ||
            zAxis.min == null ||
            zAxis.max == null)) {
      return null;
    }
    final xMin = xAxis.min ?? base!.xMin;
    final xMax = xAxis.max ?? base!.xMax;
    final yMin = yAxis.min ?? base!.yMin;
    final yMax = yAxis.max ?? base!.yMax;
    final zMin = zAxis.min ?? base!.zMin;
    final zMax = zAxis.max ?? base!.zMax;
    return Bounds3D.padded(
      xMin: math.min(xMin, xMax),
      xMax: math.max(xMin, xMax),
      yMin: math.min(yMin, yMax),
      yMax: math.max(yMin, yMax),
      zMin: math.min(zMin, zMax),
      zMax: math.max(zMin, zMax),
    );
  }
}

/// Sorts visible triangle indices back-to-front along the camera view-forward
/// unit vector `(fwdX, fwdY, fwdZ)` (descending `centroid · forward`) and writes
/// the resulting vertex index triplets into [outIndices].
///
/// Returns the number of vertex indices written (`3 * visibleTriangleCount`).
int sortTrianglesBackToFront({
  required Uint32List triIndices,
  required Float32List triCentroids,
  required Uint16List triDsIdx,
  required List<bool> dsVisible,
  required double fwdX,
  required double fwdY,
  required double fwdZ,
  required Float32List scratchDepths,
  required List<int> scratchOrder,
  required Uint32List outIndices,
}) {
  final triCount = triDsIdx.length;
  scratchOrder.clear();
  for (var t = 0; t < triCount; t++) {
    if (!dsVisible[triDsIdx[t]]) continue;
    final cb = t * 3;
    scratchDepths[t] =
        triCentroids[cb] * fwdX +
        triCentroids[cb + 1] * fwdY +
        triCentroids[cb + 2] * fwdZ;
    scratchOrder.add(t);
  }
  scratchOrder.sort((a, b) {
    final cmp = scratchDepths[b].compareTo(scratchDepths[a]);
    return cmp != 0 ? cmp : a.compareTo(b);
  });
  var outPos = 0;
  for (var i = 0; i < scratchOrder.length; i++) {
    final ib = scratchOrder[i] * 3;
    outIndices[outPos++] = triIndices[ib];
    outIndices[outPos++] = triIndices[ib + 1];
    outIndices[outPos++] = triIndices[ib + 2];
  }
  return outPos;
}

Bounds3D? _boundsFromCoords3D(
  List<double> xs,
  List<double> ys,
  List<double> zs,
) {
  final n = math.min(xs.length, math.min(ys.length, zs.length));
  var xMin = double.infinity;
  var xMax = double.negativeInfinity;
  var yMin = double.infinity;
  var yMax = double.negativeInfinity;
  var zMin = double.infinity;
  var zMax = double.negativeInfinity;
  var count = 0;
  for (var i = 0; i < n; i++) {
    final x = xs[i];
    final y = ys[i];
    final z = zs[i];
    if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
    count++;
    if (x < xMin) xMin = x;
    if (x > xMax) xMax = x;
    if (y < yMin) yMin = y;
    if (y > yMax) yMax = y;
    if (z < zMin) zMin = z;
    if (z > zMax) zMax = z;
  }
  if (count == 0) return null;
  return Bounds3D.padded(
    xMin: xMin,
    xMax: xMax,
    yMin: yMin,
    yMax: yMax,
    zMin: zMin,
    zMax: zMax,
  );
}

({double min, double max})? _finiteRange(List<double> values, int count) {
  var lo = double.infinity;
  var hi = double.negativeInfinity;
  for (var i = 0; i < count; i++) {
    final v = values[i];
    if (!v.isFinite) continue;
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  return lo.isFinite ? (min: lo, max: hi) : null;
}
