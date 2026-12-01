import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('Float32Matrix', () {
    test('constructors and Float32List backing', () {
      final filled = Float32Matrix.filled(2, 3, 1.5);
      check(filled.rowCount).equals(2);
      check(filled.columnCount).equals(3);
      check(filled.type).equals(DataType.float32);
      check(filled.asTypedList).isA<Float32List>();
      check(filled.asTypedList).deepEquals([1.5, 1.5, 1.5, 1.5, 1.5, 1.5]);

      final gen = Float32Matrix.generate(
        2,
        2,
        (r, c) => (r * 2 + c).toDouble(),
      );
      check(gen.asTypedList).deepEquals([0.0, 1.0, 2.0, 3.0]);

      final mRows = Float32Matrix.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ]);
      check(mRows.get(0, 1)).equals(2.0);
      check(mRows.get(1, 0)).equals(3.0);

      final mCols = Float32Matrix.fromColumns([
        [1.0, 3.0],
        [2.0, 4.0],
      ]);
      check(mCols.get(0, 1)).equals(2.0);
      check(mCols.get(1, 0)).equals(3.0);

      final mList = Float32Matrix.fromPackedRows(2, 3, [1, 2, 3, 4, 5, 6]);
      check(mList.get(0, 2)).equals(3.0);

      final mColsPacked = Float32Matrix.fromPackedColumns(2, 3, [
        1,
        4,
        2,
        5,
        3,
        6,
      ]);
      check(mColsPacked.type).equals(DataType.float32);
      check(mColsPacked.asTypedList).isA<Float32List>();
      check(mColsPacked.asTypedList).deepEquals([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);

      final id = Float32Matrix.identity(3);
      check(id.get(0, 0)).equals(1.0);
      check(id.get(0, 1)).equals(0.0);

      final diag = Float32Matrix.diagonal(Float32Vector.fromList([5.0, 10.0]));
      check(diag.get(0, 0)).equals(5.0);
      check(diag.get(1, 1)).equals(10.0);
      check(diag.get(0, 1)).equals(0.0);

      final mStr = Float32Matrix.fromString('1.0 2.5\n3.5 4.0');
      check(mStr.type).equals(DataType.float32);
      check(mStr.asTypedList).isA<Float32List>();
      check(mStr.asTypedList).deepEquals([1.0, 2.5, 3.5, 4.0]);

      final mCustom = Float32Matrix.fromString(
        '2,4;6,8',
        rowSplitter: ';',
        columnSplitter: ',',
        converter: (s) => double.parse(s) + 1.0,
      );
      check(mCustom.asTypedList).deepEquals([3.0, 5.0, 7.0, 9.0]);
      check(Float32Matrix.fromString('').rowCount).equals(0);
    });

    test('element access, slices, and views', () {
      final m = Float32Matrix.filled(2, 2, 0.0);
      m.set(0, 1, 4.5);
      m[1][0] = 8.5;
      m[0][0] = 1.5;
      check(m.asTypedList).deepEquals([1.5, 4.5, 8.5, 0.0]);
      check(m.isWithinBounds(0, 0)).isTrue;
      check(m.isWithinBounds(1, 1)).isTrue;
      check(m.isWithinBounds(-1, 0)).isFalse;
      check(m.isWithinBounds(2, 0)).isFalse;

      final rect = Float32Matrix.fromPackedRows(2, 3, [1, 2, 3, 4, 5, 6]);
      check(rect.row(0).toList()).deepEquals([1.0, 2.0, 3.0]);
      check(rect.column(1).toList()).deepEquals([2.0, 5.0]);
      check(rect.transposed.get(2, 0)).equals(3.0);
      check(rect.conjugateTranspose.get(2, 1)).equals(6.0);
      check(m.diagonal().toList()).deepEquals([1.5, 0.0]);

      final flippedH = rect.flippedHorizontal();
      check(flippedH.get(0, 0)).equals(3.0);
      final flippedV = rect.flippedVertical();
      check(flippedV.get(0, 0)).equals(4.0);
      final rotated = rect.rotated();
      check(rotated.rowCount).equals(3);
      check(rotated.columnCount).equals(2);
    });

    accelerationTest(
      'matrix multiplication (sgemm) and matrix-vector apply (sgemv)',
      () {
        final a = Float32Matrix.fromPackedRows(2, 3, [1, 2, 3, 4, 5, 6]);
        final b = Float32Matrix.fromPackedRows(3, 2, [7, 8, 9, 1, 2, 3]);
        final c = a * b;
        check(c.asTypedList).isA<Float32List>();
        check(c.get(0, 0)).isCloseTo(31.0, 1e-4);
        check(c.get(0, 1)).isCloseTo(19.0, 1e-4);
        check(c.get(1, 0)).isCloseTo(85.0, 1e-4);
        check(c.get(1, 1)).isCloseTo(55.0, 1e-4);

        final x = Float32Vector.fromList([1.0, 2.0, 3.0]);
        final y = a.apply(x);
        check(y.asTypedList).isA<Float32List>();
        check(y[0]).isCloseTo(14.0, 1e-5);
        check(y[1]).isCloseTo(32.0, 1e-5);

        final yt = a.applyTranspose(Float32Vector.fromList([1.0, 2.0]));
        check(yt[0]).isCloseTo(9.0, 1e-5);
        check(yt[1]).isCloseTo(12.0, 1e-5);
        check(yt[2]).isCloseTo(15.0, 1e-5);

        final yct = a.applyConjugateTranspose(
          Float32Vector.fromList([1.0, 2.0]),
        );
        check(yct.toList()).deepEquals(yt.toList());
      },
      isSupported: Blas.isAvailable,
    );

    accelerationTest(
      'symmetricRankKUpdate (ssyrk), solve (sgesv), inverse, and det',
      () {
        final a = Float32Matrix.fromPackedRows(2, 2, [4.0, 1.0, 1.0, 3.0]);
        final bMat = Float32Matrix.fromRows([
          [1.0, 0.0],
          [0.0, 1.0],
        ]);
        final xMat = a.solve(bMat);
        check(xMat.asTypedList).isA<Float32List>();
        check((a * xMat).isClose(bMat, epsilon: 1e-5)).isTrue;

        final xVec = a.solveVector(Float32Vector.fromList([1.0, 2.0]));
        check(xVec.asTypedList).isA<Float32List>();
        check(a.apply(xVec)[0]).isCloseTo(1.0, 1e-5);
        check(a.apply(xVec)[1]).isCloseTo(2.0, 1e-5);

        check(a.determinant).isCloseTo(11.0, 1e-4);
        final inv = a.inverse;
        check(inv.asTypedList).isA<Float32List>();
        check((a * inv).isClose(Float32Matrix.identity(2), epsilon: 1e-5))
            .isTrue;

        final target = Float32Matrix.identity(2);
        final s = Float32Matrix.fromPackedRows(2, 2, [1.0, 2.0, 3.0, 4.0]);
        final out = s.symmetricRankKUpdate(
          alpha: 1.0,
          beta: 2.0,
          target: target,
        );
        check(identical(out, target)).isTrue;
        check(target.get(0, 0)).isCloseTo(7.0, 1e-5);
        check(target.get(0, 1)).isCloseTo(11.0, 1e-5);
        check(target.get(1, 1)).isCloseTo(27.0, 1e-5);
        final outAlloc = s.symmetricRankKUpdate();
        check(outAlloc.asTypedList).isA<Float32List>();
      },
      isSupported: Blas.isAvailable && Lapack.isAvailable,
    );

    test('arithmetic, Hadamard, Kronecker, concat, and pseudoinverse', () {
      final a = Float32Matrix.fromPackedRows(2, 2, [1.0, 2.0, 3.0, 4.0]);
      final b = Float32Matrix.fromPackedRows(2, 2, [10.0, 20.0, 30.0, 40.0]);

      check((a + b).asTypedList).deepEquals([11.0, 22.0, 33.0, 44.0]);
      check((b - a).asTypedList).deepEquals([9.0, 18.0, 27.0, 36.0]);
      check((-a).asTypedList).deepEquals([-1.0, -2.0, -3.0, -4.0]);
      check(a.scale(2.0).asTypedList).deepEquals([2.0, 4.0, 6.0, 8.0]);
      check(a.hadamard(b).asTypedList).deepEquals([10.0, 40.0, 90.0, 160.0]);

      final kron = a.kronecker(b);
      check(kron.asTypedList).isA<Float32List>();
      check(kron.rowCount).equals(4);
      check(kron.columnCount).equals(4);

      final pinv = a.pseudoinverse();
      check(pinv.asTypedList).isA<Float32List>();
      check((a * pinv).isClose(Float32Matrix.identity(2), epsilon: 1e-4))
          .isTrue;

      check(a.concatHorizontal(b).columnCount).equals(4);
      check(a.concatVertical(b).rowCount).equals(4);

      check(() => a + Float32Matrix.filled(2, 3, 1.0)).throws<ArgumentError>();
      check(() => a - Float32Matrix.filled(3, 2, 1.0)).throws<ArgumentError>();
    });

    test('subMatrix views, bounds errors, non-contiguous paths, and type normalization', () {
      final full = Float32Matrix.fromPackedRows(3, 3, [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9,
      ]);
      final sub = full.subMatrix(
        rowStart: 0,
        rowEnd: 2,
        columnStart: 0,
        columnEnd: 2,
      );
      check(() => sub.get(2, 0)).throws<RangeError>();
      check(() => sub.get(0, -1)).throws<RangeError>();
      check(() => sub.set(2, 0, 1.0)).throws<RangeError>();
      check(() => sub[2]).throws<RangeError>();
      check(() => sub[-1] = Float32Vector.filled(2, 0.0)).throws<RangeError>();
      check(() => sub[0] = Float32Vector.filled(3, 0.0))
          .throws<ArgumentError>();
      sub[0] = Float32Vector.fromList([10.0, 20.0]);
      sub[1] = sub[0];
      check(sub[1].toList()).deepEquals([10.0, 20.0]);

      final f64Mat = Matrix<double>.filled(2, 2, 1.0, type: DataType.float64);
      check(() => Float32Matrix(f64Mat)).throws<ArgumentError>();

      final copied = Float32Matrix.fromDoubleMatrix(f64Mat);
      check(copied.asTypedList).isA<Float32List>();
      copied.set(0, 0, 5.0);
      check(f64Mat.get(0, 0)).equals(1.0);
      check(Float32Matrix.fromDoubleMatrix(copied).get(0, 0)).equals(5.0);

      final nonContig = copied.transposed;
      check(nonContig.scale(2.0).get(0, 0)).equals(10.0);
      check((-nonContig).get(0, 0)).equals(-5.0);
      check((nonContig + f64Mat).get(0, 0)).equals(6.0);
      check((nonContig - f64Mat).get(0, 0)).equals(4.0);

      final targetCopy = Float32Matrix.filled(2, 2, 0.0);
      check(identical(copied.copy(target: targetCopy), targetCopy)).isTrue;
      check(targetCopy.get(0, 0)).equals(5.0);
      check(identical(copied.copy(), copied)).isFalse;

      final raw = Matrix<double>(
        Tensor<double>.internal(
          type: const ObjectDataType<double>(),
          layout: Layout(shape: [2, 2]),
          data: Float32List.fromList([1.0, 2.0, 3.0, 4.0]),
        ),
      );
      final f32 = Float32Matrix(raw);
      check(f32.type).equals(DataType.float32);
      check(f32.tensor.type).equals(DataType.float32);
    });
  });
}
