import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:test/scaffolding.dart';

import '../../../web/shared/graph/model/axis.dart';
import '../../../web/shared/graph/model/dataset.dart';
import '../../../web/shared/graph/model/dataset_2d.dart';
import '../../../web/shared/graph/model/dataset_3d.dart';
import '../../../web/shared/graph/model/style.dart';
import '../../../web/shared/graph/sampling/sampler_3d.dart';
import '../../../web/shared/safe_eval.dart';

void main() {
  group('AxisConfig and Bounds', () {
    test('Bounds2D computes spans, validity, and union', () {
      const a = Bounds2D(xMin: -2, xMax: 2, yMin: -1, yMax: 3);
      const b = Bounds2D(
        xMin: 0,
        xMax: 5,
        yMin: -4,
        yMax: 1,
        y2Min: 0,
        y2Max: 10,
      );
      check(a.isValid).isTrue;
      check(a.xSpan).equals(4);
      check(a.ySpan).equals(4);
      check(a.y2Span).isNull;

      final combined = Bounds2D.union([a, b, null]);
      check(combined).isNotNull();
      check(combined!.xMin).equals(-2);
      check(combined.xMax).equals(5);
      check(combined.yMin).equals(-4);
      check(combined.yMax).equals(3);
      check(combined.y2Min).equals(0);
      check(combined.y2Max).equals(10);
      check(combined.y2Span).equals(10);
    });

    test('Bounds2D rejects degenerate or non-finite bounds', () {
      const zeroSpan = Bounds2D(xMin: 1, xMax: 1, yMin: 0, yMax: 2);
      const nanBounds = Bounds2D(xMin: double.nan, xMax: 1, yMin: 0, yMax: 2);
      check(zeroSpan.isValid).isFalse;
      check(nanBounds.isValid).isFalse;
      check(Bounds2D.union([zeroSpan, nanBounds])).isNull;
    });

    test('Bounds3D computes spans and union', () {
      const a = Bounds3D(
        xMin: -1,
        xMax: 1,
        yMin: -2,
        yMax: 2,
        zMin: 0,
        zMax: 4,
      );
      const b = Bounds3D(
        xMin: 0,
        xMax: 3,
        yMin: -1,
        yMax: 5,
        zMin: -2,
        zMax: 1,
      );
      final combined = Bounds3D.union([a, b]);
      check(combined).isNotNull();
      check(combined!.xMin).equals(-1);
      check(combined.xMax).equals(3);
      check(combined.yMin).equals(-2);
      check(combined.yMax).equals(5);
      check(combined.zMin).equals(-2);
      check(combined.zMax).equals(4);
      check(combined.zSpan).equals(6);
    });
  });

  group('Colormap and Style', () {
    test('all colormaps clamp inputs and return valid RGBA bytes', () {
      for (final map in Colormap.values) {
        for (final t in [-0.5, 0.0, 0.25, 0.5, 1.0, 1.5, double.nan]) {
          final c = map.sampleRgba(t);
          check(c.r).isGreaterOrEqual(0);
          check(c.r).isLessOrEqual(255);
          check(c.g).isGreaterOrEqual(0);
          check(c.g).isLessOrEqual(255);
          check(c.b).isGreaterOrEqual(0);
          check(c.b).isLessOrEqual(255);
          check(c.a).equals(255);
        }
        check(map.gradientStops(5).length).equals(5);
      }
    });

    test('default palette has distinct hex colors', () {
      check(defaultGraphPalette.length).isGreaterOrEqual(6);
      check(defaultGraphPalette.toSet().length)
          .equals(defaultGraphPalette.length);
    });
  });

  group('2D Datasets', () {
    test('Function2DDataset computes bounds and interpolates readout', () {
      const ds = Function2DDataset(
        id: 'f1',
        label: 'y = 2x',
        xs: [0.0, 1.0, 2.0],
        ys: [0.0, 2.0, 4.0],
        color: '#60a5fa',
      );
      check(ds.swatch).isA<LineSwatch>();
      final b = ds.bounds;
      check(b).isNotNull();
      check(b!.xMin).equals(0.0);
      check(b.yMax).equals(4.0);

      final r = ds.readout(const Probe2D(x: 0.5, y: 1.0));
      check(r).isNotNull();
      check(r!.valueText).equals('1.0000');
      check(ds.readout(const Probe2D(x: -1.0, y: 0.0))).isNull;
      check(ds.readout(const Probe3D(x: 0.5, y: 1.0, z: 0.0))).isNull;
    });

    test('Parametric2DDataset finds nearest point readout', () {
      const ds = Parametric2DDataset(
        id: 'p1',
        label: 'circle',
        ts: [0.0, 1.0, 2.0],
        xs: [1.0, 0.0, -1.0],
        ys: [0.0, 1.0, 0.0],
        color: '#f472b6',
      );
      final r = ds.readout(const Probe2D(x: 0.1, y: 0.9));
      check(r).isNotNull();
      check(r!.detailText).equals('t = 1.0000');
    });

    test('Field2DDataset computes scalar and vector readouts', () {
      final ds = Field2DDataset(
        id: 'fld',
        label: 'field',
        cols: 2,
        rows: 2,
        domain: const Bounds2D(xMin: 0, xMax: 1, yMin: 0, yMax: 1),
        samples: const [
          Field2DSample(x: 0, y: 0, u: 1, v: 0, scalar: 1),
          Field2DSample(x: 1, y: 0, u: 0, v: 2, scalar: 2),
          Field2DSample(x: 0, y: 1, u: -1, v: 0, scalar: 1),
          Field2DSample(x: 1, y: 1, u: 0, v: -2, scalar: 2),
        ],
        showVectors: true,
        rgbaPixels: Uint8List(16),
      );
      final r = ds.readout(const Probe2D(x: 0.95, y: 0.05));
      check(r).isNotNull();
      check(r!.valueText).equals('(0.0000, 2.0000)');
      check(r.detailText).equals('|v| = 2.0000');
      check(ds.readout(const Probe2D(x: 2.0, y: 0.5))).isNull;
    });

    test('Scene2D computes union bounds of visible datasets', () {
      const scene = Scene2D(
        datasets: [
          Function2DDataset(
            id: 'a',
            label: 'a',
            xs: [0, 2],
            ys: [0, 4],
            color: '#60a5fa',
          ),
          Function2DDataset(
            id: 'b',
            label: 'b',
            xs: [-10, 10],
            ys: [-10, 10],
            color: '#f472b6',
            visible: false,
          ),
        ],
      );
      final b = scene.computeBounds();
      check(b).isNotNull();
      check(b!.xMin).equals(0);
      check(b.xMax).equals(2);
    });
  });

  group('3D Datasets', () {
    test('Surface3DDataset computes bounds and Z readout', () {
      const ds = Surface3DDataset(
        id: 's1',
        label: 'plane',
        nx: 2,
        ny: 2,
        xs: [0.0, 1.0],
        ys: [0.0, 1.0],
        zs: [0.0, 1.0, 2.0, 3.0],
      );
      final b = ds.bounds;
      check(b).isNotNull();
      check(b!.zMin).equals(0.0);
      check(b.zMax).equals(3.0);
      final r = ds.readout(const Probe3D(x: 1.0, y: 1.0, z: 3.0));
      check(r).isNotNull();
      check(r!.valueText).equals('z = 3.0000');
    });

    test(
      'VectorField3DDataset computes bounds, readouts, and Scene3D bounds',
      () {
        const vf = VectorField3DDataset(
          id: 'vf3',
          label: 'vf',
          samples: [Field3DSample(x: 0, y: 0, z: 0, vx: 3, vy: 4, vz: 0)],
        );
        final r = vf.readout(const Probe3D(x: 0, y: 0, z: 0));
        check(r).isNotNull();
        check(r!.detailText).equals('|v| = 5.0000');

        const scene = Scene3D(datasets: [vf]);
        check(scene.computeBounds()).isNotNull();

        const pts = Points3DDataset(
          id: 'p',
          label: 'P',
          xs: [10.0, 20.0],
          ys: [-4.0, 4.0],
          zs: [1.0, 3.0],
          color: '#3b82f6',
        );
        const zOverride = Scene3D(
          datasets: [pts],
          zAxis: AxisConfig(label: 'z', min: 0.0, max: 30.0),
        );
        final zb = zOverride.computeBounds()!;
        check(zb.xMin).equals(10.0);
        check(zb.xMax).equals(20.0);
        check(zb.yMin).equals(-4.0);
        check(zb.yMax).equals(4.0);
        check(zb.zMin).equals(0.0);
        check(zb.zMax).equals(30.0);

        const xyOverride = Scene3D(
          datasets: [pts],
          xAxis: AxisConfig(label: 'x', min: -5.0, max: 5.0),
          yAxis: AxisConfig(label: 'y', min: -5.0, max: 5.0),
        );
        final xyb = xyOverride.computeBounds()!;
        check(xyb.xMin).equals(-5.0);
        check(xyb.xMax).equals(5.0);
        check(xyb.yMin).equals(-5.0);
        check(xyb.yMax).equals(5.0);
        check(xyb.zMin).equals(1.0);
        check(xyb.zMax).equals(3.0);

        const emptyPartial = Scene3D(
          datasets: [],
          zAxis: AxisConfig(label: 'z', min: 0.0, max: 1.0),
        );
        check(emptyPartial.computeBounds()).isNull;
      },
    );
  });

  group('computeNiceStep, computeNiceTicks, boundsFromPoints, and safeEval', () {
    test(
      'computeNiceStep chooses 1-2-5 steps and handles degenerate spans',
      () {
        check(computeNiceStep(10.0, 5)).equals(2.0);
        check(computeNiceStep(100.0, 10)).equals(10.0);
        check(computeNiceStep(0.0, 10)).equals(0.01);
        check(computeNiceStep(0.0, 10, isInteger: true)).equals(1.0);
        check(computeNiceStep(2.0, 10, isInteger: true)).equals(1.0);
        check(computeNiceStep(double.infinity, 5)).equals(0.01);
      },
    );

    test(
      'computeNiceTicks generates linear, integer, and log10 ticks safely',
      () {
        check(computeNiceTicks(0.0, 10.0, 5))
            .deepEquals([0.0, 2.0, 4.0, 6.0, 8.0, 10.0]);
        check(computeNiceTicks(0.0, 3.0, 10, isInteger: true))
            .deepEquals([0.0, 1.0, 2.0, 3.0]);
        check(
          computeNiceTicks(
            1.0,
            1000.0,
            5,
            scale: AxisScale.log10,
            includeLogSubticks: false,
          ),
        ).deepEquals([1.0, 10.0, 100.0, 1000.0]);
        final withSubticks = computeNiceTicks(
          1.0,
          10.0,
          5,
          scale: AxisScale.log10,
        );
        check(withSubticks).deepEquals([1.0, 2.0, 5.0, 10.0]);
        check(computeNiceTicks(5.0, 5.0, 5)).isEmpty;
        check(computeNiceTicks(-1e308, 1e308, 5)).isEmpty;
      },
    );

    test(
      'boundsFromPoints ignores non-finite points and pads degenerate ranges',
      () {
        check(boundsFromPoints([double.nan], [1.0])).isNull;
        final single = boundsFromPoints([2.0], [3.0]);
        check(single).isNotNull();
        check(single!.xMin).equals(1.5);
        check(single.xMax).equals(2.5);
        check(single.yMin).equals(2.5);
        check(single.yMax).equals(3.5);

        final right = boundsFromPoints(
          [0.0, 1.0],
          [10.0, 20.0],
          yAxis: YAxisSide.right,
        );
        check(right).isNotNull();
        check(right!.y2Min).equals(10.0);
        check(right.y2Max).equals(20.0);
      },
    );

    test('safeEval returns value or null on expected domain errors', () {
      check(safeEval(() => 42)).equals(42);
      check(safeEval<int>(() => throw ArgumentError('bad'))).isNull;
      check(safeEval<int>(() => throw StateError('bad'))).isNull;
      check(safeEval<int>(() => throw UnsupportedError('bad'))).isNull;
      check(safeEval<int>(() => throw const FormatException('bad'))).isNull;
    });

    test(
      'covers formatting, swatches, Bounds2D.copyWith, and lazy field readouts',
      () {
        check(formatGraphNumber(1e-6)).contains('e');
        check(formatGraphNumber(3.14159, precision: 2)).equals('3.14');

        const b = Bounds2D(xMin: 0, xMax: 1, yMin: 2, yMax: 3);
        final b2 = b.copyWith(xMax: 5, y2Min: 0, y2Max: 10);
        check(b2.xMax).equals(5.0);
        check(b2.y2Max).equals(10.0);

        check(computeNiceStep(6.0, 1)).equals(5.0);
        check(
          computeNiceTicks(
            1.0,
            1e20,
            4,
            scale: AxisScale.log10,
            maxTicks: 4,
            includeLogSubticks: false,
          ).length,
        ).isLessOrEqual(4);

        const scatter = Points2DDataset(
          id: 'sc',
          label: 'sc',
          xs: [0.0, 2.0],
          ys: [1.0, 5.0],
          color: '#000',
          radii: [3.0, 6.0],
          shape: PointShape.diamond,
          labels: ['A', 'B'],
        );
        check(scatter.swatch).isA<MarkerSwatch>();
        check(scatter.readout(const Probe2D(x: 1.9, y: 5.0))?.valueText)
            .equals('(2.0000, 5.0000)');
        check(scatter.readout(const Probe2D(x: 1.9, y: 5.0))?.detailText)
            .equals('B');

        const colorMapped = Points2DDataset(
          id: 'cm',
          label: 'cm',
          xs: [0.0, 1.0],
          ys: [0.0, 1.0],
          color: '#000',
          colormap: Colormap.plasma,
          colorValues: [10.0, 20.0],
        );
        check(colorMapped.swatch).isA<GradientSwatch>();
        check(colorMapped.colorAt(0)).equals(Colormap.plasma.sampleCss(0.0));
        check(colorMapped.colorAt(1)).equals(Colormap.plasma.sampleCss(1.0));

        const shapeDs = Shape2DDataset(
          id: 'sh',
          label: 'rect',
          xs: [0.0, 2.0, 2.0, 0.0],
          ys: [1.0, 1.0, 3.0, 3.0],
          color: '#3b82f6',
        );
        check(shapeDs.bounds?.xMax).equals(2.0);
        check(shapeDs.bounds?.yMax).equals(3.0);

        const curve3d = Curve3DDataset(
          id: 'c3',
          label: 'helix',
          xs: [0.0, 1.0],
          ys: [0.0, 2.0],
          zs: [0.0, 3.0],
          ts: [0.0, 1.0],
          color: '#ef4444',
        );
        check(curve3d.bounds).isNotNull();
        check(curve3d.bounds!.zMax).isGreaterThan(2.9);
        check(
          curve3d.readout(const Probe3D(x: 1.0, y: 2.0, z: 3.0))?.detailText,
        ).equals('t = 1.0000');

        const pts3d = Points3DDataset(
          id: 'p3',
          label: 'pts3',
          xs: [1.0, -1.0],
          ys: [2.0, 0.0],
          zs: [3.0, -2.0],
          color: '#10b981',
          labels: ['Peak', 'Low'],
        );
        check(pts3d.readout(const Probe3D(x: 1.0, y: 2.0, z: 3.0))?.detailText)
            .equals('Peak');

        final withEval = Function2DDataset(
          id: 'ev',
          label: 'ev',
          xs: const [0.0, 1.0],
          ys: const [0.0, 1.0],
          color: '#000',
          evaluator: (x) => x * 3,
        );
        check(withEval.readout(const Probe2D(x: 2.0, y: 0.0))?.valueText)
            .equals('6.0000');

        const stepDs = Function2DDataset(
          id: 'st',
          label: 'st',
          xs: [0.0, 2.0],
          ys: [10.0, 20.0],
          color: '#000',
          mode: CurveRenderMode.stem,
        );
        check(stepDs.readout(const Probe2D(x: 0.2, y: 0.0))?.valueText)
            .equals('10.0000');
        check(stepDs.readout(const Probe2D(x: 1.9, y: 0.0))?.valueText)
            .equals('20.0000');

        const param = Parametric2DDataset(
          id: 'p',
          label: 'p',
          xs: [0.0, 1.0],
          ys: [0.0, 1.0],
          ts: [0.0, 1.0],
          color: '#000',
        );
        check(param.swatch).isA<LineSwatch>();

        late final Field2DDataset field;
        field = Field2DDataset.lazy(
          id: 'f',
          label: 'f',
          domain: const Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1),
          evaluator: (x, y) => Field2DSample(x: x, y: y, scalar: x + y),
          resampler: (_, {cols, rows}) => field,
          colormap: Colormap.viridis,
        );
        check(field.swatch).isA<GradientSwatch>();
        check(field.bounds).isNotNull();
        check(field.readout(const Probe2D(x: 0.5, y: 0.5))?.valueText)
            .equals('1.0000');

        const emptyScene2D = Scene2D(
          datasets: [],
          initialBounds: Bounds2D(xMin: -2, xMax: 2, yMin: -2, yMax: 2),
        );
        check(emptyScene2D.computeBounds()?.xMax).equals(2.0);

        const surf = Surface3DDataset(
          id: 's',
          label: 's',
          nx: 1,
          ny: 1,
          xs: [0.0],
          ys: [0.0],
          zs: [0.0],
        );
        check(surf.swatch).isA<GradientSwatch>();
        const vf3 = VectorField3DDataset(
          id: 'v',
          label: 'v',
          samples: [Field3DSample(x: 0, y: 0, z: 0, vx: 1, vy: 0, vz: 0)],
        );
        check(vf3.swatch).isA<GradientSwatch>();
        const emptyScene3D = Scene3D(
          datasets: [],
          initialBounds: Bounds3D(
            xMin: -1,
            xMax: 1,
            yMin: -1,
            yMax: 1,
            zMin: -1,
            zMax: 1,
          ),
        );
        check(emptyScene3D.computeBounds()?.zMax).equals(1.0);

        // Parametric2DDataset respects right YAxisSide bounds.
        const rightParam = Parametric2DDataset(
          id: 'p-right',
          label: 'p-right',
          ts: [0.0, 1.0],
          xs: [0.0, 2.0],
          ys: [10.0, 20.0],
          color: '#10b981',
          yAxis: YAxisSide.right,
        );
        final rpb = rightParam.bounds!;
        check(rpb.y2Min).equals(10.0);
        check(rpb.y2Max).equals(20.0);

        // Field2DDataset with solid color uses LineSwatch and stores scale.
        const solidField = Field2DDataset(
          id: 'vf-solid',
          label: 'vf',
          cols: 2,
          rows: 2,
          domain: Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1),
          color: '#ef4444',
          scale: 2.0,
          showVectors: true,
          showRaster: false,
        );
        check(solidField.swatch).isA<LineSwatch>();
        check((solidField.swatch as LineSwatch).color).equals('#ef4444');
        check(solidField.scale).equals(2.0);
      },
    );
  });

  group('sortTrianglesBackToFront', () {
    test('orders sphere triangles in non-increasing camera depth', () {
      final sphere = buildSphereMesh3D(
        id: 'sph',
        label: 'sphere',
        cx: 0,
        cy: 0,
        cz: 0,
        radius: 1.0,
        color: '#3b82f6',
        segments: 16,
        opacity: 0.85,
      );
      final triCount = sphere.indices.length ~/ 3;
      final centroids = Float32List(triCount * 3);
      for (var t = 0; t < triCount; t++) {
        final i0 = sphere.indices[t * 3] * 3;
        final i1 = sphere.indices[t * 3 + 1] * 3;
        final i2 = sphere.indices[t * 3 + 2] * 3;
        centroids[t * 3] =
            (sphere.positions[i0] +
                sphere.positions[i1] +
                sphere.positions[i2]) /
            3.0;
        centroids[t * 3 + 1] =
            (sphere.positions[i0 + 1] +
                sphere.positions[i1 + 1] +
                sphere.positions[i2 + 1]) /
            3.0;
        centroids[t * 3 + 2] =
            (sphere.positions[i0 + 2] +
                sphere.positions[i1 + 2] +
                sphere.positions[i2 + 2]) /
            3.0;
      }
      final triDsIdx = Uint16List(triCount);
      final depths = Float32List(triCount);
      final order = <int>[];
      final outIndices = Uint32List(sphere.indices.length);

      for (final (fx, fy, fz) in const [
        (1.0, 0.0, 0.0),
        (0.0, 1.0, 0.0),
        (-0.6, 0.5, -0.6245),
      ]) {
        final written = sortTrianglesBackToFront(
          triIndices: sphere.indices,
          triCentroids: centroids,
          triDsIdx: triDsIdx,
          dsVisible: const [true],
          fwdX: fx,
          fwdY: fy,
          fwdZ: fz,
          scratchDepths: depths,
          scratchOrder: order,
          outIndices: outIndices,
        );
        check(written).equals(sphere.indices.length);
        var prevDepth = double.infinity;
        for (var t = 0; t < triCount; t++) {
          final i0 = outIndices[t * 3] * 3;
          final i1 = outIndices[t * 3 + 1] * 3;
          final i2 = outIndices[t * 3 + 2] * 3;
          final cx =
              (sphere.positions[i0] +
                  sphere.positions[i1] +
                  sphere.positions[i2]) /
              3.0;
          final cy =
              (sphere.positions[i0 + 1] +
                  sphere.positions[i1 + 1] +
                  sphere.positions[i2 + 1]) /
              3.0;
          final cz =
              (sphere.positions[i0 + 2] +
                  sphere.positions[i1 + 2] +
                  sphere.positions[i2 + 2]) /
              3.0;
          final d = cx * fx + cy * fy + cz * fz;
          check(d).isLessOrEqual(prevDepth + 1e-6);
          prevDepth = d;
        }
      }
    });

    test('excludes hidden datasets and sorts mixed box and sphere meshes', () {
      final box = buildBoxMesh3D(
        id: 'box',
        label: 'box',
        xMin: -1.5,
        xMax: 1.5,
        yMin: -1.5,
        yMax: 1.5,
        zMin: -1.5,
        zMax: 1.5,
        color: '#64748b',
        opacity: 0.2,
      );
      final sphere = buildSphereMesh3D(
        id: 'sph',
        label: 'sphere',
        cx: 0,
        cy: 0,
        cz: 0,
        radius: 1.0,
        color: '#3b82f6',
        segments: 12,
        opacity: 0.85,
      );

      final vOffset = box.positions.length ~/ 3;
      final boxTris = box.indices.length ~/ 3;
      final sphTris = sphere.indices.length ~/ 3;
      final totalTris = boxTris + sphTris;
      final combinedIndices = Uint32List(totalTris * 3);
      final combinedCentroids = Float32List(totalTris * 3);
      final combinedDsIdx = Uint16List(totalTris);

      for (var t = 0; t < boxTris; t++) {
        for (var k = 0; k < 3; k++) {
          combinedIndices[t * 3 + k] = box.indices[t * 3 + k];
        }
        final i0 = box.indices[t * 3] * 3;
        final i1 = box.indices[t * 3 + 1] * 3;
        final i2 = box.indices[t * 3 + 2] * 3;
        combinedCentroids[t * 3] =
            (box.positions[i0] + box.positions[i1] + box.positions[i2]) / 3.0;
        combinedCentroids[t * 3 + 1] =
            (box.positions[i0 + 1] +
                box.positions[i1 + 1] +
                box.positions[i2 + 1]) /
            3.0;
        combinedCentroids[t * 3 + 2] =
            (box.positions[i0 + 2] +
                box.positions[i1 + 2] +
                box.positions[i2 + 2]) /
            3.0;
        combinedDsIdx[t] = 0;
      }
      for (var t = 0; t < sphTris; t++) {
        final dst = boxTris + t;
        for (var k = 0; k < 3; k++) {
          combinedIndices[dst * 3 + k] = vOffset + sphere.indices[t * 3 + k];
        }
        final i0 = sphere.indices[t * 3] * 3;
        final i1 = sphere.indices[t * 3 + 1] * 3;
        final i2 = sphere.indices[t * 3 + 2] * 3;
        combinedCentroids[dst * 3] =
            (sphere.positions[i0] +
                sphere.positions[i1] +
                sphere.positions[i2]) /
            3.0;
        combinedCentroids[dst * 3 + 1] =
            (sphere.positions[i0 + 1] +
                sphere.positions[i1 + 1] +
                sphere.positions[i2 + 1]) /
            3.0;
        combinedCentroids[dst * 3 + 2] =
            (sphere.positions[i0 + 2] +
                sphere.positions[i1 + 2] +
                sphere.positions[i2 + 2]) /
            3.0;
        combinedDsIdx[dst] = 1;
      }

      final depths = Float32List(totalTris);
      final order = <int>[];
      final outIndices = Uint32List(totalTris * 3);

      // Hide sphere -> only box triangles written.
      final boxOnly = sortTrianglesBackToFront(
        triIndices: combinedIndices,
        triCentroids: combinedCentroids,
        triDsIdx: combinedDsIdx,
        dsVisible: const [true, false],
        fwdX: 0,
        fwdY: 0,
        fwdZ: -1,
        scratchDepths: depths,
        scratchOrder: order,
        outIndices: outIndices,
      );
      check(boxOnly).equals(boxTris * 3);

      // Both visible -> z = +1.5 box face precedes sphere precedes z = -1.5 box face.
      final both = sortTrianglesBackToFront(
        triIndices: combinedIndices,
        triCentroids: combinedCentroids,
        triDsIdx: combinedDsIdx,
        dsVisible: const [true, true],
        fwdX: 0,
        fwdY: 0,
        fwdZ: -1,
        scratchDepths: depths,
        scratchOrder: order,
        outIndices: outIndices,
      );
      check(both).equals(totalTris * 3);
      // First triangle should belong to the box (back face at z = +1.5).
      check(order.first).isLessThan(boxTris);
      // Last triangle should belong to the box (front face at z = -1.5).
      check(order.last).isLessThan(boxTris);
    });
  });
}
