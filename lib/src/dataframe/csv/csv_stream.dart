import 'dart:async';
import 'dart:convert' show utf8;

import '../../type/data_type.dart';
import '../dataframe.dart';
import '../series.dart';
import '../string_series.dart';

/// RFC 4180-compliant streaming CSV tokenizer and chunked DataFrame reader.
///
/// Enables constant-memory streaming ingestion of large CSV and TSV files from
/// [Stream<String>] or [Stream<List<int>>] without buffering the full dataset
/// in memory.
abstract final class CsvStream {
  /// Reads a text [stream] into a stream of chunked [DataFrame] instances of up
  /// to [chunkSize] rows.
  static Stream<DataFrame> readChunks(
    Stream<String> stream, {
    String separator = ',',
    bool header = true,
    int chunkSize = 1000,
    List<String>? columnNames,
    Map<String, DataType<Object?>>? columnTypes,
  }) async* {
    if (separator.length != 1) {
      throw ArgumentError.value(
        separator,
        'separator',
        'Separator must be a single character.',
      );
    }
    if (chunkSize <= 0) {
      throw RangeError.value(
        chunkSize,
        'chunkSize',
        'Chunk size must be positive.',
      );
    }
    final rowStream = stream.transform(
      CsvStreamTransformer(separator: separator),
    );
    var headers = columnNames;
    var skippedHeader = !header;
    final explicitTypes = columnTypes != null
        ? Map<String, DataType<Object?>>.of(columnTypes)
        : null;
    final inferredTypes = <String, DataType<Object?>>{};
    final buffer = <List<String>>[];

    var totalRows = 0;
    await for (final row in rowStream) {
      if (!skippedHeader) {
        skippedHeader = true;
        headers ??= row;
        continue;
      }
      headers ??= List.generate(row.length, (i) => 'col_$i');

      buffer.add(row);
      totalRows++;
      if (buffer.length >= chunkSize) {
        final df = buildDataFrame(
          headers,
          buffer,
          explicitTypes: explicitTypes,
          inferredTypes: inferredTypes,
        );
        yield df;
        buffer.clear();
      }
    }

    if (buffer.isNotEmpty && headers != null) {
      final df = buildDataFrame(
        headers,
        buffer,
        explicitTypes: explicitTypes,
        inferredTypes: inferredTypes,
      );
      yield df;
      buffer.clear();
    } else if (headers != null && totalRows == 0) {
      yield buildDataFrame(
        headers,
        const [],
        explicitTypes: explicitTypes,
        inferredTypes: inferredTypes,
      );
    }
  }

  /// Ingests a text [stream] into a single [DataFrame] without buffering the
  /// full raw text in RAM.
  static Future<DataFrame> readStream(
    Stream<String> stream, {
    String separator = ',',
    bool header = true,
    List<String>? columnNames,
    Map<String, DataType<Object?>>? columnTypes,
  }) async {
    if (separator.length != 1) {
      throw ArgumentError.value(
        separator,
        'separator',
        'Separator must be a single character.',
      );
    }
    final rowStream = stream.transform(
      CsvStreamTransformer(separator: separator),
    );
    var headers = columnNames;
    var skippedHeader = !header;
    final allRows = <List<String>>[];

    await for (final row in rowStream) {
      if (!skippedHeader) {
        skippedHeader = true;
        headers ??= row;
        continue;
      }
      headers ??= List.generate(row.length, (i) => 'col_$i');
      allRows.add(row);
    }

    if (headers == null) return DataFrame([]);
    return buildDataFrame(headers, allRows, explicitTypes: columnTypes);
  }

  /// Reads a byte [stream] into chunked [DataFrame] instances.
  static Stream<DataFrame> readByteChunks(
    Stream<List<int>> stream, {
    String separator = ',',
    bool header = true,
    int chunkSize = 1000,
    List<String>? columnNames,
    Map<String, DataType<Object?>>? columnTypes,
  }) => readChunks(
    stream.cast<List<int>>().transform(utf8.decoder),
    separator: separator,
    header: header,
    chunkSize: chunkSize,
    columnNames: columnNames,
    columnTypes: columnTypes,
  );

  /// Reads a byte [stream] into a single [DataFrame].
  static Future<DataFrame> readByteStream(
    Stream<List<int>> stream, {
    String separator = ',',
    bool header = true,
    List<String>? columnNames,
    Map<String, DataType<Object?>>? columnTypes,
  }) => readStream(
    stream.cast<List<int>>().transform(utf8.decoder),
    separator: separator,
    header: header,
    columnNames: columnNames,
    columnTypes: columnTypes,
  );

  /// Builds a [DataFrame] from [colNames] and [dataRows] with optional
  /// [explicitTypes] and [inferredTypes] state.
  static DataFrame buildDataFrame(
    List<String> colNames,
    List<List<String>> dataRows, {
    Map<String, DataType<Object?>>? explicitTypes,
    Map<String, DataType<Object?>>? inferredTypes,
  }) {
    if (dataRows.isEmpty) {
      final cols = <Series<Object?>>[];
      for (final name in colNames) {
        final type = explicitTypes?[name] ?? inferredTypes?[name];
        cols.add(Series.fromList(name, const [], type: type));
      }
      return DataFrame(cols);
    }

    final rowCount = dataRows.length;
    final columns = <Series<Object?>>[];

    for (var colIdx = 0; colIdx < colNames.length; colIdx++) {
      final name = colNames[colIdx];
      final explicitType = explicitTypes?[name];

      if (explicitType != null) {
        final vals = <Object?>[];
        final isStringType =
            explicitType == DataType.string ||
            explicitType == DataType.string.nullable;
        for (var r = 0; r < rowCount; r++) {
          final row = dataRows[r];
          if (colIdx >= row.length) {
            vals.add(null);
            continue;
          }
          final raw = row[colIdx];
          if (isStringType) {
            vals.add(raw);
          } else {
            final trimmed = raw.trim();
            if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'NA') {
              vals.add(null);
            } else {
              vals.add(explicitType.cast(trimmed));
            }
          }
        }
        columns.add(Series.fromList(name, vals, type: explicitType));
        continue;
      }

      var canBeInt = true;
      var needsInt64 = false;
      var canBeDouble = true;
      var canBeBool = true;
      final rawVals = <String?>[];

      for (var r = 0; r < rowCount; r++) {
        final row = dataRows[r];
        final val = colIdx < row.length ? row[colIdx] : '';
        final trimmed = val.trim();
        if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'NA') {
          rawVals.add(null);
        } else {
          rawVals.add(val);
          if (canBeInt) {
            // The radix keeps text such as `0x1A` from being read as a number.
            final parsed = int.tryParse(trimmed, radix: 10);
            if (parsed == null) {
              canBeInt = false;
            } else if (parsed < -0x80000000 || parsed > 0x7FFFFFFF) {
              needsInt64 = true;
            }
          }
          if (canBeDouble && double.tryParse(trimmed) == null) {
            canBeDouble = false;
          }
          final lower = trimmed.toLowerCase();
          if (canBeBool && lower != 'true' && lower != 'false') {
            canBeBool = false;
          }
        }
      }

      final nonNullCount = rawVals.where((v) => v != null).length;
      if (nonNullCount == 0) {
        final prevType = inferredTypes?[name];
        if (prevType != null) {
          columns.add(Series.fromList(name, rawVals, type: prevType));
        } else {
          columns.add(StringSeries.fromList(name, rawVals));
        }
        continue;
      }

      final DataType<Object?> chunkType;
      if (canBeInt) {
        chunkType = needsInt64 ? DataType.int64 : DataType.int32;
      } else if (canBeDouble) {
        chunkType = DataType.float64;
      } else if (canBeBool) {
        chunkType = DataType.boolean;
      } else {
        chunkType = DataType.string;
      }

      final prevType = inferredTypes?[name];
      final DataType<Object?> resolvedType;
      if (prevType == null || prevType == chunkType) {
        resolvedType = chunkType;
      } else if (prevType.isNumeric && chunkType.isNumeric) {
        resolvedType = prevType.promoteWith(chunkType);
      } else {
        resolvedType = DataType.string;
      }
      inferredTypes?[name] = resolvedType;

      if (resolvedType == DataType.float64 ||
          resolvedType == DataType.float32) {
        final dblVals = rawVals
            .map((v) => v != null ? double.parse(v.trim()) : null)
            .toList(growable: false);
        columns.add(
          TypedSeries<double>.fromList(
            name,
            dblVals,
            type: resolvedType as DataType<double>,
          ),
        );
      } else if (resolvedType.isInteger) {
        final intVals = rawVals
            .map((v) => v != null ? int.parse(v.trim(), radix: 10) : null)
            .toList(growable: false);
        columns.add(
          TypedSeries<int>.fromList(
            name,
            intVals,
            type: resolvedType as DataType<int>,
          ),
        );
      } else if (resolvedType == DataType.boolean) {
        final boolVals = rawVals
            .map((v) => v != null ? v.trim().toLowerCase() == 'true' : null)
            .toList(growable: false);
        columns.add(BoolSeries.fromList(name, boolVals));
      } else {
        columns.add(StringSeries.fromList(name, rawVals));
      }
    }

    return DataFrame(columns);
  }
}

/// Stream transformer that tokenizes a [Stream<String>] into CSV row lists
/// adhering to RFC 4180.
final class CsvStreamTransformer
    extends StreamTransformerBase<String, List<String>> {
  /// Creates a [CsvStreamTransformer] with configured [separator] and
  /// [quoteChar].
  new({this.separator = ',', this.quoteChar = '"'}) {
    if (separator.length != 1) {
      throw ArgumentError.value(
        separator,
        'separator',
        'Separator must be a single character.',
      );
    }
    if (quoteChar.length != 1) {
      throw ArgumentError.value(
        quoteChar,
        'quoteChar',
        'Quote character must be a single character.',
      );
    }
    if (separator == quoteChar) {
      throw ArgumentError(
        'Separator and quoteChar must be distinct (both were "$separator").',
      );
    }
    if (separator == '\n' || separator == '\r') {
      throw ArgumentError.value(
        separator,
        'separator',
        'Separator cannot be a newline character.',
      );
    }
    if (quoteChar == '\n' || quoteChar == '\r') {
      throw ArgumentError.value(
        quoteChar,
        'quoteChar',
        'Quote character cannot be a newline character.',
      );
    }
  }

  /// Field delimiter character.
  final String separator;

  /// Quote character.
  final String quoteChar;

  @override
  Stream<List<String>> bind(Stream<String> stream) =>
      Stream<List<String>>.eventTransformed(
        stream,
        (sink) => _CsvEventSink(sink, separator, quoteChar),
      );
}

class _CsvEventSink implements EventSink<String> {
  new(this._outputSink, this.separator, this.quoteChar)
    : _sepCode = separator.codeUnitAt(0),
      _quoteCode = quoteChar.codeUnitAt(0);

  final EventSink<List<String>> _outputSink;
  final String separator;
  final String quoteChar;
  final int _sepCode;
  final int _quoteCode;

  static const int _stateStartField = 0;
  static const int _stateUnquoted = 1;
  static const int _stateInQuotes = 2;
  static const int _stateQuoteInQuotes = 3;

  int _state = _stateStartField;
  final StringBuffer _currentField = StringBuffer();
  final List<String> _currentRow = [];
  bool _sawCarriageReturn = false;

  @override
  void add(String chunk) {
    for (var i = 0; i < chunk.length; i++) {
      final code = chunk.codeUnitAt(i);

      if (_sawCarriageReturn) {
        _sawCarriageReturn = false;
        if (code == 10 /* \n */ ) {
          continue;
        }
      }

      switch (_state) {
        case _stateStartField:
          if (code == _quoteCode) {
            _state = _stateInQuotes;
          } else if (code == _sepCode) {
            _currentRow.add('');
          } else if (code == 13 /* \r */ ) {
            _sawCarriageReturn = true;
            _currentRow.add('');
            _emitRow();
          } else if (code == 10 /* \n */ ) {
            _currentRow.add('');
            _emitRow();
          } else {
            _currentField.writeCharCode(code);
            _state = _stateUnquoted;
          }

        case _stateUnquoted:
          if (code == _sepCode) {
            _currentRow.add(_currentField.toString());
            _currentField.clear();
            _state = _stateStartField;
          } else if (code == 13 /* \r */ ) {
            _sawCarriageReturn = true;
            _currentRow.add(_currentField.toString());
            _currentField.clear();
            _emitRow();
            _state = _stateStartField;
          } else if (code == 10 /* \n */ ) {
            _currentRow.add(_currentField.toString());
            _currentField.clear();
            _emitRow();
            _state = _stateStartField;
          } else {
            _currentField.writeCharCode(code);
          }

        case _stateInQuotes:
          if (code == _quoteCode) {
            _state = _stateQuoteInQuotes;
          } else {
            _currentField.writeCharCode(code);
          }

        case _stateQuoteInQuotes:
          if (code == _quoteCode) {
            // Escaped quote: "" -> "
            _currentField.writeCharCode(_quoteCode);
            _state = _stateInQuotes;
          } else if (code == _sepCode) {
            _currentRow.add(_currentField.toString());
            _currentField.clear();
            _state = _stateStartField;
          } else if (code == 13 /* \r */ ) {
            _sawCarriageReturn = true;
            _currentRow.add(_currentField.toString());
            _currentField.clear();
            _emitRow();
            _state = _stateStartField;
          } else if (code == 10 /* \n */ ) {
            _currentRow.add(_currentField.toString());
            _currentField.clear();
            _emitRow();
            _state = _stateStartField;
          } else {
            _currentField.writeCharCode(code);
            _state = _stateUnquoted;
          }
      }
    }
  }

  @override
  void close() {
    if (_state == _stateInQuotes) {
      _outputSink.addError(
        const FormatException('Unterminated quoted field in CSV stream'),
      );
      _outputSink.close();
      return;
    }
    if (_state == _stateQuoteInQuotes ||
        _state == _stateUnquoted ||
        _currentField.isNotEmpty ||
        _currentRow.isNotEmpty) {
      _currentRow.add(_currentField.toString());
      _currentField.clear();
    }
    if (_currentRow.isNotEmpty) {
      _emitRow();
    }
    _outputSink.close();
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    _outputSink.addError(error, stackTrace);
  }

  void _emitRow() {
    _outputSink.add(List<String>.from(_currentRow));
    _currentRow.clear();
  }
}
