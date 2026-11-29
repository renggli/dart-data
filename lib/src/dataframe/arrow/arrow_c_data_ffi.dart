// coverage:ignore-file
// ignore_for_file: non_constant_identifier_names, unreachable_from_main

import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../type/data_type.dart';
import '../arrow_string_series.dart';
import '../bitmask.dart';
import '../categorical_series.dart';
import '../dataframe.dart';
import '../series.dart';
import '../temporal_series.dart';
import 'arrow_ipc.dart' show float16ToDouble;

/// Flag indicating that dictionary values are ordered.
const int arrowFlagDictionaryOrdered = 1;

/// Flag indicating that null values are permitted.
const int arrowFlagNullable = 2;

/// Flag indicating that map keys are sorted.
const int arrowFlagMapKeysSorted = 4;

/// Standard Apache Arrow C Data Interface Schema structure.
///
/// Adheres to the 72-byte ABI layout on 64-bit platforms:
/// - [format]: Pointer to type format string.
/// - [name]: Pointer to field/column name string.
/// - [metadata]: Optional pointer to metadata.
/// - [flags]: Bitfield flags ([arrowFlagNullable], etc.).
/// - [n_children]: Number of child schemas.
/// - [children]: Pointer array of child [ArrowSchema] pointers.
/// - [dictionary]: Optional pointer to dictionary [ArrowSchema].
/// - [release]: Release callback function pointer.
/// - [private_data]: Producer-specific opaque data pointer.
final class ArrowSchema extends ffi.Struct {
  /// Type format string (e.g., `"+s"`, `"g"`, `"i"`, `"u"`, `"b"`).
  external ffi.Pointer<Utf8> format;

  /// Field or column name.
  external ffi.Pointer<Utf8> name;

  /// Optional metadata string.
  external ffi.Pointer<ffi.Char> metadata;

  /// Flags describing the type.
  @ffi.Int64()
  external int flags;

  /// Number of children schemas.
  @ffi.Int64()
  external int n_children;

  /// Array of child [ArrowSchema] pointers.
  external ffi.Pointer<ffi.Pointer<ArrowSchema>> children;

  /// Optional dictionary schema pointer for dictionary-encoded types.
  external ffi.Pointer<ArrowSchema> dictionary;

  /// Release callback. Set to `nullptr` once released.
  external ffi.Pointer<
    ffi.NativeFunction<ffi.Void Function(ffi.Pointer<ArrowSchema>)>
  >
  release;

  /// Producer-specific opaque data.
  external ffi.Pointer<ffi.Void> private_data;
}

/// Standard Apache Arrow C Data Interface Array structure.
///
/// Adheres to the 80-byte ABI layout on 64-bit platforms:
/// - [length]: Logical count of elements.
/// - [null_count]: Number of null elements.
/// - [offset]: Relative offset into buffers.
/// - [n_buffers]: Count of data buffer pointers.
/// - [n_children]: Count of child [ArrowArray] pointers.
/// - [buffers]: Pointer array of buffer addresses.
/// - [children]: Pointer array of child [ArrowArray] pointers.
/// - [dictionary]: Optional dictionary array pointer.
/// - [release]: Release callback function pointer.
/// - [private_data]: Producer-specific opaque data pointer.
final class ArrowArray extends ffi.Struct {
  /// Number of elements in the array.
  @ffi.Int64()
  external int length;

  /// Number of null elements in the array.
  @ffi.Int64()
  external int null_count;

  /// Relative offset into the array buffers.
  @ffi.Int64()
  external int offset;

  /// Number of physical buffers.
  @ffi.Int64()
  external int n_buffers;

  /// Number of children arrays.
  @ffi.Int64()
  external int n_children;

  /// Array of raw data buffer pointers.
  external ffi.Pointer<ffi.Pointer<ffi.Void>> buffers;

  /// Array of child [ArrowArray] pointers.
  external ffi.Pointer<ffi.Pointer<ArrowArray>> children;

  /// Optional dictionary array pointer.
  external ffi.Pointer<ArrowArray> dictionary;

  /// Release callback. Set to `nullptr` once released.
  external ffi.Pointer<
    ffi.NativeFunction<ffi.Void Function(ffi.Pointer<ArrowArray>)>
  >
  release;

  /// Producer-specific opaque data.
  external ffi.Pointer<ffi.Void> private_data;
}

/// Exports a [DataFrame] to Apache Arrow C Data structures.
void exportDataFrameToArrowC({
  required DataFrame dataFrame,
  required Object outSchema,
  required Object outArray,
}) {
  final outSchemaPtr = outSchema as ffi.Pointer<ArrowSchema>;
  final outArrayPtr = outArray as ffi.Pointer<ArrowArray>;
  final columnCount = dataFrame.columnCount;

  // Initialize pointers to nullptr for safe unwinding in case of exception
  _zeroArrowDescriptors(outSchemaPtr, outArrayPtr);

  ffi.Pointer<ffi.Pointer<ArrowSchema>>? schemaChildren;
  ffi.Pointer<ffi.Pointer<ArrowArray>>? arrayChildren;
  ffi.Pointer<ffi.Pointer<ffi.Void>>? topBuffers;

  try {
    // 1. Populate top-level ArrowSchema for Struct ("+s")
    outSchemaPtr.ref.format = '+s'.toNativeUtf8();
    outSchemaPtr.ref.name = ''.toNativeUtf8();
    outSchemaPtr.ref.flags = 0;
    outSchemaPtr.ref.dictionary = ffi.nullptr;
    outSchemaPtr.ref.release = _releaseArrowSchemaPtr;

    if (columnCount > 0) {
      schemaChildren = calloc<ffi.Pointer<ArrowSchema>>(columnCount);
      for (var i = 0; i < columnCount; i++) {
        schemaChildren[i] = ffi.nullptr;
      }
      outSchemaPtr.ref.children = schemaChildren;
    }

    // 2. Populate top-level ArrowArray for Struct
    outArrayPtr.ref.length = dataFrame.rowCount;
    outArrayPtr.ref.null_count = 0;
    outArrayPtr.ref.offset = 0;
    outArrayPtr.ref.n_buffers = 1;
    topBuffers = calloc<ffi.Pointer<ffi.Void>>(1);
    topBuffers[0] = ffi.nullptr;
    outArrayPtr.ref.buffers = topBuffers;
    outArrayPtr.ref.dictionary = ffi.nullptr;
    outArrayPtr.ref.release = _releaseArrowArrayPtr;

    if (columnCount > 0) {
      arrayChildren = calloc<ffi.Pointer<ArrowArray>>(columnCount);
      for (var i = 0; i < columnCount; i++) {
        arrayChildren[i] = ffi.nullptr;
      }
      outArrayPtr.ref.children = arrayChildren;
    }

    // 3. Export each child column, incrementing n_children dynamically
    for (var i = 0; i < columnCount; i++) {
      final col = dataFrame.columns[i];
      final childSchema = calloc<ArrowSchema>();
      final childArray = calloc<ArrowArray>();
      schemaChildren?[i] = childSchema;
      arrayChildren?[i] = childArray;
      outSchemaPtr.ref.n_children = i + 1;
      outArrayPtr.ref.n_children = i + 1;
      exportSeriesToArrowC(
        series: col,
        outSchema: childSchema,
        outArray: childArray,
      );
    }
  } catch (e) {
    _releaseArrowSchema(outSchemaPtr);
    _releaseArrowArray(outArrayPtr);
    rethrow;
  }
}

/// Imports a [DataFrame] from Apache Arrow C Data structures.
DataFrame importDataFrameFromArrowC({
  required Object schema,
  required Object array,
  bool release = true,
}) {
  final schemaPtr = schema as ffi.Pointer<ArrowSchema>;
  final arrayPtr = array as ffi.Pointer<ArrowArray>;

  if (arrayPtr.ref.release == ffi.nullptr) {
    throw StateError('Cannot import from already-released ArrowArray.');
  }
  if (schemaPtr.ref.release == ffi.nullptr) {
    throw StateError('Cannot import from already-released ArrowSchema.');
  }

  try {
    if (schemaPtr.ref.format == ffi.nullptr) {
      throw const FormatException('ArrowSchema format pointer is null.');
    }
    if (schemaPtr.ref.dictionary != ffi.nullptr ||
        arrayPtr.ref.dictionary != ffi.nullptr) {
      throw UnsupportedError(
        'Dictionary-encoded Arrow structs are not supported.',
      );
    }
    final formatStr = schemaPtr.ref.format.toDartString();
    if (formatStr != '+s') {
      throw FormatException(
        'Expected struct format "+s" for DataFrame, got "$formatStr".',
      );
    }

    final parentLength = arrayPtr.ref.length;
    final parentOffset = arrayPtr.ref.offset;
    final parentNullCount = arrayPtr.ref.null_count;
    if (parentLength < 0 || parentOffset < 0) {
      throw FormatException(
        'ArrowArray has negative length ($parentLength) or offset ($parentOffset).',
      );
    }

    final parentMask = _extractValidityMask(
      buffers: arrayPtr.ref.buffers,
      offset: parentOffset,
      length: parentLength,
      nullCount: parentNullCount,
    );

    final columnCount = schemaPtr.ref.n_children;
    if (arrayPtr.ref.n_children != columnCount) {
      throw FormatException(
        'ArrowArray n_children (${arrayPtr.ref.n_children}) does not match '
        'ArrowSchema n_children ($columnCount).',
      );
    }
    if (columnCount > 0 &&
        (schemaPtr.ref.children == ffi.nullptr ||
            arrayPtr.ref.children == ffi.nullptr)) {
      throw const FormatException(
        'ArrowSchema or ArrowArray children pointer is null when n_children > 0.',
      );
    }
    final columns = <Series<Object?>>[];

    for (var i = 0; i < columnCount; i++) {
      final childSchema = schemaPtr.ref.children[i];
      final childArray = arrayPtr.ref.children[i];
      // Do not release child arrays individually; top-level release handles tree
      var childSeries = importSeriesFromArrowC(
        schema: childSchema,
        array: childArray,
        release: false,
      );

      if (parentOffset > 0 || childSeries.length != parentLength) {
        if (childSeries.length < parentOffset + parentLength) {
          throw FormatException(
            'Child series "${childSeries.name}" length (${childSeries.length}) '
            'is smaller than required parent slice ($parentOffset + $parentLength = ${parentOffset + parentLength}).',
          );
        }
        childSeries = childSeries.slice(
          parentOffset,
          parentOffset + parentLength,
        );
      }

      if (parentMask != null) {
        childSeries = _applyParentMask(childSeries, parentMask);
      }

      columns.add(childSeries);
    }

    return DataFrame(columns);
  } finally {
    if (release) {
      _invokeRelease(schema: schemaPtr, array: arrayPtr);
    }
  }
}

/// Exports a single [Series] to Apache Arrow C Data structures.
void exportSeriesToArrowC({
  required Series<Object?> series,
  required Object outSchema,
  required Object outArray,
  bool? nullable,
}) {
  final outSchemaPtr = outSchema as ffi.Pointer<ArrowSchema>;
  final outArrayPtr = outArray as ffi.Pointer<ArrowArray>;
  final formatCode = _getFormatCode(series);
  final isNullable = nullable ?? true;

  // Initialize structs to nullptr for safe unwinding
  _zeroArrowDescriptors(outSchemaPtr, outArrayPtr);

  try {
    // 1. Populate ArrowSchema
    outSchemaPtr.ref.format = formatCode.toNativeUtf8();
    outSchemaPtr.ref.name = series.name.toNativeUtf8();
    outSchemaPtr.ref.metadata = ffi.nullptr;
    outSchemaPtr.ref.flags = isNullable ? arrowFlagNullable : 0;
    outSchemaPtr.ref.n_children = 0;
    outSchemaPtr.ref.children = ffi.nullptr;
    outSchemaPtr.ref.dictionary = ffi.nullptr;
    outSchemaPtr.ref.release = _releaseArrowSchemaPtr;
    outSchemaPtr.ref.private_data = ffi.nullptr;

    // 2. Populate ArrowArray
    outArrayPtr.ref.length = series.length;
    outArrayPtr.ref.null_count = series.nullCount;
    outArrayPtr.ref.offset = 0;
    outArrayPtr.ref.n_children = 0;
    outArrayPtr.ref.children = ffi.nullptr;
    outArrayPtr.ref.dictionary = ffi.nullptr;
    outArrayPtr.ref.release = _releaseArrowArrayPtr;
    outArrayPtr.ref.private_data = ffi.nullptr;

    // Allocate validity mask buffer if nulls are present
    var maskBuffer = ffi.Pointer<ffi.Void>.fromAddress(0);
    final seriesMask = series.mask;
    if (series.nullCount > 0 && seriesMask != null) {
      final maskBytes = (series.length + 7) ~/ 8;
      final maskPtr = calloc<ffi.Uint8>(maskBytes);
      maskPtr
          .asTypedList(maskBytes)
          .setAll(0, Uint8List.sublistView(seriesMask.bytes, 0, maskBytes));
      maskBuffer = maskPtr.cast();
    }

    if (series is CategoricalSeries) {
      outSchemaPtr.ref.flags =
          (isNullable ? arrowFlagNullable : 0) |
          (series.ordered ? arrowFlagDictionaryOrdered : 0);
      final dictSchema = calloc<ArrowSchema>();
      final dictArray = calloc<ArrowArray>();
      _zeroArrowDescriptors(dictSchema, dictArray);
      outSchemaPtr.ref.dictionary = dictSchema;
      outArrayPtr.ref.dictionary = dictArray;
      exportSeriesToArrowC(
        series: ArrowStringSeries.fromList('', series.categories),
        outSchema: dictSchema,
        outArray: dictArray,
        nullable: false,
      );

      outArrayPtr.ref.n_buffers = 2;
      final buffers = calloc<ffi.Pointer<ffi.Void>>(2);
      buffers[0] = maskBuffer;
      final byteLength = series.codes.lengthInBytes;
      final dataPtr = calloc<ffi.Uint8>(byteLength == 0 ? 1 : byteLength);
      if (byteLength > 0) {
        dataPtr
            .asTypedList(byteLength)
            .setAll(0, Uint8List.sublistView(series.codes));
      }
      buffers[1] = dataPtr.cast();
      outArrayPtr.ref.buffers = buffers;
    } else if (_isListCSeries(series)) {
      final flat = <Object?>[];
      final offsets = Int32List(series.length + 1);
      for (var i = 0; i < series.length; i++) {
        offsets[i] = flat.length;
        final v = series[i];
        if (v is Iterable<Object?>) {
          flat.addAll(v);
        }
      }
      offsets[series.length] = flat.length;

      final DataType<Object?> childType;
      if (flat.any((e) => e != null)) {
        childType = DataType.fromIterable(flat);
      } else if (series is ObjectSeries<List<double>>) {
        childType = DataType.float64;
      } else if (series is ObjectSeries<List<String>>) {
        childType = DataType.string;
      } else if (series is ObjectSeries<List<bool>>) {
        childType = DataType.boolean;
      } else {
        childType = DataType.int32;
      }
      final childSeries = Series<Object?>.fromList(
        'item',
        flat,
        type: childType,
      );

      outSchemaPtr.ref.n_children = 1;
      outArrayPtr.ref.n_children = 1;
      final childSchemas = calloc<ffi.Pointer<ArrowSchema>>(1);
      final childArrays = calloc<ffi.Pointer<ArrowArray>>(1);
      final childSchema = calloc<ArrowSchema>();
      final childArray = calloc<ArrowArray>();
      _zeroArrowDescriptors(childSchema, childArray);
      childSchemas[0] = childSchema;
      childArrays[0] = childArray;
      outSchemaPtr.ref.children = childSchemas;
      outArrayPtr.ref.children = childArrays;

      exportSeriesToArrowC(
        series: childSeries,
        outSchema: childSchema,
        outArray: childArray,
        nullable: true,
      );

      outArrayPtr.ref.n_buffers = 2;
      final buffers = calloc<ffi.Pointer<ffi.Void>>(2);
      buffers[0] = maskBuffer;
      final offByteLength = offsets.lengthInBytes;
      final offPtr = calloc<ffi.Uint8>(offByteLength);
      offPtr
          .asTypedList(offByteLength)
          .setAll(0, Uint8List.sublistView(offsets));
      buffers[1] = offPtr.cast();
      outArrayPtr.ref.buffers = buffers;
    } else if (series is DateTimeSeries ||
        series is DurationSeries ||
        series.dataType == DataType.dateTime ||
        series.dataType == DataType.duration) {
      outArrayPtr.ref.n_buffers = 2;
      final buffers = calloc<ffi.Pointer<ffi.Void>>(2);
      buffers[0] = maskBuffer;
      final byteLength = series.length * 8;
      final dataPtr = calloc<ffi.Uint8>(byteLength == 0 ? 1 : byteLength);
      if (series.length > 0) {
        final i64 = Int64List(series.length);
        if (series is DateTimeSeries) {
          i64.setAll(0, series.microseconds);
        } else if (series is DurationSeries) {
          i64.setAll(0, series.microseconds);
        } else if (series.dataType == DataType.dateTime) {
          for (var i = 0; i < series.length; i++) {
            final v = series[i] as DateTime?;
            i64[i] = v?.toUtc().microsecondsSinceEpoch ?? 0;
          }
        } else {
          for (var i = 0; i < series.length; i++) {
            final v = series[i] as Duration?;
            i64[i] = v?.inMicroseconds ?? 0;
          }
        }
        dataPtr.asTypedList(byteLength).setAll(0, Uint8List.sublistView(i64));
      }
      buffers[1] = dataPtr.cast();
      outArrayPtr.ref.buffers = buffers;
    } else if (series is ArrowStringSeries) {
      outArrayPtr.ref.n_buffers = 3;
      final buffers = calloc<ffi.Pointer<ffi.Void>>(3);
      buffers[0] = maskBuffer;

      final offsetsByteLength = (series.length + 1) * 4;
      final offsetsPtr = calloc<ffi.Uint8>(offsetsByteLength);
      offsetsPtr
          .asTypedList(offsetsByteLength)
          .setAll(0, Uint8List.sublistView(series.offsets));
      buffers[1] = offsetsPtr.cast();

      final bytesLength = series.offsets[series.length];
      final bytesPtr = calloc<ffi.Uint8>(bytesLength == 0 ? 1 : bytesLength);
      if (bytesLength > 0) {
        bytesPtr
            .asTypedList(bytesLength)
            .setAll(0, Uint8List.sublistView(series.bytes, 0, bytesLength));
      }
      buffers[2] = bytesPtr.cast();
      outArrayPtr.ref.buffers = buffers;
    } else if (series is BoolSeries) {
      outArrayPtr.ref.n_buffers = 2;
      final buffers = calloc<ffi.Pointer<ffi.Void>>(2);
      buffers[0] = maskBuffer;

      final boolBytes = (series.length + 7) ~/ 8;
      final boolPtr = calloc<ffi.Uint8>(boolBytes == 0 ? 1 : boolBytes);
      final typedBool = boolPtr.asTypedList(boolBytes);
      for (var i = 0; i < series.length; i++) {
        if (series.data[i]) {
          typedBool[i >> 3] |= 1 << (i & 7);
        }
      }
      buffers[1] = boolPtr.cast();
      outArrayPtr.ref.buffers = buffers;
    } else if (series is TypedSeries) {
      outArrayPtr.ref.n_buffers = 2;
      final buffers = calloc<ffi.Pointer<ffi.Void>>(2);
      buffers[0] = maskBuffer;

      final TypedData typedData;
      if (series.data is TypedData) {
        typedData = series.data as TypedData;
      } else {
        final targetType = series.dataType == DataType.numeric
            ? DataType.float64
            : series.dataType;
        final list = targetType.newList(series.length);
        for (var i = 0; i < series.length; i++) {
          list[i] = targetType.cast(series.data[i]);
        }
        typedData = list as TypedData;
      }

      final byteLength = typedData.lengthInBytes;
      final dataPtr = calloc<ffi.Uint8>(byteLength == 0 ? 1 : byteLength);
      if (byteLength > 0) {
        dataPtr
            .asTypedList(byteLength)
            .setAll(0, Uint8List.sublistView(typedData));
      }
      buffers[1] = dataPtr.cast();
      outArrayPtr.ref.buffers = buffers;
    } else {
      throw UnsupportedError(
        'Exporting series of type ${series.runtimeType} is not supported.',
      );
    }
  } catch (e) {
    _releaseArrowSchema(outSchemaPtr);
    _releaseArrowArray(outArrayPtr);
    rethrow;
  }
}

/// Imports a single [Series] from Apache Arrow C Data structures.
Series<Object?> importSeriesFromArrowC({
  required Object schema,
  required Object array,
  bool release = true,
}) {
  final schemaPtr = schema as ffi.Pointer<ArrowSchema>;
  final arrayPtr = array as ffi.Pointer<ArrowArray>;

  if (arrayPtr.ref.release == ffi.nullptr) {
    throw StateError('Cannot import from already-released ArrowArray.');
  }
  if (schemaPtr.ref.release == ffi.nullptr) {
    throw StateError('Cannot import from already-released ArrowSchema.');
  }

  try {
    if (schemaPtr.ref.format == ffi.nullptr) {
      throw const FormatException('ArrowSchema format pointer is null.');
    }
    final hasDictSchema = schemaPtr.ref.dictionary != ffi.nullptr;
    final hasDictArray = arrayPtr.ref.dictionary != ffi.nullptr;
    if (hasDictSchema != hasDictArray) {
      throw const FormatException(
        'Mismatched Arrow dictionary schema and array pointers.',
      );
    }
    final name = schemaPtr.ref.name == ffi.nullptr
        ? 'col'
        : schemaPtr.ref.name.toDartString();
    final format = schemaPtr.ref.format.toDartString();
    final length = arrayPtr.ref.length;
    final nullCount = arrayPtr.ref.null_count;
    final offset = arrayPtr.ref.offset;
    if (length < 0 || offset < 0) {
      throw FormatException(
        'ArrowArray has negative length ($length) or offset ($offset).',
      );
    }

    if (hasDictSchema && hasDictArray) {
      final dictSeries = importSeriesFromArrowC(
        schema: schemaPtr.ref.dictionary,
        array: arrayPtr.ref.dictionary,
        release: false,
      );
      if (dictSeries is! ArrowStringSeries) {
        throw UnsupportedError(
          'Only Utf8 dictionary-encoded Arrow arrays are supported.',
        );
      }
      final ordered = (schemaPtr.ref.flags & arrowFlagDictionaryOrdered) != 0;
      final cats = [
        for (var i = 0; i < dictSeries.length; i++) dictSeries[i] ?? '',
      ];
      if (length == 0) {
        return CategoricalSeries(
          name: name,
          categories: cats,
          codes: Uint32List(0),
          ordered: ordered,
        );
      }
      final mask = _extractValidityMask(
        buffers: arrayPtr.ref.buffers,
        offset: offset,
        length: length,
        nullCount: nullCount,
      );
      if (arrayPtr.ref.n_buffers < 2 ||
          arrayPtr.ref.buffers == ffi.nullptr ||
          arrayPtr.ref.buffers[1] == ffi.nullptr) {
        throw FormatException(
          'Invalid dictionary ArrowArray buffers for format "$format".',
        );
      }
      final codes = _readDictionaryIndexCodes(
        buffers1: arrayPtr.ref.buffers[1],
        format: format,
        offset: offset,
        length: length,
        mask: mask,
        categoryCount: cats.length,
      );
      return CategoricalSeries(
        name: name,
        categories: cats,
        codes: codes,
        mask: mask,
        ordered: ordered,
      );
    }

    if (length == 0) {
      return _createEmptySeries(name: name, format: format);
    }

    final mask = _extractValidityMask(
      buffers: arrayPtr.ref.buffers,
      offset: offset,
      length: length,
      nullCount: nullCount,
    );

    if (format == '+l') {
      if (schemaPtr.ref.n_children != 1 ||
          arrayPtr.ref.n_children != 1 ||
          schemaPtr.ref.children == ffi.nullptr ||
          arrayPtr.ref.children == ffi.nullptr) {
        throw FormatException(
          'Arrow List array "$name" must have exactly 1 child schema and array.',
        );
      }
      if (arrayPtr.ref.n_buffers < 2 ||
          arrayPtr.ref.buffers == ffi.nullptr ||
          arrayPtr.ref.buffers[1] == ffi.nullptr) {
        throw const FormatException('Invalid buffers for Arrow List array.');
      }
      final rawOffsets = _readAlignedInt32(
        arrayPtr.ref.buffers[1],
        0,
        offset + length + 1,
      );
      final childSeries = importSeriesFromArrowC(
        schema: schemaPtr.ref.children[0],
        array: arrayPtr.ref.children[0],
        release: false,
      );
      final rows = <List<Object?>>[];
      var prev = rawOffsets[offset];
      if (prev < 0 || prev > childSeries.length) {
        throw FormatException('Invalid Arrow List start offset: $prev.');
      }
      for (var i = 0; i < length; i++) {
        final next = rawOffsets[offset + i + 1];
        if (next < prev || next > childSeries.length) {
          throw FormatException(
            'Invalid Arrow List offsets in "$name" ($next vs prev $prev).',
          );
        }
        if (mask != null && mask.isNull(i)) {
          rows.add(const []);
        } else {
          rows.add([for (var j = prev; j < next; j++) childSeries[j]]);
        }
        prev = next;
      }
      return ObjectSeries<List<Object?>>(
        name: name,
        data: rows,
        mask: mask,
        dataType: DataType.fromType<List<Object?>>(),
      );
    }

    final minBuffers = format == 'u' ? 3 : 2;
    if (arrayPtr.ref.n_buffers < minBuffers ||
        arrayPtr.ref.buffers == ffi.nullptr ||
        arrayPtr.ref.buffers[1] == ffi.nullptr) {
      throw FormatException(
        'Invalid ArrowArray buffers for format "$format" (n_buffers: ${arrayPtr.ref.n_buffers}).',
      );
    }

    if (format == 'tdD') {
      final days = _readAlignedInt32(arrayPtr.ref.buffers[1], offset, length);
      final micros = Int64List(length);
      for (var i = 0; i < length; i++) {
        micros[i] = days[i] * Duration.microsecondsPerDay;
      }
      return DateTimeSeries(name: name, microseconds: micros, mask: mask);
    } else if (format == 'tdm') {
      final ms = _readAlignedInt64(arrayPtr.ref.buffers[1], offset, length);
      final micros = Int64List(length);
      for (var i = 0; i < length; i++) {
        micros[i] = ms[i] * 1000;
      }
      return DateTimeSeries(name: name, microseconds: micros, mask: mask);
    } else if (format.startsWith('ts')) {
      final scale = _parseTemporalUnit(format, 2);
      final raw = _readAlignedInt64(arrayPtr.ref.buffers[1], offset, length);
      final micros = _scaleToMicros(raw, scale);
      return DateTimeSeries(name: name, microseconds: micros, mask: mask);
    } else if (format.startsWith('tD')) {
      final scale = _parseTemporalUnit(format, 2);
      final raw = _readAlignedInt64(arrayPtr.ref.buffers[1], offset, length);
      final micros = _scaleToMicros(raw, scale);
      return DurationSeries(name: name, microseconds: micros, mask: mask);
    } else if (format == 'e') {
      final raw = _readAlignedUint16(arrayPtr.ref.buffers[1], offset, length);
      final out = Float64List(length);
      for (var i = 0; i < length; i++) {
        out[i] = float16ToDouble(raw[i]);
      }
      return TypedSeries<double>(
        name: name,
        data: out,
        mask: mask,
        dataType: DataType.float64,
      );
    }

    switch (format) {
      case 'g':
        final data = _readAlignedFloat64(
          arrayPtr.ref.buffers[1],
          offset,
          length,
        );
        return TypedSeries<double>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.float64,
        );
      case 'f':
        final data = _readAlignedFloat32(
          arrayPtr.ref.buffers[1],
          offset,
          length,
        );
        return TypedSeries<double>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.float32,
        );
      case 'i':
        final data = _readAlignedInt32(arrayPtr.ref.buffers[1], offset, length);
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.int32,
        );
      case 'l':
        final data = _readAlignedInt64(arrayPtr.ref.buffers[1], offset, length);
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.int64,
        );
      case 's':
        final data = _readAlignedInt16(arrayPtr.ref.buffers[1], offset, length);
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.int16,
        );
      case 'c':
        final raw = arrayPtr.ref.buffers[1].cast<ffi.Int8>().asTypedList(
          offset + length,
        );
        final data = Int8List.fromList(
          Int8List.sublistView(raw, offset, offset + length),
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.int8,
        );
      case 'I':
        final data = _readAlignedUint32(
          arrayPtr.ref.buffers[1],
          offset,
          length,
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.uint32,
        );
      case 'L':
        final data = _readAlignedUint64(
          arrayPtr.ref.buffers[1],
          offset,
          length,
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.uint64,
        );
      case 'S':
        final data = _readAlignedUint16(
          arrayPtr.ref.buffers[1],
          offset,
          length,
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.uint16,
        );
      case 'C':
        final raw = arrayPtr.ref.buffers[1].cast<ffi.Uint8>().asTypedList(
          offset + length,
        );
        final data = Uint8List.fromList(
          Uint8List.sublistView(raw, offset, offset + length),
        );
        return TypedSeries<int>(
          name: name,
          data: data,
          mask: mask,
          dataType: DataType.uint8,
        );
      case 'u':
        final rawOffsets = _readAlignedUint32(
          arrayPtr.ref.buffers[1],
          0,
          offset + length + 1,
        );
        final baseByte = rawOffsets[offset];
        final sliceOffsets = Uint32List(length + 1);
        for (var i = 0; i <= length; i++) {
          final cur = rawOffsets[offset + i];
          if (i > 0 && cur < rawOffsets[offset + i - 1]) {
            throw const FormatException(
              'Arrow string offsets are not monotonically non-decreasing.',
            );
          }
          sliceOffsets[i] = cur - baseByte;
        }
        final totalBytes = sliceOffsets[length];

        Uint8List bytes;
        if (totalBytes == 0) {
          bytes = Uint8List(0);
        } else {
          if (arrayPtr.ref.buffers[2] == ffi.nullptr) {
            throw const FormatException(
              'Arrow string character buffer pointer is null when totalBytes > 0.',
            );
          }
          final rawBytes = arrayPtr.ref.buffers[2]
              .cast<ffi.Uint8>()
              .asTypedList(baseByte + totalBytes);
          bytes = Uint8List.fromList(
            Uint8List.sublistView(rawBytes, baseByte, baseByte + totalBytes),
          );
        }
        return ArrowStringSeries(
          name: name,
          bytes: bytes,
          offsets: sliceOffsets,
          mask: mask,
        );
      case 'b':
        final rawBytes = arrayPtr.ref.buffers[1].cast<ffi.Uint8>().asTypedList(
          (offset + length + 7) ~/ 8,
        );
        final boolData = List<bool>.generate(length, (i) {
          final bitIndex = offset + i;
          return ((rawBytes[bitIndex >> 3] >> (bitIndex & 7)) & 1) == 1;
        });
        return BoolSeries(name: name, data: boolData, mask: mask);
      default:
        throw UnsupportedError('Unsupported Arrow format: $format');
    }
  } finally {
    if (release) {
      _invokeRelease(schema: schemaPtr, array: arrayPtr);
    }
  }
}

Series<Object?> _createEmptySeries({
  required String name,
  required String format,
}) {
  if (format == '+l') {
    return ObjectSeries<List<Object?>>(
      name: name,
      data: const [],
      dataType: DataType.fromType<List<Object?>>(),
    );
  }
  if (format == 'tdD' || format == 'tdm' || format.startsWith('ts')) {
    return DateTimeSeries(name: name, microseconds: Int64List(0));
  }
  if (format.startsWith('tD')) {
    return DurationSeries(name: name, microseconds: Int64List(0));
  }
  if (format == 'e') {
    return TypedSeries<double>(
      name: name,
      data: Float64List(0),
      dataType: DataType.float64,
    );
  }
  switch (format) {
    case 'g':
      return TypedSeries<double>(
        name: name,
        data: Float64List(0),
        dataType: DataType.float64,
      );
    case 'f':
      return TypedSeries<double>(
        name: name,
        data: Float32List(0),
        dataType: DataType.float32,
      );
    case 'i':
      return TypedSeries<int>(
        name: name,
        data: Int32List(0),
        dataType: DataType.int32,
      );
    case 'l':
      return TypedSeries<int>(
        name: name,
        data: Int64List(0),
        dataType: DataType.int64,
      );
    case 's':
      return TypedSeries<int>(
        name: name,
        data: Int16List(0),
        dataType: DataType.int16,
      );
    case 'c':
      return TypedSeries<int>(
        name: name,
        data: Int8List(0),
        dataType: DataType.int8,
      );
    case 'I':
      return TypedSeries<int>(
        name: name,
        data: Uint32List(0),
        dataType: DataType.uint32,
      );
    case 'L':
      return TypedSeries<int>(
        name: name,
        data: Uint64List(0),
        dataType: DataType.uint64,
      );
    case 'S':
      return TypedSeries<int>(
        name: name,
        data: Uint16List(0),
        dataType: DataType.uint16,
      );
    case 'C':
      return TypedSeries<int>(
        name: name,
        data: Uint8List(0),
        dataType: DataType.uint8,
      );
    case 'u':
      return ArrowStringSeries(
        name: name,
        bytes: Uint8List(0),
        offsets: Uint32List.fromList([0]),
      );
    case 'b':
      return BoolSeries(name: name, data: const []);
    default:
      throw UnsupportedError('Unsupported Arrow format: $format');
  }
}

ValidityMask? _extractValidityMask({
  required ffi.Pointer<ffi.Pointer<ffi.Void>> buffers,
  required int offset,
  required int length,
  required int nullCount,
}) {
  // Arrow C Data specification: null_count == 0 means no nulls (validity bitmap may be null).
  // null_count == -1 means null count unknown; validity bitmap is present if buffers[0] != nullptr.
  // null_count > 0 means validity bitmap is present at buffers[0].
  if (nullCount > 0 && (buffers == ffi.nullptr || buffers[0] == ffi.nullptr)) {
    throw FormatException(
      'ArrowArray has null_count = $nullCount but validity bitmap pointer is null.',
    );
  }
  if (nullCount == 0 || buffers == ffi.nullptr || buffers[0] == ffi.nullptr) {
    return null;
  }

  final totalBits = offset + length;
  final totalBytes = (totalBits + 7) ~/ 8;
  final rawMaskBytes = buffers[0].cast<ffi.Uint8>().asTypedList(totalBytes);

  final outBytesCount = (length + 7) ~/ 8;
  final outMaskBytes = Uint8List(outBytesCount);

  var actualNulls = 0;
  for (var i = 0; i < length; i++) {
    final bitPos = offset + i;
    final isSet = ((rawMaskBytes[bitPos >> 3] >> (bitPos & 7)) & 1) == 1;
    if (isSet) {
      outMaskBytes[i >> 3] |= 1 << (i & 7);
    } else {
      actualNulls++;
    }
  }

  if (actualNulls == 0) {
    return null;
  }

  return ValidityMask.fromBytes(length, outMaskBytes, actualNulls);
}

void _invokeRelease({
  required ffi.Pointer<ArrowSchema> schema,
  required ffi.Pointer<ArrowArray> array,
}) {
  if (schema != ffi.nullptr && schema.ref.release != ffi.nullptr) {
    final schemaRelease = schema.ref.release
        .asFunction<void Function(ffi.Pointer<ArrowSchema>)>();
    schemaRelease(schema);
    schema.ref.release = ffi.nullptr;
  }
  if (array != ffi.nullptr && array.ref.release != ffi.nullptr) {
    final arrayRelease = array.ref.release
        .asFunction<void Function(ffi.Pointer<ArrowArray>)>();
    arrayRelease(array);
    array.ref.release = ffi.nullptr;
  }
}

String _getFormatCode(Series<Object?> series) {
  if (series is CategoricalSeries) return 'I';
  if (_isListCSeries(series)) return '+l';
  if (series is DateTimeSeries || series.dataType == DataType.dateTime) {
    return 'tsu:UTC';
  }
  if (series is DurationSeries || series.dataType == DataType.duration) {
    return 'tDu';
  }
  if (series is ArrowStringSeries) return 'u';
  if (series is BoolSeries) return 'b';
  if (series is TypedSeries) {
    final type = series.dataType;
    if (type == DataType.float64 || type == DataType.numeric) return 'g';
    if (type == DataType.float32) return 'f';
    if (type == DataType.int64) return 'l';
    if (type == DataType.int32) return 'i';
    if (type == DataType.int16) return 's';
    if (type == DataType.int8) return 'c';
    if (type == DataType.uint64) return 'L';
    if (type == DataType.uint32) return 'I';
    if (type == DataType.uint16) return 'S';
    if (type == DataType.uint8) return 'C';
  }
  throw UnsupportedError(
    'Unsupported series data type for Arrow C Data: ${series.dataType}',
  );
}

Series<Object?> _applyParentMask(
  Series<Object?> series,
  ValidityMask parentMask,
) {
  final childMask = series.mask;
  final combinedMask = childMask != null
      ? parentMask.and(childMask)
      : parentMask;
  return switch (series) {
    final TypedSeries<int> s => TypedSeries<int>(
      name: s.name,
      data: s.data,
      dataType: s.dataType,
      mask: combinedMask,
    ),
    final TypedSeries<double> s => TypedSeries<double>(
      name: s.name,
      data: s.data,
      dataType: s.dataType,
      mask: combinedMask,
    ),
    final TypedSeries<num> s => TypedSeries<num>(
      name: s.name,
      data: s.data,
      dataType: s.dataType,
      mask: combinedMask,
    ),
    final ArrowStringSeries s => ArrowStringSeries(
      name: s.name,
      bytes: s.bytes,
      offsets: s.offsets,
      mask: combinedMask,
    ),
    final BoolSeries s => BoolSeries(
      name: s.name,
      data: s.data,
      mask: combinedMask,
    ),
    final DateTimeSeries s => DateTimeSeries(
      name: s.name,
      microseconds: s.microseconds,
      mask: combinedMask,
    ),
    final DurationSeries s => DurationSeries(
      name: s.name,
      microseconds: s.microseconds,
      mask: combinedMask,
    ),
    final CategoricalSeries s => CategoricalSeries(
      name: s.name,
      categories: s.categories,
      codes: s.codes,
      mask: combinedMask,
      ordered: s.ordered,
    ),
    final ObjectSeries<List<Object?>> s => ObjectSeries<List<Object?>>(
      name: s.name,
      data: s.data,
      dataType: s.dataType,
      mask: combinedMask,
    ),
    _ => series,
  };
}

void _releaseArrowSchema(ffi.Pointer<ArrowSchema> schema) {
  if (schema == ffi.nullptr || schema.ref.release == ffi.nullptr) return;

  final nChildren = schema.ref.n_children;
  if (nChildren > 0 && schema.ref.children != ffi.nullptr) {
    for (var i = 0; i < nChildren; i++) {
      final childPtr = schema.ref.children[i];
      if (childPtr != ffi.nullptr) {
        if (childPtr.ref.release != ffi.nullptr) {
          final childRelease = childPtr.ref.release
              .asFunction<void Function(ffi.Pointer<ArrowSchema>)>();
          childRelease(childPtr);
        }
        calloc.free(childPtr);
      }
    }
    calloc.free(schema.ref.children);
  }

  final dict = schema.ref.dictionary;
  if (dict != ffi.nullptr) {
    if (dict.ref.release != ffi.nullptr) {
      final dictRelease = dict.ref.release
          .asFunction<void Function(ffi.Pointer<ArrowSchema>)>();
      dictRelease(dict);
    }
    calloc.free(dict);
    schema.ref.dictionary = ffi.nullptr;
  }

  if (schema.ref.format != ffi.nullptr) {
    calloc.free(schema.ref.format);
  }
  if (schema.ref.name != ffi.nullptr) {
    calloc.free(schema.ref.name);
  }
  if (schema.ref.metadata != ffi.nullptr) {
    calloc.free(schema.ref.metadata);
  }

  schema.ref.release = ffi.nullptr;
}

void _releaseArrowArray(ffi.Pointer<ArrowArray> array) {
  if (array == ffi.nullptr || array.ref.release == ffi.nullptr) return;

  final nChildren = array.ref.n_children;
  if (nChildren > 0 && array.ref.children != ffi.nullptr) {
    for (var i = 0; i < nChildren; i++) {
      final childPtr = array.ref.children[i];
      if (childPtr != ffi.nullptr) {
        if (childPtr.ref.release != ffi.nullptr) {
          final childRelease = childPtr.ref.release
              .asFunction<void Function(ffi.Pointer<ArrowArray>)>();
          childRelease(childPtr);
        }
        calloc.free(childPtr);
      }
    }
    calloc.free(array.ref.children);
  }

  final dict = array.ref.dictionary;
  if (dict != ffi.nullptr) {
    if (dict.ref.release != ffi.nullptr) {
      final dictRelease = dict.ref.release
          .asFunction<void Function(ffi.Pointer<ArrowArray>)>();
      dictRelease(dict);
    }
    calloc.free(dict);
    array.ref.dictionary = ffi.nullptr;
  }

  final nBuffers = array.ref.n_buffers;
  if (nBuffers > 0 && array.ref.buffers != ffi.nullptr) {
    for (var i = 0; i < nBuffers; i++) {
      final buf = array.ref.buffers[i];
      if (buf != ffi.nullptr) {
        calloc.free(buf);
      }
    }
    calloc.free(array.ref.buffers);
  }

  array.ref.release = ffi.nullptr;
}

final _releaseArrowSchemaPtr =
    ffi.Pointer.fromFunction<ffi.Void Function(ffi.Pointer<ArrowSchema>)>(
      _releaseArrowSchema,
    );

final _releaseArrowArrayPtr =
    ffi.Pointer.fromFunction<ffi.Void Function(ffi.Pointer<ArrowArray>)>(
      _releaseArrowArray,
    );

Float64List _readAlignedFloat64(
  ffi.Pointer<ffi.Void> ptr,
  int offset,
  int length,
) {
  final count = offset + length;
  if (ptr.address % 8 == 0) {
    final raw = ptr.cast<ffi.Double>().asTypedList(count);
    return Float64List.fromList(Float64List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 8);
  final copy = Float64List(length);
  Uint8List.sublistView(copy).setRange(0, length * 8, bytes, offset * 8);
  return copy;
}

Float32List _readAlignedFloat32(
  ffi.Pointer<ffi.Void> ptr,
  int offset,
  int length,
) {
  final count = offset + length;
  if (ptr.address % 4 == 0) {
    final raw = ptr.cast<ffi.Float>().asTypedList(count);
    return Float32List.fromList(Float32List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 4);
  final copy = Float32List(length);
  Uint8List.sublistView(copy).setRange(0, length * 4, bytes, offset * 4);
  return copy;
}

Int64List _readAlignedInt64(ffi.Pointer<ffi.Void> ptr, int offset, int length) {
  final count = offset + length;
  if (ptr.address % 8 == 0) {
    final raw = ptr.cast<ffi.Int64>().asTypedList(count);
    return Int64List.fromList(Int64List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 8);
  final copy = Int64List(length);
  Uint8List.sublistView(copy).setRange(0, length * 8, bytes, offset * 8);
  return copy;
}

Int32List _readAlignedInt32(ffi.Pointer<ffi.Void> ptr, int offset, int length) {
  final count = offset + length;
  if (ptr.address % 4 == 0) {
    final raw = ptr.cast<ffi.Int32>().asTypedList(count);
    return Int32List.fromList(Int32List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 4);
  final copy = Int32List(length);
  Uint8List.sublistView(copy).setRange(0, length * 4, bytes, offset * 4);
  return copy;
}

Int16List _readAlignedInt16(ffi.Pointer<ffi.Void> ptr, int offset, int length) {
  final count = offset + length;
  if (ptr.address % 2 == 0) {
    final raw = ptr.cast<ffi.Int16>().asTypedList(count);
    return Int16List.fromList(Int16List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 2);
  final copy = Int16List(length);
  Uint8List.sublistView(copy).setRange(0, length * 2, bytes, offset * 2);
  return copy;
}

Uint64List _readAlignedUint64(
  ffi.Pointer<ffi.Void> ptr,
  int offset,
  int length,
) {
  final count = offset + length;
  if (ptr.address % 8 == 0) {
    final raw = ptr.cast<ffi.Uint64>().asTypedList(count);
    return Uint64List.fromList(Uint64List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 8);
  final copy = Uint64List(length);
  Uint8List.sublistView(copy).setRange(0, length * 8, bytes, offset * 8);
  return copy;
}

Uint32List _readAlignedUint32(
  ffi.Pointer<ffi.Void> ptr,
  int offset,
  int length,
) {
  final count = offset + length;
  if (ptr.address % 4 == 0) {
    final raw = ptr.cast<ffi.Uint32>().asTypedList(count);
    return Uint32List.fromList(Uint32List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 4);
  final copy = Uint32List(length);
  Uint8List.sublistView(copy).setRange(0, length * 4, bytes, offset * 4);
  return copy;
}

Uint16List _readAlignedUint16(
  ffi.Pointer<ffi.Void> ptr,
  int offset,
  int length,
) {
  final count = offset + length;
  if (ptr.address % 2 == 0) {
    final raw = ptr.cast<ffi.Uint16>().asTypedList(count);
    return Uint16List.fromList(Uint16List.sublistView(raw, offset, count));
  }
  final bytes = ptr.cast<ffi.Uint8>().asTypedList(count * 2);
  final copy = Uint16List(length);
  Uint8List.sublistView(copy).setRange(0, length * 2, bytes, offset * 2);
  return copy;
}

void _zeroArrowDescriptors(
  ffi.Pointer<ArrowSchema> outSchemaPtr,
  ffi.Pointer<ArrowArray> outArrayPtr,
) {
  outSchemaPtr.ref.format = ffi.nullptr;
  outSchemaPtr.ref.name = ffi.nullptr;
  outSchemaPtr.ref.metadata = ffi.nullptr;
  outSchemaPtr.ref.flags = 0;
  outSchemaPtr.ref.n_children = 0;
  outSchemaPtr.ref.children = ffi.nullptr;
  outSchemaPtr.ref.dictionary = ffi.nullptr;
  outSchemaPtr.ref.release = ffi.nullptr;
  outSchemaPtr.ref.private_data = ffi.nullptr;

  outArrayPtr.ref.length = 0;
  outArrayPtr.ref.null_count = 0;
  outArrayPtr.ref.offset = 0;
  outArrayPtr.ref.n_buffers = 0;
  outArrayPtr.ref.buffers = ffi.nullptr;
  outArrayPtr.ref.n_children = 0;
  outArrayPtr.ref.children = ffi.nullptr;
  outArrayPtr.ref.dictionary = ffi.nullptr;
  outArrayPtr.ref.release = ffi.nullptr;
  outArrayPtr.ref.private_data = ffi.nullptr;
}

bool _isListCSeries(Series<Object?> series) {
  if (series is ObjectSeries<List<Object?>> ||
      series is ObjectSeries<List<int>> ||
      series is ObjectSeries<List<double>> ||
      series is ObjectSeries<List<String>> ||
      series is ObjectSeries<List<bool>>) {
    return true;
  }
  if (series is ObjectSeries) {
    var hasList = false;
    for (var i = 0; i < series.length; i++) {
      final v = series[i];
      if (v == null) continue;
      if (v is! List) return false;
      hasList = true;
    }
    return hasList;
  }
  return false;
}

String _parseTemporalUnit(String format, int unitIndex) {
  if (format.length <= unitIndex) {
    throw UnsupportedError('Invalid Arrow temporal format "$format".');
  }
  final unit = format[unitIndex];
  if (unit != 's' && unit != 'm' && unit != 'u' && unit != 'n') {
    throw UnsupportedError('Unsupported Arrow temporal unit in "$format".');
  }
  return unit;
}

Int64List _scaleToMicros(Int64List raw, String unit) {
  if (unit == 'u') return raw;
  final out = Int64List(raw.length);
  for (var i = 0; i < raw.length; i++) {
    out[i] = switch (unit) {
      's' => raw[i] * Duration.microsecondsPerSecond,
      'm' => raw[i] * 1000,
      'n' => raw[i] ~/ 1000,
      _ => raw[i],
    };
  }
  return out;
}

Uint32List _readDictionaryIndexCodes({
  required ffi.Pointer<ffi.Void> buffers1,
  required String format,
  required int offset,
  required int length,
  required ValidityMask? mask,
  required int categoryCount,
}) {
  final List<int> rawCodes;
  switch (format) {
    case 'I':
      rawCodes = _readAlignedUint32(buffers1, offset, length);
    case 'i':
      rawCodes = _readAlignedInt32(buffers1, offset, length);
    case 'S':
      rawCodes = _readAlignedUint16(buffers1, offset, length);
    case 's':
      rawCodes = _readAlignedInt16(buffers1, offset, length);
    case 'C':
      rawCodes = Uint8List.sublistView(
        buffers1.cast<ffi.Uint8>().asTypedList(offset + length),
        offset,
        offset + length,
      );
    case 'c':
      rawCodes = Int8List.sublistView(
        buffers1.cast<ffi.Int8>().asTypedList(offset + length),
        offset,
        offset + length,
      );
    case 'L':
      rawCodes = _readAlignedUint64(buffers1, offset, length);
    case 'l':
      rawCodes = _readAlignedInt64(buffers1, offset, length);
    default:
      throw UnsupportedError('Unsupported dictionary index format: $format');
  }
  final out = Uint32List(length);
  for (var i = 0; i < length; i++) {
    if (mask != null && mask.isNull(i)) continue;
    final c = rawCodes[i];
    if (c < 0 || c >= categoryCount) {
      throw RangeError.index(c, out, 'codes[$i]', null, categoryCount);
    }
    out[i] = c;
  }
  return out;
}
