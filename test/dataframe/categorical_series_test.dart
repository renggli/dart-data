import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('CategoricalSeries', () {
    test('dictionary-encodes values and preserves null mask', () {
      final s = CategoricalSeries.fromList('dept', [
        'Eng',
        'Sales',
        null,
        'Eng',
      ]);

      check(s.categories).deepEquals(['Eng', 'Sales']);
      check(s.codes).deepEquals([0, 1, 0, 0]);
      check(s.nullCount).equals(1);
      check(s[0]).equals('Eng');
      check(s[1]).equals('Sales');
      check(s[2]).isNull;
      check(s[3]).equals('Eng');
      check(s.sum).isNull;
      check(s.mean).isNull;
      check(s.variance()).isNull;
      check(s.standardDeviation()).isNull;
      check(s.median).isNull;
      check(s.quantile(0.5)).isNull;
    });

    test('validates explicit categories, duplicates, and code bounds', () {
      final explicit = CategoricalSeries.fromList(
        'tier',
        ['low', 'high', 'low'],
        categories: const ['high', 'medium', 'low'],
        ordered: true,
      );
      check(explicit.codes).deepEquals([2, 0, 2]);
      check(explicit.ordered).isTrue;

      check(
        () => CategoricalSeries.fromList(
          'bad',
          ['a', 'unknown'],
          categories: const ['a', 'b'],
        ),
      ).throws<ArgumentError>();

      check(
        () => CategoricalSeries.fromList(
          'dup',
          ['a'],
          categories: const ['a', 'a'],
        ),
      ).throws<ArgumentError>();

      check(
        () => CategoricalSeries(
          name: 'bad_code',
          categories: const ['a'],
          codes: Uint32List.fromList([5]),
        ),
      ).throws<RangeError>();

      check(
        () => CategoricalSeries(
          name: 'bad_mask',
          categories: const ['a'],
          codes: Uint32List.fromList([0]),
          mask: ValidityMask(3),
        ),
      ).throws<ArgumentError>();
    });

    test('ordered vs unordered sort, min, and max', () {
      final unordered = CategoricalSeries.fromList('lvl', [
        'low',
        'high',
        null,
        'medium',
      ]);
      check(unordered.min).equals('high');
      check(unordered.max).equals('medium');
      check(unordered.sort().toList())
          .deepEquals(['high', 'low', 'medium', null]);

      final ordered = CategoricalSeries.fromList(
        'lvl',
        ['low', 'high', null, 'medium'],
        categories: const ['low', 'medium', 'high'],
        ordered: true,
      );
      check(ordered.min).equals('low');
      check(ordered.max).equals('high');
      check(ordered.sort().toList())
          .deepEquals(['low', 'medium', 'high', null]);
      check(ordered.sort(ascending: false, nullsLast: false).toList())
          .deepEquals([null, 'high', 'medium', 'low']);
      check(ordered.sort(ascending: true, nullsLast: false).toList())
          .deepEquals([null, 'low', 'medium', 'high']);
    });

    test('filter, slice, permute, fillNull, concat, and toStringSeries', () {
      final s = CategoricalSeries.fromList('c', ['A', null, 'B', 'A']);

      check(
        s.filter(BoolSeries.fromList('m', [false, true, true, false])).toList(),
      ).deepEquals([null, 'B']);
      check(s.slice(1, 3).toList()).deepEquals([null, 'B']);
      check(s.permute([3, 1, 2]).toList()).deepEquals(['A', null, 'B']);

      final filled = s.fillNull('C');
      check(filled.hasNulls).isFalse;
      check(filled.categories).deepEquals(['A', 'B', 'C']);
      check(filled[1]).equals('C');
      check(s.tryFillNull(123)).isNull;
      check(s.tryFillNull('Z')).isNotNull();

      final other = CategoricalSeries.fromList('c2', ['B', 'D']);
      final concated = s.concat(other);
      check(concated).isA<CategoricalSeries>();
      check((concated as CategoricalSeries).categories)
          .deepEquals(['A', 'B', 'D']);
      check(concated.toList()).deepEquals(['A', null, 'B', 'A', 'B', 'D']);

      final strConcat = s.concat(StringSeries.fromList('s', ['X']));
      check(strConcat).isA<StringSeries>();
      check(strConcat.toList()).deepEquals(['A', null, 'B', 'A', 'X']);

      final asStrings = s.toStringSeries();
      check(asStrings).isA<StringSeries>();
      check(asStrings.toList()).deepEquals(['A', null, 'B', 'A']);
    });

    test('equalTo and notEqualTo handle scalar, Series, and null', () {
      final a = CategoricalSeries.fromList('a', ['eng', null, 'sales']);
      final b = CategoricalSeries.fromList('b', ['sales', 'eng', 'sales']);

      check(a.equalTo('eng').toList()).deepEquals([true, null, false]);
      check(a.notEqualTo('eng').toList()).deepEquals([false, null, true]);
      check(a.equalTo('missing').toList()).deepEquals([false, null, false]);
      check(a.equalTo(b).toList()).deepEquals([false, null, true]);
      check(a.notEqualTo(b).toList()).deepEquals([true, null, false]);
      check(a.equalTo(null).toList()).deepEquals([false, true, false]);
      check(a.notEqualTo(null).toList()).deepEquals([true, false, true]);
      check(() => a.equalTo(42)).throws<ArgumentError>();
      check(() => a.equalTo(CategoricalSeries.fromList('short', ['eng'])))
          .throws<ArgumentError>();
      check(() => a.filter(BoolSeries.fromList('short', [true])))
          .throws<ArgumentError>();
      check(a.rename('team').name).equals('team');
      final objJoined = a.concat(Series<int>.fromList('i', [1]));
      check(objJoined).isA<ObjectSeries<Object?>>();

      final withNulls = CategoricalSeries.fromList('c', [null, 'b', 'a']);
      check(withNulls.sort(nullsLast: false).isNull(0)).isTrue;
    });
  });
}
