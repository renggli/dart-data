import 'dart:collection';

import 'package:meta/meta.dart';

import '../type/data_type.dart';
import 'bitmask.dart';
import 'dataframe.dart';
import 'series.dart';
import 'tuple_key.dart';

/// Columnar composite [Series] storing fixed-schema records as named child
/// [Series] alongside a row-level [ValidityMask].
///
/// Matches the Apache Arrow `Struct` columnar layout: each field is stored
/// contiguously in its own typed child [Series], while [mask] tracks whether
/// an entire struct entry at row `i` is `null` independently of individual
/// child field nulls.
///
/// ```dart
/// final point = StructSeries(
///   name: 'point',
///   fields: [
///     Series<double>.fromList('x', [1.0, 2.0, 3.0]),
///     Series<double>.fromList('y', [4.0, 5.0, 6.0]),
///   ],
/// );
/// print(point[0]); // {x: 1.0, y: 4.0}
/// print(point.field('x').toList()); // [1.0, 2.0, 3.0]
/// ```
final class StructSeries extends Series<Map<String, Object?>> {
  /// Constructs a [StructSeries] from named child [fields] of equal length and
  /// an optional struct-level null [mask].
  ///
  /// Throws [ArgumentError] if field names are duplicated, child field lengths
  /// differ, or [mask] length does not match the series length.
  new({
    required this.name,
    required Iterable<Series<Object?>> fields,
    this.mask,
  }) : fields = List<Series<Object?>>.unmodifiable(fields),
       length = _resolveLength(fields, mask),
       _fieldIndex = _buildFieldIndex(fields) {
    final m = mask;
    if (m != null && m.length != length) {
      throw ArgumentError(
        'ValidityMask length (${m.length}) must match struct length ($length).',
      );
    }
  }

  /// Constructs a [StructSeries] from row-oriented [records].
  ///
  /// When [fieldNames] is omitted, discovers all distinct keys across non-null
  /// records in order of first appearance. Nested [Map<String, Object?>]
  /// columns are recursively encoded as nested [StructSeries].
  factory fromRecords(
    String name,
    Iterable<Map<String, Object?>?> records, {
    List<String>? fieldNames,
  }) {
    final rows = records is List<Map<String, Object?>?>
        ? records
        : records.toList(growable: false);
    final n = rows.length;

    final names = <String>[];
    final seenNames = <String>{};
    if (fieldNames != null) {
      for (final f in fieldNames) {
        if (!seenNames.add(f)) {
          throw ArgumentError('Duplicate field name "$f" in StructSeries.');
        }
        names.add(f);
      }
    } else {
      for (final rec in rows) {
        if (rec == null) continue;
        for (final key in rec.keys) {
          if (seenNames.add(key)) {
            names.add(key);
          }
        }
      }
    }

    ValidityMask? outMask;
    for (var i = 0; i < n; i++) {
      if (rows[i] == null) {
        outMask ??= ValidityMask(n);
        outMask.setNull(i);
      }
    }

    final childSeries = <Series<Object?>>[];
    for (final fieldName in names) {
      final colVals = List<Object?>.generate(n, (i) => rows[i]?[fieldName]);
      final hasMapValue = colVals.any((v) => v is Map<String, Object?>);
      if (hasMapValue &&
          colVals.every((v) => v == null || v is Map<String, Object?>)) {
        childSeries.add(
          StructSeries.fromRecords(fieldName, [
            for (final v in colVals) v as Map<String, Object?>?,
          ]),
        );
      } else {
        childSeries.add(Series<Object?>.fromList(fieldName, colVals));
      }
    }

    return StructSeries(name: name, fields: childSeries, mask: outMask);
  }

  /// Wraps all columns of [dataFrame] as a [StructSeries] without copying
  /// column buffers.
  factory fromDataFrame(
    String name,
    DataFrame dataFrame, {
    ValidityMask? mask,
  }) => StructSeries(name: name, fields: dataFrame.columns, mask: mask);

  static int _resolveLength(
    Iterable<Series<Object?>> fields,
    ValidityMask? mask,
  ) {
    final list = fields is List<Series<Object?>>
        ? fields
        : fields.toList(growable: false);
    if (list.isEmpty) {
      return mask?.length ?? 0;
    }
    final expected = list.first.length;
    for (var i = 1; i < list.length; i++) {
      if (list[i].length != expected) {
        throw ArgumentError(
          'All struct child fields must have identical length '
          '(expected $expected, got ${list[i].length} for "${list[i].name}").',
        );
      }
    }
    return expected;
  }

  static Map<String, int> _buildFieldIndex(Iterable<Series<Object?>> fields) {
    final index = <String, int>{};
    var i = 0;
    for (final field in fields) {
      if (index.containsKey(field.name)) {
        throw ArgumentError(
          'Duplicate field name "${field.name}" in StructSeries.',
        );
      }
      index[field.name] = i++;
    }
    return index;
  }

  @override
  final String name;

  /// Unmodifiable list of named child [Series] forming this struct's schema.
  final List<Series<Object?>> fields;

  /// Optional struct-level validity bitmask tracking null records.
  @override
  final ValidityMask? mask;

  @override
  final int length;

  final Map<String, int> _fieldIndex;

  /// Names of child fields in schema order.
  List<String> get fieldNames => [for (final f in fields) f.name];

  /// Number of child fields in this struct.
  int get fieldCount => fields.length;

  /// Returns `true` if a child field named [fieldName] exists.
  bool containsField(String fieldName) => _fieldIndex.containsKey(fieldName);

  /// Returns the child [Series] named [fieldName].
  ///
  /// Throws [ArgumentError] if [fieldName] does not exist.
  Series<Object?> field(String fieldName) {
    final idx = _fieldIndex[fieldName];
    if (idx == null) {
      throw ArgumentError(
        'Field "$fieldName" not found in StructSeries "$name".',
      );
    }
    return fields[idx];
  }

  /// Returns the child [Series] at positional [index].
  Series<Object?> fieldAt(int index) => fields[index];

  /// Unnests this [StructSeries] into a [DataFrame] whose columns are its
  /// child fields.
  ///
  /// When this struct has no row-level nulls, wraps [fields] directly without
  /// copying buffers. Otherwise propagates struct-level nulls into every child
  /// column.
  DataFrame unnest() {
    final m = mask;
    if (m == null || !m.hasNulls) {
      return DataFrame(fields);
    }
    final propagated = <Series<Object?>>[
      for (final f in fields) _propagateNulls(f, m),
    ];
    return DataFrame(propagated);
  }

  @override
  DataType<Map<String, Object?>> get type =>
      DataType.fromType<Map<String, Object?>>();

  @override
  int get nullCount => mask?.nullCount ?? 0;

  @override
  bool isNull(int index) {
    RangeError.checkValidIndex(index, this, 'index', length);
    return mask?.isNull(index) ?? false;
  }

  @override
  Map<String, Object?>? operator [](int index) {
    if (isNull(index)) return null;
    final map = <String, Object?>{for (final f in fields) f.name: f[index]};
    return UnmodifiableMapView<String, Object?>(map);
  }

  @override
  StructSeries filter(BoolSeries condition) {
    if (condition.length != length) {
      throw ArgumentError(
        'Condition length (${condition.length}) must match series length ($length).',
      );
    }
    var count = 0;
    for (var i = 0; i < length; i++) {
      if (condition.isTrue(i)) count++;
    }
    ValidityMask? outMask;
    var outIdx = 0;
    for (var i = 0; i < length; i++) {
      if (condition.isTrue(i)) {
        if (isNull(i)) {
          outMask ??= ValidityMask(count);
          outMask.setNull(outIdx);
        }
        outIdx++;
      }
    }
    return StructSeries(
      name: name,
      fields: [for (final f in fields) f.filter(condition)],
      mask: outMask,
    );
  }

  @override
  StructSeries slice(int start, int end) {
    final s = start.clamp(0, length);
    final e = end < s ? s : (end > length ? length : end);
    final outMask = mask?.slice(s, e);
    return StructSeries(
      name: name,
      fields: [for (final f in fields) f.slice(s, e)],
      mask: (outMask != null && outMask.nullCount > 0) ? outMask : null,
    );
  }

  @override
  StructSeries permute(List<int> indices) {
    final count = indices.length;
    ValidityMask? outMask;
    for (var i = 0; i < count; i++) {
      if (isNull(indices[i])) {
        outMask ??= ValidityMask(count);
        outMask.setNull(i);
      }
    }
    return StructSeries(
      name: name,
      fields: [for (final f in fields) f.permute(indices)],
      mask: outMask,
    );
  }

  @internal
  @override
  StructSeries? tryFillNull(Object value) =>
      value is Map<String, Object?> ? fillNull(value) : null;

  @override
  StructSeries fillNull(Map<String, Object?> value) {
    final m = mask;
    if (m == null || !m.hasNulls) return this;
    final newFields = <Series<Object?>>[];
    for (final f in fields) {
      final fillVal = value[f.name];
      if (f is StructSeries && fillVal is Map<String, Object?>) {
        final combinedMask = ValidityMask(length);
        for (var i = 0; i < length; i++) {
          if (m.isNull(i) || f.isNull(i)) {
            combinedMask.setNull(i);
          }
        }
        newFields.add(
          StructSeries(
            name: f.name,
            fields: f.fields,
            mask: combinedMask.hasNulls ? combinedMask : null,
          ).fillNull(fillVal),
        );
      } else {
        final vals = <Object?>[
          for (var i = 0; i < length; i++)
            if (m.isNull(i)) fillVal else f[i],
        ];
        newFields.add(Series<Object?>.fromList(f.name, vals, type: f.type));
      }
    }
    return StructSeries(name: name, fields: newFields);
  }

  @override
  Series<Object?> concat(Series<Object?> other) {
    if (other is StructSeries && _sameFieldNames(other)) {
      final outFields = <Series<Object?>>[
        for (var i = 0; i < fields.length; i++)
          fields[i].concat(other.fields[i]),
      ];
      final outMask = ValidityMask.concatMasks(
        mask,
        length,
        other.mask,
        other.length,
      );
      return StructSeries(name: name, fields: outFields, mask: outMask);
    }
    return super.concat(other);
  }

  @override
  StructSeries sort({bool ascending = true, bool nullsLast = true}) {
    final indices = List<int>.generate(length, (i) => i);
    indices.sort((a, b) {
      final aNull = isNull(a);
      final bNull = isNull(b);
      if (aNull && bNull) return 0;
      if (aNull) return nullsLast ? 1 : -1;
      if (bNull) return nullsLast ? -1 : 1;
      for (final f in fields) {
        final va = f[a];
        final vb = f[b];
        if (va == null && vb == null) continue;
        if (va == null) return nullsLast ? 1 : -1;
        if (vb == null) return nullsLast ? -1 : 1;
        final cmp = compareDynamicValues(va, vb);
        if (cmp != 0) return ascending ? cmp : -cmp;
      }
      return 0;
    });
    return permute(indices);
  }

  @override
  StructSeries rename(String newName) =>
      StructSeries(name: newName, fields: fields, mask: mask);

  @override
  Map<String, Object?>? get min => null;

  @override
  Map<String, Object?>? get max => null;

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

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StructSeries) return false;
    if (name != other.name ||
        length != other.length ||
        nullCount != other.nullCount ||
        fields.length != other.fields.length) {
      return false;
    }
    for (var f = 0; f < fields.length; f++) {
      if (fields[f].name != other.fields[f].name) return false;
    }
    for (var i = 0; i < length; i++) {
      final aNull = isNull(i);
      final bNull = other.isNull(i);
      if (aNull != bNull) return false;
      if (aNull) continue;
      for (var f = 0; f < fields.length; f++) {
        if (!_structElemEquals(fields[f], other.fields[f], i)) return false;
      }
    }
    return true;
  }

  @override
  int get hashCode {
    var hash = Object.hash(
      StructSeries,
      name,
      length,
      nullCount,
      Object.hashAll([for (final f in fields) f.name]),
    );
    for (var i = 0; i < length; i++) {
      if (isNull(i)) {
        hash = Object.hash(hash, null);
      } else {
        for (final f in fields) {
          hash = Object.hash(hash, _structElemHash(f, i));
        }
      }
    }
    return hash;
  }

  bool _sameFieldNames(StructSeries other) {
    if (fields.length != other.fields.length) return false;
    for (var i = 0; i < fields.length; i++) {
      if (fields[i].name != other.fields[i].name) return false;
    }
    return true;
  }
}

bool _structElemEquals(Series<Object?> a, Series<Object?> b, int index) {
  final aNull = a.isNull(index);
  final bNull = b.isNull(index);
  if (aNull && bNull) return true;
  if (aNull || bNull) return false;
  if (a is StructSeries && b is StructSeries) {
    if (a.fields.length != b.fields.length) return false;
    for (var f = 0; f < a.fields.length; f++) {
      if (a.fields[f].name != b.fields[f].name) return false;
      if (!_structElemEquals(a.fields[f], b.fields[f], index)) return false;
    }
    return true;
  }
  final va = a[index];
  final vb = b[index];
  if (va is num && vb is num && va.isNaN && vb.isNaN) return true;
  return va == vb;
}

int _structElemHash(Series<Object?> s, int index) {
  if (s.isNull(index)) return 0;
  if (s is StructSeries) {
    var h = s.fields.length;
    for (final f in s.fields) {
      h = Object.hash(h, f.name, _structElemHash(f, index));
    }
    return h;
  }
  final v = s[index];
  if (v is num && v.isNaN) return 0x7ff80000;
  return v.hashCode;
}

Series<Object?> _propagateNulls(
  Series<Object?> child,
  ValidityMask parentMask,
) {
  if (child is StructSeries) {
    final merged = ValidityMask(child.length);
    for (var i = 0; i < child.length; i++) {
      if (parentMask.isNull(i) || child.isNull(i)) {
        merged.setNull(i);
      }
    }
    return StructSeries(
      name: child.name,
      fields: [for (final f in child.fields) _propagateNulls(f, merged)],
      mask: merged.hasNulls ? merged : null,
    );
  }
  final vals = <Object?>[
    for (var i = 0; i < child.length; i++)
      if (parentMask.isNull(i)) null else child[i],
  ];
  return Series<Object?>.fromList(child.name, vals, type: child.type);
}
