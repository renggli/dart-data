import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('CooMatrix construction and conversions', () {
    test('fromDense and conversions', () {
      final dense = Matrix<double>.fromRows([
        [1.0, 0.0, 2.0],
        [0.0, 0.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      final coo = CooMatrix.fromDense(dense);
      check(coo.rowCount).equals(3);
      check(coo.columnCount).equals(3);
      check(coo.nonZeroCount).equals(6);
      check(coo.get(0, 0)).equals(1.0);
      check(coo.get(0, 1)).equals(0.0);
      check(coo.get(0, 2)).equals(2.0);
      check(coo.get(2, 1)).equals(5.0);

      final denseRoundtrip = coo.toDense();
      check(denseRoundtrip.toNestedList() as List)
          .deepEquals(dense.toNestedList() as List);
    });

    test('fromEntries and duplicates handling', () {
      final coo = CooMatrix<double>.fromEntries(2, 2, [
        (0, 0, 1.0),
        (0, 0, 4.0),
        (0, 1, 2.0),
        (1, 1, 3.0),
      ], type: DataType.float64);
      check(coo.nonZeroCount).equals(4);
      check(coo.get(0, 0)).equals(5.0);
      check(coo.get(0, 1)).equals(2.0);
      check(coo.get(1, 0)).equals(0.0);
      check(coo.get(1, 1)).equals(3.0);

      final dense = coo.toDense();
      check(dense.get(0, 0)).equals(5.0);

      final csr = coo.toCsr();
      check(csr.nonZeroCount).equals(3);
      check(csr.get(0, 0)).equals(5.0);
      check(csr.toDense().get(0, 0)).equals(5.0);

      final csc = coo.toCsc();
      check(csc.nonZeroCount).equals(3);

      // Duplicate entries canceling out to zero
      final cancelingCoo = CooMatrix<double>.fromEntries(2, 2, [
        (0, 0, 3.0),
        (0, 0, -3.0),
        (0, 1, 2.0),
      ], type: DataType.float64);
      final cancelingCsr = cancelingCoo.toCsr();
      check(cancelingCsr.nonZeroCount).equals(1);
      check(cancelingCsr.get(0, 0)).equals(0.0);
      check(cancelingCsr.get(0, 1)).equals(2.0);

      final cancelingCsc = cancelingCoo.toCsc();
      check(cancelingCsc.nonZeroCount).equals(1);
      check(cancelingCsc.get(0, 0)).equals(0.0);
      check(cancelingCsc.get(0, 1)).equals(2.0);
      check(csc.get(0, 0)).equals(5.0);
      check(csc.toDense().get(0, 0)).equals(5.0);
    });
  });

  group('CooMatrix operations', () {
    test('SpMV apply and applyTranspose', () {
      final dense = Matrix<double>.fromRows([
        [10.0, 0.0, 0.0, 2.0],
        [0.0, 3.0, 0.0, 0.0],
        [1.0, 0.0, 4.0, 5.0],
      ]);
      final coo = CooMatrix.fromDense(dense);
      final x = Vector<double>.fromList([2.0, 3.0, 1.0, 4.0]);

      final expected = dense.apply(x);
      check(coo.apply(x).toList()).deepEquals(expected.toList());

      final yT = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final expectedT = dense.applyTranspose(yT);
      check(coo.applyTranspose(yT).toList()).deepEquals(expectedT.toList());
    });

    test('matrixMultiply with dense matrix', () {
      final dense = Matrix<double>.fromRows([
        [1.0, 2.0],
        [0.0, 3.0],
      ]);
      final coo = CooMatrix.fromDense(dense);
      final res = coo.matrixMultiply(dense);
      check(res.rowCount).equals(2);
      check(res.columnCount).equals(2);
      final x = Vector<double>.fromList([1.0, 0.0]);
      check(res.apply(x).toList()).deepEquals([1.0, 0.0]);
    });

    test('complex applyTranspose vs applyConjugateTranspose', () {
      final dense = Matrix<Complex>.fromRows([
        [const Complex(1, 2), const Complex(3, 4)],
        [const Complex(5, 6), const Complex(7, 8)],
      ], type: DataType.complex);
      final coo = CooMatrix<Complex>.fromDense(dense);
      final v = Vector<Complex>.fromList([
        const Complex(1, 0),
        const Complex(0, 1),
      ], type: DataType.complex);

      final vtA = coo.applyTranspose(v);
      final vHA = coo.applyConjugateTranspose(v);
      check(vtA[0]).equals(const Complex(-5, 7));
      check(vHA[0]).equals(const Complex(7, 3));
    });
  });

  group('CooMatrix error validation', () {
    final coo = CooMatrix<double>.fromDense(Matrix<double>.identity(2));

    test('out of bounds index throws RangeError', () {
      check(() => coo.get(-1, 0)).throws<RangeError>();
      check(() => coo.get(0, 5)).throws<RangeError>();
      check(() => CooMatrix<double>.fromEntries(2, 2, [(-1, 0, 1.0)]))
          .throws<RangeError>();
    });

    test('incompatible operator dimension throws ArgumentError', () {
      final vWrong = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(() => coo.apply(vWrong)).throws<ArgumentError>();
      check(() => coo.applyTranspose(vWrong)).throws<ArgumentError>();
    });

    test('invalid internal buffer length or indexing throws', () {
      check(
        () => CooMatrix<double>(
          rowCount: -1,
          columnCount: 2,
          rowIndices: [],
          columnIndices: [],
          values: [],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CooMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowIndices: [0],
          columnIndices: [],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<ArgumentError>();
      check(
        () => CooMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowIndices: [2],
          columnIndices: [0],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<RangeError>();
      check(
        () => CooMatrix<double>(
          rowCount: 2,
          columnCount: 2,
          rowIndices: [0],
          columnIndices: [-1],
          values: [1.0],
          type: DataType.float64,
        ),
      ).throws<RangeError>();
    });
  });

  group('CooMatrix algebra', () {
    final a = CooMatrix<double>.fromEntries(2, 3, [
      (0, 0, 1.0),
      (0, 2, 2.0),
      (1, 1, 3.0),
    ]);

    final b = CooMatrix<double>.fromEntries(2, 3, [
      (0, 0, 10.0),
      (1, 1, -3.0),
      (1, 2, 5.0),
    ]);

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
      final badDim = CooMatrix<double>.fromEntries(3, 2, []);
      check(() => a + badDim).throws<ArgumentError>();
      check(() => a - badDim).throws<ArgumentError>();
    });

    test('equality and hashCode', () {
      final a2 = CooMatrix<double>.fromEntries(2, 3, [
        (0, 2, 2.0),
        (1, 1, 3.0),
        (0, 0, 1.0),
      ]);
      check(a == a2).isTrue;
      check(a.hashCode).equals(a2.hashCode);
      check(a == b).isFalse;
    });

    test('string conversion', () {
      check(a.toString()).contains('CooMatrix<double>(2 x 3, nonZeroCount: 3)');
    });

    test('conjugateTranspose, fromEntries validation/inference, and scale(0) non-finite preservation', () {
      check(() => CooMatrix<double>.fromEntries(-1, 2, const []))
          .throws<ArgumentError>();
      check(
        () => CooMatrix<double>.fromEntries(
          2,
          2,
          const [],
        ).applyConjugateTranspose(Vector<double>.fromList([1.0])),
      ).throws<ArgumentError>();

      final mixed = CooMatrix<num>.fromEntries(2, 2, const [
        (0, 0, 1),
        (1, 1, 2.5),
      ]);
      check(mixed.type).equals(DataType.numeric);
      check(mixed.get(1, 1)).equals(2.5);

      final cCoo = CooMatrix<Complex>.fromEntries(2, 2, const [
        (0, 1, Complex(2.0, -3.0)),
      ], type: DataType.complex);
      final adj = cCoo.conjugateTranspose;
      check(adj.get(1, 0)).equals(const Complex(2.0, 3.0));

      final nonFinite = CooMatrix<double>.fromEntries(2, 2, const [
        (0, 0, 5.0),
        (0, 1, double.nan),
        (1, 0, double.infinity),
      ]);
      final zeroScaled = nonFinite.scale(0.0);
      check(zeroScaled.get(0, 0)).equals(0.0);
      check(zeroScaled.get(0, 1).isNaN).isTrue;
      check(zeroScaled.get(1, 0).isNaN).isTrue;
    });

    test('operator * computes sparse product and validates dimensions', () {
      final a = CooMatrix<double>.fromEntries(2, 2, const [
        (0, 0, 2.0),
        (0, 1, 1.0),
        (1, 1, 3.0),
      ]);
      final b = CooMatrix<double>.fromEntries(2, 2, const [
        (0, 0, 4.0),
        (1, 0, -2.0),
        (1, 1, 5.0),
      ]);
      final prod = a * b;
      check(prod).isA<CooMatrix<double>>();
      check(prod.get(0, 0)).equals(6.0);
      check(prod.get(0, 1)).equals(5.0);
      check(prod.get(1, 0)).equals(-6.0);
      check(prod.get(1, 1)).equals(15.0);
      check(() => a * CooMatrix<double>.fromEntries(3, 2, const []))
          .throws<ArgumentError>();
    });
  });
}
