import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../matrix.dart';
import '../vector.dart';

/// Extension methods providing real Schur decomposition on numeric matrices.
extension SchurMatrixExtension<T extends num> on Matrix<T> {
  /// Computes the real Schur decomposition `A = Q * T * Q^T` of this square
  /// matrix.
  SchurDecomposition get schur => SchurDecomposition(toDoubleMatrix());
}

/// Real Schur decomposition `A = Q * T * Q^T` of a real square matrix.
///
/// Factors a real `n x n` matrix `A` into an orthogonal matrix [q]
/// (`Q^T * Q = I`) and a real quasi-upper-triangular matrix [t] whose diagonal
/// consists of `1 x 1` blocks (real eigenvalues) and standardized `2 x 2`
/// blocks (complex-conjugate eigenvalue pairs).
///
/// Unlike an eigendecomposition, the Schur form exists for every square matrix
/// (including defective and non-normal matrices) and preserves full orthogonal
/// conditioning.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [0.0, -1.0],
///   [1.0, 0.0],
/// ]);
/// final s = a.schur;
/// // s.q * s.t * s.q.transposed ≈ a
/// ```
final class SchurDecomposition {
  /// Computes the real Schur decomposition of a square [matrix].
  ///
  /// Throws [ArgumentError] if [matrix] is not square.
  new(Matrix<num> matrix)
    : _n = matrix.columnCount,
      _q = Matrix<double>.identity(matrix.columnCount, type: DataType.float64),
      _t = Matrix<double>.filled(
        matrix.columnCount,
        matrix.columnCount,
        0.0,
        type: DataType.float64,
      ),
      _wr = Float64List(matrix.columnCount),
      _wi = Float64List(matrix.columnCount) {
    if (matrix.rowCount != matrix.columnCount) {
      throw ArgumentError(
        'Matrix must be square, got ${matrix.rowCount} x ${matrix.columnCount}.',
      );
    }
    if (_n == 0) return;

    final h = Float64List(_n * _n);
    final qBuf = Float64List(_n * _n);
    var allFinite = true;
    for (var i = 0; i < _n; i++) {
      qBuf[i * _n + i] = 1.0;
      for (var j = 0; j < _n; j++) {
        final v = matrix.getUnchecked(i, j).toDouble();
        if (!v.isFinite) allFinite = false;
        h[i * _n + j] = v;
      }
    }
    if (!allFinite) {
      _fillNaN();
      return;
    }

    if (_n == 1) {
      _t.setUnchecked(0, 0, h[0]);
      _wr[0] = h[0];
      _wi[0] = 0.0;
      return;
    }

    // 1. Reduce A to upper Hessenberg form: A = Q * H * Q^T.
    _hessenbergReduce(_n, h, qBuf);

    // 2. Francis double-shift implicit QR iteration to real Schur form.
    if (!_francisQr(_n, h, qBuf)) {
      _fillNaN();
      return;
    }

    // 3. Standardize 2x2 diagonal blocks and extract eigenvalues.
    _standardizeSchurBlocks(_n, h, qBuf, _wr, _wi);

    // Zero strict lower triangle below quasi-upper-triangular blocks.
    var row = 0;
    while (row < _n) {
      final blockSize = (row + 1 < _n && _wi[row] != 0.0) ? 2 : 1;
      for (var i = row + blockSize; i < _n; i++) {
        for (var j = row; j < row + blockSize; j++) {
          h[i * _n + j] = 0.0;
        }
      }
      row += blockSize;
    }

    for (var i = 0; i < _n; i++) {
      for (var j = 0; j < _n; j++) {
        _q.setUnchecked(i, j, qBuf[i * _n + j]);
        _t.setUnchecked(i, j, h[i * _n + j]);
      }
    }
  }

  final int _n;
  final Matrix<double> _q;
  final Matrix<double> _t;
  final Float64List _wr;
  final Float64List _wi;

  /// The orthogonal Schur vector matrix `Q` (`Q^T * Q = I`).
  Matrix<double> get q => _q.copy();

  /// The real quasi-upper-triangular Schur form `T` (`A = Q * T * Q^T`).
  Matrix<double> get t => _t.copy();

  /// Real parts of the eigenvalues extracted from the diagonal blocks of [t].
  Vector<double> get realEigenvalues => Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [_n]),
      data: Float64List.fromList(_wr),
    ),
  );

  /// Imaginary parts of the eigenvalues extracted from the diagonal blocks of
  /// [t].
  Vector<double> get imaginaryEigenvalues => Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [_n]),
      data: Float64List.fromList(_wi),
    ),
  );

  /// All eigenvalues as [Complex] values in Schur diagonal order.
  List<Complex> get eigenvalues => [
    for (var i = 0; i < _n; i++) Complex(_wr[i], _wi[i]),
  ];

  void _fillNaN() {
    for (var i = 0; i < _n; i++) {
      _wr[i] = double.nan;
      _wi[i] = double.nan;
      for (var j = 0; j < _n; j++) {
        _q.setUnchecked(i, j, double.nan);
        _t.setUnchecked(i, j, double.nan);
      }
    }
  }
}

/// Reduces `h` in-place to upper Hessenberg form via Householder reflections
/// and accumulates the orthogonal similarity matrix into `q`.
void _hessenbergReduce(int n, Float64List h, Float64List q) {
  final v = Float64List(n);
  for (var k = 0; k < n - 2; k++) {
    var scale = 0.0;
    for (var i = k + 1; i < n; i++) {
      final a = h[i * n + k].abs();
      if (a > scale) scale = a;
    }
    if (scale == 0.0) continue;

    var sumSq = 0.0;
    for (var i = k + 1; i < n; i++) {
      final val = h[i * n + k] / scale;
      v[i] = val;
      sumSq += val * val;
    }
    final sigma = v[k + 1] >= 0.0 ? math.sqrt(sumSq) : -math.sqrt(sumSq);
    final v0 = v[k + 1] + sigma;
    v[k + 1] = v0;
    final beta = 2.0 / (sumSq - (v0 - sigma) * (v0 - sigma) + v0 * v0);
    if (!beta.isFinite || beta == 0.0) continue;

    // Left multiply H[k+1:n, k:n] by (I - beta * v * v^T).
    for (var j = k; j < n; j++) {
      var dot = 0.0;
      for (var i = k + 1; i < n; i++) {
        dot += v[i] * h[i * n + j];
      }
      final factor = beta * dot;
      for (var i = k + 1; i < n; i++) {
        h[i * n + j] -= factor * v[i];
      }
    }
    // Zero exact sub-subdiagonals in column k.
    for (var i = k + 2; i < n; i++) {
      h[i * n + k] = 0.0;
    }

    // Right multiply H[0:n, k+1:n] by (I - beta * v * v^T).
    for (var i = 0; i < n; i++) {
      var dot = 0.0;
      final rowOff = i * n;
      for (var j = k + 1; j < n; j++) {
        dot += h[rowOff + j] * v[j];
      }
      final factor = beta * dot;
      for (var j = k + 1; j < n; j++) {
        h[rowOff + j] -= factor * v[j];
      }
    }

    // Accumulate Q <- Q * (I - beta * v * v^T).
    for (var i = 0; i < n; i++) {
      var dot = 0.0;
      final rowOff = i * n;
      for (var j = k + 1; j < n; j++) {
        dot += q[rowOff + j] * v[j];
      }
      final factor = beta * dot;
      for (var j = k + 1; j < n; j++) {
        q[rowOff + j] -= factor * v[j];
      }
    }
  }
}

/// Francis double-shift implicit QR iteration on upper Hessenberg matrix `h`
/// updating orthogonal matrix `q` in-place.
bool _francisQr(int n, Float64List h, Float64List q) {
  const eps = 2.220446049250313e-16;
  var norm = 0.0;
  for (var i = 0; i < n; i++) {
    for (var j = math.max(0, i - 1); j < n; j++) {
      norm += h[i * n + j].abs();
    }
  }
  if (norm == 0.0) return true;

  var hi = n - 1;
  var iter = 0;
  var totalIter = 0;
  final maxTotalIter = math.max(300, 40 * n);

  while (hi >= 1) {
    // Look for a negligible subdiagonal element h[lo, lo - 1].
    var lo = hi;
    while (lo > 0) {
      var s = h[(lo - 1) * n + lo - 1].abs() + h[lo * n + lo].abs();
      if (s == 0.0) s = norm;
      if (h[lo * n + lo - 1].abs() <= eps * s) {
        h[lo * n + lo - 1] = 0.0;
        break;
      }
      lo--;
    }

    if (lo == hi) {
      // 1x1 block converged.
      hi--;
      iter = 0;
      continue;
    }
    if (lo == hi - 1) {
      // 2x2 block converged.
      hi -= 2;
      iter = 0;
      continue;
    }

    iter++;
    totalIter++;
    if (totalIter > maxTotalIter) return false;

    // Choose double shift (Francis or exceptional ad-hoc shift).
    double p;
    double r;
    double s;
    final m = hi - 1;
    if (iter == 10 || iter == 20) {
      final w = h[hi * n + m].abs() + h[m * n + hi - 2].abs();
      final shift = 0.75 * w;
      p = shift;
      r = shift;
      s = -0.4375 * w * w;
    } else if (iter % 15 == 0) {
      final w = h[hi * n + m].abs() + h[m * n + hi - 2].abs();
      final shift = 0.9 * w + eps * norm;
      p = shift;
      r = 0.5 * shift;
      s = -0.3 * w * w;
    } else {
      final h11 = h[m * n + m];
      final h12 = h[m * n + hi];
      final h21 = h[hi * n + m];
      final h22 = h[hi * n + hi];
      p = h11;
      r = h22;
      s = h12 * h21;
    }

    // Look for two consecutive small subdiagonal elements to start bulge chase.
    var start = hi - 2;
    var x = 0.0;
    var y = 0.0;
    var z = 0.0;
    while (start >= lo) {
      final hkk = h[start * n + start];
      final hk1k = h[(start + 1) * n + start];
      final hkk1 = h[start * n + start + 1];
      final hk1k1 = h[(start + 1) * n + start + 1];
      final hk2k1 = h[(start + 2) * n + start + 1];

      x = (hkk - p) * (hkk - r) - s + hkk1 * hk1k;
      y = hk1k * (hkk + hk1k1 - p - r);
      z = hk1k * hk2k1;

      final scale = x.abs() + y.abs() + z.abs();
      if (scale > 0.0) {
        x /= scale;
        y /= scale;
        z /= scale;
      }
      if (start == lo) break;
      final lhs = h[start * n + start - 1].abs() * (y.abs() + z.abs());
      final rhs =
          eps *
          x.abs() *
          (h[(start - 1) * n + start - 1].abs() + hkk.abs() + hk1k1.abs());
      if (lhs <= rhs) break;
      start--;
    }

    // Chase the 3x3 bulge down to hi.
    for (var k = start; k <= hi - 1; k++) {
      final notLast = k != hi - 1;
      if (k != start) {
        x = h[k * n + k - 1];
        y = h[(k + 1) * n + k - 1];
        z = notLast ? h[(k + 2) * n + k - 1] : 0.0;
      }
      final scale = x.abs() + y.abs() + z.abs();
      if (scale == 0.0) continue;
      x /= scale;
      y /= scale;
      z /= scale;

      var norm3 = math.sqrt(x * x + y * y + z * z);
      if (x < 0.0) norm3 = -norm3;
      if (norm3 == 0.0) continue;

      if (k != start) {
        h[k * n + k - 1] = -norm3 * scale;
        h[(k + 1) * n + k - 1] = 0.0;
        if (notLast) h[(k + 2) * n + k - 1] = 0.0;
      } else if (start > lo) {
        h[k * n + k - 1] = -h[k * n + k - 1];
      }

      x += norm3;
      final v1 = x / norm3;
      final v2 = y / norm3;
      final v3 = z / norm3;
      final t2 = y / x;
      final t3 = z / x;

      // Row modification: left multiply rows k..k+2, cols k..n-1.
      for (var j = k; j < n; j++) {
        var sum = h[k * n + j] + t2 * h[(k + 1) * n + j];
        if (notLast) {
          sum += t3 * h[(k + 2) * n + j];
          h[(k + 2) * n + j] -= sum * v3;
        }
        h[(k + 1) * n + j] -= sum * v2;
        h[k * n + j] -= sum * v1;
      }

      // Column modification: right multiply rows 0..min(k+3, hi), cols k..k+2.
      final rowEnd = math.min(k + 3, hi);
      for (var i = 0; i <= rowEnd; i++) {
        var sum = v1 * h[i * n + k] + v2 * h[i * n + k + 1];
        if (notLast) {
          sum += v3 * h[i * n + k + 2];
          h[i * n + k + 2] -= sum * t3;
        }
        h[i * n + k + 1] -= sum * t2;
        h[i * n + k] -= sum;
      }

      // Accumulate into Q: right multiply rows 0..n-1, cols k..k+2.
      for (var i = 0; i < n; i++) {
        var sum = v1 * q[i * n + k] + v2 * q[i * n + k + 1];
        if (notLast) {
          sum += v3 * q[i * n + k + 2];
          q[i * n + k + 2] -= sum * t3;
        }
        q[i * n + k + 1] -= sum * t2;
        q[i * n + k] -= sum;
      }
    }
  }
  return true;
}

/// Standardizes all `2 x 2` diagonal blocks of real Schur matrix `h` using
/// LAPACK `dlanv2` rotations and extracts `(wr, wi)` eigenvalues.
void _standardizeSchurBlocks(
  int n,
  Float64List h,
  Float64List q,
  Float64List wr,
  Float64List wi,
) {
  var i = 0;
  while (i < n) {
    if (i + 1 < n && h[(i + 1) * n + i] != 0.0) {
      final res = _dlanv2(
        h[i * n + i],
        h[i * n + i + 1],
        h[(i + 1) * n + i],
        h[(i + 1) * n + i + 1],
      );
      h[i * n + i] = res.a;
      h[i * n + i + 1] = res.b;
      h[(i + 1) * n + i] = res.c;
      h[(i + 1) * n + i + 1] = res.d;

      final cs = res.cs;
      final sn = res.sn;
      if (sn != 0.0 || cs != 1.0) {
        // Apply G^T from the left to rows (i, i+1), cols i+2..n-1.
        for (var j = i + 2; j < n; j++) {
          final t1 = h[i * n + j];
          final t2 = h[(i + 1) * n + j];
          h[i * n + j] = cs * t1 + sn * t2;
          h[(i + 1) * n + j] = -sn * t1 + cs * t2;
        }
        // Apply G from the right to rows 0..i-1, cols (i, i+1).
        for (var r = 0; r < i; r++) {
          final t1 = h[r * n + i];
          final t2 = h[r * n + i + 1];
          h[r * n + i] = cs * t1 + sn * t2;
          h[r * n + i + 1] = -sn * t1 + cs * t2;
        }
        // Accumulate into Q: right multiply rows 0..n-1, cols (i, i+1).
        for (var r = 0; r < n; r++) {
          final t1 = q[r * n + i];
          final t2 = q[r * n + i + 1];
          q[r * n + i] = cs * t1 + sn * t2;
          q[r * n + i + 1] = -sn * t1 + cs * t2;
        }
      }

      wr[i] = res.rt1r;
      wi[i] = res.rt1i;
      wr[i + 1] = res.rt2r;
      wi[i + 1] = res.rt2i;
      i += 2;
    } else {
      wr[i] = h[i * n + i];
      wi[i] = 0.0;
      i++;
    }
  }
}

/// Computes the Schur factorization of a `2 x 2` real matrix `[[a, b], [c, d]]`
/// in standard LAPACK `dlanv2` form: `G^T * M * G = [[a', b'], [c', d']]`.
({
  double a,
  double b,
  double c,
  double d,
  double rt1r,
  double rt1i,
  double rt2r,
  double rt2i,
  double cs,
  double sn,
})
_dlanv2(double a, double b, double c, double d) {
  const eps = 2.220446049250313e-16;
  var cs = 1.0;
  var sn = 0.0;

  if (c == 0.0) {
    // Already upper triangular.
  } else if (b == 0.0) {
    // Swap rows and columns.
    cs = 0.0;
    sn = 1.0;
    final tmp = d;
    d = a;
    a = tmp;
    b = -c;
    c = 0.0;
  } else if ((a - d) == 0.0 && (b < 0.0) != (c < 0.0)) {
    // Already in standard complex-conjugate form.
  } else {
    var temp = a - d;
    final p = 0.5 * temp;
    final bcmax = math.max(b.abs(), c.abs());
    final bcmis =
        math.min(b.abs(), c.abs()) *
        (b < 0.0 ? -1.0 : 1.0) *
        (c < 0.0 ? -1.0 : 1.0);
    final scale = math.max(p.abs(), bcmax);
    var z = (p / scale) * p + (bcmax / scale) * bcmis;
    if (z >= 4.0 * eps) {
      // Real eigenvalues: triangularize the 2x2 block.
      final root = math.sqrt(scale) * math.sqrt(z);
      z = p + (p >= 0.0 ? root : -root);
      a = d + z;
      d -= (bcmax / z) * bcmis;
      final tau = _hypot(c, z);
      cs = z / tau;
      sn = c / tau;
      b -= c;
      c = 0.0;
    } else {
      // Complex eigenvalues (or nearly equal real eigenvalues): equalize a & d.
      final sigma = b + c;
      final tau = _hypot(sigma, temp);
      cs = math.sqrt(0.5 * (1.0 + sigma.abs() / tau));
      sn = -(p / (tau * cs)) * (sigma < 0.0 ? -1.0 : 1.0);

      final aa = a * cs + b * sn;
      final bb = -a * sn + b * cs;
      final cc = c * cs + d * sn;
      final dd = -c * sn + d * cs;

      a = aa * cs + cc * sn;
      b = bb * cs + dd * sn;
      c = -aa * sn + cc * cs;
      d = -bb * sn + dd * cs;

      temp = 0.5 * (a + d);
      a = temp;
      d = temp;

      if (c != 0.0) {
        if (b != 0.0) {
          if ((b < 0.0) == (c < 0.0)) {
            // Real eigenvalues after equalization.
            final sab = math.sqrt(b.abs());
            final sac = math.sqrt(c.abs());
            final p2 = (c < 0.0 ? -1.0 : 1.0) * sab * sac;
            final tau2 = 1.0 / math.sqrt((b + c).abs());
            a = temp + p2;
            d = temp - p2;
            b -= c;
            c = 0.0;
            final cs1 = sab * tau2;
            final sn1 = sac * tau2;
            final nextCs = cs * cs1 - sn * sn1;
            final nextSn = cs * sn1 + sn * cs1;
            cs = nextCs;
            sn = nextSn;
          }
        } else {
          b = -c;
          c = 0.0;
          final tmpCs = cs;
          cs = -sn;
          sn = tmpCs;
        }
      }
    }
  }

  final rt1r = a;
  final rt2r = d;
  final double rt1i;
  final double rt2i;
  if (c == 0.0) {
    rt1i = 0.0;
    rt2i = 0.0;
  } else {
    rt1i = math.sqrt(b.abs()) * math.sqrt(c.abs());
    rt2i = -rt1i;
  }

  return (
    a: a,
    b: b,
    c: c,
    d: d,
    rt1r: rt1r,
    rt1i: rt1i,
    rt2r: rt2r,
    rt2i: rt2i,
    cs: cs,
    sn: sn,
  );
}

double _hypot(double a, double b) {
  final aa = a.abs();
  final bb = b.abs();
  if (aa > bb) {
    final r = bb / aa;
    return aa * math.sqrt(1.0 + r * r);
  }
  if (bb == 0.0) return 0.0;
  final r = aa / bb;
  return bb * math.sqrt(1.0 + r * r);
}
