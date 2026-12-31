import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('DateTimeSeries', () {
    test(
      'constructs from DateTime list, infers type, and normalizes to UTC',
      () {
        final d1 = DateTime.utc(2026, 1, 15, 8, 30, 5);
        final d2 = DateTime.utc(2026, 2, 20, 14, 0, 0);
        final s = Series<DateTime?>.fromList('ts', [d1, null, d2]);

        check(s).isA<DateTimeSeries>();
        check(s.type).equals(DataType.dateTime);
        check(s.length).equals(3);
        check(s.nullCount).equals(1);
        check(s[0]).equals(d1);
        check(s[1]).isNull;
        check(s[2]).equals(d2);
        check(s.min).equals(d1);
        check(s.max).equals(d2);
        check(s.sum).isNull;
        check(s.mean).isNull;
        check(s.variance()).isNull;
        check(s.standardDeviation()).isNull;
        check(s.median).isNull;
        check(s.quantile(0.5)).isNull;
      },
    );

    test('filter, slice, permute, fillNull, concat, sort, and rename', () {
      final d1 = DateTime.utc(2026, 3, 1);
      final d2 = DateTime.utc(2026, 1, 1);
      final s = DateTimeSeries.fromList('ts', [d1, null, d2]);

      check(s.filter(BoolSeries.fromList('m', [true, false, true])).toList())
          .deepEquals([d1, d2]);
      check(s.slice(1, 3).toList()).deepEquals([null, d2]);
      check(s.permute([2, 0, 1]).toList()).deepEquals([d2, d1, null]);

      final filled = s.fillNull(d2);
      check(filled.hasNulls).isFalse;
      check(filled[1]).equals(d2);
      check(s.tryFillNull('bad')).isNull;
      check(s.tryFillNull(d2)).isNotNull();

      final sorted = s.sort(ascending: true, nullsLast: true);
      check(sorted.toList()).deepEquals([d2, d1, null]);
      check(s.sort(ascending: false, nullsLast: false).toList())
          .deepEquals([null, d1, d2]);

      check(s.rename('created').name).equals('created');
      final concated = s.concat(DateTimeSeries.fromList('other', [d2]));
      check(concated).isA<DateTimeSeries>();
      check(concated.length).equals(4);
    });

    test('DateTimeSeriesExtension component accessors preserve nulls', () {
      final dt = DateTime.utc(2026, 7, 19, 15, 42, 9);
      final s = DateTimeSeries.fromList('ts', [dt, null]);

      check(s.year.toList()).deepEquals([2026, null]);
      check(s.month.toList()).deepEquals([7, null]);
      check(s.day.toList()).deepEquals([19, null]);
      check(s.hour.toList()).deepEquals([15, null]);
      check(s.minute.toList()).deepEquals([42, null]);
      check(s.second.toList()).deepEquals([9, null]);
      check(s.weekday.toList()).deepEquals([DateTime.sunday, null]);
    });

    test('DateTimeSeriesExtension comparisons and arithmetic', () {
      final d1 = DateTime.utc(2026, 1, 1);
      final d2 = DateTime.utc(2026, 1, 2);
      final s1 = DateTimeSeries.fromList('a', [d1, null, d2]);
      final s2 = DateTimeSeries.fromList('b', [d2, d1, d2]);

      check((s1 < d2).toList()).deepEquals([true, null, false]);
      check((s1 <= d2).toList()).deepEquals([true, null, true]);
      check((s1 > d1).toList()).deepEquals([false, null, true]);
      check((s1 >= d2).toList()).deepEquals([false, null, true]);
      check(s1.equalTo(s2).toList()).deepEquals([false, null, true]);
      check(s1.notEqualTo(s2).toList()).deepEquals([true, null, false]);
      check(s1.equalTo(null).toList()).deepEquals([false, true, false]);
      check(s1.notEqualTo(null).toList()).deepEquals([true, false, true]);

      final diffScalar = s1 - d1;
      check(diffScalar.toList())
          .deepEquals([Duration.zero, null, const Duration(days: 1)]);
      final diffSeries = s2 - s1;
      check(diffSeries.toList())
          .deepEquals([const Duration(days: 1), null, Duration.zero]);

      final shiftedScalar = s1 + const Duration(hours: 12);
      check(shiftedScalar[0]).equals(DateTime.utc(2026, 1, 1, 12));
      check(shiftedScalar[1]).isNull;

      final durSeries = DurationSeries.fromList('d', [
        const Duration(days: 1),
        const Duration(days: 2),
        null,
      ]);
      final shiftedSeries = s1 + durSeries;
      check(shiftedSeries.toList()).deepEquals([d2, null, null]);
    });

    test('JSON serialization encodes DateTimeSeries as ISO-8601 strings', () {
      final df = DataFrame([
        DateTimeSeries.fromList('ts', [DateTime.utc(2026, 1, 1)]),
      ]);
      check(df.toJson()).contains('2026-01-01T00:00:00.000Z');
    });

    test('validates mask length, filter length, and operand types', () {
      check(
        () => DateTimeSeries(
          name: 'bad',
          microseconds: DataType.int64.emptyList(2),
          mask: ValidityMask(3),
        ),
      ).throws<ArgumentError>();

      final s = DateTimeSeries.fromList('ts', [DateTime.utc(2026, 1, 1)]);
      check(() => s.filter(BoolSeries.fromList('m', [true, false])))
          .throws<ArgumentError>();
      check(() => s < 'bad').throws<ArgumentError>();
      check(() => s - 42).throws<ArgumentError>();
      check(() => s + 42).throws<ArgumentError>();
    });
  });

  group('DurationSeries', () {
    test(
      'constructs from Duration list, aggregates min, max, and totalDuration',
      () {
        final s = Series<Duration?>.fromList('dur', [
          const Duration(seconds: 5),
          null,
          const Duration(seconds: 12),
          const Duration(seconds: 3),
        ]);

        check(s).isA<DurationSeries>();
        check(s.type).equals(DataType.duration);
        check(s.min).equals(const Duration(seconds: 3));
        check(s.max).equals(const Duration(seconds: 12));
        check((s as DurationSeries).totalDuration)
            .equals(const Duration(seconds: 20));
        check(s.sum).isNull;
        check(s.mean).isNull;
      },
    );

    test(
      'DurationSeriesExtension unit accessors, arithmetic, and comparisons',
      () {
        final s = DurationSeries.fromList('d', [
          const Duration(milliseconds: 1500),
          null,
          const Duration(seconds: 3),
        ]);
        check(s.inMicroseconds.toList()).deepEquals([1500000, null, 3000000]);
        check(s.inMilliseconds.toList()).deepEquals([1500.0, null, 3000.0]);
        check(s.inSeconds.toList()).deepEquals([1.5, null, 3.0]);

        check((s > const Duration(seconds: 2)).toList())
            .deepEquals([false, null, true]);
        check((s <= const Duration(seconds: 2)).toList())
            .deepEquals([true, null, false]);
        check(s.equalTo(const Duration(seconds: 3)).toList())
            .deepEquals([false, null, true]);
        check(s.equalTo(null).toList()).deepEquals([false, true, false]);

        check((s + const Duration(seconds: 1)).toList()).deepEquals([
          const Duration(milliseconds: 2500),
          null,
          const Duration(seconds: 4),
        ]);
        check((s - const Duration(seconds: 1)).toList()).deepEquals([
          const Duration(milliseconds: 500),
          null,
          const Duration(seconds: 2),
        ]);
        check((s * 2).toList()).deepEquals([
          const Duration(seconds: 3),
          null,
          const Duration(seconds: 6),
        ]);
      },
    );

    test('JSON serialization encodes DurationSeries as microseconds', () {
      final df = DataFrame([
        DurationSeries.fromList('d', [const Duration(seconds: 2)]),
      ]);
      check(df.toJson()).contains('2000000');
    });

    test('validates operands and concat merges cleanly', () {
      final s1 = DurationSeries.fromList('d', [
        const Duration(seconds: 1),
        null,
      ]);
      final s2 = DurationSeries.fromList('d', [const Duration(seconds: 2)]);
      final joined = s1.concat(s2);
      check(joined).isA<DurationSeries>();
      check(joined.toList()).deepEquals([
        const Duration(seconds: 1),
        null,
        const Duration(seconds: 2),
      ]);
      check(s1.fillNull(const Duration(seconds: 9)).toList())
          .deepEquals([const Duration(seconds: 1), const Duration(seconds: 9)]);
      check(s1.tryFillNull(const Duration(seconds: 9))).isNotNull();
      check(s1.tryFillNull('bad')).isNull;
      check(() => s1 + 123).throws<ArgumentError>();
      check(() => s1 < 123).throws<ArgumentError>();

      final lazyDt = DateTimeSeries.fromList(
        'l',
        [DateTime.utc(2026)].where((_) => true),
      );
      final lazyDur = DurationSeries.fromList(
        'l',
        [Duration.zero].where((_) => true),
      );
      check(lazyDt.filter(BoolSeries.fromList('m', [true])).length).equals(1);
      check(lazyDt.concat(Series<int>.fromList('i', [1])).length).equals(2);
      check(lazyDur.concat(Series<int>.fromList('i', [1])).length).equals(2);

      final sLong = DurationSeries.fromList('d', [
        const Duration(seconds: 1),
        null,
        const Duration(seconds: 3),
      ]);
      final sOther = DurationSeries.fromList('o', [
        const Duration(seconds: 2),
        const Duration(seconds: 1),
        const Duration(seconds: 1),
      ]);
      check((sLong + sOther).toList()).deepEquals([
        const Duration(seconds: 3),
        null,
        const Duration(seconds: 4),
      ]);
      check((sLong - sOther).toList()).deepEquals([
        const Duration(seconds: -1),
        null,
        const Duration(seconds: 2),
      ]);
      check((sLong >= sOther).toList()).deepEquals([false, null, true]);
      check(sLong.notEqualTo(const Duration(seconds: 1)).toList())
          .deepEquals([false, null, true]);
      check(sLong.notEqualTo(null).toList()).deepEquals([true, false, true]);
      check(() => sLong + s2).throws<ArgumentError>();
      check(() => sLong < s2).throws<ArgumentError>();
      check(
        DateTimeSeries.fromList('dts', [
          DateTime.utc(2026, 2),
          null,
          DateTime.utc(2026, 1),
        ]).filter(BoolSeries.fromList('m', [true, true, false])).toList(),
      ).deepEquals([DateTime.utc(2026, 2), null]);
      check(
        () =>
            DateTimeSeries.fromList('dts', [DateTime.utc(2026, 1)]) <
            DateTimeSeries.fromList('b', [
              DateTime.utc(2026),
              DateTime.utc(2026),
            ]),
      ).throws<ArgumentError>();
      check(
        () =>
            DateTimeSeries.fromList('dts', [DateTime.utc(2026, 1)]) +
            DurationSeries.fromList('b', [Duration.zero, Duration.zero]),
      ).throws<ArgumentError>();
      check(
        () =>
            DateTimeSeries.fromList('dts', [DateTime.utc(2026, 1)]) -
            DateTimeSeries.fromList('b', [
              DateTime.utc(2026),
              DateTime.utc(2026),
            ]),
      ).throws<ArgumentError>();

      final dtWithNulls = DateTimeSeries.fromList('n', [
        null,
        DateTime.utc(2026, 2),
        DateTime.utc(2026, 1),
      ]);
      check(dtWithNulls.sort(nullsLast: false).isNull(0)).isTrue;

      final objDt = ObjectSeries<DateTime>.fromList('odt', [
        DateTime.utc(2026, 1, 2),
      ]);
      check((objDt + const Duration(days: 1))[0])
          .equals(DateTime.utc(2026, 1, 3));
      final objDur = ObjectSeries<Duration>.fromList('odur', [
        const Duration(seconds: 4),
      ]);
      check((objDur * 2)[0]).equals(const Duration(seconds: 8));
    });

    test('supports exhaustive switching over sealed TemporalSeries', () {
      String describe(TemporalSeries<Comparable<Object>> s) => switch (s) {
        DateTimeSeries() => 'dateTime:${s.length}',
        DurationSeries() => 'duration:${s.length}',
      };

      final dt = DateTimeSeries.fromList('ts', [DateTime.utc(2026, 1, 1)]);
      final dur = DurationSeries.fromList('d', [const Duration(seconds: 1)]);
      check(dt).isA<TemporalSeries<DateTime>>();
      check(dur).isA<TemporalSeries<Duration>>();
      check(describe(dt)).equals('dateTime:1');
      check(describe(dur)).equals('duration:1');
    });
  });
}
