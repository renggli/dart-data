import 'dart:convert';
import 'dart:typed_data';

/// Apache Thrift Compact Protocol wire type identifiers.
abstract final class ThriftType {
  /// End of struct marker.
  static const int stop = 0;

  /// Boolean `true` (struct field) or boolean element type (collection).
  static const int boolTrue = 1;

  /// Boolean `false` (struct field only).
  static const int boolFalse = 2;

  /// Signed 8-bit integer (`byte` / `i8`).
  static const int byte = 3;

  /// Signed 16-bit zigzag varint (`i16`).
  static const int i16 = 4;

  /// Signed 32-bit zigzag varint (`i32`).
  static const int i32 = 5;

  /// Signed 64-bit zigzag varint (`i64`).
  static const int i64 = 6;

  /// 64-bit IEEE 754 little-endian floating point (`double`).
  static const int doubleType = 7;

  /// Varint-length-prefixed binary or UTF-8 string.
  static const int binary = 8;

  /// Homogeneous list.
  static const int list = 9;

  /// Homogeneous set.
  static const int set = 10;

  /// Key-value map.
  static const int map = 11;

  /// Nested struct.
  static const int struct = 12;
}

/// Apache Thrift Compact Protocol encoder.
final class ThriftCompactWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);
  final List<int> _lastFieldStack = <int>[];
  int _lastFieldId = 0;

  /// Returns the encoded bytes.
  Uint8List toBytes() => _out.toBytes();

  /// Begins encoding a struct (pushes the enclosing field-ID tracking state).
  void beginStruct() {
    _lastFieldStack.add(_lastFieldId);
    _lastFieldId = 0;
  }

  /// Finishes the current struct by emitting a STOP byte and popping state.
  void endStruct() {
    _out.addByte(ThriftType.stop);
    _lastFieldId = _lastFieldStack.removeLast();
  }

  /// Writes a boolean struct field.
  void writeBoolField(int fieldId, bool value) {
    _writeFieldHeader(
      fieldId,
      value ? ThriftType.boolTrue : ThriftType.boolFalse,
    );
  }

  /// Writes a signed 8-bit byte struct field.
  void writeByteField(int fieldId, int value) {
    _writeFieldHeader(fieldId, ThriftType.byte);
    _out.addByte(value & 0xFF);
  }

  /// Writes a signed 32-bit integer struct field.
  void writeI32Field(int fieldId, int value) {
    _writeFieldHeader(fieldId, ThriftType.i32);
    writeZigZagVarInt32(value);
  }

  /// Writes a signed 64-bit integer struct field.
  void writeI64Field(int fieldId, int value) {
    _writeFieldHeader(fieldId, ThriftType.i64);
    writeZigZagVarInt64(value);
  }

  /// Writes a UTF-8 string struct field.
  void writeStringField(int fieldId, String value) {
    writeBinaryField(fieldId, Uint8List.fromList(utf8.encode(value)));
  }

  /// Writes a raw binary struct field.
  void writeBinaryField(int fieldId, Uint8List bytes) {
    _writeFieldHeader(fieldId, ThriftType.binary);
    writeBinary(bytes);
  }

  /// Writes a nested struct field header; caller must invoke [beginStruct] /
  /// [endStruct] (or write fields directly if [writeStructField] is used).
  void writeStructField(int fieldId, void Function() writeBody) {
    _writeFieldHeader(fieldId, ThriftType.struct);
    beginStruct();
    writeBody();
    endStruct();
  }

  /// Writes a list field header followed by [writeElements].
  void writeListField(
    int fieldId,
    int elementType,
    int length,
    void Function() writeElements,
  ) {
    _writeFieldHeader(fieldId, ThriftType.list);
    if (length < 15) {
      _out.addByte((length << 4) | (elementType & 0x0F));
    } else {
      _out.addByte(0xF0 | (elementType & 0x0F));
      writeVarUint(length);
    }
    writeElements();
  }

  /// Writes a raw varint-prefixed binary/string value.
  void writeBinary(Uint8List bytes) {
    writeVarUint(bytes.length);
    if (bytes.isNotEmpty) {
      _out.add(bytes);
    }
  }

  /// Writes a UTF-8 string value (without field header).
  void writeString(String value) {
    writeBinary(Uint8List.fromList(utf8.encode(value)));
  }

  /// Writes an unsigned LEB128 varint.
  void writeVarUint(int value) {
    var v = value;
    while (v >= 0x80) {
      _out.addByte((v & 0x7F) | 0x80);
      v = v ~/ 128;
    }
    _out.addByte(v & 0x7F);
  }

  /// Writes a zigzag-encoded 32-bit signed integer.
  void writeZigZagVarInt32(int value) {
    final v32 = value.toSigned(32);
    final zz = v32 < 0 ? ((-v32) * 2 - 1) : (v32 * 2);
    writeVarUint(zz);
  }

  /// Writes a zigzag-encoded 64-bit signed integer (portable across VM/JS/Wasm).
  void writeZigZagVarInt64(int value) {
    final b = BigInt.from(value);
    final zz = b.isNegative ? ((-b << 1) - BigInt.one) : (b << 1);
    var cur = zz;
    final mask = BigInt.from(0x7F);
    final threshold = BigInt.from(0x80);
    while (cur >= threshold) {
      _out.addByte((cur & mask).toInt() | 0x80);
      cur >>= 7;
    }
    _out.addByte(cur.toInt());
  }

  void _writeFieldHeader(int fieldId, int type) {
    final delta = fieldId - _lastFieldId;
    if (delta > 0 && delta <= 15) {
      _out.addByte((delta << 4) | (type & 0x0F));
    } else {
      _out.addByte(type & 0x0F);
      writeZigZagVarInt32(fieldId);
    }
    _lastFieldId = fieldId;
  }
}

/// Apache Thrift Compact Protocol decoder.
final class ThriftCompactReader {
  /// Creates a reader positioned at [offset] within the given byte buffer.
  new(this._bytes, {int offset = 0, int? end})
    : _pos = offset,
      _end = end ?? _bytes.length;

  final Uint8List _bytes;
  int _pos;
  final int _end;

  /// Current byte offset within the underlying buffer.
  int get position => _pos;

  /// Reads all fields of a struct, invoking [onField] for each `(fieldId, type)`.
  ///
  /// If [onField] returns `false`, the field value is skipped automatically.
  void readStruct(bool Function(int fieldId, int type) onField) {
    var lastFieldId = 0;
    while (true) {
      final header = readByte();
      if (header == ThriftType.stop) return;
      final type = header & 0x0F;
      final delta = header >> 4;
      final int fieldId;
      if (delta == 0) {
        fieldId = readZigZagVarInt32();
      } else {
        fieldId = lastFieldId + delta;
      }
      lastFieldId = fieldId;

      final handled = onField(fieldId, type);
      if (!handled) {
        skipField(type);
      }
    }
  }

  /// Reads an unsigned byte.
  int readByte() {
    if (_pos >= _end) {
      throw const FormatException('Unexpected EOF in Thrift Compact stream.');
    }
    return _bytes[_pos++];
  }

  /// Reads a signed 8-bit integer.
  int readI8() => readByte().toSigned(8);

  /// Reads an unsigned LEB128 varint (as `int`, safe up to 53 bits).
  int readVarUint() {
    var result = 0;
    var multiplier = 1;
    var shift = 0;
    while (true) {
      final b = readByte();
      result += (b & 0x7F) * multiplier;
      if ((b & 0x80) == 0) return result;
      multiplier *= 128;
      shift += 7;
      if (shift > 56) {
        throw const FormatException('Thrift varint exceeds 64-bit bounds.');
      }
    }
  }

  /// Reads a zigzag-encoded signed 32-bit integer.
  int readZigZagVarInt32() {
    final zz = readVarUint();
    final decoded = (zz & 1) == 1 ? -((zz ~/ 2) + 1) : (zz ~/ 2);
    return decoded.toSigned(32);
  }

  /// Reads a zigzag-encoded signed 64-bit integer (portable across VM/JS/Wasm).
  int readZigZagVarInt64() {
    var zz = BigInt.zero;
    var shift = 0;
    while (true) {
      final b = readByte();
      zz |= BigInt.from(b & 0x7F) << shift;
      if ((b & 0x80) == 0) break;
      shift += 7;
      if (shift > 64) {
        throw const FormatException('Thrift i64 varint exceeds 64-bit bounds.');
      }
    }
    final decoded = zz.isOdd ? -((zz >> 1) + BigInt.one) : (zz >> 1);
    return decoded.toInt();
  }

  /// Reads an IEEE 754 little-endian double.
  double readDouble() {
    if (_pos + 8 > _end) {
      throw const FormatException('Unexpected EOF reading Thrift double.');
    }
    final val = ByteData.sublistView(
      _bytes,
      _pos,
      _pos + 8,
    ).getFloat64(0, Endian.little);
    _pos += 8;
    return val;
  }

  /// Reads a length-prefixed binary slice.
  Uint8List readBinary() {
    final len = readVarUint();
    if (len < 0 || _pos + len > _end) {
      throw const FormatException('Thrift binary length exceeds buffer.');
    }
    final slice = Uint8List.sublistView(_bytes, _pos, _pos + len);
    _pos += len;
    return slice;
  }

  /// Reads a length-prefixed UTF-8 string.
  String readString() => utf8.decode(readBinary());

  /// Reads a list/set header returning `(elementType, length)`.
  ({int elementType, int length}) readListHeader() {
    final b = readByte();
    final elemType = b & 0x0F;
    var len = b >> 4;
    if (len == 15) {
      len = readVarUint();
    }
    return (elementType: elemType, length: len);
  }

  /// Reads a map header returning `(keyType, valueType, length)`.
  ({int keyType, int valueType, int length}) readMapHeader() {
    final len = readVarUint();
    if (len == 0) {
      return (keyType: 0, valueType: 0, length: 0);
    }
    final kv = readByte();
    return (keyType: kv >> 4, valueType: kv & 0x0F, length: len);
  }

  /// Skips one field value of [type] (note: booleans in struct fields consume
  /// 0 extra bytes because the value is in the type nibble).
  void skipField(int type) {
    switch (type) {
      case ThriftType.boolTrue:
      case ThriftType.boolFalse:
        return;
      case ThriftType.byte:
        readByte();
      case ThriftType.i16:
      case ThriftType.i32:
        readZigZagVarInt32();
      case ThriftType.i64:
        readZigZagVarInt64();
      case ThriftType.doubleType:
        readDouble();
      case ThriftType.binary:
        readBinary();
      case ThriftType.list:
      case ThriftType.set:
        final hdr = readListHeader();
        for (var i = 0; i < hdr.length; i++) {
          _skipCollectionElement(hdr.elementType);
        }
      case ThriftType.map:
        final hdr = readMapHeader();
        for (var i = 0; i < hdr.length; i++) {
          _skipCollectionElement(hdr.keyType);
          _skipCollectionElement(hdr.valueType);
        }
      case ThriftType.struct:
        readStruct((_, _) => false);
      default:
        throw FormatException('Unknown Thrift Compact wire type: $type.');
    }
  }

  void _skipCollectionElement(int type) {
    if (type == ThriftType.boolTrue || type == ThriftType.boolFalse) {
      readByte();
    } else {
      skipField(type);
    }
  }
}
