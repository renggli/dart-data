import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'interpolator.dart';
import 'search.dart';

/// 2D Bilinear surface interpolation over a rectilinear grid.
final class BilinearInterpolation implements Interpolator2D {
  /// Constructs a bilinear interpolator.
  ///
  /// Points in [xs] and [ys] must be finite and strictly monotonically
  /// increasing with length ≥ 2. [values] must have shape
  /// `[xs.length, ys.length]`.
  new(Iterable<num> xs, Iterable<num> ys, Matrix<num> values)
    : _xs = [for (final x in xs) x.toDouble()],
      _ys = [for (final y in ys) y.toDouble()] {
    _values = validateGrid2D(_xs, _ys, values);
  }

  final List<double> _xs;
  final List<double> _ys;
  late final Matrix<double> _values;

  @override
  double call(double x, double y) {
    if (x.isNaN || y.isNaN) return double.nan;
    final (:i, :j, :u, :v, dx: _, dy: _) = locateGridCell(_xs, _ys, x, y);

    final q00 = _values.getUnchecked(i, j);
    final q10 = _values.getUnchecked(i + 1, j);
    final q01 = _values.getUnchecked(i, j + 1);
    final q11 = _values.getUnchecked(i + 1, j + 1);

    return (1.0 - u) * (1.0 - v) * q00 +
        u * (1.0 - v) * q10 +
        (1.0 - u) * v * q01 +
        u * v * q11;
  }

  /// Computes the partial gradient `(∂f/∂x, ∂f/∂y)` at ([x], [y]).
  Vector<double> gradient(double x, double y) {
    if (x.isNaN || y.isNaN) {
      return Vector<double>.fromList([
        double.nan,
        double.nan,
      ], type: DataType.float64);
    }
    final (:i, :j, :dx, :dy, :u, :v) = locateGridCell(_xs, _ys, x, y);

    final q00 = _values.getUnchecked(i, j);
    final q10 = _values.getUnchecked(i + 1, j);
    final q01 = _values.getUnchecked(i, j + 1);
    final q11 = _values.getUnchecked(i + 1, j + 1);

    final dfDx = (x < _xs.first || x > _xs.last)
        ? 0.0
        : ((1.0 - v) * (q10 - q00) + v * (q11 - q01)) / dx;
    final dfDy = (y < _ys.first || y > _ys.last)
        ? 0.0
        : ((1.0 - u) * (q01 - q00) + u * (q11 - q10)) / dy;

    return Vector<double>.fromList([dfDx, dfDy], type: DataType.float64);
  }
}
