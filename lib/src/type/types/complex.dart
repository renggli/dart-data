import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart';

import '../../shared/math.dart';
import '../models/equality.dart';
import '../models/field.dart';
import 'typed.dart';

/// Data type descriptor for complex numbers ([Complex]).
final class ComplexDataType extends TypedDataType<Complex, Float64ComplexList> {
  /// Creates a new [ComplexDataType] instance.
  const new();

  @override
  String get name => 'complex';

  @override
  int get bits => 128;

  @override
  Complex get defaultValue => Complex.zero;

  @override
  Complex get min =>
      throw UnsupportedError('Complex numbers have no total ordering');

  @override
  Complex get max =>
      throw UnsupportedError('Complex numbers have no total ordering');

  @override
  Float64ComplexList emptyList(int length) => Float64ComplexList(length);

  @override
  Float64ComplexList readonlyList(Float64ComplexList list) =>
      list.asUnmodifiableView();

  @override
  Complex cast(Object? value) {
    if (value is Complex) {
      return value;
    } else if (value is num) {
      return Complex(value);
    } else if (value is BigInt) {
      return Complex(value.toDouble());
    } else if (value is Fraction) {
      return Complex(value.toDouble());
    } else if (value is String) {
      return Complex.tryParse(value) ?? super.cast(value);
    }
    return super.cast(value);
  }

  @override
  Equality<Complex> get equality => const ComplexEquality();

  @override
  Field<Complex> get field => const ComplexField();
}

/// Equality relation for [Complex] numbers with proximity testing.
final class ComplexEquality extends NaturalEquality<Complex> {
  /// Creates a new [ComplexEquality] instance.
  const new();

  @override
  bool isClose(Complex a, Complex b, double epsilon) =>
      !epsilon.isNaN &&
      epsilon >= 0 &&
      a.isFinite &&
      b.isFinite &&
      const ComplexField().norm(a - b) <= epsilon;
}

/// Algebraic field operations over [Complex] numbers.
final class ComplexField extends ExtendedField<Complex> {
  /// Creates a new [ComplexField] instance.
  const new();

  @override
  Complex get additiveIdentity => Complex.zero;

  @override
  Complex neg(Complex a) => -a;

  @override
  Complex add(Complex a, Complex b) => a + b;

  @override
  Complex sub(Complex a, Complex b) => a - b;

  @override
  Complex get multiplicativeIdentity => Complex.one;

  @override
  Complex inv(Complex a) => div(Complex.one, a);

  @override
  Complex mul(Complex a, Complex b) => a * b;

  @override
  Complex scale(Complex a, num factor) => a * factor;

  @override
  Complex div(Complex a, Complex b) {
    var ar = a.a.toDouble();
    var ai = a.b.toDouble();
    var br = b.a.toDouble();
    var bi = b.b.toDouble();
    if (bi == 0.0) {
      return Complex(ar / br, ai / br);
    }
    if (br == 0.0) {
      return Complex(ai / bi, -ar / bi);
    }
    final maxA = math.max(ar.abs(), ai.abs());
    final maxB = math.max(br.abs(), bi.abs());
    if (maxA.isFinite && maxB.isFinite) {
      if (maxA > 1e300 || maxB > 1e300) {
        ar *= 0.25;
        ai *= 0.25;
        br *= 0.25;
        bi *= 0.25;
      } else if (maxB < 1e-300 && maxA < 1e200) {
        const scaleUp = 18014398509481984.0; // 2^54
        ar *= scaleUp;
        ai *= scaleUp;
        br *= scaleUp;
        bi *= scaleUp;
      }
    }
    if (br.abs() >= bi.abs()) {
      final ratio = bi / br;
      final denom = br + bi * ratio;
      return Complex((ar + ai * ratio) / denom, (ai - ar * ratio) / denom);
    } else {
      final ratio = br / bi;
      final denom = br * ratio + bi;
      return Complex((ar * ratio + ai) / denom, (ai * ratio - ar) / denom);
    }
  }

  @override
  Complex pow(Complex base, Complex exponent) => base.pow(exponent);

  @override
  Complex abs(Complex a) => Complex(norm(a));

  @override
  double norm(Complex a) => hypot(a.a.toDouble(), a.b.toDouble());

  @override
  Complex sqrt(Complex a) {
    var u = a.a.toDouble();
    var v = a.b.toDouble();
    if (u.isNaN || v.isNaN) return Complex.nan;
    if (u == 0.0 && v == 0.0) return Complex.zero;
    if (v.isInfinite) {
      return Complex(
        double.infinity,
        v.isNegative ? double.negativeInfinity : double.infinity,
      );
    }
    if (u.isInfinite) {
      return u > 0.0
          ? Complex(double.infinity, v.isNegative ? -0.0 : 0.0)
          : Complex(
              0.0,
              v.isNegative ? double.negativeInfinity : double.infinity,
            );
    }
    final maxMag = math.max(u.abs(), v.abs());
    var postScale = 1.0;
    if (maxMag > 1e300) {
      u *= 0.25;
      v *= 0.25;
      postScale = 2.0;
    } else if (maxMag < 1e-300) {
      u *= 18014398509481984.0; // 2^54
      v *= 18014398509481984.0;
      postScale = 1.0 / 134217728.0; // 2^-27
    }
    final r = hypot(u, v);
    if (u >= 0.0) {
      final re = math.sqrt(0.5 * r + 0.5 * u);
      final im = re == 0.0 ? 0.0 : v / (2.0 * re);
      return Complex(re * postScale, im * postScale);
    }
    final im = (v >= 0.0 ? 1.0 : -1.0) * math.sqrt(0.5 * r - 0.5 * u);
    final re = v / (2.0 * im);
    return Complex(re * postScale, im * postScale);
  }

  @override
  Complex exp(Complex a) => a.exp();

  @override
  Complex log(Complex a) => a.log();

  @override
  Complex conjugate(Complex a) => a.conjugate();

  @override
  Complex get nan => Complex.nan;

  @override
  Complex get infinity => Complex.infinity;

  @override
  Complex get negativeInfinity => -Complex.infinity;
}

/// A fixed-length [List] of [Complex] numbers backed by a single contiguous
/// interleaved [Float64List] buffer `[re0, im0, re1, im1, ...]`.
base class Float64ComplexList with ListMixin<Complex> {
  /// Constructs a [Float64ComplexList] of the given [length] backed by a
  /// contiguous interleaved [Float64List] of length `2 * length`.
  factory(int length) => Float64ComplexList.fromData(Float64List(2 * length));

  /// Constructs a [Float64ComplexList] wrapping the provided interleaved [data]
  /// buffer of length `2 * length`.
  new fromData(this.data) {
    if (data.length.isOdd) {
      throw ArgumentError.value(
        data.length,
        'data.length',
        'Complex list data length must be even',
      );
    }
  }

  /// Constructs a [Float64ComplexList] from an iterable of [Complex] numbers.
  factory fromList(Iterable<Complex> elements) {
    final list = elements.toList(growable: false);
    final result = Float64ComplexList(list.length);
    for (var i = 0; i < list.length; i++) {
      result[i] = list[i];
    }
    return result;
  }

  /// Constructs a [Float64ComplexList] from separate [real] and [imag] buffers.
  factory fromBuffers(Float64List real, Float64List imag) {
    if (real.length != imag.length) {
      throw ArgumentError('real and imag buffers must have equal length');
    }
    final result = Float64ComplexList(real.length);
    final data = result.data;
    for (var i = 0; i < real.length; i++) {
      data[2 * i] = real[i];
      data[2 * i + 1] = imag[i];
    }
    return result;
  }

  /// The underlying interleaved data buffer: `[re0, im0, re1, im1, ...]`.
  final Float64List data;

  /// The number of bytes in the representation of each element in this list.
  int get elementSizeInBytes => 16;

  /// The offset of this view into the underlying byte buffer, in bytes.
  int get offsetInBytes => data.offsetInBytes;

  /// The length of this view, in bytes.
  int get lengthInBytes => data.lengthInBytes;

  /// The byte buffer associated with this object.
  ByteBuffer get buffer => data.buffer;

  @override
  int get length => data.length >> 1;

  @override
  set length(int newLength) =>
      throw UnsupportedError('Cannot resize fixed-length Float64ComplexList');

  @override
  Complex operator [](int index) =>
      Complex(data[2 * index], data[2 * index + 1]);

  @override
  void operator []=(int index, Complex value) {
    data[2 * index] = value.a.toDouble();
    data[2 * index + 1] = value.b.toDouble();
  }

  @override
  void setRange(
    int start,
    int end,
    Iterable<Complex> iterable, [
    int skipCount = 0,
  ]) {
    RangeError.checkValidRange(start, end, length);
    final count = end - start;
    if (count == 0) return;
    if (skipCount < 0) {
      throw ArgumentError.value(skipCount, 'skipCount', 'Must be non-negative');
    }

    if (iterable is Float64ComplexList) {
      data.setRange(2 * start, 2 * end, iterable.data, 2 * skipCount);
    } else {
      super.setRange(start, end, iterable, skipCount);
    }
  }

  @override
  void fillRange(int start, int end, [Complex? fill]) {
    RangeError.checkValidRange(start, end, length);
    final value = fill ?? Complex.zero;
    final r = value.a.toDouble();
    final im = value.b.toDouble();
    for (var i = start; i < end; i++) {
      data[2 * i] = r;
      data[2 * i + 1] = im;
    }
  }

  @override
  Float64ComplexList sublist(int start, [int? end]) {
    final actualEnd = RangeError.checkValidRange(start, end, length);
    final count = actualEnd - start;
    final result = Float64ComplexList(count);
    result.data.setRange(0, 2 * count, data, 2 * start);
    return result;
  }

  /// Returns a zero-copy sublist view of this [Float64ComplexList].
  Float64ComplexList sublistView(int start, [int? end]) {
    final actualEnd = RangeError.checkValidRange(start, end, length);
    return Float64ComplexList.fromData(
      Float64List.sublistView(data, 2 * start, 2 * actualEnd),
    );
  }

  /// Returns an unmodifiable view of this [Float64ComplexList].
  Float64ComplexList asUnmodifiableView() =>
      UnmodifiableFloat64ComplexList(this);
}

/// An unmodifiable view of a [Float64ComplexList].
final class UnmodifiableFloat64ComplexList extends Float64ComplexList {
  /// Constructs an unmodifiable view wrapping the provided list.
  new(Float64ComplexList source)
    : _source = source,
      super.fromData(source.data.asUnmodifiableView());

  final Float64ComplexList _source;

  /// The wrapped mutable [Float64ComplexList].
  Float64ComplexList get source => _source;

  @override
  ByteBuffer get buffer => _source.buffer;

  @override
  void operator []=(int index, Complex value) =>
      throw UnsupportedError('Cannot modify an unmodifiable list');

  @override
  void setRange(
    int start,
    int end,
    Iterable<Complex> iterable, [
    int skipCount = 0,
  ]) => throw UnsupportedError('Cannot modify an unmodifiable list');

  @override
  void fillRange(int start, int end, [Complex? fill]) =>
      throw UnsupportedError('Cannot modify an unmodifiable list');

  @override
  void setAll(int index, Iterable<Complex> iterable) =>
      throw UnsupportedError('Cannot modify an unmodifiable list');

  @override
  Float64ComplexList sublistView(int start, [int? end]) =>
      UnmodifiableFloat64ComplexList(super.sublistView(start, end));

  @override
  Float64ComplexList asUnmodifiableView() => this;
}
