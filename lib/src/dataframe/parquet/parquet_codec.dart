import 'dart:convert';
import 'dart:typed_data';

import '../../type/data_type.dart';
import '../arrow/flatbuffer.dart';
import '../arrow/zstd.dart';
import '../bitmask.dart';
import '../categorical_series.dart';
import '../dataframe.dart';
import '../series.dart';
import '../string_series.dart';
import '../temporal_series.dart';
import 'thrift_compact.dart';

const List<int> _parquetMagic = [0x50, 0x41, 0x52, 0x31]; // PAR1

// Parquet Physical Types (parquet.thrift `enum Type`)
const int _pTypeBoolean = 0;
const int _pTypeInt32 = 1;
const int _pTypeInt64 = 2;
const int _pTypeFloat = 4;
const int _pTypeDouble = 5;
const int _pTypeByteArray = 6;

// Parquet FieldRepetitionType
const int _repOptional = 1;

// Parquet ConvertedType
const int _convUtf8 = 0;
const int _convDate = 6;
const int _convTimestampMillis = 9;
const int _convTimestampMicros = 10;
const int _convUint8 = 11;
const int _convUint16 = 12;
const int _convUint32 = 13;
const int _convUint64 = 14;
const int _convInt8 = 15;
const int _convInt16 = 16;
const int _convInt32 = 17;
const int _convInt64 = 18;

// Parquet Encoding
const int _encPlain = 0;
const int _encPlainDictionary = 2;
const int _encRle = 3;
const int _encRleDictionary = 8;

// Parquet CompressionCodec
const int _codecUncompressed = 0;
const int _codecZstd = 6;

// Parquet PageType
const int _pageData = 0;
const int _pageDictionary = 2;
const int _pageDataV2 = 3;

const String _durationMetaKey = 'data.duration_columns';
const String _orderedCatMetaKey = 'data.ordered_categorical_columns';

/// Page compression codec for Apache Parquet files.
enum ParquetCompression {
  /// Uncompressed Parquet data pages (`CompressionCodec.UNCOMPRESSED`).
  uncompressed,

  /// Zstandard-compressed Parquet data pages (`CompressionCodec.ZSTD`).
  zstd,
}

/// Pure-Dart Apache Parquet file encoder and decoder.
///
/// Serializes and deserializes [DataFrame]s using the official Apache Parquet
/// binary layout (`PAR1` framing, Thrift Compact Protocol `FileMetaData` and
/// `PageHeader`, PLAIN and `RLE_DICTIONARY` value encodings, RLE/bit-packing
/// hybrid definition levels, and optional Zstandard page compression).
///
/// ```dart
/// final df = DataFrame.fromColumns({
///   'id': [1, 2, 3],
///   'city': ['Zurich', 'Bern', 'Basel'],
///   'temp': [21.5, null, 19.0],
/// });
/// final bytes = ParquetCodec.encode(df, compression: ParquetCompression.zstd);
/// final decoded = ParquetCodec.decode(bytes);
/// ```
abstract final class ParquetCodec {
  /// Encodes [df] into an Apache Parquet byte buffer.
  ///
  /// Splits rows into Row Groups of at most [rowGroupSize] rows (default
  /// `65536`) and compresses data/dictionary pages using [compression].
  ///
  /// Throws [ArgumentError] if [rowGroupSize] is not positive, or
  /// [UnsupportedError] if a column type cannot be represented in Parquet.
  static Uint8List encode(
    DataFrame df, {
    ParquetCompression compression = ParquetCompression.uncompressed,
    int rowGroupSize = 65536,
  }) {
    if (rowGroupSize <= 0) {
      throw ArgumentError.value(
        rowGroupSize,
        'rowGroupSize',
        'Must be strictly positive.',
      );
    }
    return _ParquetWriter(
      df,
      compression: compression,
      rowGroupSize: rowGroupSize,
    ).write();
  }

  /// Decodes an Apache Parquet byte buffer into a [DataFrame].
  ///
  /// Supports `DATA_PAGE` (v1), `DATA_PAGE_V2`, and `DICTIONARY_PAGE`, PLAIN
  /// and `RLE_DICTIONARY`/`PLAIN_DICTIONARY` encodings, RLE/bit-packed
  /// definition levels, multiple Row Groups, and `UNCOMPRESSED` / `ZSTD`
  /// compression.
  ///
  /// Throws [FormatException] on malformed or truncated Parquet files, and
  /// [UnsupportedError] on unsupported codecs or encodings.
  static DataFrame decode(Uint8List bytes) => _ParquetReader(bytes).read();
}

// ---------------------------------------------------------------------------
// Writer
// ---------------------------------------------------------------------------

final class _ColumnSpec {
  const new({
    required this.name,
    required this.physicalType,
    this.convertedType,
    this.intBitWidth,
    this.intSigned,
    this.isUtf8 = false,
    this.isTimestampMicros = false,
    this.isDuration = false,
    this.isCategorical = false,
    this.isOrderedCategorical = false,
  });

  final String name;
  final int physicalType;
  final int? convertedType;
  final int? intBitWidth;
  final bool? intSigned;
  final bool isUtf8;
  final bool isTimestampMicros;
  final bool isDuration;
  final bool isCategorical;
  final bool isOrderedCategorical;
}

final class _ChunkMeta {
  const new({
    required this.spec,
    required this.codec,
    required this.encodings,
    required this.numValues,
    required this.totalUncompressedSize,
    required this.totalCompressedSize,
    required this.dataPageOffset,
    this.dictionaryPageOffset,
  });

  final _ColumnSpec spec;
  final int codec;
  final List<int> encodings;
  final int numValues;
  final int totalUncompressedSize;
  final int totalCompressedSize;
  final int dataPageOffset;
  final int? dictionaryPageOffset;
}

final class _RowGroupMeta {
  const new({
    required this.chunks,
    required this.totalByteSize,
    required this.numRows,
  });

  final List<_ChunkMeta> chunks;
  final int totalByteSize;
  final int numRows;
}

final class _ParquetWriter {
  new(this.df, {required this.compression, required this.rowGroupSize});

  final DataFrame df;
  final ParquetCompression compression;
  final int rowGroupSize;
  final BytesBuilder _out = BytesBuilder(copy: false);
  int _offset = 0;

  void _emit(Uint8List bytes) {
    if (bytes.isEmpty) return;
    _out.add(bytes);
    _offset += bytes.length;
  }

  Uint8List write() {
    _emit(Uint8List.fromList(_parquetMagic));

    final specs = <_ColumnSpec>[
      for (final col in df.columns) _specForSeries(col),
    ];
    final codecId = compression == ParquetCompression.zstd
        ? _codecZstd
        : _codecUncompressed;

    final rowGroups = <_RowGroupMeta>[];
    if (df.rowCount > 0 && df.columnCount > 0) {
      for (var start = 0; start < df.rowCount; start += rowGroupSize) {
        final end = (start + rowGroupSize < df.rowCount)
            ? start + rowGroupSize
            : df.rowCount;
        final rgRows = end - start;
        final chunks = <_ChunkMeta>[];
        var rgUncompressed = 0;

        for (var c = 0; c < df.columnCount; c++) {
          final col = df.columns[c].slice(start, end);
          final spec = specs[c];
          final chunk = _writeColumnChunk(col, spec, codecId);
          chunks.add(chunk);
          rgUncompressed += chunk.totalUncompressedSize;
        }
        rowGroups.add(
          _RowGroupMeta(
            chunks: chunks,
            totalByteSize: rgUncompressed,
            numRows: rgRows,
          ),
        );
      }
    }

    // Write FileMetaData footer
    final footerBytes = _encodeFileMetaData(specs, rowGroups);
    _emit(footerBytes);

    final lenBuf = Uint8List(4);
    ByteData.sublistView(lenBuf)
        .setUint32(0, footerBytes.length, Endian.little);
    _emit(lenBuf);
    _emit(Uint8List.fromList(_parquetMagic));

    return _out.takeBytes();
  }

  _ChunkMeta _writeColumnChunk(
    Series<Object?> col,
    _ColumnSpec spec,
    int codecId,
  ) {
    final n = col.length;
    var totalUncomp = 0;
    var totalComp = 0;
    int? dictPageOffset;
    final encodings = <int>[];

    if (col is CategoricalSeries) {
      // 1. Emit DICTIONARY_PAGE containing UTF-8 category labels (PLAIN).
      dictPageOffset = _offset;
      final dictRaw = _encodePlainStrings(col.categories);
      final dictPayload = _compressPage(dictRaw, codecId);
      final dictHeader = _encodeDictionaryPageHeader(
        uncompressedSize: dictRaw.length,
        compressedSize: dictPayload.length,
        numValues: col.categories.length,
      );
      _emit(dictHeader);
      _emit(dictPayload);
      totalUncomp += dictHeader.length + dictRaw.length;
      totalComp += dictHeader.length + dictPayload.length;

      // 2. Emit DATA_PAGE with RLE definition levels + RLE_DICTIONARY indices.
      final dataPageOffset = _offset;
      final pageBody = BytesBuilder(copy: false);
      _writeDefLevelsV1(pageBody, col);

      final nonNullCodes = <int>[];
      var maxCode = 0;
      for (var i = 0; i < n; i++) {
        if (!col.isNull(i)) {
          final c = col.codes[i];
          nonNullCodes.add(c);
          if (c > maxCode) maxCode = c;
        }
      }
      final bitWidth = _bitWidth(maxCode);
      pageBody.addByte(bitWidth);
      if (nonNullCodes.isNotEmpty && bitWidth > 0) {
        pageBody.add(_rleBitPackEncode(nonNullCodes, bitWidth));
      }
      final dataRaw = pageBody.takeBytes();
      final dataPayload = _compressPage(dataRaw, codecId);
      final dataHeader = _encodeDataPageV1Header(
        uncompressedSize: dataRaw.length,
        compressedSize: dataPayload.length,
        numValues: n,
        encoding: _encRleDictionary,
      );
      _emit(dataHeader);
      _emit(dataPayload);
      totalUncomp += dataHeader.length + dataRaw.length;
      totalComp += dataHeader.length + dataPayload.length;
      encodings.addAll(const [_encPlain, _encRle, _encRleDictionary]);

      return _ChunkMeta(
        spec: spec,
        codec: codecId,
        encodings: encodings,
        numValues: n,
        totalUncompressedSize: totalUncomp,
        totalCompressedSize: totalComp,
        dataPageOffset: dataPageOffset,
        dictionaryPageOffset: dictPageOffset,
      );
    }

    // Standard PLAIN DATA_PAGE v1
    final dataPageOffset = _offset;
    final pageBody = BytesBuilder(copy: false);
    _writeDefLevelsV1(pageBody, col);
    pageBody.add(_encodePlainValues(col, spec));

    final dataRaw = pageBody.takeBytes();
    final dataPayload = _compressPage(dataRaw, codecId);
    final dataHeader = _encodeDataPageV1Header(
      uncompressedSize: dataRaw.length,
      compressedSize: dataPayload.length,
      numValues: n,
      encoding: _encPlain,
    );
    _emit(dataHeader);
    _emit(dataPayload);
    totalUncomp += dataHeader.length + dataRaw.length;
    totalComp += dataHeader.length + dataPayload.length;
    encodings.addAll(const [_encPlain, _encRle]);

    return _ChunkMeta(
      spec: spec,
      codec: codecId,
      encodings: encodings,
      numValues: n,
      totalUncompressedSize: totalUncomp,
      totalCompressedSize: totalComp,
      dataPageOffset: dataPageOffset,
    );
  }

  void _writeDefLevelsV1(BytesBuilder out, Series<Object?> col) {
    final levels = List<int>.generate(
      col.length,
      (i) => col.isNull(i) ? 0 : 1,
      growable: false,
    );
    final encoded = _rleBitPackEncode(levels, 1);
    final lenBuf = Uint8List(4);
    ByteData.sublistView(lenBuf).setUint32(0, encoded.length, Endian.little);
    out.add(lenBuf);
    out.add(encoded);
  }

  Uint8List _compressPage(Uint8List raw, int codecId) {
    if (codecId == _codecZstd) {
      return zstdCompress(raw);
    }
    return raw;
  }

  Uint8List _encodeDictionaryPageHeader({
    required int uncompressedSize,
    required int compressedSize,
    required int numValues,
  }) {
    final w = ThriftCompactWriter()..beginStruct();
    w.writeI32Field(1, _pageDictionary);
    w.writeI32Field(2, uncompressedSize);
    w.writeI32Field(3, compressedSize);
    w.writeStructField(7, () {
      w.writeI32Field(1, numValues);
      w.writeI32Field(2, _encPlain);
    });
    w.endStruct();
    return w.toBytes();
  }

  Uint8List _encodeDataPageV1Header({
    required int uncompressedSize,
    required int compressedSize,
    required int numValues,
    required int encoding,
  }) {
    final w = ThriftCompactWriter()..beginStruct();
    w.writeI32Field(1, _pageData);
    w.writeI32Field(2, uncompressedSize);
    w.writeI32Field(3, compressedSize);
    w.writeStructField(5, () {
      w.writeI32Field(1, numValues);
      w.writeI32Field(2, encoding);
      w.writeI32Field(3, _encRle); // definition_level_encoding
      w.writeI32Field(4, _encRle); // repetition_level_encoding
    });
    w.endStruct();
    return w.toBytes();
  }

  Uint8List _encodeFileMetaData(
    List<_ColumnSpec> specs,
    List<_RowGroupMeta> rowGroups,
  ) {
    final w = ThriftCompactWriter()..beginStruct();
    // 1: version = 2
    w.writeI32Field(1, 2);

    // 2: schema (root + leaf columns)
    w.writeListField(2, ThriftType.struct, specs.length + 1, () {
      // Root SchemaElement
      w.beginStruct();
      w.writeStringField(4, 'schema');
      w.writeI32Field(5, specs.length);
      w.endStruct();

      for (final spec in specs) {
        w.beginStruct();
        w.writeI32Field(1, spec.physicalType);
        w.writeI32Field(3, _repOptional);
        w.writeStringField(4, spec.name);
        if (spec.convertedType != null) {
          w.writeI32Field(6, spec.convertedType!);
        }
        if (spec.isUtf8) {
          w.writeStructField(10, () {
            w.writeStructField(1, () {}); // STRING
          });
        } else if (spec.isTimestampMicros) {
          w.writeStructField(10, () {
            w.writeStructField(8, () {
              w.writeBoolField(1, true); // isAdjustedToUTC
              w.writeStructField(2, () {
                w.writeStructField(2, () {}); // MICROS
              });
            });
          });
        } else if (spec.intBitWidth != null && spec.intSigned != null) {
          w.writeStructField(10, () {
            w.writeStructField(10, () {
              w.writeByteField(1, spec.intBitWidth!);
              w.writeBoolField(2, spec.intSigned!);
            });
          });
        }
        w.endStruct();
      }
    });

    // 3: num_rows
    w.writeI64Field(3, df.rowCount);

    // 4: row_groups
    w.writeListField(4, ThriftType.struct, rowGroups.length, () {
      for (final rg in rowGroups) {
        w.beginStruct();
        w.writeListField(1, ThriftType.struct, rg.chunks.length, () {
          for (final chunk in rg.chunks) {
            w.beginStruct();
            w.writeI64Field(
              2,
              chunk.dictionaryPageOffset ?? chunk.dataPageOffset,
            );
            w.writeStructField(3, () {
              w.writeI32Field(1, chunk.spec.physicalType);
              w.writeListField(2, ThriftType.i32, chunk.encodings.length, () {
                for (final enc in chunk.encodings) {
                  w.writeZigZagVarInt32(enc);
                }
              });
              w.writeListField(3, ThriftType.binary, 1, () {
                w.writeString(chunk.spec.name);
              });
              w.writeI32Field(4, chunk.codec);
              w.writeI64Field(5, chunk.numValues);
              w.writeI64Field(6, chunk.totalUncompressedSize);
              w.writeI64Field(7, chunk.totalCompressedSize);
              w.writeI64Field(9, chunk.dataPageOffset);
              if (chunk.dictionaryPageOffset != null) {
                w.writeI64Field(11, chunk.dictionaryPageOffset!);
              }
            });
            w.endStruct();
          }
        });
        w.writeI64Field(2, rg.totalByteSize);
        w.writeI64Field(3, rg.numRows);
        w.endStruct();
      }
    });

    // 5: key_value_metadata (duration & ordered categorical hints)
    final kv = <({String key, String value})>[];
    final durationCols = [
      for (final s in specs)
        if (s.isDuration) s.name,
    ];
    if (durationCols.isNotEmpty) {
      kv.add((key: _durationMetaKey, value: jsonEncode(durationCols)));
    }
    final orderedCatCols = [
      for (final s in specs)
        if (s.isOrderedCategorical) s.name,
    ];
    if (orderedCatCols.isNotEmpty) {
      kv.add((key: _orderedCatMetaKey, value: jsonEncode(orderedCatCols)));
    }
    if (kv.isNotEmpty) {
      w.writeListField(5, ThriftType.struct, kv.length, () {
        for (final entry in kv) {
          w.beginStruct();
          w.writeStringField(1, entry.key);
          w.writeStringField(2, entry.value);
          w.endStruct();
        }
      });
    }

    // 6: created_by
    w.writeStringField(6, 'package:data');
    w.endStruct();
    return w.toBytes();
  }
}

_ColumnSpec _specForSeries(Series<Object?> col) {
  final dt = col.type;
  if (col is CategoricalSeries) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeByteArray,
      convertedType: _convUtf8,
      isUtf8: true,
      isCategorical: true,
      isOrderedCategorical: col.ordered,
    );
  }
  if (col is StringSeries || dt == DataType.string) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeByteArray,
      convertedType: _convUtf8,
      isUtf8: true,
    );
  }
  if (col is BoolSeries || dt == DataType.boolean) {
    return _ColumnSpec(name: col.name, physicalType: _pTypeBoolean);
  }
  if (col is DateTimeSeries || dt == DataType.dateTime) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt64,
      convertedType: _convTimestampMicros,
      isTimestampMicros: true,
    );
  }
  if (col is DurationSeries || dt == DataType.duration) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt64,
      isDuration: true,
    );
  }
  if (dt == DataType.float64 || dt == DataType.numeric) {
    return _ColumnSpec(name: col.name, physicalType: _pTypeDouble);
  }
  if (dt == DataType.float32) {
    return _ColumnSpec(name: col.name, physicalType: _pTypeFloat);
  }
  if (dt == DataType.int8) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt32,
      convertedType: _convInt8,
      intBitWidth: 8,
      intSigned: true,
    );
  }
  if (dt == DataType.int16) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt32,
      convertedType: _convInt16,
      intBitWidth: 16,
      intSigned: true,
    );
  }
  if (dt == DataType.int32) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt32,
      convertedType: _convInt32,
      intBitWidth: 32,
      intSigned: true,
    );
  }
  if (dt == DataType.int64) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt64,
      convertedType: _convInt64,
      intBitWidth: 64,
      intSigned: true,
    );
  }
  if (dt == DataType.uint8) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt32,
      convertedType: _convUint8,
      intBitWidth: 8,
      intSigned: false,
    );
  }
  if (dt == DataType.uint16) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt32,
      convertedType: _convUint16,
      intBitWidth: 16,
      intSigned: false,
    );
  }
  if (dt == DataType.uint32) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt32,
      convertedType: _convUint32,
      intBitWidth: 32,
      intSigned: false,
    );
  }
  if (dt == DataType.uint64) {
    return _ColumnSpec(
      name: col.name,
      physicalType: _pTypeInt64,
      convertedType: _convUint64,
      intBitWidth: 64,
      intSigned: false,
    );
  }
  throw UnsupportedError(
    'Unsupported Parquet column type ${col.type} for column "${col.name}".',
  );
}

Uint8List _encodePlainStrings(List<String> values) {
  final out = BytesBuilder(copy: false);
  final lenBuf = Uint8List(4);
  final lenView = ByteData.sublistView(lenBuf);
  for (final s in values) {
    final encoded = utf8.encode(s);
    lenView.setUint32(0, encoded.length, Endian.little);
    out.add(Uint8List.fromList(lenBuf));
    out.add(encoded);
  }
  return out.takeBytes();
}

Uint8List _encodePlainValues(Series<Object?> col, _ColumnSpec spec) {
  final n = col.length;
  final nonNullCount = n - col.nullCount;

  switch (spec.physicalType) {
    case _pTypeBoolean:
      final buf = Uint8List((nonNullCount + 7) >> 3);
      var k = 0;
      for (var i = 0; i < n; i++) {
        if (col.isNull(i)) continue;
        if (col[i] == true) {
          buf[k >> 3] |= 1 << (k & 7);
        }
        k++;
      }
      return buf;

    case _pTypeInt32:
      final buf = Uint8List(nonNullCount * 4);
      final bd = ByteData.sublistView(buf);
      var k = 0;
      for (var i = 0; i < n; i++) {
        if (col.isNull(i)) continue;
        bd.setInt32(k * 4, (col[i]! as num).toInt(), Endian.little);
        k++;
      }
      return buf;

    case _pTypeInt64:
      final buf = Uint8List(nonNullCount * 8);
      final bd = ByteData.sublistView(buf);
      var k = 0;
      if (col is DateTimeSeries) {
        for (var i = 0; i < n; i++) {
          if (col.isNull(i)) continue;
          writeInt64LE(bd, k * 8, col.microseconds[i]);
          k++;
        }
      } else if (col is DurationSeries) {
        for (var i = 0; i < n; i++) {
          if (col.isNull(i)) continue;
          writeInt64LE(bd, k * 8, col.microseconds[i]);
          k++;
        }
      } else if (spec.isTimestampMicros) {
        for (var i = 0; i < n; i++) {
          if (col.isNull(i)) continue;
          final dt = col[i]! as DateTime;
          writeInt64LE(bd, k * 8, dt.toUtc().microsecondsSinceEpoch);
          k++;
        }
      } else if (spec.isDuration) {
        for (var i = 0; i < n; i++) {
          if (col.isNull(i)) continue;
          final dur = col[i]! as Duration;
          writeInt64LE(bd, k * 8, dur.inMicroseconds);
          k++;
        }
      } else if (col.type == DataType.uint64) {
        for (var i = 0; i < n; i++) {
          if (col.isNull(i)) continue;
          writeUint64LE(bd, k * 8, (col[i]! as num).toInt());
          k++;
        }
      } else {
        for (var i = 0; i < n; i++) {
          if (col.isNull(i)) continue;
          writeInt64LE(bd, k * 8, (col[i]! as num).toInt());
          k++;
        }
      }
      return buf;

    case _pTypeFloat:
      final buf = Uint8List(nonNullCount * 4);
      final bd = ByteData.sublistView(buf);
      var k = 0;
      for (var i = 0; i < n; i++) {
        if (col.isNull(i)) continue;
        bd.setFloat32(k * 4, (col[i]! as num).toDouble(), Endian.little);
        k++;
      }
      return buf;

    case _pTypeDouble:
      final buf = Uint8List(nonNullCount * 8);
      final bd = ByteData.sublistView(buf);
      var k = 0;
      for (var i = 0; i < n; i++) {
        if (col.isNull(i)) continue;
        bd.setFloat64(k * 8, (col[i]! as num).toDouble(), Endian.little);
        k++;
      }
      return buf;

    case _pTypeByteArray:
      final out = BytesBuilder(copy: false);
      final lenBuf = Uint8List(4);
      final lenView = ByteData.sublistView(lenBuf);
      for (var i = 0; i < n; i++) {
        if (col.isNull(i)) continue;
        final s = col[i]! as String;
        final encoded = utf8.encode(s);
        lenView.setUint32(0, encoded.length, Endian.little);
        out.add(Uint8List.fromList(lenBuf));
        out.add(encoded);
      }
      return out.takeBytes();

    default:
      throw UnsupportedError(
        'Unsupported Parquet physical type: ${spec.physicalType}.',
      );
  }
}

// ---------------------------------------------------------------------------
// Reader
// ---------------------------------------------------------------------------

final class _ParsedSchemaElem {
  String name = '';
  int? physicalType;
  int repetitionType = _repOptional;
  int? numChildren;
  int? convertedType;
  bool isUtf8Logical = false;
  int? timestampUnit; // 1=millis, 2=micros, 3=nanos
  int? intBitWidth;
  bool? intSigned;
}

final class _ParsedChunkMeta {
  int physicalType = 0;
  int codec = _codecUncompressed;
  int numValues = 0;
  int totalCompressedSize = 0;
  int dataPageOffset = 0;
  int? dictionaryPageOffset;
  List<String> pathInSchema = const [];
}

final class _ParsedRowGroup {
  List<_ParsedChunkMeta> chunks = const [];
  int numRows = 0;
}

final class _ParquetReader {
  new(this._bytes);

  final Uint8List _bytes;

  DataFrame read() {
    if (_bytes.length < 12) {
      throw const FormatException('Parquet buffer too short (< 12 bytes).');
    }
    for (var i = 0; i < 4; i++) {
      if (_bytes[i] != _parquetMagic[i] ||
          _bytes[_bytes.length - 4 + i] != _parquetMagic[i]) {
        throw const FormatException(
          'Invalid Parquet PAR1 magic header/footer.',
        );
      }
    }

    final footerLen = ByteData.sublistView(
      _bytes,
      _bytes.length - 8,
      _bytes.length - 4,
    ).getUint32(0, Endian.little);
    final footerStart = _bytes.length - 8 - footerLen;
    if (footerStart < 4 || footerLen == 0) {
      throw FormatException('Invalid Parquet footer length ($footerLen).');
    }

    final schema = <_ParsedSchemaElem>[];
    final rowGroups = <_ParsedRowGroup>[];
    final kvMeta = <String, String>{};
    var totalNumRows = 0;

    final footerReader = ThriftCompactReader(
      _bytes,
      offset: footerStart,
      end: _bytes.length - 8,
    );
    footerReader.readStruct((fieldId, type) {
      switch (fieldId) {
        case 2: // schema
          final hdr = footerReader.readListHeader();
          for (var i = 0; i < hdr.length; i++) {
            schema.add(_readSchemaElement(footerReader));
          }
          return true;
        case 3: // num_rows
          totalNumRows = footerReader.readZigZagVarInt64();
          return true;
        case 4: // row_groups
          final hdr = footerReader.readListHeader();
          for (var i = 0; i < hdr.length; i++) {
            rowGroups.add(_readRowGroup(footerReader));
          }
          return true;
        case 5: // key_value_metadata
          final hdr = footerReader.readListHeader();
          for (var i = 0; i < hdr.length; i++) {
            var k = '';
            var v = '';
            footerReader.readStruct((fid, _) {
              if (fid == 1) {
                k = footerReader.readString();
                return true;
              }
              if (fid == 2) {
                v = footerReader.readString();
                return true;
              }
              return false;
            });
            kvMeta[k] = v;
          }
          return true;
        default:
          return false;
      }
    });

    if (schema.isEmpty) {
      return DataFrame(const []);
    }

    final durationCols = <String>{};
    if (kvMeta[_durationMetaKey] case final rawDur?) {
      final parsed = jsonDecode(rawDur);
      if (parsed is List) {
        for (final item in parsed) {
          if (item is String) durationCols.add(item);
        }
      }
    }
    final orderedCatCols = <String>{};
    if (kvMeta[_orderedCatMetaKey] case final rawOrd?) {
      final parsed = jsonDecode(rawOrd);
      if (parsed is List) {
        for (final item in parsed) {
          if (item is String) orderedCatCols.add(item);
        }
      }
    }

    // Validate flat schema (reject nested structs / repeated lists cleanly).
    final leafCols = <_ParsedSchemaElem>[];
    for (var i = 1; i < schema.length; i++) {
      final elem = schema[i];
      if (elem.numChildren != null || elem.repetitionType == 2) {
        throw UnsupportedError(
          'Nested or repeated Parquet column "${elem.name}" is not supported.',
        );
      }
      if (elem.physicalType != null) {
        leafCols.add(elem);
      }
    }
    if (leafCols.isEmpty) {
      return DataFrame(const []);
    }

    if (rowGroups.isEmpty || totalNumRows == 0) {
      return DataFrame([
        for (final leaf in leafCols)
          _emptySeriesForLeaf(leaf, durationCols: durationCols),
      ]);
    }

    final outSeries = <Series<Object?>>[];
    for (var c = 0; c < leafCols.length; c++) {
      final leaf = leafCols[c];
      Series<Object?>? combined;
      for (final rg in rowGroups) {
        if (c >= rg.chunks.length) {
          throw FormatException(
            'RowGroup missing column chunk $c ("${leaf.name}").',
          );
        }
        final colChunkSeries = _readColumnChunk(
          leaf,
          rg.chunks[c],
          isDuration: durationCols.contains(leaf.name),
          isOrderedCategorical: orderedCatCols.contains(leaf.name),
        );
        if (combined == null) {
          combined = colChunkSeries;
        } else if (combined is CategoricalSeries &&
            colChunkSeries is! CategoricalSeries) {
          combined = Series<Object?>.fromList(
            combined.name,
            combined.toList(),
            type: DataType.string,
          ).concat(colChunkSeries);
        } else if (combined is! CategoricalSeries &&
            colChunkSeries is CategoricalSeries) {
          combined = combined.concat(
            Series<Object?>.fromList(
              colChunkSeries.name,
              colChunkSeries.toList(),
              type: DataType.string,
            ),
          );
        } else {
          combined = combined.concat(colChunkSeries);
        }
      }
      outSeries.add(
        combined ?? _emptySeriesForLeaf(leaf, durationCols: durationCols),
      );
    }

    return DataFrame(outSeries);
  }

  _ParsedSchemaElem _readSchemaElement(ThriftCompactReader r) {
    final elem = _ParsedSchemaElem();
    r.readStruct((fieldId, _) {
      switch (fieldId) {
        case 1:
          elem.physicalType = r.readZigZagVarInt32();
          return true;
        case 3:
          elem.repetitionType = r.readZigZagVarInt32();
          return true;
        case 4:
          elem.name = r.readString();
          return true;
        case 5:
          elem.numChildren = r.readZigZagVarInt32();
          return true;
        case 6:
          elem.convertedType = r.readZigZagVarInt32();
          return true;
        case 10: // LogicalType union
          r.readStruct((ltId, _) {
            switch (ltId) {
              case 1: // STRING
                elem.isUtf8Logical = true;
                r.readStruct((_, _) => false);
                return true;
              case 8: // TIMESTAMP
                r.readStruct((tsId, _) {
                  if (tsId == 2) {
                    r.readStruct((uId, _) {
                      elem.timestampUnit = uId;
                      r.readStruct((_, _) => false);
                      return true;
                    });
                    return true;
                  }
                  return false;
                });
                return true;
              case 10: // INTEGER
                r.readStruct((intId, intType) {
                  if (intId == 1) {
                    elem.intBitWidth = r.readI8();
                    return true;
                  }
                  if (intId == 2) {
                    elem.intSigned = intType == ThriftType.boolTrue;
                    return true;
                  }
                  return false;
                });
                return true;
              default:
                return false;
            }
          });
          return true;
        default:
          return false;
      }
    });
    return elem;
  }

  _ParsedRowGroup _readRowGroup(ThriftCompactReader r) {
    final rg = _ParsedRowGroup();
    r.readStruct((fieldId, _) {
      switch (fieldId) {
        case 1: // columns
          final hdr = r.readListHeader();
          final chunks = <_ParsedChunkMeta>[];
          for (var i = 0; i < hdr.length; i++) {
            chunks.add(_readColumnChunkMeta(r));
          }
          rg.chunks = chunks;
          return true;
        case 3: // num_rows
          rg.numRows = r.readZigZagVarInt64();
          return true;
        default:
          return false;
      }
    });
    return rg;
  }

  _ParsedChunkMeta _readColumnChunkMeta(ThriftCompactReader r) {
    final meta = _ParsedChunkMeta();
    r.readStruct((fieldId, _) {
      if (fieldId == 3) {
        r.readStruct((mId, _) {
          switch (mId) {
            case 1:
              meta.physicalType = r.readZigZagVarInt32();
              return true;
            case 3:
              final hdr = r.readListHeader();
              meta.pathInSchema = [
                for (var i = 0; i < hdr.length; i++) r.readString(),
              ];
              return true;
            case 4:
              meta.codec = r.readZigZagVarInt32();
              return true;
            case 5:
              meta.numValues = r.readZigZagVarInt64();
              return true;
            case 7:
              meta.totalCompressedSize = r.readZigZagVarInt64();
              return true;
            case 9:
              meta.dataPageOffset = r.readZigZagVarInt64();
              return true;
            case 11:
              meta.dictionaryPageOffset = r.readZigZagVarInt64();
              return true;
            default:
              return false;
          }
        });
        return true;
      }
      return false;
    });
    return meta;
  }

  Series<Object?> _readColumnChunk(
    _ParsedSchemaElem leaf,
    _ParsedChunkMeta chunk, {
    required bool isDuration,
    required bool isOrderedCategorical,
  }) {
    final startOffset =
        (chunk.dictionaryPageOffset != null &&
            chunk.dictionaryPageOffset! > 0 &&
            chunk.dictionaryPageOffset! < chunk.dataPageOffset)
        ? chunk.dictionaryPageOffset!
        : chunk.dataPageOffset;
    final chunkEnd = startOffset + chunk.totalCompressedSize;
    if (startOffset < 4 || chunkEnd > _bytes.length - 8) {
      throw FormatException(
        'Parquet column chunk "${leaf.name}" out of file bounds.',
      );
    }

    var pos = startOffset;
    var valuesRead = 0;
    final totalValues = chunk.numValues;
    final isOptional = leaf.repetitionType == _repOptional;
    final isUtf8 =
        leaf.isUtf8Logical ||
        leaf.convertedType == _convUtf8 ||
        leaf.physicalType == _pTypeByteArray;

    List<Object?>? dictionary;
    final allDefLevels = <int>[];
    final allNonNullValues = <Object?>[];
    final allDictCodes = <int>[];
    var usedDictEncoding = false;
    var allPagesDict = true;

    while (valuesRead < totalValues && pos < chunkEnd) {
      final phReader = ThriftCompactReader(_bytes, offset: pos, end: chunkEnd);
      var pageType = -1;
      var uncompSize = 0;
      var compSize = 0;
      var dphNumValues = 0;
      var dphEncoding = _encPlain;
      var v2DefLen = 0;
      var v2RepLen = 0;
      var v2IsCompressed = true;
      var dictNumValues = 0;

      phReader.readStruct((fieldId, _) {
        switch (fieldId) {
          case 1:
            pageType = phReader.readZigZagVarInt32();
            return true;
          case 2:
            uncompSize = phReader.readZigZagVarInt32();
            return true;
          case 3:
            compSize = phReader.readZigZagVarInt32();
            return true;
          case 5: // DataPageHeader (v1)
            phReader.readStruct((f, _) {
              if (f == 1) {
                dphNumValues = phReader.readZigZagVarInt32();
                return true;
              }
              if (f == 2) {
                dphEncoding = phReader.readZigZagVarInt32();
                return true;
              }
              return false;
            });
            return true;
          case 7: // DictionaryPageHeader
            phReader.readStruct((f, _) {
              if (f == 1) {
                dictNumValues = phReader.readZigZagVarInt32();
                return true;
              }
              return false;
            });
            return true;
          case 8: // DataPageHeaderV2
            phReader.readStruct((f, t) {
              if (f == 1) {
                dphNumValues = phReader.readZigZagVarInt32();
                return true;
              }
              if (f == 4) {
                dphEncoding = phReader.readZigZagVarInt32();
                return true;
              }
              if (f == 5) {
                v2DefLen = phReader.readZigZagVarInt32();
                return true;
              }
              if (f == 6) {
                v2RepLen = phReader.readZigZagVarInt32();
                return true;
              }
              if (f == 7) {
                v2IsCompressed = t == ThriftType.boolTrue;
                return true;
              }
              return false;
            });
            return true;
          default:
            return false;
        }
      });

      final payloadStart = phReader.position;
      final payloadEnd = payloadStart + compSize;
      if (payloadEnd > chunkEnd) {
        throw FormatException(
          'Parquet page payload exceeds column chunk bounds in "${leaf.name}".',
        );
      }
      final rawSlice = Uint8List.sublistView(_bytes, payloadStart, payloadEnd);
      pos = payloadEnd;

      if (pageType == _pageDictionary) {
        final uncomp = _decompressPage(rawSlice, chunk.codec, uncompSize);
        dictionary = _decodePlainValues(
          uncomp,
          0,
          dictNumValues,
          leaf.physicalType!,
          isUtf8: isUtf8,
        );
      } else if (pageType == _pageData || pageType == _pageDataV2) {
        final Uint8List defBytes;
        final Uint8List valBytes;
        var valOffset = 0;

        if (pageType == _pageData) {
          final uncomp = _decompressPage(rawSlice, chunk.codec, uncompSize);
          var off = 0;
          if (isOptional) {
            if (off + 4 > uncomp.length) {
              throw const FormatException(
                'Truncated Parquet v1 definition levels length.',
              );
            }
            final defLen = ByteData.sublistView(
              uncomp,
              off,
              off + 4,
            ).getUint32(0, Endian.little);
            off += 4;
            if (off + defLen > uncomp.length) {
              throw const FormatException(
                'Truncated Parquet v1 definition levels.',
              );
            }
            defBytes = Uint8List.sublistView(uncomp, off, off + defLen);
            off += defLen;
          } else {
            defBytes = Uint8List(0);
          }
          valBytes = uncomp;
          valOffset = off;
        } else {
          // DATA_PAGE_V2: repetition + definition levels are uncompressed
          final levelsEnd = v2RepLen + v2DefLen;
          if (levelsEnd > rawSlice.length) {
            throw const FormatException('Truncated Parquet v2 level bytes.');
          }
          defBytes = Uint8List.sublistView(rawSlice, v2RepLen, levelsEnd);
          final valRaw = Uint8List.sublistView(rawSlice, levelsEnd);
          valBytes = v2IsCompressed
              ? _decompressPage(valRaw, chunk.codec, uncompSize - levelsEnd)
              : valRaw;
          valOffset = 0;
        }

        final List<int> defLevels;
        if (isOptional) {
          defLevels = _rleBitPackDecode(defBytes, 1, dphNumValues);
        } else {
          defLevels = List<int>.filled(dphNumValues, 1);
        }
        allDefLevels.addAll(defLevels);

        var nonNullCount = 0;
        for (final lvl in defLevels) {
          if (lvl == 1) nonNullCount++;
        }

        if (dphEncoding == _encRleDictionary ||
            dphEncoding == _encPlainDictionary) {
          if (dictionary == null) {
            throw FormatException(
              'Parquet dictionary page missing for column "${leaf.name}".',
            );
          }
          usedDictEncoding = true;
          if (nonNullCount > 0) {
            if (valOffset >= valBytes.length) {
              throw const FormatException(
                'Truncated Parquet dictionary bit-width.',
              );
            }
            final bitWidth = valBytes[valOffset++];
            final indices = bitWidth == 0
                ? List<int>.filled(nonNullCount, 0)
                : _rleBitPackDecode(
                    Uint8List.sublistView(valBytes, valOffset),
                    bitWidth,
                    nonNullCount,
                  );
            for (final code in indices) {
              if (code < 0 || code >= dictionary.length) {
                throw FormatException(
                  'Parquet dictionary index $code out of range '
                  '(dictionary size ${dictionary.length}) in "${leaf.name}".',
                );
              }
            }
            if (allPagesDict && isUtf8) {
              allDictCodes.addAll(indices);
            } else {
              for (final code in indices) {
                allNonNullValues.add(dictionary[code]);
              }
            }
          }
        } else if (dphEncoding == _encPlain) {
          if (allPagesDict && allDictCodes.isNotEmpty && dictionary != null) {
            for (final code in allDictCodes) {
              allNonNullValues.add(dictionary[code]);
            }
            allDictCodes.clear();
          }
          allPagesDict = false;
          allNonNullValues.addAll(
            _decodePlainValues(
              valBytes,
              valOffset,
              nonNullCount,
              leaf.physicalType!,
              isUtf8: isUtf8,
            ),
          );
        } else {
          throw UnsupportedError(
            'Unsupported Parquet page encoding ($dphEncoding) in "${leaf.name}".',
          );
        }
        valuesRead += dphNumValues;
      } else {
        // Skip index/other auxiliary pages if encountered.
      }
    }

    if (allPagesDict && usedDictEncoding && dictionary != null && isUtf8) {
      final cats = [for (final d in dictionary) d! as String];
      final codes = Uint32List(allDefLevels.length);
      ValidityMask? mask;
      var k = 0;
      for (var i = 0; i < allDefLevels.length; i++) {
        if (allDefLevels[i] == 0) {
          mask ??= ValidityMask(allDefLevels.length);
          mask.setNull(i);
        } else {
          codes[i] = allDictCodes[k++];
        }
      }
      return CategoricalSeries(
        name: leaf.name,
        categories: cats,
        codes: codes,
        mask: mask,
        ordered: isOrderedCategorical,
      );
    }

    return _buildSeriesFromValues(
      leaf,
      allDefLevels,
      allNonNullValues,
      isDuration: isDuration,
    );
  }

  Uint8List _decompressPage(Uint8List slice, int codec, int expectedUncomp) {
    if (codec == _codecUncompressed) {
      return slice;
    }
    if (codec == _codecZstd) {
      final dec = zstdDecompress(slice);
      if (dec.length != expectedUncomp) {
        throw FormatException(
          'Parquet Zstd page size mismatch: expected $expectedUncomp, '
          'got ${dec.length}.',
        );
      }
      return dec;
    }
    throw UnsupportedError('Unsupported Parquet compression codec: $codec.');
  }

  List<Object?> _decodePlainValues(
    Uint8List buf,
    int offset,
    int count,
    int physicalType, {
    required bool isUtf8,
  }) {
    if (count == 0) return const [];
    switch (physicalType) {
      case _pTypeBoolean:
        final needed = (count + 7) >> 3;
        if (offset + needed > buf.length) {
          throw const FormatException('Truncated Parquet BOOLEAN values.');
        }
        return [
          for (var i = 0; i < count; i++)
            ((buf[offset + (i >> 3)] >> (i & 7)) & 1) == 1,
        ];
      case _pTypeInt32:
        if (offset + count * 4 > buf.length) {
          throw const FormatException('Truncated Parquet INT32 values.');
        }
        final bd = ByteData.sublistView(buf, offset, offset + count * 4);
        return [
          for (var i = 0; i < count; i++) bd.getInt32(i * 4, Endian.little),
        ];
      case _pTypeInt64:
        if (offset + count * 8 > buf.length) {
          throw const FormatException('Truncated Parquet INT64 values.');
        }
        final bd = ByteData.sublistView(buf, offset, offset + count * 8);
        return [for (var i = 0; i < count; i++) readInt64LE(bd, i * 8)];
      case _pTypeFloat:
        if (offset + count * 4 > buf.length) {
          throw const FormatException('Truncated Parquet FLOAT values.');
        }
        final bd = ByteData.sublistView(buf, offset, offset + count * 4);
        return [
          for (var i = 0; i < count; i++) bd.getFloat32(i * 4, Endian.little),
        ];
      case _pTypeDouble:
        if (offset + count * 8 > buf.length) {
          throw const FormatException('Truncated Parquet DOUBLE values.');
        }
        final bd = ByteData.sublistView(buf, offset, offset + count * 8);
        return [
          for (var i = 0; i < count; i++) bd.getFloat64(i * 8, Endian.little),
        ];
      case _pTypeByteArray:
        final out = <Object?>[];
        var p = offset;
        for (var i = 0; i < count; i++) {
          if (p + 4 > buf.length) {
            throw const FormatException('Truncated Parquet BYTE_ARRAY length.');
          }
          final len = ByteData.sublistView(
            buf,
            p,
            p + 4,
          ).getUint32(0, Endian.little);
          p += 4;
          if (p + len > buf.length) {
            throw const FormatException('Truncated Parquet BYTE_ARRAY data.');
          }
          final slice = Uint8List.sublistView(buf, p, p + len);
          out.add(isUtf8 ? utf8.decode(slice) : Uint8List.fromList(slice));
          p += len;
        }
        return out;
      default:
        throw UnsupportedError(
          'Unsupported Parquet physical type: $physicalType.',
        );
    }
  }

  Series<Object?> _buildSeriesFromValues(
    _ParsedSchemaElem leaf,
    List<int> defLevels,
    List<Object?> nonNullVals, {
    required bool isDuration,
  }) {
    final n = defLevels.length;
    final dt = _dataTypeForLeaf(leaf, isDuration: isDuration);

    if (dt == DataType.dateTime) {
      final micros = DataType.int64.emptyList(n);
      ValidityMask? mask;
      var k = 0;
      final isMillis =
          leaf.timestampUnit == 1 || leaf.convertedType == _convTimestampMillis;
      final isNanos = leaf.timestampUnit == 3;
      final isDate = leaf.convertedType == _convDate;
      for (var i = 0; i < n; i++) {
        if (defLevels[i] == 0) {
          mask ??= ValidityMask(n);
          mask.setNull(i);
        } else {
          final raw = nonNullVals[k++]! as int;
          if (isDate) {
            micros[i] = raw * 86400000000;
          } else if (isMillis) {
            micros[i] = raw * 1000;
          } else if (isNanos) {
            micros[i] = raw ~/ 1000;
          } else {
            micros[i] = raw;
          }
        }
      }
      return DateTimeSeries(name: leaf.name, microseconds: micros, mask: mask);
    }

    if (dt == DataType.duration) {
      final micros = DataType.int64.emptyList(n);
      ValidityMask? mask;
      var k = 0;
      for (var i = 0; i < n; i++) {
        if (defLevels[i] == 0) {
          mask ??= ValidityMask(n);
          mask.setNull(i);
        } else {
          micros[i] = nonNullVals[k++]! as int;
        }
      }
      return DurationSeries(name: leaf.name, microseconds: micros, mask: mask);
    }

    final expanded = List<Object?>.filled(n, null);
    var k = 0;
    for (var i = 0; i < n; i++) {
      if (defLevels[i] != 0) {
        var v = nonNullVals[k++];
        if (dt == DataType.uint32 && v is int && v < 0) {
          v = v & 0xFFFFFFFF;
        }
        expanded[i] = v;
      }
    }
    return Series<Object?>.fromList(leaf.name, expanded, type: dt);
  }

  Series<Object?> _emptySeriesForLeaf(
    _ParsedSchemaElem leaf, {
    required Set<String> durationCols,
  }) {
    final dt = _dataTypeForLeaf(
      leaf,
      isDuration: durationCols.contains(leaf.name),
    );
    return Series<Object?>.fromList(leaf.name, const [], type: dt);
  }

  DataType<Object?> _dataTypeForLeaf(
    _ParsedSchemaElem leaf, {
    required bool isDuration,
  }) {
    if (isDuration) return DataType.duration;
    if (leaf.timestampUnit != null ||
        leaf.convertedType == _convTimestampMicros ||
        leaf.convertedType == _convTimestampMillis ||
        leaf.convertedType == _convDate) {
      return DataType.dateTime;
    }
    if (leaf.isUtf8Logical ||
        leaf.convertedType == _convUtf8 ||
        leaf.physicalType == _pTypeByteArray) {
      return DataType.string;
    }
    if (leaf.intBitWidth != null && leaf.intSigned != null) {
      final bw = leaf.intBitWidth!;
      final signed = leaf.intSigned!;
      if (signed) {
        return switch (bw) {
          8 => DataType.int8,
          16 => DataType.int16,
          32 => DataType.int32,
          _ => DataType.int64,
        };
      } else {
        return switch (bw) {
          8 => DataType.uint8,
          16 => DataType.uint16,
          32 => DataType.uint32,
          _ => DataType.uint64,
        };
      }
    }
    switch (leaf.convertedType) {
      case _convInt8:
        return DataType.int8;
      case _convInt16:
        return DataType.int16;
      case _convInt32:
        return DataType.int32;
      case _convInt64:
        return DataType.int64;
      case _convUint8:
        return DataType.uint8;
      case _convUint16:
        return DataType.uint16;
      case _convUint32:
        return DataType.uint32;
      case _convUint64:
        return DataType.uint64;
    }
    return switch (leaf.physicalType) {
      _pTypeBoolean => DataType.boolean,
      _pTypeInt32 => DataType.int32,
      _pTypeInt64 => DataType.int64,
      _pTypeFloat => DataType.float32,
      _pTypeDouble => DataType.float64,
      _ => DataType.object,
    };
  }
}

// ---------------------------------------------------------------------------
// Parquet RLE / Bit-Packing Hybrid Codec
// ---------------------------------------------------------------------------

int _bitWidth(int maxValue) {
  if (maxValue <= 0) return 0;
  var v = maxValue;
  var w = 0;
  while (v > 0) {
    v >>>= 1;
    w++;
  }
  return w;
}

Uint8List _rleBitPackEncode(List<int> values, int bitWidth) {
  final out = BytesBuilder(copy: false);
  final byteWidth = (bitWidth + 7) >> 3;
  final n = values.length;
  var i = 0;

  while (i < n) {
    // Count identical run starting at i.
    final v = values[i];
    var runLen = 1;
    while (i + runLen < n && values[i + runLen] == v) {
      runLen++;
    }

    if (runLen >= 8 || i + runLen == n) {
      // Emit RLE run: header = (runLen << 1) | 0
      _writeVarUint(out, runLen << 1);
      for (var b = 0; b < byteWidth; b++) {
        out.addByte((v >> (8 * b)) & 0xFF);
      }
      i += runLen;
    } else {
      // Accumulate bit-packed groups of 8 values until a long RLE run appears.
      final start = i;
      while (i < n) {
        if (i > start && ((i - start) & 7) == 0) {
          var nextRun = 1;
          while (i + nextRun < n &&
              nextRun < 8 &&
              values[i + nextRun] == values[i]) {
            nextRun++;
          }
          if (nextRun >= 8) {
            break;
          }
        }
        i++;
      }
      final count = i - start;
      final groups = (count + 7) >> 3;
      // Bit-packed header = (groups << 1) | 1
      _writeVarUint(out, (groups << 1) | 1);
      final totalPackedValues = groups * 8;
      var bitBuf = 0;
      var bitCount = 0;
      for (var j = 0; j < totalPackedValues; j++) {
        var val = (start + j < i) ? values[start + j] : 0;
        var rem = bitWidth;
        while (rem > 0) {
          final take = rem > 16 ? 16 : rem;
          final partMask = (1 << take) - 1;
          bitBuf |= (val & partMask) << bitCount;
          bitCount += take;
          val >>>= take;
          rem -= take;
          while (bitCount >= 8) {
            out.addByte(bitBuf & 0xFF);
            bitBuf >>>= 8;
            bitCount -= 8;
          }
        }
      }
      if (bitCount > 0) {
        out.addByte(bitBuf & 0xFF);
      }
    }
  }

  return out.takeBytes();
}

List<int> _rleBitPackDecode(Uint8List bytes, int bitWidth, int expectedCount) {
  if (bitWidth < 0 || bitWidth > 32) {
    throw FormatException('Invalid Parquet RLE/bit-pack bit width: $bitWidth.');
  }
  final out = List<int>.filled(expectedCount, 0);
  if (expectedCount == 0) return out;
  var outIdx = 0;
  var pos = 0;
  final byteWidth = (bitWidth + 7) >> 3;

  while (outIdx < expectedCount) {
    if (pos >= bytes.length) {
      throw const FormatException('Truncated Parquet RLE/bit-packed stream.');
    }
    // Read unsigned varint header (portable up to 32-bit header).
    var header = 0;
    var multiplier = 1;
    var shift = 0;
    while (true) {
      if (pos >= bytes.length) {
        throw const FormatException('Truncated Parquet RLE header varint.');
      }
      final b = bytes[pos++];
      header += (b & 0x7F) * multiplier;
      if ((b & 0x80) == 0) break;
      multiplier *= 128;
      shift += 7;
      if (shift > 35) {
        throw const FormatException('Parquet RLE header varint overflow.');
      }
    }

    if ((header & 1) == 0) {
      // RLE run
      final runLen = header ~/ 2;
      if (runLen <= 0) {
        throw const FormatException('Invalid zero-length Parquet RLE run.');
      }
      if (pos + byteWidth > bytes.length) {
        throw const FormatException('Truncated Parquet RLE value.');
      }
      var val = 0;
      var byteMul = 1;
      for (var b = 0; b < byteWidth; b++) {
        val += bytes[pos++] * byteMul;
        byteMul *= 256;
      }
      final take = (outIdx + runLen <= expectedCount)
          ? runLen
          : (expectedCount - outIdx);
      for (var k = 0; k < take; k++) {
        out[outIdx++] = val;
      }
    } else {
      // Bit-packed run of (header ~/ 2) * 8 values
      final groups = header ~/ 2;
      if (groups <= 0) {
        throw const FormatException(
          'Invalid zero-length Parquet bit-packed run.',
        );
      }
      final totalVals = groups * 8;
      final totalBytes = groups * bitWidth;
      if (pos + totalBytes > bytes.length) {
        throw const FormatException('Truncated Parquet bit-packed run.');
      }
      var bitBuf = 0;
      var bitCount = 0;
      var p = pos;
      for (var k = 0; k < totalVals; k++) {
        var val = 0;
        var valMul = 1;
        var rem = bitWidth;
        while (rem > 0) {
          final take = rem > 16 ? 16 : rem;
          while (bitCount < take) {
            bitBuf |= bytes[p++] << bitCount;
            bitCount += 8;
          }
          final partMask = (1 << take) - 1;
          val += (bitBuf & partMask) * valMul;
          bitBuf >>>= take;
          bitCount -= take;
          valMul *= 1 << take;
          rem -= take;
        }
        if (outIdx < expectedCount) {
          out[outIdx++] = val;
        }
      }
      pos += totalBytes;
    }
  }

  return out;
}

void _writeVarUint(BytesBuilder out, int value) {
  var v = value;
  while (v >= 0x80) {
    out.addByte((v & 0x7F) | 0x80);
    v >>>= 7;
  }
  out.addByte(v & 0x7F);
}
