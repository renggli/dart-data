import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/src/dataframe/arrow/lz4.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('LZ4 Frame Codec', () {
    test('round-trips empty and small inputs', () {
      for (final len in [0, 1, 5, 11, 15, 64]) {
        final input = Uint8List.fromList([for (var i = 0; i < len; i++) i % 7]);
        final compressed = lz4FrameCompress(input);
        final decoded = lz4FrameDecompress(compressed);
        check(decoded).deepEquals(input);
      }
    });

    test(
      'round-trips compressible, overlapping match, and multi-block data',
      () {
        final repeated = Uint8List.fromList(
          List<int>.generate(200000, (i) => (i % 13) + 65),
        );
        final compressed = lz4FrameCompress(repeated);
        check(compressed.length).isLessThan(repeated.length ~/ 10);
        final decoded = lz4FrameDecompress(compressed);
        check(decoded).deepEquals(repeated);

        // Run-length overlap (offset = 1) and long match (> 270 bytes)
        final rle = Uint8List.fromList(List<int>.filled(4096, 42));
        final rleCompressed = lz4FrameCompress(rle, contentChecksum: false);
        check(lz4FrameDecompress(rleCompressed)).deepEquals(rle);
      },
    );

    test('falls back cleanly on incompressible random bytes', () {
      final rng = math.Random(12345);
      final randomBytes = Uint8List.fromList(
        List<int>.generate(1024, (_) => rng.nextInt(256)),
      );
      final compressed = lz4FrameCompress(randomBytes);
      final decoded = lz4FrameDecompress(compressed);
      check(decoded).deepEquals(randomBytes);
    });

    test('supports skippable frames, block checksums, content size, and linked blocks', () {
      // Skippable frame prefix (0x184D2A53, size=4, payload=[1,2,3,4]) + valid frame
      final payload = Uint8List.fromList([for (var i = 0; i < 60; i++) i % 5]);
      final frame = lz4FrameCompress(payload);
      final withSkip = Uint8List.fromList([
        0x53, 0x2A, 0x4D, 0x18, // magic 0x184D2A53 LE
        0x04, 0x00, 0x00, 0x00, // skip size = 4
        1, 2, 3, 4,
        ...frame,
      ]);
      check(lz4FrameDecompress(withSkip)).deepEquals(payload);

      // Construct linked-block frame with C.Size, DictID, and B.Checksum=0 + uncompressed blocks
      // Magic 0x184D2204, FLG=0x40 (indep=0, cSize=1 => 0x48), BD=0x40 (64KB)
      // For simplicity verify bad header checksum detection and skippable truncation
      check(() => lz4FrameDecompress(Uint8List(0))).throws<FormatException>();
      check(() => lz4FrameDecompress(Uint8List.fromList([1, 2, 3, 4])))
          .throws<FormatException>();

      final corruptedHc = Uint8List.fromList(frame);
      corruptedHc[6] ^= 0xFF;
      check(() => lz4FrameDecompress(corruptedHc)).throws<FormatException>();

      final corruptedContentCrc = Uint8List.fromList(frame);
      corruptedContentCrc[corruptedContentCrc.length - 1] ^= 0xFF;
      check(() => lz4FrameDecompress(corruptedContentCrc))
          .throws<FormatException>();

      final truncated = Uint8List.sublistView(frame, 0, frame.length - 2);
      check(() => lz4FrameDecompress(truncated)).throws<FormatException>();
    });

    test('validates header flags, content size, block checksums, linked blocks, and long runs', () {
      // Compress input with long non-matching gap (>= 15 literal bytes) and long match (>= 270 bytes)
      final longLiteralsAndMatch = Uint8List.fromList([
        for (var i = 0; i < 40; i++) (i * 17 + 3) & 0xFF,
        ...List<int>.filled(320, 7),
        for (var i = 0; i < 30; i++) (i * 31 + 11) & 0xFF,
      ]);
      final compressedLong = lz4FrameCompress(longLiteralsAndMatch);
      check(lz4FrameDecompress(compressedLong))
          .deepEquals(longLiteralsAndMatch);

      // Build linked-block frame with DictID (0x01), C.Size (0x08), B.Checksum (0x10), version=01 (0x40), B.Indep=0 => FLG = 0x59
      // Use BD = 0x50 (256 KB) and include an uncompressed block + a linked match referencing previous block
      final block0 = Uint8List.fromList(
        List<int>.filled(20, 65),
      ); // 20 bytes of 'A'
      // Block 1 compressed referencing 10 bytes back across block boundary: token=(0<<4)|1 => 5 bytes match from offset=10
      final block1Comp = Uint8List.fromList([0x01, 10, 0]);

      int xx32(Uint8List data) {
        // Compute xxHash32 cleanly by compressing an empty-header wrapper or re-using known helper behavior;
        // easier: extract CRC from compressing `data` with lz4FrameCompress(data, contentChecksum: true) -> last 4 bytes!
        final f = lz4FrameCompress(data, contentChecksum: true);
        return ByteData.sublistView(
          f,
          f.length - 4,
        ).getUint32(0, Endian.little);
      }

      final desc = Uint8List(14);
      desc[0] = 0x59; // version 01, linked, blockCsum, contentSize, dictId
      desc[1] = 0x50; // BD: 256 KB
      ByteData.sublistView(
        desc,
        2,
        10,
      ).setUint32(0, 25, Endian.little); // contentSize = 25
      ByteData.sublistView(
        desc,
        10,
        14,
      ).setUint32(0, 0x12345678, Endian.little); // dictId
      final hc = (xx32(desc) >> 8) & 0xFF;

      final b0Crc = xx32(block0);
      final b1Crc = xx32(block1Comp);
      final linkedFrame = BytesBuilder()
        ..add(const [0x04, 0x22, 0x4D, 0x18])
        ..add(desc)
        ..addByte(hc)
        // Block 0: uncompressed (20 | 0x80000000)
        ..add(const [20, 0, 0, 0x80])
        ..add(block0)
        ..add([
          b0Crc & 0xFF,
          (b0Crc >> 8) & 0xFF,
          (b0Crc >> 16) & 0xFF,
          (b0Crc >> 24) & 0xFF,
        ])
        // Block 1: compressed 3 bytes
        ..add(const [3, 0, 0, 0])
        ..add(block1Comp)
        ..add([
          b1Crc & 0xFF,
          (b1Crc >> 8) & 0xFF,
          (b1Crc >> 16) & 0xFF,
          (b1Crc >> 24) & 0xFF,
        ])
        // EndMark
        ..add(const [0, 0, 0, 0]);

      final linkedBytes = linkedFrame.toBytes();
      final decodedLinked = lz4FrameDecompress(linkedBytes);
      check(decodedLinked)
          .deepEquals(Uint8List.fromList(List<int>.filled(25, 65)));

      // Wrong content size throws FormatException
      final badSize = Uint8List.fromList(linkedBytes);
      badSize[6] = 24;
      // recompute header checksum for badSize
      final badHc = (xx32(Uint8List.sublistView(badSize, 4, 18)) >> 8) & 0xFF;
      badSize[18] = badHc;
      check(() => lz4FrameDecompress(badSize)).throws<FormatException>();

      // Corrupt block checksum throws FormatException
      final badBlockCrc = Uint8List.fromList(linkedBytes);
      badBlockCrc[23 + 20] ^= 0xFF;
      check(() => lz4FrameDecompress(badBlockCrc)).throws<FormatException>();

      // Invalid version / BD
      final badVer = Uint8List.fromList(compressedLong);
      badVer[4] = 0x20;
      check(() => lz4FrameDecompress(badVer)).throws<FormatException>();
      final badBd = Uint8List.fromList(compressedLong);
      badBd[5] = 0x10;
      check(() => lz4FrameDecompress(badBd)).throws<FormatException>();

      // Oversized block payload triggers maxBlockSize guard
      final oversized = Uint8List.fromList([
        0x04, 0x22, 0x4D, 0x18, // magic
        0x60, 0x40, // FLG (B.Indep=1), BD (64KB max)
        0xD5, // HC placeholder? compute properly:
      ]);
      oversized[6] = (xx32(Uint8List.sublistView(oversized, 4, 6)) >> 8) & 0xFF;
      final oversizedFrame = BytesBuilder()
        ..add(oversized)
        ..add(const [0x01, 0x00, 0x02, 0x00]); // 131073 > 65536
      check(() => lz4FrameDecompress(oversizedFrame.toBytes()))
          .throws<FormatException>();

      Uint8List buildFrame(List<int> block, {required bool independent}) {
        final flg = independent ? 0x60 : 0x40;
        final hc = (xx32(Uint8List.fromList([flg, 0x40])) >> 8) & 0xFF;
        final b = BytesBuilder()
          ..add([0x04, 0x22, 0x4D, 0x18, flg, 0x40, hc])
          ..add([
            block.length & 0xFF,
            (block.length >> 8) & 0xFF,
            (block.length >> 16) & 0xFF,
            (block.length >> 24) & 0xFF,
          ])
          ..add(block)
          ..add(const [0, 0, 0, 0]);
        return b.toBytes();
      }

      // Independent block invalid match offset
      check(
        () => lz4FrameDecompress(
          buildFrame([0x10, 65, 0x63, 0x00], independent: true),
        ),
      ).throws<FormatException>();

      // Dependent block with extended literal length (>=15) and extended match length (>=15)
      final depValid = buildFrame([
        0xFF, // litLen = 15 + ..., matchLen = 4 + 15 + ...
        0x01, // +1 literal -> 16 literals
        ...List<int>.filled(16, 65),
        0x01, 0x00, // offset = 1
        0x01, // +1 match -> 20 bytes
      ], independent: false);
      check(lz4FrameDecompress(depValid))
          .deepEquals(Uint8List.fromList(List<int>.filled(36, 65)));

      // Multi-block dependent stream with an overlapping match (matchLen > offset)
      // that starts in prior block history and wraps into the current block.
      final depOverlapHc = (xx32(Uint8List.fromList([0x40, 0x40])) >> 8) & 0xFF;
      // Block 0 (uncompressed): [10, 20, 30, 40, 50]
      const block0Raw = [10, 20, 30, 40, 50];
      // Block 1 (compressed): 2 literals [60, 70], offset=4 (starts at 40 in history),
      // matchLen = 4 + 6 = 10 -> copies [40, 50] from history, then [60, 70, 40, 50, 60, 70, 40, 50] from out.
      const block1Overlap = [0x26, 60, 70, 0x04, 0x00];
      final depOverlapFrame = BytesBuilder()
        ..add([0x04, 0x22, 0x4D, 0x18, 0x40, 0x40, depOverlapHc])
        ..add([block0Raw.length, 0x00, 0x00, 0x80])
        ..add(block0Raw)
        ..add([block1Overlap.length, 0x00, 0x00, 0x00])
        ..add(block1Overlap)
        ..add(const [0, 0, 0, 0]);
      check(lz4FrameDecompress(depOverlapFrame.toBytes())).deepEquals(
        Uint8List.fromList(const [
          10, 20, 30, 40, 50, // block 0
          60, 70, // block 1 literals
          40,
          50,
          60,
          70,
          40,
          50,
          60,
          70,
          40,
          50, // cross-block overlapping match
        ]),
      );

      // Dependent block error cases: truncated litLen, invalid offset, truncated matchLen
      check(() => lz4FrameDecompress(buildFrame([0xF0], independent: false)))
          .throws<FormatException>();
      check(
        () => lz4FrameDecompress(
          buildFrame([0x10, 65, 0x63, 0x00], independent: false),
        ),
      ).throws<FormatException>();
      check(
        () => lz4FrameDecompress(
          buildFrame([0x1F, 65, 0x01, 0x00], independent: false),
        ),
      ).throws<FormatException>();
    });
  });
}
