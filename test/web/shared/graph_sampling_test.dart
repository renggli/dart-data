import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:test/scaffolding.dart';

import '../../../web/shared/graph/model/axis.dart';
import '../../../web/shared/graph/model/style.dart';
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

  group('2D Shape Samplers', () {
    test('buildRectangle2D produces closed rectangle corners and style', () {
      final rect = buildRectangle2D(
        id: 'r1',
        label: 'rect',
        xMin: -2,
        xMax: 3,
        yMin: 1,
        yMax: 5,
        color: '#3b82f6',
        stroke: '#1d4ed8',
        opacity: 0.75,
        fillOpacity: 0.3,
      );
      check(rect.xs.toList()).deepEquals([-2.0, 3.0, 3.0, -2.0]);
      check(rect.ys.toList()).deepEquals([1.0, 1.0, 5.0, 5.0]);
      check(rect.color).equals('#3b82f6');
      check(rect.stroke).equals('#1d4ed8');
      check(rect.fill).isTrue;
      check(rect.opacity).equals(0.75);
      check(rect.fillOpacity).equals(0.3);
      final b = rect.bounds!;
      check(b.xMin).equals(-2.0);
      check(b.xMax).equals(3.0);
      check(b.yMin).equals(1.0);
      check(b.yMax).equals(5.0);
    });

    test('sampleCircle2D samples closed circle with expected bounds', () {
      final circle = sampleCircle2D(
        id: 'c1',
        label: 'circle',
        cx: 1.0,
        cy: -2.0,
        radius: 3.0,
        color: '#10b981',
        segments: 64,
        fill: true,
        fillOpacity: 0.25,
        stroke: '#047857',
        opacity: 0.9,
      );
      check(circle.xs.length).equals(64);
      check(circle.ys.length).equals(64);
      check(circle.fill).isTrue;
      check(circle.opacity).equals(0.9);
      for (var i = 0; i < circle.xs.length; i++) {
        final dx = circle.xs[i] - 1.0;
        final dy = circle.ys[i] + 2.0;
        check(math.sqrt(dx * dx + dy * dy)).isCloseTo(3.0, 1e-9);
      }
      final b = circle.bounds!;
      check(b.xMin).isCloseTo(-2.0, 1e-2);
      check(b.xMax).isCloseTo(4.0, 1e-2);
      check(b.yMin).isCloseTo(-5.0, 1e-2);
      check(b.yMax).isCloseTo(1.0, 1e-2);
    });
  });

  group('3D Parametric, Polar, Complex, and Mesh Samplers', () {
    test('sampleParametricCurve3D samples vertices and breaks on NaN', () {
      final curve = sampleParametricCurve3D(
        id: 'helix',
        label: 'helix',
        fn: (t) => t == 0.0
            ? (x: double.nan, y: 0.0, z: 0.0)
            : (x: math.cos(t), y: math.sin(t), z: t),
        tMin: 0.0,
        tMax: 2 * math.pi,
        color: '#ef4444',
        samples: 50,
      );
      check(curve.xs.length).equals(50);
      check(curve.xs.first.isNaN).isTrue;
      check(curve.ys.first.isNaN).isTrue;
      check(curve.zs.first.isNaN).isTrue;
      final b = curve.bounds;
      check(b).isNotNull();
      check(b!.zMax).isCloseTo(2 * math.pi, 1e-6);
      check(b.xMin).isCloseTo(-1.0, 0.05);
      check(b.xMax).isCloseTo(1.0, 0.05);
    });

    test('sampleParametricSurface3D builds torus mesh with unit normals', () {
      final mesh = sampleParametricSurface3D(
        id: 'torus',
        label: 'torus',
        fn: (u, v) {
          const rMajor = 2.0;
          const rMinor = 0.5;
          return (
            x: (rMajor + rMinor * math.cos(v)) * math.cos(u),
            y: (rMajor + rMinor * math.cos(v)) * math.sin(u),
            z: rMinor * math.sin(v),
          );
        },
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: 0,
        vMax: 2 * math.pi,
        nu: 16,
        nv: 12,
        wireframe: true,
      );
      check(mesh.positions.length).equals(16 * 12 * 3);
      check(mesh.normals.length).equals(mesh.positions.length);
      check(mesh.colors.length).equals(mesh.positions.length);
      check(mesh.indices.isNotEmpty).isTrue;
      check(mesh.wireframePositions).isNotNull();
      final b = mesh.bounds!;
      check(b.xMin).isCloseTo(-2.5, 0.1);
      check(b.xMax).isCloseTo(2.5, 0.1);
      check(b.zMin).isCloseTo(-0.5, 0.05);
      check(b.zMax).isCloseTo(0.5, 0.05);
    });

    test('samplePolar3D supports spherical and cylindrical coordinates', () {
      final sphere = samplePolar3D(
        id: 'sph',
        label: 'r=2',
        fn: (theta, phi) => 2.0,
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: 0,
        vMax: math.pi,
        spherical: true,
        nu: 16,
        nv: 10,
      );
      final sb = sphere.bounds!;
      check(sb.xMax).isCloseTo(2.0, 0.1);
      check(sb.zMin).isCloseTo(-2.0, 0.1);
      check(sb.zMax).isCloseTo(2.0, 0.1);

      final cylinder = samplePolar3D(
        id: 'cyl',
        label: 'r=1.5',
        fn: (theta, z) => 1.5,
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: -1.0,
        vMax: 3.0,
        spherical: false,
        nu: 16,
        nv: 8,
      );
      final cb = cylinder.bounds!;
      check(cb.xMax).isCloseTo(1.5, 0.1);
      check(cb.zMin).isCloseTo(-1.0, 1e-6);
      check(cb.zMax).isCloseTo(3.0, 1e-6);
    });

    test('samplePolar3D welds periodic seam normals and polar-cap normals smoothly', () {
      const nu = 32;
      const nv = 24;
      final mesh = samplePolar3D(
        id: 'harmonic',
        label: 'harmonic',
        fn: (theta, phi) => 1.0 + 0.3 * math.sin(4 * phi) * math.cos(3 * theta),
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: 0,
        vMax: math.pi,
        spherical: true,
        nu: nu,
        nv: nv,
      );

      // Normals along the closed meridian seam theta = 0 (iu = 0) and
      // theta = 2*pi (iu = nu - 1) must match identically for every phi row.
      for (var iv = 0; iv < nv; iv++) {
        final a = (iv * nu) * 3;
        final b = (iv * nu + (nu - 1)) * 3;
        check(mesh.normals[a]).isCloseTo(mesh.normals[b], 1e-5);
        check(mesh.normals[a + 1]).isCloseTo(mesh.normals[b + 1], 1e-5);
        check(mesh.normals[a + 2]).isCloseTo(mesh.normals[b + 2], 1e-5);
      }

      // North pole (iv = 0) and south pole (iv = nv - 1) normals must be
      // unit length and consistently oriented with the adjacent latitude ring
      // (positive dot product, never flipped).
      for (var iu = 0; iu < nu; iu++) {
        final n0 = iu * 3;
        final n1 = (nu + iu) * 3;
        final lenNorth = math.sqrt(
          mesh.normals[n0] * mesh.normals[n0] +
              mesh.normals[n0 + 1] * mesh.normals[n0 + 1] +
              mesh.normals[n0 + 2] * mesh.normals[n0 + 2],
        );
        check(lenNorth).isCloseTo(1.0, 1e-4);
        final dotNorth =
            mesh.normals[n0] * mesh.normals[n1] +
            mesh.normals[n0 + 1] * mesh.normals[n1 + 1] +
            mesh.normals[n0 + 2] * mesh.normals[n1 + 2];
        check(dotNorth).isGreaterThan(0.2);

        final s0 = ((nv - 1) * nu + iu) * 3;
        final s1 = ((nv - 2) * nu + iu) * 3;
        final dotSouth =
            mesh.normals[s0] * mesh.normals[s1] +
            mesh.normals[s0 + 1] * mesh.normals[s1 + 1] +
            mesh.normals[s0 + 2] * mesh.normals[s1 + 2];
        check(dotSouth).isGreaterThan(0.2);
      }
    });

    test('sampleParametricSurface3D welds both U and V seams on a closed torus and leaves open spirals unwelded', () {
      const nu = 24;
      const nv = 18;
      final torus = sampleParametricSurface3D(
        id: 'torus-seam',
        label: 'torus',
        fn: (u, v) => (
          x: (2.0 + 0.6 * math.cos(v)) * math.cos(u),
          y: (2.0 + 0.6 * math.cos(v)) * math.sin(u),
          z: 0.6 * math.sin(v),
        ),
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: 0,
        vMax: 2 * math.pi,
        nu: nu,
        nv: nv,
      );
      for (var iv = 0; iv < nv; iv++) {
        final a = (iv * nu) * 3;
        final b = (iv * nu + (nu - 1)) * 3;
        check(torus.normals[a]).isCloseTo(torus.normals[b], 1e-5);
        check(torus.normals[a + 1]).isCloseTo(torus.normals[b + 1], 1e-5);
        check(torus.normals[a + 2]).isCloseTo(torus.normals[b + 2], 1e-5);
      }
      for (var iu = 0; iu < nu; iu++) {
        final a = iu * 3;
        final b = ((nv - 1) * nu + iu) * 3;
        check(torus.normals[a]).isCloseTo(torus.normals[b], 1e-5);
        check(torus.normals[a + 1]).isCloseTo(torus.normals[b + 1], 1e-5);
        check(torus.normals[a + 2]).isCloseTo(torus.normals[b + 2], 1e-5);
      }

      // Open spiral cylinder (r(0) != r(2*pi)) must not weld across the jump.
      final spiral = samplePolar3D(
        id: 'spiral',
        label: 'spiral',
        fn: (theta, z) => 1.0 + 0.4 * theta,
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: -1.0,
        vMax: 1.0,
        spherical: false,
        nu: 16,
        nv: 6,
      );
      const a = (3 * 16) * 3;
      const b = (3 * 16 + 15) * 3;
      final diff =
          (spiral.normals[a] - spiral.normals[b]).abs() +
          (spiral.normals[a + 1] - spiral.normals[b + 1]).abs();
      check(diff).isGreaterThan(0.05);

      // Origin-touching polar surface (both phi = 0 and phi = pi collapse to
      // (0, 0, 0)) must NOT weld north and south poles together as a V-seam.
      final spindle = samplePolar3D(
        id: 'spindle',
        label: 'sin(phi)',
        fn: (theta, phi) => math.sin(phi),
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: 0,
        vMax: math.pi,
        spherical: true,
        nu: 24,
        nv: 16,
      );
      final northZ = spindle.normals[2];
      final southZ = spindle.normals[(15 * 24) * 3 + 2];
      // Opposite hemispheres meeting at origin keep opposite Z normal signs.
      check(northZ * southZ).isLessThan(0.0);

      // Non-orientable Möbius strip seam has flipped normals (orientDot < 0);
      // normals must remain unit-length and not cancel to zero.
      final mobius = sampleParametricSurface3D(
        id: 'mobius',
        label: 'mobius',
        fn: (u, v) => (
          x: (1.0 + 0.5 * v * math.cos(0.5 * u)) * math.cos(u),
          y: (1.0 + 0.5 * v * math.cos(0.5 * u)) * math.sin(u),
          z: 0.5 * v * math.sin(0.5 * u),
        ),
        uMin: 0,
        uMax: 2 * math.pi,
        vMin: -1.0,
        vMax: 1.0,
        nu: 24,
        nv: 8,
      );
      for (var iv = 0; iv < 8; iv++) {
        final idx = (iv * 24) * 3;
        final len = math.sqrt(
          mobius.normals[idx] * mobius.normals[idx] +
              mobius.normals[idx + 1] * mobius.normals[idx + 1] +
              mobius.normals[idx + 2] * mobius.normals[idx + 2],
        );
        check(len).isCloseTo(1.0, 1e-4);
      }
    });

    test('sampleComplexLandscape3D clamps height and uses PhaseSwatch', () {
      final mesh = sampleComplexLandscape3D(
        id: 'c3d',
        label: '1/z',
        fn: (x, y) {
          final d = x * x + y * y;
          if (d == 0) return (re: double.nan, im: double.nan);
          return (re: x / d, im: -y / d);
        },
        xMin: -2,
        xMax: 2,
        yMin: -2,
        yMax: 2,
        grid: 16,
        maxHeight: 5.0,
      );
      check(mesh.swatch).isA<PhaseSwatch>();
      check(mesh.indices.isNotEmpty).isTrue;
      check(mesh.positions.length).equals(16 * 16 * 3);
      for (var i = 2; i < mesh.positions.length; i += 3) {
        final z = mesh.positions[i];
        if (z.isFinite) {
          check(z).isLessOrEqual(5.0001);
        }
      }
      // Verify colors stay normalized in [0, 1].
      for (final c in mesh.colors) {
        check(c).isGreaterOrEqual(0.0);
        check(c).isLessOrEqual(1.0);
      }
    });

    test('buildSphereMesh3D sets analytic outward unit normals and bounds', () {
      final sphere = buildSphereMesh3D(
        id: 's1',
        label: 'ball',
        cx: 1.0,
        cy: -1.0,
        cz: 2.0,
        radius: 1.5,
        color: '#3b82f6',
        segments: 16,
        opacity: 0.7,
        wireframe: true,
      );
      check(sphere.opacity).equals(0.7);
      check(sphere.wireframePositions).isNotNull();
      final b = sphere.bounds!;
      check(b.xMin).isCloseTo(-0.5, 0.1);
      check(b.xMax).isCloseTo(2.5, 0.1);
      check(b.yMin).isCloseTo(-2.5, 0.1);
      check(b.yMax).isCloseTo(0.5, 0.1);
      check(b.zMin).isCloseTo(0.5, 0.1);
      check(b.zMax).isCloseTo(3.5, 0.1);
      for (var i = 0; i < sphere.normals.length; i += 3) {
        final nx = sphere.normals[i];
        final ny = sphere.normals[i + 1];
        final nz = sphere.normals[i + 2];
        check(math.sqrt(nx * nx + ny * ny + nz * nz)).isCloseTo(1.0, 1e-4);
      }
    });

    test('buildBoxMesh3D constructs 6 faces with exact bounds', () {
      final box = buildBoxMesh3D(
        id: 'b1',
        label: 'cube',
        xMin: -1,
        xMax: 2,
        yMin: 0,
        yMax: 4,
        zMin: -2,
        zMax: 1,
        color: '#f59e0b',
        opacity: 0.6,
        wireframe: true,
      );
      check(box.positions.length).equals(6 * 4 * 3);
      check(box.indices.length).equals(6 * 6);
      check(box.wireframePositions).isNotNull();
      check(box.wireframePositions!.length).equals(12 * 6);
      final b = box.bounds!;
      check(b.xMin).equals(-1.0);
      check(b.xMax).equals(2.0);
      check(b.yMin).equals(0.0);
      check(b.yMax).equals(4.0);
      check(b.zMin).equals(-2.0);
      check(b.zMax).equals(1.0);
    });

    test(
      'buildClippedPlaneMesh3D clips to bounds and skips bounds contribution',
      () {
        const box = Bounds3D(
          xMin: -1,
          xMax: 1,
          yMin: -1,
          yMax: 1,
          zMin: -1,
          zMax: 1,
        );
        final plane = buildClippedPlaneMesh3D(
          id: 'pl',
          label: 'z=0',
          a: 0,
          b: 0,
          c: 1,
          d: 0,
          bounds: box,
          color: '#06b6d4',
          wireframe: true,
        );
        check(plane.contributesToBounds).isFalse;
        check(plane.indices.length).equals(6);
        check(plane.wireframePositions).isNotNull();

        final outside = buildClippedPlaneMesh3D(
          id: 'out',
          label: 'z=10',
          a: 0,
          b: 0,
          c: 1,
          d: 10,
          bounds: box,
          color: '#06b6d4',
        );
        check(outside.contributesToBounds).isFalse;
        check(outside.positions.isEmpty).isTrue;

        final degenerate = buildClippedPlaneMesh3D(
          id: 'deg',
          label: '0=0',
          a: 0,
          b: 0,
          c: 0,
          d: 0,
          bounds: box,
          color: '#06b6d4',
        );
        check(degenerate.contributesToBounds).isFalse;
        check(degenerate.positions.isEmpty).isTrue;
      },
    );

    test(
      'buildHistogram3DMesh creates bars colored by colormap or solidColor',
      () {
        final hist = buildHistogram3DMesh(
          id: 'h3',
          label: 'counts',
          xs: const [0.0, 0.0, 1.0, 1.0, 1.0],
          ys: const [0.0, 0.0, 1.0, 1.0, 1.0],
          bins: 2,
          colormap: Colormap.inferno,
        );
        check(hist.swatch).isA<GradientSwatch>();
        check(hist.indices.isNotEmpty).isTrue;
        check(hist.bounds).isNotNull();
        check(hist.bounds!.zMax).equals(3.0);

        final empty = buildHistogram3DMesh(
          id: 'he',
          label: 'empty',
          xs: const [double.nan],
          ys: const [double.nan],
          solidColor: '#ef4444',
        );
        check(empty.swatch).isA<LineSwatch>();
        check(empty.positions.isEmpty).isTrue;
      },
    );
  });
}
