import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/src/acceleration/blas/blas_validation.dart';
import 'package:data/src/acceleration/blas/cblas_constants.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('BLAS Validation', () {
    test('checkBlasInc validates non-zero stride', () {
      checkBlasInc(1, 'incX');
      checkBlasInc(-2, 'incY');
      check(() => checkBlasInc(0, 'incX')).throws<ArgumentError>();
    });

    test('checkBlasOffset validates range', () {
      checkBlasOffset(0, 10, 'offset');
      checkBlasOffset(5, 10, 'offset');
      checkBlasOffset(10, 10, 'offset');
      check(() => checkBlasOffset(-1, 10, 'offset')).throws<RangeError>();
      check(() => checkBlasOffset(11, 10, 'offset')).throws<RangeError>();
    });

    test('checkBlasVectorBounds validates vector buffer capacity', () {
      checkBlasVectorBounds(10, 5, 0, 2, 'x');
      checkBlasVectorBounds(10, 5, 5, 1, 'x');
      check(() => checkBlasVectorBounds(10, 6, 0, 2, 'x')).throws<RangeError>();
      check(() => checkBlasVectorBounds(10, 5, -1, 1, 'x'))
          .throws<RangeError>();
      check(() => checkBlasVectorBounds(10, -1, 0, 1, 'x'))
          .throws<ArgumentError>();
    });

    test('checkBlasMatrixLeadingDim validates ld', () {
      checkBlasMatrixLeadingDim(5, 'A', 3);
      checkBlasMatrixLeadingDim(3, 'A', 3);
      check(() => checkBlasMatrixLeadingDim(2, 'A', 3)).throws<ArgumentError>();
      check(() => checkBlasMatrixLeadingDim(5, 'A', -1))
          .throws<ArgumentError>();
    });

    test('checkBlasMatrixBounds validates 2D buffer capacity', () {
      checkBlasMatrixBounds(12, 3, 4, 0, 4, 'A');
      check(() => checkBlasMatrixBounds(10, 3, 4, 0, 4, 'A'))
          .throws<RangeError>();
      check(() => checkBlasMatrixBounds(12, -1, 4, 0, 4, 'A'))
          .throws<ArgumentError>();
      check(() => checkBlasMatrixBounds(12, 3, -1, 0, 4, 'A'))
          .throws<ArgumentError>();
    });

    test('mirrorSymmetricDouble mirrors upper and lower triangles', () {
      final cUpper = Float64List.fromList([1.0, 2.0, 0.0, 3.0]);
      mirrorSymmetricDouble(cUpper, 0, 2, 2, cblasUpper);
      check(cUpper[2]).equals(2.0);

      final cLower = Float64List.fromList([1.0, 0.0, 4.0, 3.0]);
      mirrorSymmetricDouble(cLower, 0, 2, 2, cblasLower);
      check(cLower[1]).equals(4.0);
    });

    test('mirrorSymmetricFloat mirrors upper and lower triangles', () {
      final cUpper = Float32List.fromList([1.0, 2.0, 0.0, 3.0]);
      mirrorSymmetricFloat(cUpper, 0, 2, 2, cblasUpper);
      check(cUpper[2]).equals(2.0);

      final cLower = Float32List.fromList([1.0, 0.0, 4.0, 3.0]);
      mirrorSymmetricFloat(cLower, 0, 2, 2, cblasLower);
      check(cLower[1]).equals(4.0);
    });

    test('zeroMatrix64 and scaleMatrix64 respect offsets and leading dims', () {
      final buf = Float64List.fromList([9, 1, 2, 9, 3, 4, 9]);
      scaleMatrix64(buf, 1, 2, 2, 3, 1.0);
      check(buf).deepEquals([9.0, 1.0, 2.0, 9.0, 3.0, 4.0, 9.0]);
      scaleMatrix64(buf, 1, 2, 2, 3, 2.0);
      check(buf).deepEquals([9.0, 2.0, 4.0, 9.0, 6.0, 8.0, 9.0]);
      scaleMatrix64(buf, 1, 2, 2, 3, 0.0);
      check(buf).deepEquals([9.0, 0.0, 0.0, 9.0, 0.0, 0.0, 9.0]);
    });

    test('zeroMatrix32 and scaleMatrix32 respect offsets and leading dims', () {
      final buf = Float32List.fromList([9, 1, 2, 9, 3, 4, 9]);
      scaleMatrix32(buf, 1, 2, 2, 3, 1.0);
      check(buf).deepEquals([9.0, 1.0, 2.0, 9.0, 3.0, 4.0, 9.0]);
      scaleMatrix32(buf, 1, 2, 2, 3, 3.0);
      check(buf).deepEquals([9.0, 3.0, 6.0, 9.0, 9.0, 12.0, 9.0]);
      zeroMatrix32(buf, 1, 2, 2, 3);
      check(buf).deepEquals([9.0, 0.0, 0.0, 9.0, 0.0, 0.0, 9.0]);
    });

    test('scaleSymmetricTriangle64 and 32 scale and mirror', () {
      final c64 = Float64List.fromList([1, 2, 99, 4]);
      scaleSymmetricTriangle64(c64, 0, 2, 2, cblasUpper, 2.0);
      check(c64).deepEquals([2.0, 4.0, 4.0, 8.0]);
      scaleSymmetricTriangle64(c64, 0, 2, 2, cblasUpper, 0.0);
      check(c64).deepEquals([0.0, 0.0, 0.0, 0.0]);

      final c32 = Float32List.fromList([1, 99, 3, 4]);
      scaleSymmetricTriangle32(c32, 0, 2, 2, cblasLower, 2.0);
      check(c32).deepEquals([2.0, 6.0, 6.0, 8.0]);
    });

    test(
      'scaleComplexVector64 and scaleComplexMatrix64 handle 0, 1, and z',
      () {
        final vec = Float64List.fromList([1, 2, 3, 4]);
        scaleComplexVector64(vec, 0, 2, 1, 1.0, 0.0);
        check(vec).deepEquals([1.0, 2.0, 3.0, 4.0]);
        scaleComplexVector64(vec, 0, 2, 1, 0.0, 1.0);
        check(vec).deepEquals([-2.0, 1.0, -4.0, 3.0]);
        scaleComplexVector64(vec, 0, 2, 1, 0.0, 0.0);
        check(vec).deepEquals([0.0, 0.0, 0.0, 0.0]);

        final mat = Float64List.fromList([1, 1, 2, 0, 0, 3, 1, -1]);
        scaleComplexMatrix64(mat, 0, 2, 2, 2, 2.0, 0.0);
        check(mat).deepEquals([2.0, 2.0, 4.0, 0.0, 0.0, 6.0, 2.0, -2.0]);
        scaleComplexMatrix64(mat, 0, 2, 2, 2, 0.0, 0.0);
        check(mat).deepEquals([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
      },
    );
  });
}
