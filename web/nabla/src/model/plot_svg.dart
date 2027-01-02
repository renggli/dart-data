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

/// Reconstructs a [Scene3D] for a 3D [PlotValue], or returns `null` for 2D plots.
Scene3D? buildPlotScene3D(PlotValue plot, {int? maxGrid}) {
  if (!plot.is3d) return null;
  final datasets = <Dataset3D>[];
  final planeLayers = <(String id, PlanePlotLayer layer)>[];
  final xMin = plot.minX;
  final xMax = plot.maxX;
  final yMin = plot.minY ?? -3.0;
  final yMax = plot.maxY ?? 3.0;
  final zMin = plot.minZ ?? -3.0;
  final zMax = plot.maxZ ?? 3.0;

  var colorIdx = 0;
  String nextColor([String? override]) {
    if (override != null && override.isNotEmpty) return override;
    return defaultGraphPalette[colorIdx++ % defaultGraphPalette.length];
  }

  for (var i = 0; i < plot.layers.length; i++) {
    final layer = plot.layers[i];
    final id = 'l$i';
    switch (layer) {
      case SurfacePlotLayer():
        final grid = math.min(layer.grid.clamp(12, 128), maxGrid ?? 128);
        if (layer.distribution != null) {
          final field = buildMultivariateDistributionField(
            layer.distribution!,
            xRange: (start: layer.minX ?? xMin, end: layer.maxX ?? xMax),
            yRange: (start: layer.minY ?? yMin, end: layer.maxY ?? yMax),
          );
          datasets.add(
            sampleSurface3D(
              id: id,
              label: layer.label ?? layer.distribution!.displayName,
              fn: field.fn,
              xMin: field.minX,
              xMax: field.maxX,
              yMin: field.minY,
              yMax: field.maxY,
              nx: grid,
              ny: grid,
              colormap: Colormap.parse(layer.colormap),
              solidColor: layer.color,
              opacity: layer.opacity,
              wireframe: layer.wireframe,
              visible: layer.visible,
            ),
          );
        } else if (layer.expr != null) {
          final xVar = layer.xVariable ?? plot.variable;
          final yVar =
              layer.yVariable ??
              plot.yVariable ??
              layer.expr!.freeVariables.firstWhere(
                (v) => v != xVar,
                orElse: () => 'y',
              );
          final fn = layer.expr!.toVectorFunction([xVar, yVar]);
          datasets.add(
            sampleSurface3D(
              id: id,
              label: layer.label ?? layer.expr.toString(),
              fn: (x, y) => fn(Vector.fromList([x, y])),
              xMin: layer.minX ?? xMin,
              xMax: layer.maxX ?? xMax,
              yMin: layer.minY ?? yMin,
              yMax: layer.maxY ?? yMax,
              nx: grid,
              ny: grid,
              colormap: Colormap.parse(layer.colormap),
              solidColor: layer.color,
              opacity: layer.opacity,
              wireframe: layer.wireframe,
              visible: layer.visible,
            ),
          );
        }
      case ParametricPlotLayer()
          when layer.is3d && layer.expressions.length >= 3:
        if (layer.isSurface) {
          final uVar = layer.variables[0];
          final vVar = layer.variables[1];
          final fx = layer.expressions[0].toVectorFunction([uVar, vVar]);
          final fy = layer.expressions[1].toVectorFunction([uVar, vVar]);
          final fz = layer.expressions[2].toVectorFunction([uVar, vVar]);
          final g = math.min(layer.grid.clamp(8, 96), maxGrid ?? 96);
          datasets.add(
            sampleParametricSurface3D(
              id: id,
              label:
                  layer.label ??
                  '(${layer.expressions[0]}, ${layer.expressions[1]}, ${layer.expressions[2]})',
              fn: (u, v) => (
                x: fx(Vector.fromList([u, v])),
                y: fy(Vector.fromList([u, v])),
                z: fz(Vector.fromList([u, v])),
              ),
              uMin: layer.rangeMins[0],
              uMax: layer.rangeMaxs[0],
              vMin: layer.rangeMins[1],
              vMax: layer.rangeMaxs[1],
              nu: g,
              nv: g,
              colormap: Colormap.parse(layer.colormap),
              solidColor: layer.color,
              opacity: layer.opacity,
              wireframe: layer.wireframe,
              visible: layer.visible,
            ),
          );
        } else {
          final tVar = layer.variables.first;
          final fx = layer.expressions[0].toFunction1D(tVar);
          final fy = layer.expressions[1].toFunction1D(tVar);
          final fz = layer.expressions[2].toFunction1D(tVar);
          datasets.add(
            sampleParametricCurve3D(
              id: id,
              label:
                  layer.label ??
                  '(${layer.expressions[0]}, ${layer.expressions[1]}, ${layer.expressions[2]})',
              fn: (t) => (x: fx(t), y: fy(t), z: fz(t)),
              tMin: layer.rangeMins.first,
              tMax: layer.rangeMaxs.first,
              color: nextColor(layer.color),
              width: layer.width,
              dashed: layer.dashed,
              opacity: layer.opacity,
              visible: layer.visible,
            ),
          );
        }
      case PolarPlotLayer() when layer.is3d && layer.variables.length >= 2:
        final uVar = layer.variables[0];
        final vVar = layer.variables[1];
        final rFn = layer.radius.toVectorFunction([uVar, vVar]);
        final g = math.min(layer.grid.clamp(12, 96), maxGrid ?? 96);
        datasets.add(
          samplePolar3D(
            id: id,
            label: layer.label ?? layer.radius.toString(),
            fn: (u, v) => rFn(Vector.fromList([u, v])),
            uMin: layer.rangeMins[0],
            uMax: layer.rangeMaxs[0],
            vMin: layer.rangeMins[1],
            vMax: layer.rangeMaxs[1],
            spherical: layer.spherical,
            nu: g,
            nv: g,
            colormap: Colormap.parse(layer.colormap),
            solidColor: layer.color,
            opacity: layer.opacity,
            wireframe: layer.wireframe,
            visible: layer.visible,
          ),
        );
      case ComplexPlotLayer() when layer.is3d:
        final fn = layer.expr.toComplexFunction1D(layer.variable);
        final g = math.min(layer.grid.clamp(12, 128), maxGrid ?? 128);
        datasets.add(
          sampleComplexLandscape3D(
            id: id,
            label: layer.label ?? '|${layer.expr}|',
            fn: (x, y) {
              final w = fn(Complex(x, y));
              return (re: w.a.toDouble(), im: w.b.toDouble());
            },
            xMin: layer.minX ?? xMin,
            xMax: layer.maxX ?? xMax,
            yMin: layer.minY ?? yMin,
            yMax: layer.maxY ?? yMax,
            grid: g,
            maxHeight: layer.maxHeight,
            opacity: layer.opacity,
            wireframe: layer.wireframe,
            visible: layer.visible,
          ),
        );
      case VectorFieldPlotLayer()
          when layer.is3d && layer.expressions.length >= 3:
        final xVar = layer.variables.isNotEmpty ? layer.variables[0] : 'x';
        final yVar = layer.variables.length > 1 ? layer.variables[1] : 'y';
        final zVar = layer.variables.length > 2 ? layer.variables[2] : 'z';
        final vxFn = layer.expressions[0].toVectorFunction([xVar, yVar, zVar]);
        final vyFn = layer.expressions[1].toVectorFunction([xVar, yVar, zVar]);
        final vzFn = layer.expressions[2].toVectorFunction([xVar, yVar, zVar]);
        final g = math.min(layer.grid.clamp(3, 10), maxGrid ?? 10);
        datasets.add(
          sampleVectorField3D(
            id: id,
            label:
                layer.label ??
                '(${layer.expressions[0]}, ${layer.expressions[1]}, ${layer.expressions[2]})',
            fn: (x, y, z) => (
              vx: vxFn(Vector.fromList([x, y, z])),
              vy: vyFn(Vector.fromList([x, y, z])),
              vz: vzFn(Vector.fromList([x, y, z])),
            ),
            xMin: layer.minX ?? xMin,
            xMax: layer.maxX ?? xMax,
            yMin: layer.minY ?? yMin,
            yMax: layer.maxY ?? yMax,
            zMin: layer.minZ ?? zMin,
            zMax: layer.maxZ ?? zMax,
            nx: g,
            ny: g,
            nz: g,
            colormap: Colormap.parse(layer.colormap, fallback: Colormap.plasma),
            color: layer.color,
            opacity: layer.opacity,
            scale: layer.scale,
            visible: layer.visible,
          ),
        );
      case ScatterPlotLayer() when layer.is3d && layer.zs != null:
        datasets.add(
          Points3DDataset(
            id: id,
            label: layer.label ?? 'Points ${i + 1}',
            xs: layer.xs,
            ys: layer.ys,
            zs: layer.zs!,
            color: nextColor(layer.color),
            colors: layer.colors,
            colormap: layer.colormap != null
                ? Colormap.parse(layer.colormap)
                : null,
            colorValues: layer.colorValues,
            radius: layer.size,
            radii: layer.sizes,
            opacity: layer.opacity,
            opacities: layer.opacities,
            shape: PointShape.parse(layer.shape),
            stroke: layer.stroke,
            labels: layer.labels,
            visible: layer.visible,
          ),
        );
      case LinePlotLayer() when layer.is3d && layer.zs != null:
        datasets.add(
          Curve3DDataset(
            id: id,
            label: layer.label ?? 'Line ${i + 1}',
            xs: layer.xs,
            ys: layer.ys,
            zs: layer.zs!,
            color: nextColor(layer.color),
            width: layer.width,
            dashed: layer.dashed,
            opacity: layer.opacity,
            visible: layer.visible,
          ),
        );
      case OdePlotLayer() when layer.is3d && layer.zs != null:
        datasets.add(
          Curve3DDataset(
            id: id,
            label: layer.label ?? 'ODE (${_odeMethodLabel(layer.method)})',
            xs: layer.xs,
            ys: layer.ys,
            zs: layer.zs!,
            ts: layer.ts,
            color: nextColor(layer.color),
            width: layer.width,
            dashed: layer.dashed,
            opacity: layer.opacity,
            visible: layer.visible,
          ),
        );
      case HistogramPlotLayer() when layer.is3d && layer.ys != null:
        datasets.add(
          buildHistogram3DMesh(
            id: id,
            label:
                layer.label ?? (layer.density ? 'Density 3D' : 'Histogram 3D'),
            xs: layer.xs,
            ys: layer.ys!,
            bins: layer.bins,
            density: layer.density,
            colormap: Colormap.parse(layer.colormap),
            solidColor: layer.color,
            opacity: layer.opacity,
            visible: layer.visible,
          ),
        );
      case BoxPlotLayer():
        datasets.add(
          buildBoxMesh3D(
            id: id,
            label: layer.label ?? 'Box',
            xMin: layer.xMin,
            xMax: layer.xMax,
            yMin: layer.yMin,
            yMax: layer.yMax,
            zMin: layer.zMin,
            zMax: layer.zMax,
            color: nextColor(layer.color),
            opacity: layer.opacity,
            wireframe: layer.wireframe,
            visible: layer.visible,
          ),
        );
      case SpherePlotLayer():
        datasets.add(
          buildSphereMesh3D(
            id: id,
            label: layer.label ?? 'Sphere',
            cx: layer.cx,
            cy: layer.cy,
            cz: layer.cz,
            radius: layer.radius,
            color: nextColor(layer.color),
            segments: layer.segments,
            opacity: layer.opacity,
            wireframe: layer.wireframe,
            visible: layer.visible,
          ),
        );
      case PlanePlotLayer():
        planeLayers.add((id, layer));
      default:
        break;
    }
  }

  // Compute scene bounds from bounded datasets first so planes clip cleanly.
  final boundedBounds = Bounds3D.union(
    datasets
        .where((d) => d.visible && d.contributesToBounds)
        .map((d) => d.bounds),
  );
  final xAxisMin = plot.autoX ? null : xMin;
  final xAxisMax = plot.autoX ? null : xMax;
  final yAxisMin = (plot.autoY || plot.minY == null || plot.maxY == null)
      ? null
      : yMin;
  final yAxisMax = (plot.autoY || plot.minY == null || plot.maxY == null)
      ? null
      : yMax;
  final zAxisMin = (plot.autoZ || plot.minZ == null || plot.maxZ == null)
      ? null
      : plot.minZ;
  final zAxisMax = (plot.autoZ || plot.minZ == null || plot.maxZ == null)
      ? null
      : plot.maxZ;
  final planeClipBounds = Bounds3D(
    xMin: xAxisMin ?? boundedBounds?.xMin ?? xMin,
    xMax: xAxisMax ?? boundedBounds?.xMax ?? xMax,
    yMin: yAxisMin ?? boundedBounds?.yMin ?? yMin,
    yMax: yAxisMax ?? boundedBounds?.yMax ?? yMax,
    zMin: zAxisMin ?? boundedBounds?.zMin ?? zMin,
    zMax: zAxisMax ?? boundedBounds?.zMax ?? zMax,
  );

  for (final (id, plane) in planeLayers) {
    datasets.add(
      buildClippedPlaneMesh3D(
        id: id,
        label: plane.label ?? 'Plane',
        a: plane.a,
        b: plane.b,
        c: plane.c,
        d: plane.d,
        bounds: planeClipBounds,
        color: nextColor(plane.color),
        opacity: plane.opacity,
        wireframe: plane.wireframe,
        visible: plane.visible,
      ),
    );
  }

  final equalAspect = plot.equalAspect ?? _autoEqualAspect3D(plot.layers);

  return Scene3D(
    datasets: datasets,
    xAxis: AxisConfig(
      label: plot.xLabel ?? plot.variable,
      min: xAxisMin,
      max: xAxisMax,
    ),
    yAxis: AxisConfig(
      label: plot.yLabel ?? plot.yVariable ?? 'y',
      min: yAxisMin,
      max: yAxisMax,
    ),
    zAxis: AxisConfig(
      label: plot.zLabel ?? plot.zVariable ?? 'z',
      min: zAxisMin,
      max: zAxisMax,
    ),
    equalAspect: equalAspect,
  );
}

bool _autoEqualAspect3D(List<PlotLayer> layers) {
  if (layers.isEmpty) return false;
  for (final l in layers) {
    if (!l.visible) continue;
    if (l is SurfacePlotLayer ||
        l is HistogramPlotLayer ||
        l is ComplexPlotLayer) {
      return false;
    }
  }
  return true;
}

bool _autoEqualAspect2D(List<PlotLayer> layers) {
  if (layers.isEmpty) return false;
  var hasData = false;
  for (final l in layers) {
    if (!l.visible || l is ReferencePlotLayer) continue;
    hasData = true;
    if (l is CirclePlotLayer) continue;
    if (l is PolarPlotLayer) continue;
    if (l is ParametricPlotLayer) continue;
    if (l is VectorFieldPlotLayer) continue;
    if (l is ComplexPlotLayer) continue;
    return false;
  }
  return hasData;
}

/// Reconstructs a [Scene2D] for a 2D [PlotValue].
Scene2D buildPlotScene2D(
  PlotValue plot, {
  bool lazyFields = true,
  int fieldCols = 96,
  int fieldRows = 96,
  List<String> palette = defaultGraphPalette,
}) {
  final underlays = <Dataset2D>[];
  final datasets = <Dataset2D>[];
  final references = <ReferenceLine>[];
  final bands = <ReferenceBand>[];
  var hasY2 = false;
  var anyHistogram = false;
  var allDiscrete = true;
  var colorIdx = 0;

  String nextColor([String? override]) {
    if (override != null && override.isNotEmpty) return override;
    return palette[colorIdx++ % palette.length];
  }

  final plotYMin = plot.minY ?? -3.0;
  final plotYMax = plot.maxY ?? 3.0;

  for (var i = 0; i < plot.layers.length; i++) {
    final layer = plot.layers[i];
    final id = 'l$i';
    switch (layer) {
      case ComplexPlotLayer() when !layer.is3d:
        final fn = layer.expr.toComplexFunction1D(layer.variable);
        final domain = Bounds2D(
          xMin: layer.minX ?? plot.minX,
          xMax: layer.maxX ?? plot.maxX,
          yMin: layer.minY ?? plotYMin,
          yMax: layer.maxY ?? plotYMax,
        );
        underlays.add(
          sampleComplexDomainGrid(
            id: id,
            label: layer.label ?? layer.expr.toString(),
            fn: (x, y) {
              final w = fn(Complex(x, y));
              return (re: w.a.toDouble(), im: w.b.toDouble());
            },
            domain: domain,
            cols: fieldCols,
            rows: fieldRows,
            showContours: layer.contours,
            opacity: layer.opacity,
            visible: layer.visible,
            lazy: lazyFields,
          ),
        );
      case ScalarFieldPlotLayer():
        final xMin = layer.minX ?? plot.minX;
        final xMax = layer.maxX ?? plot.maxX;
        final yMin = layer.minY ?? plotYMin;
        final yMax = layer.maxY ?? plotYMax;
        final domain = Bounds2D(xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax);
        final cmap = Colormap.parse(layer.colormap);
        if (layer.distribution != null) {
          final field = buildMultivariateDistributionField(
            layer.distribution!,
            xRange: (start: xMin, end: xMax),
            yRange: (start: yMin, end: yMax),
          );
          underlays.add(
            sampleScalarField2D(
              id: id,
              label: layer.label ?? layer.distribution!.displayName,
              fn: field.fn,
              domain: Bounds2D(
                xMin: field.minX,
                xMax: field.maxX,
                yMin: field.minY,
                yMax: field.maxY,
              ),
              cols: math.min(layer.grid, fieldCols),
              rows: math.min(layer.grid, fieldRows),
              colormap: cmap,
              opacity: layer.opacity,
              visible: layer.visible,
              lazy: lazyFields,
            ),
          );
        } else if (layer.xs != null && layer.ys != null) {
          final sampleField = _buildSampleHeatmapField(
            layer.xs!,
            layer.ys!,
            domain: domain,
            maxBins: math.min(layer.grid, 128),
          );
          if (sampleField.isInteger) {
            anyHistogram = true;
          } else {
            allDiscrete = false;
          }
          underlays.add(
            sampleScalarField2D(
              id: id,
              label: layer.label ?? 'Empirical Density',
              fn: sampleField.fn,
              domain: domain,
              cols: math.min(layer.grid, fieldCols),
              rows: math.min(layer.grid, fieldRows),
              colormap: cmap,
              opacity: layer.opacity,
              visible: layer.visible,
              lazy: lazyFields,
            ),
          );
        } else if (layer.expr != null) {
          final xVar = layer.xVariable ?? plot.variable;
          final yVar =
              layer.yVariable ??
              plot.yVariable ??
              layer.expr!.freeVariables.firstWhere(
                (v) => v != xVar,
                orElse: () => 'y',
              );
          final fn = layer.expr!.toVectorFunction([xVar, yVar]);
          underlays.add(
            sampleScalarField2D(
              id: id,
              label: layer.label ?? layer.expr.toString(),
              fn: (x, y) => fn(Vector.fromList([x, y])),
              domain: domain,
              cols: math.min(layer.grid, fieldCols),
              rows: math.min(layer.grid, fieldRows),
              colormap: cmap,
              opacity: layer.opacity,
              visible: layer.visible,
              lazy: lazyFields,
            ),
          );
        }
      case VectorFieldPlotLayer()
          when !layer.is3d && layer.expressions.length >= 2:
        final xVar = layer.variables.isNotEmpty ? layer.variables[0] : 'x';
        final yVar = layer.variables.length > 1 ? layer.variables[1] : 'y';
        final vxFn = layer.expressions[0].toVectorFunction([xVar, yVar]);
        final vyFn = layer.expressions[1].toVectorFunction([xVar, yVar]);
        final domain = Bounds2D(
          xMin: layer.minX ?? plot.minX,
          xMax: layer.maxX ?? plot.maxX,
          yMin: layer.minY ?? plotYMin,
          yMax: layer.maxY ?? plotYMax,
        );
        final g = layer.grid.clamp(4, 32);
        datasets.add(
          sampleVectorField2D(
            id: id,
            label:
                layer.label ??
                '(${layer.expressions[0]}, ${layer.expressions[1]})',
            fn: (x, y) => (
              u: vxFn(Vector.fromList([x, y])),
              v: vyFn(Vector.fromList([x, y])),
            ),
            domain: domain,
            cols: g,
            rows: g,
            colormap: Colormap.parse(layer.colormap, fallback: Colormap.plasma),
            color: layer.color,
            opacity: layer.opacity,
            scale: layer.scale,
            visible: layer.visible,
          ),
        );
      case RectanglePlotLayer():
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        datasets.add(
          buildRectangle2D(
            id: id,
            label: layer.label ?? 'Rectangle',
            xMin: layer.xMin,
            xMax: layer.xMax,
            yMin: layer.yMin,
            yMax: layer.yMax,
            color: nextColor(layer.color),
            fill: layer.fill,
            fillOpacity: layer.fillOpacity,
            stroke: layer.stroke,
            width: layer.width,
            dashed: layer.dashed,
            opacity: layer.opacity,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
      case CirclePlotLayer():
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        datasets.add(
          sampleCircle2D(
            id: id,
            label: layer.label ?? 'Circle',
            cx: layer.cx,
            cy: layer.cy,
            radius: layer.radius,
            color: nextColor(layer.color),
            segments: layer.segments,
            fill: layer.fill,
            fillOpacity: layer.fillOpacity,
            stroke: layer.stroke,
            width: layer.width,
            dashed: layer.dashed,
            opacity: layer.opacity,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
      case ReferencePlotLayer():
        if (!layer.visible) break;
        final refColor = layer.color ?? '#94a3b8';
        final yAxisSide = !layer.isVertical && layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        if (layer.isBand) {
          bands.add(
            ReferenceBand(
              min: layer.min!,
              max: layer.max!,
              isVertical: layer.isVertical,
              label: layer.label,
              color: refColor,
              opacity: layer.opacity,
              dashed: layer.dashed,
              width: layer.width,
              yAxis: yAxisSide,
            ),
          );
        } else if (layer.value != null && layer.value!.isFinite) {
          references.add(
            ReferenceLine(
              value: layer.value!,
              isVertical: layer.isVertical,
              label: layer.label,
              color: refColor,
              dashed: layer.dashed,
              width: layer.width,
              opacity: layer.opacity,
              yAxis: yAxisSide,
            ),
          );
        }
      case CurvePlotLayer():
        final color = nextColor(layer.color);
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        final fillColor = layer.fillColor ?? color;
        final curveXMin = layer.minX ?? plot.minX;
        final curveXMax = layer.maxX ?? plot.maxX;
        final hasOwnDomain = layer.minX != null && layer.maxX != null;
        if (layer.distribution != null) {
          final dist = layer.distribution!;
          final sampled = sampleDistributionCurve(
            dist,
            curve: layer.distributionCurve,
            explicitRange: (start: curveXMin, end: curveXMax),
          );
          if (sampled.isDiscrete) {
            anyHistogram = true;
          } else {
            allDiscrete = false;
          }
          final mode = layer.mode == 'auto'
              ? (sampled.isDiscrete
                    ? (layer.distributionCurve == 'cdf' ||
                              layer.distributionCurve == 'survival'
                          ? CurveRenderMode.step
                          : CurveRenderMode.stem)
                    : CurveRenderMode.continuous)
              : _parseCurveMode(layer.mode);
          datasets.add(
            Function2DDataset(
              id: id,
              label:
                  layer.label ??
                  '${dist.displayName} (${layer.distributionCurve})',
              xs: sampled.xs,
              ys: sampled.ys,
              color: color,
              visible: layer.visible,
              yAxis: yAxisSide,
              width: layer.width,
              opacity: layer.opacity,
              dashed: layer.dashed,
              mode: mode,
              fill: layer.fill
                  ? AreaFill(
                      color: fillColor,
                      opacity: layer.fillOpacity,
                      baseline: layer.fillBaseline,
                    )
                  : null,
            ),
          );
        } else if (layer.expr != null) {
          final vName = layer.variable ?? plot.variable;
          final imagColor = palette[colorIdx % palette.length];
          final dsList = _sampleExpressionDatasets(
            idPrefix: id,
            expr: layer.expr!,
            variable: vName,
            label: layer.label ?? layer.expr.toString(),
            xMin: curveXMin,
            xMax: curveXMax,
            clampDomain: hasOwnDomain,
            primaryColor: color,
            imagColor: imagColor,
            visible: layer.visible,
            dashed: layer.dashed,
            width: layer.width,
            opacity: layer.opacity,
            yAxis: yAxisSide,
            fill: layer.fill
                ? AreaFill(
                    color: fillColor,
                    opacity: layer.fillOpacity,
                    baseline: layer.fillBaseline,
                  )
                : null,
            mode: _parseCurveMode(layer.mode),
          );
          if (dsList.length > 1) colorIdx++;
          datasets.addAll(dsList);
        }
      case ParametricPlotLayer()
          when !layer.is3d && layer.expressions.length >= 2:
        final tVar = layer.variables.first;
        final fx = layer.expressions[0].toFunction1D(tVar);
        final fy = layer.expressions[1].toFunction1D(tVar);
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        datasets.add(
          sampleParametric2D(
            id: id,
            label:
                layer.label ??
                '(${layer.expressions[0]}, ${layer.expressions[1]})',
            fn: (t) => (x: fx(t), y: fy(t)),
            tMin: layer.rangeMins.first,
            tMax: layer.rangeMaxs.first,
            color: nextColor(layer.color),
            width: layer.width,
            opacity: layer.opacity,
            dashed: layer.dashed,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
      case PolarPlotLayer() when !layer.is3d:
        final thetaVar = layer.variables.first;
        final rFn = layer.radius.toFunction1D(thetaVar);
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        datasets.add(
          sampleParametric2D(
            id: id,
            label: layer.label ?? 'r = ${layer.radius}',
            fn: (theta) {
              final r = rFn(theta);
              return (x: r * math.cos(theta), y: r * math.sin(theta));
            },
            tMin: layer.rangeMins.first,
            tMax: layer.rangeMaxs.first,
            color: nextColor(layer.color),
            width: layer.width,
            opacity: layer.opacity,
            dashed: layer.dashed,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
      case OdePlotLayer() when !layer.is3d:
        final color = nextColor(layer.color);
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        datasets.add(
          Function2DDataset(
            id: id,
            label: layer.label ?? 'y(t) (${_odeMethodLabel(layer.method)})',
            xs: layer.xs,
            ys: layer.ys,
            color: color,
            width: layer.width,
            opacity: layer.opacity,
            dashed: layer.dashed,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
        if (layer.showSteps &&
            layer.stepXs != null &&
            layer.stepYs != null &&
            layer.stepXs!.isNotEmpty) {
          datasets.add(
            Points2DDataset(
              id: '${id}_steps',
              label: '${layer.label ?? 'ODE'} steps',
              xs: layer.stepXs!,
              ys: layer.stepYs!,
              color: palette[(colorIdx++) % palette.length],
              radius: 3.0,
              opacity: 0.9,
              visible: layer.visible,
              yAxis: yAxisSide,
            ),
          );
        }
      case LinePlotLayer() when !layer.is3d:
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        final ts = [for (var k = 0; k < layer.xs.length; k++) k.toDouble()];
        datasets.add(
          Parametric2DDataset(
            id: id,
            label: layer.label ?? 'Line ${i + 1}',
            ts: ts,
            xs: layer.xs,
            ys: layer.ys,
            color: nextColor(layer.color),
            width: layer.width,
            opacity: layer.opacity,
            dashed: layer.dashed,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
      case ScatterPlotLayer() when !layer.is3d:
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        datasets.add(
          Points2DDataset(
            id: id,
            label: layer.label ?? 'Points ${i + 1}',
            xs: layer.xs,
            ys: layer.ys,
            color: nextColor(layer.color),
            colors: layer.colors,
            colormap: layer.colormap != null
                ? Colormap.parse(layer.colormap)
                : null,
            colorValues: layer.colorValues,
            radius: layer.size,
            radii: layer.sizes,
            opacity: layer.opacity,
            opacities: layer.opacities,
            shape: PointShape.parse(layer.shape),
            stroke: layer.stroke,
            labels: layer.labels,
            visible: layer.visible,
            yAxis: yAxisSide,
          ),
        );
      case HistogramPlotLayer() when !layer.is3d && layer.xs.isNotEmpty:
        final color = nextColor(layer.color);
        final yAxisSide = layer.yAxis == 'right'
            ? YAxisSide.right
            : YAxisSide.left;
        if (yAxisSide == YAxisSide.right) hasY2 = true;
        final hasDiscreteDist = plot.layers.any(
          (l) =>
              l is CurvePlotLayer &&
              l.distribution != null &&
              l.distribution!.family == DistributionFamily.discrete,
        );
        if (hasDiscreteDist) {
          anyHistogram = true;
          final counts = <int, int>{};
          for (final v in layer.xs) {
            if (!v.isFinite) continue;
            final k = v.round();
            counts[k] = (counts[k] ?? 0) + 1;
          }
          final keys = counts.keys.toList()..sort();
          final scale = layer.density ? 1.0 / layer.xs.length : 1.0;
          datasets.add(
            Function2DDataset(
              id: id,
              label:
                  layer.label ??
                  (layer.density ? 'Empirical PMF' : 'Histogram'),
              xs: [for (final k in keys) k.toDouble()],
              ys: [for (final k in keys) counts[k]! * scale],
              color: color,
              visible: layer.visible,
              yAxis: yAxisSide,
              mode: CurveRenderMode.histogram,
              fill: AreaFill(color: color, opacity: layer.opacity),
              stroke: layer.stroke,
            ),
          );
        } else {
          allDiscrete = false;
          final binned = _binContinuousHistogram(
            layer.xs,
            bins: layer.bins,
            density: layer.density,
            clampTo: plot.layers.any((l) => l is CurvePlotLayer)
                ? (min: plot.minX, max: plot.maxX)
                : null,
          );
          datasets.add(
            Function2DDataset(
              id: id,
              label:
                  layer.label ??
                  (layer.density ? 'Empirical Density' : 'Histogram'),
              xs: binned.centers,
              ys: binned.heights,
              color: color,
              visible: layer.visible,
              yAxis: yAxisSide,
              mode: CurveRenderMode.histogram,
              fill: AreaFill(color: color, opacity: layer.opacity),
              stroke: layer.stroke,
            ),
          );
        }
      default:
        break;
    }
  }

  final allDatasets = <Dataset2D>[...underlays, ...datasets];

  // Drop completely empty secondary layers (e.g. unevaluated Integral) when at
  // least one valid dataset exists.
  if (allDatasets.length > 1 && allDatasets.any((d) => d.bounds != null)) {
    allDatasets.removeWhere((d) => d.bounds == null);
    hasY2 =
        allDatasets.any((d) => d.yAxis == YAxisSide.right) ||
        references.any((r) => !r.isVertical && r.yAxis == YAxisSide.right) ||
        bands.any((b) => !b.isVertical && b.yAxis == YAxisSide.right);
  }

  final autoY = (plot.minY == null || plot.maxY == null)
      ? (_computeRobustYBounds(allDatasets, plot.minX, plot.maxX) ??
            _computeCleanYBounds(allDatasets))
      : null;

  AxisConfig? y2Axis;
  if (hasY2) {
    var y2Min = double.infinity;
    var y2Max = double.negativeInfinity;
    for (final d in allDatasets) {
      if (d.yAxis != YAxisSide.right) continue;
      final b = d.bounds;
      if (b?.y2Min != null && b!.y2Min! < y2Min) y2Min = b.y2Min!;
      if (b?.y2Max != null && b!.y2Max! > y2Max) y2Max = b.y2Max!;
    }
    for (final r in references) {
      if (r.isVertical || r.yAxis != YAxisSide.right) continue;
      if (r.value.isFinite) {
        if (r.value < y2Min) y2Min = r.value;
        if (r.value > y2Max) y2Max = r.value;
      }
    }
    for (final b in bands) {
      if (b.isVertical || b.yAxis != YAxisSide.right) continue;
      if (b.min.isFinite && b.max.isFinite) {
        final lo = math.min(b.min, b.max);
        final hi = math.max(b.min, b.max);
        if (lo < y2Min) y2Min = lo;
        if (hi > y2Max) y2Max = hi;
      }
    }
    final hasY2Range = y2Min.isFinite && y2Max.isFinite;
    final isProbLike = hasY2Range && y2Min >= -0.05 && y2Max <= 1.05;
    if (hasY2Range && !isProbLike && y2Max <= y2Min) {
      final pad = y2Min == 0 ? 1.0 : y2Min.abs() * 0.1;
      y2Min -= pad;
      y2Max += pad;
    }
    y2Axis = AxisConfig(
      label: plot.y2Label ?? '',
      min: isProbLike ? 0.0 : (hasY2Range ? y2Min : null),
      max: isProbLike ? 1.05 : (hasY2Range ? y2Max : null),
    );
  }

  final hasFieldUnderlay = underlays.any((d) => d is Field2DDataset);
  final equalAspect = plot.equalAspect ?? _autoEqualAspect2D(plot.layers);

  return Scene2D(
    datasets: allDatasets,
    xAxis: AxisConfig(
      label: plot.xLabel ?? plot.variable,
      min: plot.autoX ? null : plot.minX,
      max: plot.autoX ? null : plot.maxX,
      isInteger: anyHistogram && allDiscrete,
      scale: plot.logX ? AxisScale.log10 : AxisScale.linear,
    ),
    yAxis: AxisConfig(
      label: plot.yLabel ?? '',
      min: plot.minY ?? (hasFieldUnderlay ? plotYMin : autoY?.min),
      max: plot.maxY ?? (hasFieldUnderlay ? plotYMax : autoY?.max),
      scale: plot.logY ? AxisScale.log10 : AxisScale.linear,
    ),
    y2Axis: y2Axis,
    equalAspect: equalAspect,
    showGrid: plot.showGrid,
    references: references,
    bands: bands,
  );
}

CurveRenderMode _parseCurveMode(String mode) => switch (mode) {
  'step' => CurveRenderMode.step,
  'stem' => CurveRenderMode.stem,
  'histogram' => CurveRenderMode.histogram,
  _ => CurveRenderMode.continuous,
};

List<Function2DDataset> _sampleExpressionDatasets({
  required String idPrefix,
  required Expr expr,
  required String variable,
  required String label,
  required double xMin,
  required double xMax,
  bool clampDomain = false,
  required String primaryColor,
  required String imagColor,
  bool visible = true,
  bool dashed = false,
  double width = 2.0,
  double opacity = 1.0,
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
    double Function(double) wrapDomain(double Function(double) f) =>
        clampDomain ? (x) => (x < xMin || x > xMax) ? double.nan : f(x) : f;
    return [
      sampleFunction2D(
        id: '${idPrefix}_re',
        label: 'Re($label)',
        fn: wrapDomain((x) => cFn(Complex(x, 0)).a.toDouble()),
        xMin: xMin,
        xMax: xMax,
        color: primaryColor,
        visible: visible,
        dashed: dashed,
        width: width,
        opacity: opacity,
        yAxis: yAxis,
        fill: fill,
      ),
      sampleFunction2D(
        id: '${idPrefix}_im',
        label: 'Im($label)',
        fn: wrapDomain((x) => cFn(Complex(x, 0)).b.toDouble()),
        xMin: xMin,
        xMax: xMax,
        color: imagColor,
        visible: visible,
        dashed: true,
        width: width,
        opacity: opacity,
        yAxis: yAxis,
      ),
    ];
  }

  final rawReal = realFn!;
  final boundedReal = clampDomain
      ? (double x) => (x < xMin || x > xMax) ? double.nan : rawReal(x)
      : rawReal;
  return [
    sampleFunction2D(
      id: idPrefix,
      label: label,
      fn: boundedReal,
      xMin: xMin,
      xMax: xMax,
      color: primaryColor,
      visible: visible,
      dashed: dashed,
      width: width,
      opacity: opacity,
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
  if (coreSpan <= 1e-9 || fullSpan <= coreSpan * 4.0) return null;

  final pad = coreSpan * 1.25;
  final lo = rawMin >= 0.0 ? 0.0 : math.max(rawMin, p05 - pad);
  final hi = math.min(rawMax, p95 + pad);
  return (min: lo, max: hi);
}

({double min, double max})? _computeCleanYBounds(List<Dataset2D> datasets) {
  var yMin = double.infinity;
  var yMax = double.negativeInfinity;
  var hasNonNegativeBase = false;
  for (final d in datasets) {
    if (!d.visible || d.yAxis != YAxisSide.left) continue;
    if (d is Function2DDataset) {
      if (d.mode == CurveRenderMode.histogram ||
          d.mode == CurveRenderMode.stem) {
        hasNonNegativeBase = true;
      }
      for (final y in d.ys) {
        if (!y.isFinite) continue;
        if (y < yMin) yMin = y;
        if (y > yMax) yMax = y;
      }
    } else {
      final b = d.bounds;
      if (b != null) {
        if (b.yMin < yMin) yMin = b.yMin;
        if (b.yMax > yMax) yMax = b.yMax;
      }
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
      (visibleDatasets.any((d) => d.yAxis == YAxisSide.right) ||
          scene.references.any(
            (r) => !r.isVertical && r.yAxis == YAxisSide.right,
          ) ||
          scene.bands.any((b) => !b.isVertical && b.yAxis == YAxisSide.right));
  final showLegend = visibleDatasets.length > 1;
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
      if (!x.isFinite || x <= 0) return double.nan;
      final lx = math.log(x) / math.ln10;
      final lMin = math.log(bounds.xMin) / math.ln10;
      final lMax = math.log(bounds.xMax) / math.ln10;
      return padLeft + ((lx - lMin) / math.max(1e-12, lMax - lMin)) * plotW;
    }
    return padLeft + ((x - bounds.xMin) / bounds.xSpan) * plotW;
  }

  double mapY(double y) {
    if (yLog) {
      if (!y.isFinite || y <= 0) return double.nan;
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
      final sw = ds.swatch;
      switch (sw) {
        case LineSwatch():
          final dashAttr = sw.dashed ? ' stroke-dasharray="5 3"' : '';
          buf.writeln(
            '  <line x1="${_f(cursorX)}" y1="${_f(legendY - 4)}" '
            'x2="${_f(cursorX + 16)}" y2="${_f(legendY - 4)}" '
            'stroke="${sw.color}" stroke-width="2.5"$dashAttr/>',
          );
        case MarkerSwatch():
          buf.writeln(
            '  <circle cx="${_f(cursorX + 8)}" cy="${_f(legendY - 4)}" r="4" '
            'fill="${sw.color}"/>',
          );
        case GradientSwatch():
          buf.writeln(
            '  <rect x="${_f(cursorX)}" y="${_f(legendY - 8)}" width="16" height="8" '
            'rx="2" fill="${sw.colormap.sampleCss(0.65)}"/>',
          );
        case PhaseSwatch():
          buf.writeln(
            '  <rect x="${_f(cursorX)}" y="${_f(legendY - 8)}" width="16" height="8" '
            'rx="2" fill="#8b5cf6"/>',
          );
      }
      buf.writeln(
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

  buf.writeln('  <g clip-path="url(#$clipId)">');
  for (final ds in visibleDatasets) {
    if (ds is Field2DDataset && ds.showRaster) {
      _writeRasterFieldSvg(buf, ds, mapX, mapY);
    }
  }

  for (final band in scene.bands) {
    _writeReferenceBandSvg(
      buf,
      band,
      mapX,
      band.yAxis == YAxisSide.right ? mapY2 : mapY,
      plotLeft: padLeft,
      plotRight: padLeft + plotW,
      plotTop: padTop,
      plotBottom: padTop + plotH,
    );
  }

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

  for (final ds in visibleDatasets) {
    final yMapper = ds.yAxis == YAxisSide.right ? mapY2 : mapY;
    switch (ds) {
      case Field2DDataset():
        if (ds.showVectors) {
          _writeVectorField2DSvg(buf, ds, mapX, yMapper, plotW, plotH, bounds);
        }
      case Shape2DDataset():
        _writeShape2DSvg(buf, ds, mapX, yMapper);
      case Function2DDataset():
        _writeFunction2DSvg(
          buf,
          ds,
          mapX,
          yMapper,
          xLog: xLog,
          yLog: ds.yAxis == YAxisSide.right ? false : yLog,
          plotBottom: padTop + plotH,
          bounds: bounds,
        );
      case Parametric2DDataset():
        _writeParametric2DSvg(buf, ds, mapX, yMapper);
      case Points2DDataset():
        _writePoints2DSvg(
          buf,
          ds,
          mapX,
          yMapper,
          xLog: xLog,
          yLog: ds.yAxis == YAxisSide.right ? false : yLog,
        );
    }
  }

  for (final ref in scene.references) {
    _writeReferenceLineSvg(
      buf,
      ref,
      mapX,
      ref.yAxis == YAxisSide.right ? mapY2 : mapY,
      plotLeft: padLeft,
      plotRight: padLeft + plotW,
      plotTop: padTop,
      plotBottom: padTop + plotH,
    );
  }
  buf.writeln('  </g>');

  buf.writeln(
    '  <rect x="${_f(padLeft)}" y="${_f(padTop)}" width="${_f(plotW)}" height="${_f(plotH)}" '
    'fill="none" stroke="#d4d4d8" stroke-width="1"/>',
  );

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

void _writeReferenceBandSvg(
  StringBuffer buf,
  ReferenceBand band,
  double Function(double) mapX,
  double Function(double) mapY, {
  required double plotLeft,
  required double plotRight,
  required double plotTop,
  required double plotBottom,
}) {
  if (!band.min.isFinite || !band.max.isFinite) return;
  final dashAttr = band.dashed ? ' stroke-dasharray="5 4"' : '';
  if (band.isVertical) {
    var p0 = mapX(band.min);
    var p1 = mapX(band.max);
    if (!p0.isFinite && !p1.isFinite) return;
    if (!p0.isFinite) p0 = plotLeft;
    if (!p1.isFinite) p1 = plotLeft;
    final left = math.min(p0, p1);
    final w = (p1 - p0).abs();
    buf.writeln(
      '    <rect x="${_f(left)}" y="${_f(plotTop)}" width="${_f(w)}" height="${_f(plotBottom - plotTop)}" '
      'fill="${band.color}" fill-opacity="${_f(band.opacity)}" stroke="none"/>',
    );
    if (band.width > 0) {
      buf
        ..writeln(
          '    <line x1="${_f(left)}" y1="${_f(plotTop)}" x2="${_f(left)}" y2="${_f(plotBottom)}" '
          'stroke="${band.color}" stroke-width="${_f(band.width)}"$dashAttr/>',
        )
        ..writeln(
          '    <line x1="${_f(left + w)}" y1="${_f(plotTop)}" x2="${_f(left + w)}" y2="${_f(plotBottom)}" '
          'stroke="${band.color}" stroke-width="${_f(band.width)}"$dashAttr/>',
        );
    }
    if (band.label != null && band.label!.isNotEmpty) {
      buf.writeln(
        '    <text x="${_f(left + w * 0.5)}" y="${_f(plotTop + 14)}" text-anchor="middle" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
        'fill="${band.color}">${escapeHtml(band.label!)}</text>',
      );
    }
  } else {
    var p0 = mapY(band.min);
    var p1 = mapY(band.max);
    if (!p0.isFinite && !p1.isFinite) return;
    if (!p0.isFinite) p0 = plotBottom;
    if (!p1.isFinite) p1 = plotBottom;
    final top = math.min(p0, p1);
    final h = (p1 - p0).abs();
    buf.writeln(
      '    <rect x="${_f(plotLeft)}" y="${_f(top)}" width="${_f(plotRight - plotLeft)}" height="${_f(h)}" '
      'fill="${band.color}" fill-opacity="${_f(band.opacity)}" stroke="none"/>',
    );
    if (band.width > 0) {
      buf
        ..writeln(
          '    <line x1="${_f(plotLeft)}" y1="${_f(top)}" x2="${_f(plotRight)}" y2="${_f(top)}" '
          'stroke="${band.color}" stroke-width="${_f(band.width)}"$dashAttr/>',
        )
        ..writeln(
          '    <line x1="${_f(plotLeft)}" y1="${_f(top + h)}" x2="${_f(plotRight)}" y2="${_f(top + h)}" '
          'stroke="${band.color}" stroke-width="${_f(band.width)}"$dashAttr/>',
        );
    }
    if (band.label != null && band.label!.isNotEmpty) {
      buf.writeln(
        '    <text x="${_f(plotLeft + 6)}" y="${_f(top + h * 0.5 + 3)}" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
        'fill="${band.color}">${escapeHtml(band.label!)}</text>',
      );
    }
  }
}

void _writeReferenceLineSvg(
  StringBuffer buf,
  ReferenceLine ref,
  double Function(double) mapX,
  double Function(double) mapY, {
  required double plotLeft,
  required double plotRight,
  required double plotTop,
  required double plotBottom,
}) {
  if (!ref.value.isFinite) return;
  final dashAttr = ref.dashed ? ' stroke-dasharray="5 4"' : '';
  final opAttr = ref.opacity < 0.99
      ? ' stroke-opacity="${_f(ref.opacity)}"'
      : '';
  if (ref.isVertical) {
    final px = mapX(ref.value);
    if (!px.isFinite) return;
    buf.writeln(
      '    <line x1="${_f(px)}" y1="${_f(plotTop)}" x2="${_f(px)}" y2="${_f(plotBottom)}" '
      'stroke="${ref.color}" stroke-width="${_f(ref.width)}"$opAttr$dashAttr/>',
    );
    if (ref.label != null && ref.label!.isNotEmpty) {
      buf.writeln(
        '    <text x="${_f(px + 4)}" y="${_f(plotTop + 12)}" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
        'fill="${ref.color}">${escapeHtml(ref.label!)}</text>',
      );
    }
  } else {
    final py = mapY(ref.value);
    if (!py.isFinite) return;
    buf.writeln(
      '    <line x1="${_f(plotLeft)}" y1="${_f(py)}" x2="${_f(plotRight)}" y2="${_f(py)}" '
      'stroke="${ref.color}" stroke-width="${_f(ref.width)}"$opAttr$dashAttr/>',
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

void _writeShape2DSvg(
  StringBuffer buf,
  Shape2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY,
) {
  final n = math.min(ds.xs.length, ds.ys.length);
  if (n < 2) return;
  final validPts = <String>[];
  for (var i = 0; i < n; i++) {
    if (!ds.xs[i].isFinite || !ds.ys[i].isFinite) continue;
    final px = mapX(ds.xs[i]);
    final py = mapY(ds.ys[i]);
    if (px.isFinite && py.isFinite) {
      validPts.add('${_f(px)},${_f(py)}');
    }
  }
  if (validPts.length < 2) return;
  final pts = validPts.join(' ');
  final fillAttr = ds.fill
      ? 'fill="${ds.color}" fill-opacity="${_f(ds.fillOpacity)}"'
      : 'fill="none"';
  final strokeAttr = ds.width > 0
      ? ' stroke="${ds.stroke ?? ds.color}" stroke-width="${_f(ds.width)}" stroke-opacity="${_f(ds.opacity)}"${ds.dashed ? ' stroke-dasharray="6 4"' : ''}'
      : ' stroke="none"';
  buf.writeln('    <polygon points="$pts" $fillAttr$strokeAttr/>');
}

void _writePoints2DSvg(
  StringBuffer buf,
  Points2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY, {
  required bool xLog,
  required bool yLog,
}) {
  final n = math.min(ds.xs.length, ds.ys.length);
  final valueRange = finiteValueRange(ds.colorValues);
  for (var i = 0; i < n; i++) {
    final x = ds.xs[i];
    final y = ds.ys[i];
    if (!x.isFinite || !y.isFinite || (xLog && x <= 0) || (yLog && y <= 0)) {
      continue;
    }
    final px = mapX(x);
    final py = mapY(y);
    final r = ds.radiusAt(i);
    final color = ds.colorAt(i, valueRange: valueRange);
    final alpha = ds.opacityAt(i);
    final strokeAttr = ds.stroke != null
        ? ' stroke="${ds.stroke}" stroke-width="1.1"'
        : '';
    switch (ds.shape) {
      case PointShape.circle:
        buf.writeln(
          '    <circle cx="${_f(px)}" cy="${_f(py)}" r="${_f(r)}" '
          'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
        );
      case PointShape.square:
        buf.writeln(
          '    <rect x="${_f(px - r)}" y="${_f(py - r)}" width="${_f(r * 2)}" height="${_f(r * 2)}" '
          'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
        );
      case PointShape.diamond:
        final d = r * 1.2;
        buf.writeln(
          '    <polygon points="${_f(px)},${_f(py - d)} ${_f(px + d)},${_f(py)} '
          '${_f(px)},${_f(py + d)} ${_f(px - d)},${_f(py)}" '
          'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
        );
      case PointShape.triangle:
        buf.writeln(
          '    <polygon points="${_f(px)},${_f(py - r * 1.2)} '
          '${_f(px + r * 1.15)},${_f(py + r * 0.9)} ${_f(px - r * 1.15)},${_f(py + r * 0.9)}" '
          'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
        );
      case PointShape.cross:
        buf
          ..writeln(
            '    <line x1="${_f(px - r)}" y1="${_f(py - r)}" x2="${_f(px + r)}" y2="${_f(py + r)}" '
            'stroke="$color" stroke-opacity="${_f(alpha)}" stroke-width="${_f(math.max(1.5, r * 0.4))}"/>',
          )
          ..writeln(
            '    <line x1="${_f(px + r)}" y1="${_f(py - r)}" x2="${_f(px - r)}" y2="${_f(py + r)}" '
            'stroke="$color" stroke-opacity="${_f(alpha)}" stroke-width="${_f(math.max(1.5, r * 0.4))}"/>',
          );
    }
    final label = ds.labels != null && i < ds.labels!.length
        ? ds.labels![i]
        : null;
    if (label != null && label.isNotEmpty) {
      buf.writeln(
        '    <text x="${_f(px + r + 3)}" y="${_f(py - 3)}" '
        'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
        'fill="$color">${escapeHtml(label)}</text>',
      );
    }
  }
}

void _writeFunction2DSvg(
  StringBuffer buf,
  Function2DDataset ds,
  double Function(double) mapX,
  double Function(double) mapY, {
  required bool xLog,
  required bool yLog,
  required double plotBottom,
  required Bounds2D bounds,
}) {
  final n = math.min(ds.xs.length, ds.ys.length);
  if (n == 0) return;

  final opAttr = ds.opacity < 0.99 ? ' stroke-opacity="${_f(ds.opacity)}"' : '';
  if (ds.mode == CurveRenderMode.stem) {
    final rawZeroY = mapY(0.0);
    final yBase = rawZeroY.isFinite
        ? math.min(plotBottom, rawZeroY)
        : plotBottom;
    for (var i = 0; i < n; i++) {
      final x = ds.xs[i];
      final y = ds.ys[i];
      if (!x.isFinite || !y.isFinite || (xLog && x <= 0) || (yLog && y <= 0)) {
        continue;
      }
      final px = mapX(x);
      final py = mapY(y);
      if (!px.isFinite || !py.isFinite) continue;
      buf
        ..writeln(
          '    <line x1="${_f(px)}" y1="${_f(yBase)}" x2="${_f(px)}" y2="${_f(py)}" '
          'stroke="${ds.color}" stroke-width="${_f(ds.width)}" stroke-linecap="round"$opAttr/>',
        )
        ..writeln(
          '    <circle cx="${_f(px)}" cy="${_f(py)}" r="3.6" '
          'fill="${ds.color}" fill-opacity="${_f(ds.opacity)}" stroke="#ffffff" stroke-width="0.9"/>',
        );
    }
    return;
  }

  if (ds.mode == CurveRenderMode.histogram) {
    final spacing = n >= 2
        ? (ds.xs[1] - ds.xs[0]).abs()
        : math.max(1e-6, bounds.xSpan / math.max(1, n));
    final rawZeroY = mapY(0.0);
    final yBase = rawZeroY.isFinite
        ? math.min(plotBottom, rawZeroY)
        : plotBottom;
    for (var i = 0; i < n; i++) {
      final x = ds.xs[i];
      final y = ds.ys[i];
      if (!x.isFinite || !y.isFinite) continue;
      final x0 = mapX(x - spacing * 0.48);
      final x1 = mapX(x + spacing * 0.48);
      final py = mapY(y);
      if (!x0.isFinite || !x1.isFinite || !py.isFinite) continue;
      final top = math.min(py, yBase);
      final barH = (yBase - py).abs();
      final opacity = (ds.fill?.opacity ?? 0.35) * ds.opacity;
      buf.writeln(
        '    <rect x="${_f(x0)}" y="${_f(top)}" width="${_f(math.max(1.0, x1 - x0))}" '
        'height="${_f(barH)}" fill="${ds.color}" fill-opacity="${_f(opacity)}" '
        'stroke="${ds.stroke ?? ds.color}" stroke-width="1.2"/>',
      );
    }
    return;
  }

  final isStep = ds.mode == CurveRenderMode.step;
  final path = StringBuffer();
  final fillPath = ds.fill != null ? StringBuffer() : null;
  final rawFillBaseY = ds.fill != null ? mapY(ds.fill!.baseline) : plotBottom;
  final fillBaseY = rawFillBaseY.isFinite ? rawFillBaseY : plotBottom;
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
    if (!x.isFinite || !y.isFinite || (xLog && x <= 0) || (yLog && y <= 0)) {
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
    if (open && !isStep && prevPy != null && (py - prevPy).abs() > jumpLimit) {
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
      'stroke-linecap="round"$opAttr$dashAttr/>',
    );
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
    if (!px.isFinite || !py.isFinite) {
      open = false;
      continue;
    }
    if (!open) {
      path.write('M${_f(px)} ${_f(py)}');
      open = true;
    } else {
      path.write(' L${_f(px)} ${_f(py)}');
    }
  }
  if (path.isNotEmpty) {
    final dashAttr = ds.dashed ? ' stroke-dasharray="6 4"' : '';
    final opAttr = ds.opacity < 0.99
        ? ' stroke-opacity="${_f(ds.opacity)}"'
        : '';
    buf.writeln(
      '    <path d="$path" fill="none" stroke="${ds.color}" '
      'stroke-width="${_f(ds.width)}" stroke-linejoin="round" '
      'stroke-linecap="round"$opAttr$dashAttr/>',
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
  final yTop = mapY(ds.domain.yMax);
  final yBot = mapY(ds.domain.yMin);
  if (!x0.isFinite || !x1.isFinite || !yTop.isFinite || !yBot.isFinite) return;
  final cellW = (x1 - x0) / ds.cols;
  final cellH = (yBot - yTop) / ds.rows;
  for (var row = 0; row < ds.rows; row++) {
    final py = yBot - (row + 1) * cellH;
    for (var col = 0; col < ds.cols; col++) {
      final offset = (row * ds.cols + col) * 4;
      if (offset + 3 >= pixels.length) continue;
      final r = pixels[offset];
      final g = pixels[offset + 1];
      final b = pixels[offset + 2];
      final a = (pixels[offset + 3] / 255.0) * ds.opacity.clamp(0.0, 1.0);
      if (a <= 0) continue;
      final opAttr = a < 0.99 ? ' fill-opacity="${_f(a)}"' : '';
      final px = x0 + col * cellW;
      buf.writeln(
        '    <rect x="${_f(px)}" y="${_f(py)}" width="${_f(cellW + 0.5)}" '
        'height="${_f(cellH + 0.5)}" fill="rgb($r,$g,$b)"$opAttr/>',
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
  Bounds2D bounds,
) {
  if (ds.samples.isEmpty || ds.cols <= 0 || ds.rows <= 0) return;
  var maxMag = 0.0;
  for (final s in ds.samples) {
    if (s.scalar.isFinite && s.scalar > maxMag) maxMag = s.scalar;
  }
  if (maxMag <= 0) return;
  final maxLen =
      0.72 *
      math.min(plotW / ds.cols, plotH / ds.rows) *
      ds.scale.clamp(0.1, 5.0);
  final scaleX = plotW / math.max(1e-12, bounds.xSpan);
  final scaleY = plotH / math.max(1e-12, bounds.ySpan);
  final opAttr = ds.opacity < 0.99 ? ' opacity="${_f(ds.opacity)}"' : '';
  for (final s in ds.samples) {
    if (!s.u.isFinite || !s.v.isFinite || s.scalar <= 1e-12) continue;
    final norm = (s.scalar / maxMag).clamp(0.0, 1.0);
    final len = maxLen * (0.3 + 0.7 * norm);
    final angle = math.atan2(-s.v * scaleY, s.u * scaleX);
    final cx = mapX(s.x);
    final cy = mapY(s.y);
    if (!cx.isFinite || !cy.isFinite) continue;
    final dx = math.cos(angle) * len * 0.5;
    final dy = math.sin(angle) * len * 0.5;
    final x1 = cx - dx;
    final y1 = cy - dy;
    final x2 = cx + dx;
    final y2 = cy + dy;
    final color = ds.color ?? ds.colormap.sampleCss(norm);
    final headLen = math.max(3.5, len * 0.32);
    final h1x = x2 - headLen * math.cos(angle - 0.45);
    final h1y = y2 - headLen * math.sin(angle - 0.45);
    final h2x = x2 - headLen * math.cos(angle + 0.45);
    final h2y = y2 - headLen * math.sin(angle + 0.45);
    buf
      ..writeln(
        '    <line x1="${_f(x1)}" y1="${_f(y1)}" x2="${_f(x2)}" y2="${_f(y2)}" '
        'stroke="$color" stroke-width="1.3" stroke-linecap="round"$opAttr/>',
      )
      ..writeln(
        '    <polygon points="${_f(x2)},${_f(y2)} ${_f(h1x)},${_f(h1y)} ${_f(h2x)},${_f(h2y)}" '
        'fill="$color"$opAttr/>',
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
  final maxSpan = math.max(
    1e-12,
    math.max(bounds.xSpan, math.max(bounds.ySpan, bounds.zSpan)),
  );
  final xMid = 0.5 * (bounds.xMin + bounds.xMax);
  final yMid = 0.5 * (bounds.yMin + bounds.yMax);
  final zMid = 0.5 * (bounds.zMin + bounds.zMax);

  ({double sx, double sy, double depth}) project(double x, double y, double z) {
    final nx = scene.equalAspect
        ? ((x - xMid) / maxSpan) * 2.0
        : (x - bounds.xMin) / math.max(1e-12, bounds.xSpan) * 2.0 - 1.0;
    final ny = scene.equalAspect
        ? ((y - yMid) / maxSpan) * 2.0
        : (y - bounds.yMin) / math.max(1e-12, bounds.ySpan) * 2.0 - 1.0;
    final nz = scene.equalAspect
        ? ((z - zMid) / maxSpan) * 2.0
        : (z - bounds.zMin) / math.max(1e-12, bounds.zSpan) * 2.0 - 1.0;
    final rx = nx * cosY - ny * sinY;
    final ry = nx * sinY + ny * cosY;
    final sx = cx + rx * scale;
    final sy = cy - (nz * cosP - ry * sinP) * scale;
    final depth = ry * cosP + nz * sinP;
    return (sx: sx, sy: sy, depth: depth);
  }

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

  // Project all visible 3D datasets into a single shared depth-sorted painter list.
  final drawList = <({double depth, String svg})>[];
  final visibleDatasets = [
    for (final ds in scene.datasets)
      if (ds.visible) ds,
  ];
  for (final ds in visibleDatasets) {
    switch (ds) {
      case Surface3DDataset():
        final zSpan = math.max(1e-12, bounds.zSpan);
        final alpha = (ds.opacity * 0.92).clamp(0.0, 1.0);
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
            final fill = ds.solidColor ?? ds.colormap.sampleCss(t);
            drawList.add((
              depth: depth,
              svg:
                  '  <polygon points="${_f(p00.sx)},${_f(p00.sy)} ${_f(p10.sx)},${_f(p10.sy)} '
                  '${_f(p11.sx)},${_f(p11.sy)} ${_f(p01.sx)},${_f(p01.sy)}" '
                  'fill="$fill" fill-opacity="${_f(alpha)}" '
                  'stroke="#18181b" stroke-opacity="${ds.wireframe ? '0.45' : '0.14'}" stroke-width="0.5"/>',
            ));
          }
        }
      case Mesh3DDataset():
        final alpha = ds.opacity.clamp(0.0, 1.0);
        for (var i = 0; i + 2 < ds.indices.length; i += 3) {
          final i0 = ds.indices[i] * 3;
          final i1 = ds.indices[i + 1] * 3;
          final i2 = ds.indices[i + 2] * 3;
          final p0 = project(
            ds.positions[i0],
            ds.positions[i0 + 1],
            ds.positions[i0 + 2],
          );
          final p1 = project(
            ds.positions[i1],
            ds.positions[i1 + 1],
            ds.positions[i1 + 2],
          );
          final p2 = project(
            ds.positions[i2],
            ds.positions[i2 + 1],
            ds.positions[i2 + 2],
          );
          var nx = ds.normals[i0] + ds.normals[i1] + ds.normals[i2];
          var ny = ds.normals[i0 + 1] + ds.normals[i1 + 1] + ds.normals[i2 + 1];
          var nz = ds.normals[i0 + 2] + ds.normals[i1 + 2] + ds.normals[i2 + 2];
          final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
          if (nLen > 1e-12) {
            nx /= nLen;
            ny /= nLen;
            nz /= nLen;
          }
          final diff = (nx * 0.4 + ny * 0.5 + nz * 0.77).abs().clamp(0.0, 1.0);
          final shade = 0.4 + 0.6 * diff;
          final r =
              (((ds.colors[i0] + ds.colors[i1] + ds.colors[i2]) / 3.0) *
                      shade *
                      255)
                  .round()
                  .clamp(0, 255);
          final g =
              (((ds.colors[i0 + 1] + ds.colors[i1 + 1] + ds.colors[i2 + 1]) /
                          3.0) *
                      shade *
                      255)
                  .round()
                  .clamp(0, 255);
          final b =
              (((ds.colors[i0 + 2] + ds.colors[i1 + 2] + ds.colors[i2 + 2]) /
                          3.0) *
                      shade *
                      255)
                  .round()
                  .clamp(0, 255);
          drawList.add((
            depth: (p0.depth + p1.depth + p2.depth) / 3.0,
            svg:
                '  <polygon points="${_f(p0.sx)},${_f(p0.sy)} ${_f(p1.sx)},${_f(p1.sy)} ${_f(p2.sx)},${_f(p2.sy)}" '
                'fill="rgb($r,$g,$b)" fill-opacity="${_f(alpha)}" '
                'stroke="rgb($r,$g,$b)" stroke-opacity="${_f(alpha * 0.6)}" stroke-width="0.4"/>',
          ));
        }
        final wf = ds.wireframePositions;
        if (wf != null) {
          final wc = ds.wireframeColor ?? '#18181b';
          for (var i = 0; i + 5 < wf.length; i += 6) {
            final p0 = project(wf[i], wf[i + 1], wf[i + 2]);
            final p1 = project(wf[i + 3], wf[i + 4], wf[i + 5]);
            drawList.add((
              depth: 0.5 * (p0.depth + p1.depth) + 0.001,
              svg:
                  '  <line x1="${_f(p0.sx)}" y1="${_f(p0.sy)}" x2="${_f(p1.sx)}" y2="${_f(p1.sy)}" '
                  'stroke="$wc" stroke-opacity="0.45" stroke-width="0.7"/>',
            ));
          }
        }
      case Curve3DDataset():
        final n = math.min(ds.xs.length, math.min(ds.ys.length, ds.zs.length));
        final dashAttr = ds.dashed ? ' stroke-dasharray="5 3"' : '';
        final opAttr = ds.opacity < 0.99
            ? ' stroke-opacity="${_f(ds.opacity)}"'
            : '';
        for (var i = 0; i < n - 1; i++) {
          final x0 = ds.xs[i];
          final y0 = ds.ys[i];
          final z0 = ds.zs[i];
          final x1 = ds.xs[i + 1];
          final y1 = ds.ys[i + 1];
          final z1 = ds.zs[i + 1];
          if (!x0.isFinite ||
              !y0.isFinite ||
              !z0.isFinite ||
              !x1.isFinite ||
              !y1.isFinite ||
              !z1.isFinite) {
            continue;
          }
          final p0 = project(x0, y0, z0);
          final p1 = project(x1, y1, z1);
          drawList.add((
            depth: 0.5 * (p0.depth + p1.depth),
            svg:
                '  <line x1="${_f(p0.sx)}" y1="${_f(p0.sy)}" x2="${_f(p1.sx)}" y2="${_f(p1.sy)}" '
                'stroke="${ds.color}" stroke-width="${_f(ds.width)}" stroke-linecap="round"$opAttr$dashAttr/>',
          ));
        }
      case Points3DDataset():
        final n = math.min(ds.xs.length, math.min(ds.ys.length, ds.zs.length));
        final valueRange = finiteValueRange(ds.colorValues);
        for (var i = 0; i < n; i++) {
          final x = ds.xs[i];
          final y = ds.ys[i];
          final z = ds.zs[i];
          if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
          final p = project(x, y, z);
          final r = ds.radiusAt(i);
          final color = ds.colorAt(i, valueRange: valueRange);
          final alpha = ds.opacityAt(i);
          final strokeAttr = ds.stroke != null
              ? ' stroke="${ds.stroke}" stroke-width="1"'
              : '';
          final glyphSvg = switch (ds.shape) {
            PointShape.circle =>
              '  <circle cx="${_f(p.sx)}" cy="${_f(p.sy)}" r="${_f(r)}" '
                  'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
            PointShape.square =>
              '  <rect x="${_f(p.sx - r)}" y="${_f(p.sy - r)}" '
                  'width="${_f(r * 2)}" height="${_f(r * 2)}" '
                  'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
            PointShape.diamond =>
              '  <polygon points="${_f(p.sx)},${_f(p.sy - r * 1.2)} '
                  '${_f(p.sx + r * 1.2)},${_f(p.sy)} '
                  '${_f(p.sx)},${_f(p.sy + r * 1.2)} '
                  '${_f(p.sx - r * 1.2)},${_f(p.sy)}" '
                  'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
            PointShape.triangle =>
              '  <polygon points="${_f(p.sx)},${_f(p.sy - r * 1.2)} '
                  '${_f(p.sx + r * 1.15)},${_f(p.sy + r * 0.9)} '
                  '${_f(p.sx - r * 1.15)},${_f(p.sy + r * 0.9)}" '
                  'fill="$color" fill-opacity="${_f(alpha)}"$strokeAttr/>',
            PointShape.cross =>
              '  <g stroke="$color" stroke-opacity="${_f(alpha)}" '
                  'stroke-width="${_f(math.max(1.5, r * 0.4))}">'
                  '<line x1="${_f(p.sx - r)}" y1="${_f(p.sy - r)}" '
                  'x2="${_f(p.sx + r)}" y2="${_f(p.sy + r)}"/>'
                  '<line x1="${_f(p.sx + r)}" y1="${_f(p.sy - r)}" '
                  'x2="${_f(p.sx - r)}" y2="${_f(p.sy + r)}"/></g>',
          };
          drawList.add((depth: p.depth, svg: glyphSvg));
          final lbl = ds.labels != null && i < ds.labels!.length
              ? ds.labels![i]
              : null;
          if (lbl != null && lbl.isNotEmpty) {
            drawList.add((
              depth: p.depth + 0.01,
              svg:
                  '  <text x="${_f(p.sx + r + 3)}" y="${_f(p.sy - 3)}" '
                  'font-family="system-ui, -apple-system, sans-serif" font-size="10" '
                  'fill="$color">${escapeHtml(lbl)}</text>',
            ));
          }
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
              ds.scale *
              math.min(math.min(bounds.xSpan, bounds.ySpan), bounds.zSpan);
          final opAttr = ds.opacity < 0.99
              ? ' stroke-opacity="${_f(ds.opacity)}"'
              : '';
          for (final s in ds.samples) {
            final mag = s.magnitude;
            if (!mag.isFinite || mag <= 1e-12) continue;
            final norm = (mag / maxMag).clamp(0.0, 1.0);
            final f = step * (0.35 + 0.65 * norm) / mag;
            final p0 = project(s.x, s.y, s.z);
            final p1 = project(s.x + s.vx * f, s.y + s.vy * f, s.z + s.vz * f);
            final color = ds.color ?? ds.colormap.sampleCss(norm);
            drawList.add((
              depth: 0.5 * (p0.depth + p1.depth),
              svg:
                  '  <line x1="${_f(p0.sx)}" y1="${_f(p0.sy)}" '
                  'x2="${_f(p1.sx)}" y2="${_f(p1.sy)}" '
                  'stroke="$color" stroke-width="1.4" stroke-linecap="round"$opAttr/>',
            ));
          }
        }
    }
  }

  drawList.sort((a, b) => a.depth.compareTo(b.depth));
  for (final item in drawList) {
    buf.writeln(item.svg);
  }

  final xAxisMid = project(xMid, bounds.yMin, bounds.zMin);
  final yAxisMid = project(bounds.xMax, yMid, bounds.zMin);
  final zAxisMid = project(bounds.xMin, bounds.yMax, zMid);
  for (final (pos, label) in [
    (xAxisMid, scene.xAxis.label),
    (yAxisMid, scene.yAxis.label),
    (zAxisMid, scene.zAxis.label),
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

  final hasField = scene.datasets.any(
    (d) => d is Field2DDataset && d.showRaster,
  );
  if (!hasField && (scene.xAxis.min == null || scene.xAxis.max == null)) {
    if (scene.xAxis.scale == AxisScale.log10) {
      if (scene.xAxis.min == null && xMin > 0) xMin *= 0.9;
      if (scene.xAxis.max == null && xMax > 0) xMax *= 1.1;
    } else {
      final pad = (xMax - xMin) * 0.05;
      if (scene.xAxis.min == null) xMin -= pad;
      if (scene.xAxis.max == null) xMax += pad;
    }
  }
  if (!hasField && (scene.yAxis.min == null || scene.yAxis.max == null)) {
    if (scene.yAxis.scale == AxisScale.log10) {
      if (scene.yAxis.min == null && yMin > 0) yMin *= 0.9;
      if (scene.yAxis.max == null && yMax > 0) yMax *= 1.1;
    } else {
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
