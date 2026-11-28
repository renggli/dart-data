import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/feature.dart' show isJavaScript;
import 'package:more/number.dart' show Fraction;
import 'package:more/printer.dart' show FixedNumberPrinter, Printer;

import '../models/equality.dart';
import '../models/field.dart';
import 'typed.dart';

/// Abstract base data type descriptor for fixed-width integers.
abstract base class IntegerDataType<L extends List<int>>
    extends TypedDataType<int, L> {
  /// Default constant constructor for [IntegerDataType].
  const new();

  /// Returns the true, if this integer is signed.
  @override
  bool get isSigned;

  @override
  bool get isFloat => false;

  @override
  bool get isInteger => true;

  @override
  bool get isNumeric => true;

  /// Returns the safe bits of an integer value. In the Dart VM integer are
  /// represented using 63 bits and a sign, in JavaScript we only have 53.
  int get safeBits => bits;

  /// Returns the minimum safe value of this integer.
  int get safeMin => min;

  /// Returns the maximum safe value of this integer.
  int get safeMax => max;

  @override
  String get name => '${isSigned ? '' : 'u'}int$bits';

  @override
  int get defaultValue => 0;

  @override
  int comparator(int a, int b) => a.compareTo(b);

  @override
  Field<int> get field => const IntegerField();

  @override
  Equality<int> get equality => const IntegerEquality();

  @override
  int cast(Object? value) {
    if (value is num) {
      if (!value.isFinite) return super.cast(value);
      final intVal = value.toInt();
      if (isSigned) {
        return bits >= 64 ? intVal : intVal.toSigned(bits);
      } else {
        if (bits >= 64) {
          if (isJavaScript) {
            // coverage:ignore-start
            return intVal >= 0
                ? intVal
                : BigInt.from(intVal).toUnsigned(bits).toInt();
            // coverage:ignore-end
          }
          return intVal >= 0
              ? intVal
              : BigInt.from(intVal).toUnsigned(safeBits).toInt();
        }
        return intVal.toUnsigned(bits);
      }
    } else if (value is BigInt) {
      if (isSigned) {
        return value.toSigned(bits).toInt();
      } else {
        if (!isJavaScript && bits >= 64) {
          return value.toUnsigned(safeBits).toInt();
        }
        return value.toUnsigned(bits).toInt();
      }
    } else if (value is Fraction) {
      return cast(value.toInt());
    } else if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) return cast(parsed);
      return super.cast(value);
    }
    return super.cast(value);
  }

  @override
  Printer<int> get printer => FixedNumberPrinter<int>();
}

/// Data type descriptor for 8-bit signed integers.
final class Int8DataType extends IntegerDataType<Int8List> {
  /// Creates a new [Int8DataType] instance.
  const new();

  @override
  int get bits => 8;

  @override
  int get min => -128;

  @override
  int get max => 127;

  @override
  bool get isSigned => true;

  @override
  Int8List emptyList(int length) => Int8List(length);

  @override
  Int8List readonlyList(Int8List list) => list.asUnmodifiableView();
}

/// Data type descriptor for 8-bit unsigned integers.
final class Uint8DataType extends IntegerDataType<Uint8List> {
  /// Creates a new [Uint8DataType] instance.
  const new();

  @override
  int get bits => 8;

  @override
  int get min => 0;

  @override
  int get max => 255;

  @override
  bool get isSigned => false;

  @override
  Uint8List emptyList(int length) => Uint8List(length);

  @override
  Uint8List readonlyList(Uint8List list) => list.asUnmodifiableView();
}

/// Data type descriptor for 16-bit signed integers.
final class Int16DataType extends IntegerDataType<Int16List> {
  /// Creates a new [Int16DataType] instance.
  const new();

  @override
  int get bits => 16;

  @override
  int get min => -32768;

  @override
  int get max => 32767;

  @override
  bool get isSigned => true;

  @override
  Int16List emptyList(int length) => Int16List(length);

  @override
  Int16List readonlyList(Int16List list) => list.asUnmodifiableView();
}

/// Data type descriptor for 16-bit unsigned integers.
final class Uint16DataType extends IntegerDataType<Uint16List> {
  /// Creates a new [Uint16DataType] instance.
  const new();

  @override
  int get bits => 16;

  @override
  int get min => 0;

  @override
  int get max => 65535;

  @override
  bool get isSigned => false;

  @override
  Uint16List emptyList(int length) => Uint16List(length);

  @override
  Uint16List readonlyList(Uint16List list) => list.asUnmodifiableView();
}

/// Data type descriptor for 32-bit signed integers.
final class Int32DataType extends IntegerDataType<Int32List> {
  /// Creates a new [Int32DataType] instance.
  const new();

  @override
  int get bits => 32;

  @override
  int get min => -2147483648;

  @override
  int get max => 2147483647;

  @override
  bool get isSigned => true;

  @override
  Int32List emptyList(int length) => Int32List(length);

  @override
  Int32List readonlyList(Int32List list) => list.asUnmodifiableView();
}

/// Data type descriptor for 32-bit unsigned integers.
final class Uint32DataType extends IntegerDataType<Uint32List> {
  /// Creates a new [Uint32DataType] instance.
  const new();

  @override
  int get bits => 32;

  @override
  int get min => 0;

  @override
  int get max => 4294967295;

  @override
  bool get isSigned => false;

  @override
  Uint32List emptyList(int length) => Uint32List(length);

  @override
  Uint32List readonlyList(Uint32List list) => list.asUnmodifiableView();
}

/// Data type descriptor for 64-bit signed integers.
final class Int64DataType extends IntegerDataType<List<int>> {
  /// Creates a new [Int64DataType] instance.
  const new();

  @override
  int get bits => 64;

  @override
  int get min => isJavaScript ? -9007199254740991 : -4294967296 * 2147483648;

  @override
  int get max => isJavaScript ? 9007199254740991 : 454279 * 649657 * 31252369;

  @override
  int get safeBits => isJavaScript ? 53 : 63;

  @override
  int get safeMin => min;

  @override
  int get safeMax => max;

  @override
  bool get isSigned => true;

  @override
  List<int> emptyList(int length) {
    if (isJavaScript) {
      return List<int>.filled(length, 0); // coverage:ignore-line
    }
    return Int64List(length);
  }

  @override
  List<int> readonlyList(List<int> list) {
    if (isJavaScript) {
      return List<int>.unmodifiable(list); // coverage:ignore-line
    }
    return (list as Int64List).asUnmodifiableView();
  }
}

/// Data type descriptor for 64-bit unsigned integers.
final class Uint64DataType extends IntegerDataType<List<int>> {
  /// Creates a new [Uint64DataType] instance.
  const new();

  @override
  int get bits => 64;

  @override
  int get min => 0;

  @override
  int get max => safeMax;

  @override
  int get safeBits => isJavaScript ? 53 : 63;

  @override
  int get safeMin => 0;

  @override
  int get safeMax =>
      isJavaScript ? 9007199254740991 : 454279 * 649657 * 31252369;

  @override
  bool get isSigned => false;

  @override
  List<int> emptyList(int length) {
    if (isJavaScript) {
      return List<int>.filled(length, 0); // coverage:ignore-line
    }
    return Uint64List(length);
  }

  @override
  List<int> readonlyList(List<int> list) {
    if (isJavaScript) {
      return List<int>.unmodifiable(list); // coverage:ignore-line
    }
    return (list as Uint64List).asUnmodifiableView();
  }
}

/// Algebraic field operations over integers ([int]).
final class IntegerField extends ExtendedField<int> {
  /// Creates a new [IntegerField] instance.
  const new();

  @override
  int get additiveIdentity => 0;

  @override
  int neg(int a) => -a;

  @override
  int add(int a, int b) => a + b;

  @override
  int sub(int a, int b) => a - b;

  @override
  int get multiplicativeIdentity => 1;

  @override
  int inv(int a) => 1 ~/ a;

  @override
  int mul(int a, int b) => a * b;

  @override
  int scale(int a, num factor) {
    if (!factor.isFinite) {
      throw ArgumentError.value(factor, 'factor', 'Must be finite');
    }
    return (a * factor).round();
  }

  @override
  int div(int a, int b) => a ~/ b;

  @override
  int mod(int a, int b) => a % b;

  @override
  int division(int a, int b) => a ~/ b;

  @override
  int remainder(int a, int b) => a.remainder(b);

  @override
  int pow(int base, int exponent) {
    if (exponent < 0) {
      throw RangeError.value(exponent, 'exponent', 'Must be non-negative');
    }
    var result = 1;
    var b = base;
    var e = exponent;
    while (e > 0) {
      if (e.isOdd) result *= b;
      e >>= 1;
      if (e > 0) b *= b;
    }
    return result;
  }

  @override
  int modPow(int base, int exponent, int modulus) =>
      base.modPow(exponent, modulus);

  @override
  int modInverse(int base, int modulus) => base.modInverse(modulus);

  @override
  int gcd(int a, int b) => a.gcd(b);

  @override
  int abs(int a) => a.abs();

  @override
  double norm(int a) => a.abs().toDouble();

  @override
  int sqrt(int a) {
    if (a < 0) throw ArgumentError.value(a, 'a', 'Negative value');
    return math.sqrt(a).round();
  }

  @override
  int exp(int a) => math.exp(a).round();

  @override
  int log(int a) {
    if (a <= 0) throw ArgumentError.value(a, 'a', 'Non-positive value');
    return math.log(a).round();
  }
}

/// Equality relation for integer values with proximity testing.
final class IntegerEquality extends NaturalEquality<int> {
  /// Creates a new [IntegerEquality] instance.
  const new();

  @override
  bool isClose(int a, int b, double epsilon) {
    if (epsilon.isNaN || epsilon < 0) return false;
    if (a == b) return true;
    final diff = a > b ? a - b : b - a;
    if (diff < 0) {
      return (BigInt.from(a) - BigInt.from(b)).abs().toDouble() <= epsilon;
    }
    return diff <= epsilon;
  }
}
