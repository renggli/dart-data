import 'dart:convert' show utf8;

import '../type/data_type.dart';
import 'arrow_string_series.dart';
import 'bitmask.dart';
import 'series.dart';
import 'window.dart';

/// Vectorized arithmetic, comparison, lag/lead, cumulative scan, and ranking
/// operations on numeric [Series].
extension NumericSeriesExtension<T extends num> on Series<T> {
  /// Element-wise addition with a scalar [num] or aligned [Series<num>].
  ///
  /// Null entries propagate to `null`. Throws [ArgumentError] on length mismatch
  /// or invalid operand type.
  Series<double> operator +(Object other) =>
      _binaryArithmetic(other, (a, b) => a + b);

  /// Element-wise subtraction with a scalar [num] or aligned [Series<num>].
  ///
  /// Null entries propagate to `null`. Throws [ArgumentError] on length mismatch
  /// or invalid operand type.
  Series<double> operator -(Object other) =>
      _binaryArithmetic(other, (a, b) => a - b);

  /// Element-wise multiplication with a scalar [num] or aligned [Series<num>].
  ///
  /// Null entries propagate to `null`. Throws [ArgumentError] on length mismatch
  /// or invalid operand type.
  Series<double> operator *(Object other) =>
      _binaryArithmetic(other, (a, b) => a * b);

  /// Element-wise division with a scalar [num] or aligned [Series<num>].
  ///
  /// Null entries propagate to `null`. Throws [ArgumentError] on length mismatch
  /// or invalid operand type.
  Series<double> operator /(Object other) =>
      _binaryArithmetic(other, (a, b) => a / b);

  /// Element-wise strictly less-than comparison returning a [BoolSeries].
  ///
  /// Null operands propagate `null` into the returned mask.
  BoolSeries operator <(Object other) =>
      _binaryComparison(other, (a, b) => a < b);

  /// Element-wise less-than-or-equal comparison returning a [BoolSeries].
  ///
  /// Null operands propagate `null` into the returned mask.
  BoolSeries operator <=(Object other) =>
      _binaryComparison(other, (a, b) => a <= b);

  /// Element-wise strictly greater-than comparison returning a [BoolSeries].
  ///
  /// Null operands propagate `null` into the returned mask.
  BoolSeries operator >(Object other) =>
      _binaryComparison(other, (a, b) => a > b);

  /// Element-wise greater-than-or-equal comparison returning a [BoolSeries].
  ///
  /// Null operands propagate `null` into the returned mask.
  BoolSeries operator >=(Object other) =>
      _binaryComparison(other, (a, b) => a >= b);

  /// Element-wise equality comparison against a scalar [num], [Series<num>],
  /// or `null`.
  ///
  /// When [other] is `null`, returns a non-nullable [BoolSeries] that is `true`
  /// at null indices. Otherwise, null operands propagate `null` into the
  /// returned mask.
  BoolSeries equalTo(Object? other) {
    if (other == null) {
      return _nullCheckBoolSeries(name: name, matchNull: true);
    }
    return _binaryComparison(other, (a, b) => a == b);
  }

  /// Element-wise inequality comparison against a scalar [num], [Series<num>],
  /// or `null`.
  ///
  /// When [other] is `null`, returns a non-nullable [BoolSeries] that is `true`
  /// at non-null indices. Otherwise, null operands propagate `null` into the
  /// returned mask.
  BoolSeries notEqualTo(Object? other) {
    if (other == null) {
      return _nullCheckBoolSeries(name: name, matchNull: false);
    }
    return _binaryComparison(other, (a, b) => a != b);
  }

  /// Shifts elements by [periods] rows (positive moves values downward).
  ///
  /// Vacated positions receive [fillValue] (or `null` when [fillValue] is
  /// omitted).
  Series<T> shift(int periods, {T? fillValue}) {
    final len = length;
    final outData = dataType.newList(len);
    ValidityMask? outMask;
    final castFill = fillValue != null ? dataType.cast(fillValue) : null;
    for (var i = 0; i < len; i++) {
      final srcIdx = i - periods;
      if (srcIdx < 0 || srcIdx >= len) {
        if (castFill == null) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
          outData[i] = dataType.defaultValue;
        } else {
          outData[i] = castFill;
        }
      } else if (isNull(srcIdx)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
        outData[i] = dataType.defaultValue;
      } else {
        outData[i] = dataType.cast(this[srcIdx]);
      }
    }
    return TypedSeries<T>(
      name: name,
      data: outData,
      dataType: dataType,
      mask: outMask,
    );
  }

  /// Computes the discrete difference `this[i] - this[i - periods]`.
  ///
  /// Positions where either operand is out of bounds or `null` become `null`.
  Series<double> diff([int periods = 1]) {
    final len = length;
    final outData = DataType.float64.newList(len);
    ValidityMask? outMask;
    for (var i = 0; i < len; i++) {
      final srcIdx = i - periods;
      if (srcIdx < 0 || srcIdx >= len || isNull(i) || isNull(srcIdx)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        outData[i] =
            (this[i] as num).toDouble() - (this[srcIdx] as num).toDouble();
      }
    }
    return TypedSeries<double>(
      name: name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  /// Computes the cumulative sum across non-null entries, preserving nulls.
  Series<T> cumsum() => _cumulativeScan(isProduct: false);

  /// Computes the cumulative product across non-null entries, preserving
  /// nulls.
  Series<T> cumprod() => _cumulativeScan(isProduct: true);

  /// Computes 1-based average ranks across non-null entries, preserving nulls.
  Series<double> rank({bool ascending = true}) {
    final len = length;
    final outData = DataType.float64.newList(len);
    ValidityMask? outMask;
    final validIndices = <int>[];
    final validValues = <double>[];
    for (var i = 0; i < len; i++) {
      if (isNull(i)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        validIndices.add(i);
        validValues.add((this[i] as num).toDouble());
      }
    }
    final m = validIndices.length;
    final order = List<int>.generate(m, (i) => i);
    order.sort((a, b) {
      final cmp = validValues[a].compareTo(validValues[b]);
      return ascending ? cmp : -cmp;
    });
    var i = 0;
    while (i < m) {
      var j = i;
      while (j + 1 < m && validValues[order[j + 1]] == validValues[order[i]]) {
        j++;
      }
      final avgRank = 1.0 + 0.5 * (i + j);
      for (var k = i; k <= j; k++) {
        outData[validIndices[order[k]]] = avgRank;
      }
      i = j + 1;
    }
    return TypedSeries<double>(
      name: name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  /// Creates a fixed-size sliding [RollingSeries] window over this series.
  RollingSeries<T> rolling(int window, {int minPeriods = 1}) =>
      RollingSeries<T>(this, window: window, minPeriods: minPeriods);

  /// Creates a cumulative [ExpandingSeries] window over this series.
  ExpandingSeries<T> expanding({int minPeriods = 1}) =>
      ExpandingSeries<T>(this, minPeriods: minPeriods);

  TypedSeries<double> _binaryArithmetic(
    Object other,
    double Function(double a, double b) op,
  ) {
    final len = length;
    final outData = DataType.float64.newList(len);
    ValidityMask? outMask;
    if (other is num) {
      final scalar = other.toDouble();
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outData[i] = op((this[i] as num).toDouble(), scalar);
        }
      }
    } else if (other is Series<num>) {
      if (other.length != len) {
        throw ArgumentError(
          'Series lengths must match: $len vs ${other.length}',
        );
      }
      for (var i = 0; i < len; i++) {
        if (isNull(i) || other.isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outData[i] = op(
            (this[i] as num).toDouble(),
            (other[i] as num).toDouble(),
          );
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected num or Series<num>, got ${other.runtimeType}',
      );
    }
    return TypedSeries<double>(
      name: name,
      data: outData,
      dataType: DataType.float64,
      mask: outMask,
    );
  }

  BoolSeries _binaryComparison(
    Object other,
    bool Function(double a, double b) cmp,
  ) {
    final len = length;
    final outData = List<bool>.filled(len, false);
    ValidityMask? outMask;
    if (other is num) {
      final scalar = other.toDouble();
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outData[i] = cmp((this[i] as num).toDouble(), scalar);
        }
      }
    } else if (other is Series<num>) {
      if (other.length != len) {
        throw ArgumentError(
          'Series lengths must match: $len vs ${other.length}',
        );
      }
      for (var i = 0; i < len; i++) {
        if (isNull(i) || other.isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outData[i] = cmp(
            (this[i] as num).toDouble(),
            (other[i] as num).toDouble(),
          );
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected num or Series<num>, got ${other.runtimeType}',
      );
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }

  TypedSeries<T> _cumulativeScan({required bool isProduct}) {
    final len = length;
    final outData = dataType.newList(len);
    ValidityMask? outMask;
    if (dataType.isInteger) {
      var acc = isProduct ? 1 : 0;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
          outData[i] = dataType.defaultValue;
        } else {
          final val = (this[i] as num).toInt();
          acc = isProduct ? acc * val : acc + val;
          outData[i] = dataType.cast(acc);
        }
      }
    } else {
      var acc = isProduct ? 1.0 : 0.0;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
          outData[i] = dataType.defaultValue;
        } else {
          final val = (this[i] as num).toDouble();
          acc = isProduct ? acc * val : acc + val;
          outData[i] = dataType.cast(acc);
        }
      }
    }
    return TypedSeries<T>(
      name: name,
      data: outData,
      dataType: dataType,
      mask: outMask,
    );
  }
}

/// Vectorized Kleene 3-valued boolean operations on [BoolSeries].
extension BoolSeriesExtension on BoolSeries {
  /// Element-wise Kleene logical AND (`false & null -> false`).
  BoolSeries operator &(BoolSeries other) {
    if (other.length != length) {
      throw ArgumentError(
        'BoolSeries lengths must match: $length vs ${other.length}',
      );
    }
    final outData = List<bool>.filled(length, false);
    ValidityMask? outMask;
    for (var i = 0; i < length; i++) {
      final aNull = isNull(i);
      final bNull = other.isNull(i);
      final aVal = !aNull && data[i];
      final bVal = !bNull && other.data[i];
      if ((!aNull && !aVal) || (!bNull && !bVal)) {
        outData[i] = false;
      } else if (!aNull && !bNull) {
        outData[i] = aVal && bVal;
      } else {
        outMask ??= ValidityMask(length);
        outMask.setNull(i);
      }
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }

  /// Element-wise Kleene logical OR (`true | null -> true`).
  BoolSeries operator |(BoolSeries other) {
    if (other.length != length) {
      throw ArgumentError(
        'BoolSeries lengths must match: $length vs ${other.length}',
      );
    }
    final outData = List<bool>.filled(length, false);
    ValidityMask? outMask;
    for (var i = 0; i < length; i++) {
      final aNull = isNull(i);
      final bNull = other.isNull(i);
      final aVal = !aNull && data[i];
      final bVal = !bNull && other.data[i];
      if ((!aNull && aVal) || (!bNull && bVal)) {
        outData[i] = true;
      } else if (!aNull && !bNull) {
        outData[i] = false;
      } else {
        outMask ??= ValidityMask(length);
        outMask.setNull(i);
      }
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }

  /// Element-wise Kleene logical negation (`~null -> null`).
  BoolSeries operator ~() {
    final outData = [for (var i = 0; i < length; i++) !data[i]];
    return BoolSeries(name: name, data: outData, mask: mask);
  }

  /// Element-wise equality comparison against a scalar [bool], [BoolSeries],
  /// or `null`.
  BoolSeries equalTo(Object? other) {
    if (other == null) {
      return _nullCheckBoolSeries(name: name, matchNull: true);
    }
    return _compareBool(other, expectEqual: true);
  }

  /// Element-wise inequality comparison against a scalar [bool], [BoolSeries],
  /// or `null`.
  BoolSeries notEqualTo(Object? other) {
    if (other == null) {
      return _nullCheckBoolSeries(name: name, matchNull: false);
    }
    return _compareBool(other, expectEqual: false);
  }

  BoolSeries _compareBool(Object other, {required bool expectEqual}) {
    final outData = List<bool>.filled(length, false);
    ValidityMask? outMask;
    if (other is bool) {
      for (var i = 0; i < length; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(length);
          outMask.setNull(i);
        } else {
          outData[i] = expectEqual ? (data[i] == other) : (data[i] != other);
        }
      }
    } else if (other is BoolSeries) {
      if (other.length != length) {
        throw ArgumentError(
          'BoolSeries lengths must match: $length vs ${other.length}',
        );
      }
      for (var i = 0; i < length; i++) {
        if (isNull(i) || other.isNull(i)) {
          outMask ??= ValidityMask(length);
          outMask.setNull(i);
        } else {
          outData[i] = expectEqual
              ? (data[i] == other.data[i])
              : (data[i] != other.data[i]);
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected bool or BoolSeries, got ${other.runtimeType}',
      );
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }
}

/// Vectorized text transformations and predicates on [ArrowStringSeries].
extension StringSeriesExtension on ArrowStringSeries {
  /// Converts all non-null strings to lowercase, preserving nulls.
  ArrowStringSeries toLowerCase() => _transformStrings((s) => s.toLowerCase());

  /// Converts all non-null strings to uppercase, preserving nulls.
  ArrowStringSeries toUpperCase() => _transformStrings((s) => s.toUpperCase());

  /// Trims leading and trailing whitespace on non-null strings, preserving
  /// nulls.
  ArrowStringSeries trim() => _transformStrings((s) => s.trim());

  /// Tests whether each non-null string matches [pattern].
  BoolSeries contains(Pattern pattern) =>
      _predicateStrings((s) => s.contains(pattern));

  /// Tests whether each non-null string starts with [prefix].
  BoolSeries startsWith(String prefix) =>
      _predicateStrings((s) => s.startsWith(prefix));

  /// Tests whether each non-null string ends with [suffix].
  BoolSeries endsWith(String suffix) =>
      _predicateStrings((s) => s.endsWith(suffix));

  /// Element-wise string equality against a scalar [String],
  /// [Series<String>], or `null`.
  BoolSeries equalTo(Object? other) {
    if (other == null) {
      return _nullCheckBoolSeries(name: name, matchNull: true);
    }
    return _compareStrings(other, expectEqual: true);
  }

  /// Element-wise string inequality against a scalar [String],
  /// [Series<String>], or `null`.
  BoolSeries notEqualTo(Object? other) {
    if (other == null) {
      return _nullCheckBoolSeries(name: name, matchNull: false);
    }
    return _compareStrings(other, expectEqual: false);
  }

  ArrowStringSeries _transformStrings(String Function(String s) transform) =>
      ArrowStringSeries.fromList(name, [
        for (var i = 0; i < length; i++)
          if (isNull(i)) null else transform(this[i]!),
      ]);

  BoolSeries _predicateStrings(bool Function(String s) predicate) {
    final outData = List<bool>.filled(length, false);
    ValidityMask? outMask;
    for (var i = 0; i < length; i++) {
      if (isNull(i)) {
        outMask ??= ValidityMask(length);
        outMask.setNull(i);
      } else {
        outData[i] = predicate(this[i]!);
      }
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }

  BoolSeries _compareStrings(Object other, {required bool expectEqual}) {
    final outData = List<bool>.filled(length, false);
    ValidityMask? outMask;
    if (other is String) {
      final targetBytes = utf8.encode(other);
      for (var i = 0; i < length; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(length);
          outMask.setNull(i);
        } else {
          final eq = _bytesEqual(getBytes(i), targetBytes);
          outData[i] = expectEqual ? eq : !eq;
        }
      }
    } else if (other is ArrowStringSeries) {
      if (other.length != length) {
        throw ArgumentError(
          'Series lengths must match: $length vs ${other.length}',
        );
      }
      for (var i = 0; i < length; i++) {
        if (isNull(i) || other.isNull(i)) {
          outMask ??= ValidityMask(length);
          outMask.setNull(i);
        } else {
          final eq = _bytesEqual(getBytes(i), other.getBytes(i));
          outData[i] = expectEqual ? eq : !eq;
        }
      }
    } else if (other is Series<String>) {
      if (other.length != length) {
        throw ArgumentError(
          'Series lengths must match: $length vs ${other.length}',
        );
      }
      for (var i = 0; i < length; i++) {
        if (isNull(i) || other.isNull(i)) {
          outMask ??= ValidityMask(length);
          outMask.setNull(i);
        } else {
          final eq = this[i] == other[i];
          outData[i] = expectEqual ? eq : !eq;
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected String or Series<String>, got ${other.runtimeType}',
      );
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }
}

extension on Series<Object?> {
  BoolSeries _nullCheckBoolSeries({
    required String name,
    required bool matchNull,
  }) => BoolSeries(
    name: name,
    data: [for (var i = 0; i < length; i++) isNull(i) == matchNull],
  );
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
