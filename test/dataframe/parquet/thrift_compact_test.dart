import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/src/dataframe/parquet/thrift_compact.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('ThriftCompactWriter and ThriftCompactReader', () {
    test(
      'round-trips primitive fields, large field-id jumps, and nested structs',
      () {
        final w = ThriftCompactWriter()..beginStruct();
        w.writeBoolField(1, true);
        w.writeBoolField(2, false);
        w.writeByteField(3, -42);
        w.writeI32Field(4, -123456);
        w.writeI64Field(5, -900719925474099); // ~ -2^50
        w.writeI64Field(25, 900719925474099); // delta > 15
        w.writeStringField(26, 'Zürich 🚀');
        w.writeStructField(30, () {
          w.writeI32Field(1, 77);
        });
        w.endStruct();

        final bytes = w.toBytes();
        final r = ThriftCompactReader(bytes);

        bool? f1;
        bool? f2;
        int? f3;
        int? f4;
        int? f5;
        int? f25;
        String? f26;
        int? nested;

        r.readStruct((id, type) {
          switch (id) {
            case 1:
              f1 = type == ThriftType.boolTrue;
              return true;
            case 2:
              f2 = type == ThriftType.boolTrue;
              return true;
            case 3:
              f3 = r.readI8();
              return true;
            case 4:
              f4 = r.readZigZagVarInt32();
              return true;
            case 5:
              f5 = r.readZigZagVarInt64();
              return true;
            case 25:
              f25 = r.readZigZagVarInt64();
              return true;
            case 26:
              f26 = r.readString();
              return true;
            case 30:
              r.readStruct((nid, _) {
                if (nid == 1) {
                  nested = r.readZigZagVarInt32();
                  return true;
                }
                return false;
              });
              return true;
            default:
              return false;
          }
        });

        check(f1).equals(true);
        check(f2).equals(false);
        check(f3).equals(-42);
        check(f4).equals(-123456);
        check(f5).equals(-900719925474099);
        check(f25).equals(900719925474099);
        check(f26).equals('Zürich 🚀');
        check(nested).equals(77);
        check(r.position).equals(bytes.length);
      },
    );

    test('round-trips short and long lists and skips unknown fields', () {
      final w = ThriftCompactWriter()..beginStruct();
      w.writeListField(1, ThriftType.i32, 20, () {
        for (var i = 0; i < 20; i++) {
          w.writeZigZagVarInt32(i * 3 - 10);
        }
      });
      w.writeStringField(2, 'skipped_string');
      w.writeStructField(3, () {
        w.writeI64Field(1, 999);
        w.writeListField(2, ThriftType.binary, 2, () {
          w.writeString('a');
          w.writeString('b');
        });
      });
      w.writeI32Field(4, 1234);
      w.endStruct();

      final r = ThriftCompactReader(w.toBytes());
      List<int>? list;
      int? trailing;
      r.readStruct((id, _) {
        if (id == 1) {
          final hdr = r.readListHeader();
          list = [for (var i = 0; i < hdr.length; i++) r.readZigZagVarInt32()];
          return true;
        }
        if (id == 4) {
          trailing = r.readZigZagVarInt32();
          return true;
        }
        return false; // Skip fields 2 and 3
      });

      check(list)
          .isNotNull()
          .deepEquals([for (var i = 0; i < 20; i++) i * 3 - 10]);
      check(trailing).equals(1234);
    });

    test(
      'round-trips large unsigned varints and extreme 32-bit signed integers',
      () {
        final w = ThriftCompactWriter();
        final vals = [0, 1, 127, 128, 0x7FFFFFFF, 0xFFFFFFFF, 1000000000000];
        for (final v in vals) {
          w.writeVarUint(v);
        }
        final i32s = [0, -1, 1, -2147483648, 2147483647, -65536, 65535];
        for (final v in i32s) {
          w.writeZigZagVarInt32(v);
        }

        final r = ThriftCompactReader(w.toBytes());
        for (final v in vals) {
          check(r.readVarUint()).equals(v);
        }
        for (final v in i32s) {
          check(r.readZigZagVarInt32()).equals(v);
        }
      },
    );

    test('throws FormatException on truncated input', () {
      final r = ThriftCompactReader(Uint8List(0));
      check(r.readByte).throws<FormatException>();
      check(r.readDouble).throws<FormatException>();
    });

    test('reads doubles, maps, and skips bool/double/map/bool-list fields', () {
      // Encode Thrift Compact struct bytes directly to exercise double, map,
      // bool-list skipping, and unknown wire types in ThriftCompactReader.
      final b = BytesBuilder();
      void addDouble(double v) {
        final bd = ByteData(8)..setFloat64(0, v, Endian.little);
        b.add(bd.buffer.asUint8List());
      }

      // Field 1 (delta=1): bool true (skipped)
      b.addByte((1 << 4) | ThriftType.boolTrue);
      // Field 2 (delta=1): bool false (skipped)
      b.addByte((1 << 4) | ThriftType.boolFalse);
      // Field 3 (delta=1): byte = 7 (skipped)
      b.addByte((1 << 4) | ThriftType.byte);
      b.addByte(7);
      // Field 4 (delta=1): double = 3.14159 (skipped)
      b.addByte((1 << 4) | ThriftType.doubleType);
      addDouble(3.14159);
      // Field 5 (delta=1): list<bool> len=2 (skipped via _skipCollectionElement)
      b.addByte((1 << 4) | ThriftType.list);
      b.addByte((2 << 4) | ThriftType.boolTrue);
      b.addByte(1);
      b.addByte(0);
      // Field 6 (delta=1): map<i32, bool> len=2 (skipped)
      b.addByte((1 << 4) | ThriftType.map);
      b.addByte(2);
      b.addByte((ThriftType.i32 << 4) | ThriftType.boolTrue);
      b.addByte(20); // zigzag(10)
      b.addByte(1);
      b.addByte(40); // zigzag(20)
      b.addByte(0);
      // Field 7 (delta=1): empty map len=0 (skipped)
      b.addByte((1 << 4) | ThriftType.map);
      b.addByte(0);
      // Field 8 (delta=1): double = -2.5 (read)
      b.addByte((1 << 4) | ThriftType.doubleType);
      addDouble(-2.5);
      // Field 9 (delta=1): map<string, i32> len=1 (read)
      b.addByte((1 << 4) | ThriftType.map);
      b.addByte(1);
      b.addByte((ThriftType.binary << 4) | ThriftType.i32);
      b.addByte(1);
      b.addByte(0x6B); // 'k'
      b.addByte(84); // zigzag(42)
      // Field 10 (delta=1): empty map len=0 (read)
      b.addByte((1 << 4) | ThriftType.map);
      b.addByte(0);
      // STOP
      b.addByte(ThriftType.stop);

      final r = ThriftCompactReader(b.toBytes());
      double? f8;
      Map<String, int>? f9;
      int? f10Len;
      r.readStruct((id, _) {
        if (id == 8) {
          f8 = r.readDouble();
          return true;
        }
        if (id == 9) {
          final hdr = r.readMapHeader();
          check(hdr.keyType).equals(ThriftType.binary);
          check(hdr.valueType).equals(ThriftType.i32);
          f9 = {
            for (var i = 0; i < hdr.length; i++)
              r.readString(): r.readZigZagVarInt32(),
          };
          return true;
        }
        if (id == 10) {
          f10Len = r.readMapHeader().length;
          return true;
        }
        return false;
      });
      check(f8).equals(-2.5);
      check(f9).isNotNull().deepEquals({'k': 42});
      check(f10Len).equals(0);

      // Unknown wire type throws FormatException.
      check(() => r.skipField(15)).throws<FormatException>();
    });
  });
}
