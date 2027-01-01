import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/tensor.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('ValidityMask', () {
    test('initializes all valid and sets null bits', () {
      final mask = ValidityMask(16);
      check(mask.nullCount).equals(0);
      check(mask.isValid(0)).isTrue;
      check(mask.isValid(15)).isTrue;

      mask.setNull(3);
      mask.setNull(11);
      check(mask.nullCount).equals(2);
      check(mask.isNull(3)).isTrue;
      check(mask.isValid(3)).isFalse;
      check(mask.isNull(11)).isTrue;
      check(mask.isValid(11)).isFalse;
      check(mask.isValid(4)).isTrue;

      mask.setValid(3);
      check(mask.nullCount).equals(1);
      check(mask.isValid(3)).isTrue;

      final fromBytes = ValidityMask.fromBytes(16, mask.bytes);
      check(fromBytes.nullCount).equals(1);
      check(fromBytes.isValid(3)).isTrue;
      check(fromBytes.isNull(11)).isTrue;

      check(() => mask.isNull(-1)).throws<RangeError>();
      check(() => mask.isNull(20)).throws<RangeError>();
      check(() => mask.setNull(-1)).throws<RangeError>();
      check(() => mask.setNull(20)).throws<RangeError>();
      check(() => mask.setValid(-1)).throws<RangeError>();
      check(() => mask.setValid(20)).throws<RangeError>();
    });
  });

  group('Series', () {
    test('TypedSeries with nulls and aggregations', () {
      final series = TypedSeries<double>.fromList('temp', [
        10.0,
        null,
        30.0,
        40.0,
      ]);
      check(series.length).equals(4);
      check(series.nullCount).equals(1);
      check(series[0]).equals(10.0);
      check(series[1]).isNull;
      check(series[2]).equals(30.0);
      check(series.sum).equals(80.0);
      check(series.mean).isNotNull().isCloseTo(80.0 / 3, 1e-10);
      check(series.min).equals(10.0);
      check(series.max).equals(40.0);

      final filtered = series.filter(
        BoolSeries.fromList('m', [true, true, false, true]),
      );
      check(filtered.length).equals(3);
      check(filtered.toList()).deepEquals([10.0, null, 40.0]);
      check(() => series.filter(BoolSeries.fromList('m', [true])))
          .throws<ArgumentError>();

      final sliced = series.slice(-1, 3);
      check(sliced.length).equals(3);

      final sorted = series.sort(ascending: false);
      check(sorted.toList().first).equals(40.0);
      check(sorted.toList().last).isNull;
      final sortedAsc = series.sort(ascending: true);
      check(sortedAsc.toList().first).equals(10.0);
      check(sortedAsc.toList().last).isNull;
      final sortedAscNullsFirst = series.sort(
        ascending: true,
        nullsLast: false,
      );
      check(sortedAscNullsFirst.toList().first).isNull;

      final renamed = series.rename('temperature');
      check(renamed.name).equals('temperature');
      check(series.toString()).contains('Series<double>');

      // All null series
      final allNull = TypedSeries<double>.fromList('all_null', [null, null]);
      check(allNull.min).isNull;
      check(allNull.max).isNull;
      check(allNull.sum).isNull;
      check(allNull.mean).isNull;
    });

    test('StringSeries and BoolSeries', () {
      final strCol = StringSeries.fromList('names', [
        'Alice',
        'Bob',
        null,
        'Charlie',
      ]);
      check(strCol.nullCount).equals(1);
      check(strCol[1]).equals('Bob');
      check(strCol[2]).isNull;
      check(strCol.min).equals('Alice');
      check(strCol.max).equals('Charlie');
      check(strCol.sum).isNull;
      check(strCol.mean).isNull;

      final strFiltered = strCol.filter(
        BoolSeries.fromList('m', [true, false, true, false]),
      );
      check(strFiltered.length).equals(2);
      final strSliced = strCol.slice(1, 3);
      check(strSliced.length).equals(2);
      final strSorted = strCol.sort(ascending: true);
      check(strSorted[0]).equals('Alice');
      check(strSorted[3]).isNull;
      final strSortedNullsFirst = strCol.sort(
        ascending: true,
        nullsLast: false,
      );
      check(strSortedNullsFirst[0]).isNull;
      check(strSortedNullsFirst[1]).equals('Alice');
      final strRenamed = strCol.rename('full_names');
      check(strRenamed.name).equals('full_names');

      final boolCol = BoolSeries.fromList('active', [true, false, true, null]);
      check(boolCol.nullCount).equals(1);
      check(boolCol[0]).equals(true);
      check(boolCol[1]).equals(false);
      check(boolCol.min).equals(false);
      check(boolCol.max).equals(true);
      check(boolCol.sum).equals(2);
      check(boolCol.mean).isNotNull().isCloseTo(2.0 / 3.0, 1e-4);

      final allNullBool = BoolSeries.fromList('nulls', [null, null]);
      check(allNullBool.sum).isNull;
      check(allNullBool.mean).isNull;

      final boolFiltered = boolCol.filter(
        BoolSeries.fromList('m', [true, false, true, false]),
      );
      check(boolFiltered.length).equals(2);
      final boolSliced = boolCol.slice(0, 2);
      check(boolSliced.length).equals(2);
      final boolSorted = boolCol.sort(ascending: true);
      check(boolSorted[0]).equals(false);
      check(boolSorted[3]).isNull;
      final boolSortedNullsFirst = boolCol.sort(
        ascending: true,
        nullsLast: false,
      );
      check(boolSortedNullsFirst[0]).isNull;
      final boolRenamed = boolCol.rename('is_active');
      check(boolRenamed.name).equals('is_active');
    });

    test('ObjectSeries and Series.fromList factory', () {
      final objSeries = Series<DateTime?>.fromList('items', [
        DateTime.utc(2025, 1, 1),
        null,
        DateTime.utc(2025, 1, 3),
      ]);
      check(objSeries.length).equals(3);
      check(objSeries.nullCount).equals(1);
      check(objSeries.min).equals(DateTime.utc(2025, 1, 1));
      check(objSeries.max).equals(DateTime.utc(2025, 1, 3));
      check(objSeries.sum).isNull;
      check(objSeries.mean).isNull;

      final objFiltered = objSeries.filter(
        BoolSeries.fromList('m', [true, false, true]),
      );
      check(objFiltered.length).equals(2);
      final objSliced = objSeries.slice(0, 2);
      check(objSliced.length).equals(2);
      final objSorted = objSeries.sort(ascending: true);
      check(objSorted[2]).isNull;
      final objSortedNullsFirst = objSeries.sort(
        ascending: true,
        nullsLast: false,
      );
      check(objSortedNullsFirst[0]).isNull;
      final objRenamed = objSeries.rename('dates');
      check(objRenamed.name).equals('dates');

      // Explicit type factory
      final numSeries = Series<num>.fromList('num_col', [
        1,
        2,
        3,
      ], type: DataType.int32);
      check(numSeries).isA<TypedSeries<num>>();
      final sSeries = Series.fromList('str_col', [
        'a',
        'b',
      ], type: DataType.string);
      check(sSeries).isA<StringSeries>();
      final bSeries = Series.fromList('b_col', [
        true,
        false,
      ], type: DataType.boolean);
      check(bSeries).isA<BoolSeries>();
    });
  });

  group('DataFrame core operations', () {
    test('creation and column access', () {
      final df = DataFrame.fromColumns({
        'id': [1, 2, 3],
        'name': ['A', 'B', 'C'],
        'score': [90.5, 80.0, 95.0],
      });
      check(df.rowCount).equals(3);
      check(df.columnCount).equals(3);
      check(df.columnNames).deepEquals(['id', 'name', 'score']);
      check(df['name'][1]).equals('B');

      final row1 = df.getRow(1);
      check(row1['id']).equals(2);
      check(row1['name']).equals('B');
      check(row1['score']).equals(80.0);

      // Access helpers
      check(df.typedColumn<num>('id')[0]).equals(1);
      check(df.rows.length).equals(3);
      check(() => df.column('nonexistent')).throws<ArgumentError>();
      check(() => df.getRow(-1)).throws<RangeError>();
      check(() => df.getRow(10)).throws<RangeError>();

      // Empty fromRecords
      final emptyDf = DataFrame.fromRecords([]);
      check(emptyDf.rowCount).equals(0);
      check(emptyDf.columnCount).equals(0);

      // Constructor column length mismatch
      check(
        () => DataFrame([
          Series.fromList('a', [1, 2]),
          Series.fromList('b', [1]),
        ]),
      ).throws<ArgumentError>();
    });

    test('select, drop, withColumn', () {
      final df = DataFrame.fromColumns({
        'a': [1, 2],
        'b': [3, 4],
        'c': [5, 6],
      });

      final sel = df.select(['a', 'c']);
      check(sel.columnNames).deepEquals(['a', 'c']);

      final dropped = df.drop(['b']);
      check(dropped.columnNames).deepEquals(['a', 'c']);

      final withNew = df.withColumn(Series.fromList('d', [7, 8]));
      check(withNew.columnCount).equals(4);
      check(withNew['d'][1]).equals(8);

      // Replace existing column
      final replaced = df.withColumn(Series.fromList('a', [10, 20]));
      check(replaced.columnCount).equals(3);
      check(replaced['a'][0]).equals(10);

      // Replacing column with mismatched length throws ArgumentError
      final singleColDf = DataFrame([
        Series.fromList('x', [1, 2, 3]),
      ]);
      check(() => singleColDf.withColumn(Series.fromList('x', [10, 20])))
          .throws<ArgumentError>();
      check(() => df.withColumn(Series.fromList('a', [10])))
          .throws<ArgumentError>();
    });

    test('filtering, slicing, sorting, and toString', () {
      final df = DataFrame.fromColumns({
        'val': [10, 50, 20, 40, 30, 60],
        'label': ['v1', 'v2', 'v3', 'v4', 'v5', 'v6'],
      });

      final filtered = df.filterBy((row) => (row['val'] as int) > 25);
      check(filtered.rowCount).equals(4);
      check(filtered['val'].toList()).deepEquals([50, 40, 30, 60]);
      final vecFiltered = df.filter((df['val'] as Series<int>) > 25);
      check(vecFiltered['val'].toList()).deepEquals([50, 40, 30, 60]);
      check(() => df.filter(BoolSeries.fromList('m', [true])))
          .throws<ArgumentError>();

      final sorted = df.sortBy('val', ascending: true);
      check(sorted['val'].toList()).deepEquals([10, 20, 30, 40, 50, 60]);
      final sortedDesc = df.sortBy('val', ascending: false);
      check(sortedDesc['val'].toList().first).equals(60);

      // Null handling in sortBy
      final nullDf = DataFrame.fromColumns({
        'x': [2, null, 1, null, 3],
        'y': ['b', 'null1', 'a', 'null2', 'c'],
      });
      final sortAscNullsLast = nullDf.sortBy(
        'x',
        ascending: true,
        nullsLast: true,
      );
      check(sortAscNullsLast['x'].toList()).deepEquals([1, 2, 3, null, null]);
      check(sortAscNullsLast['y'].toList())
          .deepEquals(['a', 'b', 'c', 'null1', 'null2']);

      final sortAscNullsFirst = nullDf.sortBy(
        'x',
        ascending: true,
        nullsLast: false,
      );
      check(sortAscNullsFirst['x'].toList()).deepEquals([null, null, 1, 2, 3]);

      final sortDescNullsLast = nullDf.sortBy(
        'x',
        ascending: false,
        nullsLast: true,
      );
      check(sortDescNullsLast['x'].toList()).deepEquals([3, 2, 1, null, null]);

      final sortDescNullsFirst = nullDf.sortBy(
        'x',
        ascending: false,
        nullsLast: false,
      );
      check(sortDescNullsFirst['x'].toList()).deepEquals([null, null, 3, 2, 1]);

      // NaN ordering in sortBy
      final nanDf = DataFrame.fromColumns({
        'v': [double.nan, 2.0, double.infinity, -double.infinity, 1.0, null],
      });
      final nanAsc = nanDf.sortBy('v', ascending: true, nullsLast: true);
      check(nanAsc['v'][0]).equals(-double.infinity);
      check(nanAsc['v'][1]).equals(1.0);
      check(nanAsc['v'][2]).equals(2.0);
      check(nanAsc['v'][3]).equals(double.infinity);
      check((nanAsc['v'][4] as num).isNaN).isTrue;
      check(nanAsc['v'][5]).isNull;

      final nanDesc = nanDf.sortBy('v', ascending: false, nullsLast: true);
      check((nanDesc['v'][0] as num).isNaN).isTrue;
      check(nanDesc['v'][1]).equals(double.infinity);
      check(nanDesc['v'][2]).equals(2.0);
      check(nanDesc['v'][3]).equals(1.0);
      check(nanDesc['v'][4]).equals(-double.infinity);
      check(nanDesc['v'][5]).isNull;

      final head2 = sorted.head(count: 2);
      check(head2.rowCount).equals(2);
      check(head2['val'].toList()).deepEquals([10, 20]);

      final tail2 = sorted.tail(count: 2);
      check(tail2.rowCount).equals(2);
      check(tail2['val'].toList()).deepEquals([50, 60]);

      // slice with end < start clamps to empty
      final slicedInverted = df.slice(4, 2);
      check(slicedInverted.rowCount).equals(0);

      // head and tail with negative count throw RangeError
      check(() => df.head(count: -1)).throws<RangeError>();
      check(() => df.tail(count: -1)).throws<RangeError>();

      // toString with > 5 rows
      final repr = df.toString();
      check(repr).contains('DataFrame(6 rows x 2 columns)');
      check(repr).contains('... and 1 more rows');
    });

    test(
      'conversion to Matrix and Tensor with bulk copy and fallback paths',
      () {
        final df = DataFrame.fromColumns({
          'x': [1.0, 2.0, 3.0],
          'y': [4.0, 5.0, 6.0],
        });

        // Multi-column non-null TypedSeries<double> (bulk copy path)
        final mat = df.toMatrix();
        check(mat.rowCount).equals(3);
        check(mat.columnCount).equals(2);
        check(mat.get(0, 0)).equals(1.0);
        check(mat.get(0, 1)).equals(4.0);
        check(mat.get(1, 0)).equals(2.0);
        check(mat.get(1, 1)).equals(5.0);
        check(mat.get(2, 0)).equals(3.0);
        check(mat.get(2, 1)).equals(6.0);

        // Single-column non-null TypedSeries<double> (setRange path)
        final tenSingle = df.toTensor(columns: ['x']);
        check(tenSingle.shape).deepEquals([3, 1]);
        check(tenSingle.getValue([0, 0])).equals(1.0);
        check(tenSingle.getValue([1, 0])).equals(2.0);
        check(tenSingle.getValue([2, 0])).equals(3.0);

        // Mixed integer and double with nulls (fallback path)
        final mixedDf = DataFrame.fromColumns({
          'i': [10, 20, null],
          'd': [1.5, null, 3.5],
          's': ['a', 'b', 'c'],
        });
        // Non-numeric column 's' triggers UnsupportedError
        check(mixedDf.toTensor).throws<UnsupportedError>();
        check(mixedDf.toMatrix).throws<UnsupportedError>();
        check(() => mixedDf.toTensor(columns: ['s']))
            .throws<UnsupportedError>();

        // Selected numeric columns map nulls to double.nan by default
        final mixedTensor = mixedDf.toTensor(columns: ['i', 'd']);
        check(mixedTensor.shape).deepEquals([3, 2]);
        check(mixedTensor.getValue([0, 0])).equals(10.0);
        check(mixedTensor.getValue([1, 0])).equals(20.0);
        check(mixedTensor.getValue([2, 0]).isNaN).isTrue;
        check(mixedTensor.getValue([0, 1])).equals(1.5);
        check(mixedTensor.getValue([1, 1]).isNaN).isTrue;
        check(mixedTensor.getValue([2, 1])).equals(3.5);

        // Custom nullValue
        final customNullTensor = mixedDf.toTensor(
          columns: ['i', 'd'],
          nullValue: -1.0,
        );
        check(customNullTensor.getValue([2, 0])).equals(-1.0);
        check(customNullTensor.getValue([1, 1])).equals(-1.0);

        final customNullMatrix = mixedDf.toMatrix(
          columns: ['i', 'd'],
          nullValue: 99.0,
        );
        check(customNullMatrix.get(2, 0)).equals(99.0);
        check(customNullMatrix.get(1, 1)).equals(99.0);

        // Non-numeric BoolSeries triggers UnsupportedError
        final boolDf = DataFrame.fromColumns({
          'b': [true, false, true],
        });
        check(boolDf.toTensor).throws<UnsupportedError>();
        check(boolDf.toMatrix).throws<UnsupportedError>();

        // Float64 target data type with TypedSeries<double> (allDoubleNonNull bulk paths)
        final doubleDf = DataFrame([
          Series.fromList('x', [1.0, 2.0, 3.0], type: DataType.float64),
          Series.fromList('y', [4.0, 5.0, 6.0], type: DataType.float64),
        ]);
        final multiDoubleTensor = doubleDf.toTensor();
        check(multiDoubleTensor.shape).deepEquals([3, 2]);
        check(multiDoubleTensor.getValue([0, 0])).equals(1.0);
        check(multiDoubleTensor.getValue([0, 1])).equals(4.0);

        final singleDoubleTensor = doubleDf.toTensor(columns: ['x']);
        check(singleDoubleTensor.shape).deepEquals([3, 1]);
        check(singleDoubleTensor.getValue([0, 0])).equals(1.0);

        // Float32 target data type
        final f32Tensor = df.toTensor(type: DataType.float32);
        check(f32Tensor.type).equals(DataType.float32);
        check(f32Tensor.getValue([0, 0])).equals(1.0);

        // Empty DataFrame
        final emptyDf = DataFrame([]);
        final emptyTensor = emptyDf.toTensor();
        check(emptyTensor.shape).deepEquals([0, 0]);
        final emptyMat = emptyDf.toMatrix();
        check(emptyMat.rowCount).equals(0);
        check(emptyMat.columnCount).equals(0);
      },
    );
  });

  group('GroupBy and Aggregations', () {
    test('single and multi-column group-by', () {
      final df = DataFrame.fromColumns({
        'dept': ['IT', 'HR', 'IT', 'HR', 'IT'],
        'salary': [100.0, 80.0, 120.0, 90.0, 110.0],
      });

      check(() => df.groupBy([])).throws<ArgumentError>();

      final grouped = df.groupBy(['dept']);
      final summary = grouped.aggregate({
        'salary': [
          Aggregation.count,
          Aggregation.mean,
          Aggregation.sum,
          Aggregation.min,
          Aggregation.max,
          Aggregation.standardDeviation,
          Aggregation.first,
          Aggregation.last,
        ],
      });

      check(summary.rowCount).equals(2);
      check(summary.columnNames).deepEquals([
        'dept',
        'salary_count',
        'salary_mean',
        'salary_sum',
        'salary_min',
        'salary_max',
        'salary_standardDeviation',
        'salary_first',
        'salary_last',
      ]);

      for (var row = 0; row < summary.rowCount; row++) {
        if (summary['dept'][row] == 'IT') {
          check(summary['salary_count'][row]).equals(3);
          check(summary['salary_sum'][row]).equals(330.0);
          check(summary['salary_mean'][row]).equals(110.0);
          check(summary['salary_min'][row]).equals(100.0);
          check(summary['salary_max'][row]).equals(120.0);
          check(summary['salary_first'][row]).equals(100.0);
          check(summary['salary_last'][row]).equals(110.0);
        } else if (summary['dept'][row] == 'HR') {
          check(summary['salary_count'][row]).equals(2);
          check(summary['salary_sum'][row]).equals(170.0);
          check(summary['salary_mean'][row]).equals(85.0);
        }
      }

      // Convenience methods
      final meanDf = grouped.mean();
      check(meanDf.columnNames).deepEquals(['dept', 'salary_mean']);

      final sumDf = grouped.sum();
      check(sumDf.columnNames).deepEquals(['dept', 'salary_sum']);

      final countDf = grouped.count();
      check(countDf.rowCount).equals(2);
    });
  });

  group('Relational Joins', () {
    test('inner, left, right, outer hash joins', () {
      final left = DataFrame.fromColumns({
        'id': [1, 2, 3],
        'name': ['Alice', 'Bob', 'Charlie'],
      });

      final right = DataFrame.fromColumns({
        'id': [2, 3, 4],
        'age': [25, 30, 35],
      });

      // Inner join
      final inner = left.join(right, on: ['id'], type: JoinType.inner);
      check(inner.rowCount).equals(2);
      check(inner['id'].toList()).deepEquals([2, 3]);
      check(inner['name'].toList()).deepEquals(['Bob', 'Charlie']);
      check(inner['age'].toList()).deepEquals([25, 30]);

      // Left join
      final leftJoined = left.join(right, on: ['id'], type: JoinType.left);
      check(leftJoined.rowCount).equals(3);
      check(leftJoined['id'].toList()).deepEquals([1, 2, 3]);
      check(leftJoined['age'].toList()).deepEquals([null, 25, 30]);

      // Right join
      final rightJoined = left.join(right, on: ['id'], type: JoinType.right);
      check(rightJoined.rowCount).equals(3);
      check(rightJoined['id'].toList()).deepEquals([2, 3, 4]);
      check(rightJoined['name'].toList()).deepEquals(['Bob', 'Charlie', null]);

      // Outer join
      final outerJoined = left.join(right, on: ['id'], type: JoinType.outer);
      check(outerJoined.rowCount).equals(4);
    });
  });

  group('CSV IO', () {
    test('streaming parse and serialization roundtrip', () {
      const csv = '''
name,age,salary,active
Alice,30,75000.5,true
Bob,25,50000.0,false
Charlie,,60000.0,true
''';

      final df = DataFrame.fromCsv(csv);
      check(df.rowCount).equals(3);
      check(df.columnCount).equals(4);
      check(df.columnNames).deepEquals(['name', 'age', 'salary', 'active']);

      // Type inference
      check(df['age'].type.name).equals('int32');
      check(df['salary'].type.name).equals('float64');
      check(df['active'].type.name).equals('boolean');
      check(df['name'].type.name).equals('string');

      // Null handling
      check(df['age'][2]).isNull;
      check(df['salary'][2]).equals(60000.0);

      // Serialization
      final exportedCsv = df.toCsv();
      final df2 = DataFrame.fromCsv(exportedCsv);
      check(df2.rowCount).equals(3);
      check(df2['name'].toList()).deepEquals(['Alice', 'Bob', 'Charlie']);
      check(df2['salary'].toList()).deepEquals([75000.5, 50000.0, 60000.0]);
    });

    test('multiline CSV with embedded newlines and escaped quotes', () {
      const csv = '''
id,desc,val
1,"line 1
line 2",10
2,"say ""hello""",20
''';
      final df = DataFrame.fromCsv(csv);
      check(df.rowCount).equals(2);
      check(df['desc'][0]).equals('line 1\nline 2');
      check(df['desc'][1]).equals('say "hello"');
      check(df['val'].toList()).deepEquals([10, 20]);
    });

    test('join does not match null keys', () {
      final left = DataFrame.fromColumns({
        'id': [1, null, 3],
        'v1': ['a', 'b', 'c'],
      });
      final right = DataFrame.fromColumns({
        'id': [1, null, 4],
        'v2': ['x', 'y', 'z'],
      });
      final inner = left.join(right, on: ['id'], type: JoinType.inner);
      check(inner.rowCount).equals(1);
      check(inner['id'].toList()).deepEquals([1]);
    });

    test('sortBy boolean column', () {
      final df = DataFrame.fromColumns({
        'name': ['A', 'B', 'C'],
        'flag': [true, false, true],
      });
      final sorted = df.sortBy('flag', ascending: true);
      check(sorted['flag'].toList()).deepEquals([false, true, true]);
    });

    test('TypedSeries empty list creation without error', () {
      final emptySeries = TypedSeries<double>.fromList('empty', []);
      check(emptySeries.length).equals(0);
      check(emptySeries.type.name).equals('float64');
    });

    test('DataFrame.fromRecords constructs from sparse record maps', () {
      final dfRows = DataFrame.fromRecords([
        {'id': 1, 'name': 'Alice'},
        {'id': 2, 'name': 'Bob'},
      ]);
      check(dfRows.rowCount).equals(2);
      check(dfRows['name'].toList()).deepEquals(['Alice', 'Bob']);
      check(DataFrame.fromRecords([]).rowCount).equals(0);
    });

    test('sortBy handles non-Comparable objects deterministically', () {
      final dfCustom = DataFrame.fromColumns({
        'obj': [Object(), Object()],
      });
      final sortedCustom = dfCustom.sortBy('obj');
      check(sortedCustom.rowCount).equals(2);
    });

    test('CSV header: false, CRLF, only nulls column, and escaping', () {
      const noHeaderCsv = '10,foo\r\n20,bar';
      final dfNoHeader = DataFrame.fromCsv(noHeaderCsv, header: false);
      check(dfNoHeader.columnNames).deepEquals(['col_0', 'col_1']);
      check(dfNoHeader.rowCount).equals(2);

      const nullColCsv = 'a,b\n1,\n2,null\n';
      final dfNullCol = DataFrame.fromCsv(nullColCsv);
      check(dfNullCol['b'].nullCount).equals(2);

      final dfEscaped = DataFrame.fromColumns({
        'text': ['hello, world', 'quote "test"', 'line1\nline2'],
      });
      final csvOut = dfEscaped.toCsv();
      check(csvOut).contains('"hello, world"');
      check(csvOut).contains('"quote ""test"""');
    });

    test(
      'join validates missing columns and preserves unmatched left nulls',
      () {
        final dfA = DataFrame.fromColumns({
          'k': [1, null],
        });
        final dfB = DataFrame.fromColumns({
          'k': [1],
        });
        check(() => dfA.join(dfB, on: ['missing'])).throws<ArgumentError>();
        check(() => dfA.join(dfB, on: ['k'], suffix: '_b')).returnsNormally();
        final dfBNoK = DataFrame.fromColumns({
          'other': [1],
        });
        check(() => dfA.join(dfBNoK, on: ['k'])).throws<ArgumentError>();

        final leftWithNull = dfA.join(dfB, on: ['k'], type: JoinType.left);
        check(leftWithNull.rowCount).equals(2);
        check(leftWithNull['k'][1]).isNull;
      },
    );

    test('Series.sort handles descending order on strings, bools, and ObjectSeries', () {
      final strSeries = Series<String?>.fromList('s', [
        'banana',
        'apple',
        null,
      ]);
      final strDesc = strSeries.sort(ascending: false);
      check(strDesc[0]).equals('banana');
      check(strDesc[1]).equals('apple');
      check(strDesc[2]).isNull;

      final boolSeries = Series<bool?>.fromList('b', [false, true, null]);
      final boolDesc = boolSeries.sort(ascending: false);
      check(boolDesc[0]).equals(true);
      check(boolDesc[1]).equals(false);

      final objSeries = ObjectSeries<int>.fromList('obj', [
        30,
        10,
        null,
        20,
      ], type: DataType.int32);
      final objAsc = objSeries.sort(ascending: true);
      check(objAsc.toList()).deepEquals([10, 20, 30, null]);
      final objDesc = objSeries.sort(ascending: false);
      check(objDesc.toList()).deepEquals([30, 20, 10, null]);
    });

    test('DataFrame constructor materializes lazy Iterable of Series once', () {
      var seriesCreationCount = 0;
      final lazyColumns = [1, 2].map((i) {
        seriesCreationCount++;
        return Series<int>.fromList('col$i', [i, i * 2]);
      });
      final df = DataFrame(lazyColumns);
      check(df.columnCount).equals(2);
      check(df.rowCount).equals(2);
      check(seriesCreationCount).equals(2);
    });
  });

  group('Tabular Transformations', () {
    test('rename columns', () {
      final df = DataFrame.fromColumns({
        'a': [1, 2],
        'b': [3, 4],
      });
      final renamed = df.rename({'a': 'first', 'b': 'second'});
      check(renamed.columnNames).deepEquals(['first', 'second']);
      check(renamed['first'].toList()).deepEquals([1, 2]);

      check(() => df.rename({'non_existent': 'x'})).throws<ArgumentError>();
    });

    test('concat DataFrames vertically', () {
      final df1 = DataFrame.fromColumns({
        'a': [1, 2],
        'b': ['x', 'y'],
      });
      final df2 = DataFrame.fromColumns({
        'a': [3, 4],
        'b': ['z', 'w'],
      });
      final combined = df1.concat(df2);
      check(combined.rowCount).equals(4);
      check(combined['a'].toList()).deepEquals([1, 2, 3, 4]);
      check(combined['b'].toList()).deepEquals(['x', 'y', 'z', 'w']);

      final mismatchedCols = DataFrame.fromColumns({
        'a': [5],
      });
      check(() => df1.concat(mismatchedCols)).throws<ArgumentError>();

      final mismatchedNames = DataFrame.fromColumns({
        'a': [5],
        'c': ['u'],
      });
      check(() => df1.concat(mismatchedNames)).throws<ArgumentError>();
    });

    test('dropNulls with and without subset', () {
      final df = DataFrame.fromColumns({
        'a': [1, null, 3, 4],
        'b': ['x', 'y', null, 'w'],
        'c': [10, 20, 30, 40],
      });

      // Default: drops any row with any null
      final droppedAll = df.dropNulls();
      check(droppedAll.rowCount).equals(2);
      check(droppedAll['a'].toList()).deepEquals([1, 4]);
      check(droppedAll['b'].toList()).deepEquals(['x', 'w']);

      // Subset on 'a' only: row 2 (which has null in 'b') is kept
      final droppedSubsetA = df.dropNulls(subset: ['a']);
      check(droppedSubsetA.rowCount).equals(3);
      check(droppedSubsetA['a'].toList()).deepEquals([1, 3, 4]);
      check(droppedSubsetA['b'].toList()).deepEquals(['x', null, 'w']);

      // Unknown subset column
      check(() => df.dropNulls(subset: ['unknown'])).throws<ArgumentError>();
    });

    test('fillNull replaces all null entries', () {
      final df = DataFrame.fromColumns({
        'a': [1, null, 3],
        'b': [10, 20, null],
      });
      final filled = df.fillNull(0);
      check(filled['a'].toList()).deepEquals([1, 0, 3]);
      check(filled['b'].toList()).deepEquals([10, 20, 0]);
    });

    test('fillNull on heterogeneous DataFrame and map of values', () {
      final df = DataFrame.fromColumns({
        'num': [1.5, null, 3.5],
        'str': ['a', null, 'c'],
      });
      // Single value that is compatible with num or str, or Map of column values:
      final filledMap = df.fillNull({'num': 0.0, 'str': 'missing'});
      check(filledMap['num'].toList()).deepEquals([1.5, 0.0, 3.5]);
      check(filledMap['str'].toList()).deepEquals(['a', 'missing', 'c']);

      // Int to double coercion on double column
      final filledDouble = df.fillNull(0, columns: ['num']);
      check(filledDouble['num'].toList()).deepEquals([1.5, 0.0, 3.5]);

      // Global fillNull with value only replaces compatible columns
      final filledStr = df.fillNull('missing');
      check(filledStr['num'].toList()).deepEquals([1.5, null, 3.5]);
      check(filledStr['str'].toList()).deepEquals(['a', 'missing', 'c']);
    });

    test('describe computes summary statistics for numeric columns', () {
      final df = DataFrame.fromColumns({
        'name': ['Alice', 'Bob', 'Charlie', 'David'],
        'val': [10.0, 20.0, 30.0, 40.0],
      });
      final stats = df.describe();
      check(stats.columnNames).deepEquals(['statistic', 'val']);
      check(
        stats['statistic'].toList(),
      ).deepEquals(['count', 'mean', 'std', 'min', '25%', '50%', '75%', 'max']);
      check(stats['val'][0]).equals(4.0); // count
      check(stats['val'][1]).equals(25.0); // mean
      check(stats['val'][3]).equals(10.0); // min
      check(stats['val'][4]).equals(17.5); // 25% percentile
      check(stats['val'][5]).equals(25.0); // median
      check(stats['val'][6]).equals(32.5); // 75% percentile
      check(stats['val'][7]).equals(40.0); // max
    });

    test('describe handles nullable numeric columns and ignores nulls', () {
      final df = DataFrame.fromColumns({
        'val': [10.0, null, 30.0, null],
      });
      final stats = df.describe();
      check(stats['val'][0]).equals(2.0); // non-null count
      check(stats['val'][1]).equals(20.0); // mean of 10 and 30
      check(stats['val'][3]).equals(10.0); // min
      check(stats['val'][7]).equals(30.0); // max
    });

    test('describe propagates NaN across summary statistics', () {
      final df = DataFrame.fromColumns({
        'val': [10.0, double.nan, 30.0],
      });
      final stats = df.describe();
      check(stats['val'][0]).equals(3.0);
      for (var i = 1; i <= 7; i++) {
        check((stats['val'][i] as double).isNaN).isTrue;
      }
    });

    test('describe returns double.nan for std when n == 1', () {
      final df = DataFrame.fromColumns({
        'val': [42.0],
      });
      final stats = df.describe();
      check(stats['val'][0]).equals(1.0);
      check(stats['val'][1]).equals(42.0);
      check((stats['val'][2] as double).isNaN).isTrue;
    });

    test('sample without replacement', () {
      final df = DataFrame.fromColumns({
        'a': [1, 2, 3, 4, 5],
        'b': ['u', 'v', 'w', 'x', 'y'],
      });
      final s = df.sample(3, random: math.Random(42));
      check(s.rowCount).equals(3);
      check(s.columnCount).equals(2);

      final fullSample = df.sample(5, random: math.Random(42));
      check(fullSample.rowCount).equals(5);

      final emptySample = df.sample(0);
      check(emptySample.rowCount).equals(0);

      check(() => df.sample(6)).throws<ArgumentError>();
      check(() => df.sample(-1)).throws<RangeError>();
    });

    test('sample with replacement', () {
      final df = DataFrame.fromColumns({
        'a': [1, 2],
      });
      final s = df.sample(10, replace: true, random: math.Random(42));
      check(s.rowCount).equals(10);
      for (var i = 0; i < 10; i++) {
        check([1, 2]).contains(s['a'][i] as int);
      }
    });

    test('concat promotes types without dynamic Series', () {
      final df1 = DataFrame([
        Series.fromList('a', [1, 2], type: DataType.int32),
      ]);
      final df2 = DataFrame([
        Series.fromList('a', [3.5, 4.5], type: DataType.float64),
      ]);
      final combined = df1.concat(df2);
      check(combined['a'].type).equals(DataType.float64);
      check(combined['a'].toList()).deepEquals([1.0, 2.0, 3.5, 4.5]);
      check(combined['a'].type).not(.it()..equals(DataType.dynamicType));
    });

    test('sortBy supports multiple columns and directions', () {
      final df = DataFrame.fromColumns({
        'dept': ['IT', 'HR', 'IT', 'HR'],
        'salary': [100.0, 80.0, 120.0, 90.0],
      });

      // Sort by dept ascending, then salary descending
      final sorted = df.sortBy(['dept', 'salary'], ascending: [true, false]);
      check(sorted['dept'].toList()).deepEquals(['HR', 'HR', 'IT', 'IT']);
      check(sorted['salary'].toList()).deepEquals([90.0, 80.0, 120.0, 100.0]);

      // Mismatched list lengths
      check(() => df.sortBy(['dept', 'salary'], ascending: [true]))
          .throws<ArgumentError>();
      check(() => df.sortBy(['dept'], nullsLast: [true, false]))
          .throws<ArgumentError>();
    });

    test('rejects duplicate column names and unions fromRecords keys', () {
      check(
        () => DataFrame([
          Series.fromList('a', [1, 2]),
          Series.fromList('a', [3, 4]),
        ]),
      ).throws<ArgumentError>();

      final dfRows = DataFrame.fromRecords([
        {'a': 1},
        {'a': 2, 'b': 'hello'},
      ]);
      check(dfRows.columnNames).deepEquals(['a', 'b']);
      check(dfRows['b'].toList()).deepEquals([null, 'hello']);
    });

    test('CSV 64-bit integer preservation', () {
      final dfCsv = DataFrame.fromCsv('id\n5000000000\n-5000000000');
      check(dfCsv['id'].type).equals(DataType.int64);
      check(dfCsv['id'].toList()).deepEquals([5000000000, -5000000000]);
    });

    test(
      'DataFrame equality, hashCode, toRecords, and toTensor edge cases',
      () {
        final dfA = DataFrame.fromColumns({
          'x': [1, 2],
          'y': ['a', 'b'],
        });
        final dfB = DataFrame.fromColumns({
          'x': [1, 2],
          'y': ['a', 'b'],
        });
        final dfC = DataFrame.fromColumns({
          'x': [1, 3],
          'y': ['a', 'b'],
        });
        check(dfA == dfB).isTrue;
        check(dfA.hashCode).equals(dfB.hashCode);
        check(dfA == dfC).isFalse;
        check(dfA.toRecords()).deepEquals([
          {'x': 1, 'y': 'a'},
          {'x': 2, 'y': 'b'},
        ]);
        check(dfA.toTensor).throws<UnsupportedError>();

        final dfObjNum = DataFrame([
          ObjectSeries<num>.fromList('n', [1.5, null], type: DataType.float64),
        ]);
        final tensor = dfObjNum.toTensor();
        check(tensor.getValue([0, 0])).equals(1.5);
        check(tensor.getValue([1, 0]).isNaN).isTrue;

        final dfFilled = DataFrame([
          Series<int>.fromList('no_nulls', [1, 2]),
          Series<int>.fromList('with_nulls', [null, 4]),
        ]).fillNull(0);
        check(dfFilled['no_nulls'].toList()).deepEquals([1, 2]);
        check(dfFilled['with_nulls'].toList()).deepEquals([0, 4]);
        check(() => dfA.sortBy(123)).throws<ArgumentError>();
      },
    );

    group('fromMatrix & fromTensor', () {
      test('fromMatrix with default and custom column names', () {
        final mat = Matrix<int>.fromRows([
          [1, 2, 3],
          [4, 5, 6],
        ]);
        final dfDefault = DataFrame.fromMatrix(mat);
        check(dfDefault.rowCount).equals(2);
        check(dfDefault.columnCount).equals(3);
        check(dfDefault.columnNames).deepEquals(['col_0', 'col_1', 'col_2']);
        check(dfDefault['col_0'].toList()).deepEquals([1, 4]);
        check(dfDefault['col_1'].toList()).deepEquals([2, 5]);
        check(dfDefault['col_2'].toList()).deepEquals([3, 6]);

        final dfCustom = DataFrame.fromMatrix(
          mat,
          columnNames: ['a', 'b', 'c'],
        );
        check(dfCustom.columnNames).deepEquals(['a', 'b', 'c']);
        check(dfCustom['a'].toList()).deepEquals([1, 4]);

        check(() => DataFrame.fromMatrix(mat, columnNames: ['a']))
            .throws<ArgumentError>();
      });

      test('fromTensor with default and custom column names', () {
        final tensor = Tensor<double>.fromObject([
          [10.0, 20.0],
          [30.0, 40.0],
          [50.0, 60.0],
        ]);
        final df = DataFrame.fromTensor(tensor);
        check(df.rowCount).equals(3);
        check(df.columnCount).equals(2);
        check(df.columnNames).deepEquals(['col_0', 'col_1']);
        check(df['col_0'].toList()).deepEquals([10.0, 30.0, 50.0]);
        check(df['col_1'].toList()).deepEquals([20.0, 40.0, 60.0]);

        final dfNamed = DataFrame.fromTensor(tensor, columnNames: ['x', 'y']);
        check(dfNamed.columnNames).deepEquals(['x', 'y']);

        check(() => DataFrame.fromTensor(tensor, columnNames: ['x']))
            .throws<ArgumentError>();

        final rank1Tensor = Tensor<int>.fromObject([1, 2, 3]);
        check(() => DataFrame.fromTensor(rank1Tensor)).throws<ArgumentError>();
      });

      test('fromMatrix and fromTensor construct unboxed TypedSeries, BoolSeries, and StringSeries', () {
        final f64Mat = Matrix<double>.fromRows([
          [1.5, 2.5],
          [3.5, 4.5],
        ]);
        final dfF64 = DataFrame.fromMatrix(f64Mat);
        check(dfF64['col_0']).isA<TypedSeries<double>>();
        check((dfF64['col_0'] as TypedSeries<double>).data).isA<Float64List>();

        final boolTensor = Tensor<bool>.fromObject([
          [true, false],
          [false, true],
        ]);
        final dfBool = DataFrame.fromTensor(boolTensor);
        check(dfBool['col_0']).isA<BoolSeries>();
        check(dfBool['col_0'].toList()).deepEquals([true, false]);

        final strMat = Matrix<String>.fromRows([
          ['foo', 'bar'],
          ['baz', 'qux'],
        ]);
        final dfStr = DataFrame.fromMatrix(strMat);
        check(dfStr['col_0']).isA<StringSeries>();
        check(dfStr['col_0'].toList()).deepEquals(['foo', 'baz']);
      });
    });

    group('dropDuplicates', () {
      test('removes full row duplicates keeping first or last', () {
        final df = DataFrame.fromColumns({
          'a': [1, 1, 2, 1],
          'b': ['x', 'x', 'y', 'x'],
        });
        final dfFirst = df.dropDuplicates();
        check(dfFirst.rowCount).equals(2);
        check(dfFirst['a'].toList()).deepEquals([1, 2]);
        check(dfFirst['b'].toList()).deepEquals(['x', 'y']);

        final dfLast = df.dropDuplicates(keepFirst: false);
        check(dfLast.rowCount).equals(2);
        check(dfLast['a'].toList()).deepEquals([2, 1]);
        check(dfLast['b'].toList()).deepEquals(['y', 'x']);
      });

      test('removes duplicates considering subset of columns', () {
        final df = DataFrame.fromColumns({
          'name': ['Alice', 'Bob', 'Alice', 'Charlie'],
          'age': [25, 30, 26, 35],
        });
        final dfUniqueNames = df.dropDuplicates(subset: ['name']);
        check(dfUniqueNames.rowCount).equals(3);
        check(dfUniqueNames['name'].toList())
            .deepEquals(['Alice', 'Bob', 'Charlie']);
        check(dfUniqueNames['age'].toList()).deepEquals([25, 30, 35]);

        final dfUniqueLast = df.dropDuplicates(
          subset: ['name'],
          keepFirst: false,
        );
        check(dfUniqueLast['name'].toList())
            .deepEquals(['Bob', 'Alice', 'Charlie']);
        check(dfUniqueLast['age'].toList()).deepEquals([30, 26, 35]);
      });

      test('empty dataframe edge case', () {
        final dfEmpty = DataFrame([]);
        check(dfEmpty.dropDuplicates().rowCount).equals(0);
      });

      test('removes duplicate rows containing NaN and -0.0', () {
        final df = DataFrame.fromColumns({
          'a': [double.nan, double.nan, -0.0, 0.0, 1.0],
          'b': ['x', 'x', 'y', 'y', 'z'],
        });
        final dedup = df.dropDuplicates();
        check(dedup.rowCount).equals(3);
        check(dedup['b'].toList()).deepEquals(['x', 'y', 'z']);
      });
    });

    group('melt & pivot', () {
      test('melt unpivots wide dataframe to long format', () {
        final df = DataFrame.fromColumns({
          'id': [1, 2],
          'height': [170, 180],
          'weight': [65, 80],
        });
        final melted = df.melt(idColumns: ['id']);
        check(melted.rowCount).equals(4);
        check(melted.columnNames).deepEquals(['id', 'variable', 'value']);
        check(melted['id'].toList()).deepEquals([1, 2, 1, 2]);
        check(melted['variable'].toList())
            .deepEquals(['height', 'height', 'weight', 'weight']);
        check(melted['value'].toList()).deepEquals([170, 180, 65, 80]);

        // Explicit valueVars and custom names
        final meltedCustom = df.melt(
          idColumns: ['id'],
          valueColumns: ['height'],
          variableName: 'metric',
          valueName: 'measurement',
        );
        check(meltedCustom.rowCount).equals(2);
        check(meltedCustom.columnNames)
            .deepEquals(['id', 'metric', 'measurement']);
        check(meltedCustom['measurement'].toList()).deepEquals([170, 180]);

        // Missing column throws ArgumentError
        check(() => df.melt(idColumns: ['nonexistent']))
            .throws<ArgumentError>();
        check(() => df.melt(idColumns: ['id'], valueColumns: ['nonexistent']))
            .throws<ArgumentError>();

        // 0-row DataFrame preserves value DataType
        final emptyDf = DataFrame([
          Series.fromList('id', <int>[], type: DataType.int32),
          Series.fromList('height', <double>[], type: DataType.float64),
        ]);
        final emptyMelted = emptyDf.melt(idColumns: ['id']);
        check(emptyMelted.rowCount).equals(0);
        check(emptyMelted['value'].type).equals(DataType.float64);

        // Mixed integer and float value columns promote to float64
        final mixedDf = DataFrame([
          Series.fromList('id', [1, 2]),
          Series.fromList('i_val', [10, 20], type: DataType.int32),
          Series.fromList('f_val', [1.5, 2.5], type: DataType.float64),
        ]);
        final mixedMelted = mixedDf.melt(
          idColumns: ['id'],
          valueColumns: ['i_val', 'f_val'],
        );
        check(mixedMelted.rowCount).equals(4);
        check(mixedMelted['value'].type).equals(DataType.float64);
        check(mixedMelted['value'].toList()).deepEquals([10.0, 20.0, 1.5, 2.5]);
      });

      test('pivot reshapes long dataframe to wide format', () {
        final df = DataFrame.fromColumns({
          'date': ['2026-01-01', '2026-01-01', '2026-01-02', '2026-01-02'],
          'city': ['NYC', 'LA', 'NYC', 'LA'],
          'temp': [32, 65, 35, 68],
        });
        final pivoted = df.pivot(
          index: 'date',
          columns: 'city',
          values: 'temp',
        );
        check(pivoted.rowCount).equals(2);
        check(pivoted.columnNames).deepEquals(['date', 'NYC', 'LA']);
        check(pivoted['date'].toList())
            .deepEquals(['2026-01-01', '2026-01-02']);
        check(pivoted['NYC'].toList()).deepEquals([32, 35]);
        check(pivoted['LA'].toList()).deepEquals([65, 68]);
      });

      test('pivot with aggregation on duplicate index-column combinations', () {
        final df = DataFrame.fromColumns({
          'item': ['apple', 'apple', 'banana', 'apple'],
          'store': ['A', 'A', 'A', 'B'],
          'sales': [10, 20, 5, 15],
        });

        // Without aggregation, duplicates throw ArgumentError
        check(() => df.pivot(index: 'item', columns: 'store', values: 'sales'))
            .throws<ArgumentError>();

        // With aggregation (sum)
        final aggregated = df.pivot(
          index: 'item',
          columns: 'store',
          values: 'sales',
          aggregate: (values) => values.cast<num>().reduce((a, b) => a + b),
        );
        check(aggregated.rowCount).equals(2);
        check(aggregated.columnNames).deepEquals(['item', 'A', 'B']);
        check(aggregated['item'].toList()).deepEquals(['apple', 'banana']);
        check(aggregated['A'].toList()).deepEquals([30, 5]);
        check(aggregated['B'].toList()).deepEquals([15, null]);
      });

      test('pivot groups duplicate NaN and -0.0 index and column keys', () {
        final df = DataFrame.fromColumns({
          'idx': [double.nan, double.nan, 1.0],
          'col': ['a', 'a', 'b'],
          'val': [10, 20, 30],
        });
        final pivoted = df.pivot(
          index: 'idx',
          columns: 'col',
          values: 'val',
          aggregate: (values) => values.cast<num>().reduce((a, b) => a + b),
        );
        check(pivoted.rowCount).equals(2);
        check(pivoted['a'].toList().sublist(0, 1)).deepEquals([30]);
      });

      test(
        'pivot preserves valCol.type when aggregate is null on all-null cells',
        () {
          final df = DataFrame([
            Series.fromList('id', [1, 2]),
            Series.fromList('category', ['A', 'B']),
            Series.fromList('val', <int?>[null, null], type: DataType.int32),
          ]);
          final pivoted = df.pivot(
            index: 'id',
            columns: 'category',
            values: 'val',
          );
          check(pivoted.columnCount).equals(3);
          check(pivoted['A'].type).equals(DataType.int32);
          check(pivoted['B'].type).equals(DataType.int32);
        },
      );

      test(
        'validates collisions in melt/pivot and new convenience helpers',
        () {
          final emptyDf = DataFrame.fromColumns({'a': <int>[]});
          check(emptyDf.isEmpty).isTrue;
          check(emptyDf.isNotEmpty).isFalse;
          check(emptyDf.containsColumn('a')).isTrue;
          check(emptyDf.containsColumn('missing')).isFalse;
          check(() => emptyDf.columns.add(Series.fromList('x', <int>[])))
              .throws<UnsupportedError>();
          check(() => emptyDf.sample(1, replace: true)).throws<ArgumentError>();
          check(() => emptyDf.dropDuplicates(subset: ['missing']))
              .throws<ArgumentError>();

          final tsvDf = DataFrame.fromTsv('a\tb\n1\tx\n2\ty\n');
          check(tsvDf.rowCount).equals(2);
          check(tsvDf['a'].toList()).deepEquals([1, 2]);
          check(tsvDf['b'].toList()).deepEquals(['x', 'y']);

          final meltDf = DataFrame.fromColumns({
            'id': [1],
            'val': [2],
          });
          check(() => meltDf.melt(idColumns: ['id', 'id']))
              .throws<ArgumentError>();
          check(() => meltDf.melt(idColumns: ['id'], variableName: 'id'))
              .throws<ArgumentError>();
          check(() => meltDf.melt(idColumns: ['id'], valueName: 'id'))
              .throws<ArgumentError>();
          check(
            () => meltDf.melt(
              idColumns: ['id'],
              variableName: 'v',
              valueName: 'v',
            ),
          ).throws<ArgumentError>();

          final nullDf = DataFrame.fromColumns({
            'a': [1, null],
            'b': ['x', null],
          });
          final unchangedMap = nullDf.fillNull({'other': 99, 'a': null});
          check(unchangedMap['a'].toList()).deepEquals([1, null]);

          final pivotCollision = DataFrame.fromColumns({
            'id': [1],
            'k': ['id'],
            'v': [10],
          });
          check(
            () => pivotCollision.pivot(index: 'id', columns: 'k', values: 'v'),
          ).throws<ArgumentError>();

          check(() => meltDf.fillNull(0, columns: ['missing']))
              .throws<ArgumentError>();
          check(() => meltDf.sortBy('id', ascending: 'bad'))
              .throws<ArgumentError>();
          check(() => meltDf.sortBy('id', nullsLast: 'bad'))
              .throws<ArgumentError>();

          final badObjDf = DataFrame([
            ObjectSeries<Object?>.fromList('a', ['bad']),
          ]);
          check(badObjDf.toTensor).throws<UnsupportedError>();

          final numTypedDf = DataFrame([
            TypedSeries<num>.fromList('a', [1, 2.5], type: DataType.numeric),
          ]);
          final numTensor = numTypedDf.toTensor();
          check(numTensor.get2D(0, 0)).equals(1.0);
          check(numTensor.get2D(1, 0)).equals(2.5);

          final fromAnyMatrix = DataFrame.fromMatrix(
            Matrix<Object?>.fromRows([
              ['x'],
              ['y'],
            ], type: DataType.object),
          );
          check(fromAnyMatrix.rowCount).equals(2);
          check(fromAnyMatrix['col_0'].toList()).deepEquals(['x', 'y']);

          final fromNumMatrix = DataFrame.fromMatrix(
            Matrix<num>.fromRows([
              [1],
              [2.5],
            ], type: DataType.numeric),
          );
          check(fromNumMatrix['col_0'].toList()).deepEquals([1, 2.5]);

          final hugeDf = DataFrame.fromColumns({
            'big': [1e308, 1e308],
          });
          final desc = hugeDf.describe();
          check(desc['big'][1] as double).isCloseTo(1e308, 1e294);
          check(desc['big'][2]).equals(0.0);
          check(desc['big'][4] as double).isCloseTo(1e308, 1e294);

          final dfFill = DataFrame.fromColumns({
            'i': [1, null, 3],
          });
          check(dfFill.fillNull('not_a_number')['i'].toList())
              .deepEquals([1, null, 3]);
          check(dfFill.sample(2).rowCount).equals(2);

          final nonNumericObjDf = DataFrame([
            ObjectSeries<Object?>.fromList('o', [1, 'bad']),
          ]);
          check(nonNumericObjDf.toTensor).throws<UnsupportedError>();

          final typedNumBadElemDf = DataFrame([
            ObjectSeries<Object?>(
              name: 'o',
              data: [1, 'bad'],
              type: DataType.numeric,
            ),
          ]);
          check(typedNumBadElemDf.toTensor).throws<UnsupportedError>();
        },
      );
    });

    group('withColumns and BoolSeries filter', () {
      test(
        'withColumns replaces existing columns in-place and appends new ones',
        () {
          final df = DataFrame.fromColumns({
            'a': [1, 2, 3],
            'b': [10, 20, 30],
          });
          final updated = df.withColumns([
            Series<int>.fromList('b', [100, 200, 300]),
            Series<String>.fromList('c', ['x', 'y', 'z']),
          ]);
          check(updated.columnNames).deepEquals(['a', 'b', 'c']);
          check(updated['b'].toList()).deepEquals([100, 200, 300]);
          check(updated['c'].toList()).deepEquals(['x', 'y', 'z']);
        },
      );

      test('withColumns returns same DataFrame when empty and works on empty DataFrame', () {
        final df = DataFrame.fromColumns({
          'a': [1, 2],
        });
        check(df.withColumns(const [])).identicalTo(df);
        final built = DataFrame([]).withColumns([
          Series<int>.fromList('x', [1, 2]),
          Series<int>.fromList('y', [3, 4]),
        ]);
        check(built.columnNames).deepEquals(['x', 'y']);
        check(built.rowCount).equals(2);
      });

      test('withColumns throws ArgumentError on mismatched series lengths', () {
        final df = DataFrame.fromColumns({
          'a': [1, 2, 3],
        });
        check(
          () => df.withColumns([
            Series<int>.fromList('b', [10, 20]),
          ]),
        ).throws<ArgumentError>();
        check(
          () => DataFrame([]).withColumns([
            Series<int>.fromList('x', [1, 2]),
            Series<int>.fromList('y', [3]),
          ]),
        ).throws<ArgumentError>();
      });

      test('filter treats null entries in BoolSeries as false', () {
        final df = DataFrame.fromColumns({
          'id': [1, 2, 3, 4],
          'score': [10.0, null, 30.0, 5.0],
        });
        final mask = (df['score'] as Series<num>) >= 10.0;
        check(mask.toList()).deepEquals([true, null, true, false]);
        final filtered = df.filter(mask);
        check(filtered['id'].toList()).deepEquals([1, 3]);
      });

      test('explode expands list elements and duplicates other columns', () {
        final df = DataFrame.fromColumns({
          'id': [1, 2],
          'tags': [
            ['a', 'b'],
            ['c'],
          ],
        });
        final exploded = df.explode('tags');
        check(exploded.rowCount).equals(3);
        check(exploded['id'].toList()).deepEquals([1, 1, 2]);
        check(exploded['tags'].toList()).deepEquals(['a', 'b', 'c']);
        check(exploded['tags']).isA<StringSeries>();
      });

      test('explode preserves null and empty lists as null rows', () {
        final df = DataFrame.fromColumns({
          'id': [1, 2, 3],
          'nums': [
            <int>[],
            null,
            [10, 20],
          ],
        });
        final exploded = df.explode('nums');
        check(exploded.rowCount).equals(4);
        check(exploded['id'].toList()).deepEquals([1, 2, 3, 3]);
        check(exploded['nums'].toList()).deepEquals([null, null, 10, 20]);
      });

      test('explode throws ArgumentError on missing column', () {
        final df = DataFrame.fromColumns({
          'id': [1, 2],
        });
        check(() => df.explode('missing')).throws<ArgumentError>();
      });
    });
  });
}
