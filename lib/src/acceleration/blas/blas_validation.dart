import 'dart:typed_data';

import 'cblas_constants.dart';

/// Validates vector stride.
void checkBlasInc(int inc, String name) {
  if (inc == 0) {
    throw ArgumentError.value(inc, name, 'Stride must not be 0');
  }
}

/// Validates buffer offset.
void checkBlasOffset(int offset, int bufferLength, String name) {
  if (offset < 0 || offset > bufferLength) {
    throw RangeError.range(
      offset,
      0,
      bufferLength,
      name,
      'Offset is out of bounds',
    );
  }
}

/// Validates that vector elements fit within the buffer length.
void checkBlasVectorBounds(
  int bufferLength,
  int n,
  int offset,
  int inc,
  String name,
) {
  if (n < 0) {
    throw ArgumentError.value(n, 'n', 'Must be non-negative');
  }
  checkBlasOffset(offset, bufferLength, name);
  if (n == 0) return;
  final maxIdx = offset + (n - 1) * inc.abs();
  if (maxIdx >= bufferLength) {
    throw RangeError(
      'Vector $name bounds check failed: indices [$offset, $maxIdx] exceed buffer length $bufferLength',
    );
  }
}

/// Validates leading dimension for row-major layout.
void checkBlasMatrixLeadingDim(int ld, String name, int minCols) {
  if (minCols < 0) {
    throw ArgumentError.value(minCols, 'minCols', 'Must be non-negative');
  }
  final minAllowed = minCols > 1 ? minCols : 1;
  if (ld < minAllowed) {
    throw ArgumentError.value(
      ld,
      name,
      'Leading dimension must be >= max(1, $minCols) ($minAllowed)',
    );
  }
}

/// Validates that 2D matrix elements fit within the buffer length for row-major layout.
void checkBlasMatrixBounds(
  int bufferLength,
  int rows,
  int cols,
  int offset,
  int ld,
  String name,
) {
  if (rows < 0) {
    throw ArgumentError.value(rows, 'rows', 'Must be non-negative');
  }
  if (cols < 0) {
    throw ArgumentError.value(cols, 'cols', 'Must be non-negative');
  }
  checkBlasOffset(offset, bufferLength, name);
  if (rows == 0 || cols == 0) return;
  final requiredLength = offset + (rows - 1) * ld + cols;
  if (requiredLength > bufferLength) {
    throw RangeError(
      'Matrix $name bounds check failed: required length $requiredLength exceeds buffer length $bufferLength',
    );
  }
}

/// Mirrors the stored triangle of a symmetric matrix across the diagonal.
void mirrorSymmetricDouble(
  Float64List c,
  int cOffset,
  int n,
  int ldc,
  int uplo,
) {
  if (uplo == cblasUpper) {
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        c[cOffset + j * ldc + i] = c[cOffset + i * ldc + j];
      }
    }
  } else {
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < i; j++) {
        c[cOffset + j * ldc + i] = c[cOffset + i * ldc + j];
      }
    }
  }
}

/// Mirrors the stored triangle of a symmetric matrix across the diagonal.
void mirrorSymmetricFloat(
  Float32List c,
  int cOffset,
  int n,
  int ldc,
  int uplo,
) {
  if (uplo == cblasUpper) {
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        c[cOffset + j * ldc + i] = c[cOffset + i * ldc + j];
      }
    }
  } else {
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < i; j++) {
        c[cOffset + j * ldc + i] = c[cOffset + i * ldc + j];
      }
    }
  }
}

/// Fills an `rows x cols` row-major [Float64List] matrix block with zeros.
void zeroMatrix64(Float64List c, int offset, int rows, int cols, int ld) {
  for (var i = 0; i < rows; i++) {
    final row = offset + i * ld;
    c.fillRange(row, row + cols, 0.0);
  }
}

/// Fills an `rows x cols` row-major [Float32List] matrix block with zeros.
void zeroMatrix32(Float32List c, int offset, int rows, int cols, int ld) {
  for (var i = 0; i < rows; i++) {
    final row = offset + i * ld;
    c.fillRange(row, row + cols, 0.0);
  }
}

/// Scales an `rows x cols` row-major [Float64List] matrix block by [scale],
/// zeroing when `scale == 0.0` and leaving entries untouched when `scale == 1.0`.
void scaleMatrix64(
  Float64List c,
  int offset,
  int rows,
  int cols,
  int ld,
  double scale,
) {
  if (scale == 0.0) {
    zeroMatrix64(c, offset, rows, cols, ld);
  } else if (scale != 1.0) {
    for (var i = 0; i < rows; i++) {
      final row = offset + i * ld;
      for (var j = 0; j < cols; j++) {
        c[row + j] *= scale;
      }
    }
  }
}

/// Scales an `rows x cols` row-major [Float32List] matrix block by [scale],
/// zeroing when `scale == 0.0` and leaving entries untouched when `scale == 1.0`.
void scaleMatrix32(
  Float32List c,
  int offset,
  int rows,
  int cols,
  int ld,
  double scale,
) {
  if (scale == 0.0) {
    zeroMatrix32(c, offset, rows, cols, ld);
  } else if (scale != 1.0) {
    for (var i = 0; i < rows; i++) {
      final row = offset + i * ld;
      for (var j = 0; j < cols; j++) {
        c[row + j] *= scale;
      }
    }
  }
}

/// Scales the stored triangle of a symmetric `n x n` [Float64List] matrix by
/// [beta] and mirrors it across the diagonal.
void scaleSymmetricTriangle64(
  Float64List c,
  int offset,
  int n,
  int ld,
  int uplo,
  double beta,
) {
  final isUpper = uplo == cblasUpper;
  for (var i = 0; i < n; i++) {
    final jStart = isUpper ? i : 0;
    final jEnd = isUpper ? n : i + 1;
    for (var j = jStart; j < jEnd; j++) {
      final cIdx = offset + i * ld + j;
      c[cIdx] = beta == 0.0 ? 0.0 : beta * c[cIdx];
    }
  }
  mirrorSymmetricDouble(c, offset, n, ld, uplo);
}

/// Scales the stored triangle of a symmetric `n x n` [Float32List] matrix by
/// [beta] and mirrors it across the diagonal.
void scaleSymmetricTriangle32(
  Float32List c,
  int offset,
  int n,
  int ld,
  int uplo,
  double beta,
) {
  final isUpper = uplo == cblasUpper;
  for (var i = 0; i < n; i++) {
    final jStart = isUpper ? i : 0;
    final jEnd = isUpper ? n : i + 1;
    for (var j = jStart; j < jEnd; j++) {
      final cIdx = offset + i * ld + j;
      c[cIdx] = beta == 0.0 ? 0.0 : beta * c[cIdx];
    }
  }
  mirrorSymmetricFloat(c, offset, n, ld, uplo);
}

/// Scales an interleaved complex [Float64List] vector by `(br, bi)`, zeroing
/// when `(br, bi) == (0, 0)` and leaving entries untouched for `(1, 0)`.
void scaleComplexVector64(
  Float64List data,
  int offset,
  int len,
  int inc,
  double br,
  double bi,
) {
  final start = offset + (inc < 0 ? (1 - len) * inc : 0);
  if (br == 0.0 && bi == 0.0) {
    for (var i = 0; i < len; i++) {
      final p = 2 * (start + i * inc);
      data[p] = 0.0;
      data[p + 1] = 0.0;
    }
  } else if (br != 1.0 || bi != 0.0) {
    for (var i = 0; i < len; i++) {
      final p = 2 * (start + i * inc);
      final yr = data[p];
      final yi = data[p + 1];
      data[p] = br * yr - bi * yi;
      data[p + 1] = br * yi + bi * yr;
    }
  }
}

/// Scales an interleaved complex [Float64List] matrix block by `(br, bi)`,
/// zeroing when `(br, bi) == (0, 0)` and leaving entries untouched for `(1, 0)`.
void scaleComplexMatrix64(
  Float64List data,
  int offset,
  int rows,
  int cols,
  int ld,
  double br,
  double bi,
) {
  if (br == 0.0 && bi == 0.0) {
    for (var i = 0; i < rows; i++) {
      final row = 2 * (offset + i * ld);
      data.fillRange(row, row + 2 * cols, 0.0);
    }
  } else if (br != 1.0 || bi != 0.0) {
    for (var i = 0; i < rows; i++) {
      final row = offset + i * ld;
      for (var j = 0; j < cols; j++) {
        final p = 2 * (row + j);
        final cr = data[p];
        final ci = data[p + 1];
        data[p] = br * cr - bi * ci;
        data[p + 1] = br * ci + bi * cr;
      }
    }
  }
}
