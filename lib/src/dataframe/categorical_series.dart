import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../type/data_type.dart';
import 'bitmask.dart';
import 'series.dart';
import 'string_series.dart';

/// Dictionary-encoded string [Series] mapping repeated category labels into
/// integer [codes] and unique [categories].
///
/// ```dart
/// final dept = CategoricalSeries.fromList('dept', ['Eng', 'Sales', 'Eng']);
/// print(dept.categories); // ['Eng', 'Sales']
/// print(dept.codes); // [0, 1, 0]
/// ```
final class CategoricalSeries extends Series<String> {
  /// Constructs a [CategoricalSeries] from unique [categories], integer
  /// [codes], and an optional null [mask].
  new({
    required this.name,
    required Iterable<String> categories,
    required this.codes,
    this.mask,
    this.ordered = false,
  }) : categories = List<String>.unmodifiable(categories),
       length = codes.length {
    final m = mask;
    if (m != null && m.length != codes.length) {
      throw ArgumentError(
        'ValidityMask length (${m.length}) must match codes length (${codes.length}).',
      );
    }
    for (var i = 0; i < length; i++) {
      if (!(mask?.isNull(i) ?? false) && codes[i] >= this.categories.length) {
        throw RangeError.index(
          codes[i],
          this.categories,
          'codes[$i]',
          null,
          this.categories.length,
        );
      }
    }
  }

  /// Dictionary-encodes [list] into a [CategoricalSeries].
  ///
  /// When [categories] is supplied, validates that all non-null elements belong
  /// to the given category vocabulary (and throws [ArgumentError] on duplicates
  /// or unknown values). Otherwise discovers distinct categories in order of
  /// first appearance.
  factory fromList(
    String name,
    Iterable<String?> list, {
    List<String>? categories,
    bool ordered = false,
  }) {
    final values = list is List<String?> ? list : list.toList(growable: false);
    final dict = <String>[];
    final dictIndex = <String, int>{};
    if (categories != null) {
      for (final cat in categories) {
        if (dictIndex.containsKey(cat)) {
          throw ArgumentError('Duplicate category "$cat" in dictionary.');
        }
        dictIndex[cat] = dict.length;
        dict.add(cat);
      }
    }

    final outCodes = Uint32List(values.length);
    ValidityMask? outMask;
    for (var i = 0; i < values.length; i++) {
      final val = values[i];
      if (val == null) {
        outMask ??= ValidityMask(values.length);
        outMask.setNull(i);
      } else {
        var code = dictIndex[val];
        if (code == null) {
          if (categories != null) {
            throw ArgumentError.value(
              val,
              'list[$i]',
              'Value "$val" is not present in categories $categories.',
            );
          }
          code = dict.length;
          dictIndex[val] = code;
          dict.add(val);
        }
        outCodes[i] = code;
      }
    }

    return CategoricalSeries(
      name: name,
      categories: dict,
      codes: outCodes,
      mask: outMask,
      ordered: ordered,
    );
  }

  @override
  final String name;

  /// Distinct category labels in dictionary code order.
  final List<String> categories;

  /// Integer codes indexing [categories] for each non-null row.
  final Uint32List codes;

  /// Optional validity bitmask tracking null entries.
  @override
  final ValidityMask? mask;

  /// Whether [categories] order defines semantic sorting/comparison ordering.
  final bool ordered;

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

  @override
  String? operator [](int index) =>
      isNull(index) ? null : categories[codes[index]];

  /// Expands this dictionary-encoded series into a [StringSeries].
  StringSeries toStringSeries() =>
      StringSeries.fromList(name, [for (var i = 0; i < length; i++) this[i]]);

  /// Element-wise equality against a scalar [String], [Series<String>], or
  /// `null`.
  BoolSeries equalTo(Object? other) {
    if (other == null) {
      return BoolSeries(
        name: name,
        data: [for (var i = 0; i < length; i++) isNull(i)],
      );
    }
    return _compare(other, expectEqual: true);
  }

  /// Element-wise inequality against a scalar [String], [Series<String>], or
  /// `null`.
  BoolSeries notEqualTo(Object? other) {
    if (other == null) {
      return BoolSeries(
        name: name,
        data: [for (var i = 0; i < length; i++) !isNull(i)],
      );
    }
    return _compare(other, expectEqual: false);
  }

  @override
  CategoricalSeries filter(BoolSeries condition) {
    if (condition.length != length) {
      throw ArgumentError(
        'Condition length (${condition.length}) must match series length ($length).',
      );
    }
    var count = 0;
    for (var i = 0; i < length; i++) {
      if (condition.isTrue(i)) count++;
    }
    final outCodes = Uint32List(count);
    ValidityMask? outMask;
    var outIdx = 0;
    for (var i = 0; i < length; i++) {
      if (condition.isTrue(i)) {
        outCodes[outIdx] = codes[i];
        if (isNull(i)) {
          outMask ??= ValidityMask(count);
          outMask.setNull(outIdx);
        }
        outIdx++;
      }
    }
    return CategoricalSeries(
      name: name,
      categories: categories,
      codes: outCodes,
      mask: outMask,
      ordered: ordered,
    );
  }

  @override
  CategoricalSeries slice(int start, int end) {
    final s = start.clamp(0, length);
    final e = end < s ? s : (end > length ? length : end);
    final outCodes = codes.sublist(s, e);
    final outMask = mask?.slice(s, e);
    return CategoricalSeries(
      name: name,
      categories: categories,
      codes: outCodes,
      mask: (outMask != null && outMask.nullCount > 0) ? outMask : null,
      ordered: ordered,
    );
  }

  @override
  CategoricalSeries permute(List<int> indices) {
    final count = indices.length;
    final outCodes = Uint32List(count);
    ValidityMask? outMask;
    for (var i = 0; i < count; i++) {
      final idx = indices[i];
      if (isNull(idx)) {
        outMask ??= ValidityMask(count);
        outMask.setNull(i);
      } else {
        outCodes[i] = codes[idx];
      }
    }
    return CategoricalSeries(
      name: name,
      categories: categories,
      codes: outCodes,
      mask: outMask,
      ordered: ordered,
    );
  }

  @internal
  @override
  CategoricalSeries? tryFillNull(Object value) =>
      value is String ? fillNull(value) : null;

  @override
  CategoricalSeries fillNull(String value) {
    if (!hasNulls) return this;
    final dict = List<String>.of(categories);
    var fillCode = dict.indexOf(value);
    if (fillCode < 0) {
      fillCode = dict.length;
      dict.add(value);
    }
    final outCodes = Uint32List.fromList(codes);
    final m = mask;
    if (m != null) {
      for (var i = 0; i < length; i++) {
        if (m.isNull(i)) {
          outCodes[i] = fillCode;
        }
      }
    }
    return CategoricalSeries(
      name: name,
      categories: dict,
      codes: outCodes,
      mask: null,
      ordered: ordered,
    );
  }

  @override
  Series<Object?> concat(Series<Object?> other) {
    if (other is CategoricalSeries) {
      final dict = List<String>.of(categories);
      final dictIndex = <String, int>{
        for (var i = 0; i < dict.length; i++) dict[i]: i,
      };
      final codeRemap = List<int>.generate(other.categories.length, (i) {
        final cat = other.categories[i];
        return dictIndex.putIfAbsent(cat, () {
          final idx = dict.length;
          dict.add(cat);
          return idx;
        });
      });
      final newLen = length + other.length;
      final outCodes = Uint32List(newLen);
      outCodes.setRange(0, length, codes);
      for (var i = 0; i < other.length; i++) {
        if (!other.isNull(i)) {
          outCodes[length + i] = codeRemap[other.codes[i]];
        }
      }
      final outMask = ValidityMask.concatMasks(
        mask,
        length,
        other.mask,
        other.length,
      );
      return CategoricalSeries(
        name: name,
        categories: dict,
        codes: outCodes,
        mask: outMask,
        ordered: ordered && other.ordered && categories == other.categories,
      );
    }
    if (other is StringSeries) {
      return toStringSeries().concat(other);
    }
    return super.concat(other);
  }

  @override
  CategoricalSeries sort({bool ascending = true, bool nullsLast = true}) {
    final indices = List<int>.generate(length, (i) => i);
    indices.sort((a, b) {
      final aNull = isNull(a);
      final bNull = isNull(b);
      if (aNull && bNull) return 0;
      if (aNull) return nullsLast ? 1 : -1;
      if (bNull) return nullsLast ? -1 : 1;
      final cmp = ordered
          ? codes[a].compareTo(codes[b])
          : categories[codes[a]].compareTo(categories[codes[b]]);
      return ascending ? cmp : -cmp;
    });
    return permute(indices);
  }

  @override
  CategoricalSeries rename(String newName) => CategoricalSeries(
    name: newName,
    categories: categories,
    codes: codes,
    mask: mask,
    ordered: ordered,
  );

  @override
  String? get min => _extremum(findMax: false);

  @override
  String? get max => _extremum(findMax: true);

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

  String? _extremum({required bool findMax}) {
    String? bestStr;
    var bestCode = -1;
    for (var i = 0; i < length; i++) {
      if (isNull(i)) continue;
      final code = codes[i];
      final val = categories[code];
      if (bestCode < 0) {
        bestCode = code;
        bestStr = val;
      } else {
        final cmp = ordered
            ? code.compareTo(bestCode)
            : val.compareTo(bestStr!);
        if (findMax ? cmp > 0 : cmp < 0) {
          bestCode = code;
          bestStr = val;
        }
      }
    }
    return bestStr;
  }

  BoolSeries _compare(Object other, {required bool expectEqual}) {
    final outData = List<bool>.filled(length, false);
    ValidityMask? outMask;
    if (other is String) {
      final targetCode = categories.indexOf(other);
      for (var i = 0; i < length; i++) {
        if (isNull(i)) {
          outMask ??= ValidityMask(length);
          outMask.setNull(i);
        } else {
          final eq = targetCode >= 0 && codes[i] == targetCode;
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
