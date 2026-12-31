import 'dart:typed_data';

const int _zstdMagic = 0xFD2FB528;
const int _zstdSkippableMask = 0xFFFFFFF0;
const int _zstdSkippablePrefix = 0x184D2A50;
const int _zstdMaxBlockSize = 128 * 1024; // 128 KB per RFC 8878

// Predefined FSE distributions from RFC 8878 Section 3.1.1.3.2.2.
const int _predefLlLog = 6;
const List<int> _predefLlNorm = [
  4,
  3,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  1,
  1,
  1,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  2,
  3,
  2,
  1,
  1,
  1,
  1,
  1,
  -1,
  -1,
  -1,
  -1,
];

const int _predefOfLog = 5;
const List<int> _predefOfNorm = [
  1,
  1,
  1,
  1,
  1,
  1,
  2,
  2,
  2,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  -1,
  -1,
  -1,
  -1,
  -1,
];

const int _predefMlLog = 6;
const List<int> _predefMlNorm = [
  1,
  4,
  3,
  2,
  2,
  2,
  2,
  2,
  2,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  1,
  -1,
  -1,
  -1,
  -1,
  -1,
  -1,
  -1,
];

// Literal length code baselines and extra bits (RFC 8878 Table 3).
const List<int> _llBaseline = [
  0,
  1,
  2,
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
  18,
  20,
  22,
  24,
  28,
  32,
  40,
  48,
  64,
  128,
  256,
  512,
  1024,
  2048,
  4096,
  8192,
  16384,
  32768,
  65536,
];
const List<int> _llExtraBits = [
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  1,
  1,
  1,
  1,
  2,
  2,
  3,
  3,
  4,
  6,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
];

// Match length code baselines and extra bits (RFC 8878 Table 4).
const List<int> _mlBaseline = [
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
  17,
  18,
  19,
  20,
  21,
  22,
  23,
  24,
  25,
  26,
  27,
  28,
  29,
  30,
  31,
  32,
  33,
  34,
  35,
  37,
  39,
  41,
  43,
  47,
  51,
  59,
  67,
  83,
  99,
  131,
  259,
  515,
  1027,
  2051,
  4099,
  8195,
  16387,
  32771,
  65539,
];
const List<int> _mlExtraBits = [
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  0,
  1,
  1,
  1,
  1,
  2,
  2,
  3,
  3,
  4,
  4,
  5,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
];

final _FseDecodeTable _predefLlDecode = _buildFseDecodeTable(
  _predefLlNorm,
  _predefLlLog,
);
final _FseDecodeTable _predefOfDecode = _buildFseDecodeTable(
  _predefOfNorm,
  _predefOfLog,
);
final _FseDecodeTable _predefMlDecode = _buildFseDecodeTable(
  _predefMlNorm,
  _predefMlLog,
);

final _FseEncodeTable _predefLlEncode = _buildFseEncodeTable(_predefLlDecode);
final _FseEncodeTable _predefOfEncode = _buildFseEncodeTable(_predefOfDecode);
final _FseEncodeTable _predefMlEncode = _buildFseEncodeTable(_predefMlDecode);

/// Compresses [input] into an RFC 8878 Zstandard frame byte buffer.
///
/// Emits a single-segment Zstandard frame with an optional XXH64 content
/// [checksum]. Uses RLE blocks for uniform runs, LZ77 + predefined-FSE
/// compressed blocks for structured data, and falls back to raw blocks when
/// incompressible.
Uint8List zstdCompress(Uint8List input, {bool checksum = true}) {
  final out = BytesBuilder(copy: false);

  // Magic number (0xFD2FB528 LE)
  out.add(const [0x28, 0xB5, 0x2F, 0xFD]);

  // Frame Header Descriptor: Single_Segment_Flag = 1 (0x20),
  // Content_Checksum_Flag = checksum ? 0x04 : 0.
  final len = input.length;
  final int fcsFlag;
  if (len <= 255) {
    fcsFlag = 0; // 1 byte
  } else if (len <= 65535 + 256) {
    fcsFlag = 1; // 2 bytes (len - 256)
  } else {
    fcsFlag = 2; // 4 bytes
  }
  final fhd = (fcsFlag << 6) | 0x20 | (checksum ? 0x04 : 0x00);
  out.addByte(fhd);

  // Frame_Content_Size
  if (fcsFlag == 0) {
    out.addByte(len);
  } else if (fcsFlag == 1) {
    final v = len - 256;
    out.add([v & 0xFF, (v >> 8) & 0xFF]);
  } else {
    out.add([
      len & 0xFF,
      (len >> 8) & 0xFF,
      (len >> 16) & 0xFF,
      (len >> 24) & 0xFF,
    ]);
  }

  if (len == 0) {
    // Emit a single empty raw block with Last_Block = 1.
    out.add(const [0x01, 0x00, 0x00]);
  } else {
    final repOff = [1, 4, 8];
    var pos = 0;
    while (pos < len) {
      final blockEnd = (pos + _zstdMaxBlockSize < len)
          ? pos + _zstdMaxBlockSize
          : len;
      final blockLen = blockEnd - pos;
      final isLast = blockEnd == len;

      // 1. Check uniform RLE block.
      final firstByte = input[pos];
      var isRle = blockLen >= 4;
      if (isRle) {
        for (var i = pos + 1; i < blockEnd; i++) {
          if (input[i] != firstByte) {
            isRle = false;
            break;
          }
        }
      }
      if (isRle) {
        _writeBlockHeader(out, isLast: isLast, blockType: 1, size: blockLen);
        out.addByte(firstByte);
        pos = blockEnd;
        continue;
      }

      // 2. Try LZ77 + predefined FSE compressed block.
      final savedRep = [repOff[0], repOff[1], repOff[2]];
      final compressed = _compressBlock(input, pos, blockLen, repOff);
      if (compressed != null && compressed.length < blockLen) {
        _writeBlockHeader(
          out,
          isLast: isLast,
          blockType: 2,
          size: compressed.length,
        );
        out.add(compressed);
      } else {
        // Restore repeat offsets because raw blocks do not update them.
        repOff[0] = savedRep[0];
        repOff[1] = savedRep[1];
        repOff[2] = savedRep[2];
        _writeBlockHeader(out, isLast: isLast, blockType: 0, size: blockLen);
        out.add(Uint8List.sublistView(input, pos, blockEnd));
      }
      pos = blockEnd;
    }
  }

  if (checksum) {
    final hash = _xxHash64Low32(input, 0, input.length);
    out.add([
      hash & 0xFF,
      (hash >>> 8) & 0xFF,
      (hash >>> 16) & 0xFF,
      (hash >>> 24) & 0xFF,
    ]);
  }

  return out.takeBytes();
}

/// Decompresses an RFC 8878 Zstandard frame (or concatenated / skippable
/// frames) byte buffer back into its original uncompressed bytes.
///
/// Supports raw, RLE, and compressed blocks, raw/RLE/Huffman/treeless literals,
/// predefined/RLE/FSE/repeat sequence tables, repeat offsets, and XXH64 content
/// checksum verification. Throws [FormatException] on corrupted or truncated
/// input, and [UnsupportedError] if an external dictionary ID is required.
Uint8List zstdDecompress(Uint8List input) {
  if (input.isEmpty) {
    throw const FormatException('Empty Zstandard input.');
  }

  final totalOut = BytesBuilder(copy: false);
  var pos = 0;

  while (pos < input.length) {
    if (pos + 4 > input.length) {
      throw const FormatException('Truncated Zstandard frame magic.');
    }
    final magic = _readUint32LE(input, pos);
    pos += 4;

    if ((magic & _zstdSkippableMask) == _zstdSkippablePrefix) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated Zstandard skippable frame.');
      }
      final skipSize = _readUint32LE(input, pos);
      pos += 4;
      if (pos + skipSize > input.length) {
        throw const FormatException(
          'Truncated Zstandard skippable frame payload.',
        );
      }
      pos += skipSize;
      continue;
    }

    if (magic != _zstdMagic) {
      throw FormatException(
        'Invalid Zstandard frame magic: 0x${magic.toRadixString(16)}.',
      );
    }

    if (pos >= input.length) {
      throw const FormatException('Truncated Zstandard frame header.');
    }
    final fhd = input[pos++];
    final fcsFlag = (fhd >> 6) & 3;
    final singleSegment = (fhd & 0x20) != 0;
    final reserved = (fhd & 0x08) != 0;
    final contentChecksum = (fhd & 0x04) != 0;
    final dictIdFlag = fhd & 3;
    if (reserved) {
      throw const FormatException('Non-zero reserved bit in Zstandard header.');
    }

    int? windowSize;
    if (!singleSegment) {
      if (pos >= input.length) {
        throw const FormatException('Truncated Zstandard window descriptor.');
      }
      final wd = input[pos++];
      final exp = wd >> 3;
      final mantissa = wd & 7;
      final base = 1 << (10 + exp);
      windowSize = base + (base >>> 3) * mantissa;
    }

    final dictIdBytes = switch (dictIdFlag) {
      0 => 0,
      1 => 1,
      2 => 2,
      _ => 4,
    };
    if (pos + dictIdBytes > input.length) {
      throw const FormatException('Truncated Zstandard dictionary ID.');
    }
    var dictId = 0;
    for (var i = 0; i < dictIdBytes; i++) {
      dictId |= input[pos++] << (8 * i);
    }
    if (dictId != 0) {
      throw UnsupportedError(
        'External Zstandard dictionary (id: $dictId) is not supported.',
      );
    }

    int? frameContentSize;
    if (fcsFlag == 0) {
      if (singleSegment) {
        if (pos >= input.length) {
          throw const FormatException('Truncated Zstandard content size.');
        }
        frameContentSize = input[pos++];
      }
    } else if (fcsFlag == 1) {
      if (pos + 2 > input.length) {
        throw const FormatException('Truncated Zstandard content size.');
      }
      frameContentSize = (input[pos] | (input[pos + 1] << 8)) + 256;
      pos += 2;
    } else if (fcsFlag == 2) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated Zstandard content size.');
      }
      frameContentSize = _readUint32LE(input, pos);
      pos += 4;
    } else {
      if (pos + 8 > input.length) {
        throw const FormatException('Truncated Zstandard content size.');
      }
      final lo = _readUint32LE(input, pos);
      final hi = _readUint32LE(input, pos + 4);
      frameContentSize = hi * 4294967296 + lo;
      pos += 8;
    }
    windowSize ??= frameContentSize ?? _zstdMaxBlockSize;

    final frameOut = BytesBuilder(copy: false);
    // Keep a rolling history buffer of already-decoded frame bytes for match
    // back-references across blocks.
    final history = <int>[];
    final repOff = [1, 4, 8];
    _HuffmanTable? prevHuff;
    _FseDecodeTable? prevLlTable;
    _FseDecodeTable? prevOfTable;
    _FseDecodeTable? prevMlTable;

    var lastBlock = false;
    while (!lastBlock) {
      if (pos + 3 > input.length) {
        throw const FormatException('Truncated Zstandard block header.');
      }
      final bh = input[pos] | (input[pos + 1] << 8) | (input[pos + 2] << 16);
      pos += 3;
      lastBlock = (bh & 1) == 1;
      final blockType = (bh >> 1) & 3;
      final blockSize = bh >> 3;

      if (blockType == 0) {
        // Raw block
        if (pos + blockSize > input.length) {
          throw const FormatException('Truncated Zstandard raw block.');
        }
        final slice = Uint8List.sublistView(input, pos, pos + blockSize);
        frameOut.add(slice);
        history.addAll(slice);
        pos += blockSize;
      } else if (blockType == 1) {
        // RLE block
        if (pos >= input.length) {
          throw const FormatException('Truncated Zstandard RLE block.');
        }
        final b = input[pos++];
        final filled = Uint8List(blockSize)..fillRange(0, blockSize, b);
        frameOut.add(filled);
        history.addAll(filled);
      } else if (blockType == 2) {
        // Compressed block
        if (pos + blockSize > input.length) {
          throw const FormatException('Truncated Zstandard compressed block.');
        }
        final blockEnd = pos + blockSize;
        final decoded = _decompressBlock(
          input,
          pos,
          blockEnd,
          history,
          repOff,
          prevHuff,
          prevLlTable,
          prevOfTable,
          prevMlTable,
        );
        prevHuff = decoded.huff;
        prevLlTable = decoded.llTable;
        prevOfTable = decoded.ofTable;
        prevMlTable = decoded.mlTable;
        frameOut.add(decoded.bytes);
        pos = blockEnd;
      } else {
        throw const FormatException('Reserved Zstandard block type (3).');
      }
    }

    final frameBytes = frameOut.takeBytes();
    if (frameContentSize != null && frameBytes.length != frameContentSize) {
      throw FormatException(
        'Zstandard frame content size mismatch: expected $frameContentSize, '
        'got ${frameBytes.length}.',
      );
    }

    if (contentChecksum) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated Zstandard content checksum.');
      }
      final expected = _readUint32LE(input, pos);
      pos += 4;
      final actual = _xxHash64Low32(frameBytes, 0, frameBytes.length);
      if (actual != expected) {
        throw FormatException(
          'Zstandard content checksum mismatch: expected '
          '0x${expected.toRadixString(16)}, got 0x${actual.toRadixString(16)}.',
        );
      }
    }

    totalOut.add(frameBytes);
  }

  return totalOut.takeBytes();
}

void _writeBlockHeader(
  BytesBuilder out, {
  required bool isLast,
  required int blockType,
  required int size,
}) {
  final bh = (isLast ? 1 : 0) | (blockType << 1) | (size << 3);
  out.add([bh & 0xFF, (bh >> 8) & 0xFF, (bh >> 16) & 0xFF]);
}

// ---------------------------------------------------------------------------
// Compressed Block Encoder (LZ77 + Predefined FSE)
// ---------------------------------------------------------------------------

final class _ZstdSequence {
  const new({
    required this.litLen,
    required this.matchLen,
    required this.ofValue,
  });

  final int litLen;
  final int matchLen;
  final int ofValue;
}

Uint8List? _compressBlock(
  Uint8List src,
  int start,
  int length,
  List<int> repOff,
) {
  if (length < 16) return null;
  final end = start + length;
  final hashTable = Int32List(1 << 13)..fillRange(0, 1 << 13, -1);

  final literals = BytesBuilder(copy: false);
  final sequences = <_ZstdSequence>[];
  var anchor = start;
  var pos = start;
  final limit = end - 5;

  while (pos < limit) {
    var bestLen = 0;
    var bestOff = 0;

    // 1. Check repeat offsets first for compact encoding.
    final litLenNow = pos - anchor;
    for (var r = 0; r < 3; r++) {
      final off = repOff[r];
      final ref = pos - off;
      if (ref >= 0 &&
          ref >= pos - _zstdMaxBlockSize &&
          src[ref] == src[pos] &&
          src[ref + 1] == src[pos + 1] &&
          src[ref + 2] == src[pos + 2]) {
        var mLen = 3;
        while (pos + mLen < end && src[ref + mLen] == src[pos + mLen]) {
          mLen++;
        }
        if (mLen > bestLen) {
          bestLen = mLen;
          bestOff = off;
        }
      }
    }

    // 2. Hash-table lookup for 4-byte match.
    final h = _hash4(src, pos);
    final candidate = hashTable[h];
    hashTable[h] = pos;
    if (candidate >= 0 &&
        pos - candidate <= _zstdMaxBlockSize &&
        pos - candidate > 0 &&
        src[candidate] == src[pos] &&
        src[candidate + 1] == src[pos + 1] &&
        src[candidate + 2] == src[pos + 2] &&
        src[candidate + 3] == src[pos + 3]) {
      var mLen = 4;
      while (pos + mLen < end && src[candidate + mLen] == src[pos + mLen]) {
        mLen++;
      }
      if (mLen > bestLen) {
        bestLen = mLen;
        bestOff = pos - candidate;
      }
    }

    if (bestLen >= 3 && bestOff > 0) {
      // Emit literals [anchor, pos).
      if (litLenNow > 0) {
        literals.add(Uint8List.sublistView(src, anchor, pos));
      }

      // Compute RFC 8878 offset_value and update repeat offsets.
      final int ofValue;
      if (litLenNow > 0) {
        if (bestOff == repOff[0]) {
          ofValue = 1;
        } else if (bestOff == repOff[1]) {
          ofValue = 2;
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        } else if (bestOff == repOff[2]) {
          ofValue = 3;
          repOff[2] = repOff[1];
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        } else {
          ofValue = bestOff + 3;
          repOff[2] = repOff[1];
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        }
      } else {
        if (bestOff == repOff[1]) {
          ofValue = 1;
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        } else if (bestOff == repOff[2]) {
          ofValue = 2;
          repOff[2] = repOff[1];
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        } else if (bestOff == repOff[0] - 1 && bestOff > 0) {
          ofValue = 3;
          repOff[2] = repOff[1];
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        } else {
          ofValue = bestOff + 3;
          repOff[2] = repOff[1];
          repOff[1] = repOff[0];
          repOff[0] = bestOff;
        }
      }

      // Predefined offset table supports ofCode 0..28 -> ofValue < 2^29.
      if (bestLen > 131074) bestLen = 131074;
      sequences.add(
        _ZstdSequence(litLen: litLenNow, matchLen: bestLen, ofValue: ofValue),
      );
      pos += bestLen;
      anchor = pos;
      if (pos < limit) {
        hashTable[_hash4(src, pos - 2)] = pos - 2;
      }
    } else {
      pos++;
    }
  }

  if (sequences.isEmpty) return null;

  // Trailing literals.
  if (anchor < end) {
    literals.add(Uint8List.sublistView(src, anchor, end));
  }
  final litBytes = literals.takeBytes();

  final block = BytesBuilder(copy: false);

  // 1. Literals section header + data (Raw or RLE literals).
  final litLen = litBytes.length;
  var litIsRle = litLen >= 4;
  if (litIsRle) {
    final b0 = litBytes[0];
    for (var i = 1; i < litLen; i++) {
      if (litBytes[i] != b0) {
        litIsRle = false;
        break;
      }
    }
  }
  final litType = litIsRle ? 1 : 0;
  if (litLen < 32) {
    block.addByte(litType | (litLen << 3));
  } else if (litLen < 4096) {
    final h = litType | (1 << 2) | (litLen << 4);
    block.add([h & 0xFF, (h >> 8) & 0xFF]);
  } else {
    final h = litType | (3 << 2) | (litLen << 4);
    block.add([h & 0xFF, (h >> 8) & 0xFF, (h >> 16) & 0xFF]);
  }
  if (litIsRle) {
    block.addByte(litBytes[0]);
  } else if (litLen > 0) {
    block.add(litBytes);
  }

  // 2. Sequences section header.
  final numSeq = sequences.length;
  if (numSeq < 128) {
    block.addByte(numSeq);
  } else if (numSeq < 0x7F00) {
    block.add([((numSeq >> 8) + 128) & 0xFF, numSeq & 0xFF]);
  } else {
    final rem = numSeq - 0x7F00;
    block.add([255, rem & 0xFF, (rem >> 8) & 0xFF]);
  }

  // Compression modes byte: all 0 (Predefined FSE for LL, OF, ML).
  block.addByte(0x00);

  // 3. Encode sequences backward into forward bitstream -> valid reverse stream.
  final bw = _BitWriter();
  final last = sequences[numSeq - 1];
  final lastLl = _encodeLlCode(last.litLen);
  final lastMl = _encodeMlCode(last.matchLen);
  final lastOf = _encodeOfCode(last.ofValue);
  if (lastOf.code > 28) return null;

  var llState = _predefLlEncode.initState(lastLl.code);
  var mlState = _predefMlEncode.initState(lastMl.code);
  var ofState = _predefOfEncode.initState(lastOf.code);

  // Last sequence only emits its extra bits (no FSE state update).
  bw.writeBits(lastLl.extra, lastLl.bits);
  bw.writeBits(lastMl.extra, lastMl.bits);
  bw.writeBits(lastOf.extra, lastOf.bits);

  for (var i = numSeq - 2; i >= 0; i--) {
    final seq = sequences[i];
    final ll = _encodeLlCode(seq.litLen);
    final ml = _encodeMlCode(seq.matchLen);
    final of = _encodeOfCode(seq.ofValue);
    if (of.code > 28) return null;

    // Decoder updates in order: LL, ML, OF. Writer emits in reverse: OF, ML, LL.
    final ofUpd = _predefOfEncode.encode(ofState, of.code);
    ofState = ofUpd.nextState;
    final mlUpd = _predefMlEncode.encode(mlState, ml.code);
    mlState = mlUpd.nextState;
    final llUpd = _predefLlEncode.encode(llState, ll.code);
    llState = llUpd.nextState;

    bw.writeBits(ofUpd.bitsOut, ofUpd.nbBits);
    bw.writeBits(mlUpd.bitsOut, mlUpd.nbBits);
    bw.writeBits(llUpd.bitsOut, llUpd.nbBits);

    // Decoder reads extra bits in order: OF, ML, LL. Writer emits: LL, ML, OF.
    bw.writeBits(ll.extra, ll.bits);
    bw.writeBits(ml.extra, ml.bits);
    bw.writeBits(of.extra, of.bits);
  }

  // Decoder reads initial states in order: LL, OF, ML. Writer emits: ML, OF, LL.
  bw.writeBits(mlState, _predefMlLog);
  bw.writeBits(ofState, _predefOfLog);
  bw.writeBits(llState, _predefLlLog);

  // Sentinel '1' bit closes the reverse bitstream.
  bw.writeBits(1, 1);
  block.add(bw.finish());

  return block.takeBytes();
}

int _hash4(Uint8List data, int pos) {
  final v =
      data[pos] |
      (data[pos + 1] << 8) |
      (data[pos + 2] << 16) |
      (data[pos + 3] << 24);
  return ((v * 2654435761) & 0xFFFFFFFF) >>> (32 - 13);
}

({int code, int extra, int bits}) _encodeLlCode(int litLen) {
  if (litLen < 16) return (code: litLen, extra: 0, bits: 0);
  var code = 16;
  while (code < 35 && litLen >= _llBaseline[code + 1]) {
    code++;
  }
  return (
    code: code,
    extra: litLen - _llBaseline[code],
    bits: _llExtraBits[code],
  );
}

({int code, int extra, int bits}) _encodeMlCode(int matchLen) {
  if (matchLen < 35) return (code: matchLen - 3, extra: 0, bits: 0);
  var code = 32;
  while (code < 52 && matchLen >= _mlBaseline[code + 1]) {
    code++;
  }
  return (
    code: code,
    extra: matchLen - _mlBaseline[code],
    bits: _mlExtraBits[code],
  );
}

({int code, int extra, int bits}) _encodeOfCode(int ofValue) {
  final code = _highBit(ofValue);
  final extra = ofValue - (1 << code);
  return (code: code, extra: extra, bits: code);
}

// ---------------------------------------------------------------------------
// Compressed Block Decoder (Full RFC 8878)
// ---------------------------------------------------------------------------

final class _BlockDecodeResult {
  const new({
    required this.bytes,
    required this.huff,
    required this.llTable,
    required this.ofTable,
    required this.mlTable,
  });

  final Uint8List bytes;
  final _HuffmanTable? huff;
  final _FseDecodeTable? llTable;
  final _FseDecodeTable? ofTable;
  final _FseDecodeTable? mlTable;
}

_BlockDecodeResult _decompressBlock(
  Uint8List src,
  int start,
  int end,
  List<int> history,
  List<int> repOff,
  _HuffmanTable? prevHuff,
  _FseDecodeTable? prevLl,
  _FseDecodeTable? prevOf,
  _FseDecodeTable? prevMl,
) {
  var pos = start;
  if (pos >= end) {
    throw const FormatException('Empty Zstandard compressed block.');
  }

  // 1. Decode Literals Section.
  final litRes = _decodeLiterals(src, pos, end, prevHuff);
  final literals = litRes.literals;
  final curHuff = litRes.huff;
  pos = litRes.nextPos;

  if (pos >= end) {
    throw const FormatException('Truncated Zstandard sequences section.');
  }

  // 2. Decode Sequences Section header.
  final b0 = src[pos++];
  final int numSeq;
  if (b0 == 0) {
    numSeq = 0;
  } else if (b0 < 128) {
    numSeq = b0;
  } else if (b0 < 255) {
    if (pos >= end) {
      throw const FormatException('Truncated Zstandard sequence count.');
    }
    numSeq = ((b0 - 128) << 8) + src[pos++];
  } else {
    if (pos + 2 > end) {
      throw const FormatException('Truncated Zstandard sequence count.');
    }
    numSeq = src[pos] + (src[pos + 1] << 8) + 0x7F00;
    pos += 2;
  }

  if (numSeq == 0) {
    history.addAll(literals);
    return _BlockDecodeResult(
      bytes: literals,
      huff: curHuff,
      llTable: prevLl,
      ofTable: prevOf,
      mlTable: prevMl,
    );
  }

  if (pos >= end) {
    throw const FormatException('Truncated Zstandard compression modes byte.');
  }
  final modeByte = src[pos++];
  if ((modeByte & 3) != 0) {
    throw const FormatException('Non-zero reserved bits in sequence modes.');
  }
  final llMode = (modeByte >> 6) & 3;
  final ofMode = (modeByte >> 4) & 3;
  final mlMode = (modeByte >> 2) & 3;

  final llRes = _resolveSeqTable(
    src,
    pos,
    end,
    mode: llMode,
    maxSymbol: 35,
    maxLog: 9,
    predef: _predefLlDecode,
    prev: prevLl,
  );
  final llTable = llRes.table;
  pos = llRes.nextPos;

  final ofRes = _resolveSeqTable(
    src,
    pos,
    end,
    mode: ofMode,
    maxSymbol: 31,
    maxLog: 8,
    predef: _predefOfDecode,
    prev: prevOf,
  );
  final ofTable = ofRes.table;
  pos = ofRes.nextPos;

  final mlRes = _resolveSeqTable(
    src,
    pos,
    end,
    mode: mlMode,
    maxSymbol: 52,
    maxLog: 9,
    predef: _predefMlDecode,
    prev: prevMl,
  );
  final mlTable = mlRes.table;
  pos = mlRes.nextPos;

  // 3. Execute Sequences from reverse bitstream [pos, end).
  final br = _ReverseBitReader(src, pos, end);
  var llState = br.readBits(llTable.accuracyLog);
  var ofState = br.readBits(ofTable.accuracyLog);
  var mlState = br.readBits(mlTable.accuracyLog);

  final outStart = history.length;
  var litPos = 0;

  for (var i = 0; i < numSeq; i++) {
    final ofCode = ofTable.symbol[ofState];
    final mlCode = mlTable.symbol[mlState];
    final llCode = llTable.symbol[llState];

    if (llCode > 35 || mlCode > 52 || ofCode > 31) {
      throw const FormatException('Zstandard sequence symbol out of range.');
    }

    // Read extra bits: OF, ML, LL.
    final ofExtra = br.readBits(ofCode);
    final ofValue = (1 << ofCode) + ofExtra;

    final mlExtra = br.readBits(_mlExtraBits[mlCode]);
    final matchLen = _mlBaseline[mlCode] + mlExtra;

    final llExtra = br.readBits(_llExtraBits[llCode]);
    final litLen = _llBaseline[llCode] + llExtra;

    // Update FSE states for subsequent sequences: LL, ML, OF.
    if (i < numSeq - 1) {
      final llBits = llTable.numBits[llState];
      llState = llTable.baseline[llState] + br.readBits(llBits);

      final mlBits = mlTable.numBits[mlState];
      mlState = mlTable.baseline[mlState] + br.readBits(mlBits);

      final ofBits = ofTable.numBits[ofState];
      ofState = ofTable.baseline[ofState] + br.readBits(ofBits);
    }

    // Resolve actual offset with Repeat_Offsets.
    final int actualOffset;
    if (ofValue > 3) {
      actualOffset = ofValue - 3;
      repOff[2] = repOff[1];
      repOff[1] = repOff[0];
      repOff[0] = actualOffset;
    } else {
      final idx = litLen == 0 ? ofValue : ofValue - 1;
      if (idx == 0) {
        actualOffset = repOff[0];
      } else if (idx == 1) {
        actualOffset = repOff[1];
        repOff[1] = repOff[0];
        repOff[0] = actualOffset;
      } else if (idx == 2) {
        actualOffset = repOff[2];
        repOff[2] = repOff[1];
        repOff[1] = repOff[0];
        repOff[0] = actualOffset;
      } else {
        actualOffset = repOff[0] - 1;
        if (actualOffset <= 0) {
          throw const FormatException('Invalid Zstandard repeat offset 0.');
        }
        repOff[2] = repOff[1];
        repOff[1] = repOff[0];
        repOff[0] = actualOffset;
      }
    }

    // Copy literals.
    if (litPos + litLen > literals.length) {
      throw const FormatException('Zstandard literal length exceeds buffer.');
    }
    for (var j = 0; j < litLen; j++) {
      history.add(literals[litPos++]);
    }

    // Copy match from history.
    if (actualOffset <= 0 || actualOffset > history.length) {
      throw FormatException(
        'Zstandard match offset ($actualOffset) exceeds history (${history.length}).',
      );
    }
    var matchSrc = history.length - actualOffset;
    for (var j = 0; j < matchLen; j++) {
      history.add(history[matchSrc++]);
    }
  }

  // Remaining trailing literals.
  if (litPos < literals.length) {
    for (var j = litPos; j < literals.length; j++) {
      history.add(literals[j]);
    }
  }

  final blockBytes = Uint8List(history.length - outStart);
  for (var i = 0; i < blockBytes.length; i++) {
    blockBytes[i] = history[outStart + i];
  }

  return _BlockDecodeResult(
    bytes: blockBytes,
    huff: curHuff,
    llTable: llTable,
    ofTable: ofTable,
    mlTable: mlTable,
  );
}

({Uint8List literals, _HuffmanTable? huff, int nextPos}) _decodeLiterals(
  Uint8List src,
  int pos,
  int end,
  _HuffmanTable? prevHuff,
) {
  final b0 = src[pos];
  final litBlockType = b0 & 3;
  final sizeFormat = (b0 >> 2) & 3;

  if (litBlockType == 0 || litBlockType == 1) {
    final int regenSize;
    if (sizeFormat == 0 || sizeFormat == 2) {
      regenSize = b0 >> 3;
      pos += 1;
    } else if (sizeFormat == 1) {
      if (pos + 2 > end) {
        throw const FormatException('Truncated Zstandard literals header.');
      }
      regenSize = (b0 >> 4) | (src[pos + 1] << 4);
      pos += 2;
    } else {
      if (pos + 3 > end) {
        throw const FormatException('Truncated Zstandard literals header.');
      }
      regenSize = (b0 >> 4) | (src[pos + 1] << 4) | (src[pos + 2] << 12);
      pos += 3;
    }
    if (litBlockType == 0) {
      if (pos + regenSize > end) {
        throw const FormatException('Truncated Zstandard raw literals.');
      }
      final out = Uint8List.fromList(
        Uint8List.sublistView(src, pos, pos + regenSize),
      );
      return (literals: out, huff: prevHuff, nextPos: pos + regenSize);
    } else {
      if (pos >= end) {
        throw const FormatException('Truncated Zstandard RLE literal.');
      }
      final v = src[pos++];
      final out = Uint8List(regenSize)..fillRange(0, regenSize, v);
      return (literals: out, huff: prevHuff, nextPos: pos);
    }
  }

  // Compressed (2) or Treeless (3) Huffman literals.
  final int numStreams;
  final int regenSize;
  final int compSize;
  if (sizeFormat == 0 || sizeFormat == 1) {
    if (pos + 3 > end) {
      throw const FormatException('Truncated Zstandard Huffman header.');
    }
    numStreams = sizeFormat == 0 ? 1 : 4;
    final v = b0 | (src[pos + 1] << 8) | (src[pos + 2] << 16);
    regenSize = (v >> 4) & 0x3FF;
    compSize = (v >> 14) & 0x3FF;
    pos += 3;
  } else if (sizeFormat == 2) {
    if (pos + 4 > end) {
      throw const FormatException('Truncated Zstandard Huffman header.');
    }
    numStreams = 4;
    final v =
        b0 | (src[pos + 1] << 8) | (src[pos + 2] << 16) | (src[pos + 3] << 24);
    regenSize = (v >>> 4) & 0x3FFF;
    compSize = (v >>> 18) & 0x3FFF;
    pos += 4;
  } else {
    if (pos + 5 > end) {
      throw const FormatException('Truncated Zstandard Huffman header.');
    }
    numStreams = 4;
    final lo =
        b0 | (src[pos + 1] << 8) | (src[pos + 2] << 16) | (src[pos + 3] << 24);
    final hi = src[pos + 4];
    regenSize = (lo >>> 4) & 0x3FFFF;
    compSize = ((lo >>> 22) & 0x3FF) | (hi << 10);
    pos += 5;
  }

  if (pos + compSize > end) {
    throw const FormatException('Truncated Zstandard Huffman payload.');
  }
  final payloadEnd = pos + compSize;

  final _HuffmanTable huff;
  if (litBlockType == 2) {
    final res = _readHuffmanTable(src, pos, payloadEnd);
    huff = res.table;
    pos = res.nextPos;
  } else {
    if (prevHuff == null) {
      throw const FormatException(
        'Treeless Zstandard literals block without previous Huffman table.',
      );
    }
    huff = prevHuff;
  }

  final out = Uint8List(regenSize);
  if (numStreams == 1) {
    _decodeHuffmanStream(src, pos, payloadEnd, huff, out, 0, regenSize);
  } else {
    if (pos + 6 > payloadEnd) {
      throw const FormatException('Truncated Zstandard 4-stream jump table.');
    }
    final s1Size = src[pos] | (src[pos + 1] << 8);
    final s2Size = src[pos + 2] | (src[pos + 3] << 8);
    final s3Size = src[pos + 4] | (src[pos + 5] << 8);
    pos += 6;
    final s1Start = pos;
    final s2Start = s1Start + s1Size;
    final s3Start = s2Start + s2Size;
    final s4Start = s3Start + s3Size;
    if (s4Start > payloadEnd) {
      throw const FormatException('Invalid Zstandard 4-stream jump table.');
    }
    final chunkLen = (regenSize + 3) >> 2;
    _decodeHuffmanStream(src, s1Start, s2Start, huff, out, 0, chunkLen);
    _decodeHuffmanStream(src, s2Start, s3Start, huff, out, chunkLen, chunkLen);
    _decodeHuffmanStream(
      src,
      s3Start,
      s4Start,
      huff,
      out,
      chunkLen * 2,
      chunkLen,
    );
    _decodeHuffmanStream(
      src,
      s4Start,
      payloadEnd,
      huff,
      out,
      chunkLen * 3,
      regenSize - chunkLen * 3,
    );
  }

  return (literals: out, huff: huff, nextPos: payloadEnd);
}

// ---------------------------------------------------------------------------
// Huffman Tree Decoding (RFC 8878 Section 4.2.1)
// ---------------------------------------------------------------------------

final class _HuffmanTable {
  const new({
    required this.maxBits,
    required this.symbol,
    required this.numBits,
  });

  final int maxBits;
  final Uint8List symbol;
  final Uint8List numBits;
}

({int nextPos, _HuffmanTable table}) _readHuffmanTable(
  Uint8List src,
  int pos,
  int end,
) {
  if (pos >= end) {
    throw const FormatException('Truncated Zstandard Huffman tree header.');
  }
  final header = src[pos++];
  final weights = <int>[];

  if (header >= 128) {
    final numWeights = header - 127;
    final numBytes = (numWeights + 1) >> 1;
    if (pos + numBytes > end) {
      throw const FormatException('Truncated direct Huffman weights.');
    }
    for (var i = 0; i < numWeights; i++) {
      final byte = src[pos + (i >> 1)];
      weights.add((i & 1) == 0 ? (byte >> 4) : (byte & 0xF));
    }
    pos += numBytes;
  } else {
    final compSize = header;
    if (pos + compSize > end) {
      throw const FormatException('Truncated FSE-compressed Huffman weights.');
    }
    final weightsEnd = pos + compSize;
    final fseRes = _readFseTable(
      src,
      pos,
      weightsEnd,
      maxSymbol: 12,
      maxLog: 6,
    );
    final fse = fseRes.table;
    final br = _ReverseBitReader(src, fseRes.nextPos, weightsEnd);
    var state1 = br.readBits(fse.accuracyLog);
    var state2 = br.readBits(fse.accuracyLog);

    while (true) {
      weights.add(fse.symbol[state1]);
      final bits1 = fse.numBits[state1];
      if (br.remainingBits < bits1) {
        weights.add(fse.symbol[state2]);
        break;
      }
      state1 = fse.baseline[state1] + br.readBits(bits1);

      weights.add(fse.symbol[state2]);
      final bits2 = fse.numBits[state2];
      if (br.remainingBits < bits2) {
        weights.add(fse.symbol[state1]);
        break;
      }
      state2 = fse.baseline[state2] + br.readBits(bits2);
      if (weights.length > 255) {
        throw const FormatException('Too many Huffman weights (> 255).');
      }
    }
    pos = weightsEnd;
  }

  var weightSum = 0;
  for (final w in weights) {
    if (w > 11) {
      throw FormatException('Invalid Huffman weight: $w.');
    }
    if (w > 0) weightSum += 1 << (w - 1);
  }
  if (weightSum == 0) {
    throw const FormatException('Empty Huffman weight sum.');
  }
  final maxBits = _highBit(weightSum) + 1;
  final leftOver = (1 << maxBits) - weightSum;
  if (leftOver <= 0 || (leftOver & (leftOver - 1)) != 0) {
    throw const FormatException('Invalid Huffman weight sum (not power of 2).');
  }
  final lastWeight = _highBit(leftOver) + 1;
  weights.add(lastWeight);

  final tableSize = 1 << maxBits;
  final rankCount = Int32List(maxBits + 1);
  for (final w in weights) {
    rankCount[w]++;
  }
  final rankIdx = Int32List(maxBits + 1);
  var nextIdx = 0;
  for (var w = 1; w <= maxBits; w++) {
    rankIdx[w] = nextIdx;
    nextIdx += rankCount[w] * (1 << (w - 1));
  }

  final symTable = Uint8List(tableSize);
  final bitsTable = Uint8List(tableSize);
  for (var sym = 0; sym < weights.length; sym++) {
    final w = weights[sym];
    if (w == 0) continue;
    final nBits = maxBits + 1 - w;
    final span = 1 << (w - 1);
    final base = rankIdx[w];
    for (var j = 0; j < span; j++) {
      symTable[base + j] = sym;
      bitsTable[base + j] = nBits;
    }
    rankIdx[w] = base + span;
  }

  return (
    nextPos: pos,
    table: _HuffmanTable(
      maxBits: maxBits,
      symbol: symTable,
      numBits: bitsTable,
    ),
  );
}

void _decodeHuffmanStream(
  Uint8List src,
  int start,
  int end,
  _HuffmanTable table,
  Uint8List out,
  int outOffset,
  int outLen,
) {
  final br = _ReverseBitReader(src, start, end);
  final maxBits = table.maxBits;
  for (var i = 0; i < outLen; i++) {
    final peek = br.peekBits(maxBits);
    final sym = table.symbol[peek];
    final nb = table.numBits[peek];
    br.consumeBits(nb);
    out[outOffset + i] = sym;
  }
}

// ---------------------------------------------------------------------------
// FSE Table Decoding & Encoding (RFC 8878 Section 4.1)
// ---------------------------------------------------------------------------

final class _FseDecodeTable {
  const new({
    required this.accuracyLog,
    required this.symbol,
    required this.numBits,
    required this.baseline,
  });

  final int accuracyLog;
  final Uint8List symbol;
  final Uint8List numBits;
  final Uint16List baseline;
}

final class _FseEncodeTable {
  const new({
    required this.accuracyLog,
    required this.firstStateForSymbol,
    required this.transitions,
  });

  final int accuracyLog;
  final Int32List firstStateForSymbol;

  /// Maps `(symbol, targetDecodeState)` -> `(prevDecodeState, bitsOut, nbBits)`
  /// encoded flat per symbol as a lookup list of states that transition to
  /// each decode state.
  final List<List<({int prevState, int bitsOut, int nbBits})?>> transitions;

  int initState(int sym) {
    final s = firstStateForSymbol[sym];
    if (s < 0) {
      throw StateError('Symbol $sym absent from predefined FSE table.');
    }
    return s;
  }

  ({int nextState, int bitsOut, int nbBits}) encode(int curState, int sym) {
    final t = transitions[sym][curState];
    if (t == null) {
      throw StateError('No FSE transition for symbol $sym to state $curState.');
    }
    return (nextState: t.prevState, bitsOut: t.bitsOut, nbBits: t.nbBits);
  }
}

_FseEncodeTable _buildFseEncodeTable(_FseDecodeTable dec) {
  final tableSize = 1 << dec.accuracyLog;
  var maxSym = 0;
  for (var i = 0; i < tableSize; i++) {
    if (dec.symbol[i] > maxSym) maxSym = dec.symbol[i];
  }
  final firstState = Int32List(maxSym + 1)..fillRange(0, maxSym + 1, -1);
  final transitions =
      List<List<({int prevState, int bitsOut, int nbBits})?>>.generate(
        maxSym + 1,
        (_) => List<({int prevState, int bitsOut, int nbBits})?>.filled(
          tableSize,
          null,
        ),
      );

  for (var state = 0; state < tableSize; state++) {
    final sym = dec.symbol[state];
    if (firstState[sym] < 0) firstState[sym] = state;
    final nb = dec.numBits[state];
    final base = dec.baseline[state];
    final range = 1 << nb;
    for (var bits = 0; bits < range; bits++) {
      final target = base + bits;
      transitions[sym][target] = (prevState: state, bitsOut: bits, nbBits: nb);
    }
  }

  return _FseEncodeTable(
    accuracyLog: dec.accuracyLog,
    firstStateForSymbol: firstState,
    transitions: transitions,
  );
}

_FseDecodeTable _buildFseDecodeTable(List<int> norm, int accuracyLog) {
  final tableSize = 1 << accuracyLog;
  final tableMask = tableSize - 1;
  final step = (tableSize >> 1) + (tableSize >> 3) + 3;

  final sym = Uint8List(tableSize);
  final numBits = Uint8List(tableSize);
  final baseline = Uint16List(tableSize);
  final symbolNext = Int32List(norm.length);

  var highThreshold = tableSize - 1;
  for (var s = 0; s < norm.length; s++) {
    if (norm[s] == -1) {
      sym[highThreshold--] = s;
      symbolNext[s] = 1;
    } else if (norm[s] > 0) {
      symbolNext[s] = norm[s];
    }
  }

  var position = 0;
  for (var s = 0; s < norm.length; s++) {
    final count = norm[s];
    if (count <= 0) continue;
    for (var i = 0; i < count; i++) {
      sym[position] = s;
      do {
        position = (position + step) & tableMask;
      } while (position > highThreshold);
    }
  }

  for (var state = 0; state < tableSize; state++) {
    final s = sym[state];
    final nextState = symbolNext[s]++;
    final nb = accuracyLog - _highBit(nextState);
    numBits[state] = nb;
    baseline[state] = (nextState << nb) - tableSize;
  }

  return _FseDecodeTable(
    accuracyLog: accuracyLog,
    symbol: sym,
    numBits: numBits,
    baseline: baseline,
  );
}

({int nextPos, _FseDecodeTable table}) _resolveSeqTable(
  Uint8List src,
  int pos,
  int end, {
  required int mode,
  required int maxSymbol,
  required int maxLog,
  required _FseDecodeTable predef,
  required _FseDecodeTable? prev,
}) {
  if (mode == 0) {
    return (nextPos: pos, table: predef);
  } else if (mode == 1) {
    if (pos >= end) {
      throw const FormatException('Truncated Zstandard RLE sequence symbol.');
    }
    final sym = src[pos++];
    return (
      nextPos: pos,
      table: _FseDecodeTable(
        accuracyLog: 0,
        symbol: Uint8List.fromList([sym]),
        numBits: Uint8List.fromList([0]),
        baseline: Uint16List.fromList([0]),
      ),
    );
  } else if (mode == 2) {
    return _readFseTable(src, pos, end, maxSymbol: maxSymbol, maxLog: maxLog);
  } else {
    if (prev == null) {
      throw const FormatException(
        'Zstandard Repeat_Mode used without previous sequence table.',
      );
    }
    return (nextPos: pos, table: prev);
  }
}

({int nextPos, _FseDecodeTable table}) _readFseTable(
  Uint8List src,
  int start,
  int end, {
  required int maxSymbol,
  required int maxLog,
}) {
  final fr = _ForwardBitReader(src, start, end);
  final accuracyLog = fr.readBits(4) + 5;
  if (accuracyLog > maxLog) {
    throw FormatException(
      'Zstandard FSE accuracyLog ($accuracyLog) exceeds maximum ($maxLog).',
    );
  }

  var remaining = (1 << accuracyLog) + 1;
  var threshold = 1 << accuracyLog;
  var nbBits = accuracyLog + 1;
  final norm = Int32List(maxSymbol + 1);
  var sym = 0;
  var prevZero = false;

  while (remaining > 1 && sym <= maxSymbol) {
    if (prevZero) {
      while (true) {
        final repeat = fr.readBits(2);
        sym += repeat;
        if (repeat < 3) break;
      }
      if (sym > maxSymbol) break;
    }

    final maxVal = (2 * threshold - 1) - remaining;
    var count = fr.peekBits(nbBits - 1);
    if (count < maxVal) {
      fr.consumeBits(nbBits - 1);
    } else {
      count = fr.peekBits(nbBits);
      fr.consumeBits(nbBits);
      if (count >= threshold) {
        count -= maxVal;
      }
    }
    count -= 1; // value 0 -> -1 (less than 1), value 1 -> 0, etc.
    remaining -= count < 0 ? -count : count;
    norm[sym++] = count;
    prevZero = count == 0;

    while (remaining < threshold) {
      nbBits--;
      threshold >>= 1;
    }
  }

  if (remaining != 1) {
    throw const FormatException('Corrupt Zstandard FSE probability table.');
  }

  final nextPos = start + fr.bytesConsumed;
  return (
    nextPos: nextPos,
    table: _buildFseDecodeTable(norm.sublist(0, sym), accuracyLog),
  );
}

// ---------------------------------------------------------------------------
// Bitstream Helpers
// ---------------------------------------------------------------------------

final class _ForwardBitReader {
  new(this._src, this._start, this._end);

  final Uint8List _src;
  final int _start;
  final int _end;
  int _bitPos = 0;

  int get bytesConsumed => (_bitPos + 7) >> 3;

  int peekBits(int count) {
    if (count == 0) return 0;
    var val = 0;
    for (var i = 0; i < count; i++) {
      final bitIdx = _bitPos + i;
      final byteIdx = _start + (bitIdx >> 3);
      if (byteIdx < _end) {
        val |= ((_src[byteIdx] >> (bitIdx & 7)) & 1) << i;
      }
    }
    return val;
  }

  void consumeBits(int count) {
    _bitPos += count;
  }

  int readBits(int count) {
    final v = peekBits(count);
    _bitPos += count;
    return v;
  }
}

final class _ReverseBitReader {
  new(this._src, this._start, int end) {
    if (end <= _start) {
      throw const FormatException('Empty Zstandard reverse bitstream.');
    }
    final lastByte = _src[end - 1];
    if (lastByte == 0) {
      throw const FormatException(
        'Missing sentinel bit in Zstandard reverse bitstream.',
      );
    }
    final sentinelPos = _highBit(lastByte);
    _bitCursor = (end - _start - 1) * 8 + sentinelPos;
  }

  final Uint8List _src;
  final int _start;
  late int _bitCursor; // Number of remaining readable bits (0..total)

  int get remainingBits => _bitCursor;

  int readBits(int count) {
    if (count == 0) return 0;
    if (count > _bitCursor) {
      throw const FormatException('Zstandard reverse bitstream underflow.');
    }
    var val = 0;
    for (var i = 0; i < count; i++) {
      _bitCursor--;
      final byteIdx = _start + (_bitCursor >> 3);
      final bit = (_src[byteIdx] >> (_bitCursor & 7)) & 1;
      val = (val << 1) | bit;
    }
    return val;
  }

  /// Peeks [count] bits MSB-first without consuming, zero-padding past bit 0
  /// (as required by RFC 8878 Huffman decoding).
  int peekBits(int count) {
    var val = 0;
    var cursor = _bitCursor;
    for (var i = 0; i < count; i++) {
      if (cursor > 0) {
        cursor--;
        final byteIdx = _start + (cursor >> 3);
        val = (val << 1) | ((_src[byteIdx] >> (cursor & 7)) & 1);
      } else {
        val <<= 1;
      }
    }
    return val;
  }

  void consumeBits(int count) {
    if (count > _bitCursor) {
      throw const FormatException('Zstandard Huffman bitstream underflow.');
    }
    _bitCursor -= count;
  }
}

final class _BitWriter {
  final BytesBuilder _bytes = BytesBuilder(copy: false);
  int _buf = 0;
  int _bits = 0;

  void writeBits(int value, int count) {
    for (var i = 0; i < count; i++) {
      _buf |= ((value >> i) & 1) << _bits;
      _bits++;
      if (_bits == 8) {
        _bytes.addByte(_buf);
        _buf = 0;
        _bits = 0;
      }
    }
  }

  Uint8List finish() {
    if (_bits > 0) {
      _bytes.addByte(_buf);
      _buf = 0;
      _bits = 0;
    }
    return _bytes.takeBytes();
  }
}

// ---------------------------------------------------------------------------
// Portable 32-bit-safe XXH64 (returns low 32 bits for RFC 8878 content checksum)
// ---------------------------------------------------------------------------

// XXH64 primes split into (hi32, lo32).
const int _p1Hi = 0x9E3779B1, _p1Lo = 0x85EBCA87;
const int _p2Hi = 0xC2B2AE3D, _p2Lo = 0x27D4EB4F;
const int _p3Hi = 0x165667B1, _p3Lo = 0x9E3779F9;
const int _p4Hi = 0x85EBCA77, _p4Lo = 0xC2B2AE63;
const int _p5Hi = 0x27D4EB2F, _p5Lo = 0x165667C5;

final class _U64 {
  new(this.hi, this.lo);

  int hi;
  int lo;

  void add(int bHi, int bLo) {
    final sLo = (lo + bLo) & 0xFFFFFFFF;
    final carry = (sLo < lo) ? 1 : 0;
    lo = sLo;
    hi = (hi + bHi + carry) & 0xFFFFFFFF;
  }

  void xor(int bHi, int bLo) {
    hi = (hi ^ bHi) & 0xFFFFFFFF;
    lo = (lo ^ bLo) & 0xFFFFFFFF;
  }

  void rotl(int r) {
    if (r == 0) return;
    if (r < 32) {
      final nHi = ((hi << r) | (lo >>> (32 - r))) & 0xFFFFFFFF;
      final nLo = ((lo << r) | (hi >>> (32 - r))) & 0xFFFFFFFF;
      hi = nHi;
      lo = nLo;
    } else {
      final s = r - 32;
      final nHi = ((lo << s) | (hi >>> (32 - s))) & 0xFFFFFFFF;
      final nLo = ((hi << s) | (lo >>> (32 - s))) & 0xFFFFFFFF;
      hi = nHi;
      lo = nLo;
    }
  }

  void mul(int bHi, int bLo) {
    // 16-bit limb multiplication to stay strictly within 32-bit unsigned safe
    // range across Dart VM, JS, and Wasm.
    final a0 = lo & 0xFFFF;
    final a1 = lo >>> 16;
    final a2 = hi & 0xFFFF;
    final a3 = hi >>> 16;

    final b0 = bLo & 0xFFFF;
    final b1 = bLo >>> 16;
    final b2 = bHi & 0xFFFF;
    final b3 = bHi >>> 16;

    final c0 = a0 * b0;
    var c1 = (c0 >>> 16) + a0 * b1;
    var c2 = c1 >>> 16;
    c1 = (c1 & 0xFFFF) + a1 * b0;
    c2 += c1 >>> 16;
    c2 += a0 * b2 + a1 * b1 + a2 * b0;
    final c3 = (c2 >>> 16) + a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0;

    lo = ((c1 & 0xFFFF) << 16) | (c0 & 0xFFFF);
    hi = ((c3 & 0xFFFF) << 16) | (c2 & 0xFFFF);
  }
}

void _xxh64Round(_U64 acc, int inHi, int inLo) {
  final t = _U64(inHi, inLo)..mul(_p2Hi, _p2Lo);
  acc.add(t.hi, t.lo);
  acc.rotl(31);
  acc.mul(_p1Hi, _p1Lo);
}

void _xxh64MergeRound(_U64 acc, _U64 val) {
  final v = _U64(val.hi, val.lo)
    ..mul(_p2Hi, _p2Lo)
    ..rotl(31)
    ..mul(_p1Hi, _p1Lo);
  acc
    ..xor(v.hi, v.lo)
    ..mul(_p1Hi, _p1Lo)
    ..add(_p4Hi, _p4Lo);
}

int _xxHash64Low32(Uint8List data, int offset, int length) {
  var p = offset;
  final end = offset + length;
  final _U64 h64;

  if (length >= 32) {
    final v1 = _U64(_p1Hi, _p1Lo)..add(_p2Hi, _p2Lo);
    final v2 = _U64(_p2Hi, _p2Lo);
    final v3 = _U64(0, 0);
    final v4 = _U64(0, 0)
      ..add((~_p1Hi) & 0xFFFFFFFF, (~_p1Lo + 1) & 0xFFFFFFFF);
    if (_p1Lo == 0) v4.add(1, 0);

    final limit = end - 32;
    while (p <= limit) {
      _xxh64Round(v1, _readUint32LE(data, p + 4), _readUint32LE(data, p));
      p += 8;
      _xxh64Round(v2, _readUint32LE(data, p + 4), _readUint32LE(data, p));
      p += 8;
      _xxh64Round(v3, _readUint32LE(data, p + 4), _readUint32LE(data, p));
      p += 8;
      _xxh64Round(v4, _readUint32LE(data, p + 4), _readUint32LE(data, p));
      p += 8;
    }

    final r1 = _U64(v1.hi, v1.lo)..rotl(1);
    final r2 = _U64(v2.hi, v2.lo)..rotl(7);
    final r3 = _U64(v3.hi, v3.lo)..rotl(12);
    final r4 = _U64(v4.hi, v4.lo)..rotl(18);
    h64 = _U64(r1.hi, r1.lo)
      ..add(r2.hi, r2.lo)
      ..add(r3.hi, r3.lo)
      ..add(r4.hi, r4.lo);

    _xxh64MergeRound(h64, v1);
    _xxh64MergeRound(h64, v2);
    _xxh64MergeRound(h64, v3);
    _xxh64MergeRound(h64, v4);
  } else {
    h64 = _U64(_p5Hi, _p5Lo);
  }

  h64.add(length ~/ 4294967296, length & 0xFFFFFFFF);

  while (p + 8 <= end) {
    final k1 = _U64(_readUint32LE(data, p + 4), _readUint32LE(data, p))
      ..mul(_p2Hi, _p2Lo)
      ..rotl(31)
      ..mul(_p1Hi, _p1Lo);
    h64
      ..xor(k1.hi, k1.lo)
      ..rotl(27)
      ..mul(_p1Hi, _p1Lo)
      ..add(_p4Hi, _p4Lo);
    p += 8;
  }

  if (p + 4 <= end) {
    final k1 = _U64(0, _readUint32LE(data, p))..mul(_p1Hi, _p1Lo);
    h64
      ..xor(k1.hi, k1.lo)
      ..rotl(23)
      ..mul(_p2Hi, _p2Lo)
      ..add(_p3Hi, _p3Lo);
    p += 4;
  }

  while (p < end) {
    final k1 = _U64(0, data[p])..mul(_p5Hi, _p5Lo);
    h64
      ..xor(k1.hi, k1.lo)
      ..rotl(11)
      ..mul(_p1Hi, _p1Lo);
    p++;
  }

  // Avalanche
  h64.xor(0, h64.hi >>> 1);
  h64.mul(_p2Hi, _p2Lo);
  final s2Hi = h64.hi >>> 29;
  final s2Lo = ((h64.hi << 3) | (h64.lo >>> 29)) & 0xFFFFFFFF;
  h64.xor(s2Hi, s2Lo);
  h64.mul(_p3Hi, _p3Lo);
  h64.xor(0, h64.hi);

  return h64.lo;
}

int _readUint32LE(Uint8List data, int offset) =>
    (data[offset] |
        (data[offset + 1] << 8) |
        (data[offset + 2] << 16) |
        (data[offset + 3] << 24)) &
    0xFFFFFFFF;

int _highBit(int value) {
  var v = value;
  var bit = 0;
  while (v > 1) {
    v >>>= 1;
    bit++;
  }
  return bit;
}
