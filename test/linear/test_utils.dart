import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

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

/// Registers standard sparse matrix algebra tests (`transposed`,
/// `conjugateTranspose`, `scale`, unary negation, addition/subtraction, and
/// dimension mismatch validation) for a sparse matrix format [M].
void registerSparseAlgebraTests<M extends LinearOperator<double>, CM>({
  required M Function(int rows, int cols, List<(int, int, double)> entries)
  fromDoubleEntries,
  required CM Function(int rows, int cols, List<(int, int, Complex)> entries)
  fromComplexEntries,
  required double Function(M m, int r, int c) getDouble,
  required Complex Function(CM m, int r, int c) getComplex,
  required int Function(M m) nonZeroCount,
  required M Function(M m) transpose,
  required CM Function(CM m) conjugateTranspose,
  required M Function(M m, double factor) scale,
  required M Function(M m) negate,
  required M Function(M a, M b) add,
  required M Function(M a, M b) subtract,
}) {
  final a = fromDoubleEntries(2, 3, const [
    (0, 0, 1.0),
    (0, 2, 2.0),
    (1, 1, 3.0),
  ]);
  final b = fromDoubleEntries(2, 3, const [
    (0, 0, 10.0),
    (1, 1, -3.0),
    (1, 2, 5.0),
  ]);

  test('transposed', () {
    final at = transpose(a);
    check(at.rowCount).equals(3);
    check(at.columnCount).equals(2);
    check(getDouble(at, 0, 0)).equals(1.0);
    check(getDouble(at, 2, 0)).equals(2.0);
    check(getDouble(at, 1, 1)).equals(3.0);
    check(transpose(at) == a).isTrue;
  });

  test('conjugateTranspose', () {
    final c = fromComplexEntries(2, 2, const [(0, 1, Complex(2.0, -3.0))]);
    final adj = conjugateTranspose(c);
    check(getComplex(adj, 1, 0)).equals(const Complex(2.0, 3.0));
  });

  test('scale', () {
    final scaled = scale(a, 2.0);
    check(getDouble(scaled, 0, 0)).equals(2.0);
    check(getDouble(scaled, 0, 2)).equals(4.0);
    check(getDouble(scaled, 1, 1)).equals(6.0);

    final zeroScaled = scale(a, 0.0);
    check(nonZeroCount(zeroScaled)).equals(0);
    check(getDouble(zeroScaled, 0, 0)).equals(0.0);
  });

  test('unary negation', () {
    final neg = negate(a);
    check(getDouble(neg, 0, 0)).equals(-1.0);
    check(getDouble(neg, 0, 2)).equals(-2.0);
    check(getDouble(neg, 1, 1)).equals(-3.0);
    check(negate(neg) == a).isTrue;
  });

  test('addition and subtraction', () {
    final sum = add(a, b);
    check(sum.rowCount).equals(2);
    check(sum.columnCount).equals(3);
    check(getDouble(sum, 0, 0)).equals(11.0);
    check(getDouble(sum, 1, 1)).equals(0.0);
    check(getDouble(sum, 1, 2)).equals(5.0);

    final diff = subtract(a, b);
    check(getDouble(diff, 0, 0)).equals(-9.0);
    check(getDouble(diff, 1, 1)).equals(6.0);
  });

  test('dimension mismatch throws ArgumentError', () {
    final badDim = fromDoubleEntries(3, 2, const []);
    check(() => add(a, badDim)).throws<ArgumentError>();
    check(() => subtract(a, badDim)).throws<ArgumentError>();
  });
}
