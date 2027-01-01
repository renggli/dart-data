import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:test/scaffolding.dart';

import '../../../web/shared/graph/model/axis.dart';
import '../../../web/shared/graph/sampling/oklch.dart';
import '../../../web/shared/graph/sampling/sampler_2d.dart';
import '../../../web/shared/graph/sampling/sampler_3d.dart';

void main() {
  group('OKLCH and Domain Coloring', () {
    test('oklchToSrgb returns clamped byte channels', () {
      final black = oklchToSrgb(0.0, 0.0, 0.0);
      final white = oklchToSrgb(1.0, 0.0, 0.0);
      check(black.r).equals(0);
      check(white.r).equals(255);
      check(white.g).equals(255);
      check(white.b).equals(255);
    });

    test('sampleComplexDomainGrid handles poles, zeros, and finite values', () {
      final ds = sampleComplexDomainGrid(
        id: 'c1',
        label: '1/z',
        fn: (x, y) {
          final d = x * x + y * y;
          if (d == 0) return (re: double.nan, im: double.nan);
          return (re: x / d, im: -y / d);
        },
        domain: const Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1),
        cols: 12,
        rows: 12,
      );
      check(ds.rgbaPixels).isNotNull();
      check(ds.rgbaPixels!.length).equals(12 * 12 * 4);
      check(ds.samples.length).equals(144);
    });
  });

  group('2D Samplers', () {
    test(
      'sampleFunction2D refines high-curvature regions and breaks poles',
      () {
        final ds = sampleFunction2D(
          id: 'tan',
          label: '1 / x',
          fn: (x) => x == 0 ? double.nan : 1.0 / x,
          xMin: -2.0,
          xMax: 2.0,
          color: '#60a5fa',
          baseSamples: 32,
        );
        check(ds.xs.length).isGreaterThan(32);
        check(ds.ys.any((y) => y.isNaN)).isTrue;
      },
    );

    test('sampleFunction2D retains evaluator for viewport resampling', () {
      final ds = sampleFunction2D(
        id: 'sin',
        label: 'sin(x)',
        fn: math.sin,
        xMin: -4.0,
        xMax: 4.0,
        color: '#60a5fa',
      );
      check(ds.evaluator).isNotNull();
      check(ds.xs.first).equals(-4.0);
      check(ds.xs.last).equals(4.0);
    });

    test('sampleParametric2D samples unit circle', () {
      final ds = sampleParametric2D(
        id: 'circle',
        label: 'circle',
        fn: (t) => (x: math.cos(t), y: math.sin(t)),
        tMin: 0,
        tMax: 2 * math.pi,
        color: '#f472b6',
        samples: 64,
      );
      check(ds.xs.length).equals(64);
      final b = ds.bounds;
      check(b).isNotNull();
      check(b!.xMin).isCloseTo(-1.0, 0.05);
      check(b.xMax).isCloseTo(1.0, 0.05);
    });

    test('sampleScalarField2D and sampleVectorField2D populate grids', () {
      const domain = Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1);
      final scalar = sampleScalarField2D(
        id: 'heat',
        label: 'x^2 + y^2',
        fn: (x, y) => x * x + y * y,
        domain: domain,
        cols: 10,
        rows: 10,
      );
      check(scalar.rgbaPixels).isNotNull();
      check(scalar.rgbaPixels!.length).equals(400);

      final vec = sampleVectorField2D(
        id: 'vf',
        label: '(-y, x)',
        fn: (x, y) => (u: -y, v: x),
        domain: domain,
        cols: 5,
        rows: 5,
      );
      check(vec.showVectors).isTrue;
      check(vec.samples.length).equals(25);
      final resampled = vec.resampler!(domain, cols: 240, rows: 180);
      check(resampled.cols).equals(5);
      check(resampled.rows).equals(5);
      check(resampled.samples.length).equals(25);
    });

    test('sampleComplexDomainGrid evaluates fn once per grid point', () {
      var calls = 0;
      final ds = sampleComplexDomainGrid(
        id: 'c',
        label: 'z',
        fn: (x, y) {
          calls++;
          return (re: x, im: y);
        },
        domain: const Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1),
        cols: 6,
        rows: 5,
      );
      check(calls).equals(30);
      check(ds.samples.length).equals(30);
      check(ds.rgbaPixels!.length).equals(30 * 4);
    });
  });

  group('3D Samplers', () {
    test('sampleSurface3D and sampleVectorField3D', () {
      final surf = sampleSurface3D(
        id: 's',
        label: 'x*y',
        fn: (x, y) => x * y,
        xMin: -1,
        xMax: 1,
        yMin: -1,
        yMax: 1,
        nx: 8,
        ny: 8,
      );
      check(surf.zs.length).equals(64);
      check(surf.bounds).isNotNull();

      final vf = sampleVectorField3D(
        id: 'vf3',
        label: 'radial',
        fn: (x, y, z) => (vx: x, vy: y, vz: z),
        xMin: -1,
        xMax: 1,
        yMin: -1,
        yMax: 1,
        zMin: -1,
        zMax: 1,
        nx: 3,
        ny: 3,
        nz: 3,
      );
      check(vf.samples.length).equals(27);
    });

    test('covers lazy field samplers, non-finite pixels, vector heatmaps, and complex lazy eval', () {
      const domain = Bounds2D(xMin: -1, xMax: 1, yMin: -1, yMax: 1);

      // Lazy scalar field + resample + evalAt + non-finite pixel
      final lazyScalar = sampleScalarField2D(
        id: 'ls',
        label: 'ls',
        fn: (x, y) => x == 0 ? double.nan : x + y,
        domain: domain,
        cols: 3,
        rows: 3,
        lazy: true,
      );
      check(lazyScalar.evaluator!(0.5, 0.5).scalar).equals(1.0);
      final sampledScalar = lazyScalar.resampler!(domain, cols: 3, rows: 3);
      check(sampledScalar.rgbaPixels).isNotNull();

      // Vector field with heatmap enabled + non-finite point
      final vecHeat = sampleVectorField2D(
        id: 'vh',
        label: 'vh',
        fn: (x, y) => x == 0 ? (u: double.nan, v: 0.0) : (u: -y, v: x),
        domain: domain,
        cols: 3,
        rows: 3,
        showRaster: true,
      );
      check(vecHeat.rgbaPixels).isNotNull();
      check(vecHeat.rgbaPixels!.length).equals(3 * 3 * 4);

      // Lazy complex domain grid + evalAt + resample
      final lazyComplex = sampleComplexDomainGrid(
        id: 'lc',
        label: 'lc',
        fn: (x, y) => (re: x, im: y),
        domain: domain,
        cols: 4,
        rows: 4,
        lazy: true,
      );
      check(lazyComplex.evaluator!(1.0, 0.0).scalar).equals(1.0);
      final resampledComplex = lazyComplex.resampler!(domain, cols: 4, rows: 4);
      check(resampledComplex.rgbaPixels!.length).equals(4 * 4 * 4);
    });
  });
}
