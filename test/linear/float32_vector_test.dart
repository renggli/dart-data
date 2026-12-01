import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('Float32Vector', () {
    test('constructors and Float32List backing', () {
      final filled = Float32Vector.filled(4, 2.5);
      check(filled.length).equals(4);
      check(filled.type).equals(DataType.float32);
      check(filled.asTypedList).isA<Float32List>();
      check(filled.asTypedList).deepEquals([2.5, 2.5, 2.5, 2.5]);

      final gen = Float32Vector.generate(4, (i) => i * 1.5);
      check(gen.asTypedList).deepEquals([0.0, 1.5, 3.0, 4.5]);
      check(gen[2]).equals(3.0);

      final v1 = Float32Vector.fromList([1.0, 2.0, 3.0]);
      check(v1.length).equals(3);
      check(v1[1]).equals(2.0);

      final v2 = Float32Vector.fromIterable([4.0, 5.0, 6.0]);
      check(v2.length).equals(3);
      check(v2[0]).equals(4.0);

      final vStr = Float32Vector.fromString('1.5 2.5 -3.0');
      check(vStr.type).equals(DataType.float32);
      check(vStr.asTypedList).isA<Float32List>();
      check(vStr.asTypedList).deepEquals([1.5, 2.5, -3.0]);

      final vCustom = Float32Vector.fromString(
        '10,20',
        splitter: ',',
        converter: (s) => double.parse(s) + 1.0,
      );
      check(vCustom.asTypedList).deepEquals([11.0, 21.0]);
      check(Float32Vector.fromString('').length).equals(0);
    });

    test('indexing and mutation', () {
      final v = Float32Vector.filled(3, 0.0);
      v[0] = 10.0;
      v[1] = 20.0;
      v[2] = 30.0;
      check(v[0]).equals(10.0);
      check(v[1]).equals(20.0);
      check(v[2]).equals(30.0);
      check(v.isWithinBounds(0)).isTrue;
      check(v.isWithinBounds(2)).isTrue;
      check(v.isWithinBounds(-1)).isFalse;
      check(v.isWithinBounds(3)).isFalse;
      check(v.asTypedList).deepEquals([10.0, 20.0, 30.0]);
    });

    accelerationTest('dot product (sdot) and norm2 (snrm2)', () {
      final a = Float32Vector.fromList([1.0, 2.0, 3.0]);
      final b = Float32Vector.fromList([4.0, -5.0, 6.0]);
      check(a.dot(b)).isCloseTo(12.0, 1e-5);

      final v = Float32Vector.fromList([3.0, 4.0]);
      check(v.norm()).isCloseTo(5.0, 1e-5);

      final largeVec = Float32Vector.fromIterable([1e18, 1e18]);
      final flipped = Float32Vector(Vector<double>(largeVec.tensor.flip()));
      check(flipped.norm(pNorm: 2)).isCloseTo(math.sqrt(2) * 1e18, 1e12);
      check(Float32Vector.fromIterable([]).norm(pNorm: 2)).equals(0.0);
      check(v.norm(pNorm: 1)).isCloseTo(7.0, 1e-5);
    }, isSupported: Blas.isAvailable);

    test('inlined arithmetic operations', () {
      final a = Float32Vector.fromList([1.0, 2.0, 3.0]);
      final b = Float32Vector.fromList([10.0, 20.0, 30.0]);

      check((a + b).asTypedList).deepEquals([11.0, 22.0, 33.0]);
      check((b - a).asTypedList).deepEquals([9.0, 18.0, 27.0]);
      check((a * b).asTypedList).deepEquals([10.0, 40.0, 90.0]);
      check((b / a).asTypedList).deepEquals([10.0, 10.0, 10.0]);
      check((-a).asTypedList).deepEquals([-1.0, -2.0, -3.0]);
      check(a.scale(3.0).asTypedList).deepEquals([3.0, 6.0, 9.0]);
    });

    accelerationTest('non-contiguous strided dot product', () {
      final m1 = Float32Matrix.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ]);
      final m2 = Float32Matrix.fromRows([
        [5.0, 6.0],
        [7.0, 8.0],
      ]);
      final c1 = m1.column(0);
      final c2 = m2.column(0);
      check(c1.dot(c2)).isCloseTo(26.0, 1e-5);
    }, isSupported: Blas.isAvailable);

    test('dimension mismatch error handling', () {
      final a = Float32Vector.filled(3, 1.0);
      final b = Float32Vector.filled(4, 2.0);

      check(() => a + b).throws<ArgumentError>();
      check(() => a - b).throws<ArgumentError>();
      check(() => a * b).throws<ArgumentError>();
      check(() => a / b).throws<ArgumentError>();
      check(() => a.dot(b)).throws<ArgumentError>();
    });

    test('operations with Float64 Vector and non-contiguous views', () {
      final a = Float32Vector.fromList([1.0, 2.0, 3.0]);
      final f64Vec = Vector<double>.generate(3, (i) => (i + 1) * 10.0);

      check(a.dot(f64Vec)).isCloseTo(140.0, 1e-5);
      check((a + f64Vec).asTypedList).deepEquals([11.0, 22.0, 33.0]);
      check((a - f64Vec).asTypedList).deepEquals([-9.0, -18.0, -27.0]);
      check((a * f64Vec).asTypedList).deepEquals([10.0, 40.0, 90.0]);
      check((a / f64Vec)[0]).isCloseTo(0.1, 1e-6);

      final full = Float32Vector.fromList([0.0, 10.0, 20.0, 30.0, 0.0]);
      final offsetVec = full.subVector(1, 4);
      check((a + offsetVec).asTypedList).deepEquals([11.0, 22.0, 33.0]);
      check((a - offsetVec).asTypedList).deepEquals([-9.0, -18.0, -27.0]);
      check((a * offsetVec).asTypedList).deepEquals([10.0, 40.0, 90.0]);
      check((a / offsetVec)[0]).isCloseTo(0.1, 1e-6);
      check((-offsetVec).asTypedList).deepEquals([-10.0, -20.0, -30.0]);
      check(offsetVec.scale(2.0).asTypedList).deepEquals([20.0, 40.0, 60.0]);
    });

    test('subVector bounds checks and unchecked access', () {
      final v = Float32Vector.fromList([10.0, 20.0, 30.0, 40.0]);
      final sub = v.subVector(0, 2);
      check(sub.length).equals(2);
      check(sub[0]).equals(10.0);
      check(sub[1]).equals(20.0);

      check(() => sub[2]).throws<RangeError>();
      check(() => sub[-1]).throws<RangeError>();
      check(() => sub[2] = 99.0).throws<RangeError>();
      check(() => sub[-1] = 99.0).throws<RangeError>();

      check(sub.getUnchecked(2)).equals(30.0);
      sub.setUnchecked(2, 35.0);
      check(v[2]).equals(35.0);
      v[2] = 30.0;
    });

    test('constructor validation, fromDoubleVector copy, and copy/cumulativeSum/cumulativeProduct targets', () {
      final f64Vec = Vector<double>.filled(3, 1.0, type: DataType.float64);
      check(() => Float32Vector(f64Vec)).throws<ArgumentError>();

      final copied = Float32Vector.fromDoubleVector(f64Vec);
      check(copied.length).equals(3);
      check(copied.asTypedList).isA<Float32List>();
      check(copied.asTypedList).deepEquals([1.0, 1.0, 1.0]);
      copied[0] = 42.0;
      check(copied[0]).equals(42.0);
      check(f64Vec[0]).equals(1.0);
      check(Float32Vector.fromDoubleVector(copied)[0]).equals(42.0);

      final flipped = Float32Vector(Vector<double>(copied.tensor.flip()));
      check(flipped.dot(copied)).isFinite;
      check(flipped.norm(pNorm: 2)).isFinite;
      check((flipped + copied).length).equals(3);
      check((flipped - copied).length).equals(3);
      check((flipped * copied).length).equals(3);
      check((flipped / copied).length).equals(3);
      check((-flipped).length).equals(3);
      check(flipped.scale(2.0).length).equals(3);

      final targetCopy = Float32Vector.fromIterable([0.0, 0.0, 0.0]);
      final targetCumsum = Float32Vector.fromIterable([0.0, 0.0, 0.0]);
      final targetCumprod = Float32Vector.fromIterable([0.0, 0.0, 0.0]);

      check(identical(copied.copy(target: targetCopy), targetCopy)).isTrue;
      check(targetCopy.toList()).deepEquals([42.0, 1.0, 1.0]);
      check(identical(copied.copy(), copied)).isFalse;

      check(identical(copied.cumulativeSum(target: targetCumsum), targetCumsum))
          .isTrue;
      check(targetCumsum.toList()).deepEquals([42.0, 43.0, 44.0]);
      check(copied.cumulativeSum().toList()).deepEquals([42.0, 43.0, 44.0]);

      check(
        identical(
          copied.cumulativeProduct(target: targetCumprod),
          targetCumprod,
        ),
      ).isTrue;
      check(targetCumprod.toList()).deepEquals([42.0, 42.0, 42.0]);
      check(copied.cumulativeProduct().toList()).deepEquals([42.0, 42.0, 42.0]);
    });

    test('normalized, cross product, and type normalization', () {
      final v = Float32Vector.fromList([3.0, 4.0, 0.0]);
      final normV = v.normalized();
      check(normV.asTypedList).isA<Float32List>();
      check(normV.norm()).isCloseTo(1.0, 1e-5);
      check(normV[0]).isCloseTo(0.6, 1e-5);
      check(normV[1]).isCloseTo(0.8, 1e-5);

      final u = Float32Vector.fromList([1.0, 0.0, 0.0]);
      final w = Float32Vector.fromList([0.0, 1.0, 0.0]);
      final crossProd = u.cross(w);
      check(crossProd.asTypedList).deepEquals([0.0, 0.0, 1.0]);

      final raw = Vector<double>(
        Tensor<double>.internal(
          type: const ObjectDataType<double>(),
          layout: Layout(shape: [3]),
          data: Float32List.fromList([1.0, 2.0, 3.0]),
        ),
      );
      final f32 = Float32Vector(raw);
      check(f32.type).equals(DataType.float32);
      check(f32.tensor.type).equals(DataType.float32);
    });

    test('distanceTo metrics', () {
      final a = Float32Vector.fromList([1.0, 2.0, -3.0]);
      final b = Float32Vector.fromList([4.0, -2.0, 9.0]);
      check(a.distanceTo(b)).isCloseTo(13.0, 1e-5);
      check(a.distanceTo(b, pNorm: 1)).isCloseTo(19.0, 1e-5);
      check(a.distanceTo(b, pNorm: double.infinity)).isCloseTo(12.0, 1e-5);
      check(a.distanceTo(b, pNorm: 3)).isCloseTo((a - b).norm(pNorm: 3), 1e-5);
    });
  });
}
