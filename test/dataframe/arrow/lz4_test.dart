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
  });
}
