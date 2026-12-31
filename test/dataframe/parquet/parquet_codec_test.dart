import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('ParquetCodec round-trip across types and compression', () {
    test(
      'round-trips numeric, bool, string, temporal, and categorical columns',
      () {
        final t0 = DateTime.utc(2025, 3, 15, 12, 30, 45, 123, 456);
        final df = DataFrame([
          Series<int>.fromList('i8', [-5, null, 120], type: DataType.int8),
          Series<int>.fromList('i16', [-1000, 0, null], type: DataType.int16),
          Series<int>.fromList('i32', [1, 2, -300000], type: DataType.int32),
          Series<int>.fromList('i64', [
            10000000000,
            null,
            -5000000000,
          ], type: DataType.int64),
          Series<int>.fromList('u8', [0, 255, null], type: DataType.uint8),
          Series<int>.fromList('u16', [10, 65000, 0], type: DataType.uint16),
          Series<int>.fromList('u32', [
            0,
            3000000000,
            null,
          ], type: DataType.uint32),
          Series<double>.fromList('f32', [
            1.5,
            null,
            -2.25,
          ], type: DataType.float32),
          Series<double>.fromList('f64', [
            3.141592653589793,
            -0.0,
            null,
          ], type: DataType.float64),
          BoolSeries.fromList('flag', [true, null, false]),
          StringSeries.fromList('city', ['Zürich', null, 'Genève 🏔️']),
          DateTimeSeries.fromList('ts', [
            t0,
            null,
            t0.add(const Duration(days: 7)),
          ]),
          DurationSeries.fromList('dur', [
            const Duration(seconds: 42),
            null,
            const Duration(milliseconds: -500),
          ]),
          CategoricalSeries.fromList('tier', [
            'gold',
            null,
            'silver',
          ], ordered: true),
        ]);

        for (final comp in ParquetCompression.values) {
          final bytes = df.toParquet(compression: comp);
          // Verify PAR1 magic header and footer.
          check(bytes.sublist(0, 4)).deepEquals([0x50, 0x41, 0x52, 0x31]);
          check(bytes.sublist(bytes.length - 4))
              .deepEquals([0x50, 0x41, 0x52, 0x31]);

          final decoded = DataFrame.fromParquet(bytes);
          check(decoded.rowCount).equals(3);
          check(decoded.columnNames).deepEquals(df.columnNames);

          for (final name in df.columnNames) {
            check(decoded[name].type).equals(df[name].type);
            check(decoded[name].toList()).deepEquals(df[name].toList());
          }

          final cat = decoded.column('tier');
          check(cat).isA<CategoricalSeries>();
          check((cat as CategoricalSeries).ordered).isTrue;
        }
      },
    );

    test('supports multiple row groups and Zstd compression savings', () {
      const n = 250;
      final df = DataFrame([
        Series<int>.fromList('id', [for (var i = 0; i < n; i++) i]),
        StringSeries.fromList('region', [
          for (var i = 0; i < n; i++)
            if (i % 13 == 0) null else 'canton_${i % 4}',
        ]),
        Series<double>.fromList('score', [
          for (var i = 0; i < n; i++)
            if (i % 17 == 0) null else (i % 10) * 2.5,
        ]),
        BoolSeries.fromList('active', [
          for (var i = 0; i < n; i++)
            if (i % 11 == 0) null else (i % 3 == 0),
        ]),
        CategoricalSeries.fromList('status', [
          for (var i = 0; i < n; i++)
            if (i % 19 == 0) null else 'state_${i % 3}',
        ]),
      ]);

      final uncomp = df.toParquet(rowGroupSize: 37);
      final comp = df.toParquet(
        compression: ParquetCompression.zstd,
        rowGroupSize: 37,
      );
      check(comp.length).isLessThan(uncomp.length);

      for (final bytes in [uncomp, comp]) {
        final decoded = DataFrame.fromParquet(bytes);
        check(decoded.rowCount).equals(n);
        for (final name in df.columnNames) {
          check(decoded[name].toList()).deepEquals(df[name].toList());
        }
      }
    });

    test('round-trips empty DataFrame and all-null columns', () {
      final emptyRows = DataFrame([
        Series<int>.fromList('a', const [], type: DataType.int32),
        StringSeries.fromList('b', const []),
      ]);
      final decEmpty = DataFrame.fromParquet(emptyRows.toParquet());
      check(decEmpty.rowCount).equals(0);
      check(decEmpty.columnNames).deepEquals(['a', 'b']);
      check(decEmpty['a'].type).equals(DataType.int32);
      check(decEmpty['b'].type).equals(DataType.string);

      final allNull = DataFrame([
        Series<double>.fromList('x', [
          null,
          null,
          null,
        ], type: DataType.float64),
        BoolSeries.fromList('y', [null, null, null]),
        CategoricalSeries.fromList('z', [null, null, null]),
      ]);
      final decNull = DataFrame.fromParquet(
        allNull.toParquet(compression: ParquetCompression.zstd),
      );
      check(decNull.rowCount).equals(3);
      check(decNull['x'].toList()).deepEquals([null, null, null]);
      check(decNull['y'].toList()).deepEquals([null, null, null]);
      check(decNull['z'].toList()).deepEquals([null, null, null]);
    });

    test('validates arguments and rejects corrupt Parquet files', () {
      final df = DataFrame.fromColumns({
        'a': [1, 2],
      });
      check(() => df.toParquet(rowGroupSize: 0)).throws<ArgumentError>();
      check(() => DataFrame.fromParquet(Uint8List(4)))
          .throws<FormatException>();
      check(() => DataFrame.fromParquet(Uint8List(20)))
          .throws<FormatException>();

      final valid = df.toParquet();
      final badMagic = Uint8List.fromList(valid)..[0] = 0x00;
      check(() => DataFrame.fromParquet(badMagic)).throws<FormatException>();

      final badFooterLen = Uint8List.fromList(valid);
      ByteData.sublistView(
        badFooterLen,
        badFooterLen.length - 8,
        badFooterLen.length - 4,
      ).setUint32(0, 999999, Endian.little);
      check(() => DataFrame.fromParquet(badFooterLen))
          .throws<FormatException>();
    });
  });
}
