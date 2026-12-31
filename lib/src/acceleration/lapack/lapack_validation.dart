import 'dart:math' as math;
import 'dart:typed_data';

/// Validated layout dimensions for an SVD (`dgesvd` / `sgesvd`) call.
typedef SvdLayout = ({
  String normJobu,
  String normJobvt,
  int minMN,
  bool computeU,
  bool computeVt,
  int uCols,
  int vtRows,
  int effLdu,
  int effLdvt,
});

/// Validates dimensions, job flags, leading dimensions, and buffer bounds for
/// `dgesvd` and `sgesvd`.
///
/// Returns an [SvdLayout] describing the effective output buffer geometry, or
/// `null` if any dimension, job flag (`'A'`, `'S'`, or `'N'`), offset, or
/// buffer length is invalid.
SvdLayout? validateSvdArgs({
  required String jobu,
  required String jobvt,
  required int m,
  required int n,
  required int aLength,
  required int aOffset,
  required int lda,
  required int sLength,
  required int sOffset,
  required int? uLength,
  required int uOffset,
  required int? ldu,
  required int? vtLength,
  required int vtOffset,
  required int? ldvt,
}) {
  if (m < 0 || n < 0 || lda < n || aOffset < 0 || sOffset < 0) return null;
  final normJobu = jobu.toUpperCase();
  final normJobvt = jobvt.toUpperCase();
  if (normJobu != 'A' && normJobu != 'S' && normJobu != 'N') return null;
  if (normJobvt != 'A' && normJobvt != 'S' && normJobvt != 'N') return null;
  final minMN = math.min(m, n);
  final computeU = normJobu != 'N';
  final computeVt = normJobvt != 'N';
  final uCols = normJobu == 'A' ? m : (normJobu == 'S' ? minMN : 0);
  final vtRows = normJobvt == 'A' ? n : (normJobvt == 'S' ? minMN : 0);
  final effLdu = ldu ?? uCols;
  final effLdvt = ldvt ?? n;
  if (computeU && (uLength == null || uOffset < 0 || effLdu < uCols)) {
    return null;
  }
  if (computeVt && (vtLength == null || vtOffset < 0 || effLdvt < n)) {
    return null;
  }
  if (m > 0 && n > 0) {
    if (aLength < aOffset + (m - 1) * lda + n) return null;
    if (sLength < sOffset + minMN) return null;
    if (computeU &&
        uCols > 0 &&
        uLength! < uOffset + (m - 1) * effLdu + uCols) {
      return null;
    }
    if (computeVt &&
        vtRows > 0 &&
        vtLength! < vtOffset + (vtRows - 1) * effLdvt + n) {
      return null;
    }
  }
  return (
    normJobu: normJobu,
    normJobvt: normJobvt,
    minMN: minMN,
    computeU: computeU,
    computeVt: computeVt,
    uCols: uCols,
    vtRows: vtRows,
    effLdu: effLdu,
    effLdvt: effLdvt,
  );
}

/// Returns `true` if all entries in the `m x n` row-major [Float64List] block
/// are finite.
bool isMatrixFinite64(Float64List a, int offset, int m, int n, int lda) {
  for (var i = 0; i < m; i++) {
    final row = offset + i * lda;
    for (var j = 0; j < n; j++) {
      if (!a[row + j].isFinite) return false;
    }
  }
  return true;
}

/// Returns `true` if all entries in the `m x n` row-major [Float32List] block
/// are finite.
bool isMatrixFinite32(Float32List a, int offset, int m, int n, int lda) {
  for (var i = 0; i < m; i++) {
    final row = offset + i * lda;
    for (var j = 0; j < n; j++) {
      if (!a[row + j].isFinite) return false;
    }
  }
  return true;
}
