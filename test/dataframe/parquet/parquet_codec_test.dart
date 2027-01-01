import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/src/dataframe/parquet/thrift_compact.dart';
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

    test('encodes DateTime LogicalType as Parquet TIMESTAMP (field ID 8, not TIME 7)', () {
      final df = DataFrame([
        DateTimeSeries.fromList('ts', [DateTime.utc(2026, 6, 15, 12, 30, 0)]),
      ]);
      final bytes = df.toParquet();
      final footerLen = ByteData.sublistView(
        bytes,
        bytes.length - 8,
        bytes.length - 4,
      ).getUint32(0, Endian.little);
      final footerStart = bytes.length - 8 - footerLen;
      final r = ThriftCompactReader(
        bytes,
        offset: footerStart,
        end: bytes.length - 8,
      );
      int? logicalTypeUnionFieldId;
      r.readStruct((fieldId, _) {
        if (fieldId == 2) {
          final hdr = r.readListHeader();
          for (var i = 0; i < hdr.length; i++) {
            r.readStruct((sId, _) {
              if (sId == 10) {
                r.readStruct((ltId, _) {
                  logicalTypeUnionFieldId = ltId;
                  return false;
                });
                return true;
              }
              return false;
            });
          }
          return true;
        }
        return false;
      });
      check(logicalTypeUnionFieldId).equals(8);
      final decoded = DataFrame.fromParquet(bytes);
      check(decoded['ts'][0]).equals(DateTime.utc(2026, 6, 15, 12, 30, 0));
    });

    test('rejects nested or repeated Parquet schemas cleanly', () {
      final w = ThriftCompactWriter()..beginStruct();
      w.writeI32Field(1, 2);
      w.writeListField(2, ThriftType.struct, 2, () {
        w.beginStruct();
        w.writeStringField(4, 'schema');
        w.writeI32Field(5, 1);
        w.endStruct();

        w.beginStruct();
        w.writeI32Field(1, 1); // INT32
        w.writeI32Field(3, 2); // REPEATED
        w.writeStringField(4, 'items');
        w.endStruct();
      });
      w.writeI64Field(3, 0);
      w.writeListField(4, ThriftType.struct, 0, () {});
      w.endStruct();

      final footer = w.toBytes();
      final out = BytesBuilder()
        ..add([0x50, 0x41, 0x52, 0x31])
        ..add(footer);
      final lenBuf = Uint8List(4);
      ByteData.sublistView(lenBuf).setUint32(0, footer.length, Endian.little);
      out
        ..add(lenBuf)
        ..add([0x50, 0x41, 0x52, 0x31]);

      check(() => DataFrame.fromParquet(out.toBytes()))
          .throws<UnsupportedError>();
    });

    test('decodes column chunk mixing RLE_DICTIONARY and PLAIN fallback pages', () {
      // Build a valid Parquet file with one string column whose single RowGroup
      // has DICTIONARY_PAGE ["alpha", "beta"], DATA_PAGE (RLE_DICTIONARY) with
      // ["alpha", null], and DATA_PAGE (PLAIN fallback) with ["gamma"].
      Uint8List plainStrings(List<String> ss) {
        final b = BytesBuilder();
        final lenBuf = Uint8List(4);
        for (final s in ss) {
          final bytes = s.codeUnits;
          ByteData.sublistView(lenBuf)
              .setUint32(0, bytes.length, Endian.little);
          b
            ..add(Uint8List.fromList(lenBuf))
            ..add(bytes);
        }
        return b.takeBytes();
      }

      final file = BytesBuilder()..add([0x50, 0x41, 0x52, 0x31]);
      var off = 4;

      // 1. Dictionary page at offset 4
      final dictOffset = off;
      final dictBody = plainStrings(['alpha', 'beta']);
      final dw = ThriftCompactWriter()..beginStruct();
      dw.writeI32Field(1, 2);
      dw.writeI32Field(2, dictBody.length);
      dw.writeI32Field(3, dictBody.length);
      dw.writeStructField(7, () {
        dw.writeI32Field(1, 2);
        dw.writeI32Field(2, 0);
      });
      dw.endStruct();
      final dictHdrBytes = dw.toBytes();
      file
        ..add(dictHdrBytes)
        ..add(dictBody);
      off += dictHdrBytes.length + dictBody.length;

      // 2. Data page 1 (RLE_DICTIONARY): 2 values [alpha, null]
      // def levels = [1, 0]: bit-packed 1 group of 8 (header=3), 1 byte 0x01
      final dataOffset = off;
      final p1Body = BytesBuilder()
        ..add([2, 0, 0, 0]) // def_len = 2
        ..add([3, 1]) // bit-packed [1, 0, 0...]
        ..addByte(1) // bitWidth = 1
        ..add([2, 0]); // RLE run of length 1, value 0 ("alpha")
      final p1Bytes = p1Body.takeBytes();
      final p1w = ThriftCompactWriter()..beginStruct();
      p1w.writeI32Field(1, 0); // DATA_PAGE
      p1w.writeI32Field(2, p1Bytes.length);
      p1w.writeI32Field(3, p1Bytes.length);
      p1w.writeStructField(5, () {
        p1w.writeI32Field(1, 2);
        p1w.writeI32Field(2, 8); // RLE_DICTIONARY
        p1w.writeI32Field(3, 3);
        p1w.writeI32Field(4, 3);
      });
      p1w.endStruct();
      final p1Hdr = p1w.toBytes();
      file
        ..add(p1Hdr)
        ..add(p1Bytes);
      off += p1Hdr.length + p1Bytes.length;

      // 3. Data page 2 (PLAIN fallback): 1 value ["gamma"]
      final p2Body = BytesBuilder()
        ..add([2, 0, 0, 0]) // def_len = 2
        ..add([2, 1]) // RLE run of length 1, value 1 (non-null)
        ..add(plainStrings(['gamma']));
      final p2Bytes = p2Body.takeBytes();
      final p2w = ThriftCompactWriter()..beginStruct();
      p2w.writeI32Field(1, 0); // DATA_PAGE
      p2w.writeI32Field(2, p2Bytes.length);
      p2w.writeI32Field(3, p2Bytes.length);
      p2w.writeStructField(5, () {
        p2w.writeI32Field(1, 1);
        p2w.writeI32Field(2, 0); // PLAIN
        p2w.writeI32Field(3, 3);
        p2w.writeI32Field(4, 3);
      });
      p2w.endStruct();
      final p2Hdr = p2w.toBytes();
      file
        ..add(p2Hdr)
        ..add(p2Bytes);
      off += p2Hdr.length + p2Bytes.length;

      final totalSize = off - dictOffset;

      // Footer
      final fw = ThriftCompactWriter()..beginStruct();
      fw.writeI32Field(1, 2);
      fw.writeListField(2, ThriftType.struct, 2, () {
        fw.beginStruct();
        fw.writeStringField(4, 'schema');
        fw.writeI32Field(5, 1);
        fw.endStruct();

        fw.beginStruct();
        fw.writeI32Field(1, 6); // BYTE_ARRAY
        fw.writeI32Field(3, 1); // OPTIONAL
        fw.writeStringField(4, 's');
        fw.writeI32Field(6, 0); // UTF8
        fw.endStruct();
      });
      fw.writeI64Field(3, 3);
      fw.writeListField(4, ThriftType.struct, 1, () {
        fw.beginStruct();
        fw.writeListField(1, ThriftType.struct, 1, () {
          fw.beginStruct();
          fw.writeI64Field(2, dictOffset);
          fw.writeStructField(3, () {
            fw.writeI32Field(1, 6);
            fw.writeListField(2, ThriftType.i32, 2, () {
              fw.writeZigZagVarInt32(8);
              fw.writeZigZagVarInt32(0);
            });
            fw.writeListField(3, ThriftType.binary, 1, () {
              fw.writeString('s');
            });
            fw.writeI32Field(4, 0);
            fw.writeI64Field(5, 3);
            fw.writeI64Field(6, totalSize);
            fw.writeI64Field(7, totalSize);
            fw.writeI64Field(9, dataOffset);
            fw.writeI64Field(11, dictOffset);
          });
          fw.endStruct();
        });
        fw.writeI64Field(2, totalSize);
        fw.writeI64Field(3, 3);
        fw.endStruct();
      });
      fw.endStruct();
      final footer = fw.toBytes();
      final lenBuf = Uint8List(4);
      ByteData.sublistView(lenBuf).setUint32(0, footer.length, Endian.little);
      file
        ..add(footer)
        ..add(lenBuf)
        ..add([0x50, 0x41, 0x52, 0x31]);

      final decoded = DataFrame.fromParquet(file.takeBytes());
      check(decoded['s'].toList()).deepEquals(['alpha', null, 'gamma']);
    });

    test('round-trips uint64, DateTime, Duration, empty DataFrame, and rejects unsupported types', () {
      final df = DataFrame([
        Series<int>.fromList('u64', [0, 42, null], type: DataType.uint64),
        DateTimeSeries.fromList('ts', [
          DateTime.utc(2025, 1, 2, 3, 4, 5, 6, 7),
          null,
          DateTime.utc(2026, 6, 7, 8, 9, 10, 11, 12),
        ]),
        DurationSeries.fromList('dur', [
          const Duration(microseconds: 123456),
          null,
          const Duration(seconds: -5),
        ]),
      ]);
      final encoded = df.toParquet();
      final decoded = DataFrame.fromParquet(encoded);
      check(decoded['u64'].toList()).deepEquals([0, 42, null]);
      check(decoded['ts'].toList()).deepEquals(df['ts'].toList());
      check(decoded['dur'].toList()).deepEquals(df['dur'].toList());

      // Empty schema DataFrame
      final emptyBytes = DataFrame(const []).toParquet();
      final emptyDecoded = DataFrame.fromParquet(emptyBytes);
      check(emptyDecoded.columnCount).equals(0);

      // Unsupported ObjectSeries throws UnsupportedError
      final unsupported = DataFrame([
        ObjectSeries.fromList('obj', [
          const {'k': 1},
        ]),
      ]);
      check(unsupported.toParquet).throws<UnsupportedError>();
    });

    test('decodes DATA_PAGE_V2, zero-bitwidth dictionary, and rejects malformed chunks', () {
      Uint8List buildSyntheticV2({
        required bool compressed,
        required bool truncateLevels,
        bool corruptChunkBounds = false,
        bool missingDictPage = false,
        bool outOfRangeDictIdx = false,
        bool zeroBitWidthDict = false,
      }) {
        final file = BytesBuilder()..add([0x50, 0x41, 0x52, 0x31]); // PAR1
        var off = 4;
        int? dictOffset;
        if (zeroBitWidthDict || outOfRangeDictIdx) {
          dictOffset = off;
          final dictVals = Uint8List(4);
          ByteData.sublistView(dictVals).setInt32(0, 777, Endian.little);
          final dw = ThriftCompactWriter()..beginStruct();
          dw.writeI32Field(1, 2); // DICTIONARY_PAGE
          dw.writeI32Field(2, dictVals.length);
          dw.writeI32Field(3, dictVals.length);
          dw.writeStructField(7, () {
            dw.writeI32Field(1, 1);
            dw.writeI32Field(2, 0); // PLAIN
          });
          dw.endStruct();
          final dHdr = dw.toBytes();
          file
            ..add(dHdr)
            ..add(dictVals);
          off += dHdr.length + dictVals.length;
        }

        final dataOffset = off;
        final pagePayload = BytesBuilder();
        final int defLen;
        final int enc;
        if (zeroBitWidthDict) {
          // 2 non-null values, bitWidth = 0 (all index 0)
          defLen = 2;
          enc = 8; // RLE_DICTIONARY
          pagePayload
            ..add([4, 1]) // RLE def levels: 2 x 1
            ..add([0]); // bitWidth = 0
        } else if (outOfRangeDictIdx) {
          defLen = 2;
          enc = 8;
          pagePayload
            ..add([4, 1])
            ..add([1, 4, 1]); // bitWidth=1, RLE 2 x index 1 (out of range!)
        } else if (missingDictPage) {
          defLen = 2;
          enc = 8;
          pagePayload
            ..add([4, 1])
            ..add([0]);
        } else {
          defLen = truncateLevels ? 99 : 2;
          enc = 0; // PLAIN
          final vals = Uint8List(8);
          final bd = ByteData.sublistView(vals);
          bd.setInt32(0, 10, Endian.little);
          bd.setInt32(4, 20, Endian.little);
          pagePayload
            ..add([4, 1]) // RLE def levels: 2 x 1
            ..add(vals);
        }
        final pBytes = pagePayload.takeBytes();

        final pw = ThriftCompactWriter()..beginStruct();
        pw.writeI32Field(1, 3); // DATA_PAGE_V2
        pw.writeI32Field(2, pBytes.length);
        pw.writeI32Field(3, pBytes.length);
        pw.writeStructField(8, () {
          pw.writeI32Field(1, 2); // num_values
          pw.writeI32Field(2, 0); // num_nulls
          pw.writeI32Field(3, 2); // num_rows
          pw.writeI32Field(4, enc); // encoding
          pw.writeI32Field(5, defLen); // def_levels_byte_length
          pw.writeI32Field(6, 0); // rep_levels_byte_length
          pw.writeBoolField(7, compressed); // is_compressed
        });
        pw.endStruct();
        final pHdr = pw.toBytes();
        file
          ..add(pHdr)
          ..add(pBytes);
        off += pHdr.length + pBytes.length;

        final chunkStart = dictOffset ?? dataOffset;
        final totalSize = corruptChunkBounds ? 999999 : (off - chunkStart);

        final fw = ThriftCompactWriter()..beginStruct();
        fw.writeI32Field(1, 2);
        fw.writeListField(2, ThriftType.struct, 2, () {
          fw.beginStruct();
          fw.writeStringField(4, 'schema');
          fw.writeI32Field(5, 1);
          fw.endStruct();

          fw.beginStruct();
          fw.writeI32Field(1, 1); // INT32
          fw.writeI32Field(3, 1); // OPTIONAL
          fw.writeStringField(4, 'x');
          fw.endStruct();
        });
        fw.writeI64Field(3, 2);
        fw.writeListField(4, ThriftType.struct, 1, () {
          fw.beginStruct();
          fw.writeListField(1, ThriftType.struct, 1, () {
            fw.beginStruct();
            fw.writeI64Field(2, chunkStart);
            fw.writeStructField(3, () {
              fw.writeI32Field(1, 1); // INT32
              fw.writeListField(2, ThriftType.i32, 1, () {
                fw.writeZigZagVarInt32(enc);
              });
              fw.writeListField(3, ThriftType.binary, 1, () {
                fw.writeString('x');
              });
              fw.writeI32Field(4, 0); // UNCOMPRESSED
              fw.writeI64Field(5, 2);
              fw.writeI64Field(6, totalSize);
              fw.writeI64Field(7, totalSize);
              fw.writeI64Field(9, dataOffset);
              if (dictOffset != null) fw.writeI64Field(11, dictOffset);
            });
            fw.endStruct();
          });
          fw.writeI64Field(2, totalSize);
          fw.writeI64Field(3, 2);
          fw.endStruct();
        });
        fw.endStruct();
        final footer = fw.toBytes();
        final lenBuf = Uint8List(4);
        ByteData.sublistView(lenBuf).setUint32(0, footer.length, Endian.little);
        file
          ..add(footer)
          ..add(lenBuf)
          ..add([0x50, 0x41, 0x52, 0x31]);
        return file.takeBytes();
      }

      final v2Plain = DataFrame.fromParquet(
        buildSyntheticV2(compressed: false, truncateLevels: false),
      );
      check(v2Plain['x'].toList()).deepEquals([10, 20]);

      final v2Comp = DataFrame.fromParquet(
        buildSyntheticV2(compressed: true, truncateLevels: false),
      );
      check(v2Comp['x'].toList()).deepEquals([10, 20]);

      final v2ZeroDict = DataFrame.fromParquet(
        buildSyntheticV2(
          compressed: false,
          truncateLevels: false,
          zeroBitWidthDict: true,
        ),
      );
      check(v2ZeroDict['x'].toList()).deepEquals([777, 777]);

      check(
        () => DataFrame.fromParquet(
          buildSyntheticV2(compressed: false, truncateLevels: true),
        ),
      ).throws<FormatException>();
      check(
        () => DataFrame.fromParquet(
          buildSyntheticV2(
            compressed: false,
            truncateLevels: false,
            corruptChunkBounds: true,
          ),
        ),
      ).throws<FormatException>();
      check(
        () => DataFrame.fromParquet(
          buildSyntheticV2(
            compressed: false,
            truncateLevels: false,
            missingDictPage: true,
          ),
        ),
      ).throws<FormatException>();
      check(
        () => DataFrame.fromParquet(
          buildSyntheticV2(
            compressed: false,
            truncateLevels: false,
            outOfRangeDictIdx: true,
          ),
        ),
      ).throws<FormatException>();
    });
  });
}
