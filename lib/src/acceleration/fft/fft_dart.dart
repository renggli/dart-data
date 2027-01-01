import 'dart:math' as math;
import 'dart:typed_data';

import '../../type/types/complex.dart';

/// Pure Dart reference implementation of Fast Fourier Transforms.
abstract final class FftDart {
  /// Computes the 1D discrete Fourier transform in-place on [buffer].
  static void fft({required Float64ComplexList buffer, bool inverse = false}) {
    final length = buffer.length;
    if (length <= 1) return;
    if ((length & (length - 1)) == 0) {
      fftInterleaved(data: buffer.data, length: length, inverse: inverse);
    } else {
      bluestein(buffer: buffer, inverse: inverse);
    }
  }

  /// Computes the discrete Fourier transform of an arbitrary-length [buffer]
  /// using Bluestein's chirp Z-transform algorithm in `O(N log N)` time.
  static void bluestein({
    required Float64ComplexList buffer,
    required bool inverse,
    void Function({required Float64ComplexList buffer, bool inverse})? innerFft,
  }) {
    final n = buffer.length;
    if (n <= 1) return;

    final m = nextPowerOf2(value: 2 * n - 1);
    final a = Float64ComplexList(m);
    final b = Float64ComplexList(m);

    final aData = a.data;
    final bData = b.data;
    final bufData = buffer.data;

    final sign = inverse ? 1.0 : -1.0;
    final scale = sign * math.pi / n;

    final wReal = Float64List(n);
    final wImag = Float64List(n);
    for (var i = 0; i < n; i++) {
      final angle = ((i * i) % (2 * n)) * scale;
      wReal[i] = math.cos(angle);
      wImag[i] = math.sin(angle);
    }

    for (var i = 0; i < n; i++) {
      final xR = bufData[2 * i];
      final xI = bufData[2 * i + 1];
      final wR = wReal[i];
      final wI = wImag[i];
      aData[2 * i] = xR * wR - xI * wI;
      aData[2 * i + 1] = xR * wI + xI * wR;
    }

    bData[0] = 1.0;
    bData[1] = 0.0;
    for (var i = 1; i < n; i++) {
      final wR = wReal[i];
      final wI = -wImag[i];
      bData[2 * i] = wR;
      bData[2 * i + 1] = wI;

      final wrapIdx = m - i;
      bData[2 * wrapIdx] = wR;
      bData[2 * wrapIdx + 1] = wI;
    }

    if (innerFft != null) {
      innerFft(buffer: a, inverse: false);
      innerFft(buffer: b, inverse: false);
    } else {
      fftInterleaved(data: aData, length: m, inverse: false);
      fftInterleaved(data: bData, length: m, inverse: false);
    }

    for (var i = 0; i < m; i++) {
      final ar = aData[2 * i];
      final ai = aData[2 * i + 1];
      final br = bData[2 * i];
      final bi = bData[2 * i + 1];
      aData[2 * i] = ar * br - ai * bi;
      aData[2 * i + 1] = ar * bi + ai * br;
    }

    if (innerFft != null) {
      innerFft(buffer: a, inverse: true);
    } else {
      fftInterleaved(data: aData, length: m, inverse: true);
    }

    final invFactor = inverse ? (1.0 / n) : 1.0;
    for (var i = 0; i < n; i++) {
      final cR = aData[2 * i];
      final cI = aData[2 * i + 1];
      final wR = wReal[i];
      final wI = wImag[i];
      buffer.data[2 * i] = (cR * wR - cI * wI) * invFactor;
      buffer.data[2 * i + 1] = (cR * wI + cI * wR) * invFactor;
    }
  }

  /// Cooley-Tukey decimation-in-time radix-2 FFT kernel operating directly on
  /// interleaved [data] buffer `[re0, im0, re1, im1, ...]`.
  static void fftInterleaved({
    required Float64List data,
    required int length,
    required bool inverse,
    int offset = 0,
    Float64List? twiddle,
  }) {
    if (length <= 1) return;

    // Bit-reversal permutation on interleaved buffer.
    for (var i = 1, j = 0; i < length; i++) {
      var bit = length >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final idxI = offset + (i << 1);
        final idxJ = offset + (j << 1);
        final tempR = data[idxI];
        final tempI = data[idxI + 1];
        data[idxI] = data[idxJ];
        data[idxI + 1] = data[idxJ + 1];
        data[idxJ] = tempR;
        data[idxJ + 1] = tempI;
      }
    }

    final table = twiddle ?? _buildTwiddleTable(length, inverse);

    // Cooley-Tukey decimation-in-time radix-2 FFT using exact twiddle table.
    for (var len = 2; len <= length; len <<= 1) {
      final halfLen = len >> 1;
      final step = halfLen << 1;
      final twStride = length ~/ len;
      for (var i = 0; i < length; i += len) {
        var uIdx = offset + (i << 1);
        var vIdx = uIdx + step;
        for (var j = 0; j < halfLen; j++) {
          final twIdx = (j * twStride) << 1;
          final omegaR = table[twIdx];
          final omegaI = table[twIdx + 1];

          final uR = data[uIdx];
          final uI = data[uIdx + 1];
          final vR = data[vIdx];
          final vI = data[vIdx + 1];

          final vProdR = vR * omegaR - vI * omegaI;
          final vProdI = vR * omegaI + vI * omegaR;

          data[uIdx] = uR + vProdR;
          data[uIdx + 1] = uI + vProdI;
          data[vIdx] = uR - vProdR;
          data[vIdx + 1] = uI - vProdI;

          uIdx += 2;
          vIdx += 2;
        }
      }
    }

    if (inverse) {
      final factor = 1.0 / length;
      final end = offset + (length << 1);
      for (var i = offset; i < end; i++) {
        data[i] *= factor;
      }
    }
  }

  /// Computes the 2D discrete Fourier transform in-place on a flat row-major
  /// [buffer] of dimensions [rows] x [columns].
  static void fft2({
    required Float64ComplexList buffer,
    required int rows,
    required int columns,
    required bool inverse,
  }) {
    if (rows < 0) {
      throw ArgumentError.value(rows, 'rows', 'Rows must be non-negative');
    }
    if (columns < 0) {
      throw ArgumentError.value(
        columns,
        'columns',
        'Columns must be non-negative',
      );
    }
    if (buffer.length != rows * columns) {
      throw ArgumentError.value(
        buffer.length,
        'buffer.length',
        'Buffer length must equal rows * columns ($rows * $columns = ${rows * columns})',
      );
    }
    if (rows == 0 || columns == 0) return;
    if ((rows & (rows - 1)) == 0 && (columns & (columns - 1)) == 0) {
      fft2Interleaved(
        data: buffer.data,
        rows: rows,
        cols: columns,
        inverse: inverse,
      );
      return;
    }

    fft2Separable(
      buffer: buffer,
      rows: rows,
      cols: columns,
      inverse: inverse,
      innerFft: fft,
    );
  }

  /// Computes a separable 2D DFT by transforming rows and columns via [innerFft].
  static void fft2Separable({
    required Float64ComplexList buffer,
    required int rows,
    required int cols,
    required bool inverse,
    required void Function({required Float64ComplexList buffer, bool inverse})
    innerFft,
  }) {
    final data = buffer.data;
    final rowStride = cols << 1;

    final rowBuf = Float64ComplexList(cols);
    final rowData = rowBuf.data;
    for (var r = 0; r < rows; r++) {
      final rowOffset = r * rowStride;
      rowData.setRange(0, rowStride, data, rowOffset);
      innerFft(buffer: rowBuf, inverse: inverse);
      data.setRange(rowOffset, rowOffset + rowStride, rowData);
    }

    final colBuf = Float64ComplexList(rows);
    final colData = colBuf.data;
    for (var c = 0; c < cols; c++) {
      var srcIdx = c << 1;
      var colIdx = 0;
      for (var r = 0; r < rows; r++) {
        colData[colIdx] = data[srcIdx];
        colData[colIdx + 1] = data[srcIdx + 1];
        colIdx += 2;
        srcIdx += rowStride;
      }
      innerFft(buffer: colBuf, inverse: inverse);
      var dstIdx = c << 1;
      colIdx = 0;
      for (var r = 0; r < rows; r++) {
        data[dstIdx] = colData[colIdx];
        data[dstIdx + 1] = colData[colIdx + 1];
        colIdx += 2;
        dstIdx += rowStride;
      }
    }
  }

  /// 2D FFT kernel operating directly on flat interleaved [data] buffer of size
  /// [rows] x [cols].
  static void fft2Interleaved({
    required Float64List data,
    required int rows,
    required int cols,
    required bool inverse,
  }) {
    final rowStride = cols << 1;
    final rowTwiddle = cols > 1 ? _buildTwiddleTable(cols, inverse) : null;
    final colTwiddle = rows > 1 ? _buildTwiddleTable(rows, inverse) : null;

    var rowOffset = 0;
    for (var r = 0; r < rows; r++, rowOffset += rowStride) {
      fftInterleaved(
        data: data,
        length: cols,
        inverse: inverse,
        offset: rowOffset,
        twiddle: rowTwiddle,
      );
    }

    final colBuffer = Float64List(rows << 1);
    for (var c = 0; c < cols; c++) {
      var srcIdx = c << 1;
      var colIdx = 0;
      for (var r = 0; r < rows; r++) {
        colBuffer[colIdx] = data[srcIdx];
        colBuffer[colIdx + 1] = data[srcIdx + 1];
        colIdx += 2;
        srcIdx += rowStride;
      }
      fftInterleaved(
        data: colBuffer,
        length: rows,
        inverse: inverse,
        twiddle: colTwiddle,
      );
      var dstIdx = c << 1;
      colIdx = 0;
      for (var r = 0; r < rows; r++) {
        data[dstIdx] = colBuffer[colIdx];
        data[dstIdx + 1] = colBuffer[colIdx + 1];
        colIdx += 2;
        dstIdx += rowStride;
      }
    }
  }

  /// Computes next power of 2 >= [value].
  static int nextPowerOf2({required int value}) {
    if (value <= 1) return 1;
    if (value > 0x40000000) {
      var power = 1 << 30;
      while (power > 0 && power < value) {
        power <<= 1;
      }
      if (power <= 0) {
        throw RangeError.value(
          value,
          'value',
          'Next power of 2 overflows signed integer range',
        );
      }
      return power;
    }
    var power = value - 1;
    power |= power >> 1;
    power |= power >> 2;
    power |= power >> 4;
    power |= power >> 8;
    power |= power >> 16;
    return power + 1;
  }

  static Float64List _buildTwiddleTable(int length, bool inverse) {
    final halfLen = length >> 1;
    final table = Float64List(length);
    final angle = (inverse ? 2.0 : -2.0) * math.pi / length;
    for (var k = 0; k < halfLen; k++) {
      final theta = k * angle;
      table[k << 1] = math.cos(theta);
      table[(k << 1) + 1] = math.sin(theta);
    }
    return table;
  }
}
