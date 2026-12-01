import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Vector element access', () {
    test('operator [], operator []=, getUnchecked, setUnchecked', () {
      final vector = Vector<double>.fromList([
        10.0,
        20.0,
        30.0,
        40.0,
      ], type: DataType.float64);

      check(vector.length).equals(4);
      for (var i = 0; i < vector.length; i++) {
        check(vector[i]).equals((i + 1) * 10.0);
        check(vector.getUnchecked(i)).equals((i + 1) * 10.0);
      }

      vector[1] = 99.0;
      check(vector[1]).equals(99.0);
      check(vector.getUnchecked(1)).equals(99.0);

      vector.setUnchecked(2, 77.0);
      check(vector[2]).equals(77.0);
      check(vector.getUnchecked(2)).equals(77.0);
    });

    test('bounds validation throws RangeError', () {
      final vector = Vector<int>.fromList([1, 2, 3], type: DataType.int32);

      check(() => vector[-1]).throws<RangeError>();
      check(() => vector[3]).throws<RangeError>();
      check(() => vector[100]).throws<RangeError>();

      check(() => vector[-1] = 0).throws<RangeError>();
      check(() => vector[3] = 0).throws<RangeError>();
      check(() => vector[100] = 0).throws<RangeError>();
    });

    test(
      'isWithinBounds validates vector indices across views and empty vectors',
      () {
        final vector = Vector<int>.fromList([10, 20, 30], type: DataType.int32);
        check(vector.isWithinBounds(0)).isTrue;
        check(vector.isWithinBounds(1)).isTrue;
        check(vector.isWithinBounds(2)).isTrue;
        check(vector.isWithinBounds(-1)).isFalse;
        check(vector.isWithinBounds(3)).isFalse;
        check(vector.isWithinBounds(100)).isFalse;

        final sub = vector.subVector(1, 3);
        check(sub.isWithinBounds(0)).isTrue;
        check(sub.isWithinBounds(1)).isTrue;
        check(sub.isWithinBounds(2)).isFalse;
        check(sub.isWithinBounds(-1)).isFalse;

        final empty = Vector<int>.filled(0, 0);
        check(empty.isWithinBounds(0)).isFalse;
        check(empty.isWithinBounds(-1)).isFalse;
      },
    );

    test('subVector indexing and updates', () {
      final vector = Vector<int>.fromList([
        0,
        10,
        20,
        30,
        40,
      ], type: DataType.int32);
      final sub = vector.subVector(1, 4);

      check(sub.length).equals(3);
      check(sub[0]).equals(10);
      check(sub.getUnchecked(0)).equals(10);
      check(sub[1]).equals(20);
      check(sub.getUnchecked(1)).equals(20);
      check(sub[2]).equals(30);
      check(sub.getUnchecked(2)).equals(30);

      check(() => sub[-1]).throws<RangeError>();
      check(() => sub[3]).throws<RangeError>();

      sub[0] = 999;
      check(vector[1]).equals(999);
      check(sub.getUnchecked(0)).equals(999);
    });

    test('0-sized vectors and bounds checking', () {
      final v0 = Vector<double>.filled(0, 0.0);
      check(v0.length).equals(0);
      check(() => v0[0]).throws<RangeError>();
      check(() => v0[-1]).throws<RangeError>();
      check(() => v0.setUnchecked(0, 1.0)).throws<RangeError>();

      final vGen0 = Vector<int>.generate(0, (i) => i);
      check(vGen0.length).equals(0);
      check(() => vGen0[0]).throws<RangeError>();
    });

    test('Vector.generate direct buffer initialization', () {
      final v = Vector<int>.generate(5, (i) => i * 3);
      check(v.length).equals(5);
      for (var i = 0; i < 5; i++) {
        check(v[i]).equals(i * 3);
        check(v.getUnchecked(i)).equals(i * 3);
      }
    });
  });

  group('Vector cumulativeSum and cumulativeProduct', () {
    test('cumulativeSum with integer vectors', () {
      final v = Vector<int>.fromList([1, 2, 3, 4, 5], type: DataType.int32);
      final cs = v.cumulativeSum();

      check(cs.length).equals(5);
      check(cs.toList()).deepEquals([1, 3, 6, 10, 15]);
      // Verify original vector is unchanged
      check(v.toList()).deepEquals([1, 2, 3, 4, 5]);
    });

    test('cumulativeSum with float vectors', () {
      final v = Vector<double>.fromList([
        0.5,
        1.5,
        2.0,
      ], type: DataType.float64);
      final cs = v.cumulativeSum();

      check(cs.length).equals(3);
      check(cs[0]).isCloseTo(0.5, 1e-10);
      check(cs[1]).isCloseTo(2.0, 1e-10);
      check(cs[2]).isCloseTo(4.0, 1e-10);
    });

    test('cumulativeSum in-place when target is this', () {
      final v = Vector<int>.fromList([2, 4, 6, 8], type: DataType.int32);
      final ret = v.cumulativeSum(target: v);

      check(identical(ret, v)).isTrue;
      check(v.toList()).deepEquals([2, 6, 12, 20]);
    });

    test('cumulativeSum with explicit target vector', () {
      final v = Vector<int>.fromList([10, 20, 30], type: DataType.int32);
      final target = Vector<int>.filled(3, 0, type: DataType.int32);
      final ret = v.cumulativeSum(target: target);

      check(identical(ret, target)).isTrue;
      check(target.toList()).deepEquals([10, 30, 60]);
      check(v.toList()).deepEquals([10, 20, 30]);
    });

    test('cumulativeSum with overlapping subVector target alias', () {
      final v = Vector<int>.fromList([1, 2, 3, 4, 5], type: DataType.int32);
      final src = v.subVector(0, 3); // [1, 2, 3]
      final dst = v.subVector(1, 4); // target range [2, 3, 4]
      src.cumulativeSum(target: dst);

      check(dst.toList()).deepEquals([1, 3, 6]);
      check(v.toList()).deepEquals([1, 1, 3, 6, 5]);
    });

    test('cumulativeSum on non-contiguous strided vector', () {
      final v = Vector<int>.fromList([
        10,
        20,
        30,
        40,
        50,
      ], type: DataType.int32);
      final sub = v.subVector(1, 4); // [20, 30, 40]
      final cs = sub.cumulativeSum();

      check(cs.toList()).deepEquals([20, 50, 90]);
    });

    test('cumulativeSum on empty vector', () {
      final v = Vector<int>.filled(0, 0, type: DataType.int32);
      final cs = v.cumulativeSum();

      check(cs.length).equals(0);
    });

    test('cumulativeSum throws on mismatched target length', () {
      final v = Vector<int>.fromList([1, 2, 3], type: DataType.int32);
      final badTarget = Vector<int>.filled(2, 0, type: DataType.int32);

      check(() => v.cumulativeSum(target: badTarget)).throws<ArgumentError>();
    });

    test('cumulativeProduct with integer vectors', () {
      final v = Vector<int>.fromList([1, 2, 3, 4], type: DataType.int32);
      final cp = v.cumulativeProduct();

      check(cp.length).equals(4);
      check(cp.toList()).deepEquals([1, 2, 6, 24]);
      check(v.toList()).deepEquals([1, 2, 3, 4]);
    });

    test('cumulativeProduct with zeroes and negative values', () {
      final v = Vector<int>.fromList([2, -3, 0, 5], type: DataType.int32);
      final cp = v.cumulativeProduct();

      check(cp.toList()).deepEquals([2, -6, 0, 0]);
    });

    test('cumulativeProduct with float vectors', () {
      final v = Vector<double>.fromList([
        2.0,
        0.5,
        4.0,
      ], type: DataType.float64);
      final cp = v.cumulativeProduct();

      check(cp.length).equals(3);
      check(cp[0]).isCloseTo(2.0, 1e-10);
      check(cp[1]).isCloseTo(1.0, 1e-10);
      check(cp[2]).isCloseTo(4.0, 1e-10);
    });

    test('cumulativeProduct in-place when target is this', () {
      final v = Vector<int>.fromList([3, 2, 4], type: DataType.int32);
      final ret = v.cumulativeProduct(target: v);

      check(identical(ret, v)).isTrue;
      check(v.toList()).deepEquals([3, 6, 24]);
    });

    test('cumulativeProduct with explicit target vector', () {
      final v = Vector<int>.fromList([2, 3, 4], type: DataType.int32);
      final target = Vector<int>.filled(3, 0, type: DataType.int32);
      final ret = v.cumulativeProduct(target: target);

      check(identical(ret, target)).isTrue;
      check(target.toList()).deepEquals([2, 6, 24]);
      check(v.toList()).deepEquals([2, 3, 4]);
    });

    test('cumulativeProduct with overlapping subVector target alias', () {
      final v = Vector<int>.fromList([2, 3, 4, 5, 6], type: DataType.int32);
      final src = v.subVector(0, 3); // [2, 3, 4]
      final dst = v.subVector(1, 4); // target range [3, 4, 5]
      src.cumulativeProduct(target: dst);

      check(dst.toList()).deepEquals([2, 6, 24]);
      check(v.toList()).deepEquals([2, 2, 6, 24, 6]);
    });

    test('cumulativeProduct on non-contiguous strided vector', () {
      final v = Vector<int>.fromList([1, 2, 3, 4, 5], type: DataType.int32);
      final sub = v.subVector(1, 4); // [2, 3, 4]
      final cp = sub.cumulativeProduct();

      check(cp.toList()).deepEquals([2, 6, 24]);
    });

    test('cumulativeProduct on empty vector', () {
      final v = Vector<int>.filled(0, 0, type: DataType.int32);
      final cp = v.cumulativeProduct();

      check(cp.length).equals(0);
    });

    test('cumulativeProduct throws on mismatched target length', () {
      final v = Vector<int>.fromList([1, 2, 3], type: DataType.int32);
      final badTarget = Vector<int>.filled(4, 0, type: DataType.int32);

      check(() => v.cumulativeProduct(target: badTarget))
          .throws<ArgumentError>();
    });
  });

  group('Vector operations and arithmetic', () {
    test('creation and element access', () {
      final vector = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(vector.length).equals(3);
      check(vector[0]).equals(1.0);
      check(vector[2]).equals(3.0);
      vector[1] = 5.0;
      check(vector[1]).equals(5.0);
      check(vector.toList()).deepEquals([1.0, 5.0, 3.0]);
    });

    test('arithmetic operations', () {
      final a = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final b = Vector<double>.fromList([4.0, 5.0, 6.0]);

      check((a + b).toList()).deepEquals([5.0, 7.0, 9.0]);
      check((b - a).toList()).deepEquals([3.0, 3.0, 3.0]);
      check((a * b).toList()).deepEquals([4.0, 10.0, 18.0]);
      check((b / a).toList()).deepEquals([4.0, 2.5, 2.0]);
      check((-a).toList()).deepEquals([-1.0, -2.0, -3.0]);
      check(a.scale(2.0).toList()).deepEquals([2.0, 4.0, 6.0]);
    });

    test('dot product and outer product', () {
      final a = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final b = Vector<double>.fromList([4.0, 5.0, 6.0]);
      check(a.dot(b)).equals(32.0);

      final outer = a.outer(b);
      check(outer.rowCount).equals(3);
      check(outer.columnCount).equals(3);
      check(outer.get(0, 0)).equals(4.0);
      check(outer.get(0, 1)).equals(5.0);
      check(outer.get(1, 0)).equals(8.0);
      check(outer.get(2, 2)).equals(18.0);
    });

    test('norm and normalized', () {
      final vector = Vector<double>.fromList([3.0, 4.0]);
      check(vector.norm(pNorm: 2)).equals(5.0);
      check(vector.norm(pNorm: 1)).equals(7.0);
      check(vector.norm(pNorm: double.infinity)).equals(4.0);

      final normalized = vector.normalized();
      check(normalized[0]).isCloseTo(0.6, 1e-10);
      check(normalized[1]).isCloseTo(0.8, 1e-10);
      check(normalized.norm(pNorm: 2)).isCloseTo(1.0, 1e-10);
    });

    test('matrix conversion and subVector', () {
      final vector = Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]);
      final colMat = vector.toMatrix(asColumn: true);
      check(colMat.rowCount).equals(4);
      check(colMat.columnCount).equals(1);
      check(colMat.get(2, 0)).equals(3.0);

      final sub = vector.subVector(1, 3);
      check(sub.length).equals(2);
      check(sub.toList()).deepEquals([2.0, 3.0]);
    });

    test('constructors, isEmpty/isNotEmpty, sum, and hashCode', () {
      final filledVec = Vector<double>.filled(3, 7.0);
      check(filledVec.toList()).deepEquals([7.0, 7.0, 7.0]);
      check(filledVec.isEmpty).isFalse;
      check(filledVec.isNotEmpty).isTrue;

      final emptyVec = Vector<double>.fromList([]);
      check(emptyVec.isEmpty).isTrue;
      check(emptyVec.isNotEmpty).isFalse;
      check(emptyVec.norm(pNorm: 2)).equals(0.0);

      final genVec = Vector<int>.generate(4, (i) => i * 3);
      check(genVec.toList()).deepEquals([0, 3, 6, 9]);

      final fromIter = Vector<int>.fromIterable([10, 20, 30]);
      check(fromIter.toList()).deepEquals([10, 20, 30]);
      check(fromIter.values).deepEquals([10, 20, 30]);

      final copyVec = fromIter.copy();
      check(copyVec).equals(fromIter);
      check(copyVec.hashCode).equals(fromIter.hashCode);
      check(copyVec.sum).equals(60);
      check(copyVec.toString()).equals('Vector([10, 20, 30])');
      check(fromIter.subVector(1).toList()).deepEquals([20, 30]);
    });

    test('norms, scaling stability, and normalization edge cases', () {
      final vector = Vector<double>.fromList([1.0, 2.0, 2.0]);
      check(vector.norm(pNorm: 3)).isCloseTo(2.57128159, 1e-5);

      check(() => vector.norm(pNorm: 0)).throws<ArgumentError>();
      check(() => vector.norm(pNorm: -1)).throws<ArgumentError>();
      check(() => vector.norm(pNorm: double.nan)).throws<ArgumentError>();

      final hugeP = Vector<double>.fromList([1e200, 1e200]);
      check(hugeP.norm(pNorm: 3))
          .isCloseTo(math.pow(2.0, 1.0 / 3.0) * 1e200, 1e188);

      final subP = Vector<double>.fromList([1e-200, 1e-200]);
      check(subP.norm(pNorm: 3))
          .isCloseTo(math.pow(2.0, 1.0 / 3.0) * 1e-200, 1e-210);

      final nanP = Vector<double>.fromList([1.0, double.nan]);
      check(nanP.norm(pNorm: 3).isNaN).isTrue;
      final infP = Vector<double>.fromList([1.0, double.infinity]);
      check(infP.norm(pNorm: 3)).equals(double.infinity);

      final largeNumVec = Vector<num>.fromList([
        3e160,
        4e160,
      ], type: DataType.numeric);
      check(largeNumVec.norm(pNorm: 2)).isCloseTo(5e160, 1e148);

      final largeFlippedF64 = Vector<double>(
        Vector<double>.fromList([1e200, 1e200]).tensor.flip(),
      );
      check(largeFlippedF64.norm(pNorm: 2))
          .isCloseTo(math.sqrt(2) * 1e200, 1e190);

      final flippedF32 = Vector<double>(
        Vector<double>.fromList([
          3.0,
          4.0,
        ], type: DataType.float32).tensor.flip(),
      );
      check(flippedF32.norm(pNorm: 2)).isCloseTo(5.0, 1e-5);

      final zeroVec = Vector<double>.fromList([0.0, 0.0]);
      check(zeroVec.normalized).throws<StateError>();

      // Subnormal normalization without reciprocal overflow
      final subnormal = Vector<double>.fromList([1e-310, 1e-310]);
      final subNorm = subnormal.normalized();
      check(subNorm[0]).isCloseTo(math.sqrt(0.5), 1e-10);
      check(subNorm[1]).isCloseTo(math.sqrt(0.5), 1e-10);

      // Huge finite normalization where L2 norm overflows to infinity
      final huge = Vector<double>.fromList([1e308, 1e308, 1e308, 1e308]);
      final hugeNorm = huge.normalized();
      check(hugeNorm[0]).isCloseTo(0.5, 1e-10);
      check(hugeNorm[3]).isCloseTo(0.5, 1e-10);

      final infVec = Vector<double>.fromList([double.infinity, 1.0])
          .normalized();
      check(infVec[0].isNaN).isTrue;
      check(infVec[1]).equals(0.0);
    });

    test('in-place addScaled, scaleInPlace, and float32 fast paths', () {
      final v3 = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final v2 = Vector<double>.fromList([1.0, 2.0]);
      check(() => v3.dot(v2)).throws<ArgumentError>();
      check(() => v3.addScaled(v2, 2.0)).throws<ArgumentError>();

      final vInt1 = Vector<int>.fromList([1, 2, 3]);
      final vInt2 = Vector<int>.fromList([10, 20, 30]);
      check(vInt1.dot(vInt2)).equals(140);
      vInt1.addScaled(vInt2, 2);
      check(vInt1.toList()).deepEquals([21, 42, 63]);

      vInt1.scaleInPlace(2);
      check(vInt1.toList()).deepEquals([42, 84, 126]);

      final f32_1 = Vector<double>.fromList([
        1.0,
        2.0,
        3.0,
      ], type: DataType.float32);
      final f32_2 = Vector<double>.fromList([
        4.0,
        5.0,
        6.0,
      ], type: DataType.float32);
      check(f32_1.dot(f32_2)).equals(32.0);
      check(f32_1.norm(pNorm: 2)).isCloseTo(3.741657, 1e-4);

      f32_1.addScaled(f32_2, 2.0);
      check(f32_1.toList()[0]).isCloseTo(9.0, 1e-4);

      f32_1.scaleInPlace(0.5);
      check(f32_1.toList()[0]).isCloseTo(4.5, 1e-4);
    });

    test('non-contiguous dot and aliased cumulativeSum target views', () {
      final mat = Matrix<int>.fromRows([
        [1, 2],
        [3, 4],
        [5, 6],
      ]);
      final col0 = mat.column(0);
      final col1 = mat.column(1);
      check(col0.dot(col1)).equals(1 * 2 + 3 * 4 + 5 * 6);
      final targetCol = Matrix<int>.filled(3, 2, 0).column(0);
      col0.cumulativeSum(target: targetCol);
      check(targetCol.toList()).deepEquals([1, 4, 9]);

      final vRev = Vector<int>.fromList([1, 2, 3, 4]);
      final revView = Vector<int>(vRev.tensor.flip());
      revView.cumulativeSum(target: revView);
      check(revView.toList()).deepEquals([4, 7, 9, 10]);

      final bufferData = Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0]);
      final vSrc = Vector<double>(
        Tensor<double>.internal(
          type: DataType.float64,
          layout: Layout(shape: [4], offset: 0),
          data: Float64List.sublistView(bufferData, 0, 4),
        ),
      );
      final vDst = Vector<double>(
        Tensor<double>.internal(
          type: DataType.float64,
          layout: Layout(shape: [4], offset: 0),
          data: Float64List.sublistView(bufferData, 1, 5),
        ),
      );
      vSrc.cumulativeSum(target: vDst);
      check(vDst.toList()).deepEquals([1.0, 3.0, 6.0, 10.0]);
    });

    test('cross product and isClose', () {
      final u = Vector<double>.fromList([1.0, 0.0, 0.0]);
      final v = Vector<double>.fromList([0.0, 1.0, 0.0]);
      final w = u.cross(v);
      check(w.toList()).deepEquals([0.0, 0.0, 1.0]);

      final w2 = v.cross(u);
      check(w2.toList()).deepEquals([0.0, 0.0, -1.0]);

      final v2 = Vector<double>.fromList([1.0, 0.0]);
      check(() => u.cross(v2)).throws<ArgumentError>();
      check(() => v2.cross(u)).throws<ArgumentError>();

      final a = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final b = Vector<double>.fromList([1.0000000001, 1.9999999999, 3.0]);
      final c = Vector<double>.fromList([1.1, 2.0, 3.0]);
      check(a.isClose(b)).isTrue;
      check(a.isClose(c)).isFalse;
      check(a.isClose(c, epsilon: 0.2)).isTrue;
      check(a.isClose(v2)).isFalse;
    });

    test('Vector with nullable type derived from list', () {
      final v = Vector<int?>.fromList([1, null, 2]);
      check(v.type).equals(DataType.integer.nullable);
      check(v[0]).equals(1);
      check(v[1]).isNull;
      check(v[2]).equals(2);
      check(v.toList()).deepEquals([1, null, 2]);
    });
  });

  group('Vector.fromString', () {
    test(
      'parses whitespace-separated elements with inferred and explicit types',
      () {
        final vi = Vector<int>.fromString('1 2 3');
        check(vi.toList()).deepEquals([1, 2, 3]);

        final vi32 = Vector.fromString('10 20 30', type: DataType.int32);
        check(vi32.type).equals(DataType.int32);
        check(vi32.toList()).deepEquals([10, 20, 30]);

        final vd = Vector<double>.fromString('1.5 -2.25 3');
        check(vd.toList()).deepEquals([1.5, -2.25, 3.0]);

        final vc = Vector.fromString('1+2i -3i 4', type: DataType.complex);
        check(vc.toList()).deepEquals([
          const Complex(1, 2),
          const Complex(0, -3),
          const Complex(4, 0),
        ]);

        final vs = Vector.fromString('alpha beta gamma', type: DataType.string);
        check(vs.toList()).deepEquals(['alpha', 'beta', 'gamma']);
      },
    );

    test('handles leading, trailing, and mixed whitespace', () {
      final v = Vector<int>.fromString('  1\t\n2   3 \r\n ');
      check(v.toList()).deepEquals([1, 2, 3]);
    });

    test('returns empty vector on empty or whitespace-only input', () {
      final vEmpty = Vector.fromString('', type: DataType.int32);
      check(vEmpty.type).equals(DataType.int32);
      check(vEmpty.length).equals(0);

      final vBlank = Vector<double>.fromString('   \t\n ');
      check(vBlank.length).equals(0);
    });

    test('supports custom splitter including empty input', () {
      final vCsv = Vector<int>.fromString('1,2,3', splitter: ',');
      check(vCsv.toList()).deepEquals([1, 2, 3]);

      final vRegex = Vector<double>.fromString(
        '1; 2.5 | 3',
        splitter: RegExp(r'\s*[;|]\s*'),
      );
      check(vRegex.toList()).deepEquals([1.0, 2.5, 3.0]);

      final vStrEmpty = Vector<String>.fromString('', splitter: ',');
      check(vStrEmpty.length).equals(0);

      final vStrTokens = Vector<String>.fromString('a,,b', splitter: ',');
      check(vStrTokens.toList()).deepEquals(['a', '', 'b']);
    });

    test('supports custom converter', () {
      final vHex = Vector<int>.fromString(
        '0a ff 10',
        converter: (s) => int.parse(s, radix: 16),
      );
      check(vHex.toList()).deepEquals([10, 255, 16]);
    });

    test('throws ArgumentError on invalid token', () {
      check(() => Vector<int>.fromString('1 foo 3')).throws<ArgumentError>();
      check(() => Vector<double>.fromString('1.0 NaN_x'))
          .throws<ArgumentError>();
    });
  });

  group('Vector.distanceTo', () {
    test('Euclidean, Manhattan, Chebyshev, and Minkowski on doubles', () {
      final a = Vector<double>.fromList([1.0, 2.0, -3.0]);
      final b = Vector<double>.fromList([4.0, -2.0, 9.0]);
      // Diff = [-3.0, 4.0, -12.0], Euclidean = 13.0, L1 = 19.0, Linf = 12.0
      check(a.distanceTo(b)).isCloseTo(13.0, 1e-12);
      check(b.distanceTo(a)).isCloseTo(13.0, 1e-12);
      check(a.distanceTo(a)).equals(0.0);
      check(a.distanceTo(b, pNorm: 1)).isCloseTo(19.0, 1e-12);
      check(a.distanceTo(b, pNorm: double.infinity)).equals(12.0);
      check(a.distanceTo(b, pNorm: 3)).isCloseTo((a - b).norm(pNorm: 3), 1e-12);
    });

    test('computes metrics on integer and complex vectors', () {
      final vi1 = Vector<int>.fromList([1, 2], type: DataType.int32);
      final vi2 = Vector<int>.fromList([4, 6], type: DataType.int32);
      check(vi1.distanceTo(vi2)).isCloseTo(5.0, 1e-12);
      check(vi1.distanceTo(vi2, pNorm: 1)).equals(7.0);
      check(vi1.distanceTo(vi2, pNorm: double.infinity)).equals(4.0);

      final vc1 = Vector<Complex>.fromList([
        const Complex(1, 2),
        const Complex(3, -1),
      ]);
      final vc2 = Vector<Complex>.fromList([
        const Complex(4, -2),
        const Complex(3, -1),
      ]);
      check(vc1.distanceTo(vc2)).isCloseTo(5.0, 1e-12);
      check(vc1.distanceTo(vc2, pNorm: 1)).isCloseTo(5.0, 1e-12);
      check(vc1.distanceTo(vc2, pNorm: double.infinity)).isCloseTo(5.0, 1e-12);
      check(vc1.distanceTo(vc2, pNorm: 3)).isCloseTo(5.0, 1e-12);
    });

    test('handles non-contiguous views and mixed Float64/Float32 buffers', () {
      final f64 = Vector<double>.fromList([
        0.0,
        1.0,
        9.0,
        2.0,
        10.0,
      ], type: DataType.float64);
      final f32 = Vector<double>.fromList([4.0, 6.0], type: DataType.float32);
      final strided = Vector<double>(
        f64.tensor.slice([const Slice(start: 1, end: 5, step: 2)]),
      );
      check(strided.distanceTo(f32)).isCloseTo(5.0, 1e-6);
      check(strided.distanceTo(f32, pNorm: 1)).isCloseTo(7.0, 1e-6);
      check(strided.distanceTo(f32, pNorm: double.infinity))
          .isCloseTo(4.0, 1e-6);
      check(strided.distanceTo(f32, pNorm: 3))
          .isCloseTo((strided - f32).norm(pNorm: 3), 1e-6);

      final flipped = Vector<double>(f32.tensor.flip());
      final flat = Vector<double>.fromList([3.0, 0.0], type: DataType.float64);
      check(flipped.distanceTo(flat)).isCloseTo(5.0, 1e-6);

      final c64 = Vector<double>.fromList([1.0, 2.0], type: DataType.float64);
      check(c64.distanceTo(f32)).isCloseTo(5.0, 1e-6);
    });

    test(
      'overflow/underflow resilience, empty, NaN, and Infinity edge cases',
      () {
        final emptyA = Vector<double>.filled(0, 0.0);
        final emptyB = Vector<double>.filled(0, 0.0);
        check(emptyA.distanceTo(emptyB)).equals(0.0);

        final hugeA = Vector<double>.fromList([1e200, -1e200]);
        final hugeB = Vector<double>.fromList([0.0, 0.0]);
        check(hugeA.distanceTo(hugeB)).isCloseTo(math.sqrt(2) * 1e200, 1e190);
        check(hugeA.distanceTo(hugeB, pNorm: 3))
            .isCloseTo(math.pow(2.0, 1.0 / 3.0) * 1e200, 1e190);

        final tinyA = Vector<double>.fromList([3e-200, 4e-200]);
        final tinyB = Vector<double>.fromList([0.0, 0.0]);
        check(tinyA.distanceTo(tinyB)).isCloseTo(5e-200, 1e-210);

        final nanVec = Vector<double>.fromList([1.0, double.nan]);
        final okVec = Vector<double>.fromList([1.0, 2.0]);
        check(nanVec.distanceTo(okVec).isNaN).isTrue;
        check(nanVec.distanceTo(okVec, pNorm: 1).isNaN).isTrue;
        check(nanVec.distanceTo(okVec, pNorm: double.infinity).isNaN).isTrue;
        check(nanVec.distanceTo(okVec, pNorm: 3).isNaN).isTrue;

        final infVec = Vector<double>.fromList([1.0, double.infinity]);
        check(infVec.distanceTo(okVec)).equals(double.infinity);
        check(infVec.distanceTo(okVec, pNorm: double.infinity))
            .equals(double.infinity);
        check(infVec.distanceTo(okVec, pNorm: 3)).equals(double.infinity);
      },
    );

    test('throws ArgumentError on length mismatch or invalid pNorm', () {
      final a = Vector<double>.fromList([1.0, 2.0]);
      final b = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(() => a.distanceTo(b)).throws<ArgumentError>();
      check(() => a.distanceTo(a, pNorm: 0)).throws<ArgumentError>();
      check(() => a.distanceTo(a, pNorm: -2)).throws<ArgumentError>();
      check(() => a.distanceTo(a, pNorm: double.nan)).throws<ArgumentError>();
    });
  });
}
