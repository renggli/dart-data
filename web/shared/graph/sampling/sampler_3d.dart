import 'dart:math' as math;
import 'dart:typed_data';

import '../../safe_eval.dart';
import '../model/axis.dart';
import '../model/dataset_3d.dart';
import '../model/style.dart';
import 'oklch.dart';

/// Samples a 3D heightfield surface `z = fn(x, y)` on a rectilinear `(nx, ny)` grid.
Surface3DDataset sampleSurface3D({
  required String id,
  required String label,
  required double Function(double x, double y) fn,
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
  int nx = 48,
  int ny = 48,
  Colormap colormap = Colormap.viridis,
  String? solidColor,
  double opacity = 1.0,
  bool wireframe = false,
  bool visible = true,
}) {
  final safeNx = math.max(2, nx);
  final safeNy = math.max(2, ny);
  final xs = Float64List(safeNx);
  final ys = Float64List(safeNy);
  final zs = Float64List(safeNx * safeNy);

  final dx = (xMax - xMin) / (safeNx - 1);
  final dy = (yMax - yMin) / (safeNy - 1);
  for (var i = 0; i < safeNx; i++) {
    xs[i] = i == safeNx - 1 ? xMax : xMin + i * dx;
  }
  for (var j = 0; j < safeNy; j++) {
    ys[j] = j == safeNy - 1 ? yMax : yMin + j * dy;
  }

  for (var j = 0; j < safeNy; j++) {
    final y = ys[j];
    for (var i = 0; i < safeNx; i++) {
      final x = xs[i];
      final v = safeEval(() => fn(x, y));
      zs[j * safeNx + i] = v != null && v.isFinite ? v : double.nan;
    }
  }

  return Surface3DDataset(
    id: id,
    label: label,
    nx: safeNx,
    ny: safeNy,
    xs: xs,
    ys: ys,
    zs: zs,
    colormap: colormap,
    solidColor: solidColor,
    opacity: opacity,
    wireframe: wireframe,
    visible: visible,
  );
}

/// Samples a 3D vector field `(vx, vy, vz)` on a regular `(nx, ny, nz)` grid.
VectorField3DDataset sampleVectorField3D({
  required String id,
  required String label,
  required ({double vx, double vy, double vz}) Function(
    double x,
    double y,
    double z,
  )
  fn,
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
  required double zMin,
  required double zMax,
  int nx = 6,
  int ny = 6,
  int nz = 6,
  Colormap colormap = Colormap.plasma,
  String? color,
  double opacity = 1.0,
  double scale = 1.0,
  bool visible = true,
}) {
  final safeNx = math.max(2, nx);
  final safeNy = math.max(2, ny);
  final safeNz = math.max(2, nz);
  final samples = <Field3DSample>[];

  for (var k = 0; k < safeNz; k++) {
    final z = zMin + (k / (safeNz - 1)) * (zMax - zMin);
    for (var j = 0; j < safeNy; j++) {
      final y = yMin + (j / (safeNy - 1)) * (yMax - yMin);
      for (var i = 0; i < safeNx; i++) {
        final x = xMin + (i / (safeNx - 1)) * (xMax - xMin);
        final v = safeEval(() => fn(x, y, z));
        if (v != null && v.vx.isFinite && v.vy.isFinite && v.vz.isFinite) {
          samples.add(
            Field3DSample(x: x, y: y, z: z, vx: v.vx, vy: v.vy, vz: v.vz),
          );
        }
      }
    }
  }

  return VectorField3DDataset(
    id: id,
    label: label,
    samples: samples,
    colormap: colormap,
    color: color,
    opacity: opacity,
    scale: scale,
    visible: visible,
  );
}

/// Samples a 3D parametric space curve `(x(t), y(t), z(t))` into a [Curve3DDataset].
Curve3DDataset sampleParametricCurve3D({
  required String id,
  required String label,
  required ({double x, double y, double z}) Function(double t) fn,
  required double tMin,
  required double tMax,
  required String color,
  int samples = 400,
  double width = 2.0,
  bool dashed = false,
  double opacity = 1.0,
  bool visible = true,
}) {
  final count = math.max(8, samples);
  final ts = Float64List(count);
  final xs = Float64List(count);
  final ys = Float64List(count);
  final zs = Float64List(count);
  final dt = (tMax - tMin) / (count - 1);

  for (var i = 0; i < count; i++) {
    final t = i == count - 1 ? tMax : tMin + i * dt;
    ts[i] = t;
    final p = safeEval(() => fn(t));
    if (p != null && p.x.isFinite && p.y.isFinite && p.z.isFinite) {
      xs[i] = p.x;
      ys[i] = p.y;
      zs[i] = p.z;
    } else {
      xs[i] = double.nan;
      ys[i] = double.nan;
      zs[i] = double.nan;
    }
  }

  return Curve3DDataset(
    id: id,
    label: label,
    ts: ts,
    xs: xs,
    ys: ys,
    zs: zs,
    color: color,
    width: width,
    dashed: dashed,
    opacity: opacity,
    visible: visible,
  );
}

/// Samples a 3D parametric surface `(x(u, v), y(u, v), z(u, v))` into a [Mesh3DDataset].
Mesh3DDataset sampleParametricSurface3D({
  required String id,
  required String label,
  required ({double x, double y, double z}) Function(double u, double v) fn,
  required double uMin,
  required double uMax,
  required double vMin,
  required double vMax,
  int nu = 48,
  int nv = 48,
  Colormap colormap = Colormap.viridis,
  String? solidColor,
  double opacity = 1.0,
  bool wireframe = false,
  bool visible = true,
}) => _buildGridMesh(
  id: id,
  label: label,
  nu: nu,
  nv: nv,
  evalPoint: (iu, iv) {
    final u = uMin + (iu / (math.max(2, nu) - 1)) * (uMax - uMin);
    final v = vMin + (iv / (math.max(2, nv) - 1)) * (vMax - vMin);
    return safeEval(() => fn(u, v));
  },
  colormap: colormap,
  solidColor: solidColor,
  opacity: opacity,
  wireframe: wireframe,
  visible: visible,
);

/// Samples a 3D spherical (`rho(theta, phi)`) or cylindrical (`r(theta, z)`) surface.
Mesh3DDataset samplePolar3D({
  required String id,
  required String label,
  required double Function(double u, double v) fn,
  required double uMin,
  required double uMax,
  required double vMin,
  required double vMax,
  bool spherical = true,
  int nu = 48,
  int nv = 48,
  Colormap colormap = Colormap.viridis,
  String? solidColor,
  double opacity = 1.0,
  bool wireframe = false,
  bool visible = true,
}) => sampleParametricSurface3D(
  id: id,
  label: label,
  nu: nu,
  nv: nv,
  uMin: uMin,
  uMax: uMax,
  vMin: vMin,
  vMax: vMax,
  colormap: colormap,
  solidColor: solidColor,
  opacity: opacity,
  wireframe: wireframe,
  visible: visible,
  fn: (u, v) {
    final r = fn(u, v);
    if (!r.isFinite) {
      return (x: double.nan, y: double.nan, z: double.nan);
    }
    if (spherical) {
      final sinPhi = math.sin(v);
      return (
        x: r * sinPhi * math.cos(u),
        y: r * sinPhi * math.sin(u),
        z: r * math.cos(v),
      );
    }
    return (x: r * math.cos(u), y: r * math.sin(u), z: v);
  },
);

/// Samples a 3D complex analytic landscape `height = min(|f(z)|, maxHeight)`
/// colored by OKLCH phase `arg(f(z))`.
Mesh3DDataset sampleComplexLandscape3D({
  required String id,
  required String label,
  required ({double re, double im}) Function(double x, double y) fn,
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
  int grid = 64,
  double maxHeight = 25.0,
  double opacity = 1.0,
  bool wireframe = false,
  bool visible = true,
}) {
  final n = grid.clamp(12, 128);
  final positions = Float32List(n * n * 3);
  final normals = Float32List(n * n * 3);
  final colors = Float32List(n * n * 3);
  final finite = Uint8List(n * n);

  final dx = (xMax - xMin) / (n - 1);
  final dy = (yMax - yMin) / (n - 1);

  for (var j = 0; j < n; j++) {
    final y = j == n - 1 ? yMax : yMin + j * dy;
    for (var i = 0; i < n; i++) {
      final x = i == n - 1 ? xMax : xMin + i * dx;
      final idx = j * n + i;
      final w = safeEval(() => fn(x, y));
      final pBase = idx * 3;
      if (w == null || !w.re.isFinite || !w.im.isFinite) {
        positions[pBase] = x;
        positions[pBase + 1] = y;
        positions[pBase + 2] = double.nan;
        colors[pBase] = 0.5;
        colors[pBase + 1] = 0.5;
        colors[pBase + 2] = 0.5;
        continue;
      }
      final mag = math.sqrt(w.re * w.re + w.im * w.im);
      final z = mag.isFinite ? math.min(mag, maxHeight) : double.nan;
      if (!z.isFinite) {
        positions[pBase] = x;
        positions[pBase + 1] = y;
        positions[pBase + 2] = double.nan;
        continue;
      }
      finite[idx] = 1;
      positions[pBase] = x;
      positions[pBase + 1] = y;
      positions[pBase + 2] = z;

      final arg = math.atan2(w.im, w.re);
      final lightness = mag == 0.0 ? 0.12 : 0.62;
      final rgb = oklchToSrgb(lightness, 0.19, arg);
      colors[pBase] = rgb.r / 255.0;
      colors[pBase + 1] = rgb.g / 255.0;
      colors[pBase + 2] = rgb.b / 255.0;
    }
  }

  _computeGridNormals(positions, finite, n, n, normals);
  final indices = _buildGridIndices(finite, n, n);
  final wire = wireframe
      ? _buildGridWireframe(positions, finite, n, n, stride: 2)
      : null;

  return Mesh3DDataset(
    id: id,
    label: label,
    positions: positions,
    normals: normals,
    colors: colors,
    indices: indices,
    wireframePositions: wire,
    opacity: opacity,
    swatch: const PhaseSwatch(),
    probeLabel: '|f(z)|',
    visible: visible,
  );
}

/// Builds a UV-sphere [Mesh3DDataset] with analytic outward unit normals.
Mesh3DDataset buildSphereMesh3D({
  required String id,
  required String label,
  required double cx,
  required double cy,
  required double cz,
  required double radius,
  required String color,
  int segments = 32,
  double opacity = 0.85,
  bool wireframe = false,
  bool visible = true,
}) {
  final nu = segments.clamp(12, 96);
  final nv = math.max(8, nu ~/ 2);
  final rgb = parseColorToRgb(color);
  final count = nu * nv;
  final positions = Float32List(count * 3);
  final normals = Float32List(count * 3);
  final colors = Float32List(count * 3);
  final finite = Uint8List(count)..fillRange(0, count, 1);

  for (var j = 0; j < nv; j++) {
    final phi = (j / (nv - 1)) * math.pi;
    final sinPhi = math.sin(phi);
    final cosPhi = math.cos(phi);
    for (var i = 0; i < nu; i++) {
      final theta = (i / (nu - 1)) * 2.0 * math.pi;
      final nx = sinPhi * math.cos(theta);
      final ny = sinPhi * math.sin(theta);
      final nz = cosPhi;
      final base = (j * nu + i) * 3;
      normals[base] = nx;
      normals[base + 1] = ny;
      normals[base + 2] = nz;
      positions[base] = cx + radius * nx;
      positions[base + 1] = cy + radius * ny;
      positions[base + 2] = cz + radius * nz;
      colors[base] = rgb.r;
      colors[base + 1] = rgb.g;
      colors[base + 2] = rgb.b;
    }
  }

  final indices = _buildGridIndices(finite, nu, nv);
  final wire = wireframe
      ? _buildGridWireframe(positions, finite, nu, nv, stride: 3)
      : null;

  return Mesh3DDataset(
    id: id,
    label: label,
    positions: positions,
    normals: normals,
    colors: colors,
    indices: indices,
    wireframePositions: wire,
    opacity: opacity,
    swatch: LineSwatch(color: color),
    visible: visible,
  );
}

/// Builds an axis-aligned 3D cuboid/box [Mesh3DDataset] spanning
/// `[xMin, xMax] × [yMin, yMax] × [zMin, zMax]`.
Mesh3DDataset buildBoxMesh3D({
  required String id,
  required String label,
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
  required double zMin,
  required double zMax,
  required String color,
  double opacity = 0.85,
  bool wireframe = false,
  bool visible = true,
}) {
  final rgb = parseColorToRgb(color);
  final positions = <double>[];
  final normals = <double>[];
  final colors = <double>[];
  final indices = <int>[];

  void addFace(
    List<double> v0,
    List<double> v1,
    List<double> v2,
    List<double> v3,
    double nx,
    double ny,
    double nz,
  ) {
    final base = positions.length ~/ 3;
    for (final v in [v0, v1, v2, v3]) {
      positions.addAll(v);
      normals
        ..add(nx)
        ..add(ny)
        ..add(nz);
      colors
        ..add(rgb.r)
        ..add(rgb.g)
        ..add(rgb.b);
    }
    indices.addAll([base, base + 1, base + 2, base, base + 2, base + 3]);
  }

  addFace(
    [xMin, yMin, zMin],
    [xMax, yMin, zMin],
    [xMax, yMax, zMin],
    [xMin, yMax, zMin],
    0,
    0,
    -1,
  );
  addFace(
    [xMin, yMin, zMax],
    [xMax, yMin, zMax],
    [xMax, yMax, zMax],
    [xMin, yMax, zMax],
    0,
    0,
    1,
  );
  addFace(
    [xMin, yMin, zMin],
    [xMax, yMin, zMin],
    [xMax, yMin, zMax],
    [xMin, yMin, zMax],
    0,
    -1,
    0,
  );
  addFace(
    [xMin, yMax, zMin],
    [xMax, yMax, zMin],
    [xMax, yMax, zMax],
    [xMin, yMax, zMax],
    0,
    1,
    0,
  );
  addFace(
    [xMin, yMin, zMin],
    [xMin, yMax, zMin],
    [xMin, yMax, zMax],
    [xMin, yMin, zMax],
    -1,
    0,
    0,
  );
  addFace(
    [xMax, yMin, zMin],
    [xMax, yMax, zMin],
    [xMax, yMax, zMax],
    [xMax, yMin, zMax],
    1,
    0,
    0,
  );

  final wire = wireframe
      ? Float32List.fromList([
          // bottom
          xMin, yMin, zMin, xMax, yMin, zMin,
          xMax, yMin, zMin, xMax, yMax, zMin,
          xMax, yMax, zMin, xMin, yMax, zMin,
          xMin, yMax, zMin, xMin, yMin, zMin,
          // top
          xMin, yMin, zMax, xMax, yMin, zMax,
          xMax, yMin, zMax, xMax, yMax, zMax,
          xMax, yMax, zMax, xMin, yMax, zMax,
          xMin, yMax, zMax, xMin, yMin, zMax,
          // pillars
          xMin, yMin, zMin, xMin, yMin, zMax,
          xMax, yMin, zMin, xMax, yMin, zMax,
          xMax, yMax, zMin, xMax, yMax, zMax,
          xMin, yMax, zMin, xMin, yMax, zMax,
        ])
      : null;

  return Mesh3DDataset(
    id: id,
    label: label,
    positions: Float32List.fromList(positions),
    normals: Float32List.fromList(normals),
    colors: Float32List.fromList(colors),
    indices: Uint32List.fromList(indices),
    wireframePositions: wire,
    opacity: opacity,
    swatch: LineSwatch(color: color),
    visible: visible,
  );
}

/// Builds a [Mesh3DDataset] for the plane `a*x + b*y + c*z = d` clipped to [bounds].
///
/// The resulting dataset has `contributesToBounds: false` so planes never
/// expand scene bounds on their own.
Mesh3DDataset buildClippedPlaneMesh3D({
  required String id,
  required String label,
  required double a,
  required double b,
  required double c,
  required double d,
  required Bounds3D bounds,
  required String color,
  double opacity = 0.35,
  bool wireframe = false,
  bool visible = true,
}) {
  final nLen = math.sqrt(a * a + b * b + c * c);
  final rgb = parseColorToRgb(color);
  if (!nLen.isFinite || nLen < 1e-12) {
    return Mesh3DDataset(
      id: id,
      label: label,
      positions: Float32List(0),
      normals: Float32List(0),
      colors: Float32List(0),
      indices: Uint32List(0),
      opacity: opacity,
      swatch: LineSwatch(color: color),
      contributesToBounds: false,
      visible: visible,
    );
  }
  final nx = a / nLen;
  final ny = b / nLen;
  final nz = c / nLen;

  final corners = <({double x, double y, double z})>[
    (x: bounds.xMin, y: bounds.yMin, z: bounds.zMin),
    (x: bounds.xMax, y: bounds.yMin, z: bounds.zMin),
    (x: bounds.xMax, y: bounds.yMax, z: bounds.zMin),
    (x: bounds.xMin, y: bounds.yMax, z: bounds.zMin),
    (x: bounds.xMin, y: bounds.yMin, z: bounds.zMax),
    (x: bounds.xMax, y: bounds.yMin, z: bounds.zMax),
    (x: bounds.xMax, y: bounds.yMax, z: bounds.zMax),
    (x: bounds.xMin, y: bounds.yMax, z: bounds.zMax),
  ];
  const edges = <(int, int)>[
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

  final eps =
      1e-7 *
      math.max(
        1.0,
        math.max(bounds.xSpan, math.max(bounds.ySpan, bounds.zSpan)),
      );
  final hits = <({double x, double y, double z})>[];
  for (final (i0, i1) in edges) {
    final p0 = corners[i0];
    final p1 = corners[i1];
    final f0 = a * p0.x + b * p0.y + c * p0.z - d;
    final f1 = a * p1.x + b * p1.y + c * p1.z - d;
    if (f0.abs() <= eps && f1.abs() <= eps) {
      _addUniquePoint(hits, p0, eps);
      _addUniquePoint(hits, p1, eps);
    } else if ((f0 <= eps && f1 >= -eps) || (f0 >= -eps && f1 <= eps)) {
      final denom = f1 - f0;
      if (denom.abs() > 1e-12) {
        final t = (-f0 / denom).clamp(0.0, 1.0);
        _addUniquePoint(hits, (
          x: p0.x + (p1.x - p0.x) * t,
          y: p0.y + (p1.y - p0.y) * t,
          z: p0.z + (p1.z - p0.z) * t,
        ), eps);
      }
    }
  }

  if (hits.length < 3) {
    return Mesh3DDataset(
      id: id,
      label: label,
      positions: Float32List(0),
      normals: Float32List(0),
      colors: Float32List(0),
      indices: Uint32List(0),
      opacity: opacity,
      swatch: LineSwatch(color: color),
      contributesToBounds: false,
      visible: visible,
    );
  }

  var cx = 0.0;
  var cy = 0.0;
  var cz = 0.0;
  for (final p in hits) {
    cx += p.x;
    cy += p.y;
    cz += p.z;
  }
  cx /= hits.length;
  cy /= hits.length;
  cz /= hits.length;

  // Construct orthonormal tangent basis (u, v) in the plane.
  final refX = nx.abs() < 0.9 ? 1.0 : 0.0;
  final refY = nx.abs() < 0.9 ? 0.0 : 1.0;
  var ux = ny * 0.0 - nz * refY;
  var uy = nz * refX - nx * 0.0;
  var uz = nx * refY - ny * refX;
  final uLen = math.sqrt(ux * ux + uy * uy + uz * uz);
  ux /= uLen;
  uy /= uLen;
  uz /= uLen;
  final vx = ny * uz - nz * uy;
  final vy = nz * ux - nx * uz;
  final vz = nx * uy - ny * ux;

  hits.sort((p, q) {
    final ap = math.atan2(
      (p.x - cx) * vx + (p.y - cy) * vy + (p.z - cz) * vz,
      (p.x - cx) * ux + (p.y - cy) * uy + (p.z - cz) * uz,
    );
    final aq = math.atan2(
      (q.x - cx) * vx + (q.y - cy) * vy + (q.z - cz) * vz,
      (q.x - cx) * ux + (q.y - cy) * uy + (q.z - cz) * uz,
    );
    return ap.compareTo(aq);
  });

  final positions = Float32List(hits.length * 3);
  final normals = Float32List(hits.length * 3);
  final colors = Float32List(hits.length * 3);
  for (var i = 0; i < hits.length; i++) {
    final base = i * 3;
    positions[base] = hits[i].x;
    positions[base + 1] = hits[i].y;
    positions[base + 2] = hits[i].z;
    normals[base] = nx;
    normals[base + 1] = ny;
    normals[base + 2] = nz;
    colors[base] = rgb.r;
    colors[base + 1] = rgb.g;
    colors[base + 2] = rgb.b;
  }

  final indices = Uint32List((hits.length - 2) * 3);
  for (var i = 1; i < hits.length - 1; i++) {
    final base = (i - 1) * 3;
    indices[base] = 0;
    indices[base + 1] = i;
    indices[base + 2] = i + 1;
  }

  Float32List? wire;
  if (wireframe) {
    wire = Float32List(hits.length * 6);
    for (var i = 0; i < hits.length; i++) {
      final j = (i + 1) % hits.length;
      final base = i * 6;
      wire[base] = hits[i].x;
      wire[base + 1] = hits[i].y;
      wire[base + 2] = hits[i].z;
      wire[base + 3] = hits[j].x;
      wire[base + 4] = hits[j].y;
      wire[base + 5] = hits[j].z;
    }
  }

  return Mesh3DDataset(
    id: id,
    label: label,
    positions: positions,
    normals: normals,
    colors: colors,
    indices: indices,
    wireframePositions: wire,
    opacity: opacity,
    swatch: LineSwatch(color: color),
    contributesToBounds: false,
    visible: visible,
  );
}

/// Builds a 3D bar-chart histogram [Mesh3DDataset] from 2D `(xs, ys)` samples.
Mesh3DDataset buildHistogram3DMesh({
  required String id,
  required String label,
  required List<double> xs,
  required List<double> ys,
  int bins = 12,
  bool density = false,
  Colormap colormap = Colormap.viridis,
  String? solidColor,
  double opacity = 0.85,
  bool visible = true,
}) {
  final n = math.min(xs.length, ys.length);
  final k = bins.clamp(2, 48);
  var xMin = double.infinity;
  var xMax = double.negativeInfinity;
  var yMin = double.infinity;
  var yMax = double.negativeInfinity;
  var validCount = 0;
  for (var i = 0; i < n; i++) {
    if (!xs[i].isFinite || !ys[i].isFinite) continue;
    validCount++;
    if (xs[i] < xMin) xMin = xs[i];
    if (xs[i] > xMax) xMax = xs[i];
    if (ys[i] < yMin) yMin = ys[i];
    if (ys[i] > yMax) yMax = ys[i];
  }
  if (validCount == 0) {
    return Mesh3DDataset(
      id: id,
      label: label,
      positions: Float32List(0),
      normals: Float32List(0),
      colors: Float32List(0),
      indices: Uint32List(0),
      opacity: opacity,
      swatch: solidColor != null
          ? LineSwatch(color: solidColor)
          : GradientSwatch(colormap: colormap),
      visible: visible,
    );
  }
  if (xMin == xMax) {
    xMin -= 0.5;
    xMax += 0.5;
  }
  if (yMin == yMax) {
    yMin -= 0.5;
    yMax += 0.5;
  }

  final counts = Float64List(k * k);
  final dx = (xMax - xMin) / k;
  final dy = (yMax - yMin) / k;
  for (var i = 0; i < n; i++) {
    if (!xs[i].isFinite || !ys[i].isFinite) continue;
    final ix = ((xs[i] - xMin) / dx).floor().clamp(0, k - 1);
    final iy = ((ys[i] - yMin) / dy).floor().clamp(0, k - 1);
    counts[iy * k + ix] += 1.0;
  }

  final norm = density ? validCount * dx * dy : 1.0;
  var maxH = 0.0;
  for (var i = 0; i < counts.length; i++) {
    counts[i] /= norm;
    if (counts[i] > maxH) maxH = counts[i];
  }
  if (maxH <= 0) maxH = 1.0;

  final positions = <double>[];
  final normals = <double>[];
  final colors = <double>[];
  final indices = <int>[];
  final padX = dx * 0.08;
  final padY = dy * 0.08;
  final fixedRgb = solidColor != null ? parseColorToRgb(solidColor) : null;

  void addBar(
    double x0,
    double x1,
    double y0,
    double y1,
    double z1,
    ({double r, double g, double b}) rgb,
  ) {
    void addFace(
      List<double> v0,
      List<double> v1,
      List<double> v2,
      List<double> v3,
      double nx,
      double ny,
      double nz,
    ) {
      final base = positions.length ~/ 3;
      for (final v in [v0, v1, v2, v3]) {
        positions.addAll(v);
        normals
          ..add(nx)
          ..add(ny)
          ..add(nz);
        colors
          ..add(rgb.r)
          ..add(rgb.g)
          ..add(rgb.b);
      }
      indices.addAll([base, base + 1, base + 2, base, base + 2, base + 3]);
    }

    // Top + 4 sides (bottom omitted for cleaner/faster mesh).
    addFace([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], 0, 0, 1);
    addFace([x0, y0, 0], [x1, y0, 0], [x1, y0, z1], [x0, y0, z1], 0, -1, 0);
    addFace([x0, y1, 0], [x1, y1, 0], [x1, y1, z1], [x0, y1, z1], 0, 1, 0);
    addFace([x0, y0, 0], [x0, y1, 0], [x0, y1, z1], [x0, y0, z1], -1, 0, 0);
    addFace([x1, y0, 0], [x1, y1, 0], [x1, y1, z1], [x1, y0, z1], 1, 0, 0);
  }

  for (var iy = 0; iy < k; iy++) {
    for (var ix = 0; ix < k; ix++) {
      final h = counts[iy * k + ix];
      if (h <= 0) continue;
      final t = (h / maxH).clamp(0.0, 1.0);
      final rgb =
          fixedRgb ??
          (() {
            final c = colormap.sampleRgba(t);
            return (r: c.r / 255.0, g: c.g / 255.0, b: c.b / 255.0);
          })();
      final x0 = xMin + ix * dx + padX;
      final x1 = xMin + (ix + 1) * dx - padX;
      final y0 = yMin + iy * dy + padY;
      final y1 = yMin + (iy + 1) * dy - padY;
      addBar(x0, x1, y0, y1, h, rgb);
    }
  }

  return Mesh3DDataset(
    id: id,
    label: label,
    positions: Float32List.fromList(positions),
    normals: Float32List.fromList(normals),
    colors: Float32List.fromList(colors),
    indices: Uint32List.fromList(indices),
    opacity: opacity,
    swatch: solidColor != null
        ? LineSwatch(color: solidColor)
        : GradientSwatch(colormap: colormap),
    probeLabel: density ? 'density' : 'count',
    visible: visible,
  );
}

void _addUniquePoint(
  List<({double x, double y, double z})> list,
  ({double x, double y, double z}) p,
  double eps,
) {
  final eps2 = eps * eps;
  for (final q in list) {
    final dx = p.x - q.x;
    final dy = p.y - q.y;
    final dz = p.z - q.z;
    if (dx * dx + dy * dy + dz * dz <= eps2) return;
  }
  list.add(p);
}

Mesh3DDataset _buildGridMesh({
  required String id,
  required String label,
  required int nu,
  required int nv,
  required ({double x, double y, double z})? Function(int iu, int iv) evalPoint,
  required Colormap colormap,
  required String? solidColor,
  required double opacity,
  required bool wireframe,
  required bool visible,
}) {
  final safeNu = math.max(2, nu);
  final safeNv = math.max(2, nv);
  final count = safeNu * safeNv;
  final positions = Float32List(count * 3);
  final normals = Float32List(count * 3);
  final colors = Float32List(count * 3);
  final finite = Uint8List(count);

  var zMin = double.infinity;
  var zMax = double.negativeInfinity;

  for (var iv = 0; iv < safeNv; iv++) {
    for (var iu = 0; iu < safeNu; iu++) {
      final idx = iv * safeNu + iu;
      final base = idx * 3;
      final p = evalPoint(iu, iv);
      if (p != null && p.x.isFinite && p.y.isFinite && p.z.isFinite) {
        finite[idx] = 1;
        positions[base] = p.x;
        positions[base + 1] = p.y;
        positions[base + 2] = p.z;
        if (p.z < zMin) zMin = p.z;
        if (p.z > zMax) zMax = p.z;
      } else {
        positions[base] = double.nan;
        positions[base + 1] = double.nan;
        positions[base + 2] = double.nan;
      }
    }
  }

  final fixedRgb = solidColor != null ? parseColorToRgb(solidColor) : null;
  final zSpan = zMax > zMin ? zMax - zMin : 1.0;
  for (var i = 0; i < count; i++) {
    final base = i * 3;
    if (fixedRgb != null) {
      colors[base] = fixedRgb.r;
      colors[base + 1] = fixedRgb.g;
      colors[base + 2] = fixedRgb.b;
    } else if (finite[i] == 1) {
      final t = ((positions[base + 2] - zMin) / zSpan).clamp(0.0, 1.0);
      final c = colormap.sampleRgba(t);
      colors[base] = c.r / 255.0;
      colors[base + 1] = c.g / 255.0;
      colors[base + 2] = c.b / 255.0;
    } else {
      colors[base] = 0.5;
      colors[base + 1] = 0.5;
      colors[base + 2] = 0.5;
    }
  }

  _computeGridNormals(positions, finite, safeNu, safeNv, normals);
  final indices = _buildGridIndices(finite, safeNu, safeNv);
  final wire = wireframe
      ? _buildGridWireframe(positions, finite, safeNu, safeNv, stride: 2)
      : null;

  return Mesh3DDataset(
    id: id,
    label: label,
    positions: positions,
    normals: normals,
    colors: colors,
    indices: indices,
    wireframePositions: wire,
    opacity: opacity,
    swatch: solidColor != null
        ? LineSwatch(color: solidColor)
        : GradientSwatch(colormap: colormap),
    visible: visible,
  );
}

void _computeGridNormals(
  Float32List positions,
  Uint8List finite,
  int nu,
  int nv,
  Float32List normals,
) {
  final count = nu * nv;
  final acc = Float64List(count * 3);

  // Compute bounding-box diagonal to set a scale-invariant coincidence
  // tolerance for periodic seam and collapsed-pole welding.
  var minX = double.infinity;
  var maxX = double.negativeInfinity;
  var minY = double.infinity;
  var maxY = double.negativeInfinity;
  var minZ = double.infinity;
  var maxZ = double.negativeInfinity;
  for (var i = 0; i < count; i++) {
    if (finite[i] == 0) continue;
    final b = i * 3;
    final x = positions[b];
    final y = positions[b + 1];
    final z = positions[b + 2];
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
    if (z < minZ) minZ = z;
    if (z > maxZ) maxZ = z;
  }
  final diag = minX.isFinite
      ? math.sqrt(
          (maxX - minX) * (maxX - minX) +
              (maxY - minY) * (maxY - minY) +
              (maxZ - minZ) * (maxZ - minZ),
        )
      : 1.0;
  final eps = math.max(1e-6, diag * 1e-4);
  final eps2 = eps * eps;

  void addTriNormal(int i0, int i1, int i2) {
    final b0 = i0 * 3;
    final b1 = i1 * 3;
    final b2 = i2 * 3;
    final e1x = positions[b1] - positions[b0];
    final e1y = positions[b1 + 1] - positions[b0 + 1];
    final e1z = positions[b1 + 2] - positions[b0 + 2];
    final e2x = positions[b2] - positions[b0];
    final e2y = positions[b2 + 1] - positions[b0 + 1];
    final e2z = positions[b2 + 2] - positions[b0 + 2];
    final nx = e1y * e2z - e1z * e2y;
    final ny = e1z * e2x - e1x * e2z;
    final nz = e1x * e2y - e1y * e2x;
    if (!nx.isFinite || !ny.isFinite || !nz.isFinite) return;
    if (nx == 0.0 && ny == 0.0 && nz == 0.0) return;
    acc[b0] += nx;
    acc[b0 + 1] += ny;
    acc[b0 + 2] += nz;
    acc[b1] += nx;
    acc[b1 + 1] += ny;
    acc[b1 + 2] += nz;
    acc[b2] += nx;
    acc[b2 + 1] += ny;
    acc[b2 + 2] += nz;
  }

  for (var iv = 0; iv < nv - 1; iv++) {
    for (var iu = 0; iu < nu - 1; iu++) {
      final i00 = iv * nu + iu;
      final i10 = i00 + 1;
      final i01 = (iv + 1) * nu + iu;
      final i11 = i01 + 1;
      if (finite[i00] == 1 && finite[i10] == 1 && finite[i01] == 1) {
        addTriNormal(i00, i10, i01);
      }
      if (finite[i10] == 1 && finite[i11] == 1 && finite[i01] == 1) {
        addTriNormal(i10, i11, i01);
      }
    }
  }

  bool pointsCoincide(int a, int b) {
    final ba = a * 3;
    final bb = b * 3;
    final dx = positions[ba] - positions[bb];
    final dy = positions[ba + 1] - positions[bb + 1];
    final dz = positions[ba + 2] - positions[bb + 2];
    return dx * dx + dy * dy + dz * dz <= eps2;
  }

  bool weldCollapsedBoundary(List<int> lineIndices) {
    var firstFinite = -1;
    var finiteCount = 0;
    for (final idx in lineIndices) {
      if (finite[idx] == 0) continue;
      finiteCount++;
      if (firstFinite < 0) {
        firstFinite = idx;
      } else if (!pointsCoincide(firstFinite, idx)) {
        return false;
      }
    }
    if (finiteCount < 2) return false;
    var sx = 0.0;
    var sy = 0.0;
    var sz = 0.0;
    for (final idx in lineIndices) {
      if (finite[idx] == 0) continue;
      final b = idx * 3;
      sx += acc[b];
      sy += acc[b + 1];
      sz += acc[b + 2];
    }
    for (final idx in lineIndices) {
      if (finite[idx] == 0) continue;
      final b = idx * 3;
      acc[b] = sx;
      acc[b + 1] = sy;
      acc[b + 2] = sz;
    }
    return true;
  }

  // Weld degenerate poles where a boundary row or column collapses to a single
  // point (e.g. spherical north/south poles at phi = 0 and phi = pi).
  final collapsedV0 = weldCollapsedBoundary([
    for (var iu = 0; iu < nu; iu++) iu,
  ]);
  final collapsedV1 = weldCollapsedBoundary([
    for (var iu = 0; iu < nu; iu++) (nv - 1) * nu + iu,
  ]);
  final collapsedU0 = weldCollapsedBoundary([
    for (var iv = 0; iv < nv; iv++) iv * nu,
  ]);
  final collapsedU1 = weldCollapsedBoundary([
    for (var iv = 0; iv < nv; iv++) iv * nu + (nu - 1),
  ]);

  // Weld periodic U seam (iu = 0 and iu = nu - 1 coincide with consistent
  // orientation, e.g. spherical/cylindrical polar3D and closed parametric tubes).
  if (nu >= 3 && !(collapsedU0 && collapsedU1)) {
    var closedU = true;
    var finitePairs = 0;
    var orientDot = 0.0;
    for (var iv = 0; iv < nv; iv++) {
      if ((iv == 0 && collapsedV0) || (iv == nv - 1 && collapsedV1)) continue;
      final a = iv * nu;
      final b = a + nu - 1;
      if (finite[a] != finite[b]) {
        closedU = false;
        break;
      }
      if (finite[a] == 0) continue;
      finitePairs++;
      if (!pointsCoincide(a, b)) {
        closedU = false;
        break;
      }
      final ba = a * 3;
      final bb = b * 3;
      orientDot +=
          acc[ba] * acc[bb] +
          acc[ba + 1] * acc[bb + 1] +
          acc[ba + 2] * acc[bb + 2];
    }
    if (closedU && finitePairs > 0 && orientDot >= 0.0) {
      for (var iv = 0; iv < nv; iv++) {
        if ((iv == 0 && collapsedV0) || (iv == nv - 1 && collapsedV1)) continue;
        final a = iv * nu;
        final b = a + nu - 1;
        if (finite[a] == 0) continue;
        final ba = a * 3;
        final bb = b * 3;
        final sx = acc[ba] + acc[bb];
        final sy = acc[ba + 1] + acc[bb + 1];
        final sz = acc[ba + 2] + acc[bb + 2];
        acc[ba] = sx;
        acc[ba + 1] = sy;
        acc[ba + 2] = sz;
        acc[bb] = sx;
        acc[bb + 1] = sy;
        acc[bb + 2] = sz;
      }
    }
  }

  // Weld periodic V seam (iv = 0 and iv = nv - 1 coincide, e.g. a torus),
  // skipping degenerate pairs where both opposite boundaries are collapsed poles.
  if (nv >= 3 && !(collapsedV0 && collapsedV1)) {
    var closedV = true;
    var finitePairs = 0;
    var orientDot = 0.0;
    for (var iu = 0; iu < nu; iu++) {
      if ((iu == 0 && collapsedU0) || (iu == nu - 1 && collapsedU1)) continue;
      final a = iu;
      final b = (nv - 1) * nu + iu;
      if (finite[a] != finite[b]) {
        closedV = false;
        break;
      }
      if (finite[a] == 0) continue;
      finitePairs++;
      if (!pointsCoincide(a, b)) {
        closedV = false;
        break;
      }
      final ba = a * 3;
      final bb = b * 3;
      orientDot +=
          acc[ba] * acc[bb] +
          acc[ba + 1] * acc[bb + 1] +
          acc[ba + 2] * acc[bb + 2];
    }
    if (closedV && finitePairs > 0 && orientDot >= 0.0) {
      for (var iu = 0; iu < nu; iu++) {
        if ((iu == 0 && collapsedU0) || (iu == nu - 1 && collapsedU1)) continue;
        final a = iu;
        final b = (nv - 1) * nu + iu;
        if (finite[a] == 0) continue;
        final ba = a * 3;
        final bb = b * 3;
        final sx = acc[ba] + acc[bb];
        final sy = acc[ba + 1] + acc[bb + 1];
        final sz = acc[ba + 2] + acc[bb + 2];
        acc[ba] = sx;
        acc[ba + 1] = sy;
        acc[ba + 2] = sz;
        acc[bb] = sx;
        acc[bb + 1] = sy;
        acc[bb + 2] = sz;
      }
    }
  }

  for (var i = 0; i < count; i++) {
    final b = i * 3;
    if (finite[i] == 0) {
      normals[b] = 0;
      normals[b + 1] = 0;
      normals[b + 2] = 1;
      continue;
    }
    final nx = acc[b];
    final ny = acc[b + 1];
    final nz = acc[b + 2];
    final len = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (len > 1e-12 && len.isFinite) {
      normals[b] = nx / len;
      normals[b + 1] = ny / len;
      normals[b + 2] = nz / len;
    } else {
      normals[b] = 0;
      normals[b + 1] = 0;
      normals[b + 2] = 1;
    }
  }
}

Uint32List _buildGridIndices(Uint8List finite, int nu, int nv) {
  final list = <int>[];
  for (var iv = 0; iv < nv - 1; iv++) {
    for (var iu = 0; iu < nu - 1; iu++) {
      final i00 = iv * nu + iu;
      final i10 = iv * nu + iu + 1;
      final i01 = (iv + 1) * nu + iu;
      final i11 = (iv + 1) * nu + iu + 1;
      if (finite[i00] == 1 && finite[i10] == 1 && finite[i01] == 1) {
        list.addAll([i00, i10, i01]);
      }
      if (finite[i10] == 1 && finite[i11] == 1 && finite[i01] == 1) {
        list.addAll([i10, i11, i01]);
      }
    }
  }
  return Uint32List.fromList(list);
}

Float32List _buildGridWireframe(
  Float32List positions,
  Uint8List finite,
  int nu,
  int nv, {
  int stride = 1,
}) {
  final segs = <double>[];
  final s = math.max(1, stride);
  for (var iv = 0; iv < nv; iv += s) {
    for (var iu = 0; iu < nu - 1; iu++) {
      final a = iv * nu + iu;
      final b = a + 1;
      if (finite[a] == 1 && finite[b] == 1) {
        segs.addAll([
          positions[a * 3],
          positions[a * 3 + 1],
          positions[a * 3 + 2],
          positions[b * 3],
          positions[b * 3 + 1],
          positions[b * 3 + 2],
        ]);
      }
    }
  }
  for (var iu = 0; iu < nu; iu += s) {
    for (var iv = 0; iv < nv - 1; iv++) {
      final a = iv * nu + iu;
      final b = (iv + 1) * nu + iu;
      if (finite[a] == 1 && finite[b] == 1) {
        segs.addAll([
          positions[a * 3],
          positions[a * 3 + 1],
          positions[a * 3 + 2],
          positions[b * 3],
          positions[b * 3 + 1],
          positions[b * 3 + 2],
        ]);
      }
    }
  }
  return Float32List.fromList(segs);
}
