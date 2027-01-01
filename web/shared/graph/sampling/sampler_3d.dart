import 'dart:math' as math;
import 'dart:typed_data';

import '../../safe_eval.dart';
import '../model/dataset_3d.dart';
import '../model/style.dart';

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
  double scale = 1.0,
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
    scale: scale,
  );
}
