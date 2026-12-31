import '../type/data_type.dart';
import 'dataframe.dart';
import 'series.dart';
import 'struct_series.dart';
import 'tuple_key.dart';

/// Supported relational database join types.
enum JoinType {
  /// Inner join: retains rows with matching keys in both [DataFrame] instances.
  inner,

  /// Left outer join: retains all rows from the left [DataFrame].
  left,

  /// Right outer join: retains all rows from the right [DataFrame].
  right,

  /// Full outer join: retains all rows from both [DataFrame] instances.
  outer,
}

/// Supported relational database join methods.
enum JoinMethod {
  /// Hash join utilizing an in-memory hash table of keys (`O(M)` auxiliary
  /// memory).
  hash,

  /// Sort-merge join traversing ordered key streams with dual cursors
  /// (`O(M + N)` time, `O(1)` auxiliary memory when pre-sorted).
  sortMerge,
}

/// Direction of nearest-key matching in [JoinDataFrameExtension.asofJoin].
enum AsofDirection {
  /// Matches the last right row with `rightKey <= leftKey` (or `<` when
  /// `allowExactMatches` is `false`).
  backward,

  /// Matches the first right row with `rightKey >= leftKey` (or `>` when
  /// `allowExactMatches` is `false`).
  forward,

  /// Matches the closest right row by absolute distance `|rightKey - leftKey|`.
  nearest,
}

/// Extension providing relational join functionality on [DataFrame].
extension JoinDataFrameExtension on DataFrame {
  /// Performs a relational join between this [DataFrame] and [other].
  ///
  /// Conceptually, a join merges two tables together by matching up common
  /// identifiers (such as matching records across tables by an ID column).
  /// Mathematically, this calculates the relational equi-join based on key
  /// equality.
  ///
  /// Supports [JoinMethod.hash] (default) and [JoinMethod.sortMerge]. When
  /// [isSorted] is `true` with [JoinMethod.sortMerge], executes in `O(M + N)`
  /// time and `O(1)` auxiliary memory.
  ///
  /// ```dart
  /// final left = DataFrame.fromColumns({
  ///   'id': [1, 2],
  ///   'name': ['Alice', 'Bob'],
  /// });
  /// final right = DataFrame.fromColumns({
  ///   'id': [1, 2],
  ///   'age': [20, 25],
  /// });
  /// final merged = left.join(right, on: ['id']);
  /// ```
  DataFrame join(
    DataFrame other, {
    List<String>? on,
    List<String>? leftOn,
    List<String>? rightOn,
    JoinType type = JoinType.inner,
    JoinMethod method = JoinMethod.hash,
    String suffix = '_other',
    bool isSorted = false,
  }) {
    final List<String> effectiveLeftOn;
    final List<String> effectiveRightOn;
    final List<String>? effectiveOn;
    if (on != null) {
      effectiveLeftOn = on;
      effectiveRightOn = on;
      effectiveOn = on;
    } else if (leftOn != null && rightOn != null) {
      if (leftOn.length != rightOn.length) {
        throw ArgumentError(
          'leftOn length (${leftOn.length}) must match rightOn length (${rightOn.length}).',
        );
      }
      effectiveLeftOn = leftOn;
      effectiveRightOn = rightOn;
      var areKeysIdentical = true;
      for (var i = 0; i < leftOn.length; i++) {
        if (leftOn[i] != rightOn[i]) {
          areKeysIdentical = false;
          break;
        }
      }
      effectiveOn = areKeysIdentical ? leftOn : null;
    } else {
      throw ArgumentError(
        'Must specify either "on" or both "leftOn" and "rightOn".',
      );
    }

    if (effectiveLeftOn.isEmpty) {
      throw ArgumentError('Join key columns cannot be empty.');
    }
    if (effectiveOn != null) {
      final seen = <String>{};
      for (final col in effectiveOn) {
        if (!seen.add(col)) {
          throw ArgumentError('Duplicate join column "$col" in on.');
        }
      }
    }

    for (final col in effectiveLeftOn) {
      if (!containsColumn(col)) {
        throw ArgumentError('Join column "$col" missing in left DataFrame');
      }
    }
    for (final col in effectiveRightOn) {
      if (!other.containsColumn(col)) {
        throw ArgumentError('Join column "$col" missing in right DataFrame');
      }
    }

    final matchedPairs = switch (method) {
      JoinMethod.hash => _hashJoinPairs(
        this,
        other,
        effectiveLeftOn,
        effectiveRightOn,
        type,
      ),
      JoinMethod.sortMerge => _sortMergeJoinPairs(
        this,
        other,
        effectiveLeftOn,
        effectiveRightOn,
        type,
        isSorted,
      ),
    };

    // Build output columns preserving column DataType
    final outputColumns = <Series<Object?>>[];
    final usedNames = <String>{};
    final onSet = effectiveOn != null ? effectiveOn.toSet() : const <String>{};

    String disambiguate(String baseName) {
      if (!usedNames.contains(baseName)) return baseName;
      final effectiveSuffix = suffix.isNotEmpty ? suffix : '_other';
      var candidate = '$baseName$effectiveSuffix';
      var counter = 2;
      while (usedNames.contains(candidate)) {
        candidate = '$baseName$effectiveSuffix$counter';
        counter++;
      }
      return candidate;
    }

    if (effectiveOn != null) {
      // Key columns
      for (final keyCol in effectiveOn) {
        final leftCol = column(keyCol);
        final rightCol = other.column(keyCol);
        final combinedType = leftCol.type == rightCol.type
            ? leftCol.type
            : leftCol.type.promoteWith(rightCol.type);
        final vals = <Object?>[];
        for (final (leftIdx, rightIdx) in matchedPairs) {
          if (leftIdx != null) {
            final v = leftCol[leftIdx];
            vals.add(v == null ? null : combinedType.cast(v));
          } else {
            final v = rightCol[rightIdx!];
            vals.add(v == null ? null : combinedType.cast(v));
          }
        }
        final outName = disambiguate(keyCol);
        usedNames.add(outName);
        outputColumns.add(Series.fromList(outName, vals, type: combinedType));
      }
    }

    // Non-key columns from left (or all left columns if on == null)
    for (final col in columnNames) {
      if (onSet.contains(col)) continue;
      final leftCol = column(col);
      final vals = <Object?>[
        for (final (leftIdx, _) in matchedPairs)
          if (leftIdx != null) leftCol[leftIdx] else null,
      ];
      final outName = disambiguate(col);
      usedNames.add(outName);
      outputColumns.add(Series.fromList(outName, vals, type: leftCol.type));
    }

    // Non-key columns from right (or all right columns if on == null)
    for (final col in other.columnNames) {
      if (onSet.contains(col)) continue;
      final outName = disambiguate(col);
      final rightCol = other.column(col);
      final vals = <Object?>[
        for (final (_, rightIdx) in matchedPairs)
          if (rightIdx != null) rightCol[rightIdx] else null,
      ];
      usedNames.add(outName);
      outputColumns.add(Series.fromList(outName, vals, type: rightCol.type));
    }

    return DataFrame(outputColumns);
  }

  /// Performs an as-of join (nearest-key time-series / ordered join) between
  /// this [DataFrame] and [other] on ordered key column [on] (or [rightOn]
  /// in [other]).
  ///
  /// For every row in the left [DataFrame], finds the matching row in [other]
  /// according to [direction] ([AsofDirection.backward],
  /// [AsofDirection.forward], or [AsofDirection.nearest]) within optional
  /// exact-match grouping columns [by] and optional distance bound [tolerance]
  /// (`num` for numeric keys or `Duration` for `DateTime` / `Duration` keys).
  ///
  /// Both tables must be sorted in non-decreasing order on the as-of key
  /// (within each [by] group when [by] is provided); throws [StateError] if an
  /// out-of-order key is encountered.
  ///
  /// ```dart
  /// final trades = DataFrame.fromColumns({
  ///   'time': [10, 20, 35],
  ///   'qty': [100, 200, 50],
  /// });
  /// final quotes = DataFrame.fromColumns({
  ///   'time': [9, 15, 30],
  ///   'price': [10.0, 10.5, 11.0],
  /// });
  /// final merged = trades.asofJoin(quotes, on: 'time');
  /// ```
  DataFrame asofJoin(
    DataFrame other, {
    required String on,
    String? rightOn,
    List<String>? by,
    AsofDirection direction = AsofDirection.backward,
    Object? tolerance,
    bool allowExactMatches = true,
    String suffix = '_other',
  }) {
    final effectiveRightOn = rightOn ?? on;
    if (!containsColumn(on)) {
      throw ArgumentError('As-of key column "$on" missing in left DataFrame.');
    }
    if (!other.containsColumn(effectiveRightOn)) {
      throw ArgumentError(
        'As-of key column "$effectiveRightOn" missing in right DataFrame.',
      );
    }
    final byCols = by ?? const <String>[];
    for (final col in byCols) {
      if (!containsColumn(col)) {
        throw ArgumentError('By column "$col" missing in left DataFrame.');
      }
      if (!other.containsColumn(col)) {
        throw ArgumentError('By column "$col" missing in right DataFrame.');
      }
    }

    final leftKeyCol = column(on);
    final rightKeyCol = other.column(effectiveRightOn);
    final leftKind = _asofKeyKind(leftKeyCol);
    final rightKind = _asofKeyKind(rightKeyCol);
    if (leftKind != null && rightKind != null && leftKind != rightKind) {
      throw ArgumentError(
        'Incompatible as-of key types between "$on" (${leftKeyCol.type}) '
        'and "$effectiveRightOn" (${rightKeyCol.type}).',
      );
    }
    final effectiveKind = leftKind ?? rightKind;

    final double? tolNumeric;
    if (tolerance == null) {
      tolNumeric = null;
    } else if (tolerance is num) {
      if (effectiveKind == _AsofKeyKind.dateTime ||
          effectiveKind == _AsofKeyKind.duration) {
        throw ArgumentError.value(
          tolerance,
          'tolerance',
          'Temporal as-of keys require a Duration tolerance.',
        );
      }
      final d = tolerance.toDouble();
      if (!d.isFinite || d < 0.0) {
        throw ArgumentError.value(
          tolerance,
          'tolerance',
          'Numeric tolerance must be finite and non-negative.',
        );
      }
      tolNumeric = d;
    } else if (tolerance is Duration) {
      if (effectiveKind == _AsofKeyKind.numeric) {
        throw ArgumentError.value(
          tolerance,
          'tolerance',
          'Numeric as-of keys require a numeric tolerance, not Duration.',
        );
      }
      if (tolerance.isNegative) {
        throw ArgumentError.value(
          tolerance,
          'tolerance',
          'Duration tolerance must be non-negative.',
        );
      }
      tolNumeric = tolerance.inMicroseconds.toDouble();
    } else {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be a non-negative num or Duration.',
      );
    }

    final leftByExtractor = byCols.isEmpty
        ? null
        : RowKeyExtractor([for (final c in byCols) column(c)]);
    final rightByExtractor = byCols.isEmpty
        ? null
        : RowKeyExtractor([for (final c in byCols) other.column(c)]);

    // Group right rows by exact `by` key and validate monotonic ordering.
    final rightGroups = <Object?, List<({int row, double key})>>{};
    final lastRightKey = <Object?, double>{};
    for (var r = 0; r < other.rowCount; r++) {
      final rawKey = rightKeyCol[r];
      final keyNum = _asofKeyToDouble(rawKey);
      if (keyNum == null) continue;
      if (rightByExtractor != null && rightByExtractor.hasNullOrNan(r)) {
        continue;
      }
      final gKey = rightByExtractor?.extractKey(r);
      final prev = lastRightKey[gKey];
      if (prev != null && keyNum < prev) {
        throw StateError(
          'Right DataFrame is not sorted ascending on "$effectiveRightOn" at row $r.',
        );
      }
      lastRightKey[gKey] = keyNum;
      (rightGroups[gKey] ??= []).add((row: r, key: keyNum));
    }

    // Match each left row via binary search within its `by` group.
    final lastLeftKey = <Object?, double>{};
    final matchedRight = List<int?>.filled(rowCount, null);
    for (var l = 0; l < rowCount; l++) {
      final keyNum = _asofKeyToDouble(leftKeyCol[l]);
      if (keyNum == null) continue;
      if (leftByExtractor != null && leftByExtractor.hasNullOrNan(l)) {
        continue;
      }
      final gKey = leftByExtractor?.extractKey(l);
      final prev = lastLeftKey[gKey];
      if (prev != null && keyNum < prev) {
        throw StateError(
          'Left DataFrame is not sorted ascending on "$on" at row $l.',
        );
      }
      lastLeftKey[gKey] = keyNum;

      final entries = rightGroups[gKey];
      if (entries == null || entries.isEmpty) continue;
      matchedRight[l] = _findAsofMatch(
        entries,
        keyNum,
        direction: direction,
        allowExactMatches: allowExactMatches,
        tolerance: tolNumeric,
      );
    }

    // Assemble output DataFrame: all left columns, then non-duplicate right columns.
    final outputColumns = <Series<Object?>>[];
    final usedNames = <String>{};
    final skipRight = <String>{...byCols, if (effectiveRightOn == on) on};

    String disambiguate(String baseName) {
      if (!usedNames.contains(baseName)) return baseName;
      final effectiveSuffix = suffix.isNotEmpty ? suffix : '_other';
      var candidate = '$baseName$effectiveSuffix';
      var counter = 2;
      while (usedNames.contains(candidate)) {
        candidate = '$baseName$effectiveSuffix$counter';
        counter++;
      }
      return candidate;
    }

    for (final col in columnNames) {
      usedNames.add(col);
      outputColumns.add(column(col));
    }
    for (final col in other.columnNames) {
      if (skipRight.contains(col)) continue;
      final outName = disambiguate(col);
      usedNames.add(outName);
      final rightCol = other.column(col);
      if (rightCol is StructSeries) {
        final records = <Map<String, Object?>?>[
          for (var l = 0; l < rowCount; l++)
            if (matchedRight[l] case final rIdx?) rightCol[rIdx] else null,
        ];
        outputColumns.add(
          StructSeries.fromRecords(
            outName,
            records,
            fieldNames: rightCol.fieldNames,
          ),
        );
      } else {
        final vals = <Object?>[
          for (var l = 0; l < rowCount; l++)
            if (matchedRight[l] case final rIdx?) rightCol[rIdx] else null,
        ];
        outputColumns.add(Series.fromList(outName, vals, type: rightCol.type));
      }
    }
    return DataFrame(outputColumns);
  }
}

enum _AsofKeyKind { numeric, dateTime, duration }

_AsofKeyKind? _asofKeyKind(Series<Object?> col) {
  final dt = col.type;
  if (dt == DataType.dateTime) return _AsofKeyKind.dateTime;
  if (dt == DataType.duration) return _AsofKeyKind.duration;
  if (dt == DataType.float64 ||
      dt == DataType.float32 ||
      dt == DataType.int64 ||
      dt == DataType.int32 ||
      dt == DataType.int16 ||
      dt == DataType.int8 ||
      dt == DataType.uint64 ||
      dt == DataType.uint32 ||
      dt == DataType.uint16 ||
      dt == DataType.uint8 ||
      dt == DataType.numeric) {
    return _AsofKeyKind.numeric;
  }
  for (var i = 0; i < col.length; i++) {
    final v = col[i];
    if (v == null) continue;
    if (v is num) return _AsofKeyKind.numeric;
    if (v is DateTime) return _AsofKeyKind.dateTime;
    if (v is Duration) return _AsofKeyKind.duration;
    return null;
  }
  return null;
}

double? _asofKeyToDouble(Object? value) {
  if (value == null) return null;
  if (value is num) {
    final d = value.toDouble();
    return d.isNaN ? null : d;
  }
  if (value is DateTime) return value.microsecondsSinceEpoch.toDouble();
  if (value is Duration) return value.inMicroseconds.toDouble();
  throw ArgumentError(
    'As-of key values must be num, DateTime, or Duration, got ${value.runtimeType}.',
  );
}

int? _findAsofMatch(
  List<({int row, double key})> entries,
  double target, {
  required AsofDirection direction,
  required bool allowExactMatches,
  required double? tolerance,
}) {
  final n = entries.length;
  // Upper bound: first index with key > target (or >= target when !allowExact).
  var lo = 0;
  var hi = n;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    final k = entries[mid].key;
    final goRight = allowExactMatches ? k <= target : k < target;
    if (goRight) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  // Backward candidate is lo - 1 (largest key <= target, or < target).
  final backIdx = lo - 1;

  // Forward candidate: first index with key >= target (or > target).
  var fLo = 0;
  var fHi = n;
  while (fLo < fHi) {
    final mid = (fLo + fHi) >> 1;
    final k = entries[mid].key;
    final goRight = allowExactMatches ? k < target : k <= target;
    if (goRight) {
      fLo = mid + 1;
    } else {
      fHi = mid;
    }
  }
  final fwdIdx = fLo;

  int? chosenIdx;
  switch (direction) {
    case AsofDirection.backward:
      if (backIdx >= 0) chosenIdx = backIdx;
    case AsofDirection.forward:
      if (fwdIdx < n) chosenIdx = fwdIdx;
    case AsofDirection.nearest:
      final hasBack = backIdx >= 0;
      final hasFwd = fwdIdx < n;
      if (hasBack && hasFwd) {
        final dBack = (target - entries[backIdx].key).abs();
        final dFwd = (entries[fwdIdx].key - target).abs();
        chosenIdx = dBack <= dFwd ? backIdx : fwdIdx;
      } else if (hasBack) {
        chosenIdx = backIdx;
      } else if (hasFwd) {
        chosenIdx = fwdIdx;
      }
  }

  if (chosenIdx == null) return null;
  if (tolerance != null &&
      (entries[chosenIdx].key - target).abs() > tolerance) {
    return null;
  }
  return entries[chosenIdx].row;
}

List<(int?, int?)> _hashJoinPairs(
  DataFrame left,
  DataFrame right,
  List<String> leftOn,
  List<String> rightOn,
  JoinType type,
) {
  // Build hash index on right DataFrame
  final rightExtractor = RowKeyExtractor(rightOn.map(right.column).toList());
  final rightIndex = <Object?, List<int>>{};
  for (var rightRow = 0; rightRow < right.rowCount; rightRow++) {
    final key = rightExtractor.extractJoinKeyOrNull(rightRow);
    if (key == null) continue;
    rightIndex.putIfAbsent(key, () => []).add(rightRow);
  }

  final matchedPairs = <(int?, int?)>[];
  final matchedRightIndices = <int>{};

  // Scan left DataFrame
  final leftExtractor = RowKeyExtractor(leftOn.map(left.column).toList());
  for (var leftRow = 0; leftRow < left.rowCount; leftRow++) {
    final key = leftExtractor.extractJoinKeyOrNull(leftRow);
    if (key == null) {
      if (type == JoinType.left || type == JoinType.outer) {
        matchedPairs.add((leftRow, null));
      }
      continue;
    }
    final matchingRight = rightIndex[key];

    if (matchingRight != null && matchingRight.isNotEmpty) {
      for (final rightRow in matchingRight) {
        matchedPairs.add((leftRow, rightRow));
        matchedRightIndices.add(rightRow);
      }
    } else {
      if (type == JoinType.left || type == JoinType.outer) {
        matchedPairs.add((leftRow, null));
      }
    }
  }

  // Include unmatched right rows for right/outer joins
  if (type == JoinType.right || type == JoinType.outer) {
    for (var rightRow = 0; rightRow < right.rowCount; rightRow++) {
      if (!matchedRightIndices.contains(rightRow)) {
        matchedPairs.add((null, rightRow));
      }
    }
  }

  return matchedPairs;
}

List<(int?, int?)> _sortMergeJoinPairs(
  DataFrame left,
  DataFrame right,
  List<String> leftOn,
  List<String> rightOn,
  JoinType type,
  bool isSorted,
) {
  final leftCols = [for (final c in leftOn) left.column(c)];
  final rightCols = [for (final c in rightOn) right.column(c)];
  final leftExtractor = RowKeyExtractor(leftCols);
  final rightExtractor = RowKeyExtractor(rightCols);

  int compareRows(
    List<Series<Object?>> colsA,
    int rowA,
    List<Series<Object?>> colsB,
    int rowB,
  ) {
    for (var i = 0; i < colsA.length; i++) {
      final valA = colsA[i][rowA];
      final valB = colsB[i][rowB];
      if (valA == null && valB == null) continue;
      if (valA == null) return 1;
      if (valB == null) return -1;
      final cmp = compareDynamicValues(valA, valB);
      if (cmp != 0) return cmp;
    }
    return 0;
  }

  final leftCount = left.rowCount;
  final rightCount = right.rowCount;
  final List<int>? leftOrder;
  final List<int>? rightOrder;

  if (isSorted) {
    for (var i = 1; i < leftCount; i++) {
      if (compareRows(leftCols, i - 1, leftCols, i) > 0) {
        throw ArgumentError(
          'Left DataFrame is not sorted by join keys ($leftOn) at row $i',
        );
      }
    }
    for (var i = 1; i < rightCount; i++) {
      if (compareRows(rightCols, i - 1, rightCols, i) > 0) {
        throw ArgumentError(
          'Right DataFrame is not sorted by join keys ($rightOn) at row $i',
        );
      }
    }
    leftOrder = null;
    rightOrder = null;
  } else {
    leftOrder = List<int>.generate(leftCount, (i) => i)
      ..sort((a, b) => compareRows(leftCols, a, leftCols, b));
    rightOrder = List<int>.generate(rightCount, (i) => i)
      ..sort((a, b) => compareRows(rightCols, a, rightCols, b));
  }

  int leftRowAt(int idx) => leftOrder != null ? leftOrder[idx] : idx;
  int rightRowAt(int idx) => rightOrder != null ? rightOrder[idx] : idx;

  final matchedPairs = <(int?, int?)>[];
  var p = 0;
  var q = 0;

  while (p < leftCount && q < rightCount) {
    final leftRow = leftRowAt(p);
    final rightRow = rightRowAt(q);

    if (leftExtractor.hasNullOrNan(leftRow)) {
      if (type == JoinType.left || type == JoinType.outer) {
        matchedPairs.add((leftRow, null));
      }
      p++;
      continue;
    }

    if (rightExtractor.hasNullOrNan(rightRow)) {
      if (type == JoinType.right || type == JoinType.outer) {
        matchedPairs.add((null, rightRow));
      }
      q++;
      continue;
    }

    final cmp = compareRows(leftCols, leftRow, rightCols, rightRow);
    if (cmp < 0) {
      if (type == JoinType.left || type == JoinType.outer) {
        matchedPairs.add((leftRow, null));
      }
      p++;
    } else if (cmp > 0) {
      if (type == JoinType.right || type == JoinType.outer) {
        matchedPairs.add((null, rightRow));
      }
      q++;
    } else {
      // Find runs of duplicate keys
      var pEnd = p + 1;
      while (pEnd < leftCount &&
          !leftExtractor.hasNullOrNan(leftRowAt(pEnd)) &&
          compareRows(leftCols, leftRow, leftCols, leftRowAt(pEnd)) == 0) {
        pEnd++;
      }

      var qEnd = q + 1;
      while (qEnd < rightCount &&
          !rightExtractor.hasNullOrNan(rightRowAt(qEnd)) &&
          compareRows(rightCols, rightRow, rightCols, rightRowAt(qEnd)) == 0) {
        qEnd++;
      }

      // Cartesian product of the duplicate runs
      for (var i = p; i < pEnd; i++) {
        final li = leftRowAt(i);
        for (var j = q; j < qEnd; j++) {
          matchedPairs.add((li, rightRowAt(j)));
        }
      }

      p = pEnd;
      q = qEnd;
    }
  }

  // Remaining left rows
  if (type == JoinType.left || type == JoinType.outer) {
    while (p < leftCount) {
      matchedPairs.add((leftRowAt(p), null));
      p++;
    }
  }

  // Remaining right rows
  if (type == JoinType.right || type == JoinType.outer) {
    while (q < rightCount) {
      matchedPairs.add((null, rightRowAt(q)));
      q++;
    }
  }

  return matchedPairs;
}
