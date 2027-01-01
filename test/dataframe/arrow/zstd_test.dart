import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/src/dataframe/arrow/zstd.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('zstdDecompress reference RFC 8878 vectors', () {
    test('decodes empty, raw, RLE, LZ77, and Huffman+FSE frames from zstd CLI', () {
      const prose =
          'In mathematics, a matrix is a rectangular array or table of numbers, '
          'symbols, or expressions, arranged in rows and columns, which is used to '
          'represent a mathematical object or a property of such an object. '
          'Matrices are fundamental in linear algebra, numerical analysis, and '
          'computer graphics. ';
      final vectors = <({String b64, Uint8List expected})>[
        (b64: 'KLUv/SQAAQAAmenYUQ==', expected: Uint8List(0)),
        (
          b64: 'KLUv/QRYAQEASGVsbG8sIFpzdGFuZGFyZCBSRkMgODg3OCB3b3JsZCFGORWE',
          expected: Uint8List.fromList(
            utf8.encode('Hello, Zstandard RFC 8878 world!'),
          ),
        ),
        (
          b64: 'KLUv/QRYTQAAEEFBAQDvKsAC/AbhPw==',
          expected: Uint8List.fromList(List<int>.filled(500, 0x41)),
        ),
        (
          b64: 'KLUv/QRYtQEA1AJUaGUgcXVpY2sgYnJvd24gZm94IGp1bXBzIG92ZXIgdGhlIGxhenkgZG9nLiABAMUW/qoM1/yTEA==',
          expected: Uint8List.fromList(
            utf8.encode('The quick brown fox jumps over the lazy dog. ' * 40),
          ),
        ),
        (
          b64: 'KLUv/QRYLQYAVhArGJAlbQNfvTZapDHa1uzaJgzW7/JHZ+w0ByMAJQAjAFnCSWcCXUb4OtHHM++8ScV9S6VvNQ9Y7o9vosX2p4z98QEEQ2mymo1ixsBE7ySDxcPdOsD0mYcqjuihqVaigXKiiRoUzqEmGsMlwpW3VrHcB1hwt1GSmkAfm4Uwke9EbykBAW2+V1qJKo3rFmgxAz0LZ21Ch6jpYX63ebGsk87kKVRh7nydGZ/ZfK/OAwYAKYmyfgORcUZDHWXMWVIYhO626gyQPaSR',
          expected: Uint8List.fromList(utf8.encode(prose * 12)),
        ),
      ];

      for (final v in vectors) {
        final decoded = zstdDecompress(base64Decode(v.b64));
        check(decoded).deepEquals(v.expected);
      }
    });
  });

  group('zstdCompress and zstdDecompress round-trips', () {
    test(
      'round-trips empty, small, RLE, repetitive, and multi-block buffers',
      () {
        final cases = <Uint8List>[
          Uint8List(0),
          Uint8List.fromList([42]),
          Uint8List.fromList(utf8.encode('short text')),
          Uint8List(1000)..fillRange(0, 1000, 0x5A),
          Uint8List.fromList(
            utf8.encode('columnar-arrow-zstd-payload-0123456789 ' * 200),
          ),
          // > 128 KB multi-block payload spanning block boundaries
          Uint8List.fromList([
            for (var i = 0; i < 160000; i++) (i % 97) ^ ((i ~/ 97) & 0x0F),
          ]),
        ];

        for (final data in cases) {
          final withChecksum = zstdCompress(data);
          check(zstdDecompress(withChecksum)).deepEquals(data);

          final noChecksum = zstdCompress(data, checksum: false);
          check(zstdDecompress(noChecksum)).deepEquals(data);
        }

        // Repetitive payload should actually compress meaningfully.
        final repetitive = Uint8List.fromList(
          utf8.encode('alpha,beta,gamma,delta,epsilon\n' * 200),
        );
        final compressed = zstdCompress(repetitive);
        check(compressed.length).isLessThan(repetitive.length ~/ 4);
        check(zstdDecompress(compressed)).deepEquals(repetitive);
      },
    );

    test('falls back cleanly on incompressible random bytes', () {
      final rng = math.Random(12345);
      final noise = Uint8List.fromList([
        for (var i = 0; i < 4096; i++) rng.nextInt(256),
      ]);
      final encoded = zstdCompress(noise);
      check(zstdDecompress(encoded)).deepEquals(noise);
    });

    test('handles concatenated frames and skippable frames', () {
      final f1 = zstdCompress(Uint8List.fromList(utf8.encode('part-1-')));
      final skippable = Uint8List.fromList([
        0x50, 0x2A, 0x4D, 0x18, // skippable magic 0x184D2A50
        0x03, 0x00, 0x00, 0x00, // 3 bytes payload
        0xAA, 0xBB, 0xCC,
      ]);
      final f2 = zstdCompress(Uint8List.fromList(utf8.encode('part-2')));
      final combined = Uint8List.fromList([...f1, ...skippable, ...f2]);
      check(utf8.decode(zstdDecompress(combined))).equals('part-1-part-2');
    });

    test('rejects invalid, corrupted, or dictionary frames', () {
      check(() => zstdDecompress(Uint8List(0))).throws<FormatException>();
      check(() => zstdDecompress(Uint8List.fromList([0, 1, 2, 3])))
          .throws<FormatException>();

      final valid = zstdCompress(Uint8List.fromList(utf8.encode('checksum!')));
      final badChecksum = Uint8List.fromList(valid);
      badChecksum[badChecksum.length - 1] ^= 0xFF;
      check(() => zstdDecompress(badChecksum)).throws<FormatException>();

      // Frame with non-zero 1-byte Dictionary_ID (dictIdFlag = 1, singleSeg = 1)
      final dictFrame = Uint8List.fromList([
        0x28, 0xB5, 0x2F, 0xFD,
        0x21, // singleSegment=1, dictIdFlag=1
        0x07, // dictId = 7
        0x00, // content size = 0
        0x01, 0x00, 0x00,
      ]);
      check(() => zstdDecompress(dictFrame)).throws<UnsupportedError>();

      // Frame with 8-byte Frame_Content_Size (fcsFlag = 3, singleSegment = 1)
      final fcs8Ok = Uint8List.fromList([
        0x28, 0xB5, 0x2F, 0xFD,
        0xE0, // fcsFlag=3 (bits 6..7), singleSegment=1 (bit 5)
        0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, // content size = 3
        0x19, 0x00, 0x00, // last=1, raw block (type=0), size=3 => (3<<3)|1 = 25
        0x61, 0x62, 0x63, // "abc"
      ]);
      check(utf8.decode(zstdDecompress(fcs8Ok))).equals('abc');

      // Content size mismatch throws FormatException
      final fcsMismatch = Uint8List.fromList([
        0x28, 0xB5, 0x2F, 0xFD,
        0x20, // singleSegment=1, 1-byte FCS
        0x05, // claims 5 bytes
        0x19, 0x00, 0x00, // raw block of 3 bytes
        0x61, 0x62, 0x63,
      ]);
      check(() => zstdDecompress(fcsMismatch)).throws<FormatException>();

      // Compressed block with 0 sequences + RLE literals (type=1, sizeFormat=0)
      final rleZeroSeq = Uint8List.fromList([
        0x28, 0xB5, 0x2F, 0xFD,
        0x20, 0x04, // singleSegment=1, FCS=4
        0x1D,
        0x00,
        0x00, // last=1, compressed block (type=2), size=3 => (3<<3)|(2<<1)|1=29
        0x41, // RLE literals: litType=1, sizeFormat=0, regenSize=4 => (4<<3)|1 = 33 -> wait: (4<<3)|1=0x21
        0x5A, // byte 'Z'
        0x00, // numSeq = 0
      ]);
      rleZeroSeq[9] = 0x21; // (4 << 3) | 1
      check(utf8.decode(zstdDecompress(rleZeroSeq))).equals('ZZZZ');
    });

    test('round-trips large 3-byte literal headers, RLE literals with matches, and repeat offsets', () {
      // 5000 random bytes + 2000 repeated tail forces 3-byte literal header (>4095)
      final rng = math.Random(99);
      final bigLit = BytesBuilder();
      for (var i = 0; i < 5000; i++) {
        bigLit.addByte(rng.nextInt(256));
      }
      final tail = List<int>.generate(256, (i) => i & 0xFF);
      for (var r = 0; r < 8; r++) {
        bigLit.add(tail);
      }
      final bigBytes = bigLit.takeBytes();
      check(zstdDecompress(zstdCompress(bigBytes))).deepEquals(bigBytes);

      // Long single-byte literal prefix + match exercises RLE literals inside compressed block
      final rleMix = BytesBuilder()
        ..add(List<int>.filled(100, 0x42))
        ..add(List<int>.filled(100, 0x42));
      final rleBytes = rleMix.takeBytes();
      check(zstdDecompress(zstdCompress(rleBytes))).deepEquals(rleBytes);

      // Alternating patterns with zero-length literal gaps exercise repeat offset adjustments
      final repPattern = BytesBuilder();
      for (var i = 0; i < 40; i++) {
        repPattern
          ..add(utf8.encode('ABCD1234'))
          ..add(utf8.encode('WXYZ5678'))
          ..add(utf8.encode('ABCD1234'))
          ..add(utf8.encode('ABCD1234'));
      }
      final repBytes = repPattern.takeBytes();
      check(zstdDecompress(zstdCompress(repBytes))).deepEquals(repBytes);
    });
  });

  group('ArrowIpc with ArrowCompression.zstd', () {
    test('round-trips stream and file formats with Zstd compression', () {
      const n = 500;
      final df = DataFrame.fromColumns({
        'id': [for (var i = 0; i < n; i++) i],
        'category': [for (var i = 0; i < n; i++) 'region_${i % 5}'],
        'value': [
          for (var i = 0; i < n; i++)
            if (i % 20 == 0) null else (i % 7) * 1.5,
        ],
        'flag': [for (var i = 0; i < n; i++) i.isEven],
      });

      for (final format in ArrowFormat.values) {
        final raw = ArrowIpc.encode(df, format: format);
        final zstdBytes = ArrowIpc.encode(
          df,
          format: format,
          compression: ArrowCompression.zstd,
        );
        check(zstdBytes.length).isLessThan(raw.length);

        final decoded = ArrowIpc.decode(zstdBytes);
        check(decoded.rowCount).equals(n);
        check(decoded.columnNames).deepEquals(df.columnNames);
        check(decoded['id'].toList()).deepEquals(df['id'].toList());
        check(decoded['category'].toList()).deepEquals(df['category'].toList());
        check(decoded['value'].toList()).deepEquals(df['value'].toList());
        check(decoded['flag'].toList()).deepEquals(df['flag'].toList());
      }
    });
  });
}
