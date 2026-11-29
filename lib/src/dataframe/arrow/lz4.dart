import 'dart:typed_data';

const int _lz4FrameMagic = 0x184D2204;
const int _lz4SkippableMagicMask = 0xFFFFFFF0;
const int _lz4SkippableMagicPrefix = 0x184D2A50;

const int _xxPrime1 = 0x9E3779B1;
const int _xxPrime2 = 0x85EBCA77;
const int _xxPrime3 = 0xC2B2AE3D;
const int _xxPrime4 = 0x27D4EB2F;
const int _xxPrime5 = 0x165667B1;

const int _hashLog = 12;
const int _hashTableSize = 1 << _hashLog;
const int _minMatch = 4;
const int _maxDistance = 65535;
const int _mfLimit = 12;
const int _lastLiterals = 5;
const int _defaultBlockMaxBytes = 65536; // 64 KB (BD = 0x40)

/// Compresses [input] into an LZ4 Frame v1.6.1 byte buffer.
///
/// Emits independent 64 KB blocks with an xxHash32 header checksum and an
/// optional xxHash32 [contentChecksum]. Incompressible blocks automatically fall
/// back to stored uncompressed blocks.
Uint8List lz4FrameCompress(Uint8List input, {bool contentChecksum = true}) {
  final out = BytesBuilder(copy: false);

  // Magic (4 bytes LE)
  out.add(const [0x04, 0x22, 0x4D, 0x18]);

  // Frame descriptor: version=01, B.Indep=1, B.Checksum=0, C.Size=0,
  // C.Checksum=contentChecksum, Dict=0; BD=0x40 (64 KB max block size).
  final flg = 0x60 | (contentChecksum ? 0x04 : 0x00);
  const bd = 0x40;
  final desc = Uint8List.fromList([flg, bd]);
  final headerHash = (_xxHash32(desc, 0, 2) >>> 8) & 0xFF;
  out.add([flg, bd, headerHash]);

  final lenBuf = Uint8List(4);
  final lenView = ByteData.sublistView(lenBuf);

  for (var start = 0; start < input.length; start += _defaultBlockMaxBytes) {
    final end = (start + _defaultBlockMaxBytes <= input.length)
        ? start + _defaultBlockMaxBytes
        : input.length;
    final blockLen = end - start;
    final compressed = _compressBlock(input, start, blockLen);
    if (compressed == null || compressed.length >= blockLen) {
      // Store uncompressed (bit 31 set).
      lenView.setUint32(0, blockLen | 0x80000000, Endian.little);
      out.add(Uint8List.fromList(lenBuf));
      out.add(Uint8List.sublistView(input, start, end));
    } else {
      lenView.setUint32(0, compressed.length, Endian.little);
      out.add(Uint8List.fromList(lenBuf));
      out.add(compressed);
    }
  }

  // EndMark (0x00000000)
  out.add(const [0, 0, 0, 0]);

  if (contentChecksum) {
    final crc = _xxHash32(input, 0, input.length);
    lenView.setUint32(0, crc, Endian.little);
    out.add(Uint8List.fromList(lenBuf));
  }

  return out.takeBytes();
}

/// Decompresses an LZ4 Frame v1.6.1 (or concatenated/skippable frames) byte
/// buffer back into its original bytes.
///
/// Validates frame magic, reserved bits, header/block/content xxHash32
/// checksums, content size (when declared), and LZ4 block match bounds. Throws
/// [FormatException] on malformed or truncated frames.
Uint8List lz4FrameDecompress(Uint8List input) {
  if (input.isEmpty) {
    throw const FormatException('Empty LZ4 frame input.');
  }

  final totalOut = BytesBuilder(copy: false);
  var pos = 0;

  while (pos < input.length) {
    if (pos + 4 > input.length) {
      throw const FormatException('Truncated LZ4 frame magic.');
    }
    final magic = _readUint32LE(input, pos);
    pos += 4;

    if ((magic & _lz4SkippableMagicMask) == _lz4SkippableMagicPrefix) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated LZ4 skippable frame size.');
      }
      final skipSize = _readUint32LE(input, pos);
      pos += 4;
      if (pos + skipSize > input.length) {
        throw const FormatException('Truncated LZ4 skippable frame payload.');
      }
      pos += skipSize;
      continue;
    }

    if (magic != _lz4FrameMagic) {
      throw FormatException(
        'Invalid LZ4 frame magic: 0x${magic.toRadixString(16)}.',
      );
    }

    if (pos + 3 > input.length) {
      throw const FormatException('Truncated LZ4 frame descriptor.');
    }

    final headerStart = pos;
    final flg = input[pos++];
    final bd = input[pos++];

    final version = (flg >>> 6) & 0x03;
    if (version != 1) {
      throw FormatException('Unsupported LZ4 frame version: $version.');
    }
    if ((flg & 0x02) != 0) {
      throw const FormatException('Invalid LZ4 FLG reserved bit.');
    }
    if ((bd & 0x8F) != 0) {
      throw const FormatException('Invalid LZ4 BD reserved bits.');
    }

    final blockMaxId = (bd >>> 4) & 0x07;
    final maxBlockSize = switch (blockMaxId) {
      4 => 64 * 1024,
      5 => 256 * 1024,
      6 => 1024 * 1024,
      7 => 4 * 1024 * 1024,
      _ => throw FormatException('Invalid LZ4 block max size ID: $blockMaxId.'),
    };

    final blockIndep = (flg & 0x20) != 0;
    final hasBlockChecksum = (flg & 0x10) != 0;
    final hasContentSize = (flg & 0x08) != 0;
    final hasContentChecksum = (flg & 0x04) != 0;
    final hasDictId = (flg & 0x01) != 0;

    int? expectedContentSize;
    if (hasContentSize) {
      if (pos + 8 > input.length) {
        throw const FormatException('Truncated LZ4 content size field.');
      }
      final low = _readUint32LE(input, pos);
      final high = _readUint32LE(input, pos + 4);
      expectedContentSize = high * 0x100000000 + low;
      pos += 8;
    }

    if (hasDictId) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated LZ4 dictionary ID field.');
      }
      pos += 4;
    }

    if (pos >= input.length) {
      throw const FormatException('Truncated LZ4 header checksum.');
    }
    final expectedHc =
        (_xxHash32(input, headerStart, pos - headerStart) >>> 8) & 0xFF;
    final actualHc = input[pos++];
    if (actualHc != expectedHc) {
      throw FormatException(
        'LZ4 header checksum mismatch: expected $expectedHc, got $actualHc.',
      );
    }

    final frameOut = BytesBuilder(copy: false);
    final history = blockIndep ? null : <int>[];

    while (true) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated LZ4 block size header.');
      }
      final blockHeader = _readUint32LE(input, pos);
      pos += 4;

      if (blockHeader == 0) {
        break;
      }

      final isUncompressed = (blockHeader & 0x80000000) != 0;
      final blockPayloadLen = blockHeader & 0x7FFFFFFF;
      if (blockPayloadLen > maxBlockSize) {
        throw FormatException(
          'LZ4 block payload length ($blockPayloadLen) exceeds max block size ($maxBlockSize).',
        );
      }
      if (pos + blockPayloadLen > input.length) {
        throw const FormatException('Truncated LZ4 block payload.');
      }

      final blockStart = pos;
      pos += blockPayloadLen;

      if (hasBlockChecksum) {
        if (pos + 4 > input.length) {
          throw const FormatException('Truncated LZ4 block checksum.');
        }
        final expectedBlockCrc = _readUint32LE(input, pos);
        pos += 4;
        final actualBlockCrc = _xxHash32(input, blockStart, blockPayloadLen);
        if (actualBlockCrc != expectedBlockCrc) {
          throw const FormatException('LZ4 block checksum mismatch.');
        }
      }

      if (isUncompressed) {
        final rawBlock = Uint8List.sublistView(
          input,
          blockStart,
          blockStart + blockPayloadLen,
        );
        if (blockIndep) {
          frameOut.add(rawBlock);
        } else {
          history!.addAll(rawBlock);
        }
      } else {
        if (blockIndep) {
          final decoded = _decompressBlock(
            input,
            blockStart,
            blockPayloadLen,
            maxBlockSize,
          );
          frameOut.add(decoded);
        } else {
          _decompressBlockInto(
            input,
            blockStart,
            blockPayloadLen,
            history!,
            maxBlockSize,
          );
        }
      }
    }

    final frameBytes = blockIndep
        ? frameOut.takeBytes()
        : Uint8List.fromList(history!);

    if (expectedContentSize != null &&
        frameBytes.length != expectedContentSize) {
      throw FormatException(
        'LZ4 content size mismatch: expected $expectedContentSize, got ${frameBytes.length}.',
      );
    }

    if (hasContentChecksum) {
      if (pos + 4 > input.length) {
        throw const FormatException('Truncated LZ4 content checksum.');
      }
      final expectedCrc = _readUint32LE(input, pos);
      pos += 4;
      final actualCrc = _xxHash32(frameBytes, 0, frameBytes.length);
      if (actualCrc != expectedCrc) {
        throw const FormatException('LZ4 content checksum mismatch.');
      }
    }

    totalOut.add(frameBytes);
  }

  return totalOut.takeBytes();
}

Uint8List? _compressBlock(Uint8List src, int baseOffset, int length) {
  if (length < _mfLimit) {
    return null;
  }

  final hashTable = Int32List(_hashTableSize)..fillRange(0, _hashTableSize, -1);
  final out = Uint8List(length);
  var outPos = 0;

  var anchor = baseOffset;
  var pos = baseOffset;
  final end = baseOffset + length;
  final mfLimitPos = end - _mfLimit;
  final matchLimitPos = end - _lastLiterals;

  int hash4(int p) {
    final seq = _readUint32LE(src, p);
    return (_imul32(seq, 2654435761) >>> (32 - _hashLog)) &
        (_hashTableSize - 1);
  }

  void writeLength(int extraLen) {
    var rem = extraLen;
    while (rem >= 255) {
      if (outPos >= out.length) return;
      out[outPos++] = 255;
      rem -= 255;
    }
    if (outPos < out.length) {
      out[outPos++] = rem;
    }
  }

  // First position cannot be a match yet; prime hash table.
  hashTable[hash4(pos)] = pos - baseOffset;
  pos++;

  while (pos <= mfLimitPos) {
    final h = hash4(pos);
    final refRel = hashTable[h];
    hashTable[h] = pos - baseOffset;

    final ref = baseOffset + refRel;
    final distance = pos - ref;
    if (refRel >= 0 &&
        distance <= _maxDistance &&
        src[ref] == src[pos] &&
        src[ref + 1] == src[pos + 1] &&
        src[ref + 2] == src[pos + 2] &&
        src[ref + 3] == src[pos + 3]) {
      final litLen = pos - anchor;
      final tokenPos = outPos++;
      if (tokenPos + litLen + 8 >= out.length) {
        return null;
      }

      if (litLen >= 15) {
        out[tokenPos] = 0xF0;
        writeLength(litLen - 15);
      } else {
        out[tokenPos] = litLen << 4;
      }

      if (outPos + litLen + 2 >= out.length) {
        return null;
      }
      out.setRange(outPos, outPos + litLen, src, anchor);
      outPos += litLen;

      // Write 2-byte match offset.
      out[outPos++] = distance & 0xFF;
      out[outPos++] = (distance >>> 8) & 0xFF;

      // Extend match forward.
      var matchLen = _minMatch;
      while (pos + matchLen < matchLimitPos &&
          src[ref + matchLen] == src[pos + matchLen]) {
        matchLen++;
      }

      final mlCode = matchLen - _minMatch;
      if (mlCode >= 15) {
        out[tokenPos] |= 0x0F;
        writeLength(mlCode - 15);
      } else {
        out[tokenPos] |= mlCode;
      }
      if (outPos >= out.length) {
        return null;
      }

      pos += matchLen;
      anchor = pos;
      if (pos <= mfLimitPos) {
        hashTable[hash4(pos - 2)] = pos - 2 - baseOffset;
      }
    } else {
      pos++;
    }
  }

  // Emit trailing literals.
  final lastLitLen = end - anchor;
  final tokenPos = outPos++;
  final extraBytes = lastLitLen >= 15 ? ((lastLitLen - 15) ~/ 255) + 1 : 0;
  if (tokenPos + 1 + extraBytes + lastLitLen >= out.length) {
    return null;
  }
  if (lastLitLen >= 15) {
    out[tokenPos] = 0xF0;
    writeLength(lastLitLen - 15);
  } else {
    out[tokenPos] = lastLitLen << 4;
  }
  out.setRange(outPos, outPos + lastLitLen, src, anchor);
  outPos += lastLitLen;

  if (outPos >= length) {
    return null;
  }
  return Uint8List.sublistView(out, 0, outPos);
}

Uint8List _decompressBlock(
  Uint8List src,
  int start,
  int length,
  int maxOutSize,
) {
  final out = Uint8List(maxOutSize);
  var outPos = 0;
  var pos = start;
  final end = start + length;

  while (pos < end) {
    final token = src[pos++];
    var litLen = (token >>> 4) & 0x0F;
    if (litLen == 15) {
      while (true) {
        if (pos >= end) {
          throw const FormatException('Truncated LZ4 literal length.');
        }
        final b = src[pos++];
        litLen += b;
        if (b != 255) break;
      }
    }

    if (pos + litLen > end) {
      throw const FormatException('Truncated LZ4 literal bytes.');
    }
    if (outPos + litLen > maxOutSize) {
      throw const FormatException('LZ4 decompressed block exceeds max size.');
    }
    out.setRange(outPos, outPos + litLen, src, pos);
    pos += litLen;
    outPos += litLen;

    if (pos >= end) {
      break;
    }

    if (pos + 2 > end) {
      throw const FormatException('Truncated LZ4 match offset.');
    }
    final offset = src[pos] | (src[pos + 1] << 8);
    pos += 2;
    if (offset == 0 || offset > outPos) {
      throw FormatException('Invalid LZ4 match offset: $offset.');
    }

    var matchLen = (token & 0x0F) + _minMatch;
    if ((token & 0x0F) == 15) {
      while (true) {
        if (pos >= end) {
          throw const FormatException('Truncated LZ4 match length.');
        }
        final b = src[pos++];
        matchLen += b;
        if (b != 255) break;
      }
    }

    if (outPos + matchLen > maxOutSize) {
      throw const FormatException('LZ4 decompressed block exceeds max size.');
    }
    var matchPos = outPos - offset;
    for (var i = 0; i < matchLen; i++) {
      out[outPos++] = out[matchPos++];
    }
  }

  return Uint8List.sublistView(out, 0, outPos);
}

void _decompressBlockInto(
  Uint8List src,
  int start,
  int length,
  List<int> history,
  int maxOutSize,
) {
  final startHistoryLen = history.length;
  var pos = start;
  final end = start + length;

  while (pos < end) {
    final token = src[pos++];
    var litLen = (token >>> 4) & 0x0F;
    if (litLen == 15) {
      while (true) {
        if (pos >= end) {
          throw const FormatException('Truncated LZ4 literal length.');
        }
        final b = src[pos++];
        litLen += b;
        if (b != 255) break;
      }
    }

    if (pos + litLen > end) {
      throw const FormatException('Truncated LZ4 literal bytes.');
    }
    if (history.length - startHistoryLen + litLen > maxOutSize) {
      throw const FormatException('LZ4 decompressed block exceeds max size.');
    }
    for (var i = 0; i < litLen; i++) {
      history.add(src[pos++]);
    }

    if (pos >= end) {
      break;
    }

    if (pos + 2 > end) {
      throw const FormatException('Truncated LZ4 match offset.');
    }
    final offset = src[pos] | (src[pos + 1] << 8);
    pos += 2;
    if (offset == 0 || offset > history.length || offset > _maxDistance) {
      throw FormatException('Invalid LZ4 match offset: $offset.');
    }

    var matchLen = (token & 0x0F) + _minMatch;
    if ((token & 0x0F) == 15) {
      while (true) {
        if (pos >= end) {
          throw const FormatException('Truncated LZ4 match length.');
        }
        final b = src[pos++];
        matchLen += b;
        if (b != 255) break;
      }
    }

    if (history.length - startHistoryLen + matchLen > maxOutSize) {
      throw const FormatException('LZ4 decompressed block exceeds max size.');
    }
    var matchPos = history.length - offset;
    for (var i = 0; i < matchLen; i++) {
      history.add(history[matchPos++]);
    }
  }
}

int _xxHash32(Uint8List data, int start, int length, [int seed = 0]) {
  var pos = start;
  final end = start + length;
  var h32 = 0;

  if (length >= 16) {
    var v1 = (seed + _xxPrime1 + _xxPrime2) & 0xFFFFFFFF;
    var v2 = (seed + _xxPrime2) & 0xFFFFFFFF;
    var v3 = seed & 0xFFFFFFFF;
    var v4 = (seed - _xxPrime1) & 0xFFFFFFFF;

    final limit = end - 16;
    while (pos <= limit) {
      v1 = _xxRound(v1, _readUint32LE(data, pos));
      v2 = _xxRound(v2, _readUint32LE(data, pos + 4));
      v3 = _xxRound(v3, _readUint32LE(data, pos + 8));
      v4 = _xxRound(v4, _readUint32LE(data, pos + 12));
      pos += 16;
    }

    h32 =
        (_rotl32(v1, 1) + _rotl32(v2, 7) + _rotl32(v3, 12) + _rotl32(v4, 18)) &
        0xFFFFFFFF;
  } else {
    h32 = (seed + _xxPrime5) & 0xFFFFFFFF;
  }

  h32 = (h32 + length) & 0xFFFFFFFF;

  while (pos + 4 <= end) {
    h32 = (h32 + _imul32(_readUint32LE(data, pos), _xxPrime3)) & 0xFFFFFFFF;
    h32 = _imul32(_rotl32(h32, 17), _xxPrime4);
    pos += 4;
  }

  while (pos < end) {
    h32 = (h32 + _imul32(data[pos], _xxPrime5)) & 0xFFFFFFFF;
    h32 = _imul32(_rotl32(h32, 11), _xxPrime1);
    pos++;
  }

  h32 ^= h32 >>> 15;
  h32 = _imul32(h32, _xxPrime2);
  h32 ^= h32 >>> 13;
  h32 = _imul32(h32, _xxPrime3);
  h32 ^= h32 >>> 16;

  return h32 & 0xFFFFFFFF;
}

int _xxRound(int acc, int lane) {
  var next = (acc + _imul32(lane, _xxPrime2)) & 0xFFFFFFFF;
  next = _rotl32(next, 13);
  return _imul32(next, _xxPrime1);
}

int _rotl32(int value, int shift) {
  final v = value & 0xFFFFFFFF;
  return ((v << shift) | (v >>> (32 - shift))) & 0xFFFFFFFF;
}

int _imul32(int a, int b) {
  final ua = a & 0xFFFFFFFF;
  final ub = b & 0xFFFFFFFF;
  final ah = ua >>> 16;
  final al = ua & 0xFFFF;
  final bh = ub >>> 16;
  final bl = ub & 0xFFFF;
  return ((al * bl) + (((ah * bl + al * bh) & 0xFFFF) << 16)) & 0xFFFFFFFF;
}

int _readUint32LE(Uint8List data, int offset) =>
    data[offset] |
    (data[offset + 1] << 8) |
    (data[offset + 2] << 16) |
    (data[offset + 3] << 24);
