import 'dart:typed_data';

import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';

/// Validates regression inputs [x] and [y], converting them into finite
/// `double` buffers, and returns `(rows, cols, yValues)`.
({int rows, int cols, Float64List yValues}) validateRegressionInputs(
  Matrix<num> x,
  Vector<num> y, {
  required bool requireUnderdeterminedCheck,
  required bool hasIntercept,
}) {
  final n = x.rowCount;
  final k = x.columnCount;
  if (n <= 0 || k <= 0) {
    throw ArgumentError('Design matrix x must be non-empty (got ${n}x$k).');
  }
  if (y.length != n) {
    throw ArgumentError(
      'Response vector y length (${y.length}) must match x rows ($n).',
    );
  }
  final p = hasIntercept ? k + 1 : k;
  if (requireUnderdeterminedCheck && n < p) {
    throw ArgumentError(
      'Observations ($n) must be at least parameter count ($p).',
    );
  }
  for (var i = 0; i < n; i++) {
    for (var j = 0; j < k; j++) {
      if (!x.getUnchecked(i, j).isFinite) {
        throw ArgumentError.value(
          x.getUnchecked(i, j),
          'x[$i, $j]',
          'Predictor values must be finite.',
        );
      }
    }
  }
  final yVals = Float64List(n);
  for (var i = 0; i < n; i++) {
    final yi = y.getUnchecked(i).toDouble();
    if (!yi.isFinite) {
      throw ArgumentError.value(yi, 'y[$i]', 'Response values must be finite.');
    }
    yVals[i] = yi;
  }
  return (rows: n, cols: k, yValues: yVals);
}

/// Builds a float64 design matrix from [x], prepending a column of `1.0`
/// values when [intercept] is true.
Matrix<double> buildDesignMatrix(Matrix<num> x, {required bool intercept}) {
  final n = x.rowCount;
  final k = x.columnCount;
  final p = intercept ? k + 1 : k;
  return Matrix<double>.generate(
    n,
    p,
    (r, c) => intercept
        ? (c == 0 ? 1.0 : x.getUnchecked(r, c - 1).toDouble())
        : x.getUnchecked(r, c).toDouble(),
    type: DataType.float64,
  );
}

/// Evaluates `X * coefficients` with optional intercept column on [x],
/// validating matching [featureCount] and finite entries.
Vector<double> predictLinearFromDesign(
  Matrix<num> x,
  Vector<double> coefficients, {
  required int featureCount,
  required bool hasIntercept,
}) {
  if (x.columnCount != featureCount) {
    throw ArgumentError(
      'Feature matrix column count (${x.columnCount}) must match fitted feature count ($featureCount).',
    );
  }
  final n = x.rowCount;
  final out = Float64List(n);
  final offset = hasIntercept ? 1 : 0;
  final b0 = hasIntercept ? coefficients.getUnchecked(0) : 0.0;
  for (var i = 0; i < n; i++) {
    var acc = b0;
    for (var j = 0; j < featureCount; j++) {
      final v = x.getUnchecked(i, j).toDouble();
      if (!v.isFinite) {
        throw ArgumentError.value(
          v,
          'x[$i, $j]',
          'Prediction inputs must be finite.',
        );
      }
      acc += v * coefficients.getUnchecked(j + offset);
    }
    out[i] = acc;
  }
  return Vector<double>.fromList(out, type: DataType.float64);
}
