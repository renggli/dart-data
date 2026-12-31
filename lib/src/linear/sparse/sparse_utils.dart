import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';

/// Validates that an input vector length matches the expected sparse matrix
/// dimension.
void checkSparseVectorLength(int expected, int actual, String dimensionName) {
  if (expected != actual) {
    throw ArgumentError(
      'Vector length ($actual) must match $dimensionName ($expected)',
    );
  }
}

/// Solves `A * X = B` column-by-column for a multiple right-hand-side matrix
/// [b] using a single-vector solver [solveVector].
Matrix<double> solveMultipleRhs(
  int dimension,
  Matrix<double> b,
  Vector<double> Function(Vector<double>) solveVector,
) {
  if (b.rowCount != dimension) {
    throw ArgumentError(
      'Matrix rowCount (${b.rowCount}) must match matrix dimension ($dimension).',
    );
  }
  final result = Matrix<double>.filled(
    dimension,
    b.columnCount,
    0.0,
    type: DataType.float64,
  );
  for (var c = 0; c < b.columnCount; c++) {
    final sol = solveVector(b.column(c));
    for (var r = 0; r < dimension; r++) {
      result.setUnchecked(r, c, sol.getUnchecked(r));
    }
  }
  return result;
}
