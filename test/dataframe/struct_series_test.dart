import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('StructSeries construction and access', () {
    test('constructs from child series and reads row records', () {
      final point = StructSeries(
        name: 'point',
        fields: [
          Series<double>.fromList('x', [1.0, 2.0, 3.0]),
          Series<double>.fromList('y', [4.0, null, 6.0]),
        ],
      );

      check(point.name).equals('point');
      check(point.length).equals(3);
      check(point.fieldCount).equals(2);
      check(point.fieldNames).deepEquals(['x', 'y']);
      check(point.containsField('x')).isTrue;
      check(point.containsField('z')).isFalse;
      check(point.nullCount).equals(0);
      check(point.field('x').toList()).deepEquals([1.0, 2.0, 3.0]);
      check(point.fieldAt(1).toList()).deepEquals([4.0, null, 6.0]);
      check(point[0]).isNotNull().deepEquals({'x': 1.0, 'y': 4.0});
      check(point[1]).isNotNull().deepEquals({'x': 2.0, 'y': null});
      check(() => point.field('missing')).throws<ArgumentError>();
    });

    test('fromRecords builds columnar fields, nulls, and nested structs', () {
      final people = StructSeries.fromRecords('person', [
        {
          'name': 'Ada',
          'age': 36,
          'addr': {'city': 'London', 'zip': 1000},
        },
        null,
        {
          'name': 'Grace',
          'addr': {'city': 'NYC', 'zip': 10001},
        },
      ]);

      check(people.length).equals(3);
      check(people.nullCount).equals(1);
      check(people.isNull(1)).isTrue;
      check(people[1]).isNull;
      check(people.field('addr')).isA<StructSeries>();
      check(people[0]).isNotNull().deepEquals({
        'name': 'Ada',
        'age': 36,
        'addr': {'city': 'London', 'zip': 1000},
      });
      check(people[2]).isNotNull().deepEquals({
        'name': 'Grace',
        'age': null,
        'addr': {'city': 'NYC', 'zip': 10001},
      });
    });

    test('fromDataFrame and unnest preserve columns and propagate nulls', () {
      final df = DataFrame.fromColumns({
        'a': [1, 2, 3],
        'b': ['x', 'y', 'z'],
      });
      final s = StructSeries.fromDataFrame('pair', df);
      check(s.length).equals(3);
      final unnested = s.unnest();
      check(unnested.columnNames).deepEquals(['a', 'b']);
      check(unnested['a'].toList()).deepEquals([1, 2, 3]);

      final mask = ValidityMask(3)..setNull(1);
      final nullableStruct = StructSeries.fromDataFrame('pair', df, mask: mask);
      final unnestedNullable = nullableStruct.unnest();
      check(unnestedNullable['a'].toList()).deepEquals([1, null, 3]);
      check(unnestedNullable['b'].toList()).deepEquals(['x', null, 'z']);
    });

    test('supports zero-field structs and validates schema constraints', () {
      final empty = StructSeries(name: 'empty', fields: const []);
      check(empty.length).equals(0);
      check(empty.fieldCount).equals(0);

      check(
        () => StructSeries(
          name: 'dup',
          fields: [
            Series<int>.fromList('a', [1]),
            Series<int>.fromList('a', [2]),
          ],
        ),
      ).throws<ArgumentError>();

      check(
        () => StructSeries(
          name: 'mismatch',
          fields: [
            Series<int>.fromList('a', [1, 2]),
            Series<int>.fromList('b', [3]),
          ],
        ),
      ).throws<ArgumentError>();

      check(
        () => StructSeries(
          name: 'badMask',
          fields: [
            Series<int>.fromList('a', [1, 2]),
          ],
          mask: ValidityMask(3),
        ),
      ).throws<ArgumentError>();
    });
  });

  group('StructSeries transformations', () {
    final s = StructSeries.fromRecords('rec', [
      {'k': 2, 'v': 'b'},
      null,
      {'k': 1, 'v': 'a'},
      {'k': 2, 'v': 'a'},
    ]);

    test('filter, slice, permute, rename', () {
      final filtered = s.filter(
        BoolSeries(name: 'm', data: [true, true, false, true]),
      );
      check(filtered.length).equals(3);
      check(filtered[0]).isNotNull().deepEquals({'k': 2, 'v': 'b'});
      check(filtered[1]).isNull;
      check(filtered[2]).isNotNull().deepEquals({'k': 2, 'v': 'a'});

      final sliced = s.slice(1, 3);
      check(sliced.length).equals(2);
      check(sliced[0]).isNull;
      check(sliced[1]).isNotNull().deepEquals({'k': 1, 'v': 'a'});

      final permuted = s.permute([2, 1, 0]);
      check(permuted[0]).isNotNull().deepEquals({'k': 1, 'v': 'a'});
      check(permuted[1]).isNull;
      check(permuted[2]).isNotNull().deepEquals({'k': 2, 'v': 'b'});

      check(s.rename('renamed').name).equals('renamed');
    });

    test('fillNull, sort, concat, and null numeric stats', () {
      final filled = s.fillNull({'k': 0, 'v': 'missing'});
      check(filled.nullCount).equals(0);
      check(filled[1]).isNotNull().deepEquals({'k': 0, 'v': 'missing'});

      final sorted = s.sort();
      check(sorted[0]).isNotNull().deepEquals({'k': 1, 'v': 'a'});
      check(sorted[1]).isNotNull().deepEquals({'k': 2, 'v': 'a'});
      check(sorted[2]).isNotNull().deepEquals({'k': 2, 'v': 'b'});
      check(sorted[3]).isNull;

      final other = StructSeries.fromRecords('rec', [
        {'k': 5, 'v': 'e'},
      ]);
      final combined = s.concat(other) as StructSeries;
      check(combined.length).equals(5);
      check(combined[4]).isNotNull().deepEquals({'k': 5, 'v': 'e'});
      check(combined.isNull(1)).isTrue;

      check(s.min).isNull;
      check(s.max).isNull;
      check(s.sum).isNull;
      check(s.mean).isNull;
      check(s.median).isNull;
      check(s.variance()).isNull;
      check(s.standardDeviation()).isNull;
      check(s.quantile(0.5)).isNull;
    });
  });

  group('StructSeries Arrow IPC round-trip', () {
    test(
      'round-trips flat and nested StructSeries in stream and file formats',
      () {
        final structCol = StructSeries.fromRecords('geo', [
          {
            'city': 'Zurich',
            'coords': {'lat': 47.3769, 'lon': 8.5417},
          },
          null,
          {
            'city': 'Bern',
            'coords': {'lat': 46.9480, 'lon': null},
          },
        ]);
        final df = DataFrame([
          Series<int>.fromList('id', [1, 2, 3]),
          structCol,
        ]);

        for (final format in ArrowFormat.values) {
          for (final comp in ArrowCompression.values) {
            final bytes = ArrowIpc.encode(
              df,
              format: format,
              compression: comp,
            );
            final decoded = ArrowIpc.decode(bytes);
            check(decoded.rowCount).equals(3);
            check(decoded.column('geo')).isA<StructSeries>();
            final decStruct = decoded.column('geo') as StructSeries;
            check(decStruct.nullCount).equals(1);
            check(decStruct[0]).isNotNull().deepEquals({
              'city': 'Zurich',
              'coords': {'lat': 47.3769, 'lon': 8.5417},
            });
            check(decStruct[1]).isNull;
            check(decStruct[2]).isNotNull().deepEquals({
              'city': 'Bern',
              'coords': {'lat': 46.9480, 'lon': null},
            });
          }
        }
      },
    );

    test('round-trips multi-batch StructSeries and empty StructSeries', () {
      final b1 = DataFrame([
        StructSeries.fromRecords('s', [
          {'a': 1, 'b': 'x'},
        ]),
      ]);
      final b2 = DataFrame([
        StructSeries.fromRecords('s', [
          null,
          {'a': 2, 'b': 'y'},
        ]),
      ]);
      final bytes = ArrowIpc.encodeBatches([b1, b2]);
      final decoded = ArrowIpc.decode(bytes);
      check(decoded.rowCount).equals(3);
      final s = decoded.column('s') as StructSeries;
      check(s[0]).isNotNull().deepEquals({'a': 1, 'b': 'x'});
      check(s[1]).isNull;
      check(s[2]).isNotNull().deepEquals({'a': 2, 'b': 'y'});

      final empty = DataFrame([
        StructSeries(
          name: 'empty_s',
          fields: [Series<int>.fromList('x', const [])],
        ),
      ]);
      final decEmpty = ArrowIpc.decode(ArrowIpc.encode(empty));
      check(decEmpty.rowCount).equals(0);
      check(decEmpty.column('empty_s')).isA<StructSeries>();
    });

    test('supports structural equality and hashCode across nested structs', () {
      final a = StructSeries.fromRecords('outer', [
        {
          'a': 1,
          'inner': {'x': 10.0, 'y': 'hi'},
        },
        null,
        {
          'a': null,
          'inner': {'x': double.nan, 'y': null},
        },
      ]);
      final b = StructSeries.fromRecords('outer', [
        {
          'a': 1,
          'inner': {'x': 10.0, 'y': 'hi'},
        },
        null,
        {
          'a': null,
          'inner': {'x': double.nan, 'y': null},
        },
      ]);
      final diff = StructSeries.fromRecords('outer', [
        {
          'a': 2,
          'inner': {'x': 10.0, 'y': 'hi'},
        },
        null,
        {
          'a': null,
          'inner': {'x': double.nan, 'y': null},
        },
      ]);

      check(a == b).isTrue;
      check(a.hashCode).equals(b.hashCode);
      check(a == diff).isFalse;

      // Full DataFrame equality after Arrow IPC round-trip.
      final df = DataFrame([a]);
      final rt = DataFrame.fromArrowIpc(
        df.toArrowIpc(compression: ArrowCompression.zstd),
      );
      check(rt == df).isTrue;
    });

    test('supports explicit fieldNames, iterable inputs, nested unnest/fillNull, sort nulls, and mismatched concat/filter', () {
      // Non-list Iterable records + explicit fieldNames.
      final fromIter = StructSeries.fromRecords(
        's',
        [
          {'b': 2, 'a': 1},
          null,
        ].map((e) => e),
        fieldNames: const ['a', 'b'],
      );
      check(fromIter.fieldNames).deepEquals(['a', 'b']);

      // Duplicate fieldNames error.
      check(
        () => StructSeries.fromRecords(
          's',
          const [],
          fieldNames: const ['a', 'a'],
        ),
      ).throws<ArgumentError>();

      // Non-list Iterable fields + empty fields with mask.
      final emptyMask = ValidityMask(2)..setNull(0);
      final emptyStruct = StructSeries(
        name: 'empty',
        fields: const <Series<Object?>>[].map((f) => f),
        mask: emptyMask,
      );
      check(emptyStruct.length).equals(2);
      check(emptyStruct.isNull(0)).isTrue;

      // Filter length mismatch error.
      check(() => fromIter.filter(BoolSeries.fromList('c', const [true])))
          .throws<ArgumentError>();

      // fillNull on non-null struct returns identical, and DataFrame.fillNull invokes tryFillNull.
      final noNulls = StructSeries.fromRecords('clean', [
        {'x': 1},
      ]);
      check(identical(noNulls.fillNull({'x': 0}), noNulls)).isTrue;

      // Nested struct unnest with parent nulls + nested struct fillNull.
      final nested = StructSeries.fromRecords('outer', [
        {
          'a': 1,
          'inner': {'x': 10, 'y': 'ok'},
        },
        null,
        {'a': 2, 'inner': null},
      ]);
      final unnested = nested.unnest();
      check(unnested.column('a')[1]).isNull;
      final innerCol = unnested.column('inner') as StructSeries;
      check(innerCol.isNull(1)).isTrue;
      check(innerCol.isNull(2)).isTrue;

      final filled = nested.fillNull({
        'a': 0,
        'inner': {'x': -1, 'y': 'none'},
      });
      check(filled[1]).isNotNull().deepEquals({
        'a': 0,
        'inner': {'x': -1, 'y': 'none'},
      });
      final dfFilled = DataFrame([nested]).fillNull({
        'outer': {
          'a': 0,
          'inner': {'x': -1, 'y': 'none'},
        },
      });
      check((dfFilled.column('outer') as StructSeries).nullCount).equals(0);

      // concat with non-matching schema falls back to ObjectSeries via super.concat.
      final otherSchema = StructSeries.fromRecords('other', [
        {'z': 9},
      ]);
      final concated = noNulls.concat(otherSchema);
      check(concated.length).equals(2);

      // sort with multiple null rows and null child fields (nullsLast true & false).
      final withNulls = StructSeries.fromRecords('s', [
        null,
        {'a': null, 'b': 2},
        {'a': 1, 'b': 1},
        null,
        {'a': null, 'b': 1},
        {'a': 1, 'b': null},
      ]);
      final sortedLast = withNulls.sort(ascending: true, nullsLast: true);
      check(sortedLast.isNull(4)).isTrue;
      check(sortedLast.isNull(5)).isTrue;
      final sortedFirst = withNulls.sort(ascending: false, nullsLast: false);
      check(sortedFirst.isNull(0)).isTrue;
      check(sortedFirst.isNull(1)).isTrue;
    });
  });
}
