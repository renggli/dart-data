import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../type/data_type.dart';
import 'bitmask.dart';
import 'series.dart';

/// Base columnar series storing 64-bit microsecond temporal values alongside an
/// optional [ValidityMask].
abstract base class _MicrosTemporalSeries<T extends Comparable<Object>>
    extends Series<T> {
  new({required this.name, required this.microseconds, this.mask})
    : length = microseconds.length {
    final m = mask;
    if (m != null && m.length != microseconds.length) {
      throw ArgumentError(
        'ValidityMask length (${m.length}) must match microseconds length (${microseconds.length}).',
      );
    }
  }

  /// Column name.
  @override
  final String name;

  /// Underlying signed 64-bit microsecond storage buffer.
  final List<int> microseconds;

  /// Optional validity bitmask tracking null entries.
  @override
  final ValidityMask? mask;

  /// Number of elements in this series.
  @override
  final int length;

  /// Number of null entries in this series.
  @override
  int get nullCount => mask?.nullCount ?? 0;

  /// Returns `true` if the element at [index] is null.
  @override
  bool isNull(int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    return mask?.isNull(index) ?? false;
  }

  /// Returns the decoded temporal value at [index], or `null` if missing.
  @override
  T? operator [](int index) =>
      isNull(index) ? null : _decodeMicros(microseconds[index]);

  /// Minimum non-null value in this series, or `null` if none exist.
  @override
  T? get min {
    var best = 0;
    var found = false;
    for (var i = 0; i < length; i++) {
      if (isNull(i)) continue;
      final val = microseconds[i];
      if (!found || val < best) {
        best = val;
        found = true;
      }
    }
    return found ? _decodeMicros(best) : null;
  }

  /// Maximum non-null value in this series, or `null` if none exist.
  @override
  T? get max {
    var best = 0;
    var found = false;
    for (var i = 0; i < length; i++) {
      if (isNull(i)) continue;
      final val = microseconds[i];
      if (!found || val > best) {
        best = val;
        found = true;
      }
    }
    return found ? _decodeMicros(best) : null;
  }

  /// Returns `null` because temporal series do not define a numeric sum.
  @override
  num? get sum => null;

  /// Returns `null` because temporal series do not define a numeric mean.
  @override
  double? get mean => null;

  /// Returns `null` because temporal series do not define a numeric variance.
  @override
  double? variance({bool population = false}) => null;

  /// Returns `null` because temporal series do not define a numeric standard
  /// deviation.
  @override
  double? standardDeviation({bool population = false}) => null;

  /// Returns `null` because temporal series do not define a numeric median.
  @override
  double? get median => null;

  /// Returns `null` because temporal series do not define numeric quantiles.
  @override
  double? quantile(double p) => null;

  /// Filters this series according to the boolean [condition] mask.
  @override
  Series<T> filter(BoolSeries condition) {
    if (condition.length != length) {
      throw ArgumentError(
        'Condition length (${condition.length}) must match series length ($length).',
      );
    }
    var count = 0;
    for (var i = 0; i < length; i++) {
      if (condition.isTrue(i)) count++;
    }
    final outMicros = DataType.int64.emptyList(count);
    ValidityMask? outMask;
    var outIdx = 0;
    for (var i = 0; i < length; i++) {
      if (condition.isTrue(i)) {
        outMicros[outIdx] = microseconds[i];
        if (isNull(i)) {
          outMask ??= ValidityMask(count);
          outMask.setNull(outIdx);
        }
        outIdx++;
      }
    }
    return _withBuffers(name: name, microseconds: outMicros, mask: outMask);
  }

  /// Returns a sub-series spanning indices `[start, end)`.
  @override
  Series<T> slice(int start, int end) {
    final s = math.max(0, start);
    final e = math.min(length, math.max(s, end));
    final count = e - s;
    final outMicros = DataType.int64.emptyList(count);
    if (count > 0) {
      outMicros.setRange(0, count, microseconds, s);
    }
    final outMask = mask?.slice(s, e);
    return _withBuffers(
      name: name,
      microseconds: outMicros,
      mask: (outMask != null && outMask.nullCount > 0) ? outMask : null,
    );
  }

  /// Reorders elements according to the given [indices].
  @override
  Series<T> permute(List<int> indices) {
    final count = indices.length;
    final outMicros = DataType.int64.emptyList(count);
    ValidityMask? outMask;
    for (var i = 0; i < count; i++) {
      final idx = indices[i];
      if (isNull(idx)) {
        outMask ??= ValidityMask(count);
        outMask.setNull(i);
      } else {
        outMicros[i] = microseconds[idx];
      }
    }
    return _withBuffers(name: name, microseconds: outMicros, mask: outMask);
  }

  /// Returns a new series with null entries replaced by [value].
  @override
  Series<T> fillNull(T value) {
    if (!hasNulls) return this;
    final fillMicros = _encodeMicros(value);
    final outMicros = DataType.int64.emptyList(length)
      ..setRange(0, length, microseconds);
    final m = mask;
    if (m != null) {
      for (var i = 0; i < length; i++) {
        if (m.isNull(i)) {
          outMicros[i] = fillMicros;
        }
      }
    }
    return _withBuffers(name: name, microseconds: outMicros, mask: null);
  }

  /// Returns a sorted copy of this series.
  @override
  Series<T> sort({bool ascending = true, bool nullsLast = true}) {
    final indices = List<int>.generate(length, (i) => i);
    indices.sort((a, b) {
      final aNull = isNull(a);
      final bNull = isNull(b);
      if (aNull && bNull) return 0;
      if (aNull) return nullsLast ? 1 : -1;
      if (bNull) return nullsLast ? -1 : 1;
      final cmp = microseconds[a].compareTo(microseconds[b]);
      return ascending ? cmp : -cmp;
    });
    return permute(indices);
  }

  /// Returns a view of this series with [newName].
  @override
  Series<T> rename(String newName) =>
      _withBuffers(name: newName, microseconds: microseconds, mask: mask);

  T _decodeMicros(int micros);

  int _encodeMicros(T value);

  Series<T> _withBuffers({
    required String name,
    required List<int> microseconds,
    required ValidityMask? mask,
  });
}

/// Columnar series of UTC [DateTime] values stored as 64-bit epoch
/// microseconds.
///
/// Input timestamps are normalized to UTC and stored in a compact microsecond
/// buffer with an optional [ValidityMask] bitmask for nulls.
final class DateTimeSeries extends _MicrosTemporalSeries<DateTime> {
  /// Constructs a [DateTimeSeries] from raw epoch [microseconds] storage.
  new({required super.name, required super.microseconds, super.mask});

  /// Constructs a [DateTimeSeries] from nullable [DateTime] values.
  factory fromList(String name, Iterable<DateTime?> list) {
    final values = list is List<DateTime?>
        ? list
        : list.toList(growable: false);
    final len = values.length;
    final micros = DataType.int64.emptyList(len);
    ValidityMask? validity;
    for (var i = 0; i < len; i++) {
      final dt = values[i];
      if (dt == null) {
        validity ??= ValidityMask(len);
        validity.setNull(i);
      } else {
        micros[i] = dt.toUtc().microsecondsSinceEpoch;
      }
    }
    return DateTimeSeries(name: name, microseconds: micros, mask: validity);
  }

  @override
  DataType<DateTime> get type => DataType.dateTime;

  @internal
  @override
  DateTimeSeries? tryFillNull(Object value) =>
      value is DateTime ? fillNull(value) as DateTimeSeries : null;

  @override
  Series<Object?> concat(Series<Object?> other) {
    if (other is DateTimeSeries) {
      final newLen = length + other.length;
      final outMicros = DataType.int64.emptyList(newLen)
        ..setRange(0, length, microseconds)
        ..setRange(length, newLen, other.microseconds);
      final outMask = ValidityMask.concatMasks(
        mask,
        length,
        other.mask,
        other.length,
      );
      return DateTimeSeries(name: name, microseconds: outMicros, mask: outMask);
    }
    return super.concat(other);
  }

  @override
  DateTime _decodeMicros(int micros) =>
      DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true);

  @override
  int _encodeMicros(DateTime value) => value.toUtc().microsecondsSinceEpoch;

  @override
  DateTimeSeries _withBuffers({
    required String name,
    required List<int> microseconds,
    required ValidityMask? mask,
  }) => DateTimeSeries(name: name, microseconds: microseconds, mask: mask);
}

/// Columnar series of [Duration] values stored as 64-bit microsecond integers.
final class DurationSeries extends _MicrosTemporalSeries<Duration> {
  /// Constructs a [DurationSeries] from raw [microseconds] storage.
  new({required super.name, required super.microseconds, super.mask});

  /// Constructs a [DurationSeries] from nullable [Duration] values.
  factory fromList(String name, Iterable<Duration?> list) {
    final values = list is List<Duration?>
        ? list
        : list.toList(growable: false);
    final len = values.length;
    final micros = DataType.int64.emptyList(len);
    ValidityMask? validity;
    for (var i = 0; i < len; i++) {
      final d = values[i];
      if (d == null) {
        validity ??= ValidityMask(len);
        validity.setNull(i);
      } else {
        micros[i] = d.inMicroseconds;
      }
    }
    return DurationSeries(name: name, microseconds: micros, mask: validity);
  }

  @override
  DataType<Duration> get type => DataType.duration;

  /// Total duration across non-null entries, or `null` if all entries are null.
  Duration? get totalDuration {
    var total = 0;
    var hasValid = false;
    for (var i = 0; i < length; i++) {
      if (!isNull(i)) {
        total += microseconds[i];
        hasValid = true;
      }
    }
    return hasValid ? Duration(microseconds: total) : null;
  }

  @internal
  @override
  DurationSeries? tryFillNull(Object value) =>
      value is Duration ? fillNull(value) as DurationSeries : null;

  @override
  Series<Object?> concat(Series<Object?> other) {
    if (other is DurationSeries) {
      final newLen = length + other.length;
      final outMicros = DataType.int64.emptyList(newLen)
        ..setRange(0, length, microseconds)
        ..setRange(length, newLen, other.microseconds);
      final outMask = ValidityMask.concatMasks(
        mask,
        length,
        other.mask,
        other.length,
      );
      return DurationSeries(name: name, microseconds: outMicros, mask: outMask);
    }
    return super.concat(other);
  }

  @override
  Duration _decodeMicros(int micros) => Duration(microseconds: micros);

  @override
  int _encodeMicros(Duration value) => value.inMicroseconds;

  @override
  DurationSeries _withBuffers({
    required String name,
    required List<int> microseconds,
    required ValidityMask? mask,
  }) => DurationSeries(name: name, microseconds: microseconds, mask: mask);
}

/// Vectorized temporal component accessors, comparisons, and arithmetic on
/// [Series<DateTime>].
extension DateTimeSeriesExtension on Series<DateTime> {
  /// Year component (`int32`) of each UTC timestamp, preserving nulls.
  TypedSeries<int> get year => _extractField((dt) => dt.year);

  /// Month component (`1..12`, `int32`) of each UTC timestamp, preserving nulls.
  TypedSeries<int> get month => _extractField((dt) => dt.month);

  /// Day of month (`1..31`, `int32`) of each UTC timestamp, preserving nulls.
  TypedSeries<int> get day => _extractField((dt) => dt.day);

  /// Hour component (`0..23`, `int32`) of each UTC timestamp, preserving nulls.
  TypedSeries<int> get hour => _extractField((dt) => dt.hour);

  /// Minute component (`0..59`, `int32`) of each UTC timestamp, preserving nulls.
  TypedSeries<int> get minute => _extractField((dt) => dt.minute);

  /// Second component (`0..59`, `int32`) of each UTC timestamp, preserving nulls.
  TypedSeries<int> get second => _extractField((dt) => dt.second);

  /// Day of week (`DateTime.monday..DateTime.sunday`, `int32`) of each UTC
  /// timestamp, preserving nulls.
  TypedSeries<int> get weekday => _extractField((dt) => dt.weekday);

  /// Element-wise strictly before comparison returning a [BoolSeries].
  BoolSeries operator <(Object other) => _compare(other, (a, b) => a < b);

  /// Element-wise at-or-before comparison returning a [BoolSeries].
  BoolSeries operator <=(Object other) => _compare(other, (a, b) => a <= b);

  /// Element-wise strictly after comparison returning a [BoolSeries].
  BoolSeries operator >(Object other) => _compare(other, (a, b) => a > b);

  /// Element-wise at-or-after comparison returning a [BoolSeries].
  BoolSeries operator >=(Object other) => _compare(other, (a, b) => a >= b);

  /// Element-wise equality comparison against [DateTime], [Series<DateTime>],
  /// or `null`.
  BoolSeries equalTo(Object? other) {
    if (other == null) {
      return BoolSeries(
        name: name,
        data: [for (var i = 0; i < length; i++) isNull(i)],
      );
    }
    return _compare(other, (a, b) => a == b);
  }

  /// Element-wise inequality comparison against [DateTime], [Series<DateTime>],
  /// or `null`.
  BoolSeries notEqualTo(Object? other) {
    if (other == null) {
      return BoolSeries(
        name: name,
        data: [for (var i = 0; i < length; i++) !isNull(i)],
      );
    }
    return _compare(other, (a, b) => a != b);
  }

  /// Element-wise timestamp difference `this - other` returning a
  /// [DurationSeries].
  ///
  /// Accepts a scalar [DateTime] or aligned [Series<DateTime>].
  DurationSeries operator -(Object other) {
    final len = length;
    final outMicros = DataType.int64.emptyList(len);
    ValidityMask? outMask;
    if (other is DateTime) {
      final rhsMicros = other.toUtc().microsecondsSinceEpoch;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outMicros[i] = _microsAt(i) - rhsMicros;
        }
      }
    } else if (other is Series<DateTime>) {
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
          outMicros[i] = _microsAt(i) - other._microsAt(i);
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected DateTime or Series<DateTime>, got ${other.runtimeType}',
      );
    }
    return DurationSeries(name: name, microseconds: outMicros, mask: outMask);
  }

  /// Shifts timestamps forward by a scalar [Duration] or aligned
  /// [Series<Duration>].
  DateTimeSeries operator +(Object other) {
    final len = length;
    final outMicros = DataType.int64.emptyList(len);
    ValidityMask? outMask;
    if (other is Duration) {
      final delta = other.inMicroseconds;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outMicros[i] = _microsAt(i) + delta;
        }
      }
    } else if (other is Series<Duration>) {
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
          outMicros[i] = _microsAt(i) + other._durationMicrosAt(i);
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected Duration or Series<Duration>, got ${other.runtimeType}',
      );
    }
    return DateTimeSeries(name: name, microseconds: outMicros, mask: outMask);
  }

  int _microsAt(int index) => this is DateTimeSeries
      ? (this as DateTimeSeries).microseconds[index]
      : this[index]!.toUtc().microsecondsSinceEpoch;

  TypedSeries<int> _extractField(int Function(DateTime dt) extractor) {
    final len = length;
    final outData = DataType.int32.newList(len);
    ValidityMask? outMask;
    for (var i = 0; i < len; i++) {
      if (isNull(i)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        outData[i] = extractor(this[i]!.toUtc());
      }
    }
    return TypedSeries<int>(
      name: name,
      data: outData,
      type: DataType.int32,
      mask: outMask,
    );
  }

  BoolSeries _compare(Object other, bool Function(int a, int b) cmp) {
    final len = length;
    final outData = List<bool>.filled(len, false);
    ValidityMask? outMask;
    if (other is DateTime) {
      final rhs = other.toUtc().microsecondsSinceEpoch;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outData[i] = cmp(_microsAt(i), rhs);
        }
      }
    } else if (other is Series<DateTime>) {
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
          outData[i] = cmp(_microsAt(i), other._microsAt(i));
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected DateTime or Series<DateTime>, got ${other.runtimeType}',
      );
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }
}

/// Vectorized unit conversion, comparison, and arithmetic helpers on
/// [Series<Duration>].
extension DurationSeriesExtension on Series<Duration> {
  /// Duration expressed in whole microseconds (`int64`), preserving nulls.
  TypedSeries<int> get inMicroseconds {
    final len = length;
    final outData = DataType.int64.newList(len);
    ValidityMask? outMask;
    for (var i = 0; i < len; i++) {
      if (isNull(i)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        outData[i] = _durationMicrosAt(i);
      }
    }
    return TypedSeries<int>(
      name: name,
      data: outData,
      type: DataType.int64,
      mask: outMask,
    );
  }

  /// Duration expressed in fractional milliseconds (`float64`), preserving
  /// nulls.
  TypedSeries<double> get inMilliseconds =>
      _scaleToDouble(Duration.microsecondsPerMillisecond);

  /// Duration expressed in fractional seconds (`float64`), preserving nulls.
  TypedSeries<double> get inSeconds =>
      _scaleToDouble(Duration.microsecondsPerSecond);

  /// Element-wise strictly shorter comparison returning a [BoolSeries].
  BoolSeries operator <(Object other) => _compare(other, (a, b) => a < b);

  /// Element-wise shorter-or-equal comparison returning a [BoolSeries].
  BoolSeries operator <=(Object other) => _compare(other, (a, b) => a <= b);

  /// Element-wise strictly longer comparison returning a [BoolSeries].
  BoolSeries operator >(Object other) => _compare(other, (a, b) => a > b);

  /// Element-wise longer-or-equal comparison returning a [BoolSeries].
  BoolSeries operator >=(Object other) => _compare(other, (a, b) => a >= b);

  /// Element-wise equality comparison against [Duration], [Series<Duration>],
  /// or `null`.
  BoolSeries equalTo(Object? other) {
    if (other == null) {
      return BoolSeries(
        name: name,
        data: [for (var i = 0; i < length; i++) isNull(i)],
      );
    }
    return _compare(other, (a, b) => a == b);
  }

  /// Element-wise inequality comparison against [Duration],
  /// [Series<Duration>], or `null`.
  BoolSeries notEqualTo(Object? other) {
    if (other == null) {
      return BoolSeries(
        name: name,
        data: [for (var i = 0; i < length; i++) !isNull(i)],
      );
    }
    return _compare(other, (a, b) => a != b);
  }

  /// Element-wise addition with a scalar [Duration] or aligned
  /// [Series<Duration>].
  DurationSeries operator +(Object other) =>
      _arithmetic(other, (a, b) => a + b);

  /// Element-wise subtraction with a scalar [Duration] or aligned
  /// [Series<Duration>].
  DurationSeries operator -(Object other) =>
      _arithmetic(other, (a, b) => a - b);

  /// Element-wise scalar scaling by [factor].
  DurationSeries operator *(num factor) {
    final len = length;
    final outMicros = DataType.int64.emptyList(len);
    ValidityMask? outMask;
    for (var i = 0; i < len; i++) {
      if (isNull(i)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        outMicros[i] = (_durationMicrosAt(i) * factor).round();
      }
    }
    return DurationSeries(name: name, microseconds: outMicros, mask: outMask);
  }

  int _durationMicrosAt(int index) => this is DurationSeries
      ? (this as DurationSeries).microseconds[index]
      : this[index]!.inMicroseconds;

  TypedSeries<double> _scaleToDouble(int microsPerUnit) {
    final len = length;
    final outData = DataType.float64.newList(len);
    ValidityMask? outMask;
    for (var i = 0; i < len; i++) {
      if (isNull(i)) {
        outMask ??= ValidityMask(len);
        outMask.setNull(i);
      } else {
        outData[i] = _durationMicrosAt(i) / microsPerUnit;
      }
    }
    return TypedSeries<double>(
      name: name,
      data: outData,
      type: DataType.float64,
      mask: outMask,
    );
  }

  DurationSeries _arithmetic(Object other, int Function(int a, int b) op) {
    final len = length;
    final outMicros = DataType.int64.emptyList(len);
    ValidityMask? outMask;
    if (other is Duration) {
      final rhs = other.inMicroseconds;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outMicros[i] = op(_durationMicrosAt(i), rhs);
        }
      }
    } else if (other is Series<Duration>) {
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
          outMicros[i] = op(_durationMicrosAt(i), other._durationMicrosAt(i));
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected Duration or Series<Duration>, got ${other.runtimeType}',
      );
    }
    return DurationSeries(name: name, microseconds: outMicros, mask: outMask);
  }

  BoolSeries _compare(Object other, bool Function(int a, int b) cmp) {
    final len = length;
    final outData = List<bool>.filled(len, false);
    ValidityMask? outMask;
    if (other is Duration) {
      final rhs = other.inMicroseconds;
      for (var i = 0; i < len; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(len);
          outMask.setNull(i);
        } else {
          outData[i] = cmp(_durationMicrosAt(i), rhs);
        }
      }
    } else if (other is Series<Duration>) {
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
          outData[i] = cmp(_durationMicrosAt(i), other._durationMicrosAt(i));
        }
      }
    } else {
      throw ArgumentError.value(
        other,
        'other',
        'Expected Duration or Series<Duration>, got ${other.runtimeType}',
      );
    }
    return BoolSeries(name: name, data: outData, mask: outMask);
  }
}
