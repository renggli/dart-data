import 'dart:convert' show utf8;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../type/data_type.dart';
import 'bitmask.dart';
import 'series.dart';

/// Apache Arrow-compliant string [Series] backed by a flat UTF-8 byte buffer
/// and offset table.
///
/// Conceptually, this stores text columns without allocating individual heap
/// `String` objects for each cell, minimizing garbage collection overhead on
/// millions of rows. Formally, it adheres to the Apache Arrow `utf8` layout
/// specification:
/// - A flat contiguous `Uint8List` buffer containing all concatenated UTF-8
///   string bytes.
/// - A contiguous `Uint32List` of `N + 1` byte offsets where row `i` spans
///   `[offsets[i], offsets[i + 1])`.
/// - An optional [ValidityMask] bitmask for tracking null values.
///
/// ```dart
/// final series = StringSeries.fromList('names', ['Alice', null, 'Bob']);
/// print(series[0]); // 'Alice'
/// print(series.isNull(1)); // true
/// final bytes = series.getBytes(2); // UTF-8 view of 'Bob'
/// ```
final class StringSeries extends Series<String> {
  /// Constructs a [StringSeries] from raw buffers.
  new({
    required this.name,
    required this.bytes,
    required this.offsets,
    this.mask,
  }) : length = offsets.length - 1 {
    if (offsets.isEmpty) {
      throw ArgumentError('Offsets buffer must contain at least 1 element.');
    }
    if (offsets[0] != 0) {
      throw ArgumentError('Offsets buffer must start at 0.');
    }
    if (offsets.last > bytes.length) {
      throw ArgumentError(
        'Last offset (${offsets.last}) exceeds bytes buffer length (${bytes.length}).',
      );
    }
    for (var i = 0; i < offsets.length - 1; i++) {
      if (offsets[i] > offsets[i + 1]) {
        throw ArgumentError(
          'Offsets buffer must be monotonically non-decreasing (offsets[$i] = ${offsets[i]} > offsets[${i + 1}] = ${offsets[i + 1]}).',
        );
      }
    }
    final m = mask;
    if (m != null && m.length != offsets.length - 1) {
      throw ArgumentError(
        'ValidityMask length (${m.length}) must match series length (${offsets.length - 1}).',
      );
    }
  }

  /// Constructs a [StringSeries] from an iterable of nullable strings.
  factory fromList(String name, Iterable<String?> list) {
    final strList = list is List<String?> ? list : list.toList(growable: false);
    final count = strList.length;
    final builder = BytesBuilder(copy: false);
    final outOffsets = Uint32List(count + 1);
    var currentOffset = 0;
    outOffsets[0] = 0;
    ValidityMask? validity;

    for (var i = 0; i < count; i++) {
      final s = strList[i];
      if (s == null) {
        validity ??= ValidityMask(count);
        validity.setNull(i);
      } else {
        final encoded = utf8.encode(s);
        builder.add(encoded);
        currentOffset += encoded.length;
      }
      outOffsets[i + 1] = currentOffset;
    }

    return StringSeries(
      name: name,
      bytes: builder.takeBytes(),
      offsets: outOffsets,
      mask: validity,
    );
  }

  @override
  final String name;

  /// Flat UTF-8 bytes for all string values.
  final Uint8List bytes;

  /// Byte offsets into [bytes] for each row index.
  final Uint32List offsets;

  /// Optional validity mask for null values.
  @override
  final ValidityMask? mask;

  @override
  final int length;

  @override
  DataType<String> get type => DataType.string;

  @override
  int get nullCount => mask?.nullCount ?? 0;

  @override
  bool isNull(int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    return mask?.isNull(index) ?? false;
  }

  /// Returns the raw UTF-8 byte view of the string at [index] without
  /// allocating a `String` instance.
  ///
  /// Returns an empty view if the entry is null or empty.
  Uint8List getBytes(int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    if (isNull(index)) {
      return Uint8List(0);
    }
    final start = offsets[index];
    final end = offsets[index + 1];
    if (start >= end) return Uint8List(0);
    return Uint8List.sublistView(bytes, start, end);
  }

  @override
  String? operator [](int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    if (isNull(index)) return null;
    final start = offsets[index];
    final end = offsets[index + 1];
    if (start >= end) return '';
    return utf8.decode(Uint8List.sublistView(bytes, start, end));
  }

  @override
  Series<String> filter(BoolSeries condition) {
    if (condition.length != length) {
      throw ArgumentError(
        'Condition length (${condition.length}) must match series length ($length).',
      );
    }
    final noNulls = !hasNulls;
    final condNoNulls = !condition.hasNulls;
    final condData = condition.data;
    var matchCount = 0;
    var filteredBytesTotal = 0;
    if (noNulls && condNoNulls) {
      for (var i = 0; i < length; i++) {
        if (condData[i]) {
          matchCount++;
          filteredBytesTotal += offsets[i + 1] - offsets[i];
        }
      }
    } else {
      for (var i = 0; i < length; i++) {
        if (condition.isTrue(i)) {
          matchCount++;
          if (!isNull(i)) {
            filteredBytesTotal += offsets[i + 1] - offsets[i];
          }
        }
      }
    }

    final newBytes = Uint8List(filteredBytesTotal);
    final newOffsets = Uint32List(matchCount + 1);
    ValidityMask? newMask;
    var currentByte = 0;
    var currentIdx = 0;
    newOffsets[0] = 0;

    if (noNulls && condNoNulls) {
      for (var i = 0; i < length; i++) {
        if (condData[i]) {
          final s = offsets[i];
          final e = offsets[i + 1];
          final len = e - s;
          if (len > 0) {
            newBytes.setRange(currentByte, currentByte + len, bytes, s);
            currentByte += len;
          }
          currentIdx++;
          newOffsets[currentIdx] = currentByte;
        }
      }
    } else {
      for (var i = 0; i < length; i++) {
        if (condition.isTrue(i)) {
          if (isNull(i)) {
            newMask ??= ValidityMask(matchCount);
            newMask.setNull(currentIdx);
          } else {
            final s = offsets[i];
            final e = offsets[i + 1];
            final len = e - s;
            if (len > 0) {
              newBytes.setRange(currentByte, currentByte + len, bytes, s);
              currentByte += len;
            }
          }
          currentIdx++;
          newOffsets[currentIdx] = currentByte;
        }
      }
    }

    return StringSeries(
      name: name,
      bytes: newBytes,
      offsets: newOffsets,
      mask: newMask,
    );
  }

  @override
  Series<String> slice(int start, int end) {
    final s = math.max(0, start);
    final e = math.min(length, end);
    if (s >= e) {
      return StringSeries(
        name: name,
        bytes: Uint8List(0),
        offsets: Uint32List.fromList([0]),
      );
    }
    final count = e - s;
    final byteStart = offsets[s];
    final byteEnd = offsets[e];
    final newBytes = bytes.sublist(byteStart, byteEnd);
    final newOffsets = Uint32List(count + 1);
    for (var i = 0; i <= count; i++) {
      newOffsets[i] = offsets[s + i] - byteStart;
    }
    final newMask = mask?.slice(s, e);
    return StringSeries(
      name: name,
      bytes: newBytes,
      offsets: newOffsets,
      mask: (newMask != null && newMask.nullCount > 0) ? newMask : null,
    );
  }

  @override
  Series<String> permute(List<int> indices) {
    final count = indices.length;
    if (!hasNulls) {
      var totalBytes = 0;
      if (indices is Int32List) {
        for (var i = 0; i < count; i++) {
          final oldIdx = indices[i];
          totalBytes += offsets[oldIdx + 1] - offsets[oldIdx];
        }
      } else {
        for (var i = 0; i < count; i++) {
          final oldIdx = indices[i];
          totalBytes += offsets[oldIdx + 1] - offsets[oldIdx];
        }
      }
      final newBytes = Uint8List(totalBytes);
      final newOffsets = Uint32List(count + 1);
      var curOffset = 0;
      if (indices is Int32List) {
        for (var i = 0; i < count; i++) {
          newOffsets[i] = curOffset;
          final oldIdx = indices[i];
          final start = offsets[oldIdx];
          final len = offsets[oldIdx + 1] - start;
          if (len > 0) {
            newBytes.setRange(curOffset, curOffset + len, bytes, start);
            curOffset += len;
          }
        }
      } else {
        for (var i = 0; i < count; i++) {
          newOffsets[i] = curOffset;
          final oldIdx = indices[i];
          final start = offsets[oldIdx];
          final len = offsets[oldIdx + 1] - start;
          if (len > 0) {
            newBytes.setRange(curOffset, curOffset + len, bytes, start);
            curOffset += len;
          }
        }
      }
      newOffsets[count] = curOffset;
      return StringSeries(name: name, bytes: newBytes, offsets: newOffsets);
    }

    var totalBytes = 0;
    ValidityMask? newMask;
    for (var i = 0; i < count; i++) {
      final oldIdx = indices[i];
      if (isNull(oldIdx)) {
        newMask ??= ValidityMask(count);
        newMask.setNull(i);
      } else {
        totalBytes += offsets[oldIdx + 1] - offsets[oldIdx];
      }
    }

    final newBytes = Uint8List(totalBytes);
    final newOffsets = Uint32List(count + 1);
    var curOffset = 0;
    for (var i = 0; i < count; i++) {
      newOffsets[i] = curOffset;
      final oldIdx = indices[i];
      if (!isNull(oldIdx)) {
        final start = offsets[oldIdx];
        final end = offsets[oldIdx + 1];
        final len = end - start;
        if (len > 0) {
          newBytes.setRange(curOffset, curOffset + len, bytes, start);
          curOffset += len;
        }
      }
    }
    newOffsets[count] = curOffset;

    return StringSeries(
      name: name,
      bytes: newBytes,
      offsets: newOffsets,
      mask: newMask,
    );
  }

  @override
  Series<Object?> concat(Series<Object?> other) {
    if (other is StringSeries) {
      final newLen = length + other.length;
      final usedBytesA = offsets[length];
      final usedBytesB = other.offsets[other.length];
      final totalBytes = usedBytesA + usedBytesB;
      final newBytes = Uint8List(totalBytes);
      if (usedBytesA > 0) {
        newBytes.setRange(0, usedBytesA, bytes, 0);
      }
      if (usedBytesB > 0) {
        newBytes.setRange(usedBytesA, totalBytes, other.bytes, 0);
      }

      final newOffsets = Uint32List(newLen + 1);
      newOffsets.setRange(0, length + 1, offsets);
      for (var i = 1; i <= other.length; i++) {
        newOffsets[length + i] = usedBytesA + other.offsets[i];
      }

      final newMask = ValidityMask.concatMasks(
        mask,
        length,
        other.mask,
        other.length,
      );
      return StringSeries(
        name: name,
        bytes: newBytes,
        offsets: newOffsets,
        mask: newMask,
      );
    }
    return super.concat(other);
  }

  @internal
  @override
  StringSeries? tryFillNull(Object value) =>
      value is String ? fillNull(value) : null;

  @override
  StringSeries fillNull(String value) {
    if (!hasNulls) return this;
    final builder = BytesBuilder(copy: false);
    final outOffsets = Uint32List(length + 1);
    final valBytes = utf8.encode(value);
    var currentOffset = 0;
    outOffsets[0] = 0;
    for (var i = 0; i < length; i++) {
      if (isNull(i)) {
        builder.add(valBytes);
        currentOffset += valBytes.length;
      } else {
        final b = getBytes(i);
        builder.add(b);
        currentOffset += b.length;
      }
      outOffsets[i + 1] = currentOffset;
    }
    return StringSeries(
      name: name,
      bytes: builder.takeBytes(),
      offsets: outOffsets,
      mask: null,
    );
  }

  /// Sorts elements using unsigned UTF-8 byte-order comparison.
  @override
  Series<String> sort({bool ascending = true, bool nullsLast = true}) {
    final indices = List<int>.generate(length, (i) => i);
    indices.sort((a, b) {
      final aNull = isNull(a);
      final bNull = isNull(b);
      if (aNull && bNull) return 0;
      if (aNull) return nullsLast ? 1 : -1;
      if (bNull) return nullsLast ? -1 : 1;

      final cmp = _compareBytes(
        bytes,
        offsets[a],
        offsets[a + 1],
        offsets[b],
        offsets[b + 1],
      );
      return ascending ? cmp : -cmp;
    });

    return permute(indices);
  }

  @override
  Series<String> rename(String newName) =>
      StringSeries(name: newName, bytes: bytes, offsets: offsets, mask: mask);

  /// Minimum string value using unsigned UTF-8 byte-order comparison, ignoring nulls.
  @override
  String? get min {
    int? bestIdx;
    for (var i = 0; i < length; i++) {
      if (!isNull(i)) {
        if (bestIdx == null) {
          bestIdx = i;
        } else {
          final s = offsets[i];
          final e = offsets[i + 1];
          final bestS = offsets[bestIdx];
          final bestE = offsets[bestIdx + 1];
          if (_compareBytes(bytes, s, e, bestS, bestE) < 0) {
            bestIdx = i;
          }
        }
      }
    }
    return bestIdx == null ? null : this[bestIdx];
  }

  /// Maximum string value using unsigned UTF-8 byte-order comparison, ignoring nulls.
  @override
  String? get max {
    int? bestIdx;
    for (var i = 0; i < length; i++) {
      if (!isNull(i)) {
        if (bestIdx == null) {
          bestIdx = i;
        } else {
          final s = offsets[i];
          final e = offsets[i + 1];
          final bestS = offsets[bestIdx];
          final bestE = offsets[bestIdx + 1];
          if (_compareBytes(bytes, s, e, bestS, bestE) > 0) {
            bestIdx = i;
          }
        }
      }
    }
    return bestIdx == null ? null : this[bestIdx];
  }

  @override
  num? get sum => null;

  @override
  double? get mean => null;

  @override
  double? variance({bool population = false}) => null;

  @override
  double? standardDeviation({bool population = false}) => null;

  @override
  double? get median => null;

  @override
  double? quantile(double p) => null;

  static int _compareBytes(
    Uint8List bytes,
    int startA,
    int endA,
    int startB,
    int endB,
  ) {
    final lenA = endA - startA;
    final lenB = endB - startB;
    final minLen = lenA < lenB ? lenA : lenB;
    for (var k = 0; k < minLen; k++) {
      final byteA = bytes[startA + k];
      final byteB = bytes[startB + k];
      if (byteA != byteB) return byteA.compareTo(byteB);
    }
    return lenA.compareTo(lenB);
  }
}
