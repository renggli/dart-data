import 'dart:math' as math;

import '../../linear/matrix.dart';
import '../../type/data_type.dart';

/// Finds the interval index `i` such that `x_i ≤ x < x_{i+1}` for strictly
/// increasing [xs].
int binarySearchInterval(List<double> xs, double x) {
  if (x <= xs.first) return 0;
  if (x >= xs.last) return xs.length - 2;
  var low = 0;
  var high = xs.length - 1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (xs[mid] <= x) {
      if (mid + 1 < xs.length && x < xs[mid + 1]) {
        return mid;
      }
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return math.max(0, math.min(xs.length - 2, low - 1));
}

/// Validates a 1D rectilinear grid axis [coords]: length ≥ 2, all finite,
/// strictly monotonically increasing.
void validateGridAxis(List<double> coords, String name) {
  if (coords.length < 2) {
    throw ArgumentError('$name must contain at least 2 points.');
  }
  for (final v in coords) {
    if (!v.isFinite) {
      throw ArgumentError('$name must contain only finite values.');
    }
  }
  for (var i = 0; i < coords.length - 1; i++) {
    if (!(coords[i] < coords[i + 1])) {
      throw ArgumentError('$name must be strictly monotonically increasing.');
    }
  }
}

/// Validates 2D rectilinear grid coordinates [xs], [ys], and matching [values],
/// returning a dense `float64` copy of [values].
Matrix<double> validateGrid2D(
  List<double> xs,
  List<double> ys,
  Matrix<num> values,
) {
  validateGridAxis(xs, 'xs');
  validateGridAxis(ys, 'ys');
  if (values.rowCount != xs.length || values.columnCount != ys.length) {
    throw ArgumentError(
      'Values matrix shape (${values.rowCount}x${values.columnCount}) must '
      'match grid dimensions (${xs.length}x${ys.length}).',
    );
  }
  return Matrix<double>.generate(
    xs.length,
    ys.length,
    (int r, int c) => values.getUnchecked(r, c).toDouble(),
    type: DataType.float64,
  );
}

/// Clamps `(x, y)` to the grid domain and returns the cell indices `(i, j)`,
/// cell widths `(dx, dy)`, and normalized local coordinates `(u, v)`.
({int i, int j, double dx, double dy, double u, double v}) locateGridCell(
  List<double> xs,
  List<double> ys,
  double x,
  double y,
) {
  final xClamped = x.clamp(xs.first, xs.last);
  final yClamped = y.clamp(ys.first, ys.last);
  final i = binarySearchInterval(xs, xClamped);
  final j = binarySearchInterval(ys, yClamped);
  final dx = xs[i + 1] - xs[i];
  final dy = ys[j + 1] - ys[j];
  return (
    i: i,
    j: j,
    dx: dx,
    dy: dy,
    u: (xClamped - xs[i]) / dx,
    v: (yClamped - ys[j]) / dy,
  );
}
