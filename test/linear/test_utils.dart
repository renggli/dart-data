import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';

/// Generates coordinate entries for the 5-point 2D Poisson Laplacian on a
/// `grid × grid` mesh.
List<(int, int, double)> poisson2dEntries(int grid) {
  final entries = <(int, int, double)>[];
  for (var r = 0; r < grid; r++) {
    for (var c = 0; c < grid; c++) {
      final id = r * grid + c;
      entries.add((id, id, 4.0));
      if (r > 0) entries.add((id, (r - 1) * grid + c, -1.0));
      if (r + 1 < grid) entries.add((id, (r + 1) * grid + c, -1.0));
      if (c > 0) entries.add((id, r * grid + (c - 1), -1.0));
      if (c + 1 < grid) entries.add((id, r * grid + (c + 1), -1.0));
    }
  }
  return entries;
}

/// Constructs a 2D Poisson matrix in CSC format on a `grid × grid` mesh.
CscMatrix<double> poisson2dCsc(int grid) {
  final n = grid * grid;
  return CscMatrix<double>.fromEntries(n, n, poisson2dEntries(grid));
}

/// Constructs a 2D Poisson matrix in CSR format on a `grid × grid` mesh.
CsrMatrix<double> poisson2dCsr(int grid) {
  final n = grid * grid;
  return CsrMatrix<double>.fromEntries(n, n, poisson2dEntries(grid));
}

/// Reusable test double implementing [LinearOperator<double>] via closures.
final class FunctionLinearOperator implements LinearOperator<double> {
  const new({
    required this.rowCount,
    required this.columnCount,
    required Vector<double> Function(Vector<double> x) apply,
    Vector<double> Function(Vector<double> x)? applyTranspose,
    this.type = DataType.float64,
  }) : applyFn = apply,
       applyTransposeFn = applyTranspose;

  @override
  final int rowCount;

  @override
  final int columnCount;

  @override
  final DataType<double> type;

  final Vector<double> Function(Vector<double> x) applyFn;
  final Vector<double> Function(Vector<double> x)? applyTransposeFn;

  @override
  Vector<double> apply(Vector<double> x) => applyFn(x);

  @override
  Vector<double> applyTranspose(Vector<double> x) =>
      (applyTransposeFn ?? applyFn)(x);

  @override
  Vector<double> applyConjugateTranspose(Vector<double> x) => applyTranspose(x);

  @override
  LinearOperator<double> matrixMultiply(LinearOperator<double> other) =>
      throw UnsupportedError('Not needed in test double');
}

/// Verifies `applyTranspose` vs `applyConjugateTranspose` on a complex sparse
/// matrix constructed from a 2x2 complex dense matrix via [build].
void verifyComplexAdjointOperator(
  LinearOperator<Complex> Function(Matrix<Complex> dense) build,
) {
  final dense = Matrix<Complex>.fromRows([
    [const Complex(1, 2), const Complex(3, 4)],
    [const Complex(5, 6), const Complex(7, 8)],
  ], type: DataType.complex);
  final op = build(dense);
  final v = Vector<Complex>.fromList([
    const Complex(1, 0),
    const Complex(0, 1),
  ], type: DataType.complex);

  final vtA = op.applyTranspose(v);
  final vHA = op.applyConjugateTranspose(v);
  check(vtA[0]).equals(const Complex(-5, 7));
  check(vHA[0]).equals(const Complex(7, 3));
}
