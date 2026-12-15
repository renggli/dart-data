import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('StringSeries', () {
    test('constructs from nullable string list', () {
      final series = StringSeries.fromList('names', [
        'Alice',
        null,
        'Bob',
        '',
        'Charlie 🚀',
      ]);

      check(series.name).equals('names');
      check(series.length).equals(5);
      check(series.hasNulls).isTrue;
      check(series.nullCount).equals(1);
      check(series.type).equals(DataType.string);

      check(series[0]).equals('Alice');
      check(series[1]).isNull;
      check(series[2]).equals('Bob');
      check(series[3]).equals('');
      check(series[4]).equals('Charlie 🚀');
    });

    test('getBytes returns correct zero-copy UTF-8 bytes', () {
      final raw = ['Hello', null, 'World', ''];
      final series = StringSeries.fromList('text', raw);

      final b0 = series.getBytes(0);
      check(utf8.decode(b0)).equals('Hello');

      final b1 = series.getBytes(1); // null
      check(b1.isEmpty).isTrue;

      final b2 = series.getBytes(2);
      check(utf8.decode(b2)).equals('World');

      final b3 = series.getBytes(3); // empty
      check(b3.isEmpty).isTrue;

      // Out of bounds throws RangeError
      check(() => series.getBytes(-1)).throws<RangeError>();
      check(() => series.getBytes(10)).throws<RangeError>();
    });

    test('filter subsets bytes and offsets correctly', () {
      final series = StringSeries.fromList('fruits', [
        'Apple',
        'Banana',
        null,
        'Date',
        'Elderberry',
      ]);

      // Keep Banana, null, Elderberry
      final filtered = series.filter(
        BoolSeries.fromList('m', [false, true, true, false, true]),
      ) as StringSeries;

      check(filtered.length).equals(3);
      check(filtered[0]).equals('Banana');
      check(filtered[1]).isNull;
      check(filtered[2]).equals('Elderberry');
      check(filtered.nullCount).equals(1);

      check(utf8.decode(filtered.getBytes(0))).equals('Banana');
      check(filtered.getBytes(1).isEmpty).isTrue;
      check(utf8.decode(filtered.getBytes(2))).equals('Elderberry');
    });

    test('slice creates subview with adjusted offsets', () {
      final series = StringSeries.fromList('data', ['A', 'B', null, 'D', 'E']);

      final sliced = series.slice(1, 4) as StringSeries;
      check(sliced.length).equals(3);
      check(sliced[0]).equals('B');
      check(sliced[1]).isNull;
      check(sliced[2]).equals('D');

      check(sliced.offsets[0]).equals(0);
      check(sliced.offsets.last).equals(sliced.bytes.length);

      // Slice without nulls normalizes mask to null
      final nonNullSlice = series.slice(0, 2) as StringSeries;
      check(nonNullSlice.hasNulls).isFalse;
      check(nonNullSlice.nullCount).equals(0);
      check(nonNullSlice.mask).isNull;

      // Empty slice
      final empty = series.slice(2, 2) as StringSeries;
      check(empty.length).equals(0);
      check(empty.bytes.isEmpty).isTrue;
    });

    test('sort orders lexicographically with nulls last', () {
      final series = StringSeries.fromList('s', [
        'zebra',
        null,
        'apple',
        'mango',
      ]);

      final sortedAsc = series.sort() as StringSeries;
      check(sortedAsc.toList()).deepEquals(['apple', 'mango', 'zebra', null]);

      final sortedAscNullsFirst =
          series.sort(ascending: true, nullsLast: false) as StringSeries;
      check(sortedAscNullsFirst.toList())
          .deepEquals([null, 'apple', 'mango', 'zebra']);

      final sortedDesc = series.sort(ascending: false) as StringSeries;
      check(sortedDesc.toList()).deepEquals(['zebra', 'mango', 'apple', null]);

      final sortedDescNullsFirst =
          series.sort(ascending: false, nullsLast: false) as StringSeries;
      check(sortedDescNullsFirst.toList())
          .deepEquals([null, 'zebra', 'mango', 'apple']);
    });

    test('sort orders UTF-8 multibyte characters and prefixes', () {
      final series = StringSeries.fromList('unicode', [
        'café',
        'cafe',
        'cafés',
        'apple',
        '⚡',
        '✨',
      ]);
      final sortedAsc = series.sort().toList();
      check(sortedAsc).deepEquals(['apple', 'cafe', 'café', 'cafés', '⚡', '✨']);
    });

    test('aggregations min, max, sum, mean', () {
      final series = StringSeries.fromList('words', [
        'banana',
        'apple',
        null,
        'cherry',
      ]);

      check(series.min).equals('apple');
      check(series.max).equals('cherry');
      check(series.sum).isNull;
      check(series.mean).isNull;

      final emptySeries = StringSeries.fromList('empty', <String>[]);
      check(emptySeries.min).isNull;
      check(emptySeries.max).isNull;

      final allNullSeries = StringSeries.fromList('all_null', <String?>[
        null,
        null,
      ]);
      check(allNullSeries.min).isNull;
      check(allNullSeries.max).isNull;
    });

    test('permute subsets and reorders bytes and offsets', () {
      final series = StringSeries.fromList('words', [
        'alpha',
        'beta',
        null,
        'gamma',
      ]);
      final permuted = series.permute([3, 1, 2, 0]) as StringSeries;
      check(permuted.length).equals(4);
      check(permuted.toList()).deepEquals(['gamma', 'beta', null, 'alpha']);
      check(permuted.nullCount).equals(1);
      check(permuted.isNull(2)).isTrue;
      check(permuted.isNull(0)).isFalse;
    });

    test('concat joins raw byte buffers and validity masks', () {
      final s1 = StringSeries.fromList('a', ['one', null, 'two']);
      final s2 = StringSeries.fromList('a', ['three', 'four', null]);
      final concatenated = s1.concat(s2) as StringSeries;

      check(concatenated.length).equals(6);
      check(concatenated.nullCount).equals(2);
      check(concatenated.toList())
          .deepEquals(['one', null, 'two', 'three', 'four', null]);

      // Concat without nulls produces series without mask
      final nonNull1 = StringSeries.fromList('b', ['x', 'y']);
      final nonNull2 = StringSeries.fromList('b', ['z']);
      final nonNullConcat = nonNull1.concat(nonNull2) as StringSeries;
      check(nonNullConcat.hasNulls).isFalse;
      check(nonNullConcat.mask).isNull;
      check(nonNullConcat.toList()).deepEquals(['x', 'y', 'z']);

      // Concat with incompatible series falls back to ObjectSeries
      final typed = TypedSeries<int>.fromList('b', [1, 2]);
      final mixed = s1.concat(typed);
      check(mixed).isA<ObjectSeries<Object?>>();
      check(mixed.toList()).deepEquals(['one', null, 'two', 1, 2]);
    });

    test('rename', () {
      final series = StringSeries.fromList('words', ['one', null, 'two']);
      check(series.toList()).deepEquals(['one', null, 'two']);

      final renamed = series.rename('words_renamed');
      check(renamed.name).equals('words_renamed');
      check(renamed.length).equals(3);
    });

    test('validates offsets in generative constructor', () {
      check(
        () => StringSeries(
          name: 'test',
          bytes: Uint8List(0),
          offsets: Uint32List(0),
        ),
      ).throws<ArgumentError>();

      check(
        () => StringSeries(
          name: 'test',
          bytes: Uint8List(0),
          offsets: Uint32List.fromList([1, 2]),
        ),
      ).throws<ArgumentError>();

      // Non-monotonic offsets
      check(
        () => StringSeries(
          name: 'test',
          bytes: Uint8List(5),
          offsets: Uint32List.fromList([0, 4, 2, 5]),
        ),
      ).throws<ArgumentError>();

      // Last offset exceeds bytes length
      check(
        () => StringSeries(
          name: 'test',
          bytes: Uint8List(3),
          offsets: Uint32List.fromList([0, 5]),
        ),
      ).throws<ArgumentError>();

      // ValidityMask length mismatch
      check(
        () => StringSeries(
          name: 'test',
          bytes: Uint8List(5),
          offsets: Uint32List.fromList([0, 5]),
          mask: ValidityMask(3),
        ),
      ).throws<ArgumentError>();

      // Filter mask length mismatch
      final validSeries = StringSeries.fromList('s', ['a', 'b']);
      check(() => validSeries.filter(BoolSeries.fromList('m', [true])))
          .throws<ArgumentError>();
    });

    test('concat slices active bytes ignoring slack bytes', () {
      final paddedA = StringSeries(
        name: 's',
        bytes: Uint8List.fromList([65, 66, 99, 99, 99]), // 'AB' + 3 slack bytes
        offsets: Uint32List.fromList([0, 1, 2]),
      );
      final paddedB = StringSeries(
        name: 's',
        bytes: Uint8List.fromList([67, 88, 88]), // 'C' + 2 slack bytes
        offsets: Uint32List.fromList([0, 1]),
      );
      final joined = paddedA.concat(paddedB) as StringSeries;
      check(joined.toList()).deepEquals(['A', 'B', 'C']);
      check(joined.bytes.length).equals(3);
    });

    test('tryFillNull accepts String and rejects incompatible types', () {
      final s = StringSeries.fromList('s', ['a', null]);
      check(s.tryFillNull('x')!.toList()).deepEquals(['a', 'x']);
      check(s.tryFillNull(123)).isNull;
    });

    test('permute reorders non-null and nullable strings for Int32List and List<int>', () {
      final nonNull = StringSeries.fromList('s', ['alpha', '', '🚀', 'omega']);
      final idxTyped = Int32List.fromList([3, 1, 2, 0, 2]);
      final idxPlain = <int>[3, 1, 2, 0, 2];

      final permutedTyped = nonNull.permute(idxTyped) as StringSeries;
      final permutedPlain = nonNull.permute(idxPlain) as StringSeries;
      check(permutedTyped.toList())
          .deepEquals(['omega', '', '🚀', 'alpha', '🚀']);
      check(permutedPlain.toList()).deepEquals(permutedTyped.toList());
      check(permutedTyped.hasNulls).isFalse;

      final nullable = StringSeries.fromList('n', ['first', null, 'third']);
      final nullPerm = nullable.permute(<int>[2, 1, 0, 1]) as StringSeries;
      check(nullPerm.toList()).deepEquals(['third', null, 'first', null]);
      check(nullPerm.nullCount).equals(2);
    });
  });
}
