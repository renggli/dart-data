import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/tensor.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('TensorLinearViewExtension', () {
    test('asMatrixView creates a zero-copy Matrix view over rank-2 tensor', () {
      final tensor = Tensor<int>.fromIterable(
        [1, 2, 3, 4, 5, 6],
        shape: [2, 3],
      );
      final matrix = tensor.asMatrixView();

      check(matrix.rowCount).equals(2);
      check(matrix.columnCount).equals(3);
      check(matrix.tensor.sharesMemoryWith(tensor)).isTrue;
      check(matrix.get(1, 2)).equals(6);

      // Bidirectional zero-copy mutation
      matrix.set(0, 1, 99);
      check(tensor.getValue([0, 1])).equals(99);
      tensor.setValue([1, 0], 77);
      check(matrix[1][0]).equals(77);
    });

    test('asMatrixView supports transposed and sliced strided tensors', () {
      final base = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0],
        shape: [3, 3],
      );
      final strided = base.slice([
        const Slice(start: 1, end: 3),
        const Slice(start: 0, end: 3, step: 2),
      ]).transpose(); // shape [2, 2] -> [[4, 7], [6, 9]]

      final matrix = strided.asMatrixView();
      check(matrix.rowCount).equals(2);
      check(matrix.columnCount).equals(2);
      check(matrix.tensor.sharesMemoryWith(base)).isTrue;
      check(matrix[0][0]).equals(4.0);
      check(matrix[0][1]).equals(7.0);
      check(matrix[1][0]).equals(6.0);
      check(matrix[1][1]).equals(9.0);
    });

    test('asVectorView creates a zero-copy Vector view over rank-1 tensor', () {
      final matrixTensor = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
      );
      final diagTensor = matrixTensor.slice([
        Slice.all,
        const Slice(start: 1, end: 2),
      ]).squeeze();
      final vector = diagTensor.asVectorView();

      check(vector.length).equals(2);
      check(vector.tensor.sharesMemoryWith(matrixTensor)).isTrue;
      check(vector[0]).equals(2.0);
      check(vector[1]).equals(4.0);

      vector[0] = 42.0;
      check(matrixTensor.getValue([0, 1])).equals(42.0);
    });

    test('throws ArgumentError when tensor rank does not match', () {
      final scalar = Tensor<double>.filled(1.0, shape: const []);
      final vec = Tensor<double>.ones([3]);
      final mat = Tensor<double>.ones([2, 2]);
      final cube = Tensor<double>.ones([2, 2, 2]);

      check(scalar.asMatrixView).throws<ArgumentError>();
      check(vec.asMatrixView).throws<ArgumentError>();
      check(cube.asMatrixView).throws<ArgumentError>();

      check(scalar.asVectorView).throws<ArgumentError>();
      check(mat.asVectorView).throws<ArgumentError>();
      check(cube.asVectorView).throws<ArgumentError>();
    });
  });

  group('Float64TensorLinearViewExtension', () {
    test(
      'asMatrixView and asVectorView preserve unboxed Float64List identity',
      () {
        final t2 = Float64Tensor.fromIterable(
          [1.0, 2.0, 3.0, 4.0],
          shape: [2, 2],
        );
        final fm = t2.asMatrixView();
        check(fm).isA<Float64Matrix>();
        check(fm.asTypedList).identicalTo(t2.asTypedList);
        check(fm.getUnchecked(1, 0)).equals(3.0);

        fm.setUnchecked(1, 0, 11.0);
        check(t2.get2D(1, 0)).equals(11.0);

        final t1 = Float64Tensor.fromIterable([5.0, 6.0, 7.0]);
        final fv = t1.asVectorView();
        check(fv).isA<Float64Vector>();
        check(fv.asTypedList).identicalTo(t1.asTypedList);
        check(fv[2]).equals(7.0);

        fv[1] = 88.0;
        check(t1.get1D(1)).equals(88.0);
      },
    );

    test('throws ArgumentError on mismatched rank for Float64Tensor views', () {
      final v = Float64Tensor.ones([3]);
      final m = Float64Tensor.ones([2, 2]);

      check(v.asMatrixView).throws<ArgumentError>();
      check(m.asVectorView).throws<ArgumentError>();
    });
  });
}
