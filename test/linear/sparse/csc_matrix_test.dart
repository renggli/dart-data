import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('CscMatrix construction and conversions', () {
    test('fromDense, toCoo, and toDense roundtrip', () {
      final dense = Matrix<double>.fromRows([
        [1.0, 0.0, 2.0],
        [0.0, 0.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      final coo = CooMatrix.fromDense(dense);
      final csc = coo.toCsc();

      check(csc.rowCount).equals(3);
      check(csc.columnCount).equals(3);
      check(csc.nonZeroCount).equals(6);
      check(csc.get(0, 0)).equals(1.0);
      check(csc.get(0, 1)).equals(0.0);
      check(csc.get(0, 2)).equals(2.0);
      check(csc.get(1, 2)).equals(3.0);
      check(csc.get(2, 0)).equals(4.0);
      check(csc.get(2, 1)).equals(5.0);

      final denseFromCsc = csc.toDense();
      check(denseFromCsc.toNestedList() as List)
          .deepEquals(dense.toNestedList() as List);

      final cooFromCsc = csc.toCoo();
      check(cooFromCsc.nonZeroCount).equals(6);
      check(cooFromCsc.toDense().toNestedList() as List)
          .deepEquals(dense.toNestedList() as List);
    });

    test('fromEntries constructor', () {
      final cscEntries = CscMatrix<double>.fromEntries(2, 2, [(0, 0, 5.0)]);
      check(cscEntries.get(0, 0)).equals(5.0);
      check(cscEntries.get(1, 0)).equals(0.0);
      check(cscEntries.get(0, 1)).equals(0.0);
    });
  });

  group('CscMatrix operations', () {
    test('SpMV apply and applyTranspose', () {
      final dense = Matrix<double>.fromRows([
        [10.0, 0.0, 0.0, 2.0],
        [0.0, 3.0, 0.0, 0.0],
        [1.0, 0.0, 4.0, 5.0],
      ]);
      final csc = CooMatrix.fromDense(dense).toCsc();
      final x = Vector<double>.fromList([2.0, 3.0, 1.0, 4.0]);

      final expected = dense.apply(x);
      check(csc.apply(x).toList()).deepEquals(expected.toList());

      final yT = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final expectedT = dense.applyTranspose(yT);
      check(csc.applyTranspose(yT).toList()).deepEquals(expectedT.toList());
    });

    test('non-contiguous applyTranspose', () {
      final cscEntries = CscMatrix<double>.fromEntries(2, 2, [
        (0, 0, 5.0),
        (1, 1, 10.0),
      ]);
      final vFlipped = Vector<double>(
        Tensor<double>.fromIterable([1.0, 2.0]).flip(),
      );
      check(vFlipped.tensor.isContiguous).isFalse;
      final res = cscEntries.applyTranspose(vFlipped);
      check(res[0]).equals(10.0);
      check(res[1]).equals(10.0);
    });

    test('matrixMultiply with dense matrix', () {
      final dense = Matrix<double>.fromRows([
        [1.0, 2.0],
        [0.0, 3.0],
      ]);
      final csc = CooMatrix.fromDense(dense).toCsc();
      final matmulRes = csc.matrixMultiply(dense);
      check(matmulRes.rowCount).equals(2);
      check(matmulRes.columnCount).equals(2);
      final x = Vector<double>.fromList([1.0, 0.0]);
      check(matmulRes.apply(x).toList()).deepEquals([1.0, 0.0]);
    });

    test('complex applyTranspose vs applyConjugateTranspose', () {
      final dense = Matrix<Complex>.fromRows([
        [const Complex(1, 2), const Complex(3, 4)],
        [const Complex(5, 6), const Complex(7, 8)],
      ], type: DataType.complex);
      final csc = CooMatrix<Complex>.fromDense(dense).toCsc();
      final v = Vector<Complex>.fromList([
        const Complex(1, 0),
        const Complex(0, 1),
      ], type: DataType.complex);

      final vtA = csc.applyTranspose(v);
      final vHA = csc.applyConjugateTranspose(v);
      check(vtA[0]).equals(const Complex(-5, 7));
      check(vHA[0]).equals(const Complex(7, 3));
    });
  });

  group('CscMatrix error validation', () {
    final csc = CooMatrix<double>.fromDense(Matrix<double>.identity(2)).toCsc();

    test('out of bounds index throws RangeError', () {
      check(() => csc.get(-1, 0)).throws<RangeError>();
      check(() => csc.get(0, 5)).throws<RangeError>();
    });

    test('incompatible operator dimension throws ArgumentError', () {
      final vWrong = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(() => csc.apply(vWrong)).throws<ArgumentError>();
      check(() => csc.applyTranspose(vWrong)).throws<ArgumentError>();
    });

    test('invalid internal buffer length or indexing throws', () {
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          columnPointers: [0, 1],
          rowIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          columnPointers: [0, 1, 1],
          rowIndices: [0, 1],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          columnPointers: [1, 1, 1],
          rowIndices: [],
          values: [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          columnPointers: [0, 2, 1],
          rowIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          columnPointers: [0, 1, 2],
          rowIndices: [0, 2],
          values: [1.0, 2.0],
          type: DataType.float64,
        ),
      ).throws<RangeError>();
      check(
        () => CscMatrix<double>(
          rowCount: -1,
          columnCount: 2,
          columnPointers: const [0, 0, 0],
          rowIndices: const [],
          values: const [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
    });

    test('unsorted row indices throw ArgumentError', () {
      check(
        () => CscMatrix<double>(
          rowCount: 3,
          columnCount: 1,
          columnPointers: [0, 2],
          rowIndices: [2, 0],
          values: [5.0, 3.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
    });

    test('conversions and vector operations', () {
      final fromDense = CscMatrix<double>.fromDense(Matrix<double>.identity(2));
      check(fromDense.toCsr().nonZeroCount).equals(2);
      final vFlipped = Vector<double>(
        Vector<double>.fromList([1.0, 2.0]).tensor.flip(),
      );
      check(fromDense.applyConjugateTranspose(vFlipped).toList())
          .deepEquals([2.0, 1.0]);
      final vWrong = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(() => fromDense.applyConjugateTranspose(vWrong))
          .throws<ArgumentError>();
    });
  });

  group('CscMatrix algebra', () {
    final a = CooMatrix<double>.fromEntries(2, 3, [
      (0, 0, 1.0),
      (0, 2, 2.0),
      (1, 1, 3.0),
    ]).toCsc();

    final b = CooMatrix<double>.fromEntries(2, 3, [
      (0, 0, 10.0),
      (1, 1, -3.0),
      (1, 2, 5.0),
    ]).toCsc();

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
      final badDim = CooMatrix<double>.fromEntries(3, 2, []).toCsc();
      check(() => a + badDim).throws<ArgumentError>();
      check(() => a - badDim).throws<ArgumentError>();
    });

    test('equality and hashCode', () {
      final a2 = CooMatrix<double>.fromEntries(2, 3, [
        (0, 2, 2.0),
        (1, 1, 3.0),
        (0, 0, 1.0),
      ]).toCsc();
      check(a == a2).isTrue;
      check(a.hashCode).equals(a2.hashCode);
      check(a == b).isFalse;

      // Explicit zero element does not violate hashCode contract
      final withExplicitZero = CscMatrix<double>(
        rowCount: 2,
        columnCount: 3,
        columnPointers: [0, 1, 3, 4],
        rowIndices: [0, 0, 1, 0],
        values: [1.0, 0.0, 3.0, 2.0],
        type: DataType.float64,
      );
      check(a == withExplicitZero).isTrue;
      check(a.hashCode).equals(withExplicitZero.hashCode);

      // Different column for same non-zero value produces different hashCode
      final mCol0 = CscMatrix<double>(
        rowCount: 2,
        columnCount: 2,
        columnPointers: [0, 1, 1],
        rowIndices: [0],
        values: [5.0],
        type: DataType.float64,
      );
      final mCol1 = CscMatrix<double>(
        rowCount: 2,
        columnCount: 2,
        columnPointers: [0, 0, 1],
        rowIndices: [0],
        values: [5.0],
        type: DataType.float64,
      );
      check(mCol0 == mCol1).isFalse;
      check(mCol0.hashCode == mCol1.hashCode).isFalse;
    });

    test('constructor rejects duplicate rowIndices in column', () {
      check(
        () => CscMatrix<double>(
          rowCount: 3,
          columnCount: 1,
          columnPointers: [0, 2],
          rowIndices: [1, 1],
          values: [1.0, 2.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
    });

    test('string conversion', () {
      check(a.toString()).contains('CscMatrix<double>(2 x 3, nonZeroCount: 3)');
    });

    test('binary-search get, O(nonZeroCount) toCsr/transposed/conjugateTranspose, scale(0), and cross-type ==', () {
      final denseLike = CscMatrix<double>(
        rowCount: 5,
        columnCount: 2,
        columnPointers: [0, 4, 5],
        rowIndices: [0, 1, 3, 4, 2],
        values: [10.0, 20.0, 30.0, 40.0, 50.0],
        type: DataType.float64,
      );
      check(denseLike.get(0, 0)).equals(10.0);
      check(denseLike.get(1, 0)).equals(20.0);
      check(denseLike.get(2, 0)).equals(0.0);
      check(denseLike.get(3, 0)).equals(30.0);
      check(denseLike.get(4, 0)).equals(40.0);
      check(denseLike.get(2, 1)).equals(50.0);

      final csrFromDenseLike = denseLike.toCsr();
      check(csrFromDenseLike.get(3, 0)).equals(30.0);
      check(csrFromDenseLike.get(2, 1)).equals(50.0);
      check(denseLike.transposed.get(0, 3)).equals(30.0);

      final dZero = CscMatrix<double>(
        rowCount: 1,
        columnCount: 1,
        columnPointers: [0, 1],
        rowIndices: [0],
        values: [0.0],
        type: DataType.float64,
      );
      final iNonZero = CscMatrix<int>(
        rowCount: 1,
        columnCount: 1,
        columnPointers: [0, 1],
        rowIndices: [0],
        values: [5],
        type: DataType.int32,
      );
      check(dZero == iNonZero).isFalse;
      check(dZero.toCsr().nonZeroCount).equals(0);

      final cCsc = CscMatrix<Complex>.fromEntries(2, 2, const [
        (0, 1, Complex(1.0, 2.0)),
      ], type: DataType.complex);
      final adj = cCsc.conjugateTranspose;
      check(adj.get(1, 0)).equals(const Complex(1.0, -2.0));

      final infCsc = CscMatrix<double>.fromEntries(2, 1, const [
        (0, 0, 2.0),
        (1, 0, double.infinity),
      ]);
      final zeroScaled = infCsc.scale(0.0);
      check(zeroScaled.get(0, 0)).equals(0.0);
      check(zeroScaled.get(1, 0).isNaN).isTrue;
    });

    test('pointer validation and sparse merge edge branches', () {
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 1,
          columnPointers: [0, 0],
          rowIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CscMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          columnPointers: [0, 1, 0],
          rowIndices: const [],
          values: const [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();

      final mLeft = CscMatrix<double>.fromEntries(4, 1, const [
        (1, 0, 2.0),
        (3, 0, 4.0),
      ]);
      final mRight = CscMatrix<double>.fromEntries(4, 1, const [
        (0, 0, 1.0),
        (2, 0, 3.0),
      ]);
      final added = mLeft + mRight;
      check(added.get(0, 0)).equals(1.0);
      check(added.get(1, 0)).equals(2.0);
      check(added.get(2, 0)).equals(3.0);
      check(added.get(3, 0)).equals(4.0);

      final subbed = mLeft - mRight;
      check(subbed.get(0, 0)).equals(-1.0);
      check(subbed.get(1, 0)).equals(2.0);
      check(subbed.get(2, 0)).equals(-3.0);
      check(subbed.get(3, 0)).equals(4.0);
    });

    test('operator * computes native CSC sparse product with zero pruning', () {
      final left = CscMatrix<double>.fromEntries(2, 3, const [
        (0, 0, 1.0),
        (0, 1, 2.0),
        (1, 2, -1.0),
      ]);
      final right = CscMatrix<double>.fromEntries(3, 2, const [
        (0, 0, 2.0),
        (1, 0, -1.0),
        (1, 1, 3.0),
        (2, 1, 4.0),
      ]);
      final prod = left * right;
      check(prod).isA<CscMatrix<double>>();
      check(prod.nonZeroCount).equals(2);
      check(prod.get(0, 0)).equals(0.0);
      check(prod.get(0, 1)).equals(6.0);
      check(prod.get(1, 1)).equals(-4.0);
      check(left.matrixMultiply(right.toCoo())).isA<CscMatrix<double>>();
      check(() => left * CscMatrix<double>.fromEntries(2, 2, const []))
          .throws<ArgumentError>();
    });

    test('solveLowerTriangular, solveUpperTriangular, and complex path', () {
      final lu = CscMatrix<double>.fromDense(
        Matrix<double>.fromRows([
          [2.0, 1.0, 0.0],
          [3.0, 4.0, -1.0],
          [1.0, 2.0, 5.0],
        ]),
      );
      final b = Vector<double>.fromList([4.0, 10.0, 14.0]);
      final xLower = lu.solveLowerTriangular(b, unitDiagonal: true);
      check(xLower.toList()).deepEquals([4.0, -2.0, 14.0]);
      final xUpper = lu.solveUpperTriangular(xLower);
      check(xUpper[2]).isCloseTo(14.0 / 5.0, 1e-12);

      final cUpper = CscMatrix<Complex>.fromEntries(2, 2, const [
        (0, 0, Complex(2.0, 0.0)),
        (0, 1, Complex(0.0, 1.0)),
        (1, 1, Complex(3.0, 0.0)),
      ], type: DataType.complex);
      final cb = Vector<Complex>.fromList(const [
        Complex(2.0, 2.0),
        Complex(6.0, 0.0),
      ], type: DataType.complex);
      check(cUpper.solveUpperTriangular(cb).toList())
          .deepEquals(const [Complex(1.0, 0.0), Complex(2.0, 0.0)]);

      final zeroDiag = CscMatrix<double>.fromEntries(2, 2, const [(0, 0, 1.0)]);
      check(
        () =>
            zeroDiag.solveLowerTriangular(Vector<double>.fromList([1.0, 1.0])),
      ).throws<StateError>();
      check(() => zeroDiag.solveUpperTriangular(Vector<double>.fromList([1.0])))
          .throws<ArgumentError>();
    });

    test(
      'permute reorders rows and columns cleanly and validates permutations',
      () {
        final m = CscMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [1.0, 2.0, 0.0],
            [0.0, 3.0, 4.0],
            [5.0, 0.0, 6.0],
          ]),
        );
        final p = [2, 0, 1];
        final sym = m.permute(rowPerm: p, colPerm: p);
        check(sym.get(0, 0)).equals(6.0);
        check(sym.get(0, 1)).equals(5.0);
        check(sym.get(2, 2)).equals(3.0);

        // Omitted rowPerm / colPerm default to identity permutations.
        final unchanged = m.permute();
        check(unchanged).equals(m);

        final rowOnly = m.permute(rowPerm: p);
        check(rowOnly.get(0, 0)).equals(m.get(2, 0));
        check(rowOnly.get(1, 1)).equals(m.get(0, 1));

        final colOnly = m.permute(colPerm: p);
        check(colOnly.get(0, 0)).equals(m.get(0, 2));
        check(colOnly.get(1, 1)).equals(m.get(1, 0));

        // Rectangular matrix with independent row/column permutations.
        final rect = CscMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [1.0, 2.0, 3.0],
            [4.0, 5.0, 6.0],
          ]),
        );
        final rectRow = rect.permute(rowPerm: [1, 0]);
        check(rectRow.get(0, 2)).equals(6.0);
        final rectCol = rect.permute(colPerm: [2, 0, 1]);
        check(rectCol.get(1, 0)).equals(6.0);

        check(() => m.permute(rowPerm: [0, 1])).throws<ArgumentError>();
        check(() => m.permute(rowPerm: [0, 0, 1])).throws<ArgumentError>();
        check(() => m.permute(rowPerm: [0, 5, 1])).throws<RangeError>();
        check(() => m.permute(rowPerm: p, colPerm: [0, 0, 1]))
            .throws<ArgumentError>();
        check(() => m.permute(colPerm: [0, 1])).throws<ArgumentError>();
        check(() => m.permute(colPerm: [0, 5, 1])).throws<RangeError>();
      },
    );

    test(
      'matrixMultiply and triangular solve handle CSC dispatch and error cases',
      () {
        final a = CscMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [2.0, 0.0],
            [1.0, 3.0],
          ]),
        );
        final prod = a.matrixMultiply(a);
        check(prod).isA<CscMatrix<double>>();
        check(prod.apply(Vector<double>.fromList([1.0, 1.0])).toList())
            .deepEquals([4.0, 14.0]);

        final rect = CscMatrix<double>.fromDense(
          Matrix<double>.fromRows([
            [1.0, 2.0, 3.0],
            [4.0, 5.0, 6.0],
          ]),
        );
        check(() => rect.matrixMultiply(a)).throws<ArgumentError>();
        check(
          () => rect.solveLowerTriangular(Vector<double>.fromList([1.0, 2.0])),
        ).throws<ArgumentError>();

        final missingDiagFrac = CscMatrix<Fraction>.fromDense(
          Matrix<Fraction>.fromRows([
            [Fraction.zero, Fraction.one],
            [Fraction.one, Fraction.one],
          ], type: DataType.fraction),
        );
        check(
          () => missingDiagFrac.solveLowerTriangular(
            Vector<Fraction>.fromList([
              Fraction.one,
              Fraction.one,
            ], type: DataType.fraction),
          ),
        ).throws<StateError>();
      },
    );
  });
}
