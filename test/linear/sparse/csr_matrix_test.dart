import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('CsrMatrix construction and conversions', () {
    test('fromDense, toCoo, and toDense roundtrip', () {
      final dense = Matrix<double>.fromRows([
        [1.0, 0.0, 2.0],
        [0.0, 0.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      final coo = CooMatrix.fromDense(dense);
      final csr = coo.toCsr();

      check(csr.rowCount).equals(3);
      check(csr.columnCount).equals(3);
      check(csr.nonZeroCount).equals(6);
      check(csr.get(0, 0)).equals(1.0);
      check(csr.get(0, 1)).equals(0.0);
      check(csr.get(0, 2)).equals(2.0);
      check(csr.get(1, 2)).equals(3.0);
      check(csr.get(2, 0)).equals(4.0);

      final denseFromCsr = csr.toDense();
      check(denseFromCsr.toNestedList() as List)
          .deepEquals(dense.toNestedList() as List);

      final cooFromCsr = csr.toCoo();
      check(cooFromCsr.nonZeroCount).equals(6);
      check(cooFromCsr.toDense().toNestedList() as List)
          .deepEquals(dense.toNestedList() as List);
    });

    test('fromEntries constructor', () {
      final csr = CsrMatrix<double>.fromEntries(2, 2, [
        (0, 0, 5.0),
        (1, 1, 10.0),
      ], type: DataType.float64);
      check(csr.nonZeroCount).equals(2);
      check(csr.get(0, 0)).equals(5.0);
      check(csr.get(0, 1)).equals(0.0);
      check(csr.get(1, 1)).equals(10.0);
    });
  });

  group('CsrMatrix operations', () {
    test('SpMV apply and applyTranspose', () {
      final dense = Matrix<double>.fromRows([
        [10.0, 0.0, 0.0, 2.0],
        [0.0, 3.0, 0.0, 0.0],
        [1.0, 0.0, 4.0, 5.0],
      ]);
      final csr = CooMatrix.fromDense(dense).toCsr();
      final x = Vector<double>.fromList([2.0, 3.0, 1.0, 4.0]);

      final expected = dense.apply(x);
      check(csr.apply(x).toList()).deepEquals(expected.toList());

      final yT = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final expectedT = dense.applyTranspose(yT);
      check(csr.applyTranspose(yT).toList()).deepEquals(expectedT.toList());
    });

    test('matrixMultiply with dense matrix', () {
      final dense = Matrix<double>.fromRows([
        [1.0, 2.0],
        [0.0, 3.0],
      ]);
      final csr = CooMatrix.fromDense(dense).toCsr();
      final matmulRes = csr.matrixMultiply(dense);
      check(matmulRes).isA<Matrix<double>>();
      check(matmulRes.rowCount).equals(2);
      check(matmulRes.columnCount).equals(2);
      final x = Vector<double>.fromList([1.0, 0.0]);
      check(matmulRes.apply(x).toList()).deepEquals([1.0, 0.0]);

      // Check dense-sparse equivalence with larger rectangular matrices
      final denseA = Matrix<double>.fromRows([
        [2.0, 0.0, 1.0],
        [0.0, 3.0, 0.0],
      ]);
      final denseB = Matrix<double>.fromRows([
        [1.0, 2.0, 0.0, 4.0],
        [0.0, 1.0, 3.0, 0.0],
        [5.0, 0.0, 2.0, 1.0],
      ]);
      final csrA = CooMatrix.fromDense(denseA).toCsr();
      final denseAB = csrA.matrixMultiply(denseB);
      check(denseAB).isA<Matrix<double>>();
      final expectedAB = denseA * denseB;
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 4; c++) {
          check(
            denseAB.apply(
              Vector<double>.fromList([
                for (var i = 0; i < 4; i++)
                  if (i == c) 1.0 else 0.0,
              ]),
            )[r],
          ).isCloseTo(expectedAB.get(r, c), 1e-10);
        }
      }
    });

    test('matrixMultiply with CsrMatrix produces sparse CsrMatrix', () {
      final denseA = Matrix<double>.fromRows([
        [10.0, 0.0, 0.0, 2.0],
        [0.0, 3.0, 0.0, 0.0],
        [1.0, 0.0, 4.0, 5.0],
      ]);
      final denseB = Matrix<double>.fromRows([
        [1.0, 0.0],
        [0.0, 2.0],
        [3.0, 1.0],
        [0.0, 4.0],
      ]);

      final csrA = CooMatrix.fromDense(denseA).toCsr();
      final csrB = CooMatrix.fromDense(denseB).toCsr();

      final res = csrA.matrixMultiply(csrB);
      check(res).isA<CsrMatrix<double>>();
      final csrRes = res as CsrMatrix<double>;

      final expected = denseA * denseB;
      final denseRes = csrRes.toDense();
      for (var r = 0; r < 3; r++) {
        for (var c = 0; c < 2; c++) {
          check(denseRes.get(r, c)).isCloseTo(expected.get(r, c), 1e-10);
        }
      }
    });

    test('matrixMultiply with CooMatrix and CscMatrix', () {
      final denseA = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ]);
      final denseB = Matrix<double>.fromRows([
        [5.0, 6.0],
        [7.0, 8.0],
      ]);
      final csrA = CooMatrix.fromDense(denseA).toCsr();
      final cooB = CooMatrix.fromDense(denseB);
      final cscB = cooB.toCsc();

      final resFromCoo = csrA.matrixMultiply(cooB);
      check(resFromCoo).isA<CsrMatrix<double>>();
      final resFromCsc = csrA.matrixMultiply(cscB);
      check(resFromCsc).isA<CsrMatrix<double>>();

      final expected = denseA * denseB;
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 2; c++) {
          check((resFromCoo as CsrMatrix<double>).toDense().get(r, c))
              .isCloseTo(expected.get(r, c), 1e-10);
          check((resFromCsc as CsrMatrix<double>).toDense().get(r, c))
              .isCloseTo(expected.get(r, c), 1e-10);
        }
      }
    });

    test('matrixMultiply sparse cancellation drops exact zeros', () {
      final denseA = Matrix<double>.fromRows([
        [1.0, 1.0],
      ]);
      final denseB = Matrix<double>.fromRows([
        [2.0],
        [-2.0],
      ]);
      final csrA = CooMatrix.fromDense(denseA).toCsr();
      final csrB = CooMatrix.fromDense(denseB).toCsr();

      final res = csrA.matrixMultiply(csrB) as CsrMatrix<double>;
      check(res.rowCount).equals(1);
      check(res.columnCount).equals(1);
      check(res.nonZeroCount).equals(0);
      check(res.toDense().get(0, 0)).equals(0.0);
    });

    test('matrixMultiply with custom LinearOperator', () {
      final denseA = Matrix<double>.fromRows([
        [2.0, 0.0],
        [0.0, 3.0],
      ]);
      final csrA = CooMatrix.fromDense(denseA).toCsr();
      final customOp = _CustomScaleOperator(2, 2, DataType.float64, 5.0);

      final res = csrA.matrixMultiply(customOp);
      check(res).isA<Matrix<double>>();
      check(res.rowCount).equals(2);
      check(res.columnCount).equals(2);
      final x = Vector<double>.fromList([1.0, 2.0]);
      check(res.apply(x).toList()).deepEquals([10.0, 30.0]);
    });

    test('complex applyTranspose vs applyConjugateTranspose', () {
      final dense = Matrix<Complex>.fromRows([
        [const Complex(1, 2), const Complex(3, 4)],
        [const Complex(5, 6), const Complex(7, 8)],
      ], type: DataType.complex);
      final csr = CooMatrix<Complex>.fromDense(dense).toCsr();
      final v = Vector<Complex>.fromList([
        const Complex(1, 0),
        const Complex(0, 1),
      ], type: DataType.complex);

      final vtA = csr.applyTranspose(v);
      final vHA = csr.applyConjugateTranspose(v);
      check(vtA[0]).equals(const Complex(-5, 7));
      check(vHA[0]).equals(const Complex(7, 3));
    });
  });

  group('CsrMatrix error validation', () {
    final csr = CooMatrix<double>.fromDense(Matrix<double>.identity(2)).toCsr();

    test('out of bounds index throws RangeError', () {
      check(() => csr.get(-1, 0)).throws<RangeError>();
      check(() => csr.get(0, 5)).throws<RangeError>();
    });

    test('incompatible operator dimension throws ArgumentError', () {
      final vWrong = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(() => csr.apply(vWrong)).throws<ArgumentError>();
      check(() => csr.applyTranspose(vWrong)).throws<ArgumentError>();

      final wrongOp = Matrix<double>.filled(3, 2, 0.0);
      check(() => csr.matrixMultiply(wrongOp)).throws<ArgumentError>();
    });

    test('invalid internal buffer length or indexing throws', () {
      check(
        () => CsrMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowPointers: [0, 1],
          columnIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CsrMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowPointers: [0, 1, 1],
          columnIndices: [0, 1],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CsrMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowPointers: [1, 1, 1],
          columnIndices: [],
          values: [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CsrMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowPointers: [0, 2, 1],
          columnIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CsrMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowPointers: [0, 1, 2],
          columnIndices: [0, 2],
          values: [1.0, 2.0],
          type: DataType.float64,
        ),
      ).throws<RangeError>();
      check(
        () => CsrMatrix<double>(
          rowCount: -1,
          columnCount: 2,
          rowPointers: const [],
          columnIndices: const [],
          values: const [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
    });

    test('unsorted column indices throw ArgumentError', () {
      check(
        () => CsrMatrix<double>(
          rowCount: 1,
          columnCount: 3,
          rowPointers: [0, 2],
          columnIndices: [2, 0],
          values: [5.0, 3.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
    });

    test('conversions and vector operations', () {
      final fromDense = CsrMatrix<double>.fromDense(Matrix<double>.identity(2));
      check(fromDense.toCsc().nonZeroCount).equals(2);
      final vFlipped = Vector<double>(
        Vector<double>.fromList([1.0, 2.0]).tensor.flip(),
      );
      check(fromDense.apply(vFlipped).toList()).deepEquals([2.0, 1.0]);
      final vWrong = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(() => fromDense.applyConjugateTranspose(vWrong))
          .throws<ArgumentError>();
    });
  });

  group('CsrMatrix algebra', () {
    final a = CooMatrix<double>.fromEntries(2, 3, [
      (0, 0, 1.0),
      (0, 2, 2.0),
      (1, 1, 3.0),
    ]).toCsr();

    final b = CooMatrix<double>.fromEntries(2, 3, [
      (0, 0, 10.0),
      (1, 1, -3.0),
      (1, 2, 5.0),
    ]).toCsr();

    test('transposed', () {
      final at = a.transposed;
      check(at.rowCount).equals(3);
      check(at.columnCount).equals(2);
      check(at.get(0, 0)).equals(1.0);
      check(at.get(2, 0)).equals(2.0);
      check(at.get(1, 1)).equals(3.0);
      check(at.transposed == a).isTrue;
    });

    test('scale', () {
      final scaled = a.scale(2.0);
      check(scaled.get(0, 0)).equals(2.0);
      check(scaled.get(0, 2)).equals(4.0);
      check(scaled.get(1, 1)).equals(6.0);

      final zeroScaled = a.scale(0.0);
      check(zeroScaled.nonZeroCount).equals(0);
      check(zeroScaled.get(0, 0)).equals(0.0);
    });

    test('unary negation', () {
      final neg = -a;
      check(neg.get(0, 0)).equals(-1.0);
      check(neg.get(0, 2)).equals(-2.0);
      check(neg.get(1, 1)).equals(-3.0);
      check((-neg) == a).isTrue;
    });

    test('addition and subtraction', () {
      final sum = a + b;
      check(sum.rowCount).equals(2);
      check(sum.columnCount).equals(3);
      check(sum.get(0, 0)).equals(11.0);
      check(sum.get(1, 1)).equals(0.0);
      check(sum.get(1, 2)).equals(5.0);

      final diff = a - b;
      check(diff.get(0, 0)).equals(-9.0);
      check(diff.get(1, 1)).equals(6.0);
    });

    test('dimension mismatch throws ArgumentError', () {
      final badDim = CooMatrix<double>.fromEntries(3, 2, []).toCsr();
      check(() => a + badDim).throws<ArgumentError>();
      check(() => a - badDim).throws<ArgumentError>();
    });

    test('equality and hashCode', () {
      final a2 = CooMatrix<double>.fromEntries(2, 3, [
        (0, 2, 2.0),
        (1, 1, 3.0),
        (0, 0, 1.0),
      ]).toCsr();
      check(a == a2).isTrue;
      check(a.hashCode).equals(a2.hashCode);
      check(a == b).isFalse;

      // Explicit zero element does not violate hashCode contract
      final withExplicitZero = CsrMatrix<double>(
        rowCount: 2,
        columnCount: 3,
        rowPointers: [0, 3, 4],
        columnIndices: [0, 1, 2, 1],
        values: [1.0, 0.0, 2.0, 3.0],
        type: DataType.float64,
      );
      check(a == withExplicitZero).isTrue;
      check(a.hashCode).equals(withExplicitZero.hashCode);

      // Different row for same non-zero value produces different hashCode
      final mRow0 = CsrMatrix<double>(
        rowCount: 2,
        columnCount: 2,
        rowPointers: [0, 1, 1],
        columnIndices: [0],
        values: [5.0],
        type: DataType.float64,
      );
      final mRow1 = CsrMatrix<double>(
        rowCount: 2,
        columnCount: 2,
        rowPointers: [0, 0, 1],
        columnIndices: [0],
        values: [5.0],
        type: DataType.float64,
      );
      check(mRow0 == mRow1).isFalse;
      check(mRow0.hashCode == mRow1.hashCode).isFalse;
    });

    test('constructor rejects unsorted or duplicate columnIndices', () {
      check(
        () => CsrMatrix<double>(
          rowCount: 1,
          columnCount: 3,
          rowPointers: [0, 2],
          columnIndices: [2, 1],
          values: [1.0, 2.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CsrMatrix<double>(
          rowCount: 1,
          columnCount: 3,
          rowPointers: [0, 2],
          columnIndices: [1, 1],
          values: [1.0, 2.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
    });

    test('string conversion', () {
      check(a.toString()).contains('CsrMatrix<double>(2 x 3, nonZeroCount: 3)');
    });

    test('binary-search get, O(nonZeroCount) toCsc/transposed/conjugateTranspose, scale(0), and cross-type ==', () {
      final denseLike = CsrMatrix<double>(
        rowCount: 2,
        columnCount: 5,
        rowPointers: [0, 4, 5],
        columnIndices: [0, 1, 3, 4, 2],
        values: [10.0, 20.0, 30.0, 40.0, 50.0],
        type: DataType.float64,
      );
      check(denseLike.get(0, 0)).equals(10.0);
      check(denseLike.get(0, 1)).equals(20.0);
      check(denseLike.get(0, 2)).equals(0.0);
      check(denseLike.get(0, 3)).equals(30.0);
      check(denseLike.get(0, 4)).equals(40.0);
      check(denseLike.get(1, 2)).equals(50.0);

      final cscFromDenseLike = denseLike.toCsc();
      check(cscFromDenseLike.get(0, 3)).equals(30.0);
      check(cscFromDenseLike.get(1, 2)).equals(50.0);
      check(denseLike.transposed.get(3, 0)).equals(30.0);

      // Explicit zeros in CSR are stripped on toCsc and skipped in operator == across types
      final dZero = CsrMatrix<double>(
        rowCount: 1,
        columnCount: 1,
        rowPointers: [0, 1],
        columnIndices: [0],
        values: [0.0],
        type: DataType.float64,
      );
      final iNonZero = CsrMatrix<int>(
        rowCount: 1,
        columnCount: 1,
        rowPointers: [0, 1],
        columnIndices: [0],
        values: [5],
        type: DataType.int32,
      );
      check(dZero == iNonZero).isFalse;
      check(dZero.toCsc().nonZeroCount).equals(0);

      final cCsr = CsrMatrix<Complex>.fromEntries(2, 2, const [
        (0, 1, Complex(1.0, 2.0)),
      ], type: DataType.complex);
      final adj = cCsr.conjugateTranspose;
      check(adj.get(1, 0)).equals(const Complex(1.0, -2.0));

      final infCsr = CsrMatrix<double>.fromEntries(1, 2, const [
        (0, 0, 2.0),
        (0, 1, double.infinity),
      ]);
      final zeroScaled = infCsr.scale(0.0);
      check(zeroScaled.get(0, 0)).equals(0.0);
      check(zeroScaled.get(0, 1).isNaN).isTrue;
    });

    test('pointer validation and sparse merge edge branches', () {
      check(
        () => CsrMatrix<double>(
          rowCount: 1,
          columnCount: 2,
          rowPointers: [0, 0],
          columnIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CsrMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowPointers: [0, 1, 0],
          columnIndices: const [],
          values: const [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();

      final mLeft = CsrMatrix<double>.fromEntries(1, 4, const [
        (0, 1, 2.0),
        (0, 3, 4.0),
      ]);
      final mRight = CsrMatrix<double>.fromEntries(1, 4, const [
        (0, 0, 1.0),
        (0, 2, 3.0),
      ]);
      final added = mLeft + mRight;
      check(added.get(0, 0)).equals(1.0);
      check(added.get(0, 1)).equals(2.0);
      check(added.get(0, 2)).equals(3.0);
      check(added.get(0, 3)).equals(4.0);

      final subbed = mLeft - mRight;
      check(subbed.get(0, 0)).equals(-1.0);
      check(subbed.get(0, 1)).equals(2.0);
      check(subbed.get(0, 2)).equals(-3.0);
      check(subbed.get(0, 3)).equals(4.0);
    });

    test('operator * computes sparse-sparse product with zero pruning', () {
      final left = CsrMatrix<double>.fromEntries(2, 3, const [
        (0, 0, 1.0),
        (0, 1, 2.0),
        (1, 2, -1.0),
      ]);
      final right = CsrMatrix<double>.fromEntries(3, 2, const [
        (0, 0, 2.0),
        (1, 0, -1.0), // cancels row 0 col 0: 1*2 + 2*(-1) = 0
        (1, 1, 3.0),
        (2, 1, 4.0),
      ]);
      final prod = left * right;
      check(prod).isA<CsrMatrix<double>>();
      check(prod.nonZeroCount).equals(2);
      check(prod.get(0, 0)).equals(0.0);
      check(prod.get(0, 1)).equals(6.0);
      check(prod.get(1, 1)).equals(-4.0);

      check(() => left * CsrMatrix<double>.fromEntries(2, 2, const []))
          .throws<ArgumentError>();
    });

    test('solveLowerTriangular and solveUpperTriangular handle unitDiagonal and combined L+U', () {
      // Store combined L+U in a single CSR matrix (as produced by ILU)
      final lu = CsrMatrix<double>.fromDense(
        Matrix<double>.fromRows([
          [2.0, 1.0, 0.0],
          [3.0, 4.0, -1.0],
          [1.0, 2.0, 5.0],
        ]),
      );
      final b = Vector<double>.fromList([4.0, 10.0, 14.0]);

      final xLowerUnit = lu.solveLowerTriangular(b, unitDiagonal: true);
      check(xLowerUnit.toList()).deepEquals([4.0, -2.0, 14.0]);

      final xUpper = lu.solveUpperTriangular(xLowerUnit);
      check(xUpper[2]).isCloseTo(14.0 / 5.0, 1e-12);
      check(xUpper[1]).isCloseTo((-2.0 + 14.0 / 5.0) / 4.0, 1e-12);
      check(xUpper[0]).isCloseTo((4.0 - xUpper[1]) / 2.0, 1e-12);

      // Complex generic path
      final cLower = CsrMatrix<Complex>.fromEntries(2, 2, const [
        (0, 0, Complex(2.0, 0.0)),
        (1, 0, Complex(0.0, 1.0)),
        (1, 1, Complex(3.0, 0.0)),
      ], type: DataType.complex);
      final cb = Vector<Complex>.fromList(const [
        Complex(4.0, 0.0),
        Complex(3.0, 2.0),
      ], type: DataType.complex);
      final cx = cLower.solveLowerTriangular(cb);
      check(cx.toList())
          .deepEquals(const [Complex(2.0, 0.0), Complex(1.0, 0.0)]);
    });

    test(
      'triangular solves validate squareness, length, and non-zero diagonal',
      () {
        final rect = CsrMatrix<double>.fromEntries(2, 3, const []);
        check(
          () => rect.solveLowerTriangular(Vector<double>.fromList([1.0, 2.0])),
        ).throws<ArgumentError>();

        final zeroDiag = CsrMatrix<double>.fromEntries(2, 2, const [
          (0, 0, 1.0),
          (1, 0, 2.0),
        ]);
        check(
          () => zeroDiag.solveLowerTriangular(
            Vector<double>.fromList([1.0, 2.0]),
          ),
        ).throws<StateError>();
        check(
          () => zeroDiag.solveUpperTriangular(Vector<double>.fromList([1.0])),
        ).throws<ArgumentError>();
        final missingUpperDiag = CsrMatrix<Complex>.fromEntries(
          1,
          1,
          const [],
          type: DataType.complex,
        );
        check(
          () => missingUpperDiag.solveUpperTriangular(
            Vector<Complex>.fromList(const [
              Complex(1.0, 0.0),
            ], type: DataType.complex),
          ),
        ).throws<StateError>();
      },
    );
  });
}

class _CustomScaleOperator implements LinearOperator<double> {
  new(this.rowCount, this.columnCount, this.type, this.scale);

  @override
  final int rowCount;

  @override
  final int columnCount;

  @override
  final DataType<double> type;

  final double scale;

  @override
  Vector<double> apply(Vector<double> x) =>
      Vector<double>.generate(rowCount, (i) => x[i] * scale, type: type);

  @override
  Vector<double> applyTranspose(Vector<double> x) => apply(x);

  @override
  Vector<double> applyConjugateTranspose(Vector<double> x) => apply(x);

  @override
  LinearOperator<double> matrixMultiply(LinearOperator<double> other) =>
      throw UnimplementedError();
}
