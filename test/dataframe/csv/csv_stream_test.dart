import 'dart:async';
import 'dart:convert' show utf8;

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('CsvStream', () {
    test('parses basic CSV stream into DataFrame', () async {
      final csvChunks = [
        'id,name,score,active\n',
        '1,Alice,95.5,true\n',
        '2,Bob,88.0,false\n',
      ];
      final stream = Stream.fromIterable(csvChunks);
      final df = await CsvStream.readStream(stream);

      check(df.rowCount).equals(2);
      check(df.columnNames).deepEquals(['id', 'name', 'score', 'active']);
      check(df['id'].toList()).deepEquals([1, 2]);
      check(df['name'].toList()).deepEquals(['Alice', 'Bob']);
      check(df['score'].toList()).deepEquals([95.5, 88.0]);
      check(df['active'].toList()).deepEquals([true, false]);
    });

    test(
      'handles quotes and commas split across arbitrary chunk boundaries',
      () async {
        // Chunk splits directly inside quotes, around commas, and within
        // escaped quotes
        final chunks = [
          'id,description,val\n1,"A field with , co',
          'mma and\nnewline",100\n2,"Escaped ""qu',
          'ote"" inside",200\n',
        ];
        final stream = Stream.fromIterable(chunks);
        final df = await CsvStream.readStream(stream);

        check(df.rowCount).equals(2);
        check(df['description'].toList()).deepEquals([
          'A field with , comma and\nnewline',
          'Escaped "quote" inside',
        ]);
        check(df['val'].toList()).deepEquals([100, 200]);
      },
    );

    test('yields chunked DataFrames of specified chunkSize', () async {
      final rows = ['k,v\n', for (var i = 0; i < 25; i++) '$i,val_$i\n'];
      final stream = Stream.fromIterable(rows);
      final chunks = await CsvStream.readChunks(stream, chunkSize: 10).toList();

      check(chunks.length).equals(3); // 10, 10, 5
      check(chunks[0].rowCount).equals(10);
      check(chunks[1].rowCount).equals(10);
      check(chunks[2].rowCount).equals(5);
      check(chunks[0]['k'][0]).equals(0);
      check(chunks[1]['k'][0]).equals(10);
      check(chunks[2]['k'][0]).equals(20);
    });

    test('parses byte stream (Stream<List<int>>)', () async {
      const raw = 'col1,col2\n10,20\n30,40\n';
      final byteStream = Stream.fromIterable([utf8.encode(raw)]);
      final df = await CsvStream.readByteStream(byteStream);

      check(df.rowCount).equals(2);
      check(df['col1'].toList()).deepEquals([10, 30]);
      check(df['col2'].toList()).deepEquals([20, 40]);
    });

    test('reads through CsvStream methods', () async {
      const csv = 'a,b\n1,2\n3,4\n';
      final df = await CsvStream.readStream(Stream.value(csv));
      check(df.rowCount).equals(2);

      final chunked = await CsvStream.readChunks(
        Stream.value(csv),
        chunkSize: 1,
      ).toList();
      check(chunked.length).equals(2);
    });

    test('throws FormatException on unterminated quote in stream', () async {
      final stream = Stream.value('a,b\n1,"unterminated');
      await check(CsvStream.readStream(stream)).throws<FormatException>();
    });

    test('handles empty stream gracefully', () async {
      const stream = Stream<String>.empty();
      final df = await CsvStream.readStream(stream);
      check(df.rowCount).equals(0);
    });

    test('handles CRLF and CR line endings', () async {
      const crlfCsv = 'id,val\r\n1,foo\r\n2,bar\r\n';
      final dfCrlf = await CsvStream.readStream(Stream.value(crlfCsv));
      check(dfCrlf.rowCount).equals(2);
      check(dfCrlf['id'].toList()).deepEquals([1, 2]);
      check(dfCrlf['val'].toList()).deepEquals(['foo', 'bar']);

      const crCsv = 'id,val\r1,foo\r2,bar\r';
      final dfCr = await CsvStream.readStream(Stream.value(crCsv));
      check(dfCr.rowCount).equals(2);
      check(dfCr['id'].toList()).deepEquals([1, 2]);
      check(dfCr['val'].toList()).deepEquals(['foo', 'bar']);
    });

    test('handles header: false generating automatic col_i names', () async {
      const csv = '10,20\n30,40\n';
      final df = await CsvStream.readStream(Stream.value(csv), header: false);
      check(df.rowCount).equals(2);
      check(df.columnNames).deepEquals(['col_0', 'col_1']);
      check(df['col_0'].toList()).deepEquals([10, 30]);
      check(df['col_1'].toList()).deepEquals([20, 40]);
    });

    test('supports explicit columnNames and columnTypes', () async {
      const csv = '10\nnull\n20\n';
      final df = await CsvStream.readStream(
        Stream.value(csv),
        header: false,
        columnNames: ['val'],
        columnTypes: {'val': DataType.int32.nullable},
      );
      check(df.rowCount).equals(3);
      check(df['val'].toList()).deepEquals([10, null, 20]);
    });

    test('readByteChunks processes byte streams in chunks', () async {
      const raw = 'a,b\n1,2\n3,4\n5,6\n';
      final stream = Stream.value(utf8.encode(raw));
      final chunks = await CsvStream.readByteChunks(
        stream,
        chunkSize: 2,
      ).toList();
      check(chunks.length).equals(2);
      check(chunks[0].rowCount).equals(2);
      check(chunks[1].rowCount).equals(1);
    });

    test('handles empty CSV with only header row', () async {
      const csv = 'col1,col2\n';
      final df = await CsvStream.readStream(Stream.value(csv));
      check(df.rowCount).equals(0);
      check(df.columnNames).deepEquals(['col1', 'col2']);

      final chunks = await CsvStream.readChunks(
        Stream.value(csv),
        chunkSize: 10,
      ).toList();
      check(chunks.length).equals(1);
      check(chunks[0].rowCount).equals(0);
      check(chunks[0].columnNames).deepEquals(['col1', 'col2']);
    });

    test('handles final row without trailing newline', () async {
      const csv = 'x,y\n10,20';
      final df = await CsvStream.readStream(Stream.value(csv));
      check(df.rowCount).equals(1);
      check(df['x'].toList()).deepEquals([10]);
      check(df['y'].toList()).deepEquals([20]);
    });

    test('handles empty and trailing fields in row', () async {
      const csv = 'a,b,c\n1,,3\n,,4\n5,6,\n';
      final df = await CsvStream.readStream(Stream.value(csv));
      check(df.rowCount).equals(3);
      check(df['a'].toList()).deepEquals([1, null, 5]);
      check(df['b'].toList()).deepEquals([null, null, 6]);
      check(df['c'].toList()).deepEquals([3, 4, null]);
    });

    test('handles column with all null values and CRLF line breaks', () async {
      const csv = 'a,b\r\n1,\r\n2,\r\n';
      final df = await CsvStream.readStream(Stream.value(csv));
      check(df.rowCount).equals(2);
      check(df['a'].toList()).deepEquals([1, 2]);
      check(df['b'].toList()).deepEquals([null, null]);

      // Quoted field followed by CRLF and LF
      const quotedCrlf = 'a,b\r\n"hello","world"\r\n"foo","bar"\n';
      final dfQuoted = await CsvStream.readStream(Stream.value(quotedCrlf));
      check(dfQuoted.rowCount).equals(2);
      check(dfQuoted['a'].toList()).deepEquals(['hello', 'foo']);

      // Empty CSV with columnTypes
      const emptyHeader = 'x,y\n';
      final dfEmptyTyped = await CsvStream.readStream(
        Stream.value(emptyHeader),
        columnTypes: {'x': DataType.int32, 'y': DataType.string},
      );
      check(dfEmptyTyped.rowCount).equals(0);
      check(dfEmptyTyped['x'].type).equals(DataType.int32);

      // readChunks with header: false
      final chunksNoHeader = await CsvStream.readChunks(
        Stream.value('1,2\n3,4\n'),
        header: false,
        chunkSize: 1,
      ).toList();
      check(chunksNoHeader.length).equals(2);
      check(chunksNoHeader[0].columnNames).deepEquals(['col_0', 'col_1']);

      // Unescaped character after quote inside quotes transitions to unquoted
      final dfAfterQuote = await CsvStream.readStream(
        Stream.value('a,b\n"hello"world,2\n'),
      );
      check(dfAfterQuote['a'][0]).equals('helloworld');

      // Error forwarding through CsvStreamTransformer
      await check(
        CsvStream.readStream(
          Stream<String>.error(StateError('stream failure')),
        ),
      ).throws<StateError>();
    });

    test('handles final row ending with delimiter and no newline', () async {
      const csv = 'x,y\n10,';
      final df = await CsvStream.readStream(Stream.value(csv));
      check(df.rowCount).equals(1);
      check(df['x'].toList()).deepEquals([10]);
      check(df['y'].toList()).deepEquals([null]);
    });

    test('unterminated quote closes sink after emitting error', () async {
      final input = Stream.value('a,b\n1,"unterminated');
      final completer = Completer<void>();
      var errorReceived = false;

      input
          .transform(CsvStreamTransformer())
          .listen(
            (_) {},
            onError: (Object e) {
              errorReceived = true;
            },
            onDone: completer.complete,
            cancelOnError: false,
          );

      await completer.future;
      check(errorReceived).isTrue;
    });

    test(
      'preserves 64-bit integers and empty lines in single-column CSV',
      () async {
        const csv64 = 'id\n5000000000\n\n-5000000000\n';
        final df = await CsvStream.readStream(Stream.value(csv64));
        check(df.rowCount).equals(3);
        check(df['id'].type).equals(DataType.int64);
        check(df['id'].toList()).deepEquals([5000000000, null, -5000000000]);
      },
    );

    test(
      'preserves untrimmed strings when DataType.string is specified',
      () async {
        const csv = 'text\n  hello  \n  world\n\tindented\t\n';
        final df = await CsvStream.readStream(
          Stream.value(csv),
          columnTypes: {'text': DataType.string},
        );
        check(df.rowCount).equals(3);
        check(df['text'].toList())
            .deepEquals(['  hello  ', '  world', '\tindented\t']);
      },
    );

    test(
      'readChunks maintains consistent column types across chunks',
      () async {
        // Chunk 0 has only integers, chunk 1 introduces a string
        final rows = ['val\n', '1\n', '2\n', '3\n', '4\n'];
        final stream = Stream.fromIterable(rows);
        final chunks = await CsvStream.readChunks(
          stream,
          chunkSize: 2,
        ).toList();
        check(chunks.length).equals(2);
        check(chunks[0]['val'].type).equals(DataType.int32);
        check(chunks[1]['val'].type).equals(DataType.int32);
      },
    );

    test('validates separator and quoteChar in CsvStreamTransformer', () async {
      check(() => CsvStreamTransformer(separator: ',,'))
          .throws<ArgumentError>();
      check(() => CsvStreamTransformer(separator: '')).throws<ArgumentError>();
      check(() => CsvStreamTransformer(quoteChar: '""'))
          .throws<ArgumentError>();
      check(() => CsvStreamTransformer(quoteChar: '')).throws<ArgumentError>();
      await check(CsvStream.readStream(Stream.value(''), separator: ',,'))
          .throws<ArgumentError>();
    });

    test('readChunks does not lock all-null chunk into string and widens int to float64', () async {
      // Column 'a' is all null in chunk 1, then integers in chunk 2
      // Column 'b' is integers in chunk 1, then float in chunk 2
      const csv = 'a,b\n,\n,10\n42,20.5\n';
      final chunks = await CsvStream.readChunks(
        Stream.value(csv),
        chunkSize: 2,
      ).toList();
      check(chunks.length).equals(2);

      // Chunk 1: a is nulls, b has [null, 10] (int32)
      check(chunks[0]['a'].toList()).deepEquals([null, null]);
      check(chunks[0]['b'].type).equals(DataType.int32);
      check(chunks[0]['b'].toList()).deepEquals([null, 10]);

      // Chunk 2: a should infer int32 (not locked to string), b widens to float64
      check(chunks[1]['a'].type).equals(DataType.int32);
      check(chunks[1]['a'].toList()).deepEquals([42]);
      check(chunks[1]['b'].type).equals(DataType.float64);
      check(chunks[1]['b'].toList()).deepEquals([20.5]);
    });

    test('readChunks throws RangeError on non-positive chunkSize', () async {
      await check(
        CsvStream.readChunks(Stream.value('a\n1\n'), chunkSize: 0).toList(),
      ).throws<RangeError>();
      await check(
        CsvStream.readByteChunks(
          Stream.value(utf8.encode('a\n1\n')),
          chunkSize: -5,
        ).toList(),
      ).throws<RangeError>();
    });

    test(
      'header: true with explicit columnNames skips first CSV header row',
      () async {
        const csv = 'raw_a,raw_b\n1,2\n3,4\n';
        final streamDf = await CsvStream.readStream(
          Stream.value(csv),
          header: true,
          columnNames: ['x', 'y'],
        );
        check(streamDf.columnNames).deepEquals(['x', 'y']);
        check(streamDf.rowCount).equals(2);
        check(streamDf['x'].toList()).deepEquals([1, 3]);

        final chunks = await CsvStream.readChunks(
          Stream.value(csv),
          header: true,
          columnNames: ['x', 'y'],
          chunkSize: 10,
        ).toList();
        check(chunks.length).equals(1);
        check(chunks[0].columnNames).deepEquals(['x', 'y']);
        check(chunks[0]['x'].toList()).deepEquals([1, 3]);
      },
    );

    test('infers int64 across chunks and validates transformer separator/quoteChar', () async {
      const csv64 = 'n\n5000000000\n10\n';
      final chunks = await CsvStream.readChunks(
        Stream.value(csv64),
        chunkSize: 1,
      ).toList();
      check(chunks.length).equals(2);
      check(chunks[0]['n'].type).equals(DataType.int64);
      check(chunks[1]['n'].type).equals(DataType.int64);

      check(() => CsvStreamTransformer(separator: '"', quoteChar: '"'))
          .throws<ArgumentError>();
      check(() => CsvStreamTransformer(separator: '\n'))
          .throws<ArgumentError>();
      check(() => CsvStreamTransformer(quoteChar: '\r'))
          .throws<ArgumentError>();
      await check(
        CsvStream.readChunks(Stream.value('a\n1\n'), separator: '').toList(),
      ).throws<ArgumentError>();
    });

    test('readChunks handles explicit columnTypes with ragged rows and trailing all-null chunks', () async {
      const csv = 'a,b\n1,2\n3\n';
      final typedChunks = await CsvStream.readChunks(
        Stream.value(csv),
        chunkSize: 1,
        columnTypes: {'a': DataType.int32, 'b': DataType.int32},
      ).toList();
      check(typedChunks.length).equals(2);
      check(typedChunks[1]['a'].toList()).deepEquals([3]);
      check(typedChunks[1]['b'].toList()).deepEquals([null]);

      const trailingNullsCsv = 'x\n10\n\n';
      final inferredChunks = await CsvStream.readChunks(
        Stream.value(trailingNullsCsv),
        chunkSize: 1,
      ).toList();
      check(inferredChunks.length).equals(2);
      check(inferredChunks[0]['x'].type).equals(DataType.int32);
      check(inferredChunks[1]['x'].type).equals(DataType.int32);
      check(inferredChunks[1]['x'].toList()).deepEquals([null]);
    });

    test(
      'keeps hexadecimal-looking fields as strings and widens across chunks',
      () async {
        const csv = 'id,address\n1,0x1A\n2,-0xFF\n';
        final df = await CsvStream.readStream(Stream.value(csv));
        check(df['id'].type).equals(DataType.int32);
        check(df['address'].type).equals(DataType.string);
        check(df['address'].toList()).deepEquals(['0x1A', '-0xFF']);

        const chunkedCsv = 'code\n1\n0x1A\n';
        final chunks = await CsvStream.readChunks(
          Stream.value(chunkedCsv),
          chunkSize: 1,
        ).toList();
        check(chunks.length).equals(2);
        check(chunks[0]['code'].type).equals(DataType.int32);
        check(chunks[0]['code'].toList()).deepEquals([1]);
        check(chunks[1]['code'].type).equals(DataType.string);
        check(chunks[1]['code'].toList()).deepEquals(['0x1A']);
      },
    );
  });
}
