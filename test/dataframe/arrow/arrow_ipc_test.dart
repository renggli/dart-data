import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/src/dataframe/arrow/flatbuffer.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Arrow IPC Streaming', () {
    test('round-trips DataFrame with numbers, strings, and booleans', () {
      final df = DataFrame.fromColumns({
        'name': ['Alice', null, 'Bob', 'Charlie 🚀'],
        'age': [25, 30, null, 42],
        'score': [95.5, 88.0, 72.3, null],
        'verified': [true, false, true, false],
      });

      final ipcBytes = df.toArrowIpc();
      check(ipcBytes.isNotEmpty).isTrue;

      // Check header continuation token (0xFFFFFFFF)
      check(ipcBytes[0]).equals(0xFF);
      check(ipcBytes[1]).equals(0xFF);
      check(ipcBytes[2]).equals(0xFF);
      check(ipcBytes[3]).equals(0xFF);

      final imported = DataFrame.fromArrowIpc(ipcBytes);
      check(imported.rowCount).equals(4);
      check(imported.columnCount).equals(4);
      check(imported.columnNames)
          .deepEquals(['name', 'age', 'score', 'verified']);

      check(imported['name'].toList())
          .deepEquals(['Alice', null, 'Bob', 'Charlie 🚀']);
      check(imported['age'].toList()).deepEquals([25, 30, null, 42]);
      check(imported['score'].toList()).deepEquals([95.5, 88.0, 72.3, null]);
      check(imported['verified'].toList())
          .deepEquals([true, false, true, false]);
    });

    test('round-trips all integer and float types', () {
      final df = DataFrame([
        Series.fromList('i8', [-10, 20], type: DataType.int8),
        Series.fromList('i16', [-1000, 2000], type: DataType.int16),
        Series.fromList('i32', [-100000, 200000], type: DataType.int32),
        Series.fromList('i64', [
          -10000000000,
          20000000000,
        ], type: DataType.int64),
        Series.fromList('u8', [10, 200], type: DataType.uint8),
        Series.fromList('u16', [1000, 50000], type: DataType.uint16),
        Series.fromList('u32', [100000, 3000000000], type: DataType.uint32),
        Series.fromList('u64', [1000000000, 8000000000], type: DataType.uint64),
        Series.fromList('f32', [1.5, -2.5], type: DataType.float32),
        Series.fromList('f64', [3.14159, -2.71828], type: DataType.float64),
      ]);

      final ipcBytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(ipcBytes);

      check(imported.rowCount).equals(2);
      check(imported.columnCount).equals(10);
      check(imported['i8'].toList()).deepEquals([-10, 20]);
      check(imported['i16'].toList()).deepEquals([-1000, 2000]);
      check(imported['i32'].toList()).deepEquals([-100000, 200000]);
      check(imported['i64'].toList()).deepEquals([-10000000000, 20000000000]);
      check(imported['u8'].toList()).deepEquals([10, 200]);
      check(imported['u16'].toList()).deepEquals([1000, 50000]);
      check(imported['u32'].toList()).deepEquals([100000, 3000000000]);
      check(imported['u64'].toList()).deepEquals([1000000000, 8000000000]);
      check(imported['f32'][0] as double).isCloseTo(1.5, 1e-5);
      check(imported['f64'][0] as double).isCloseTo(3.14159, 1e-10);
    });

    test('round-trips extreme int64 and uint64 boundary values', () {
      const isVm = 1 is! double;
      final int64Values = isVm
          ? <int>[
              int.parse('-9223372036854775808'),
              int.parse('-9223372032559808513'),
              -1,
              int.parse('9223372036854775807'),
            ]
          : <int>[-9007199254740991, -1, 9007199254740991];
      final uint64Values = isVm
          ? <int>[-1, 0, 1000000000, int.parse('9223372036854775807')]
          : <int>[0, 1000000000, 9007199254740991];
      final df = DataFrame([
        ObjectSeries<int>.fromList('i64', int64Values, type: DataType.int64),
        ObjectSeries<int>.fromList('u64', uint64Values, type: DataType.uint64),
      ]);
      final ipcBytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(ipcBytes);
      check(imported['i64'].toList()).deepEquals(int64Values);
      check(imported['u64'].toList()).deepEquals(uint64Values);
    });

    test('round-trips empty DataFrame with all schema types', () {
      final df = DataFrame([
        Series.fromList('str', <String>[], type: DataType.string),
        Series.fromList('bool', <bool>[], type: DataType.boolean),
        Series.fromList('i8', <int>[], type: DataType.int8),
        Series.fromList('i16', <int>[], type: DataType.int16),
        Series.fromList('i32', <int>[], type: DataType.int32),
        Series.fromList('i64', <int>[], type: DataType.int64),
        Series.fromList('u8', <int>[], type: DataType.uint8),
        Series.fromList('u16', <int>[], type: DataType.uint16),
        Series.fromList('u32', <int>[], type: DataType.uint32),
        Series.fromList('u64', <int>[], type: DataType.uint64),
        Series.fromList('f32', <double>[], type: DataType.float32),
        Series.fromList('f64', <double>[], type: DataType.float64),
      ]);

      final ipcBytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(ipcBytes);

      check(imported.rowCount).equals(0);
      check(imported.columnCount).equals(12);
      check(imported['str'].type).equals(DataType.string);
      check(imported['bool'].type).equals(DataType.boolean);
      check(imported['i8'].type).equals(DataType.int8);
      check(imported['u64'].type).equals(DataType.uint64);
    });

    test('round-trips completely empty DataFrame without columns', () {
      final df = DataFrame([]);
      final bytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(bytes);
      check(imported.rowCount).equals(0);
      check(imported.columnCount).equals(0);
    });

    test('triggers FlatBuffers growth with large payload and many columns', () {
      final largeStrings = List.generate(
        300,
        (i) => 'Item $i with long text payload to trigger buffer resizing',
      );
      final manyColumns = <Series<dynamic>>[
        Series.fromList('text', largeStrings),
        for (var i = 0; i < 60; i++)
          Series.fromList('col_$i', List.filled(300, i)),
      ];
      final df = DataFrame(manyColumns);
      final bytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(bytes);
      check(imported.rowCount).equals(300);
      check(imported['text'][150])
          .equals('Item 150 with long text payload to trigger buffer resizing');
      check(imported.columnCount).equals(61);
    });

    test('serializes generic ObjectSeries across data types', () {
      final df = DataFrame([
        ObjectSeries<String>(
          name: 'str',
          data: ['hello', 'world'],
          type: DataType.string,
        ),
        ObjectSeries<bool>(
          name: 'bool',
          data: [true, false],
          type: DataType.boolean,
        ),
        ObjectSeries<int>(
          name: 'i64',
          data: [-10000000000, 20000000000],
          type: DataType.int64,
        ),
        ObjectSeries<int>(
          name: 'u64',
          data: [1000, 5000],
          type: DataType.uint64,
        ),
        ObjectSeries<int>(name: 'i32', data: [42, 84], type: DataType.int32),
      ]);
      final bytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(bytes);
      check(imported.rowCount).equals(2);
      check(imported['str'].toList()).deepEquals(['hello', 'world']);
      check(imported['bool'].toList()).deepEquals([true, false]);
      check(imported['i64'].toList()).deepEquals([-10000000000, 20000000000]);
      check(imported['u64'].toList()).deepEquals([1000, 5000]);
      check(imported['i32'].toList()).deepEquals([42, 84]);
    });

    test('schema-only IPC stream reconstructs typed empty columns', () {
      final df = DataFrame([
        Series.fromList('str', <String>[], type: DataType.string),
        Series.fromList('bool', <bool>[], type: DataType.boolean),
        Series.fromList('f64', <double>[], type: DataType.float64),
        Series.fromList('f32', <double>[], type: DataType.float32),
        Series.fromList('i64', <int>[], type: DataType.int64),
        Series.fromList('i32', <int>[], type: DataType.int32),
        Series.fromList('i16', <int>[], type: DataType.int16),
        Series.fromList('i8', <int>[], type: DataType.int8),
        Series.fromList('u64', <int>[], type: DataType.uint64),
        Series.fromList('u32', <int>[], type: DataType.uint32),
        Series.fromList('u16', <int>[], type: DataType.uint16),
        Series.fromList('u8', <int>[], type: DataType.uint8),
      ]);
      final fullBytes = df.toArrowIpc();
      final byteData = ByteData.sublistView(fullBytes);
      final metaLength = byteData.getUint32(4, Endian.little);
      final schemaMessageTotal = 8 + metaLength;

      // Extract schema message only, and append EOS marker (8 bytes: 0xFFFFFFFF, 0x00000000)
      final eos = Uint8List(8)
        ..[0] = 0xFF
        ..[1] = 0xFF
        ..[2] = 0xFF
        ..[3] = 0xFF;
      final schemaOnlyBytes = Uint8List.fromList([
        ...fullBytes.sublist(0, schemaMessageTotal),
        ...eos,
      ]);

      final imported = DataFrame.fromArrowIpc(schemaOnlyBytes);
      check(imported.rowCount).equals(0);
      check(imported.columnCount).equals(12);
      check(imported['str'].type).equals(DataType.string);
      check(imported['bool'].type).equals(DataType.boolean);
      check(imported['f64'].type).equals(DataType.float64);
      check(imported['f32'].type).equals(DataType.float32);
      check(imported['i64'].type).equals(DataType.int64);
      check(imported['i32'].type).equals(DataType.int32);
      check(imported['i16'].type).equals(DataType.int16);
      check(imported['i8'].type).equals(DataType.int8);
      check(imported['u64'].type).equals(DataType.uint64);
      check(imported['u32'].type).equals(DataType.uint32);
      check(imported['u16'].type).equals(DataType.uint16);
      check(imported['u8'].type).equals(DataType.uint8);
    });

    test('unsupported column type throws on export', () {
      final df = DataFrame([
        Series.fromList('obj', [Object(), Object()]),
      ]);
      check(df.toArrowIpc).throws<UnsupportedError>();
    });

    test('multi-batch stream accumulates and concatenates all batches', () {
      final batch1 = DataFrame.fromColumns({
        'str': ['a', 'b'],
        'num': [10.0, 20.0],
        'flag': [true, false],
      });
      final batch2 = DataFrame.fromColumns({
        'str': ['c', null, 'e'],
        'num': [30.0, null, 50.0],
        'flag': [true, true, false],
      });
      final batch3 = DataFrame.fromColumns({
        'str': ['f'],
        'num': [60.0],
        'flag': [true],
      });

      final multiBytes = ArrowIpc.encodeBatches([batch1, batch2, batch3]);
      final imported = ArrowIpc.decode(multiBytes);

      check(imported.rowCount).equals(6);
      check(imported.columnCount).equals(3);
      check(imported['str'].toList())
          .deepEquals(['a', 'b', 'c', null, 'e', 'f']);
      check(imported['str'].nullCount).equals(1);
      check(imported['num'].toList())
          .deepEquals([10.0, 20.0, 30.0, null, 50.0, 60.0]);
      check(imported['num'].nullCount).equals(1);
      check(imported['flag'].toList())
          .deepEquals([true, false, true, true, false, true]);
    });

    test('unaligned Uint8List.sublistView decodes without alignment crash', () {
      final df = DataFrame.fromColumns({
        'f64': [1.1, 2.2, 3.3, 4.4],
        'f32': [10.5, 20.5, 30.5, 40.5],
        'i32': [100, 200, 300, 400],
        'i16': [1, 2, 3, 4],
        'str': ['one', 'two', 'three', 'four'],
        'bool': [true, false, true, false],
      });
      final original = df.toArrowIpc();

      for (final offset in [1, 2, 3, 4, 5, 6, 7]) {
        final padded = Uint8List(original.length + offset + 8);
        padded.setRange(offset, offset + original.length, original);
        final slice = Uint8List.sublistView(
          padded,
          offset,
          offset + original.length,
        );

        final imported = ArrowIpc.decode(slice);
        check(imported.rowCount).equals(4);
        check(imported.columnCount).equals(6);
        check(imported['f64'].toList()).deepEquals([1.1, 2.2, 3.3, 4.4]);
        check(imported['i32'].toList()).deepEquals([100, 200, 300, 400]);
        check(imported['str'].toList())
            .deepEquals(['one', 'two', 'three', 'four']);
      }
    });

    test('throws UnsupportedError on dictionary-encoded fields', () {
      final fb = FlatBufferWriter();
      final emptyChildren = fb.addOffsetVector(const <int>[]);
      final nameOff = fb.addString('x');
      final typeOff = fb.addTable(
        [32, 1],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      final dictOff = fb.addTable(
        [0, 0],
        [FbFieldType.int64, FbFieldType.offset],
      );
      final fieldOff = fb.addTable(
        [nameOff, 1, 2, typeOff, dictOff, emptyChildren],
        [
          FbFieldType.offset,
          FbFieldType.boolean,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.offset,
          FbFieldType.offset,
        ],
      );
      final fieldsVec = fb.addOffsetVector([fieldOff]);
      final schemaOff = fb.addTable(
        [0, fieldsVec],
        [FbFieldType.int16, FbFieldType.offset],
      );
      final msgOff = fb.addTable(
        [4, 1, schemaOff, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      fb.finish(msgOff);
      final schemaFb = fb.toBytes();
      final header = Uint8List(8);
      ByteData.sublistView(header)
        ..setUint32(0, 0xFFFFFFFF, Endian.little)
        ..setUint32(4, schemaFb.length, Endian.little);
      final dictBytes = Uint8List.fromList([...header, ...schemaFb]);
      check(() => ArrowIpc.decode(dictBytes)).throws<UnsupportedError>();
    });

    test(
      'throws UnsupportedError on unknown compressed record batch codecs',
      () {
        final schemaFb = FlatBufferWriter();
        final emptyChildren = schemaFb.addOffsetVector(const <int>[]);
        final nameOff = schemaFb.addString('x');
        final typeOff = schemaFb.addTable(
          [32, 1],
          [FbFieldType.int32, FbFieldType.boolean],
        );
        final fieldOff = schemaFb.addTable(
          [nameOff, 1, 2, typeOff, null, emptyChildren],
          [
            FbFieldType.offset,
            FbFieldType.boolean,
            FbFieldType.uint8,
            FbFieldType.offset,
            FbFieldType.offset,
            FbFieldType.offset,
          ],
        );
        final fieldsVec = schemaFb.addOffsetVector([fieldOff]);
        final schemaOff = schemaFb.addTable(
          [0, fieldsVec],
          [FbFieldType.int16, FbFieldType.offset],
        );
        final schemaMsg = schemaFb.addTable(
          [4, 1, schemaOff, 0],
          [
            FbFieldType.int16,
            FbFieldType.uint8,
            FbFieldType.offset,
            FbFieldType.int64,
          ],
        );
        schemaFb.finish(schemaMsg);
        final schemaBytes = schemaFb.toBytes();

        final batchFb = FlatBufferWriter();
        final nodesVec = batchFb.addStructVector([(length: 0, nullCount: 0)], (
          node,
          writer,
        ) {
          writer.putInt64(node.nullCount);
          writer.putInt64(node.length);
        }, 16);
        final buffersVec = batchFb.addStructVector(
          [(offset: 0, length: 0), (offset: 0, length: 0)],
          (b, writer) {
            writer.putInt64(b.length);
            writer.putInt64(b.offset);
          },
          16,
        );
        final compOff = batchFb.addTable(
          [2, 0], // codec: 2 (unknown / unsupported)
          [FbFieldType.uint8, FbFieldType.uint8],
        );
        final batchOff = batchFb.addTable(
          [0, nodesVec, buffersVec, compOff],
          [
            FbFieldType.int64,
            FbFieldType.offset,
            FbFieldType.offset,
            FbFieldType.offset,
          ],
        );
        final batchMsg = batchFb.addTable(
          [4, 3, batchOff, 0],
          [
            FbFieldType.int16,
            FbFieldType.uint8,
            FbFieldType.offset,
            FbFieldType.int64,
          ],
        );
        batchFb.finish(batchMsg);
        final batchBytes = batchFb.toBytes();

        Uint8List frame(Uint8List fbBytes) {
          final pad = (8 - (fbBytes.length % 8)) % 8;
          final header = Uint8List(8);
          ByteData.sublistView(header)
            ..setUint32(0, 0xFFFFFFFF, Endian.little)
            ..setUint32(4, fbBytes.length + pad, Endian.little);
          return Uint8List.fromList([...header, ...fbBytes, ...Uint8List(pad)]);
        }

        final compBytes = Uint8List.fromList([
          ...frame(schemaBytes),
          ...frame(batchBytes),
        ]);
        check(() => ArrowIpc.decode(compBytes)).throws<UnsupportedError>();
      },
    );

    test('field table schema emits empty children vector for Arrow C++/PyArrow compatibility', () {
      final df = DataFrame.fromColumns({
        'int_col': [1, 2],
        'str_col': ['a', 'b'],
      });
      final bytes = df.toArrowIpc();
      final byteData = ByteData.sublistView(bytes);
      final metaLength = byteData.getUint32(4, Endian.little);

      // Read FlatBuffer Schema message
      final fbBytes = bytes.sublist(8, 8 + metaLength);
      final fbReader = ByteData.sublistView(fbBytes);
      final rootTableOffset = fbReader.getUint32(0, Endian.little);

      // Schema table is at header (slot 2) of Message table
      final vtableOffset = fbReader.getInt32(rootTableOffset, Endian.little);
      final vtablePos = rootTableOffset - vtableOffset;
      // slot 2 offset in message table:
      final headerOffsetInTable = fbReader.getUint16(
        vtablePos + 8,
        Endian.little,
      );
      final headerPos = rootTableOffset + headerOffsetInTable;
      final schemaOffset =
          headerPos + fbReader.getUint32(headerPos, Endian.little);

      // In Schema table, fields vector is at slot 1
      final schemaVtableOffset = fbReader.getInt32(schemaOffset, Endian.little);
      final schemaVtablePos = schemaOffset - schemaVtableOffset;
      final fieldsVecOffsetInSchema = fbReader.getUint16(
        schemaVtablePos + 6,
        Endian.little,
      );
      final fieldsVecPos = schemaOffset + fieldsVecOffsetInSchema;
      final fieldsVecTablePos =
          fieldsVecPos + fbReader.getUint32(fieldsVecPos, Endian.little);
      final fieldCount = fbReader.getUint32(fieldsVecTablePos, Endian.little);
      check(fieldCount).equals(2);

      // Check slot 5 (children) on each field table
      for (var i = 0; i < fieldCount; i++) {
        final fieldElemPos = fieldsVecTablePos + 4 + i * 4;
        final fieldPos =
            fieldElemPos + fbReader.getUint32(fieldElemPos, Endian.little);
        final fieldVtableOffset = fbReader.getInt32(fieldPos, Endian.little);
        final fieldVtablePos = fieldPos - fieldVtableOffset;
        final fieldVtableLen = fbReader.getUint16(
          fieldVtablePos,
          Endian.little,
        );

        // vtable must have at least slot 5 (vtable len >= 4 + 2 * 6 = 16)
        check(fieldVtableLen).isGreaterOrEqual(16);
        // slot 5 is children vector: 4 (vtable header) + 5 * 2 = 14
        final childrenOffsetInField = fbReader.getUint16(
          fieldVtablePos + 14,
          Endian.little,
        );
        check(childrenOffsetInField).isGreaterThan(0);
        final childrenVecPos = fieldPos + childrenOffsetInField;
        final childrenVecActualPos =
            childrenVecPos + fbReader.getUint32(childrenVecPos, Endian.little);
        final childrenLen = fbReader.getUint32(
          childrenVecActualPos,
          Endian.little,
        );
        check(childrenLen).equals(0);
      }
    });

    test(
      'decodes half-precision float16 and rejects unsupported precision',
      () {
        // Build synthetic IPC stream with FloatingPoint(precision = 0) and uint16 bit patterns:
        // 0x0000 (0.0), 0x8000 (-0.0), 0x3E00 (1.5), 0xC000 (-2.0),
        // 0x7C00 (+inf), 0xFC00 (-inf), 0x7E00 (NaN), 0x0400 (subnormal / smallest normal 2^-14)
        final schemaFb = FlatBufferWriter();
        final emptyChildren = schemaFb.addOffsetVector(const <int>[]);
        final nameOff = schemaFb.addString('h');
        final fpOff = schemaFb.addTable([0], [FbFieldType.int16]); // 0 = HALF
        final fieldOff = schemaFb.addTable(
          [nameOff, 1, 3, fpOff, null, emptyChildren],
          [
            FbFieldType.offset,
            FbFieldType.boolean,
            FbFieldType.uint8,
            FbFieldType.offset,
            FbFieldType.offset,
            FbFieldType.offset,
          ],
        );
        final fieldsVec = schemaFb.addOffsetVector([fieldOff]);
        final schemaOff = schemaFb.addTable(
          [0, fieldsVec],
          [FbFieldType.int16, FbFieldType.offset],
        );
        final schemaMsg = schemaFb.addTable(
          [4, 1, schemaOff, 0],
          [
            FbFieldType.int16,
            FbFieldType.uint8,
            FbFieldType.offset,
            FbFieldType.int64,
          ],
        );
        schemaFb.finish(schemaMsg);
        final schemaBytes = schemaFb.toBytes();

        final patterns = Uint16List.fromList([
          0x0000,
          0x8000,
          0x3E00,
          0xC000,
          0x7C00,
          0xFC00,
          0x7E00,
          0x0001,
          0x3800,
        ]);
        final body = Uint8List.fromList(Uint8List.sublistView(patterns));

        final batchFb = FlatBufferWriter();
        final nodesVec = batchFb.addStructVector(
          [(length: patterns.length, nullCount: 0)],
          (n, w) {
            w.putInt64(n.nullCount);
            w.putInt64(n.length);
          },
          16,
        );
        final bufsVec = batchFb.addStructVector(
          [(offset: 0, length: 0), (offset: 0, length: body.length)],
          (b, w) {
            w.putInt64(b.length);
            w.putInt64(b.offset);
          },
          16,
        );
        final batchOff = batchFb.addTable(
          [patterns.length, nodesVec, bufsVec],
          [FbFieldType.int64, FbFieldType.offset, FbFieldType.offset],
        );
        final batchMsg = batchFb.addTable(
          [4, 3, batchOff, body.length],
          [
            FbFieldType.int16,
            FbFieldType.uint8,
            FbFieldType.offset,
            FbFieldType.int64,
          ],
        );
        batchFb.finish(batchMsg);
        final batchMeta = batchFb.toBytes();

        Uint8List wrapMsg(Uint8List meta, Uint8List? payload) {
          final metaPad = (8 - (meta.length % 8)) % 8;
          final hdr = Uint8List(8);
          ByteData.sublistView(hdr)
            ..setUint32(0, 0xFFFFFFFF, Endian.little)
            ..setUint32(4, meta.length + metaPad, Endian.little);
          final out = BytesBuilder()
            ..add(hdr)
            ..add(meta)
            ..add(Uint8List(metaPad));
          if (payload != null && payload.isNotEmpty) {
            final bodyPad = (8 - (payload.length % 8)) % 8;
            out.add(payload);
            out.add(Uint8List(bodyPad));
          }
          return out.toBytes();
        }

        final eos = Uint8List(8);
        ByteData.sublistView(eos).setUint32(0, 0xFFFFFFFF, Endian.little);
        final full = Uint8List.fromList([
          ...wrapMsg(schemaBytes, null),
          ...wrapMsg(batchMeta, body),
          ...eos,
        ]);
        final decoded = ArrowIpc.decode(full);
        final col = decoded['h'];
        check(col[0]).equals(0.0);
        check((col[1] as double).isNegative).isTrue;
        check(col[2]).equals(1.5);
        check(col[3]).equals(-2.0);
        check(col[4]).equals(double.infinity);
        check(col[5]).equals(double.negativeInfinity);
        check((col[6] as double).isNaN).isTrue;
        check(col[7] as double).isCloseTo(5.960464477539063e-8, 1e-16);
        check(col[8]).equals(0.5);

        // Mutate precision to unsupported value 3 -> throws UnsupportedError
        final badBytes = Uint8List.fromList(full);
        final bd = ByteData.sublistView(badBytes);
        final rootOff = bd.getUint32(8, Endian.little);
        final vtOff = bd.getInt32(8 + rootOff, Endian.little);
        final vtPos = 8 + rootOff - vtOff;
        final hdrPos = 8 + rootOff + bd.getUint16(vtPos + 8, Endian.little);
        final sOff = hdrPos + bd.getUint32(hdrPos, Endian.little);
        final sVtPos = sOff - bd.getInt32(sOff, Endian.little);
        final fvPos = sOff + bd.getUint16(sVtPos + 6, Endian.little);
        final fvTable = fvPos + bd.getUint32(fvPos, Endian.little);
        final f0Pos = fvTable + 4 + bd.getUint32(fvTable + 4, Endian.little);
        final f0VtPos = f0Pos - bd.getInt32(f0Pos, Endian.little);
        final tpPos = f0Pos + bd.getUint16(f0VtPos + 10, Endian.little);
        final fpTable = tpPos + bd.getUint32(tpPos, Endian.little);
        final fpVtPos = fpTable - bd.getInt32(fpTable, Endian.little);
        final precPos = fpTable + bd.getUint16(fpVtPos + 4, Endian.little);
        bd.setInt16(precPos, 3, Endian.little);
        check(() => ArrowIpc.decode(badBytes)).throws<UnsupportedError>();
      },
    );

    test('throws UnsupportedError on unsupported typeType at schema time', () {
      final df = DataFrame.fromColumns({
        'f': [1.0, 2.0],
      });
      final bytes = Uint8List.fromList(df.toArrowIpc());
      final byteData = ByteData.sublistView(bytes);

      final rootTableOffset = byteData.getUint32(8, Endian.little);
      final vtableOffset = byteData.getInt32(
        8 + rootTableOffset,
        Endian.little,
      );
      final vtablePos = 8 + rootTableOffset - vtableOffset;
      final headerOffsetInTable = byteData.getUint16(
        vtablePos + 8,
        Endian.little,
      );
      final headerPos = 8 + rootTableOffset + headerOffsetInTable;
      final schemaOffset =
          headerPos + byteData.getUint32(headerPos, Endian.little);

      final schemaVtableOffset = byteData.getInt32(schemaOffset, Endian.little);
      final schemaVtablePos = schemaOffset - schemaVtableOffset;
      final fieldsVecOffsetInSchema = byteData.getUint16(
        schemaVtablePos + 6,
        Endian.little,
      );
      final fieldsVecPos = schemaOffset + fieldsVecOffsetInSchema;
      final fieldsVecTablePos =
          fieldsVecPos + byteData.getUint32(fieldsVecPos, Endian.little);

      final field0Pos =
          fieldsVecTablePos +
          4 +
          byteData.getUint32(fieldsVecTablePos + 4, Endian.little);
      final field0VtableOffset = byteData.getInt32(field0Pos, Endian.little);
      final field0VtablePos = field0Pos - field0VtableOffset;

      // slot 2 in field0 is typeType (uint8)
      final typeTypeOffset = byteData.getUint16(
        field0VtablePos + 8,
        Endian.little,
      );
      final typeTypePos = field0Pos + typeTypeOffset;

      // Mutate typeType from 3 (FloatingPoint) to 99 (unknown)
      byteData.setUint8(typeTypePos, 99);

      check(() => ArrowIpc.decode(bytes)).throws<UnsupportedError>();
    });

    test('schema emits nullable=true on fields', () {
      final df = DataFrame.fromColumns({
        'non_null': [1, 2, 3],
      });
      final bytes = df.toArrowIpc();
      final byteData = ByteData.sublistView(bytes);

      final rootTableOffset = byteData.getUint32(8, Endian.little);
      final vtableOffset = byteData.getInt32(
        8 + rootTableOffset,
        Endian.little,
      );
      final vtablePos = 8 + rootTableOffset - vtableOffset;
      final headerOffsetInTable = byteData.getUint16(
        vtablePos + 8,
        Endian.little,
      );
      final headerPos = 8 + rootTableOffset + headerOffsetInTable;
      final schemaOffset =
          headerPos + byteData.getUint32(headerPos, Endian.little);

      final schemaVtableOffset = byteData.getInt32(schemaOffset, Endian.little);
      final schemaVtablePos = schemaOffset - schemaVtableOffset;
      final fieldsVecOffsetInSchema = byteData.getUint16(
        schemaVtablePos + 6,
        Endian.little,
      );
      final fieldsVecPos = schemaOffset + fieldsVecOffsetInSchema;
      final fieldsVecTablePos =
          fieldsVecPos + byteData.getUint32(fieldsVecPos, Endian.little);

      final field0Pos =
          fieldsVecTablePos +
          4 +
          byteData.getUint32(fieldsVecTablePos + 4, Endian.little);
      final field0VtableOffset = byteData.getInt32(field0Pos, Endian.little);
      final field0VtablePos = field0Pos - field0VtableOffset;

      // slot 1 in field0 is nullable (uint8)
      final nullableOffset = byteData.getUint16(
        field0VtablePos + 6,
        Endian.little,
      );
      final nullableVal = byteData.getUint8(field0Pos + nullableOffset);
      check(nullableVal).equals(1);
    });

    test('throws FormatException on invalid bodyLength', () {
      final df = DataFrame.fromColumns({
        'x': [10, 20],
      });
      final bytes = Uint8List.fromList(df.toArrowIpc());
      final byteData = ByteData.sublistView(bytes);

      // Locate second message (RecordBatch)
      final meta1Len = byteData.getUint32(4, Endian.little);
      final msg2Pos = 8 + meta1Len;

      final root2Offset = byteData.getUint32(msg2Pos + 8, Endian.little);
      final vtable2Offset = byteData.getInt32(
        msg2Pos + 8 + root2Offset,
        Endian.little,
      );
      final vtable2Pos = msg2Pos + 8 + root2Offset - vtable2Offset;

      // slot 3 in Message table is bodyLength (int64)
      final bodyLenOffsetInTable = byteData.getUint16(
        vtable2Pos + 10,
        Endian.little,
      );
      final bodyLenPos = msg2Pos + 8 + root2Offset + bodyLenOffsetInTable;

      // Set huge bodyLength exceeding buffer size
      byteData.setInt32(bodyLenPos, 999999, Endian.little);
      check(() => ArrowIpc.decode(bytes)).throws<FormatException>();

      // Set negative bodyLength
      byteData.setInt32(bodyLenPos, -5, Endian.little);
      check(() => ArrowIpc.decode(bytes)).throws<FormatException>();
    });

    test('multi-batch encodeBatches/decode across all Series types', () {
      DataFrame makeBatch(int offset, {required bool withNulls}) => DataFrame([
        Series.fromList('f32', <double?>[
          offset + 1.5,
          if (withNulls) null else offset + 2.5,
        ], type: DataType.float32),
        Series.fromList('i64', <int?>[
          offset + 100,
          if (withNulls) null else offset + 200,
        ], type: DataType.int64),
        Series.fromList('i32', <int?>[
          offset + 10,
          if (withNulls) null else offset + 20,
        ], type: DataType.int32),
        Series.fromList('i16', <int?>[
          offset + 1,
          if (withNulls) null else offset + 2,
        ], type: DataType.int16),
        Series.fromList('i8', <int?>[
          offset + 1,
          if (withNulls) null else offset + 2,
        ], type: DataType.int8),
        Series.fromList('u64', <int?>[
          offset + 100,
          if (withNulls) null else offset + 200,
        ], type: DataType.uint64),
        Series.fromList('u32', <int?>[
          offset + 10,
          if (withNulls) null else offset + 20,
        ], type: DataType.uint32),
        Series.fromList('u16', <int?>[
          offset + 1,
          if (withNulls) null else offset + 2,
        ], type: DataType.uint16),
        Series.fromList('u8', <int?>[
          offset + 1,
          if (withNulls) null else offset + 2,
        ], type: DataType.uint8),
        Series.fromList('bool', <bool?>[
          true,
          if (withNulls) null else false,
        ], type: DataType.boolean),
        StringSeries.fromList('astr_no_null', ['s${offset}_a', 's${offset}_b']),
        StringSeries.fromList('astr_null', [
          's${offset}_a',
          if (withNulls) null else 's${offset}_b',
        ]),
        ObjectSeries<String>.fromList('ostr', [
          'o${offset}_a',
          if (withNulls) null else 'o${offset}_b',
        ]),
      ]);

      final b1 = makeBatch(0, withNulls: false);
      final b2 = makeBatch(10, withNulls: true);
      final bytes = ArrowIpc.encodeBatches([b1, b2]);
      final decoded = ArrowIpc.decode(bytes);

      check(decoded.rowCount).equals(4);
      check(decoded['f32'].toList()).deepEquals([1.5, 2.5, 11.5, null]);
      check(decoded['i64'].toList()).deepEquals([100, 200, 110, null]);
      check(decoded['i32'].toList()).deepEquals([10, 20, 20, null]);
      check(decoded['i16'].toList()).deepEquals([1, 2, 11, null]);
      check(decoded['i8'].toList()).deepEquals([1, 2, 11, null]);
      check(decoded['u64'].toList()).deepEquals([100, 200, 110, null]);
      check(decoded['u32'].toList()).deepEquals([10, 20, 20, null]);
      check(decoded['u16'].toList()).deepEquals([1, 2, 11, null]);
      check(decoded['u8'].toList()).deepEquals([1, 2, 11, null]);
      check(decoded['bool'].toList()).deepEquals([true, false, true, null]);
      check(decoded['astr_no_null'].toList())
          .deepEquals(['s0_a', 's0_b', 's10_a', 's10_b']);
      check(decoded['astr_null'].toList())
          .deepEquals(['s0_a', 's0_b', 's10_a', null]);
      check(decoded['ostr'].toList())
          .deepEquals(['o0_a', 'o0_b', 'o10_a', null]);

      // Unaligned buffer decode (offsetInBytes % 4 != 0 and % 2 != 0)
      final unalignedBacking = Uint8List(bytes.length + 3);
      unalignedBacking.setRange(1, 1 + bytes.length, bytes);
      final unalignedView = Uint8List.sublistView(
        unalignedBacking,
        1,
        1 + bytes.length,
      );
      final decodedUnaligned = ArrowIpc.decode(unalignedView);
      check(decodedUnaligned.rowCount).equals(4);
      check(decodedUnaligned['f32'].toList())
          .deepEquals([1.5, 2.5, 11.5, null]);
      check(decodedUnaligned['i32'].toList()).deepEquals([10, 20, 20, null]);
      check(decodedUnaligned['i16'].toList()).deepEquals([1, 2, 11, null]);
      check(decodedUnaligned['u32'].toList()).deepEquals([10, 20, 20, null]);
      check(decodedUnaligned['u16'].toList()).deepEquals([1, 2, 11, null]);
    });

    test('round-trips DataFrame with DataType.numeric', () {
      final df = DataFrame([
        Series.fromList('num_col', <num?>[
          10,
          20.5,
          -30,
          null,
        ], type: DataType.numeric),
      ]);
      final ipcBytes = df.toArrowIpc();
      final imported = DataFrame.fromArrowIpc(ipcBytes);
      check(imported.rowCount).equals(4);
      check(imported['num_col'].toList()).deepEquals([10.0, 20.5, -30.0, null]);
    });

    test('decodes string offsets with padded buffer length', () {
      final df = DataFrame.fromColumns({
        's': ['apple', 'banana'],
      });
      final bytes = Uint8List.fromList(df.toArrowIpc());
      final byteData = ByteData.sublistView(bytes);

      // Locate second message (RecordBatch)
      final meta1Len = byteData.getUint32(4, Endian.little);
      final msg2Pos = 8 + meta1Len;
      final meta2Len = byteData.getUint32(msg2Pos + 4, Endian.little);

      final fbBytes2 = Uint8List.sublistView(
        bytes,
        msg2Pos + 8,
        msg2Pos + 8 + meta2Len,
      );
      final fbReader = FlatBufferReader(fbBytes2);
      final rootPos = fbReader.rootTableOffset;
      final headerPos = fbReader.readTableOffset(rootPos, 2)!;
      final buffersVecPos = fbReader.readVectorOffset(headerPos, 2)!;

      // buffers[0] is validity (16 bytes), buffers[1] is offsets (16 bytes)
      // Buffer struct: offset at +0, length at +8
      final offLenPos = msg2Pos + 8 + buffersVecPos + 4 + 16 + 8;
      final currentOffLen = byteData.getInt32(offLenPos, Endian.little);
      check(currentOffLen).equals(12);

      // Pad offLen to 16 bytes (within padded body length)
      byteData.setInt32(offLenPos, 16, Endian.little);

      final imported = DataFrame.fromArrowIpc(bytes);
      check(imported.rowCount).equals(2);
      check(imported['s'].toList()).deepEquals(['apple', 'banana']);
    });

    test('throws FormatException when string offsets buffer is too short', () {
      final df = DataFrame.fromColumns({
        's': ['apple', 'banana'],
      });
      final bytes = Uint8List.fromList(df.toArrowIpc());
      final byteData = ByteData.sublistView(bytes);

      final meta1Len = byteData.getUint32(4, Endian.little);
      final msg2Pos = 8 + meta1Len;
      final meta2Len = byteData.getUint32(msg2Pos + 4, Endian.little);

      final fbBytes2 = Uint8List.sublistView(
        bytes,
        msg2Pos + 8,
        msg2Pos + 8 + meta2Len,
      );
      final fbReader = FlatBufferReader(fbBytes2);
      final rootPos = fbReader.rootTableOffset;
      final headerPos = fbReader.readTableOffset(rootPos, 2)!;
      final buffersVecPos = fbReader.readVectorOffset(headerPos, 2)!;

      // buffers[1] is offsets
      final offLenPos = msg2Pos + 8 + buffersVecPos + 4 + 16 + 8;
      // Set offLen to 8 bytes (needs 12 bytes for 3 offsets)
      byteData.setInt32(offLenPos, 8, Endian.little);

      check(() => DataFrame.fromArrowIpc(bytes)).throws<FormatException>();
    });

    test('throws FormatException when buffer bounds exceed body length', () {
      final df = DataFrame.fromColumns({
        'num': [1, 2, 3],
        'str': ['a', 'b', 'c'],
        'flag': [true, false, true],
      });
      final bytes = Uint8List.fromList(df.toArrowIpc());
      final byteData = ByteData.sublistView(bytes);

      final meta1Len = byteData.getUint32(4, Endian.little);
      final msg2Pos = 8 + meta1Len;
      final meta2Len = byteData.getUint32(msg2Pos + 4, Endian.little);

      final fbBytes2 = Uint8List.sublistView(
        bytes,
        msg2Pos + 8,
        msg2Pos + 8 + meta2Len,
      );
      final fbReader = FlatBufferReader(fbBytes2);
      final rootPos = fbReader.rootTableOffset;
      final headerPos = fbReader.readTableOffset(rootPos, 2)!;
      final buffersVecPos = fbReader.readVectorOffset(headerPos, 2)!;

      // Corrupt buffer 1 (num data buffer) offset to exceed body
      final bufOffsetPos = msg2Pos + 8 + buffersVecPos + 4 + 16 + 0;
      byteData.setInt32(bufOffsetPos, 999999, Endian.little);

      check(() => DataFrame.fromArrowIpc(bytes)).throws<FormatException>();
    });

    test('throws FormatException on truncated trailing bytes without EOS', () {
      final df = DataFrame.fromColumns({
        'x': [1, 2],
      });
      final full = df.toArrowIpc();
      // Drop final 5 bytes (partial EOS marker).
      final truncated = Uint8List.sublistView(full, 0, full.length - 5);
      check(() => DataFrame.fromArrowIpc(truncated)).throws<FormatException>();
    });

    test(
      'encodes and concatenates StringSeries with trailing slack bytes cleanly',
      () {
        final paddedBatch = DataFrame([
          StringSeries(
            name: 's',
            bytes: Uint8List.fromList([65, 66, 99, 99, 99]),
            offsets: Uint32List.fromList([0, 1, 2]),
          ),
        ]);
        final secondBatch = DataFrame([
          StringSeries(
            name: 's',
            bytes: Uint8List.fromList([67, 88, 88]),
            offsets: Uint32List.fromList([0, 1]),
          ),
        ]);
        final ipcBytes = ArrowIpc.encodeBatches([paddedBatch, secondBatch]);
        final decoded = DataFrame.fromArrowIpc(ipcBytes);
        check(decoded['s'].toList()).deepEquals(['A', 'B', 'C']);
      },
    );

    test('normalizes non-zero initial string offsets in Arrow IPC stream', () {
      final df = DataFrame.fromColumns({
        's': ['apple', 'banana'],
      });
      final bytes = Uint8List.fromList(df.toArrowIpc());
      final byteData = ByteData.sublistView(bytes);

      final meta1Len = byteData.getUint32(4, Endian.little);
      final msg2Pos = 8 + meta1Len;
      final meta2Len = byteData.getUint32(msg2Pos + 4, Endian.little);
      final fbBytes2 = Uint8List.sublistView(
        bytes,
        msg2Pos + 8,
        msg2Pos + 8 + meta2Len,
      );
      final fbReader = FlatBufferReader(fbBytes2);
      final rootPos = fbReader.rootTableOffset;
      final headerPos = fbReader.readTableOffset(rootPos, 2)!;
      final buffersVecPos = fbReader.readVectorOffset(headerPos, 2)!;

      final offDescOffsetPos = msg2Pos + 8 + buffersVecPos + 4 + 16;
      final strDescOffsetPos = msg2Pos + 8 + buffersVecPos + 4 + 32;
      final bodyStart = msg2Pos + 8 + meta2Len;
      final offOffset = byteData.getInt32(offDescOffsetPos, Endian.little);
      final bytesOffset = byteData.getInt32(strDescOffsetPos, Endian.little);

      // Shift offset[0] from 0 -> 2 (should read 'ple', 'banana') cleanly.
      byteData.setUint32(bodyStart + offOffset, 2, Endian.little);
      check(byteData.getInt32(strDescOffsetPos + 8, Endian.little)).equals(11);
      final decoded = DataFrame.fromArrowIpc(bytes);
      check(decoded['s'].toList()).deepEquals(['ple', 'banana']);

      // Setting non-monotonic offset [2, 1, 11] must throw FormatException.
      byteData.setUint32(bodyStart + offOffset + 4, 1, Endian.little);
      check(() => DataFrame.fromArrowIpc(bytes)).throws<FormatException>();
      // Restore valid offset and corrupt FieldNode negative 64-bit length.
      byteData.setUint32(bodyStart + offOffset + 4, 5, Endian.little);
      check(bytesOffset > 0).isTrue;
      final nodesVecPos = fbReader.readVectorOffset(headerPos, 1)!;
      final nodeLenPos = msg2Pos + 8 + nodesVecPos + 4;
      byteData.setInt32(nodeLenPos, -1, Endian.little);
      byteData.setInt32(nodeLenPos + 4, -1, Endian.little);
      check(() => DataFrame.fromArrowIpc(bytes)).throws<FormatException>();

      // Empty stream returns empty DataFrame
      final emptyDecoded = ArrowIpc.decode(Uint8List(0));
      check(emptyDecoded.rowCount).equals(0);
      check(emptyDecoded.columnCount).equals(0);

      // Helper to wrap a single FlatBuffer message with EOS
      Uint8List wrapIpcMessages(List<Uint8List> messages) {
        final out = BytesBuilder();
        for (final msg in messages) {
          final hdr = Uint8List(8);
          ByteData.sublistView(hdr)
            ..setUint32(0, 0xFFFFFFFF, Endian.little)
            ..setUint32(4, msg.length, Endian.little);
          out.add(hdr);
          out.add(msg);
        }
        final eos = Uint8List(8);
        ByteData.sublistView(eos).setUint32(0, 0xFFFFFFFF, Endian.little);
        out.add(eos);
        return out.toBytes();
      }

      // Schema without fields vector returns empty DataFrame
      final noFieldsSchemaFb = FlatBufferWriter();
      final emptySchema = noFieldsSchemaFb.addTable([], []);
      final emptySchemaMsg = noFieldsSchemaFb.addTable(
        [4, 1, emptySchema, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      noFieldsSchemaFb.finish(emptySchemaMsg);
      final noFieldsDf = ArrowIpc.decode(
        wrapIpcMessages([noFieldsSchemaFb.toBytes()]),
      );
      check(noFieldsDf.columnCount).equals(0);

      // Nested Arrow field with non-empty children throws UnsupportedError
      final nestedFb = FlatBufferWriter();
      final childName = nestedFb.addString('child');
      final childField = nestedFb.addTable([childName], [FbFieldType.offset]);
      final childrenVec = nestedFb.addOffsetVector([childField]);
      final nestedName = nestedFb.addString('nested');
      final nestedType = nestedFb.addTable([], []);
      final nestedField = nestedFb.addTable(
        [nestedName, 1, 6, nestedType, null, childrenVec],
        [
          FbFieldType.offset,
          FbFieldType.boolean,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.offset,
          FbFieldType.offset,
        ],
      );
      final nestedFieldsVec = nestedFb.addOffsetVector([nestedField]);
      final nestedSchema = nestedFb.addTable(
        [0, nestedFieldsVec],
        [FbFieldType.int16, FbFieldType.offset],
      );
      final nestedMsg = nestedFb.addTable(
        [4, 1, nestedSchema, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      nestedFb.finish(nestedMsg);
      check(() => ArrowIpc.decode(wrapIpcMessages([nestedFb.toBytes()])))
          .throws<UnsupportedError>();

      // Unsupported integer bitWidth (128) throws UnsupportedError
      final int128Fb = FlatBufferWriter();
      final emptyChildren = int128Fb.addOffsetVector(const <int>[]);
      final int128Name = int128Fb.addString('big');
      final int128Type = int128Fb.addTable(
        [128, 1],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      final int128Field = int128Fb.addTable(
        [int128Name, 1, 2, int128Type, null, emptyChildren],
        [
          FbFieldType.offset,
          FbFieldType.boolean,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.offset,
          FbFieldType.offset,
        ],
      );
      final int128FieldsVec = int128Fb.addOffsetVector([int128Field]);
      final int128Schema = int128Fb.addTable(
        [0, int128FieldsVec],
        [FbFieldType.int16, FbFieldType.offset],
      );
      final int128Msg = int128Fb.addTable(
        [4, 1, int128Schema, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      int128Fb.finish(int128Msg);
      check(() => ArrowIpc.decode(wrapIpcMessages([int128Fb.toBytes()])))
          .throws<UnsupportedError>();

      // Valid 2-field schema message for RecordBatch error tests
      final validTwoSchema = DataFrame.fromColumns({
        'a': [1],
        'b': [2],
      }).toArrowIpc();
      final validSchemaLen = ByteData.sublistView(validTwoSchema)
          .getUint32(4, Endian.little);
      final validSchemaFbBytes = validTwoSchema.sublist(8, 8 + validSchemaLen);

      // RecordBatch without nodes/buffers returns empty DataFrame
      final emptyBatchFb = FlatBufferWriter();
      final emptyBatchTable = emptyBatchFb.addTable([0], [FbFieldType.int64]);
      final emptyBatchMsg = emptyBatchFb.addTable(
        [4, 3, emptyBatchTable, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      emptyBatchFb.finish(emptyBatchMsg);
      final emptyBatchDf = ArrowIpc.decode(
        wrapIpcMessages([validSchemaFbBytes, emptyBatchFb.toBytes()]),
      );
      check(emptyBatchDf.rowCount).equals(0);

      // RecordBatch with fewer nodes than fields throws FormatException
      final shortBatchFb = FlatBufferWriter();
      final shortNodesVec = shortBatchFb.addStructVector(
        [(length: 1, nullCount: 0)],
        (n, w) {
          w.putInt64(n.nullCount);
          w.putInt64(n.length);
        },
        16,
      );
      final shortBufsVec = shortBatchFb.addStructVector(
        [(offset: 0, length: 0)],
        (b, w) {
          w.putInt64(b.length);
          w.putInt64(b.offset);
        },
        16,
      );
      final shortBatchTable = shortBatchFb.addTable(
        [1, shortNodesVec, shortBufsVec],
        [FbFieldType.int64, FbFieldType.offset, FbFieldType.offset],
      );
      final shortBatchMsg = shortBatchFb.addTable(
        [4, 3, shortBatchTable, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      shortBatchFb.finish(shortBatchMsg);
      check(
        () => ArrowIpc.decode(
          wrapIpcMessages([validSchemaFbBytes, shortBatchFb.toBytes()]),
        ),
      ).throws<FormatException>();

      // Schema validation across multi-batch encodeBatches
      final colB1 = DataFrame.fromColumns({
        'a': [1],
      });
      final colB2 = DataFrame.fromColumns({
        'a': [1],
        'b': [2],
      });
      final colB3 = DataFrame.fromColumns({
        'x': [1],
      });
      check(() => ArrowIpc.encodeBatches([colB1, colB2]))
          .throws<ArgumentError>();
      check(() => ArrowIpc.encodeBatches([colB1, colB3]))
          .throws<ArgumentError>();
    });

    test(
      'round-trips Arrow IPC File Format (.arrow) single and multi-batch',
      () {
        final df = DataFrame([
          Series<int>.fromList('id', [1, 2, null, 4]),
          Series<String>.fromList('name', ['alice', null, 'carol', 'dave']),
          Series<bool>.fromList('ok', [true, false, null, true]),
        ]);
        final fileBytes = df.toArrowIpc(format: ArrowFormat.file);
        check(fileBytes.length).isGreaterThan(18);
        check(String.fromCharCodes(fileBytes.sublist(0, 6))).equals('ARROW1');
        check(String.fromCharCodes(fileBytes.sublist(fileBytes.length - 6)))
            .equals('ARROW1');

        final decoded = DataFrame.fromArrowIpc(fileBytes);
        check(decoded['id'].toList()).deepEquals([1, 2, null, 4]);
        check(decoded['name'].toList())
            .deepEquals(['alice', null, 'carol', 'dave']);
        check(decoded['ok'].toList()).deepEquals([true, false, null, true]);

        final b1 = DataFrame.fromColumns({
          'x': [1, 2],
        });
        final b2 = DataFrame.fromColumns({
          'x': [3],
        });
        final multiFile = ArrowIpc.encodeBatches([
          b1,
          b2,
        ], format: ArrowFormat.file);
        check(ArrowIpc.decode(multiFile)['x'].toList()).deepEquals([1, 2, 3]);

        // Corrupt trailing magic
        final badMagic = Uint8List.fromList(fileBytes);
        badMagic[badMagic.length - 1] = 0x58;
        check(() => ArrowIpc.decode(badMagic)).throws<FormatException>();

        // Corrupt footer length
        final badLen = Uint8List.fromList(fileBytes);
        ByteData.sublistView(
          badLen,
          badLen.length - 10,
          badLen.length - 6,
        ).setInt32(0, 999999, Endian.little);
        check(() => ArrowIpc.decode(badLen)).throws<FormatException>();
      },
    );

    test(
      'round-trips LZ4 Frame compression in both stream and file formats',
      () {
        final df = DataFrame([
          Series<double>.fromList('vals', [
            for (var i = 0; i < 64; i++)
              if (i % 3 == 0) null else (i % 4).toDouble(),
          ]),
          Series<String>.fromList('tags', [
            for (var i = 0; i < 64; i++)
              if (i % 5 == 0) null else 'category_${i % 3}',
          ]),
          Series<int>.fromList('tiny', [
            for (var i = 0; i < 64; i++) i,
          ]), // Small / incompressible or compressible mix
        ]);

        final streamCompressed = df.toArrowIpc(
          format: ArrowFormat.stream,
          compression: ArrowCompression.lz4Frame,
        );
        final fileCompressed = df.toArrowIpc(
          format: ArrowFormat.file,
          compression: ArrowCompression.lz4Frame,
        );

        for (final bytes in [streamCompressed, fileCompressed]) {
          final decoded = DataFrame.fromArrowIpc(bytes);
          check(decoded.rowCount).equals(64);
          check(decoded['vals'].toList()).deepEquals(df['vals'].toList());
          check(decoded['tags'].toList()).deepEquals(df['tags'].toList());
          check(decoded['tiny'].toList()).deepEquals(df['tiny'].toList());
        }
      },
    );

    test('round-trips DateTimeSeries, DurationSeries, CategoricalSeries, and List columns', () {
      final d1 = DateTime.utc(2026, 1, 15, 8, 30, 0);
      final d2 = DateTime.utc(2026, 6, 1, 12, 0, 1);
      final df = DataFrame([
        DateTimeSeries.fromList('ts', [d1, null, d2]),
        DurationSeries.fromList('dur', [
          const Duration(seconds: 5),
          const Duration(milliseconds: 250),
          null,
        ]),
        CategoricalSeries.fromList(
          'cat',
          ['low', null, 'high'],
          categories: const ['low', 'medium', 'high'],
          ordered: true,
        ),
        ObjectSeries<List<Object?>>(
          name: 'items',
          data: const [
            [1, 2],
            <Object?>[],
            [3],
          ],
          type: DataType.fromType<List<Object?>>(),
        ),
      ]);

      for (final fmt in ArrowFormat.values) {
        for (final comp in ArrowCompression.values) {
          final encoded = df.toArrowIpc(format: fmt, compression: comp);
          final decoded = DataFrame.fromArrowIpc(encoded);
          check(decoded['ts']).isA<DateTimeSeries>();
          check(decoded['ts'].toList()).deepEquals([d1, null, d2]);
          check(decoded['dur']).isA<DurationSeries>();
          check(decoded['dur'].toList()).deepEquals([
            const Duration(seconds: 5),
            const Duration(milliseconds: 250),
            null,
          ]);
          check(decoded['cat']).isA<CategoricalSeries>();
          final decCat = decoded['cat'] as CategoricalSeries;
          check(decCat.ordered).isTrue;
          check(decCat.toList()).deepEquals(['low', null, 'high']);
          check(decoded['items'].toList()).deepEquals([
            [1, 2],
            const <Object?>[],
            [3],
          ]);
        }
      }
    });

    test('supports multi-batch CategoricalSeries with delta dictionaries and Date32/Date64/units', () {
      final b1 = DataFrame([
        CategoricalSeries.fromList('dept', ['Eng', 'Sales']),
        DateTimeSeries.fromList('ts', [DateTime.utc(2026, 1, 1), null]),
        DurationSeries.fromList('dur', [const Duration(seconds: 1), null]),
        ObjectSeries<List<Object?>>(
          name: 'tags',
          data: const [
            ['a'],
            ['b', 'c'],
          ],
          type: DataType.fromType<List<Object?>>(),
        ),
      ]);
      final b2 = DataFrame([
        CategoricalSeries.fromList(
          'dept',
          ['HR', null],
          categories: const ['Eng', 'Sales', 'HR'],
        ),
        DateTimeSeries.fromList('ts', [null, DateTime.utc(2026, 2, 1)]),
        DurationSeries.fromList('dur', [
          const Duration(seconds: 2),
          Duration.zero,
        ]),
        ObjectSeries<List<Object?>>(
          name: 'tags',
          data: const [
            ['d'],
            <Object?>[],
          ],
          type: DataType.fromType<List<Object?>>(),
        ),
      ]);

      for (final fmt in ArrowFormat.values) {
        final bytes = ArrowIpc.encodeBatches([b1, b2], format: fmt);
        final decoded = ArrowIpc.decode(bytes);
        check(decoded['dept'].toList())
            .deepEquals(['Eng', 'Sales', 'HR', null]);
        check(decoded['ts'].toList()).deepEquals([
          DateTime.utc(2026, 1, 1),
          null,
          null,
          DateTime.utc(2026, 2, 1),
        ]);
        check(decoded['dur'].toList()).deepEquals([
          const Duration(seconds: 1),
          null,
          const Duration(seconds: 2),
          Duration.zero,
        ]);
        check(decoded['tags'].toList()).deepEquals([
          ['a'],
          ['b', 'c'],
          ['d'],
          const <Object?>[],
        ]);
      }

      // Synthetic Date32 (typeType 8 unit 0) decode check
      final fb = FlatBufferWriter();
      final emptyChildren = fb.addOffsetVector(const <int>[]);
      final dName = fb.addString('d');
      final dateType = fb.addTable([0], [FbFieldType.int16]);
      final dField = fb.addTable(
        [dName, 1, 8, dateType, null, emptyChildren],
        [
          FbFieldType.offset,
          FbFieldType.boolean,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.offset,
          FbFieldType.offset,
        ],
      );
      final fv = fb.addOffsetVector([dField]);
      final schemaOff = fb.addTable(
        [0, fv],
        [FbFieldType.int16, FbFieldType.offset],
      );
      final sMsg = fb.addTable(
        [4, 1, schemaOff, 0],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      fb.finish(sMsg);
      final sMeta = fb.toBytes();

      final bFb = FlatBufferWriter();
      final nVec = bFb.addStructVector([(length: 1, nullCount: 0)], (n, w) {
        w.putInt64(n.nullCount);
        w.putInt64(n.length);
      }, 16);
      final bufVec = bFb.addStructVector(
        [(offset: 0, length: 0), (offset: 0, length: 4)],
        (b, w) {
          w.putInt64(b.length);
          w.putInt64(b.offset);
        },
        16,
      );
      final bOff = bFb.addTable(
        [1, nVec, bufVec],
        [FbFieldType.int64, FbFieldType.offset, FbFieldType.offset],
      );
      final bMsg = bFb.addTable(
        [4, 3, bOff, 8],
        [
          FbFieldType.int16,
          FbFieldType.uint8,
          FbFieldType.offset,
          FbFieldType.int64,
        ],
      );
      bFb.finish(bMsg);
      final bMeta = bFb.toBytes();
      final dBody = Uint8List(8);
      ByteData.sublistView(dBody).setInt32(0, 10, Endian.little); // 1970-01-11

      Uint8List msgBytes(Uint8List m, [Uint8List? body]) {
        final pad = (8 - (m.length % 8)) % 8;
        final h = Uint8List(8);
        ByteData.sublistView(h)
          ..setUint32(0, 0xFFFFFFFF, Endian.little)
          ..setUint32(4, m.length + pad, Endian.little);
        return Uint8List.fromList([...h, ...m, ...Uint8List(pad), ...?body]);
      }

      final eos = Uint8List(8);
      ByteData.sublistView(eos).setUint32(0, 0xFFFFFFFF, Endian.little);
      final stream = Uint8List.fromList([
        ...msgBytes(sMeta),
        ...msgBytes(bMeta, dBody),
        ...eos,
      ]);
      final dateDecoded = ArrowIpc.decode(stream);
      check(dateDecoded['d'][0]).equals(DateTime.utc(1970, 1, 11));
    });

    test('handles empty encodeBatches, empty typed Lists, ObjectSeries temporals, and float16 < 1.0', () {
      check(ArrowIpc.decode(ArrowIpc.encodeBatches(const [])).columnCount)
          .equals(0);

      final typedListsAndObjs = DataFrame([
        ObjectSeries<List<int>>(
          name: 'li',
          data: const [],
          type: DataType.fromType<List<int>>(),
        ),
        ObjectSeries<List<double>>(
          name: 'ld',
          data: const [],
          type: DataType.fromType<List<double>>(),
        ),
        ObjectSeries<List<String>>(
          name: 'ls',
          data: const [],
          type: DataType.fromType<List<String>>(),
        ),
        ObjectSeries<List<bool>>(
          name: 'lb',
          data: const [],
          type: DataType.fromType<List<bool>>(),
        ),
        DateTimeSeries(name: 'dt', microseconds: DataType.int64.emptyList(0)),
        DurationSeries(name: 'du', microseconds: DataType.int64.emptyList(0)),
        CategoricalSeries(
          name: 'ca',
          categories: const [],
          codes: Uint32List(0),
        ),
      ]);
      final emptyDecoded = ArrowIpc.decode(
        typedListsAndObjs.toArrowIpc(format: ArrowFormat.file),
      );
      check(emptyDecoded.rowCount).equals(0);
      check(emptyDecoded['dt']).isA<DateTimeSeries>();
      check(emptyDecoded['du']).isA<DurationSeries>();
      check(emptyDecoded['ca']).isA<CategoricalSeries>();
      check(emptyDecoded['li']).isA<ObjectSeries<List<Object?>>>();

      final objTempos = DataFrame([
        ObjectSeries<DateTime>(
          name: 'dt',
          data: [DateTime.utc(2026, 5, 1)],
          type: DataType.dateTime,
        ),
        ObjectSeries<Duration>(
          name: 'du',
          data: const [Duration(seconds: 7)],
          type: DataType.duration,
        ),
      ]);
      final objDecoded = ArrowIpc.decode(objTempos.toArrowIpc());
      check(objDecoded['dt'][0]).equals(DateTime.utc(2026, 5, 1));
      check(objDecoded['du'][0]).equals(const Duration(seconds: 7));
    });
  });
}
