import 'dart:typed_data';

import '../../type/data_type.dart';
import '../bitmask.dart';
import '../categorical_series.dart';
import '../dataframe.dart';
import '../series.dart';
import '../string_series.dart';
import '../struct_series.dart';
import '../temporal_series.dart';
import 'flatbuffer.dart';
import 'lz4.dart';
import 'zstd.dart';

/// Container format for Apache Arrow IPC serialization.
enum ArrowFormat {
  /// Encapsulated IPC Streaming format (sequential messages ending with EOS).
  stream,

  /// Random-access IPC File format (`.arrow`/`.feather`) framed with `ARROW1`
  /// magic headers and a FlatBuffer `Footer`.
  file,
}

/// Body buffer compression codec for Apache Arrow IPC messages.
enum ArrowCompression {
  /// Uncompressed record batch body buffers.
  none,

  /// LZ4 Frame buffer compression (`CompressionType.LZ4_FRAME`).
  lz4Frame,

  /// Zstandard buffer compression (`CompressionType.ZSTD`).
  zstd,
}

const List<int> _arrowFileHeaderMagic = [
  0x41, 0x52, 0x52, 0x4F, 0x57, 0x31, 0x00, 0x00, // ARROW1\0\0
];
const List<int> _arrowFileFooterMagic = [
  0x41, 0x52, 0x52, 0x4F, 0x57, 0x31, // ARROW1
];

/// Apache Arrow IPC stream and file serializer and deserializer.
///
/// Encodes and decodes [DataFrame]s to and from the official Apache Arrow IPC
/// Streaming and File formats, with optional LZ4 Frame buffer compression.
abstract final class ArrowIpc {
  /// Encodes a [DataFrame] into an Apache Arrow IPC byte buffer using the
  /// selected [format] and [compression].
  static Uint8List encode(
    DataFrame df, {
    ArrowFormat format = ArrowFormat.stream,
    ArrowCompression compression = ArrowCompression.none,
  }) => _ArrowIpcWriter([df], format: format, compression: compression).build();

  /// Encodes multiple [DataFrame] batches sharing the same schema into an
  /// Apache Arrow IPC byte buffer using the selected [format] and [compression].
  static Uint8List encodeBatches(
    List<DataFrame> batches, {
    ArrowFormat format = ArrowFormat.stream,
    ArrowCompression compression = ArrowCompression.none,
  }) {
    if (batches.isEmpty) {
      return encode(DataFrame([]), format: format, compression: compression);
    }
    return _ArrowIpcWriter(
      batches,
      format: format,
      compression: compression,
    ).build();
  }

  /// Decodes an Apache Arrow IPC stream or file byte buffer into a [DataFrame].
  ///
  /// Automatically detects `ARROW1` IPC file framing versus raw IPC streams.
  static DataFrame decode(Uint8List bytes) => _ArrowIpcReader(bytes).read();
}

class _ArrowBlockRecord {
  const new({
    required this.offset,
    required this.metaDataLength,
    required this.bodyLength,
  });

  final int offset;
  final int metaDataLength;
  final int bodyLength;
}

class _ArrowIpcWriter {
  new(this.batches, {required this.format, required this.compression});

  final List<DataFrame> batches;
  final ArrowFormat format;
  final ArrowCompression compression;
  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _bytesWritten = 0;

  void _emit(Uint8List data) {
    if (data.isEmpty) return;
    _builder.add(data);
    _bytesWritten += data.length;
  }

  void _emitZeros(int count) {
    if (count <= 0) return;
    _builder.add(Uint8List(count));
    _bytesWritten += count;
  }

  Uint8List build() {
    final schemaDf = batches.isNotEmpty ? batches.first : DataFrame([]);
    for (var b = 1; b < batches.length; b++) {
      final df = batches[b];
      if (df.columnCount != schemaDf.columnCount) {
        throw ArgumentError(
          'Batch $b column count (${df.columnCount}) does not match schema column count (${schemaDf.columnCount}).',
        );
      }
      for (var c = 0; c < schemaDf.columnCount; c++) {
        final col0 = schemaDf.columns[c];
        final colB = df.columns[c];
        if (colB.name != col0.name || colB.type != col0.type) {
          throw ArgumentError(
            'Batch $b column $c ("${colB.name}", ${colB.type}) does not match schema ("${col0.name}", ${col0.type}).',
          );
        }
      }
    }

    // Discover dictionary-encoded columns and List child item types across all batches.
    final dictIds = <int, int>{};
    final listItemTypes = <int, DataType<Object?>>{};
    var nextDictId = 0;
    for (var c = 0; c < schemaDf.columnCount; c++) {
      final col = schemaDf.columns[c];
      if (col is CategoricalSeries) {
        dictIds[c] = nextDictId++;
      } else if (_isListColumnAcrossBatches(c)) {
        listItemTypes[c] = _inferListItemType(c);
      }
    }

    if (format == ArrowFormat.file) {
      _emit(Uint8List.fromList(_arrowFileHeaderMagic));
    }

    // 1. Write Schema Message
    final schemaFb = _buildSchemaMessageFlatBuffer(
      schemaDf,
      dictIds: dictIds,
      listItemTypes: listItemTypes,
    );
    _writeMessage(schemaFb, null);

    // 2. Write DictionaryBatches & RecordBatch Messages
    final dictionaryBlocks = <_ArrowBlockRecord>[];
    final recordBatchBlocks = <_ArrowBlockRecord>[];
    final lastDictCategories = <int, List<String>>{};

    for (final df in batches) {
      for (var c = 0; c < df.columnCount; c++) {
        final dictId = dictIds[c];
        if (dictId == null) continue;
        final col = df.columns[c];
        if (col is! CategoricalSeries) {
          throw ArgumentError(
            'Column "${col.name}" expected CategoricalSeries in batch.',
          );
        }
        final prevCats = lastDictCategories[dictId];
        if (prevCats == null || !_listEquals(prevCats, col.categories)) {
          final isDelta =
              prevCats != null &&
              col.categories.length > prevCats.length &&
              _startsWith(col.categories, prevCats);
          final catsToEmit = isDelta
              ? col.categories.sublist(prevCats.length)
              : col.categories;
          final dictSeries = StringSeries.fromList(col.name, catsToEmit);
          final (dictFb, dictBody) = _buildDictionaryBatchFlatBufferAndBody(
            dictId,
            dictSeries,
            isDelta: isDelta,
          );
          final block = _writeMessage(dictFb, dictBody);
          dictionaryBlocks.add(block);
          lastDictCategories[dictId] = List<String>.of(col.categories);
        }
      }

      final (batchFb, bodyBytes) = _buildRecordBatchFlatBufferAndBody(
        df,
        dictIds: dictIds,
        listItemTypes: listItemTypes,
      );
      final block = _writeMessage(batchFb, bodyBytes);
      recordBatchBlocks.add(block);
    }

    // 3. Write End-of-Stream Marker (stream always; file skips EOS before Footer per spec)
    if (format == ArrowFormat.stream) {
      final eos = Uint8List(8);
      ByteData.sublistView(eos)
        ..setUint32(0, 0xFFFFFFFF, Endian.little)
        ..setUint32(4, 0x00000000, Endian.little);
      _emit(eos);
    } else {
      final footerFb = _buildFooterFlatBuffer(
        schemaDf,
        dictIds: dictIds,
        listItemTypes: listItemTypes,
        dictionaries: dictionaryBlocks,
        recordBatches: recordBatchBlocks,
      );
      _emit(footerFb);

      final footerLen = Uint8List(4);
      ByteData.sublistView(footerLen)
          .setInt32(0, footerFb.length, Endian.little);
      _emit(footerLen);
      _emit(Uint8List.fromList(_arrowFileFooterMagic));
    }

    return _builder.toBytes();
  }

  bool _isListColumnAcrossBatches(int colIdx) {
    for (final df in batches) {
      final col = df.columns[colIdx];
      if (_isListSeries(col)) return true;
    }
    return false;
  }

  DataType<Object?> _inferListItemType(int colIdx) {
    final flat = <Object?>[];
    for (final df in batches) {
      final col = df.columns[colIdx];
      for (var i = 0; i < col.length; i++) {
        final v = col[i];
        if (v is Iterable<Object?>) {
          flat.addAll(v);
        }
      }
    }
    if (flat.any((e) => e != null)) {
      return DataType.fromIterable(flat);
    }
    final firstCol = batches.first.columns[colIdx];
    if (firstCol is ObjectSeries<List<int>>) return DataType.int32;
    if (firstCol is ObjectSeries<List<double>>) return DataType.float64;
    if (firstCol is ObjectSeries<List<String>>) return DataType.string;
    if (firstCol is ObjectSeries<List<bool>>) return DataType.boolean;
    return DataType.int32;
  }

  _ArrowBlockRecord _writeMessage(Uint8List metadataFb, Uint8List? body) {
    final msgStart = _bytesWritten;

    final header = Uint8List(8);
    final headerView = ByteData.sublistView(header);
    headerView.setUint32(0, 0xFFFFFFFF, Endian.little);

    final metaPadding = (8 - (metadataFb.length % 8)) % 8;
    final metadataLength = metadataFb.length + metaPadding;
    headerView.setUint32(4, metadataLength, Endian.little);

    _emit(header);
    _emit(metadataFb);
    _emitZeros(metaPadding);

    final totalMetaLength = 8 + metadataLength;
    var paddedBodyLength = 0;
    if (body != null && body.isNotEmpty) {
      _emit(body);
      final bodyPadding = (8 - (body.length % 8)) % 8;
      _emitZeros(bodyPadding);
      paddedBodyLength = body.length + bodyPadding;
    }

    return _ArrowBlockRecord(
      offset: msgStart,
      metaDataLength: totalMetaLength,
      bodyLength: paddedBodyLength,
    );
  }

  Uint8List _buildSchemaMessageFlatBuffer(
    DataFrame schemaDf, {
    required Map<int, int> dictIds,
    required Map<int, DataType<Object?>> listItemTypes,
  }) {
    final fb = FlatBufferWriter();
    final schemaOffset = _writeSchemaTable(
      fb,
      schemaDf,
      dictIds: dictIds,
      listItemTypes: listItemTypes,
    );

    // Message table: version = 4 (V5), header_type = 1 (Schema), header, bodyLength = 0
    final messageOffset = fb.addTable(
      [4, 1, schemaOffset, 0],
      [
        FbFieldType.int16,
        FbFieldType.uint8,
        FbFieldType.offset,
        FbFieldType.int64,
      ],
    );
    fb.finish(messageOffset);
    return fb.toBytes();
  }

  int _writeSchemaTable(
    FlatBufferWriter fb,
    DataFrame schemaDf, {
    required Map<int, int> dictIds,
    required Map<int, DataType<Object?>> listItemTypes,
  }) {
    final emptyChildrenOffset = fb.addOffsetVector(const <int>[]);
    final fieldOffsets = <int>[];

    for (var c = 0; c < schemaDf.columnCount; c++) {
      final col = schemaDf.columns[c];
      fieldOffsets.add(
        _writeFieldTable(
          fb,
          name: col.name,
          series: col,
          emptyChildrenOffset: emptyChildrenOffset,
          dictId: dictIds[c],
          listItemType: listItemTypes[c],
        ),
      );
    }

    final fieldsVector = fb.addOffsetVector(fieldOffsets);
    return fb.addTable(
      [0, fieldsVector],
      [FbFieldType.int16, FbFieldType.offset],
    );
  }

  int _writeFieldTable(
    FlatBufferWriter fb, {
    required String name,
    required Series<Object?> series,
    required int emptyChildrenOffset,
    int? dictId,
    DataType<Object?>? listItemType,
  }) {
    final nameOffset = fb.addString(name);
    var childrenOffset = emptyChildrenOffset;
    int? dictOffset;
    final int typeType;
    final int typeOffset;

    if (series is CategoricalSeries && dictId != null) {
      typeType = 5; // Utf8 dictionary values
      typeOffset = fb.addTable([], []);
      final indexTypeOffset = fb.addTable(
        [32, 0],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      dictOffset = fb.addTable(
        [dictId, indexTypeOffset, series.ordered],
        [FbFieldType.int64, FbFieldType.offset, FbFieldType.boolean],
      );
    } else if (series is StructSeries) {
      final childOffsets = <int>[
        for (final child in series.fields)
          _writeFieldTable(
            fb,
            name: child.name,
            series: child,
            emptyChildrenOffset: emptyChildrenOffset,
          ),
      ];
      childrenOffset = childOffsets.isEmpty
          ? emptyChildrenOffset
          : fb.addOffsetVector(childOffsets);
      typeType = 13; // Struct_
      typeOffset = fb.addTable([], []);
    } else if (listItemType != null) {
      final childDummy = Series<Object?>.fromList(
        'item',
        const [],
        type: listItemType,
      );
      final childFieldOffset = _writeFieldTable(
        fb,
        name: 'item',
        series: childDummy,
        emptyChildrenOffset: emptyChildrenOffset,
      );
      childrenOffset = fb.addOffsetVector([childFieldOffset]);
      typeType = 12; // List
      typeOffset = fb.addTable([], []);
    } else {
      (typeType, typeOffset) = _serializeType(fb, series);
    }

    return fb.addTable(
      [nameOffset, 1, typeType, typeOffset, dictOffset, childrenOffset],
      [
        FbFieldType.offset,
        FbFieldType.boolean,
        FbFieldType.uint8,
        FbFieldType.offset,
        FbFieldType.offset,
        FbFieldType.offset,
      ],
    );
  }

  (int, int) _serializeType(FlatBufferWriter fb, Series<Object?> col) {
    final dt = col.type;
    if (col is StringSeries || dt == DataType.string) {
      final typeOffset = fb.addTable([], []);
      return (5, typeOffset); // 5 = Utf8
    } else if (col is BoolSeries || dt == DataType.boolean) {
      final typeOffset = fb.addTable([], []);
      return (6, typeOffset); // 6 = Bool
    } else if (col is DateTimeSeries || dt == DataType.dateTime) {
      final tzOffset = fb.addString('UTC');
      final typeOffset = fb.addTable(
        [2, tzOffset],
        [FbFieldType.int16, FbFieldType.offset],
      );
      return (10, typeOffset); // 10 = Timestamp(MICROSECOND, 'UTC')
    } else if (col is DurationSeries || dt == DataType.duration) {
      final typeOffset = fb.addTable([2], [FbFieldType.int16]);
      return (18, typeOffset); // 18 = Duration(MICROSECOND)
    } else if (dt == DataType.float64 || dt == DataType.numeric) {
      final typeOffset = fb.addTable([2], [FbFieldType.int16]); // 2 = Double
      return (3, typeOffset); // 3 = FloatingPoint
    } else if (dt == DataType.float32) {
      final typeOffset = fb.addTable([1], [FbFieldType.int16]); // 1 = Single
      return (3, typeOffset);
    } else if (dt == DataType.int64) {
      final typeOffset = fb.addTable(
        [64, 1],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset); // 2 = Int
    } else if (dt == DataType.int32) {
      final typeOffset = fb.addTable(
        [32, 1],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    } else if (dt == DataType.int16) {
      final typeOffset = fb.addTable(
        [16, 1],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    } else if (dt == DataType.int8) {
      final typeOffset = fb.addTable(
        [8, 1],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    } else if (dt == DataType.uint64) {
      final typeOffset = fb.addTable(
        [64, 0],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    } else if (dt == DataType.uint32) {
      final typeOffset = fb.addTable(
        [32, 0],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    } else if (dt == DataType.uint16) {
      final typeOffset = fb.addTable(
        [16, 0],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    } else if (dt == DataType.uint8) {
      final typeOffset = fb.addTable(
        [8, 0],
        [FbFieldType.int32, FbFieldType.boolean],
      );
      return (2, typeOffset);
    }
    throw UnsupportedError('Unsupported Arrow type for column ${col.name}');
  }

  (Uint8List, Uint8List) _buildRecordBatchFlatBufferAndBody(
    DataFrame batchDf, {
    required Map<int, int> dictIds,
    required Map<int, DataType<Object?>> listItemTypes,
  }) {
    final fb = FlatBufferWriter();
    final (batchOffset, bodyBytes) = _writeRecordBatchTable(
      fb,
      batchDf.columns,
      batchDf.rowCount,
      listItemTypes: listItemTypes,
      dictCols: dictIds.keys.toSet(),
    );

    // Message table: version = 4 (V5), header_type = 3 (RecordBatch)
    final messageOffset = fb.addTable(
      [4, 3, batchOffset, bodyBytes.length],
      [
        FbFieldType.int16,
        FbFieldType.uint8,
        FbFieldType.offset,
        FbFieldType.int64,
      ],
    );
    fb.finish(messageOffset);
    return (fb.toBytes(), bodyBytes);
  }

  (Uint8List, Uint8List) _buildDictionaryBatchFlatBufferAndBody(
    int dictId,
    StringSeries dictSeries, {
    required bool isDelta,
  }) {
    final fb = FlatBufferWriter();
    final (batchOffset, bodyBytes) = _writeRecordBatchTable(fb, [
      dictSeries,
    ], dictSeries.length);

    // DictionaryBatch: id (int64), data (RecordBatch table), isDelta (bool)
    final dictBatchOffset = fb.addTable(
      [dictId, batchOffset, isDelta],
      [FbFieldType.int64, FbFieldType.offset, FbFieldType.boolean],
    );

    // Message table: version = 4 (V5), header_type = 2 (DictionaryBatch)
    final messageOffset = fb.addTable(
      [4, 2, dictBatchOffset, bodyBytes.length],
      [
        FbFieldType.int16,
        FbFieldType.uint8,
        FbFieldType.offset,
        FbFieldType.int64,
      ],
    );
    fb.finish(messageOffset);
    return (fb.toBytes(), bodyBytes);
  }

  (int, Uint8List) _writeRecordBatchTable(
    FlatBufferWriter fb,
    List<Series<Object?>> cols,
    int rowCount, {
    Map<int, DataType<Object?>> listItemTypes = const {},
    Set<int> dictCols = const {},
  }) {
    final bodyBuilder = BytesBuilder(copy: false);
    var currentBodyOffset = 0;

    final nodes = <(int, int)>[];
    final buffers = <(int, int)>[];

    void addBuffer(Uint8List rawBuf) {
      if (rawBuf.isEmpty) {
        buffers.add((currentBodyOffset, 0));
        return;
      }

      final Uint8List payload;
      if (compression == ArrowCompression.lz4Frame ||
          compression == ArrowCompression.zstd) {
        final compressed = compression == ArrowCompression.lz4Frame
            ? lz4FrameCompress(rawBuf)
            : zstdCompress(rawBuf);
        if (compressed.length < rawBuf.length) {
          payload = Uint8List(8 + compressed.length);
          writeInt64LE(ByteData.sublistView(payload, 0, 8), 0, rawBuf.length);
          payload.setRange(8, payload.length, compressed);
        } else {
          payload = Uint8List(8 + rawBuf.length);
          writeInt64LE(ByteData.sublistView(payload, 0, 8), 0, -1);
          payload.setRange(8, payload.length, rawBuf);
        }
      } else {
        payload = rawBuf;
      }

      final len = payload.length;
      buffers.add((currentBodyOffset, len));
      bodyBuilder.add(payload);
      final pad = (8 - (len % 8)) % 8;
      if (pad > 0) {
        bodyBuilder.add(Uint8List(pad));
      }
      currentBodyOffset += len + pad;
    }

    void appendColumn(
      Series<Object?> col, {
      bool isDict = false,
      DataType<Object?>? listItemType,
    }) {
      nodes.add((col.length, col.nullCount));

      // 1. Validity buffer (Buffer 0)
      final colMask = col.mask;
      if (col.nullCount > 0 && colMask != null) {
        final maskBytes = (col.length + 7) ~/ 8;
        addBuffer(Uint8List.sublistView(colMask.bytes, 0, maskBytes));
      } else {
        addBuffer(Uint8List(0));
      }

      // 2. Data buffers
      if (isDict && col is CategoricalSeries) {
        addBuffer(Uint8List.sublistView(col.codes));
      } else if (col is StructSeries) {
        // Arrow Struct layout has only the validity buffer (emitted above),
        // followed recursively by each child field array.
        for (final child in col.fields) {
          appendColumn(child);
        }
      } else if (listItemType != null) {
        final offsets = Int32List(col.length + 1);
        final flatItems = <Object?>[];
        for (var i = 0; i < col.length; i++) {
          offsets[i] = flatItems.length;
          final v = col[i];
          if (v is Iterable<Object?>) {
            flatItems.addAll(v);
          }
        }
        offsets[col.length] = flatItems.length;
        addBuffer(Uint8List.sublistView(offsets));
        final childSeries = Series<Object?>.fromList(
          'item',
          flatItems,
          type: listItemType,
        );
        appendColumn(childSeries);
      } else if (col is StringSeries) {
        final offsetsBytes = Uint8List.sublistView(col.offsets);
        addBuffer(offsetsBytes);
        final usedBytes = col.offsets[col.length];
        addBuffer(Uint8List.sublistView(col.bytes, 0, usedBytes));
      } else if (col.type == DataType.string) {
        final strSeries = StringSeries.fromList(col.name, [
          for (var i = 0; i < col.length; i++) col[i] as String?,
        ]);
        addBuffer(Uint8List.sublistView(strSeries.offsets));
        addBuffer(strSeries.bytes);
      } else if (col is BoolSeries) {
        final byteCount = (col.length + 7) ~/ 8;
        final boolBuf = Uint8List(byteCount);
        for (var i = 0; i < col.length; i++) {
          if (col.data[i]) {
            boolBuf[i >> 3] |= 1 << (i & 7);
          }
        }
        addBuffer(boolBuf);
      } else if (col.type == DataType.boolean) {
        final byteCount = (col.length + 7) ~/ 8;
        final boolBuf = Uint8List(byteCount);
        for (var i = 0; i < col.length; i++) {
          if (col[i] == true) {
            boolBuf[i >> 3] |= 1 << (i & 7);
          }
        }
        addBuffer(boolBuf);
      } else if (col is DateTimeSeries) {
        final buf = Uint8List(col.length * 8);
        final bd = ByteData.sublistView(buf);
        for (var i = 0; i < col.length; i++) {
          writeInt64LE(bd, i * 8, col.microseconds[i]);
        }
        addBuffer(buf);
      } else if (col.type == DataType.dateTime) {
        final buf = Uint8List(col.length * 8);
        final bd = ByteData.sublistView(buf);
        for (var i = 0; i < col.length; i++) {
          final v = col[i] as DateTime?;
          writeInt64LE(bd, i * 8, v?.toUtc().microsecondsSinceEpoch ?? 0);
        }
        addBuffer(buf);
      } else if (col is DurationSeries) {
        final buf = Uint8List(col.length * 8);
        final bd = ByteData.sublistView(buf);
        for (var i = 0; i < col.length; i++) {
          writeInt64LE(bd, i * 8, col.microseconds[i]);
        }
        addBuffer(buf);
      } else if (col.type == DataType.duration) {
        final buf = Uint8List(col.length * 8);
        final bd = ByteData.sublistView(buf);
        for (var i = 0; i < col.length; i++) {
          final v = col[i] as Duration?;
          writeInt64LE(bd, i * 8, v?.inMicroseconds ?? 0);
        }
        addBuffer(buf);
      } else if (col.type == DataType.numeric) {
        final f64 = Float64List(col.length);
        for (var i = 0; i < col.length; i++) {
          final v = col[i];
          if (v is num) f64[i] = v.toDouble();
        }
        addBuffer(Uint8List.sublistView(f64));
      } else if (col is TypedSeries && col.data is TypedData) {
        final td = col.data as TypedData;
        addBuffer(Uint8List.sublistView(td));
      } else if (col.type == DataType.int64) {
        final buf = Uint8List(col.length * 8);
        final bd = ByteData.sublistView(buf);
        for (var i = 0; i < col.length; i++) {
          final v = col[i] as int? ?? 0;
          writeInt64LE(bd, i * 8, v);
        }
        addBuffer(buf);
      } else if (col.type == DataType.uint64) {
        final buf = Uint8List(col.length * 8);
        final bd = ByteData.sublistView(buf);
        for (var i = 0; i < col.length; i++) {
          final v = col[i] as int? ?? 0;
          writeUint64LE(bd, i * 8, v);
        }
        addBuffer(buf);
      } else {
        final td = col.type.newList(col.length);
        for (var i = 0; i < col.length; i++) {
          final v = col[i];
          if (v != null) td[i] = v;
        }
        addBuffer(Uint8List.sublistView(td as TypedData));
      }
    }

    for (var c = 0; c < cols.length; c++) {
      appendColumn(
        cols[c],
        isDict: dictCols.contains(c),
        listItemType: listItemTypes[c],
      );
    }

    final bodyBytes = bodyBuilder.toBytes();

    final nodesVecOffset = fb.addStructVector(nodes, (node, writer) {
      final (length, nullCount) = node;
      writer.putInt64(nullCount);
      writer.putInt64(length);
    }, 16);

    final buffersVecOffset = fb.addStructVector(buffers, (b, writer) {
      final (offset, length) = b;
      writer.putInt64(length);
      writer.putInt64(offset);
    }, 16);

    int? compressionOffset;
    if (compression == ArrowCompression.lz4Frame) {
      compressionOffset = fb.addTable(
        [0, 0], // codec: LZ4_FRAME (0), method: BUFFER (0)
        [FbFieldType.uint8, FbFieldType.uint8],
      );
    } else if (compression == ArrowCompression.zstd) {
      compressionOffset = fb.addTable(
        [1, 0], // codec: ZSTD (1), method: BUFFER (0)
        [FbFieldType.uint8, FbFieldType.uint8],
      );
    }

    final batchOffset = fb.addTable(
      [rowCount, nodesVecOffset, buffersVecOffset, compressionOffset],
      [
        FbFieldType.int64,
        FbFieldType.offset,
        FbFieldType.offset,
        FbFieldType.offset,
      ],
    );

    return (batchOffset, bodyBytes);
  }

  Uint8List _buildFooterFlatBuffer(
    DataFrame schemaDf, {
    required Map<int, int> dictIds,
    required Map<int, DataType<Object?>> listItemTypes,
    required List<_ArrowBlockRecord> dictionaries,
    required List<_ArrowBlockRecord> recordBatches,
  }) {
    final fb = FlatBufferWriter();
    final schemaOffset = _writeSchemaTable(
      fb,
      schemaDf,
      dictIds: dictIds,
      listItemTypes: listItemTypes,
    );

    void writeBlock(_ArrowBlockRecord b, FlatBufferWriter writer) {
      writer.putInt64(b.bodyLength);
      writer.putUint32(0); // 4-byte padding
      writer.putInt32(b.metaDataLength);
      writer.putInt64(b.offset);
    }

    final dictsVec = fb.addStructVector(dictionaries, writeBlock, 24);
    final batchesVec = fb.addStructVector(recordBatches, writeBlock, 24);

    final footerOffset = fb.addTable(
      [4, schemaOffset, dictsVec, batchesVec],
      [
        FbFieldType.int16,
        FbFieldType.offset,
        FbFieldType.offset,
        FbFieldType.offset,
      ],
    );
    fb.finish(footerOffset);
    return fb.toBytes();
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _startsWith(List<String> full, List<String> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (full[i] != prefix[i]) return false;
    }
    return true;
  }
}

class _ArrowIpcReader {
  new(this.bytes);

  final Uint8List bytes;
  int _cursor = 0;

  DataFrame read() {
    if (_isArrowFile()) {
      return _readFile();
    }
    return _readStream();
  }

  bool _isArrowFile() {
    if (bytes.length < _arrowFileHeaderMagic.length) return false;
    for (var i = 0; i < _arrowFileHeaderMagic.length; i++) {
      if (bytes[i] != _arrowFileHeaderMagic[i]) return false;
    }
    return true;
  }

  DataFrame _readFile() {
    const minFileLen = 8 + 4 + 6;
    if (bytes.length < minFileLen) {
      throw const FormatException('Truncated Arrow IPC file.');
    }
    final trailStart = bytes.length - _arrowFileFooterMagic.length;
    for (var i = 0; i < _arrowFileFooterMagic.length; i++) {
      if (bytes[trailStart + i] != _arrowFileFooterMagic[i]) {
        throw const FormatException(
          'Missing trailing ARROW1 magic in IPC file.',
        );
      }
    }

    final footerLenPos = trailStart - 4;
    final footerLength = ByteData.sublistView(
      bytes,
      footerLenPos,
      trailStart,
    ).getInt32(0, Endian.little);
    final footerStart = footerLenPos - footerLength;
    if (footerLength <= 0 || footerStart < 8) {
      throw FormatException(
        'Invalid Arrow IPC file footer length ($footerLength).',
      );
    }

    final footerBytes = Uint8List.sublistView(bytes, footerStart, footerLenPos);
    final footerReader = FlatBufferReader(footerBytes);
    final footerTable = footerReader.rootTableOffset;

    final schemaPos = footerReader.readTableOffset(footerTable, 1);
    if (schemaPos == null) {
      throw const FormatException('Arrow IPC file footer missing Schema.');
    }
    final schemaFields = _readSchema(footerReader, schemaPos);

    final dictFieldsById = <int, _ArrowFieldDesc>{};
    for (final f in schemaFields) {
      if (f.dictionaryId != null) {
        dictFieldsById[f.dictionaryId!] = _ArrowFieldDesc(
          name: f.name,
          nullable: f.nullable,
          typeCode: f.dictionaryValueTypeCode,
        );
      }
    }

    final dictionaries = <int, StringSeries>{};
    final dictBlocks = _readBlockVector(
      footerReader,
      footerTable,
      2,
      footerStart,
    );
    for (final block in dictBlocks) {
      final (fbBytes, rootTable, headerType, headerOffset, bodyBytes) =
          _readBlockMessage(block);
      if (headerType != 2 || headerOffset == null) {
        throw FormatException(
          'Expected DictionaryBatch in file dictionary block (got $headerType).',
        );
      }
      _applyDictionaryBatch(
        fbBytes,
        headerOffset,
        bodyBytes,
        dictFieldsById,
        dictionaries,
      );
    }

    final batchBlocks = _readBlockVector(
      footerReader,
      footerTable,
      3,
      footerStart,
    );
    final batches = <DataFrame>[];
    for (final block in batchBlocks) {
      final (fbBytes, rootTable, headerType, headerOffset, bodyBytes) =
          _readBlockMessage(block);
      if (headerType != 3 || headerOffset == null) {
        throw FormatException(
          'Expected RecordBatch in file batch block (got $headerType).',
        );
      }
      batches.add(
        _readRecordBatch(
          fbBytes,
          headerOffset,
          schemaFields,
          bodyBytes,
          dictionaries,
        ),
      );
    }

    return _assembleBatches(schemaFields, batches);
  }

  List<_ArrowBlockRecord> _readBlockVector(
    FlatBufferReader reader,
    int tablePos,
    int fieldIndex,
    int maxOffset,
  ) {
    final vecOffset = reader.readVectorOffset(tablePos, fieldIndex);
    if (vecOffset == null) return const [];
    final count = reader.vectorLength(vecOffset);
    final blocksStart = vecOffset + 4;
    if (blocksStart + count * 24 > reader.bytes.length) {
      throw const FormatException(
        'Arrow IPC Footer Block vector out of bounds.',
      );
    }
    final blocks = <_ArrowBlockRecord>[];
    for (var i = 0; i < count; i++) {
      final bd = ByteData.sublistView(
        reader.bytes,
        blocksStart + i * 24,
        blocksStart + (i + 1) * 24,
      );
      final offset = readInt64LE(bd, 0);
      final metaLength = bd.getInt32(8, Endian.little);
      final bodyLength = readInt64LE(bd, 16);
      if (offset < 8 ||
          metaLength < 8 ||
          bodyLength < 0 ||
          offset + metaLength + bodyLength > maxOffset) {
        throw const FormatException('Arrow IPC Footer Block bounds invalid.');
      }
      blocks.add(
        _ArrowBlockRecord(
          offset: offset,
          metaDataLength: metaLength,
          bodyLength: bodyLength,
        ),
      );
    }
    return blocks;
  }

  (Uint8List, int, int?, int?, Uint8List) _readBlockMessage(
    _ArrowBlockRecord block,
  ) {
    final headerView = ByteData.sublistView(
      bytes,
      block.offset,
      block.offset + 8,
    );
    final cont = headerView.getUint32(0, Endian.little);
    final metaLen = headerView.getInt32(4, Endian.little);
    if (cont != 0xFFFFFFFF ||
        metaLen <= 0 ||
        8 + metaLen > block.metaDataLength) {
      throw const FormatException(
        'Invalid encapsulated message in Arrow block.',
      );
    }
    final fbBytes = Uint8List.sublistView(
      bytes,
      block.offset + 8,
      block.offset + 8 + metaLen,
    );
    final reader = FlatBufferReader(fbBytes);
    final rootTable = reader.rootTableOffset;
    final headerType = reader.readUint8(rootTable, 1);
    final headerOffset = reader.readTableOffset(rootTable, 2);
    final bodyOffset = block.offset + block.metaDataLength;
    final bodyBytes = block.bodyLength > 0
        ? Uint8List.sublistView(
            bytes,
            bodyOffset,
            bodyOffset + block.bodyLength,
          )
        : Uint8List(0);
    return (fbBytes, rootTable, headerType, headerOffset, bodyBytes);
  }

  DataFrame _readStream() {
    List<_ArrowFieldDesc>? schemaFields;
    final dictFieldsById = <int, _ArrowFieldDesc>{};
    final dictionaries = <int, StringSeries>{};
    final batches = <DataFrame>[];
    var sawEos = false;

    while (_cursor + 8 <= bytes.length) {
      final headerView = ByteData.sublistView(bytes, _cursor, _cursor + 8);
      final cont = headerView.getUint32(0, Endian.little);
      final metaLength = headerView.getInt32(4, Endian.little);

      if (cont != 0xFFFFFFFF) {
        throw const FormatException(
          'Invalid Arrow IPC stream: missing continuation',
        );
      }

      if (metaLength == 0) {
        _cursor += 8;
        sawEos = true;
        break;
      }

      _cursor += 8;
      if (metaLength < 0 || _cursor + metaLength > bytes.length) {
        throw const FormatException('Arrow IPC stream message truncated');
      }

      final fbBytes = Uint8List.sublistView(
        bytes,
        _cursor,
        _cursor + metaLength,
      );
      _cursor += metaLength;

      final reader = FlatBufferReader(fbBytes);
      final rootTable = reader.rootTableOffset;

      final headerType = reader.readUint8(rootTable, 1);
      final headerOffset = reader.readTableOffset(rootTable, 2);

      if (headerType == 1) {
        if (headerOffset != null) {
          final parsed = _readSchema(reader, headerOffset);
          schemaFields = parsed;
          for (final f in parsed) {
            if (f.dictionaryId != null) {
              dictFieldsById[f.dictionaryId!] = _ArrowFieldDesc(
                name: f.name,
                nullable: f.nullable,
                typeCode: f.dictionaryValueTypeCode,
              );
            }
          }
        }
      } else if (headerType == 2 || headerType == 3) {
        if (schemaFields == null) {
          throw const FormatException(
            'Batch message found before Schema in Arrow IPC stream',
          );
        }

        final bodyLength = reader.readInt64(rootTable, 3) ?? 0;
        if (bodyLength < 0 || _cursor + bodyLength > bytes.length) {
          throw FormatException(
            'Invalid bodyLength ($bodyLength) in Arrow IPC stream at offset $_cursor (stream length: ${bytes.length})',
          );
        }
        final bodyBytes = bodyLength > 0
            ? Uint8List.sublistView(bytes, _cursor, _cursor + bodyLength)
            : Uint8List(0);
        _cursor += bodyLength;
        final bodyPadding = (8 - (bodyLength % 8)) % 8;
        if (_cursor + bodyPadding > bytes.length) {
          throw const FormatException(
            'Truncated padding after record batch body in Arrow IPC stream',
          );
        }
        _cursor += bodyPadding;

        if (headerOffset != null) {
          if (headerType == 2) {
            _applyDictionaryBatch(
              fbBytes,
              headerOffset,
              bodyBytes,
              dictFieldsById,
              dictionaries,
            );
          } else {
            batches.add(
              _readRecordBatch(
                fbBytes,
                headerOffset,
                schemaFields,
                bodyBytes,
                dictionaries,
              ),
            );
          }
        }
      }
    }

    if (!sawEos && _cursor < bytes.length) {
      throw const FormatException('Truncated Arrow IPC stream');
    }

    return _assembleBatches(schemaFields, batches);
  }

  DataFrame _assembleBatches(
    List<_ArrowFieldDesc>? schemaFields,
    List<DataFrame> batches,
  ) {
    if (batches.length == 1) {
      return batches.first;
    } else if (batches.length > 1 && schemaFields != null) {
      final columns = <Series<Object?>>[];
      for (var i = 0; i < schemaFields.length; i++) {
        final field = schemaFields[i];
        final colBatches = [for (final b in batches) b.columns[i]];
        columns.add(_concatSeries(field, colBatches));
      }
      return DataFrame(columns);
    }

    if (schemaFields != null) {
      return DataFrame([for (final f in schemaFields) _createEmptySeries(f)]);
    }

    return DataFrame([]);
  }

  void _applyDictionaryBatch(
    Uint8List fbBytes,
    int dictBatchPos,
    Uint8List bodyBytes,
    Map<int, _ArrowFieldDesc> dictFieldsById,
    Map<int, StringSeries> dictionaries,
  ) {
    final reader = FlatBufferReader(fbBytes);
    final dictId = reader.readInt64(dictBatchPos, 0) ?? 0;
    final dataBatchPos = reader.readTableOffset(dictBatchPos, 1);
    final isDelta = (reader.readUint8(dictBatchPos, 2) ?? 0) != 0;
    if (dataBatchPos == null) {
      throw const FormatException('DictionaryBatch missing data RecordBatch.');
    }

    final valField =
        dictFieldsById[dictId] ??
        _ArrowFieldDesc(name: 'dict_$dictId', nullable: true, typeCode: 5);
    final df = _readRecordBatch(
      fbBytes,
      dataBatchPos,
      [valField],
      bodyBytes,
      dictionaries,
    );
    final series = df.columns.first;
    if (series is! StringSeries) {
      throw UnsupportedError(
        'DictionaryBatch for id=$dictId expected Utf8 values.',
      );
    }
    if (isDelta && dictionaries.containsKey(dictId)) {
      dictionaries[dictId] =
          dictionaries[dictId]!.concat(series) as StringSeries;
    } else {
      dictionaries[dictId] = series;
    }
  }

  Series<Object?> _createEmptySeries(_ArrowFieldDesc field) {
    if (field.dictionaryId != null) {
      return CategoricalSeries(
        name: field.name,
        categories: const [],
        codes: Uint32List(0),
        ordered: field.isOrderedDictionary,
      );
    }
    final name = field.name;
    switch (field.typeCode) {
      case 5:
        return StringSeries(
          name: name,
          bytes: Uint8List(0),
          offsets: Uint32List(1),
        );
      case 6:
        return BoolSeries(name: name, data: const []);
      case 1200:
        return ObjectSeries<List<Object?>>(
          name: name,
          data: const [],
          type: DataType.fromType<List<Object?>>(),
        );
      case 1300:
        return StructSeries(
          name: name,
          fields: [
            for (final child in field.children) _createEmptySeries(child),
          ],
        );
      case 800:
      case 801:
      case 1000:
      case 1001:
      case 1002:
      case 1003:
        return DateTimeSeries(
          name: name,
          microseconds: DataType.int64.emptyList(0),
        );
      case 1800:
      case 1801:
      case 1802:
      case 1803:
        return DurationSeries(
          name: name,
          microseconds: DataType.int64.emptyList(0),
        );
      case 300:
      case 302:
        return TypedSeries<double>(
          name: name,
          data: Float64List(0),
          type: DataType.float64,
        );
      case 301:
        return TypedSeries<double>(
          name: name,
          data: Float32List(0),
          type: DataType.float32,
        );
      case 264:
        return TypedSeries<int>(
          name: name,
          data: DataType.int64.emptyList(0),
          type: DataType.int64,
        );
      case 232:
        return TypedSeries<int>(
          name: name,
          data: Int32List(0),
          type: DataType.int32,
        );
      case 216:
        return TypedSeries<int>(
          name: name,
          data: Int16List(0),
          type: DataType.int16,
        );
      case 208:
        return TypedSeries<int>(
          name: name,
          data: Int8List(0),
          type: DataType.int8,
        );
      case 164:
        return TypedSeries<int>(
          name: name,
          data: DataType.uint64.emptyList(0),
          type: DataType.uint64,
        );
      case 132:
        return TypedSeries<int>(
          name: name,
          data: Uint32List(0),
          type: DataType.uint32,
        );
      case 116:
        return TypedSeries<int>(
          name: name,
          data: Uint16List(0),
          type: DataType.uint16,
        );
      case 108:
        return TypedSeries<int>(
          name: name,
          data: Uint8List(0),
          type: DataType.uint8,
        );
      default:
        // coverage:ignore-start
        throw UnsupportedError('Unsupported type code: ${field.typeCode}');
      // coverage:ignore-end
    }
  }

  List<_ArrowFieldDesc> _readSchema(FlatBufferReader reader, int schemaPos) {
    final fieldsVec = reader.readVectorOffset(schemaPos, 1);
    if (fieldsVec == null) return [];

    final count = reader.vectorLength(fieldsVec);
    final fields = <_ArrowFieldDesc>[];
    for (var i = 0; i < count; i++) {
      fields.add(_readFieldDesc(reader, reader.vectorTableAt(fieldsVec, i)));
    }
    return fields;
  }

  _ArrowFieldDesc _readFieldDesc(FlatBufferReader reader, int fieldPos) {
    final name = reader.readString(fieldPos, 0) ?? '';
    final nullable = (reader.readUint8(fieldPos, 1) ?? 1) == 1;
    final typeType = reader.readUint8(fieldPos, 2) ?? 0;
    final typePos = reader.readTableOffset(fieldPos, 3);
    final dictPos = reader.readTableOffset(fieldPos, 4);
    final childrenVec = reader.readVectorOffset(fieldPos, 5);
    final childCount = childrenVec != null
        ? reader.vectorLength(childrenVec)
        : 0;

    if (dictPos != null) {
      if (typeType != 5) {
        throw UnsupportedError(
          'Only Utf8 dictionary-encoded fields are supported (field: "$name", typeType: $typeType).',
        );
      }
      final dictId = reader.readInt64(dictPos, 0) ?? 0;
      final indexTypePos = reader.readTableOffset(dictPos, 1);
      final isOrdered = (reader.readUint8(dictPos, 2) ?? 0) != 0;
      final indexTypeCode = indexTypePos != null
          ? _readIntTypeCode(reader, indexTypePos, name)
          : 232; // Arrow spec defaults omitted indexType to Int32 signed
      if (childCount > 0) {
        throw UnsupportedError(
          'Nested dictionary-encoded Arrow fields are not supported (field: "$name").',
        );
      }
      return _ArrowFieldDesc(
        name: name,
        nullable: nullable,
        typeCode: indexTypeCode,
        dictionaryId: dictId,
        isOrderedDictionary: isOrdered,
        dictionaryValueTypeCode: 5,
      );
    }

    if (typeType == 12) {
      if (childCount != 1) {
        throw FormatException(
          'Arrow List field "$name" must have exactly 1 child field (found $childCount).',
        );
      }
      final childField = _readFieldDesc(
        reader,
        reader.vectorTableAt(childrenVec!, 0),
      );
      return _ArrowFieldDesc(
        name: name,
        nullable: nullable,
        typeCode: 1200,
        children: [childField],
      );
    }

    if (typeType == 13) {
      final children = <_ArrowFieldDesc>[
        for (var i = 0; i < childCount; i++)
          _readFieldDesc(reader, reader.vectorTableAt(childrenVec!, i)),
      ];
      return _ArrowFieldDesc(
        name: name,
        nullable: nullable,
        typeCode: 1300,
        children: children,
      );
    }

    if (childCount > 0) {
      throw UnsupportedError(
        'Nested Arrow fields (typeType: $typeType, with children) are currently not supported (field: "$name").',
      );
    }

    final int typeCode;
    if (typeType == 5) {
      typeCode = 5; // Utf8
    } else if (typeType == 6) {
      typeCode = 6; // Bool
    } else if (typeType == 3 && typePos != null) {
      final prec = reader.readInt16(typePos, 0) ?? 2;
      if (prec == 0) {
        typeCode = 300; // Half (float16)
      } else if (prec == 1) {
        typeCode = 301;
      } else if (prec == 2) {
        typeCode = 302;
      } else {
        throw UnsupportedError(
          'Unsupported floating-point precision ($prec) in field "$name".',
        );
      }
    } else if (typeType == 2 && typePos != null) {
      typeCode = _readIntTypeCode(reader, typePos, name);
    } else if (typeType == 8 && typePos != null) {
      final unit = reader.readInt16(typePos, 0) ?? 0;
      if (unit != 0 && unit != 1) {
        throw UnsupportedError(
          'Unsupported Arrow Date unit ($unit) in "$name".',
        );
      }
      typeCode = 800 + unit;
    } else if (typeType == 10 && typePos != null) {
      final unit = reader.readInt16(typePos, 0) ?? 0;
      if (unit < 0 || unit > 3) {
        throw UnsupportedError(
          'Unsupported Arrow Timestamp unit ($unit) in "$name".',
        );
      }
      typeCode = 1000 + unit;
    } else if (typeType == 18 && typePos != null) {
      final unit = reader.readInt16(typePos, 0) ?? 0;
      if (unit < 0 || unit > 3) {
        throw UnsupportedError(
          'Unsupported Arrow Duration unit ($unit) in "$name".',
        );
      }
      typeCode = 1800 + unit;
    } else {
      throw UnsupportedError(
        'Unsupported Arrow field type (typeType: $typeType) in field "$name".',
      );
    }

    return _ArrowFieldDesc(name: name, nullable: nullable, typeCode: typeCode);
  }

  int _readIntTypeCode(FlatBufferReader reader, int typePos, String name) {
    final bitWidth = reader.readInt32(typePos, 0) ?? 32;
    if (bitWidth != 8 && bitWidth != 16 && bitWidth != 32 && bitWidth != 64) {
      throw UnsupportedError(
        'Unsupported integer bit-width ($bitWidth) in field "$name".',
      );
    }
    final isSigned = (reader.readUint8(typePos, 1) ?? 1) == 1;
    return (isSigned ? 200 : 100) + bitWidth;
  }

  DataFrame _readRecordBatch(
    Uint8List fbBytes,
    int batchPos,
    List<_ArrowFieldDesc> fields,
    Uint8List body,
    Map<int, StringSeries> dictionaries,
  ) {
    final reader = FlatBufferReader(fbBytes);
    final compressionPos = reader.readTableOffset(batchPos, 3);
    int? compressionCodec;
    if (compressionPos != null) {
      final codec = reader.readUint8(compressionPos, 0) ?? 0;
      final method = reader.readUint8(compressionPos, 1) ?? 0;
      if ((codec != 0 && codec != 1) || method != 0) {
        throw UnsupportedError(
          'Unsupported Arrow IPC compression (codec: $codec, method: $method).',
        );
      }
      compressionCodec = codec;
    }

    final nodesVec = reader.readVectorOffset(batchPos, 1);
    final buffersVec = reader.readVectorOffset(batchPos, 2);

    if (nodesVec == null || buffersVec == null) {
      return DataFrame([]);
    }

    final nodeCount = reader.vectorLength(nodesVec);
    final bufferCount = reader.vectorLength(buffersVec);

    Uint8List readBufferPayload(int index) {
      if (index >= bufferCount) {
        throw const FormatException(
          'Arrow IPC RecordBatch buffer descriptor index out of bounds.',
        );
      }
      final descOff = buffersVec + 4 + index * 16;
      if (descOff + 16 > fbBytes.length) {
        throw const FormatException(
          'Arrow IPC RecordBatch buffer descriptor exceeds metadata bounds.',
        );
      }
      final data = ByteData.sublistView(fbBytes, descOff, descOff + 16);
      final bOffset = readInt64LE(data, 0);
      final bLength = readInt64LE(data, 8);
      if (bLength == 0) {
        return Uint8List(0);
      }
      if (bOffset < 0 || bLength < 0 || bOffset + bLength > body.length) {
        throw const FormatException(
          'Buffer bounds exceed Arrow IPC body length',
        );
      }

      final slice = Uint8List.sublistView(body, bOffset, bOffset + bLength);
      if (compressionCodec == null) {
        return slice;
      }

      if (slice.length < 8) {
        throw const FormatException(
          'Compressed Arrow buffer header truncated (< 8 bytes).',
        );
      }
      final uncompressedLen = readInt64LE(ByteData.sublistView(slice, 0, 8), 0);
      final payload = Uint8List.sublistView(slice, 8);
      if (uncompressedLen == -1) {
        return payload;
      }
      final decompressed = compressionCodec == 0
          ? lz4FrameDecompress(payload)
          : zstdDecompress(payload);
      if (decompressed.length != uncompressedLen) {
        throw FormatException(
          'Decompressed Arrow buffer length (${decompressed.length}) does not match expected ($uncompressedLen).',
        );
      }
      return decompressed;
    }

    var nodeIdx = 0;
    var bufferIdx = 0;

    Series<Object?> readColumn(_ArrowFieldDesc field) {
      if (nodeIdx >= nodeCount) {
        throw FormatException(
          'Arrow IPC RecordBatch nodeCount ($nodeCount) exceeded while reading field "${field.name}".',
        );
      }
      final nodeOffset = nodesVec + 4 + nodeIdx * 16;
      nodeIdx++;
      if (nodeOffset + 16 > fbBytes.length) {
        throw const FormatException(
          'Arrow IPC RecordBatch FieldNode exceeds metadata bounds.',
        );
      }
      final nodeData = ByteData.sublistView(
        fbBytes,
        nodeOffset,
        nodeOffset + 16,
      );
      final colLength = readInt64LE(nodeData, 0);
      final nullCount = readInt64LE(nodeData, 8);
      if (colLength < 0 || nullCount < -1 || nullCount > colLength) {
        throw FormatException(
          'Invalid Arrow IPC FieldNode (length: $colLength, nullCount: $nullCount) in field "${field.name}".',
        );
      }

      // Buffer 0: Validity
      final vBuf = readBufferPayload(bufferIdx++);
      ValidityMask? mask;
      if (nullCount != 0 && vBuf.isNotEmpty && colLength > 0) {
        mask = ValidityMask.fromBytes(
          colLength,
          vBuf,
          nullCount: nullCount > 0 ? nullCount : null,
        );
        if (!mask.hasNulls) mask = null;
      }

      if (field.dictionaryId != null) {
        final dictSeries = dictionaries[field.dictionaryId!];
        if (dictSeries == null) {
          throw FormatException(
            'Missing DictionaryBatch for dictionary id ${field.dictionaryId} (field: "${field.name}").',
          );
        }
        final dBuf = readBufferPayload(bufferIdx++);
        final elemBytes = _elemBytesForTypeCode(field.typeCode);
        if (colLength > 0 && dBuf.length < colLength * elemBytes) {
          throw const FormatException(
            'Data buffer bounds exceed Arrow IPC body length',
          );
        }
        final codesSeries = _createTypedSeries(
          field.name,
          field.typeCode,
          colLength,
          dBuf,
          0,
          mask,
        );
        final codes = Uint32List(colLength);
        final catLen = dictSeries.length;
        for (var i = 0; i < colLength; i++) {
          if (mask != null && mask.isNull(i)) continue;
          final rawCode = codesSeries[i] as int;
          if (rawCode < 0 || rawCode >= catLen) {
            throw RangeError.index(
              rawCode,
              dictSeries,
              'codes[$i]',
              null,
              catLen,
            );
          }
          codes[i] = rawCode;
        }
        return CategoricalSeries(
          name: field.name,
          categories: [for (var i = 0; i < catLen; i++) dictSeries[i] ?? ''],
          codes: codes,
          mask: mask,
          ordered: field.isOrderedDictionary,
        );
      }

      if (field.typeCode == 1300) {
        // Struct: only the validity buffer (consumed above), followed by
        // each child field in schema order.
        final childCols = <Series<Object?>>[
          for (final child in field.children) readColumn(child),
        ];
        return StructSeries(name: field.name, fields: childCols, mask: mask);
      }

      if (field.typeCode == 1200) {
        // List: Buffer 1 = Int32 offsets, then nested child field recursively
        final offBuf = readBufferPayload(bufferIdx++);
        final childSeries = readColumn(field.children.first);
        final listRows = <List<Object?>?>[];
        if (colLength > 0) {
          final requiredBytes = (colLength + 1) * 4;
          if (offBuf.length < requiredBytes) {
            throw FormatException(
              'List offsets buffer length (${offBuf.length}) is less than required ($requiredBytes).',
            );
          }
          final offView = ByteData.sublistView(offBuf, 0, requiredBytes);
          var prev = offView.getInt32(0, Endian.little);
          if (prev < 0 || prev > childSeries.length) {
            throw FormatException('Invalid List start offset: $prev.');
          }
          for (var i = 0; i < colLength; i++) {
            final next = offView.getInt32((i + 1) * 4, Endian.little);
            if (next < prev || next > childSeries.length) {
              throw FormatException(
                'Invalid List offsets in field "${field.name}" ($next vs prev $prev, childLen ${childSeries.length}).',
              );
            }
            if (mask != null && mask.isNull(i)) {
              listRows.add(null);
            } else {
              listRows.add([for (var j = prev; j < next; j++) childSeries[j]]);
            }
            prev = next;
          }
        }
        return ObjectSeries<List<Object?>>(
          name: field.name,
          data: [for (final r in listRows) r ?? const []],
          mask: mask,
          type: DataType.fromType<List<Object?>>(),
        );
      }

      if (field.typeCode == 5) {
        // String: Buffer 1 = offsets, Buffer 2 = bytes
        final offBuf = readBufferPayload(bufferIdx++);
        final bytesBuf = readBufferPayload(bufferIdx++);

        final requiredOffsets = colLength + 1;
        final Uint32List offsets;
        var baseByte = 0;
        var activeBytesLen = 0;
        if (colLength == 0) {
          offsets = Uint32List(1);
        } else {
          if (offBuf.length < requiredOffsets * 4) {
            throw FormatException(
              'String offsets buffer length (${offBuf.length}) is less than required (${requiredOffsets * 4})',
            );
          }
          final offView = ByteData.sublistView(offBuf, 0, requiredOffsets * 4);
          baseByte = offView.getUint32(0, Endian.little);
          offsets = Uint32List(requiredOffsets);
          var prevOffset = baseByte;
          for (var j = 0; j < requiredOffsets; j++) {
            final rawOff = offView.getUint32(j * 4, Endian.little);
            if (rawOff < prevOffset || rawOff > bytesBuf.length) {
              throw FormatException(
                'Invalid string offsets in field "${field.name}" ($rawOff vs prev $prevOffset, bytesLen ${bytesBuf.length}).',
              );
            }
            offsets[j] = rawOff - baseByte;
            prevOffset = rawOff;
          }
          activeBytesLen = prevOffset - baseByte;
        }
        final strBytes = activeBytesLen == 0
            ? Uint8List(0)
            : Uint8List.fromList(
                Uint8List.sublistView(
                  bytesBuf,
                  baseByte,
                  baseByte + activeBytesLen,
                ),
              );

        return StringSeries(
          name: field.name,
          bytes: strBytes,
          offsets: offsets,
          mask: mask,
        );
      }

      if (field.typeCode == 6) {
        // Bool: Buffer 1 = bitmask
        final bBuf = readBufferPayload(bufferIdx++);
        final boolByteLen = (colLength + 7) ~/ 8;
        if (colLength > 0 && bBuf.length < boolByteLen) {
          throw const FormatException(
            'Bool buffer bounds exceed Arrow IPC body length',
          );
        }
        final boolData = List<bool>.generate(colLength, (idx) {
          final byte = bBuf[idx >> 3];
          return ((byte >> (idx & 7)) & 1) == 1;
        });
        return BoolSeries(name: field.name, data: boolData, mask: mask);
      }

      // Primitive / Temporal / Float16
      final dBuf = readBufferPayload(bufferIdx++);
      final elemBytes = _elemBytesForTypeCode(field.typeCode);
      if (colLength > 0 && dBuf.length < colLength * elemBytes) {
        throw const FormatException(
          'Data buffer bounds exceed Arrow IPC body length',
        );
      }
      return _createTypedSeries(
        field.name,
        field.typeCode,
        colLength,
        dBuf,
        0,
        mask,
      );
    }

    final columns = <Series<Object?>>[
      for (final field in fields) readColumn(field),
    ];
    return DataFrame(columns);
  }

  Series<Object?> _createTypedSeries(
    String name,
    int typeCode,
    int length,
    Uint8List body,
    int offset,
    ValidityMask? mask,
  ) {
    switch (typeCode) {
      case 300:
        final raw = _readUint16Buffer(body, offset, length);
        final out = Float64List(length);
        for (var i = 0; i < length; i++) {
          out[i] = float16ToDouble(raw[i]);
        }
        return TypedSeries<double>(
          name: name,
          data: out,
          mask: mask,
          type: DataType.float64,
        );
      case 302:
        return TypedSeries<double>(
          name: name,
          data: _readFloat64Buffer(body, offset, length),
          mask: mask,
          type: DataType.float64,
        );
      case 301:
        return TypedSeries<double>(
          name: name,
          data: _readFloat32Buffer(body, offset, length),
          mask: mask,
          type: DataType.float32,
        );
      case 800:
        final days = _readInt32Buffer(body, offset, length);
        final micros = DataType.int64.emptyList(length);
        for (var i = 0; i < length; i++) {
          micros[i] = days[i] * Duration.microsecondsPerDay;
        }
        return DateTimeSeries(name: name, microseconds: micros, mask: mask);
      case 801:
        final ms = DataType.int64.emptyList(length);
        final bd = ByteData.sublistView(body, offset, offset + length * 8);
        for (var i = 0; i < length; i++) {
          ms[i] = readInt64LE(bd, i * 8) * 1000;
        }
        return DateTimeSeries(name: name, microseconds: ms, mask: mask);
      case 1000:
      case 1001:
      case 1002:
      case 1003:
        final micros = _readScaledInt64Micros(
          body,
          offset,
          length,
          typeCode - 1000,
        );
        return DateTimeSeries(name: name, microseconds: micros, mask: mask);
      case 1800:
      case 1801:
      case 1802:
      case 1803:
        final micros = _readScaledInt64Micros(
          body,
          offset,
          length,
          typeCode - 1800,
        );
        return DurationSeries(name: name, microseconds: micros, mask: mask);
      case 264:
        final list = DataType.int64.emptyList(length);
        final bd = ByteData.sublistView(body, offset, offset + length * 8);
        for (var i = 0; i < length; i++) {
          list[i] = readInt64LE(bd, i * 8);
        }
        return TypedSeries<int>(
          name: name,
          data: list,
          mask: mask,
          type: DataType.int64,
        );
      case 232:
        return TypedSeries<int>(
          name: name,
          data: _readInt32Buffer(body, offset, length),
          mask: mask,
          type: DataType.int32,
        );
      case 216:
        return TypedSeries<int>(
          name: name,
          data: _readInt16Buffer(body, offset, length),
          mask: mask,
          type: DataType.int16,
        );
      case 208:
        final data = Int8List.fromList(
          Int8List.sublistView(body, offset, offset + length),
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          type: DataType.int8,
        );
      case 164:
        final list = DataType.uint64.emptyList(length);
        final bd = ByteData.sublistView(body, offset, offset + length * 8);
        for (var i = 0; i < length; i++) {
          list[i] = readUint64LE(bd, i * 8);
        }
        return TypedSeries<int>(
          name: name,
          data: list,
          mask: mask,
          type: DataType.uint64,
        );
      case 132:
        return TypedSeries<int>(
          name: name,
          data: _readUint32Buffer(body, offset, length),
          mask: mask,
          type: DataType.uint32,
        );
      case 116:
        return TypedSeries<int>(
          name: name,
          data: _readUint16Buffer(body, offset, length),
          mask: mask,
          type: DataType.uint16,
        );
      case 108:
        final data = Uint8List.fromList(
          Uint8List.sublistView(body, offset, offset + length),
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          type: DataType.uint8,
        );
      default:
        // coverage:ignore-start
        throw UnsupportedError('Unsupported type code: $typeCode');
      // coverage:ignore-end
    }
  }

  static List<int> _readScaledInt64Micros(
    Uint8List body,
    int offset,
    int length,
    int unit,
  ) {
    final micros = DataType.int64.emptyList(length);
    if (length == 0) return micros;
    final bd = ByteData.sublistView(body, offset, offset + length * 8);
    for (var i = 0; i < length; i++) {
      final raw = readInt64LE(bd, i * 8);
      micros[i] = switch (unit) {
        0 => raw * Duration.microsecondsPerSecond,
        1 => raw * 1000,
        2 => raw,
        3 => raw ~/ 1000,
        _ => raw,
      };
    }
    return micros;
  }

  static Float64List _readFloat64Buffer(
    Uint8List body,
    int offset,
    int length,
  ) {
    if (length == 0) return Float64List(0);
    final byteLength = length * 8;
    if ((body.offsetInBytes + offset) % 8 == 0) {
      return Float64List.fromList(
        Float64List.sublistView(body, offset, offset + byteLength),
      );
    }
    final aligned = Uint8List(byteLength);
    aligned.setRange(0, byteLength, body, offset);
    return Float64List.sublistView(aligned);
  }

  static Float32List _readFloat32Buffer(
    Uint8List body,
    int offset,
    int length,
  ) {
    if (length == 0) return Float32List(0);
    final byteLength = length * 4;
    if ((body.offsetInBytes + offset) % 4 == 0) {
      return Float32List.fromList(
        Float32List.sublistView(body, offset, offset + byteLength),
      );
    }
    final aligned = Uint8List(byteLength);
    aligned.setRange(0, byteLength, body, offset);
    return Float32List.sublistView(aligned);
  }

  static Int32List _readInt32Buffer(Uint8List body, int offset, int length) {
    if (length == 0) return Int32List(0);
    final byteLength = length * 4;
    if ((body.offsetInBytes + offset) % 4 == 0) {
      return Int32List.fromList(
        Int32List.sublistView(body, offset, offset + byteLength),
      );
    }
    final aligned = Uint8List(byteLength);
    aligned.setRange(0, byteLength, body, offset);
    return Int32List.sublistView(aligned);
  }

  static Int16List _readInt16Buffer(Uint8List body, int offset, int length) {
    if (length == 0) return Int16List(0);
    final byteLength = length * 2;
    if ((body.offsetInBytes + offset) % 2 == 0) {
      return Int16List.fromList(
        Int16List.sublistView(body, offset, offset + byteLength),
      );
    }
    final aligned = Uint8List(byteLength);
    aligned.setRange(0, byteLength, body, offset);
    return Int16List.sublistView(aligned);
  }

  static Uint32List _readUint32Buffer(Uint8List body, int offset, int length) {
    if (length == 0) return Uint32List(0);
    final byteLength = length * 4;
    if ((body.offsetInBytes + offset) % 4 == 0) {
      return Uint32List.fromList(
        Uint32List.sublistView(body, offset, offset + byteLength),
      );
    }
    final aligned = Uint8List(byteLength);
    aligned.setRange(0, byteLength, body, offset);
    return Uint32List.sublistView(aligned);
  }

  static Uint16List _readUint16Buffer(Uint8List body, int offset, int length) {
    if (length == 0) return Uint16List(0);
    final byteLength = length * 2;
    if ((body.offsetInBytes + offset) % 2 == 0) {
      return Uint16List.fromList(
        Uint16List.sublistView(body, offset, offset + byteLength),
      );
    }
    final aligned = Uint8List(byteLength);
    aligned.setRange(0, byteLength, body, offset);
    return Uint16List.sublistView(aligned);
  }

  static int _elemBytesForTypeCode(int code) => switch (code) {
    302 ||
    264 ||
    164 ||
    801 ||
    1000 ||
    1001 ||
    1002 ||
    1003 ||
    1800 ||
    1801 ||
    1802 ||
    1803 => 8,
    301 || 232 || 132 || 800 => 4,
    300 || 216 || 116 => 2,
    208 || 108 => 1,
    _ => 1,
  };

  Series<Object?> _concatSeries(
    _ArrowFieldDesc field,
    List<Series<Object?>> seriesList,
  ) {
    if (field.dictionaryId != null) {
      return CategoricalSeries.fromList(field.name, [
        for (final s in seriesList)
          for (var i = 0; i < s.length; i++) s[i] as String?,
      ], ordered: field.isOrderedDictionary);
    }

    final name = field.name;
    final typeCode = field.typeCode;
    final totalLength = seriesList.fold<int>(0, (sum, s) => sum + s.length);
    final anyHasNulls = seriesList.any((s) => s.hasNulls);
    ValidityMask? combinedMask;
    if (anyHasNulls) {
      combinedMask = ValidityMask(totalLength);
      var offset = 0;
      for (final s in seriesList) {
        if (s.hasNulls) {
          final mask = s.mask;
          for (var i = 0; i < s.length; i++) {
            if (mask != null ? mask.isNull(i) : s.isNull(i)) {
              combinedMask.setNull(offset + i);
            }
          }
        }
        offset += s.length;
      }
    }

    if (typeCode == 1200) {
      final rows = <List<Object?>>[];
      for (final s in seriesList) {
        for (var i = 0; i < s.length; i++) {
          rows.add((s[i] as List<Object?>?) ?? const []);
        }
      }
      return ObjectSeries<List<Object?>>(
        name: name,
        data: rows,
        mask: combinedMask,
        type: DataType.fromType<List<Object?>>(),
      );
    }

    if (typeCode == 5) {
      var totalBytes = 0;
      for (final s in seriesList) {
        final arrowStr = s as StringSeries;
        totalBytes += arrowStr.offsets[arrowStr.length];
      }
      final combinedBytes = Uint8List(totalBytes);
      final combinedOffsets = Uint32List(totalLength + 1);
      var byteOffset = 0;
      var rowOffset = 0;
      combinedOffsets[0] = 0;

      for (final s in seriesList) {
        final arrowStr = s as StringSeries;
        final sBytes = arrowStr.bytes;
        final sOffsets = arrowStr.offsets;
        final usedBytes = sOffsets[arrowStr.length];
        if (usedBytes > 0) {
          combinedBytes.setRange(byteOffset, byteOffset + usedBytes, sBytes, 0);
        }
        for (var i = 0; i < arrowStr.length; i++) {
          combinedOffsets[rowOffset + i + 1] = byteOffset + sOffsets[i + 1];
        }
        byteOffset += usedBytes;
        rowOffset += arrowStr.length;
      }

      return StringSeries(
        name: name,
        bytes: combinedBytes,
        offsets: combinedOffsets,
        mask: combinedMask,
      );
    } else if (typeCode == 6) {
      final combinedData = List<bool>.filled(totalLength, false);
      var offset = 0;
      for (final s in seriesList) {
        final sBool = s as BoolSeries;
        combinedData.setRange(offset, offset + s.length, sBool.data);
        offset += s.length;
      }
      return BoolSeries(name: name, data: combinedData, mask: combinedMask);
    } else if (typeCode >= 800 && typeCode <= 1003) {
      final combined = DataType.int64.emptyList(totalLength);
      var offset = 0;
      for (final s in seriesList) {
        final micros = (s as DateTimeSeries).microseconds;
        combined.setRange(offset, offset + s.length, micros);
        offset += s.length;
      }
      return DateTimeSeries(
        name: name,
        microseconds: combined,
        mask: combinedMask,
      );
    } else if (typeCode >= 1800 && typeCode <= 1803) {
      final combined = DataType.int64.emptyList(totalLength);
      var offset = 0;
      for (final s in seriesList) {
        final micros = (s as DurationSeries).microseconds;
        combined.setRange(offset, offset + s.length, micros);
        offset += s.length;
      }
      return DurationSeries(
        name: name,
        microseconds: combined,
        mask: combinedMask,
      );
    } else {
      switch (typeCode) {
        case 300:
        case 302:
          final combinedData = Float64List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<double>).data as Float64List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<double>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.float64,
          );
        case 301:
          final combinedData = Float32List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<double>).data as Float32List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<double>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.float32,
          );
        case 264:
          final combinedData = DataType.int64.emptyList(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.int64,
          );
        case 232:
          final combinedData = Int32List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data as Int32List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.int32,
          );
        case 216:
          final combinedData = Int16List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data as Int16List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.int16,
          );
        case 208:
          final combinedData = Int8List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data as Int8List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.int8,
          );
        case 164:
          final combinedData = DataType.uint64.emptyList(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.uint64,
          );
        case 132:
          final combinedData = Uint32List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data as Uint32List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.uint32,
          );
        case 116:
          final combinedData = Uint16List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data as Uint16List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.uint16,
          );
        case 108:
          final combinedData = Uint8List(totalLength);
          var offset = 0;
          for (final s in seriesList) {
            final data = (s as TypedSeries<int>).data as Uint8List;
            combinedData.setRange(offset, offset + s.length, data);
            offset += s.length;
          }
          return TypedSeries<int>(
            name: name,
            data: combinedData,
            mask: combinedMask,
            type: DataType.uint8,
          );
        case 1300:
          final structs = [for (final s in seriesList) s as StructSeries];
          var combined = structs.first;
          for (var i = 1; i < structs.length; i++) {
            combined = combined.concat(structs[i]) as StructSeries;
          }
          return combined;
        default:
          // coverage:ignore-start
          throw UnsupportedError('Unsupported type code: $typeCode');
        // coverage:ignore-end
      }
    }
  }
}

/// Converts an IEEE-754 half-precision (`float16`) 16-bit pattern to [double].
double float16ToDouble(int bits) {
  final sign = (bits & 0x8000) != 0 ? -1.0 : 1.0;
  final exp = (bits >>> 10) & 0x1F;
  final frac = bits & 0x03FF;
  if (exp == 0) {
    if (frac == 0) return sign == -1.0 ? -0.0 : 0.0;
    return sign * frac * (1.0 / (1 << 24));
  }
  if (exp == 0x1F) {
    return frac == 0 ? sign * double.infinity : double.nan;
  }
  final mantissa = 1.0 + frac / 1024.0;
  final scale = exp >= 15
      ? (1 << (exp - 15)).toDouble()
      : 1.0 / (1 << (15 - exp));
  return sign * mantissa * scale;
}

bool _isListSeries(Series<Object?> col) {
  if (col is ObjectSeries<List<Object?>> ||
      col is ObjectSeries<List<int>> ||
      col is ObjectSeries<List<double>> ||
      col is ObjectSeries<List<String>> ||
      col is ObjectSeries<List<bool>>) {
    return true;
  }
  if (col is ObjectSeries) {
    var hasList = false;
    for (var i = 0; i < col.length; i++) {
      final v = col[i];
      if (v == null) continue;
      if (v is! List) return false;
      hasList = true;
    }
    return hasList;
  }
  return false;
}

class _ArrowFieldDesc {
  new({
    required this.name,
    required this.nullable,
    required this.typeCode,
    this.dictionaryId,
    this.isOrderedDictionary = false,
    this.dictionaryValueTypeCode = 5,
    this.children = const [],
  });

  final String name;
  final bool nullable;
  final int typeCode;
  final int? dictionaryId;
  final bool isOrderedDictionary;
  final int dictionaryValueTypeCode;
  final List<_ArrowFieldDesc> children;
}
