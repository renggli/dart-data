import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../tensor/layout.dart';
import '../../tensor/tensor.dart';
import '../../type/data_type.dart';
import '../decomposition/eigenvalue.dart';
import '../decomposition/svd.dart';
import '../matrix.dart';
import '../operator.dart';
import '../vector.dart';

/// Selection criterion for target eigenvalues in [eigs].
enum EigenTarget {
  /// Largest eigenvalues by modulus `|lambda|`.
  largestMagnitude,

  /// Smallest eigenvalues by modulus `|lambda|`.
  smallestMagnitude,

  /// Eigenvalues with the largest real part `Re(lambda)`.
  largestReal,

  /// Eigenvalues with the smallest real part `Re(lambda)`.
  smallestReal,
}

/// Result of a partial matrix-free eigenvalue computation via [eigs].
final class SparseEigenResult {
  /// Creates a sparse eigenvalue result.
  const new({
    required this.eigenvalues,
    required this.eigenvectors,
    required this.iterations,
    required this.converged,
  });

  /// Computed target eigenvalues.
  final List<Complex> eigenvalues;

  /// Matrix whose columns are unit-norm right eigenvectors corresponding to
  /// [eigenvalues].
  final Matrix<Complex> eigenvectors;

  /// Number of restart cycles performed.
  final int iterations;

  /// Whether all requested eigenpairs met the residual tolerance.
  final bool converged;
}

/// Result of a matrix-free truncated singular value decomposition via [svds].
final class TruncatedSvdResult {
  /// Creates a truncated SVD result `A ≈ U * diag(s) * V^T`.
  const new({
    required this.u,
    required this.s,
    required this.vt,
    required this.iterations,
    required this.converged,
  });

  /// Orthonormal left singular vectors (`m x k`).
  final Matrix<double> u;

  /// Largest `k` singular values in descending order.
  final Vector<double> s;

  /// Orthonormal right singular vectors stored row-wise (`k x n`).
  final Matrix<double> vt;

  /// Number of restart cycles performed.
  final int iterations;

  /// Whether all `k` singular triplets met the residual tolerance.
  final bool converged;
}

/// Computes [k] target eigenvalues and right eigenvectors of a square real
/// [LinearOperator] [a] without forming a dense matrix.
///
/// When [symmetric] is `true`, executes thick-restart Lanczos with full
/// two-pass reorthogonalization. For general (non-symmetric) operators,
/// executes Implicitly Restarted Arnoldi (IRA) with exact polynomial shifts.
///
/// Throws [ArgumentError] if [a] is not square, `k < 1`, `k >= n` (when
/// `n > 0` and `k > n`), or parameters are invalid.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [4.0, 1.0, 0.0, 0.0],
///   [1.0, 3.0, 1.0, 0.0],
///   [0.0, 1.0, 2.0, 1.0],
///   [0.0, 0.0, 1.0, 1.0],
/// ]);
/// final res = eigs(a, k: 2, symmetric: true);
/// print(res.eigenvalues);
/// ```
SparseEigenResult eigs(
  LinearOperator<double> a, {
  int k = 6,
  EigenTarget which = EigenTarget.largestMagnitude,
  bool symmetric = false,
  int? subspaceSize,
  double tolerance = 1e-10,
  int maxIterations = 300,
  Vector<double>? v0,
}) {
  final n = a.rowCount;
  if (n != a.columnCount) {
    throw ArgumentError(
      'Operator must be square, got ${a.rowCount} x ${a.columnCount}.',
    );
  }
  if (k < 1 || k > n) {
    throw ArgumentError.value(
      k,
      'k',
      'Requested eigenpair count k must be between 1 and $n.',
    );
  }
  if (tolerance.isNaN || tolerance <= 0.0) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxIterations < 1) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'maxIterations must be >= 1.',
    );
  }
  if (v0 != null && v0.length != n) {
    throw ArgumentError(
      'Initial vector v0 length (${v0.length}) must match dimension $n.',
    );
  }

  final m = subspaceSize ?? math.min(n, math.max(2 * k + 4, 20));
  final effM = m.clamp(math.min(n, math.max(k + 2, 3)), n).toInt();

  if (symmetric) {
    return _lanczosSymmetric(
      a,
      k: k,
      m: effM,
      which: which,
      tolerance: tolerance,
      maxIterations: maxIterations,
      v0: v0,
    );
  }
  return _arnoldiGeneral(
    a,
    k: k,
    m: effM,
    which: which,
    tolerance: tolerance,
    maxIterations: maxIterations,
    v0: v0,
  );
}

/// Computes the [k] largest singular values and singular vectors of an `m x n`
/// real [LinearOperator] [a] using thick-restart Golub-Kahan-Lanczos
/// bidiagonalization (IRLBA).
///
/// Requires only matrix-vector products `a.apply` and `a.applyTranspose`,
/// avoiding explicit formation of `A^T * A` and preserving accuracy for small
/// singular values.
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [3.0, 0.0, 0.0],
///   [0.0, 2.0, 0.0],
///   [0.0, 0.0, 1.0],
///   [0.0, 0.0, 0.0],
/// ]);
/// final res = svds(a, k: 2);
/// print(res.s); // [3.0, 2.0]
/// ```
TruncatedSvdResult svds(
  LinearOperator<double> a, {
  int k = 6,
  int? subspaceSize,
  double tolerance = 1e-10,
  int maxIterations = 300,
  Vector<double>? v0,
}) {
  final rows = a.rowCount;
  final cols = a.columnCount;
  final minDim = math.min(rows, cols);
  if (k < 1 || k > minDim) {
    throw ArgumentError.value(
      k,
      'k',
      'Requested singular value count k must be between 1 and $minDim.',
    );
  }
  if (tolerance.isNaN || tolerance <= 0.0) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxIterations < 1) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'maxIterations must be >= 1.',
    );
  }
  if (v0 != null && v0.length != cols) {
    throw ArgumentError(
      'Initial vector v0 length (${v0.length}) must match columnCount $cols.',
    );
  }

  final workDim = (subspaceSize ?? math.min(minDim, math.max(2 * k + 4, 20)))
      .clamp(math.min(minDim, math.max(k + 2, 3)), minDim)
      .toInt();
  return _irlba(
    a,
    k: k,
    workDim: workDim,
    tolerance: tolerance,
    maxIterations: maxIterations,
    v0: v0,
  );
}

SparseEigenResult _lanczosSymmetric(
  LinearOperator<double> a, {
  required int k,
  required int m,
  required EigenTarget which,
  required double tolerance,
  required int maxIterations,
  required Vector<double>? v0,
}) {
  final n = a.rowCount;
  final basis = List<Float64List>.generate(m + 1, (_) => Float64List(n));
  final h = Float64List(m * m);

  // Seed starting unit vector.
  final startVec = _initialUnitVector(n, v0);
  basis[0].setAll(0, startVec);

  var startCol = 0;
  var converged = false;
  var iterations = 0;
  var lastRitzVals = <double>[];
  var lastRitzVecs = Matrix<double>.filled(m, m, 0.0, type: DataType.float64);
  var activeSize = m;
  var lastOrder = <int>[];

  for (var iter = 1; iter <= maxIterations; iter++) {
    iterations = iter;
    var f = Float64List(n);
    var beta = 0.0;
    activeSize = m;

    // Extend Lanczos factorization from startCol to m - 1.
    for (var j = startCol; j < m; j++) {
      final w = _applyOp(a, basis[j]);
      if (j > 0 && startCol == 0) {
        final prevBeta = h[j * m + j - 1];
        for (var i = 0; i < n; i++) {
          w[i] -= prevBeta * basis[j - 1][i];
        }
      } else if (startCol > 0 && j == startCol) {
        // Subtract thick-restart coupling terms from previous Ritz vectors.
        for (var i = 0; i < startCol; i++) {
          final hij = h[i * m + j];
          final bi = basis[i];
          for (var r = 0; r < n; r++) {
            w[r] -= hij * bi[r];
          }
        }
      } else if (j > startCol) {
        final prevBeta = h[j * m + j - 1];
        final prev = basis[j - 1];
        for (var r = 0; r < n; r++) {
          w[r] -= prevBeta * prev[r];
        }
      }

      // Compute diagonal alpha_j and full two-pass reorthogonalization.
      final alpha = _dot(basis[j], w);
      h[j * m + j] = alpha;
      for (var r = 0; r < n; r++) {
        w[r] -= alpha * basis[j][r];
      }
      _reorthogonalize(w, basis, j + 1);

      beta = _norm2(w);
      if (j + 1 < m) {
        if (beta <= 1e-14) {
          // Invariant subspace found; generate a fresh orthogonal direction.
          final fresh = _orthogonalRandom(basis, j + 1, n, iter * 997 + j);
          if (fresh == null) {
            activeSize = j + 1;
            f = Float64List(n);
            beta = 0.0;
            break;
          }
          basis[j + 1].setAll(0, fresh);
          h[(j + 1) * m + j] = 0.0;
          h[j * m + j + 1] = 0.0;
        } else {
          final inv = 1.0 / beta;
          final next = basis[j + 1];
          for (var r = 0; r < n; r++) {
            next[r] = w[r] * inv;
          }
          h[(j + 1) * m + j] = beta;
          h[j * m + j + 1] = beta;
        }
      } else {
        f = w;
      }
    }

    // Solve projected activeSize x activeSize symmetric eigenproblem.
    final proj = Matrix<double>.filled(
      activeSize,
      activeSize,
      0.0,
      type: DataType.float64,
    );
    for (var i = 0; i < activeSize; i++) {
      for (var j = i; j < activeSize; j++) {
        final sym = 0.5 * (h[i * m + j] + h[j * m + i]);
        proj.setUnchecked(i, j, sym);
        proj.setUnchecked(j, i, sym);
      }
    }
    final eig = EigenvalueDecomposition(proj);
    final vals = [
      for (var i = 0; i < activeSize; i++) eig.realEigenvalues.getUnchecked(i),
    ];
    final vecs = eig.v;

    final order = _rankEigenvalues([
      for (final v in vals) Complex(v, 0.0),
    ], which);
    lastRitzVals = vals;
    lastRitzVecs = vecs;
    lastOrder = order;

    // Check residual bounds |beta * y_i[activeSize - 1]| for top k pairs.
    var allConv = true;
    for (var idx = 0; idx < k; idx++) {
      final col = order[idx];
      final res = beta * vecs.getUnchecked(activeSize - 1, col).abs();
      final scale = math.max(1.0, vals[col].abs());
      if (res > tolerance * scale) {
        allConv = false;
        break;
      }
    }
    if (allConv || activeSize == n) {
      converged = allConv || activeSize == n;
      break;
    }

    // Thick-restart keeping p = min(activeSize - 2, max(k + 2, activeSize ~/ 2))
    // Ritz vectors (at least 1).
    final p = math.max(
      1,
      math.min(activeSize - 2, math.max(k + 2, activeSize ~/ 2)),
    );
    final newBasis = List<Float64List>.generate(p + 1, (_) => Float64List(n));
    for (var j = 0; j < p; j++) {
      final col = order[j];
      final dst = newBasis[j];
      for (var r = 0; r < activeSize; r++) {
        final coeff = vecs.getUnchecked(r, col);
        final br = basis[r];
        for (var i = 0; i < n; i++) {
          dst[i] += coeff * br[i];
        }
      }
    }
    // Normalized residual vector becomes basis[p].
    final fNorm = _norm2(f);
    if (fNorm <= 1e-14) {
      converged = true;
      break;
    }
    final invF = 1.0 / fNorm;
    for (var i = 0; i < n; i++) {
      newBasis[p][i] = f[i] * invF;
    }
    _reorthogonalize(newBasis[p], newBasis, p);
    final reNorm = _norm2(newBasis[p]);
    if (reNorm <= 1e-14) {
      converged = true;
      break;
    }
    for (var i = 0; i < n; i++) {
      newBasis[p][i] /= reNorm;
    }

    // Rebuild arrow matrix H for thick restart.
    h.fillRange(0, m * m, 0.0);
    for (var j = 0; j < p; j++) {
      final col = order[j];
      basis[j].setAll(0, newBasis[j]);
      h[j * m + j] = vals[col];
      final coupling = fNorm * vecs.getUnchecked(activeSize - 1, col);
      h[j * m + p] = coupling;
      h[p * m + j] = coupling;
    }
    basis[p].setAll(0, newBasis[p]);
    startCol = p;
  }

  final outVals = <Complex>[];
  final outVecs = Matrix<Complex>.filled(
    n,
    k,
    Complex.zero,
    type: DataType.complex,
  );
  for (var idx = 0; idx < k; idx++) {
    final col = lastOrder[idx];
    outVals.add(Complex(lastRitzVals[col], 0.0));
    final v = Float64List(n);
    for (var r = 0; r < activeSize; r++) {
      final coeff = lastRitzVecs.getUnchecked(r, col);
      final br = basis[r];
      for (var i = 0; i < n; i++) {
        v[i] += coeff * br[i];
      }
    }
    final vNorm = _norm2(v);
    final inv = vNorm > 0.0 ? 1.0 / vNorm : 1.0;
    for (var i = 0; i < n; i++) {
      outVecs.setUnchecked(i, idx, Complex(v[i] * inv, 0.0));
    }
  }
  return SparseEigenResult(
    eigenvalues: outVals,
    eigenvectors: outVecs,
    iterations: iterations,
    converged: converged,
  );
}

SparseEigenResult _arnoldiGeneral(
  LinearOperator<double> a, {
  required int k,
  required int m,
  required EigenTarget which,
  required double tolerance,
  required int maxIterations,
  required Vector<double>? v0,
}) {
  final n = a.rowCount;
  final basis = List<Float64List>.generate(m + 1, (_) => Float64List(n));
  final h = Float64List(m * m);

  final startVec = _initialUnitVector(n, v0);
  basis[0].setAll(0, startVec);

  var startCol = 0;
  var converged = false;
  var iterations = 0;
  var activeSize = m;
  var lastRitzVals = <Complex>[];
  var lastRitzVecs = Matrix<Complex>.filled(
    m,
    m,
    Complex.zero,
    type: DataType.complex,
  );
  var lastOrder = <int>[];

  for (var iter = 1; iter <= maxIterations; iter++) {
    iterations = iter;
    var f = Float64List(n);
    var beta = 0.0;
    activeSize = m;

    // Extend Arnoldi factorization A * V_m = V_m * H_m + f * e_m^T.
    for (var j = startCol; j < m; j++) {
      final w = _applyOp(a, basis[j]);
      // Two-pass Modified Gram-Schmidt for numerical orthogonality.
      for (var pass = 0; pass < 2; pass++) {
        for (var i = 0; i <= j; i++) {
          final hij = _dot(basis[i], w);
          h[i * m + j] += hij;
          final bi = basis[i];
          for (var r = 0; r < n; r++) {
            w[r] -= hij * bi[r];
          }
        }
      }
      beta = _norm2(w);
      if (j + 1 < m) {
        if (beta <= 1e-14) {
          final fresh = _orthogonalRandom(basis, j + 1, n, iter * 1009 + j);
          if (fresh == null) {
            activeSize = j + 1;
            f = Float64List(n);
            beta = 0.0;
            break;
          }
          basis[j + 1].setAll(0, fresh);
          h[(j + 1) * m + j] = 0.0;
        } else {
          final inv = 1.0 / beta;
          final next = basis[j + 1];
          for (var r = 0; r < n; r++) {
            next[r] = w[r] * inv;
          }
          h[(j + 1) * m + j] = beta;
        }
      } else {
        f = w;
      }
    }

    // Solve projected activeSize x activeSize non-symmetric eigenproblem.
    final proj = Matrix<double>.filled(
      activeSize,
      activeSize,
      0.0,
      type: DataType.float64,
    );
    for (var i = 0; i < activeSize; i++) {
      for (var j = 0; j < activeSize; j++) {
        proj.setUnchecked(i, j, h[i * m + j]);
      }
    }
    final eig = EigenvalueDecomposition(proj);
    final vals = <Complex>[];
    final cVecs = Matrix<Complex>.filled(
      activeSize,
      activeSize,
      Complex.zero,
      type: DataType.complex,
    );
    final rawV = eig.v;
    var c = 0;
    while (c < activeSize) {
      final re = eig.realEigenvalues.getUnchecked(c);
      final im = eig.imaginaryEigenvalues.getUnchecked(c);
      if (im != 0.0 && c + 1 < activeSize) {
        vals
          ..add(Complex(re, im))
          ..add(Complex(re, -im));
        for (var r = 0; r < activeSize; r++) {
          final vr = rawV.getUnchecked(r, c);
          final vi = rawV.getUnchecked(r, c + 1);
          cVecs.setUnchecked(r, c, Complex(vr, vi));
          cVecs.setUnchecked(r, c + 1, Complex(vr, -vi));
        }
        c += 2;
      } else {
        vals.add(Complex(re, 0.0));
        for (var r = 0; r < activeSize; r++) {
          cVecs.setUnchecked(r, c, Complex(rawV.getUnchecked(r, c), 0.0));
        }
        c++;
      }
    }

    // Normalize columns of cVecs so residual bound beta * |y[m-1]| is exact.
    for (var col = 0; col < activeSize; col++) {
      var normSq = 0.0;
      for (var r = 0; r < activeSize; r++) {
        final v = cVecs.getUnchecked(r, col);
        normSq += v.a * v.a + v.b * v.b;
      }
      final inv = normSq > 0.0 ? 1.0 / math.sqrt(normSq) : 1.0;
      for (var r = 0; r < activeSize; r++) {
        final v = cVecs.getUnchecked(r, col);
        cVecs.setUnchecked(r, col, Complex(v.a * inv, v.b * inv));
      }
    }

    final order = _rankEigenvalues(vals, which);
    lastRitzVals = vals;
    lastRitzVecs = cVecs;
    lastOrder = order;

    var allConv = true;
    for (var idx = 0; idx < k; idx++) {
      final col = order[idx];
      final res = beta * cVecs.getUnchecked(activeSize - 1, col).abs();
      final scale = math.max(1.0, vals[col].abs());
      if (res > tolerance * scale) {
        allConv = false;
        break;
      }
    }
    if (allConv || activeSize == n) {
      converged = allConv || activeSize == n;
      break;
    }

    // Implicitly Restarted Arnoldi (IRA): apply shifts for unwanted Ritz values
    // keeping p desired directions (never splitting a complex conjugate pair).
    var p = math.max(
      1,
      math.min(activeSize - 2, math.max(k + 2, activeSize ~/ 2)),
    );
    if (p > 0 && p < activeSize) {
      final lastKept = vals[order[p - 1]];
      final firstDrop = vals[order[p]];
      if (lastKept.b != 0.0 &&
          (lastKept.a - firstDrop.a).abs() < 1e-12 &&
          (lastKept.b + firstDrop.b).abs() < 1e-12) {
        p = math.min(activeSize - 1, p + 1);
      }
    }
    if (p >= activeSize) p = math.max(1, activeSize - 1);

    final shifts = [for (var i = p; i < activeSize; i++) vals[order[i]]];
    final qAccum = _applyImplicitArnoldiShifts(activeSize, m, h, shifts);

    // Update basis V <- V * Q[:, 0..p] and compute exact shifted residual f^+.
    final newBasis = List<Float64List>.generate(p + 1, (_) => Float64List(n));
    for (var col = 0; col < p; col++) {
      final dst = newBasis[col];
      for (var r = 0; r < activeSize; r++) {
        final qrc = qAccum[r * activeSize + col];
        if (qrc == 0.0) continue;
        final br = basis[r];
        for (var i = 0; i < n; i++) {
          dst[i] += qrc * br[i];
        }
      }
    }
    // New residual f^+ = (V * Q[:, p]) * H^+[p, p-1] + f * Q[activeSize-1, p-1].
    final hp = h[p * m + p - 1];
    final qLast = qAccum[(activeSize - 1) * activeSize + p - 1];
    final fNext = Float64List(n);
    for (var r = 0; r < activeSize; r++) {
      final qrp = qAccum[r * activeSize + p] * hp;
      if (qrp == 0.0) continue;
      final br = basis[r];
      for (var i = 0; i < n; i++) {
        fNext[i] += qrp * br[i];
      }
    }
    for (var i = 0; i < n; i++) {
      fNext[i] += qLast * f[i];
    }

    // Reorthogonalize residual against newBasis before committing basis updates
    // so an early invariant-subspace break preserves `basis` matching
    // `lastRitzVecs`.
    _reorthogonalize(fNext, newBasis, p);
    final fNorm = _norm2(fNext);
    final Float64List nextDir;
    final double nextSubdiag;
    if (fNorm <= 1e-14) {
      final fresh = _orthogonalRandom(newBasis, p, n, iter * 1013 + p);
      if (fresh == null) {
        converged = true;
        break;
      }
      nextDir = fresh;
      nextSubdiag = 0.0;
    } else {
      final invF = 1.0 / fNorm;
      nextDir = Float64List(n);
      for (var i = 0; i < n; i++) {
        nextDir[i] = fNext[i] * invF;
      }
      nextSubdiag = fNorm;
    }
    for (var col = 0; col < p; col++) {
      basis[col].setAll(0, newBasis[col]);
    }
    basis[p].setAll(0, nextDir);
    h[p * m + p - 1] = nextSubdiag;
    // Zero columns p..m-1 of H before resuming Arnoldi.
    for (var row = 0; row < m; row++) {
      for (var col = p; col < m; col++) {
        h[row * m + col] = 0.0;
      }
    }
    for (var row = p + 1; row < m; row++) {
      for (var col = 0; col < p; col++) {
        h[row * m + col] = 0.0;
      }
    }
    startCol = p;
  }

  final outVals = <Complex>[];
  final outVecs = Matrix<Complex>.filled(
    n,
    k,
    Complex.zero,
    type: DataType.complex,
  );
  for (var idx = 0; idx < k; idx++) {
    final col = lastOrder[idx];
    outVals.add(lastRitzVals[col]);
    final vr = Float64List(n);
    final vi = Float64List(n);
    for (var r = 0; r < activeSize; r++) {
      final c = lastRitzVecs.getUnchecked(r, col);
      final br = basis[r];
      for (var i = 0; i < n; i++) {
        vr[i] += c.a * br[i];
        vi[i] += c.b * br[i];
      }
    }
    var normSq = 0.0;
    for (var i = 0; i < n; i++) {
      normSq += vr[i] * vr[i] + vi[i] * vi[i];
    }
    final inv = normSq > 0.0 ? 1.0 / math.sqrt(normSq) : 1.0;
    for (var i = 0; i < n; i++) {
      outVecs.setUnchecked(i, idx, Complex(vr[i] * inv, vi[i] * inv));
    }
  }
  return SparseEigenResult(
    eigenvalues: outVals,
    eigenvectors: outVecs,
    iterations: iterations,
    converged: converged,
  );
}

/// Applies implicit real single and conjugate-pair double QR shifts to the
/// `activeSize x activeSize` leading upper-Hessenberg submatrix of `h` (stride
/// `ld`), returning the accumulated orthogonal matrix `Q` (`activeSize^2`).
Float64List _applyImplicitArnoldiShifts(
  int size,
  int ld,
  Float64List h,
  List<Complex> shifts,
) {
  final q = Float64List(size * size);
  for (var i = 0; i < size; i++) {
    q[i * size + i] = 1.0;
  }

  var idx = 0;
  while (idx < shifts.length) {
    final mu = shifts[idx];
    if (mu.b.abs() > 1e-12 &&
        idx + 1 < shifts.length &&
        (shifts[idx + 1].a - mu.a).abs() < 1e-10 &&
        (shifts[idx + 1].b + mu.b).abs() < 1e-10) {
      // Double real shift (H - mu I)(H - conj(mu) I) = H^2 - 2 Re(mu) H + |mu|^2 I.
      _francisDoubleShiftStep(
        size,
        ld,
        h,
        q,
        2.0 * mu.a.toDouble(),
        mu.a.toDouble() * mu.a.toDouble() + mu.b.toDouble() * mu.b.toDouble(),
      );
      idx += 2;
    } else {
      // Single real shift (H - mu.a * I) via Givens QR step.
      _singleRealShiftStep(size, ld, h, q, mu.a.toDouble());
      idx++;
    }
  }
  return q;
}

void _singleRealShiftStep(
  int size,
  int ld,
  Float64List h,
  Float64List q,
  double shift,
) {
  // Compute QR of (H - shift * I) via Givens rotations and update H <- Q^T H Q.
  final work = Float64List(size * size);
  for (var i = 0; i < size; i++) {
    for (var j = 0; j < size; j++) {
      work[i * size + j] = h[i * ld + j] - (i == j ? shift : 0.0);
    }
  }
  for (var k = 0; k < size - 1; k++) {
    final a = work[k * size + k];
    final b = work[(k + 1) * size + k];
    if (b == 0.0) continue;
    final r = _hypot(a, b);
    final cs = a / r;
    final sn = b / r;
    // Left multiply work rows (k, k+1).
    for (var j = k; j < size; j++) {
      final t1 = work[k * size + j];
      final t2 = work[(k + 1) * size + j];
      work[k * size + j] = cs * t1 + sn * t2;
      work[(k + 1) * size + j] = -sn * t1 + cs * t2;
    }
    // Left multiply H rows (k, k+1).
    for (var j = math.max(0, k - 1); j < size; j++) {
      final t1 = h[k * ld + j];
      final t2 = h[(k + 1) * ld + j];
      h[k * ld + j] = cs * t1 + sn * t2;
      h[(k + 1) * ld + j] = -sn * t1 + cs * t2;
    }
    // Right multiply H cols (k, k+1).
    final rowEnd = math.min(size - 1, k + 2);
    for (var i = 0; i <= rowEnd; i++) {
      final t1 = h[i * ld + k];
      final t2 = h[i * ld + k + 1];
      h[i * ld + k] = cs * t1 + sn * t2;
      h[i * ld + k + 1] = -sn * t1 + cs * t2;
    }
    // Accumulate Q <- Q * G.
    for (var i = 0; i < size; i++) {
      final t1 = q[i * size + k];
      final t2 = q[i * size + k + 1];
      q[i * size + k] = cs * t1 + sn * t2;
      q[i * size + k + 1] = -sn * t1 + cs * t2;
    }
  }
}

void _francisDoubleShiftStep(
  int size,
  int ld,
  Float64List h,
  Float64List q,
  double traceShift,
  double detShift,
) {
  if (size < 3) {
    _singleRealShiftStep(size, ld, h, q, 0.5 * traceShift);
    return;
  }
  // Compute first column of H^2 - traceShift * H + detShift * I.
  final h00 = h[0];
  final h01 = h[1];
  final h10 = h[ld];
  final h11 = h[ld + 1];
  final h21 = h[2 * ld + 1];
  var x = h00 * h00 + h01 * h10 - traceShift * h00 + detShift;
  var y = h10 * (h00 + h11 - traceShift);
  var z = h10 * h21;

  for (var k = 0; k < size - 1; k++) {
    final notLast = k < size - 2;
    if (k > 0) {
      x = h[k * ld + k - 1];
      y = h[(k + 1) * ld + k - 1];
      z = notLast ? h[(k + 2) * ld + k - 1] : 0.0;
    }
    final scale = x.abs() + y.abs() + z.abs();
    if (scale == 0.0) continue;
    final sx = x / scale;
    final sy = y / scale;
    final sz = z / scale;
    var norm = math.sqrt(sx * sx + sy * sy + sz * sz);
    if (sx < 0.0) norm = -norm;
    if (norm == 0.0) continue;

    final v0 = sx + norm;
    final denom = v0 * v0 + sy * sy + sz * sz;
    if (denom == 0.0) continue;
    final beta = 2.0 / denom;

    // Left multiply H rows k..k+2.
    final colStart = math.max(0, k - 1);
    for (var j = colStart; j < size; j++) {
      var dot = v0 * h[k * ld + j] + sy * h[(k + 1) * ld + j];
      if (notLast) dot += sz * h[(k + 2) * ld + j];
      final f = beta * dot;
      h[k * ld + j] -= f * v0;
      h[(k + 1) * ld + j] -= f * sy;
      if (notLast) h[(k + 2) * ld + j] -= f * sz;
    }
    if (k > 0) {
      h[(k + 1) * ld + k - 1] = 0.0;
      if (notLast) h[(k + 2) * ld + k - 1] = 0.0;
    }

    // Right multiply H cols k..k+2.
    final rowEnd = math.min(size - 1, k + 3);
    for (var i = 0; i <= rowEnd; i++) {
      var dot = v0 * h[i * ld + k] + sy * h[i * ld + k + 1];
      if (notLast) dot += sz * h[i * ld + k + 2];
      final f = beta * dot;
      h[i * ld + k] -= f * v0;
      h[i * ld + k + 1] -= f * sy;
      if (notLast) h[i * ld + k + 2] -= f * sz;
    }

    // Accumulate Q <- Q * P.
    for (var i = 0; i < size; i++) {
      var dot = v0 * q[i * size + k] + sy * q[i * size + k + 1];
      if (notLast) dot += sz * q[i * size + k + 2];
      final f = beta * dot;
      q[i * size + k] -= f * v0;
      q[i * size + k + 1] -= f * sy;
      if (notLast) q[i * size + k + 2] -= f * sz;
    }
  }
}

/// Baglama-Reichel thick-restart Golub-Kahan-Lanczos bidiagonalization (IRLBA).
TruncatedSvdResult _irlba(
  LinearOperator<double> a, {
  required int k,
  required int workDim,
  required double tolerance,
  required int maxIterations,
  required Vector<double>? v0,
}) {
  final rows = a.rowCount;
  final cols = a.columnCount;

  // Orthonormal bases: V (cols x workDim) and U (rows x workDim),
  // with A * V_l = U_l * B_l and A^T * U_l = V_l * B_l^T + r_l * e_l^T.
  final vBasis = List<Float64List>.generate(
    workDim + 1,
    (_) => Float64List(cols),
  );
  final uBasis = List<Float64List>.generate(workDim, (_) => Float64List(rows));
  final bMat = Float64List(workDim * workDim);

  vBasis[0].setAll(0, _initialUnitVector(cols, v0));

  var startCol = 0;
  var activeSize = workDim;
  var converged = false;
  var iterations = 0;
  SingularValueDecomposition? lastSvd;

  for (var iter = 1; iter <= maxIterations; iter++) {
    iterations = iter;
    activeSize = workDim;
    var rVec = Float64List(cols);
    var rNorm = 0.0;

    for (var j = startCol; j < workDim; j++) {
      // u = A * v_j - (previous coupling if j > 0).
      final u = _applyOp(a, vBasis[j]);
      if (j > startCol) {
        final prevBeta = bMat[(j - 1) * workDim + j];
        final prevU = uBasis[j - 1];
        for (var i = 0; i < rows; i++) {
          u[i] -= prevBeta * prevU[i];
        }
      } else if (startCol > 0 && j == startCol) {
        for (var i = 0; i < startCol; i++) {
          final bij = bMat[i * workDim + j];
          final ui = uBasis[i];
          for (var r = 0; r < rows; r++) {
            u[r] -= bij * ui[r];
          }
        }
      }
      _reorthogonalize(u, uBasis, j);
      var alpha = _norm2(u);
      if (alpha <= 1e-14) {
        final freshU = _orthogonalRandom(uBasis, j, rows, iter * 1021 + j);
        if (freshU == null) {
          activeSize = j;
          rVec = Float64List(cols);
          rNorm = 0.0;
          break;
        }
        uBasis[j].setAll(0, freshU);
        alpha = 0.0;
      } else {
        final invA = 1.0 / alpha;
        final uj = uBasis[j];
        for (var i = 0; i < rows; i++) {
          uj[i] = u[i] * invA;
        }
      }
      bMat[j * workDim + j] = alpha;

      // r = A^T * u_j - alpha * v_j.
      final r = _applyOpTranspose(a, uBasis[j]);
      final vj = vBasis[j];
      for (var i = 0; i < cols; i++) {
        r[i] -= alpha * vj[i];
      }
      _reorthogonalize(r, vBasis, j + 1);
      rNorm = _norm2(r);

      if (j + 1 < workDim) {
        if (rNorm <= 1e-14) {
          final freshV = _orthogonalRandom(
            vBasis,
            j + 1,
            cols,
            iter * 1031 + j,
          );
          if (freshV == null) {
            activeSize = j + 1;
            rVec = Float64List(cols);
            rNorm = 0.0;
            break;
          }
          vBasis[j + 1].setAll(0, freshV);
          bMat[j * workDim + j + 1] = 0.0;
        } else {
          final invR = 1.0 / rNorm;
          final nextV = vBasis[j + 1];
          for (var i = 0; i < cols; i++) {
            nextV[i] = r[i] * invR;
          }
          bMat[j * workDim + j + 1] = rNorm;
        }
      } else {
        rVec = r;
      }
    }

    // Small activeSize x activeSize SVD of B.
    final bSmall = Matrix<double>.filled(
      activeSize,
      activeSize,
      0.0,
      type: DataType.float64,
    );
    for (var i = 0; i < activeSize; i++) {
      for (var j = 0; j < activeSize; j++) {
        bSmall.setUnchecked(i, j, bMat[i * workDim + j]);
      }
    }
    final svd = SingularValueDecomposition(bSmall);
    lastSvd = svd;
    final sVals = svd.s;
    final uB = svd.u;
    final vB = svd.v;

    // Residual bound for triplet i: rNorm * |uB[activeSize - 1, i]|.
    final topSigma = math.max(1.0, sVals.getUnchecked(0));
    var allConv = true;
    for (var i = 0; i < k; i++) {
      final res = rNorm * uB.getUnchecked(activeSize - 1, i).abs();
      if (res > tolerance * topSigma) {
        allConv = false;
        break;
      }
    }
    if (allConv || activeSize == math.min(rows, cols)) {
      converged = allConv || activeSize == math.min(rows, cols);
      break;
    }

    // Thick-restart keeping top p singular triplets (at least 1).
    final p = math.max(
      1,
      math.min(activeSize - 2, math.max(k + 2, activeSize ~/ 2)),
    );
    final newU = List<Float64List>.generate(p, (_) => Float64List(rows));
    final newV = List<Float64List>.generate(p + 1, (_) => Float64List(cols));
    for (var j = 0; j < p; j++) {
      final dstU = newU[j];
      final dstV = newV[j];
      for (var r = 0; r < activeSize; r++) {
        final cu = uB.getUnchecked(r, j);
        final cv = vB.getUnchecked(r, j);
        final ur = uBasis[r];
        final vr = vBasis[r];
        for (var i = 0; i < rows; i++) {
          dstU[i] += cu * ur[i];
        }
        for (var i = 0; i < cols; i++) {
          dstV[i] += cv * vr[i];
        }
      }
    }
    if (rNorm <= 1e-14) {
      converged = true;
      break;
    }
    final invR = 1.0 / rNorm;
    for (var i = 0; i < cols; i++) {
      newV[p][i] = rVec[i] * invR;
    }
    _reorthogonalize(newV[p], newV, p);
    final reNorm = _norm2(newV[p]);
    if (reNorm <= 1e-14) {
      converged = true;
      break;
    }
    for (var i = 0; i < cols; i++) {
      newV[p][i] /= reNorm;
    }

    bMat.fillRange(0, workDim * workDim, 0.0);
    for (var j = 0; j < p; j++) {
      uBasis[j].setAll(0, newU[j]);
      vBasis[j].setAll(0, newV[j]);
      bMat[j * workDim + j] = sVals.getUnchecked(j);
      bMat[j * workDim + p] = rNorm * uB.getUnchecked(activeSize - 1, j);
    }
    vBasis[p].setAll(0, newV[p]);
    startCol = p;
  }

  final svd = lastSvd!;
  final sOut = Float64List(k);
  final uOut = Matrix<double>.filled(rows, k, 0.0, type: DataType.float64);
  final vtOut = Matrix<double>.filled(k, cols, 0.0, type: DataType.float64);
  final uB = svd.u;
  final vB = svd.v;

  for (var j = 0; j < k; j++) {
    sOut[j] = svd.s.getUnchecked(j);
    final uCol = Float64List(rows);
    final vCol = Float64List(cols);
    for (var r = 0; r < activeSize; r++) {
      final cu = uB.getUnchecked(r, j);
      final cv = vB.getUnchecked(r, j);
      final ur = uBasis[r];
      final vr = vBasis[r];
      for (var i = 0; i < rows; i++) {
        uCol[i] += cu * ur[i];
      }
      for (var i = 0; i < cols; i++) {
        vCol[i] += cv * vr[i];
      }
    }
    final uNorm = _norm2(uCol);
    final vNorm = _norm2(vCol);
    final invU = uNorm > 0.0 ? 1.0 / uNorm : 1.0;
    final invV = vNorm > 0.0 ? 1.0 / vNorm : 1.0;
    for (var i = 0; i < rows; i++) {
      uOut.setUnchecked(i, j, uCol[i] * invU);
    }
    for (var i = 0; i < cols; i++) {
      vtOut.setUnchecked(j, i, vCol[i] * invV);
    }
  }

  return TruncatedSvdResult(
    u: uOut,
    s: Vector<double>(
      Tensor<double>.internal(
        type: DataType.float64,
        layout: Layout(shape: [k]),
        data: sOut,
      ),
    ),
    vt: vtOut,
    iterations: iterations,
    converged: converged,
  );
}

List<int> _rankEigenvalues(List<Complex> vals, EigenTarget which) {
  final indices = List<int>.generate(vals.length, (i) => i);
  indices.sort((i, j) {
    final a = vals[i];
    final b = vals[j];
    final cmp = switch (which) {
      EigenTarget.largestMagnitude => b.abs().compareTo(a.abs()),
      EigenTarget.smallestMagnitude => a.abs().compareTo(b.abs()),
      EigenTarget.largestReal => b.a.compareTo(a.a),
      EigenTarget.smallestReal => a.a.compareTo(b.a),
    };
    return cmp != 0 ? cmp : b.b.compareTo(a.b);
  });
  return indices;
}

Float64List _initialUnitVector(int n, Vector<double>? v0) {
  final vec = Float64List(n);
  if (v0 != null) {
    for (var i = 0; i < n; i++) {
      vec[i] = v0.getUnchecked(i);
    }
  } else {
    final rng = math.Random(42);
    for (var i = 0; i < n; i++) {
      vec[i] = rng.nextDouble() - 0.5;
    }
  }
  final norm = _norm2(vec);
  if (norm == 0.0) {
    vec[0] = 1.0;
    return vec;
  }
  final inv = 1.0 / norm;
  for (var i = 0; i < n; i++) {
    vec[i] *= inv;
  }
  return vec;
}

Float64List? _orthogonalRandom(
  List<Float64List> basis,
  int count,
  int n,
  int seed,
) {
  if (count >= n) return null;
  final rng = math.Random(seed);
  for (var attempt = 0; attempt < 8; attempt++) {
    final v = Float64List(n);
    for (var i = 0; i < n; i++) {
      v[i] = rng.nextDouble() - 0.5;
    }
    _reorthogonalize(v, basis, count);
    final norm = _norm2(v);
    if (norm > 1e-12) {
      final inv = 1.0 / norm;
      for (var i = 0; i < n; i++) {
        v[i] *= inv;
      }
      return v;
    }
  }
  return null;
}

void _reorthogonalize(Float64List w, List<Float64List> basis, int count) {
  final n = w.length;
  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < count; i++) {
      final bi = basis[i];
      final d = _dot(bi, w);
      for (var r = 0; r < n; r++) {
        w[r] -= d * bi[r];
      }
    }
  }
}

Float64List _applyOp(LinearOperator<double> a, Float64List x) {
  final v = Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [x.length]),
      data: x,
    ),
  );
  final y = a.apply(v);
  final out = Float64List(y.length);
  for (var i = 0; i < y.length; i++) {
    out[i] = y.getUnchecked(i);
  }
  return out;
}

Float64List _applyOpTranspose(LinearOperator<double> a, Float64List x) {
  final v = Vector<double>(
    Tensor<double>.internal(
      type: DataType.float64,
      layout: Layout(shape: [x.length]),
      data: x,
    ),
  );
  final y = a.applyTranspose(v);
  final out = Float64List(y.length);
  for (var i = 0; i < y.length; i++) {
    out[i] = y.getUnchecked(i);
  }
  return out;
}

double _dot(Float64List a, Float64List b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += a[i] * b[i];
  }
  return sum;
}

double _norm2(Float64List a) => math.sqrt(_dot(a, a));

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
