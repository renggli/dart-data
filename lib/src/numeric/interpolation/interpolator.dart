/// Base interface for 1D interpolators.
abstract interface class Interpolator {
  /// Creates a 1D interpolator.
  const new(); // coverage:ignore-line

  /// Evaluates the interpolated function at [x].
  double call(num x);
}

/// Base interface for 2D surface interpolators.
abstract interface class Interpolator2D {
  /// Creates a 2D surface interpolator.
  const new(); // coverage:ignore-line

  /// Evaluates the interpolated surface at coordinates `([x], [y])`.
  double call(double x, double y);
}
