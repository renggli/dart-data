import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Native attributes', () {
    test('attributes and mapping for all types', () {
      final nativeTypes = <DataType<num>>[
        DataType.float32,
        DataType.float64,
        DataType.int8,
        DataType.uint8,
        DataType.int16,
        DataType.uint16,
        DataType.int32,
        DataType.uint32,
        DataType.int64,
        DataType.uint64,
      ];
      for (final nt in nativeTypes) {
        check(nt.bytesPerElement).isGreaterThan(0);
        check(nt.bits).isGreaterThan(0);
        check(nt.isNative).isTrue;
      }

      check(DataType.float32.isFloat).isTrue;
      check(DataType.float64.isFloat).isTrue;
      check(DataType.int32.isFloat).isFalse;

      check(DataType.int8.isInteger).isTrue;
      check(DataType.uint8.isInteger).isTrue;
      check(DataType.int16.isInteger).isTrue;
      check(DataType.uint16.isInteger).isTrue;
      check(DataType.int32.isInteger).isTrue;
      check(DataType.uint32.isInteger).isTrue;
      check(DataType.int64.isInteger).isTrue;
      check(DataType.uint64.isInteger).isTrue;
      check(DataType.float64.isInteger).isFalse;

      check(DataType.float32.isNumeric).isTrue;
      check(DataType.int32.isNumeric).isTrue;

      check(DataType.int8.isSigned).isTrue;
      check(DataType.int16.isSigned).isTrue;
      check(DataType.int32.isSigned).isTrue;
      check(DataType.int64.isSigned).isTrue;
      check(DataType.float32.isSigned).isTrue;
      check(DataType.float64.isSigned).isTrue;

      check(DataType.uint8.isSigned).isFalse;
      check(DataType.uint16.isSigned).isFalse;
      check(DataType.uint32.isSigned).isFalse;
      check(DataType.uint64.isSigned).isFalse;

      check(DataType.int8.bytesPerElement).equals(1);
      check(DataType.int16.bytesPerElement).equals(2);
      check(DataType.int32.bytesPerElement).equals(4);
      check(DataType.int64.bytesPerElement).equals(8);
      check(DataType.float32.bytesPerElement).equals(4);
      check(DataType.float64.bytesPerElement).equals(8);

      check(DataType.boolean.isNative).isFalse;
      check(DataType.boolean.isSigned).isTrue;
      check(DataType.boolean.copyList([true, false].map((e) => e)))
          .deepEquals([true, false]);
      check(DataType.string.isNative).isFalse;
      check(DataType.object.isNative).isFalse;
    });
  });

  group('DataType promotion and factory methods', () {
    test('defaults are immutable const', () {
      check(DataType.index).equals(DataType.uint32);
      check(DataType.integer).equals(DataType.int32);
      check(DataType.float).equals(DataType.float64);
    });

    test('safe promotion', () {
      // Self
      check(DataType.int32.promoteWith(DataType.int32)).equals(DataType.int32);
      // Complex
      check(DataType.int32.promoteWith(DataType.complex))
          .equals(DataType.complex);
      check(DataType.complex.promoteWith(DataType.float64))
          .equals(DataType.complex);
      // Float64
      check(DataType.int32.promoteWith(DataType.float64))
          .equals(DataType.float64);
      check(DataType.float64.promoteWith(DataType.int8))
          .equals(DataType.float64);
      // Float32
      check(DataType.float32.promoteWith(DataType.float64))
          .equals(DataType.float64);
      check(DataType.float32.promoteWith(DataType.int32))
          .equals(DataType.float64);
      check(DataType.int32.promoteWith(DataType.float32))
          .equals(DataType.float64);
      check(DataType.float32.promoteWith(DataType.float32))
          .equals(DataType.float32);
      // Integers
      check(DataType.int8.promoteWith(DataType.int8)).equals(DataType.int8);
      check(DataType.uint8.promoteWith(DataType.uint8)).equals(DataType.uint8);
      check(DataType.uint8.promoteWith(DataType.int8)).equals(DataType.int16);
      check(DataType.uint8.promoteWith(DataType.uint16))
          .equals(DataType.uint16);
      check(DataType.int8.promoteWith(DataType.uint16)).equals(DataType.int32);
      check(DataType.int16.promoteWith(DataType.int32)).equals(DataType.int32);
      check(DataType.uint16.promoteWith(DataType.uint32))
          .equals(DataType.uint32);
      check(DataType.int32.promoteWith(DataType.uint32)).equals(DataType.int64);
      check(DataType.int32.promoteWith(DataType.int64)).equals(DataType.int64);
      check(DataType.uint32.promoteWith(DataType.uint64))
          .equals(DataType.uint64);
      check(DataType.uint64.promoteWith(DataType.int64))
          .equals(DataType.bigInt);
      // Object fallback
      check(DataType.string.promoteWith(DataType.int32))
          .equals(DataType.object);
      check(DataType.float32.promoteWith(DataType.string))
          .equals(DataType.object);
      check(DataType.fraction.promoteWith(DataType.int32))
          .equals(DataType.fraction);
      check(DataType.quaternion.promoteWith(DataType.complex))
          .equals(DataType.quaternion);
      check(DataType.numeric.promoteWith(DataType.int32))
          .equals(DataType.numeric);
      check(DataType.int32.nullable.promoteWith(DataType.float64))
          .equals(DataType.float64.nullable);
    });

    test('fromInstance', () {
      check(DataType.fromInstance(1)).equals(DataType.int32);
      check(DataType.fromInstance(1.5)).equals(DataType.float64);
      check(DataType.fromInstance(true)).equals(DataType.boolean);
      check(DataType.fromInstance('hello')).equals(DataType.string);
      check(DataType.fromInstance(const Complex(1, 2)))
          .equals(DataType.complex);
      check(DataType.fromInstance(Fraction(1, 2))).equals(DataType.fraction);
      check(DataType.fromInstance(BigInt.from(10))).equals(DataType.bigInt);
      check(DataType.fromInstance([1, 2])).isA<ObjectDataType<List<int>>>();
    });

    test('fromType', () {
      check(DataType.fromType<int>()).equals(DataType.int32);
      check(DataType.fromType<double>()).equals(DataType.float64);
      check(DataType.fromType<num>()).equals(DataType.numeric);
      check(DataType.fromType<bool>()).equals(DataType.boolean);
      check(DataType.fromType<String>()).equals(DataType.string);
      check(DataType.fromType<Complex>()).equals(DataType.complex);
      check(DataType.fromType<Fraction>()).equals(DataType.fraction);
      check(DataType.fromType<BigInt>()).equals(DataType.bigInt);
      check(DataType.fromType<DateTime>()).equals(DataType.dateTime);
      check(DataType.fromType<Duration>()).equals(DataType.duration);
      check(DataType.fromType<Object?>()).isA<ObjectDataType<Object?>>();
      check(DataType.fromType<Uri>()).isA<ObjectDataType<Uri>>();
    });

    test('NullableDataType metadata delegation and equality', () {
      check(DataType.int32.nullable.isInteger).isTrue;
      check(DataType.float64.nullable.isNumeric).isTrue;
      check(DataType.float32.nullable.isFloat).isTrue;
      check(DataType.uint8.nullable.isSigned).isFalse;
      check(DataType.int16.nullable.bits).equals(16);

      final nLast = NullableDataType(DataType.int32, nullsFirst: false);
      final nFirst = NullableDataType(DataType.int32, nullsFirst: true);
      check(nLast == nFirst).isFalse;
      check(nLast.hashCode == nFirst.hashCode).isFalse;
    });

    test('Equality isClose with epsilon zero', () {
      check(DataType.int32.equality.isClose(5, 5, 0.0)).isTrue;
      check(
        DataType.bigInt.equality.isClose(BigInt.from(5), BigInt.from(5), 0.0),
      ).isTrue;
      check(DataType.string.equality.isClose('hello', 'hello', 0.0)).isTrue;
    });

    test('fromIterable', () {
      check(DataType.fromIterable([1, 2, 3])).equals(DataType.int32);
      check(DataType.fromIterable(<double>[])).equals(DataType.float64);
    });
  });

  group('DataTypes lists and operations', () {
    test('Float data types', () {
      for (final type in [DataType.float64, DataType.float32]) {
        check(type.name).contains('float');
        check(type.defaultValue).equals(0.0);
        check(type.comparator(1.0, 2.0)).isLessThan(0);
        check(type.cast(42)).equals(42.0);
        check(type.toString()).contains('DataType.');

        final list = type.newList(5, fillValue: 3.5);
        check(list.length).equals(5);
        check(list[0]).equals(3.5);

        final roList = type.newList(5, fillValue: 1.0, readonly: true);
        check(roList.length).equals(5);
        check(() => roList[0] = 2.0).throws<UnsupportedError>();
      }
    });

    test('Integer data types', () {
      final intTypes = [
        DataType.int8,
        DataType.uint8,
        DataType.int16,
        DataType.uint16,
        DataType.int32,
        DataType.uint32,
        DataType.int64,
        DataType.uint64,
      ];
      for (final type in intTypes) {
        check(type.defaultValue).equals(0);
        check(type.comparator(1, 2)).isLessThan(0);
        check(type.cast(42.8)).equals(42);
        check(type.toString()).contains('DataType.');

        final list = type.newList(4, fillValue: 7);
        check(list.length).equals(4);
        check(list[0]).equals(7);

        final roList = type.newList(4, fillValue: 3, readonly: true);
        check(roList.length).equals(4);
        check(() => roList[0] = 5).throws<UnsupportedError>();
      }
    });

    test('Boolean, String, and Object data types', () {
      // Boolean
      check(DataType.boolean.name).equals('boolean');
      check(DataType.boolean.defaultValue).isFalse;
      check(DataType.boolean.cast(true)).isTrue;
      check(DataType.boolean.newList(3, fillValue: true)).every(.it()..isTrue);
      check(() => DataType.boolean.field).throws<UnsupportedError>();

      // String
      check(DataType.string.name).equals('string');
      check(DataType.string.defaultValue).equals('');
      check(DataType.string.cast(123)).equals('123');
      check(DataType.string.newList(3, fillValue: 'hi'))
          .deepEquals(['hi', 'hi', 'hi']);
      check(() => DataType.string.field).throws<UnsupportedError>();

      // Object
      const objType = DataType.object;
      check(objType.name).equals('object');
      check(objType.defaultValue).isNull;
      check(objType.cast('abc')).equals('abc');
      final objList = objType.newList(3, fillValue: 42);
      check(objList[0]).equals(42);
    });

    test('Complex, Fraction, BigInt, and Quaternion data types', () {
      // Complex
      check(DataType.complex.name).equals('complex');
      check(DataType.complex.defaultValue).equals(Complex.zero);
      check(DataType.complex.cast(5)).equals(const Complex(5, 0));
      check(DataType.complex.cast(const Complex(1, 2)))
          .equals(const Complex(1, 2));
      final cList = DataType.complex.newList(2, fillValue: const Complex(1, 1));
      check(cList[0]).equals(const Complex(1, 1));

      // Fraction
      check(DataType.fraction.name).equals('fraction');
      check(DataType.fraction.defaultValue).equals(Fraction.zero);
      check(DataType.fraction.cast(3)).equals(Fraction(3, 1));
      check(DataType.fraction.cast(Fraction(2, 3))).equals(Fraction(2, 3));
      final fList = DataType.fraction.newList(2, fillValue: Fraction(1, 2));
      check(fList[0]).equals(Fraction(1, 2));

      // BigInt
      check(DataType.bigInt.name).equals('bigInt');
      check(DataType.bigInt.defaultValue).equals(BigInt.zero);
      check(DataType.bigInt.cast(50)).equals(BigInt.from(50));
      check(DataType.bigInt.cast(BigInt.from(50))).equals(BigInt.from(50));
      final bList = DataType.bigInt.newList(2, fillValue: BigInt.from(99));
      check(bList[0]).equals(BigInt.from(99));

      // Quaternion
      check(DataType.quaternion.name).equals('quaternion');
      check(DataType.quaternion.defaultValue).equals(Quaternion.zero);
      check(DataType.quaternion.cast(5.0)).equals(const Quaternion(5.0));
      check(DataType.quaternion.cast(const Quaternion(1, 2, 3, 4)))
          .equals(const Quaternion(1, 2, 3, 4));
      check(DataType.quaternion.cast(const Complex(3, 4)))
          .equals(const Quaternion(3, 4));
      check(DataType.quaternion.cast('1 + 2i + 3j + 4k'))
          .equals(const Quaternion(1, 2, 3, 4));
      check(() => DataType.quaternion.cast(true)).throws<ArgumentError>();
      check(() => DataType.quaternion.cast('invalid')).throws<ArgumentError>();
      final qList = DataType.quaternion.newList(
        2,
        fillValue: const Quaternion(1, 2, 3, 4),
      );
      check(qList[0]).equals(const Quaternion(1, 2, 3, 4));
    });
  });

  group('Field operations', () {
    test('Float field', () {
      final field = DataType.float64.field;
      check(field.additiveIdentity).equals(0.0);
      check(field.multiplicativeIdentity).equals(1.0);
      check(field.add(2.0, 3.0)).equals(5.0);
      check(field.sub(5.0, 2.0)).equals(3.0);
      check(field.neg(4.0)).equals(-4.0);
      check(field.mul(4.0, 2.5)).equals(10.0);
      check(field.div(10.0, 2.0)).equals(5.0);
      check(field.inv(2.0)).equals(0.5);
      check(field.scale(3.0, 4)).equals(12.0);
      check(field.pow(2.0, 3.0)).equals(8.0);
      check(field.abs(-4.5)).equals(4.5);
      check(field.norm(-3.0)).equals(3.0);
      check(field.sqrt(16.0)).equals(4.0);
      check(field.exp(0.0)).equals(1.0);
      check(field.log(1.0)).equals(0.0);
      check(field.conjugate(5.0)).equals(5.0);
    });

    test('Integer field', () {
      final field = DataType.int32.field;
      check(field.additiveIdentity).equals(0);
      check(field.multiplicativeIdentity).equals(1);
      check(field.add(2, 3)).equals(5);
      check(field.sub(5, 2)).equals(3);
      check(field.neg(4)).equals(-4);
      check(field.mul(4, 3)).equals(12);
      check(field.div(10, 2)).equals(5);
      check(field.inv(1)).equals(1);
      check(field.scale(3, 4)).equals(12);
      check(field.pow(2, 3)).equals(8);
      check(field.pow(2, 0)).equals(1);
      check(field.pow(3, 30)).equals(205891132094649);
      check(() => field.pow(2, -1)).throws<RangeError>();
      check(field.abs(-7)).equals(7);
      check(field.norm(-7)).equals(7.0);
      check(field.sqrt(25)).equals(5);
      check(field.exp(0)).equals(1);
      check(field.log(1)).equals(0);
      check(field.conjugate(7)).equals(7);
    });

    test('Complex field', () {
      final field = DataType.complex.field;
      check(field.additiveIdentity).equals(Complex.zero);
      check(field.multiplicativeIdentity).equals(Complex.one);
      const c1 = Complex(3, 4);
      const c2 = Complex(1, 2);
      check(field.add(c1, c2)).equals(const Complex(4, 6));
      check(field.sub(c1, c2)).equals(const Complex(2, 2));
      check(field.neg(c1)).equals(const Complex(-3, -4));
      check(field.mul(c1, c2)).equals(c1 * c2);
      check(field.div(c1, c2)).equals(c1 / c2);
      check(field.inv(c1)).equals(c1.reciprocal());
      check(field.scale(c1, 2)).equals(const Complex(6, 8));
      check(field.pow(c1, c2)).equals(c1.pow(c2));
      check(field.norm(c1)).equals(5.0);
      check(field.abs(c1)).equals(const Complex(5, 0));
      check(field.sqrt(c1)).equals(c1.sqrt());
      check(field.exp(c1)).equals(c1.exp());
      check(field.log(c1)).equals(c1.log());
      check(field.conjugate(c1)).equals(const Complex(3, -4));
    });

    test('Fraction field', () {
      final field = DataType.fraction.field;
      check(field.additiveIdentity).equals(Fraction.zero);
      check(field.multiplicativeIdentity).equals(Fraction.one);
      final frac1 = Fraction(3, 4);
      final frac2 = Fraction(1, 2);
      check(field.add(frac1, frac2)).equals(Fraction(5, 4));
      check(field.sub(frac1, frac2)).equals(Fraction(1, 4));
      check(field.neg(frac1)).equals(Fraction(-3, 4));
      check(field.mul(frac1, frac2)).equals(Fraction(3, 8));
      check(field.div(frac1, frac2)).equals(Fraction(3, 2));
      check(field.inv(frac1)).equals(Fraction(4, 3));
      check(field.scale(frac1, 2)).equals(Fraction(3, 2));
      check(field.pow(frac1, Fraction(2, 1))).equals(Fraction(9, 16));
      check(field.abs(Fraction(-3, 4))).equals(Fraction(3, 4));
      check(field.norm(frac1)).equals(0.75);
      check(field.sqrt(Fraction(4, 9))).equals(Fraction(2, 3));
      check(field.exp(Fraction.zero)).equals(Fraction.one);
      check(field.log(Fraction.one)).equals(Fraction.zero);
      check(field.conjugate(frac1)).equals(frac1);
    });

    test('BigInt field', () {
      final field = DataType.bigInt.field;
      check(field.additiveIdentity).equals(BigInt.zero);
      check(field.multiplicativeIdentity).equals(BigInt.one);
      final big1 = BigInt.from(10);
      final big2 = BigInt.from(3);
      check(field.add(big1, big2)).equals(BigInt.from(13));
      check(field.sub(big1, big2)).equals(BigInt.from(7));
      check(field.neg(big1)).equals(BigInt.from(-10));
      check(field.mul(big1, big2)).equals(BigInt.from(30));
      check(field.div(big1, big2)).equals(BigInt.from(3));
      check(field.inv(BigInt.one)).equals(BigInt.one);
      check(field.pow(big1, BigInt.from(2))).equals(BigInt.from(100));
      check(field.abs(BigInt.from(-10))).equals(BigInt.from(10));
      check(field.norm(BigInt.from(-10))).equals(10.0);
      check(field.sqrt(BigInt.zero)).equals(BigInt.zero);
      check(field.sqrt(BigInt.one)).equals(BigInt.one);
      check(field.sqrt(BigInt.from(100))).equals(BigInt.from(10));
      check(() => field.sqrt(BigInt.from(-5))).throws<ArgumentError>();
      check(field.scale(big1, 2)).equals(BigInt.from(20));
      check(field.scale(big1, 0.5)).equals(BigInt.from(5));
      check(field.exp(BigInt.zero)).equals(BigInt.one);
      check(field.log(BigInt.one)).equals(BigInt.zero);
      check(field.conjugate(big1)).equals(big1);
    });

    test('Quaternion field', () {
      final field = DataType.quaternion.field;
      check(field.additiveIdentity).equals(Quaternion.zero);
      check(field.multiplicativeIdentity).equals(Quaternion.one);
      const q1 = Quaternion(1.0, 2.0, 3.0, 4.0);
      const q2 = Quaternion(2.0, 0.0, 1.0, -1.0);
      check(field.add(q1, q2)).equals(const Quaternion(3.0, 2.0, 4.0, 3.0));
      check(field.sub(q1, q2)).equals(const Quaternion(-1.0, 2.0, 2.0, 5.0));
      check(field.neg(q1)).equals(const Quaternion(-1.0, -2.0, -3.0, -4.0));
      check(field.mul(q1, q2)).equals(q1 * q2);
      check(field.div(q1, q2)).equals(q1 / q2);
      check(field.inv(q1)).equals(q1.reciprocal());
      check(field.scale(q1, 2)).equals(q1 * 2);
      check(field.pow(q1, const Quaternion(2)))
          .equals(q1.pow(const Quaternion(2)));
      check(field.abs(q1)).equals(Quaternion(q1.abs()));
      check(field.norm(q1)).equals(q1.abs());
      check(field.conjugate(q1))
          .equals(const Quaternion(1.0, -2.0, -3.0, -4.0));
      check(() => field.sqrt(q1)).throws<UnsupportedError>();
      check(() => field.exp(q1)).throws<UnsupportedError>();
      check(() => field.log(q1)).throws<UnsupportedError>();
    });
  });

  group('Equality', () {
    test('NaturalEquality', () {
      const eq = NaturalEquality<String>();
      check(eq.isEqual('a', 'a')).isTrue;
      check(eq.isEqual('a', 'b')).isFalse;
      check(eq.isClose('a', 'a', 0.1)).isTrue;
      check(eq.hash('a')).equals('a'.hashCode);
    });

    test('FloatEquality', () {
      const eq = FloatEquality();
      check(eq.isEqual(1.0, 1.0)).isTrue;
      check(eq.isEqual(1.0, 2.0)).isFalse;
      check(eq.isClose(1.0, 1.05, 0.1)).isTrue;
      check(eq.isClose(1.0, 1.2, 0.1)).isFalse;
      check(eq.hash(1.0)).equals((1.0).hashCode);
    });
  });

  group('DataType coverage', () {
    test('isNative, bits, and comparator', () {
      final nativeTypes = <DataType<dynamic>>[
        DataType.int8,
        DataType.int16,
        DataType.int32,
        DataType.int64,
        DataType.uint8,
        DataType.uint16,
        DataType.uint32,
        DataType.uint64,
        DataType.float32,
        DataType.float64,
      ];
      for (final type in nativeTypes) {
        check(type.isNative).isTrue;
      }
      check(DataType.boolean.isNative).isFalse;
      check(DataType.boolean.isSigned).isTrue;
      check(DataType.boolean.copyList([true, false].map((e) => e)))
          .deepEquals([true, false]);
      check(DataType.string.isNative).isFalse;
      check(DataType.object.isNative).isFalse;
      check(DataType.float32.bits).equals(32);
      check(DataType.float64.bits).equals(64);
      check(DataType.string.comparator('apple', 'banana')).isLessThan(0);
    });

    test('castList with lazy Iterable evaluates elements once', () {
      var evalCount = 0;
      final lazyIterable = [1, 2, 3].map((x) {
        evalCount++;
        return x;
      });
      final res = DataType.float64.castList(lazyIterable);
      check(res).deepEquals([1.0, 2.0, 3.0]);
      check(evalCount).equals(3);
    });

    test('ObjectDataType copyList and castList without defaultValue', () {
      final uriType = DataType.fromType<Uri>();
      final u1 = Uri.parse('https://dart.dev/a');
      final u2 = Uri.parse('https://dart.dev/b');
      final copied = uriType.copyList([u1, u2]);
      check(copied).deepEquals([u1, u2]);
      final casted = uriType.castList([u1, u2]);
      check(casted).deepEquals([u1, u2]);
    });

    test('cast edge cases for integer, bigInt, numeric, and boolean', () {
      check(DataType.uint64.cast(-1))
          .equals(DataType.uint64.cast(BigInt.from(-1)));
      check(DataType.uint64.cast(-1.0))
          .equals(DataType.uint64.cast(BigInt.from(-1)));
      check(() => DataType.int32.cast(double.nan)).throws<ArgumentError>();
      check(() => DataType.int64.cast(double.infinity)).throws<ArgumentError>();
      check(() => DataType.bigInt.cast(double.nan)).throws<ArgumentError>();
      check(DataType.bigInt.cast(Fraction(7, 2))).equals(BigInt.from(3));
      check(DataType.numeric.cast(BigInt.from(42))).equals(42);
      check(DataType.boolean.cast(' TRUE ')).isTrue;
      check(DataType.boolean.cast('False')).isFalse;
      check(() => DataType.float64.cast('not-a-float')).throws<ArgumentError>();
      check(DataType.dynamicType.comparator(1, 2)).isLessThan(0);
      check(
        DataType.bigInt.equality.isClose(BigInt.from(5), BigInt.from(6), 1.5),
      ).isTrue;
      check(() => const ObjectDataType<int>().defaultValue)
          .throws<StateError>();
      check(DataType.int16.promoteWith(DataType.uint8)).equals(DataType.int16);
      check(DataType.int32.promoteWith(DataType.uint16)).equals(DataType.int32);
      check(DataType.float64.promoteWith(DataType.int32.nullable))
          .equals(DataType.float64.nullable);
      check(DataType.int32.copyList([1, 2].map((x) => x))).deepEquals([1, 2]);
      check(
        () => Float64ComplexList.fromBuffers(Float64List(2), Float64List(3)),
      ).throws<ArgumentError>();
      check(() => Float64ComplexList(2).setRange(0, 1, [Complex.zero], -1))
          .throws<ArgumentError>();
      check(() => const ObjectDataType<int>().cast('not-an-int'))
          .throws<ArgumentError>();
    });
  });
}
