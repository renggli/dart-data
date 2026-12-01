import 'dart:math' as math;

import '../../acceleration/utils/norm_accumulator.dart';
import '../../type/data_type.dart';
import '../operator.dart';
import '../vector.dart';
import 'preconditioner.dart';

/// Iterative Krylov solver method for linear systems `A * x = b` or
/// least-squares problems `min ||A * x - b||_2^2 + damping^2 ||x||_2^2`.
enum IterativeMethod {
  /// Preconditioned Conjugate Gradient for symmetric positive-definite systems.
  conjugateGradient,

  /// Right-preconditioned Generalized Minimal Residual (GMRES) for general
  /// square systems.
  gmres,

  /// Right-preconditioned Biconjugate Gradient Stabilized (BiCGSTAB) for
  /// nonsymmetric square systems using constant memory.
  biCgStab,

  /// Preconditioned Minimal Residual (MINRES) for symmetric (possibly
  /// indefinite) square systems.
  minres,

  /// Golub-Kahan bidiagonalization LSQR for rectangular linear least squares.
  lsqr,
}

/// Solves a linear system `A * x = b` (or least-squares problem for
/// [IterativeMethod.lsqr]) using the specified iterative [method].
///
/// An optional [preconditioner] (`M^-1`) accelerates convergence for
/// ill-conditioned systems. For [IterativeMethod.conjugateGradient] and
/// [IterativeMethod.minres], [preconditioner] must be symmetric
/// positive-definite. [IterativeMethod.lsqr] supports rectangular `m x n`
/// operators and optional L2 Tikhonov regularization via [damping].
///
/// ```dart
/// final a = Matrix<double>.fromRows([
///   [4.0, 1.0],
///   [1.0, 3.0],
/// ]);
/// final b = Vector<double>.fromList([1.0, 2.0]);
/// final x = solveIterative(
///   a,
///   b,
///   method: IterativeMethod.conjugateGradient,
///   preconditioner: JacobiPreconditioner(a),
/// );
/// ```
Vector<T> solveIterative<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  IterativeMethod method = IterativeMethod.gmres,
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  int restart = 30,
  double tolerance = 1e-10,
  int maxIterations = 1000,
  double damping = 0.0,
}) {
  if (a.type is! DataType<num>) {
    throw ArgumentError(
      'Iterative solvers only support real numeric types, got ${a.type}',
    );
  }
  if (method != IterativeMethod.lsqr && a.rowCount != a.columnCount) {
    throw ArgumentError(
      'Matrix A must be square, got ${a.rowCount} x ${a.columnCount}',
    );
  }
  if (a.rowCount != b.length) {
    throw ArgumentError(
      'Matrix rowCount (${a.rowCount}) must match vector b length (${b.length})',
    );
  }
  if (x0 != null && x0.length != a.columnCount) {
    throw ArgumentError(
      'Initial guess x0 length (${x0.length}) must match columnCount (${a.columnCount})',
    );
  }
  if (tolerance.isNaN || tolerance < 0.0) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be non-negative and non-NaN',
    );
  }
  if (maxIterations < 0) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'maxIterations must be non-negative',
    );
  }
  if (restart <= 0) {
    throw ArgumentError.value(restart, 'restart', 'restart must be positive');
  }
  if (damping.isNaN || damping < 0.0) {
    throw ArgumentError.value(
      damping,
      'damping',
      'damping must be non-negative and non-NaN',
    );
  }

  switch (method) {
    case IterativeMethod.conjugateGradient:
      return _conjugateGradient(
        a,
        b,
        preconditioner: preconditioner,
        x0: x0,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
    case IterativeMethod.gmres:
      return _gmres(
        a,
        b,
        preconditioner: preconditioner,
        x0: x0,
        restart: restart,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
    case IterativeMethod.biCgStab:
      return _biCgStab(
        a,
        b,
        preconditioner: preconditioner,
        x0: x0,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
    case IterativeMethod.minres:
      return _minres(
        a,
        b,
        preconditioner: preconditioner,
        x0: x0,
        tolerance: tolerance,
        maxIterations: maxIterations,
      );
    case IterativeMethod.lsqr:
      return _lsqr(
        a,
        b,
        preconditioner: preconditioner,
        x0: x0,
        tolerance: tolerance,
        maxIterations: maxIterations,
        damping: damping,
      );
  }
}

Vector<T> _conjugateGradient<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  double tolerance = 1e-10,
  int maxIterations = 1000,
}) {
  final field = a.type.field;
  final x =
      x0?.copy() ??
      Vector<T>.filled(a.columnCount, field.additiveIdentity, type: a.type);
  if (b.length == 0) return x;

  final residual = b - a.apply(x);
  final bNorm = b.norm();
  final tolNorm = bNorm == 0.0 ? tolerance : tolerance * bNorm;
  final initialRNorm = residual.norm();
  if (!initialRNorm.isFinite) {
    throw StateError(
      'Conjugate gradient encountered non-finite residual norm: $initialRNorm.',
    );
  }
  if (initialRNorm <= tolNorm) {
    return x;
  }

  var z = preconditioner != null
      ? preconditioner.apply(residual)
      : residual.copy();
  final direction = z.copy();
  var rzOld = residual.dot(z);

  var converged = false;
  for (var i = 0; i < maxIterations; i++) {
    final ap = a.apply(direction);
    final pap = direction.dot(ap);
    final papNorm = field.norm(pap);
    if (!papNorm.isFinite || papNorm == 0.0) break;
    final alpha = field.div(rzOld, pap);
    x.addScaled(direction, alpha);
    residual.addScaled(ap, field.neg(alpha));
    final rNorm = residual.norm();
    if (!rNorm.isFinite) {
      throw StateError(
        'Conjugate gradient encountered non-finite residual norm: $rNorm.',
      );
    }
    if (rNorm <= tolNorm) {
      converged = true;
      break;
    }
    z = preconditioner != null ? preconditioner.apply(residual) : residual;
    final rzNew = residual.dot(z);
    final beta = field.div(rzNew, rzOld);
    direction.scaleInPlace(beta);
    direction.addScaled(z, field.multiplicativeIdentity);
    rzOld = rzNew;
  }

  if (!converged) {
    final finalNorm = residual.norm();
    if (!finalNorm.isFinite || finalNorm > tolNorm) {
      throw StateError(
        'Conjugate gradient failed to converge after $maxIterations iterations.',
      );
    }
  }

  return x;
}

Vector<T> _gmres<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  int restart = 30,
  double tolerance = 1e-10,
  int maxIterations = 1000,
}) {
  final field = a.type.field;
  final x =
      x0?.copy() ??
      Vector<T>.filled(a.columnCount, field.additiveIdentity, type: a.type);
  final dim = b.length;
  if (dim == 0) return x;

  final maxBasis = math.min(restart, dim);
  var totalIter = 0;

  final bNorm = b.norm();
  final tolNorm = bNorm == 0.0 ? tolerance : tolerance * bNorm;

  while (totalIter < maxIterations) {
    final residual = b - a.apply(x);
    final beta = residual.norm();
    if (!beta.isFinite) {
      throw StateError('GMRES encountered non-finite residual norm: $beta.');
    }
    if (beta <= tolNorm) {
      return x;
    }

    final krylovBasis = <Vector<T>>[
      residual.scale(
        field.div(
          field.multiplicativeIdentity,
          field.scale(field.multiplicativeIdentity, beta),
        ),
      ),
    ];
    final hessenberg = List.generate(
      maxBasis + 1,
      (_) => List<double>.filled(maxBasis, 0.0),
    );
    final cs = List<double>.filled(maxBasis, 0.0);
    final sn = List<double>.filled(maxBasis, 0.0);
    final rhs = List<double>.filled(maxBasis + 1, 0.0);
    rhs[0] = beta;

    var k = 0;
    for (; k < maxBasis && totalIter < maxIterations; k++, totalIter++) {
      final z = preconditioner != null
          ? preconditioner.apply(krylovBasis[k])
          : krylovBasis[k];
      final basisVec = a.apply(z);
      final hColAcc = ScaledNormAccumulator();
      for (var i = 0; i <= k; i++) {
        final dotVal = basisVec.dot(krylovBasis[i]);
        final doubleDot = (dotVal as num).toDouble();
        hessenberg[i][k] = doubleDot;
        hColAcc.add(doubleDot);
        basisVec.addScaled(krylovBasis[i], field.neg(dotVal));
      }
      final wNorm = basisVec.norm();
      if (!wNorm.isFinite) {
        throw StateError('GMRES encountered non-finite residual norm: $wNorm.');
      }
      hessenberg[k + 1][k] = wNorm;
      final hColNorm = hColAcc.norm;

      if (wNorm == 0.0 || (hColNorm > 0.0 && wNorm <= 1e-15 * hColNorm)) {
        for (var i = 0; i < k; i++) {
          final temp = cs[i] * hessenberg[i][k] + sn[i] * hessenberg[i + 1][k];
          hessenberg[i + 1][k] =
              -sn[i] * hessenberg[i][k] + cs[i] * hessenberg[i + 1][k];
          hessenberg[i][k] = temp;
        }
        k++;
        break;
      }

      krylovBasis.add(
        basisVec.scale(
          field.div(
            field.multiplicativeIdentity,
            field.scale(field.multiplicativeIdentity, wNorm),
          ),
        ),
      );

      for (var i = 0; i < k; i++) {
        final temp = cs[i] * hessenberg[i][k] + sn[i] * hessenberg[i + 1][k];
        hessenberg[i + 1][k] =
            -sn[i] * hessenberg[i][k] + cs[i] * hessenberg[i + 1][k];
        hessenberg[i][k] = temp;
      }

      final hkk = hessenberg[k][k];
      final hk1k = hessenberg[k + 1][k];
      final denom = _hypot(hkk, hk1k);
      if (denom > 0.0) {
        cs[k] = hkk / denom;
        sn[k] = hk1k / denom;
      } else {
        cs[k] = 1.0; // coverage:ignore-line
        sn[k] = 0.0; // coverage:ignore-line
      }

      hessenberg[k][k] = cs[k] * hkk + sn[k] * hk1k;
      hessenberg[k + 1][k] = 0.0;

      rhs[k + 1] = -sn[k] * rhs[k];
      rhs[k] = cs[k] * rhs[k];

      if (rhs[k + 1].abs() <= tolNorm) {
        k++;
        break;
      }
    }

    final y = List<double>.filled(k, 0.0);
    for (var i = k - 1; i >= 0; i--) {
      var sum = rhs[i];
      for (var j = i + 1; j < k; j++) {
        sum -= hessenberg[i][j] * y[j];
      }
      y[i] = hessenberg[i][i] != 0.0 ? sum / hessenberg[i][i] : 0.0;
    }

    final deltaV = Vector<T>.filled(dim, field.additiveIdentity, type: a.type);
    for (var i = 0; i < k; i++) {
      deltaV.addScaled(
        krylovBasis[i],
        field.scale(field.multiplicativeIdentity, y[i]),
      );
    }
    final stepUpdate = preconditioner != null
        ? preconditioner.apply(deltaV)
        : deltaV;
    x.addScaled(stepUpdate, field.multiplicativeIdentity);

    if (rhs[k].abs() <= tolNorm) {
      break;
    }
  }

  final finalRes = (b - a.apply(x)).norm();
  if (!finalRes.isFinite || finalRes > tolNorm) {
    throw StateError(
      'GMRES failed to converge after $maxIterations iterations.',
    );
  }

  return x;
}

Vector<T> _biCgStab<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  double tolerance = 1e-10,
  int maxIterations = 1000,
}) {
  final field = a.type.field;
  final zero = field.additiveIdentity;
  final x = x0?.copy() ?? Vector<T>.filled(a.columnCount, zero, type: a.type);
  if (b.length == 0) return x;

  var residual = b - a.apply(x);
  final bNorm = b.norm();
  final tolNorm = bNorm == 0.0 ? tolerance : tolerance * bNorm;
  final initNorm = residual.norm();
  if (!initNorm.isFinite) {
    throw StateError(
      'BiCGSTAB encountered non-finite residual norm: $initNorm.',
    );
  }
  if (initNorm <= tolNorm) {
    return x;
  }

  final rHat = residual.copy();
  var rhoOld = 1.0;
  var alpha = 1.0;
  var omega = 1.0;
  var v = Vector<T>.filled(b.length, zero, type: a.type);
  var p = Vector<T>.filled(b.length, zero, type: a.type);

  var converged = false;
  for (var iter = 0; iter < maxIterations; iter++) {
    final rhoNew = (rHat.dot(residual) as num).toDouble();
    if (!rhoNew.isFinite || rhoNew == 0.0) break;

    if (iter == 0) {
      p = residual.copy();
    } else {
      final beta = (rhoNew / rhoOld) * (alpha / omega);
      if (!beta.isFinite) break;
      p.addScaled(v, field.scale(field.multiplicativeIdentity, -omega));
      p.scaleInPlace(field.scale(field.multiplicativeIdentity, beta));
      p.addScaled(residual, field.multiplicativeIdentity);
    }

    final y = preconditioner != null ? preconditioner.apply(p) : p;
    v = a.apply(y);
    final denom = (rHat.dot(v) as num).toDouble();
    if (!denom.isFinite || denom == 0.0) break;

    alpha = rhoNew / denom;
    if (!alpha.isFinite) break;

    final s = residual.copy()
      ..addScaled(v, field.scale(field.multiplicativeIdentity, -alpha));
    final sNorm = s.norm();
    if (!sNorm.isFinite) {
      throw StateError(
        'BiCGSTAB encountered non-finite residual norm: $sNorm.',
      );
    }
    if (sNorm <= tolNorm) {
      x.addScaled(y, field.scale(field.multiplicativeIdentity, alpha));
      converged = true;
      break;
    }

    final z = preconditioner != null ? preconditioner.apply(s) : s;
    final t = a.apply(z);
    final tt = (t.dot(t) as num).toDouble();
    if (!tt.isFinite || tt == 0.0) {
      omega = 0.0;
    } else {
      omega = (t.dot(s) as num).toDouble() / tt;
    }
    if (!omega.isFinite) break;

    x.addScaled(y, field.scale(field.multiplicativeIdentity, alpha));
    x.addScaled(z, field.scale(field.multiplicativeIdentity, omega));

    residual = s
      ..addScaled(t, field.scale(field.multiplicativeIdentity, -omega));
    final rNorm = residual.norm();
    if (!rNorm.isFinite) {
      throw StateError(
        'BiCGSTAB encountered non-finite residual norm: $rNorm.',
      );
    }
    if (rNorm <= tolNorm) {
      converged = true;
      break;
    }
    if (omega == 0.0) break;
    rhoOld = rhoNew;
  }

  if (!converged) {
    final finalRes = (b - a.apply(x)).norm();
    if (!finalRes.isFinite || finalRes > tolNorm) {
      throw StateError(
        'BiCGSTAB failed to converge after $maxIterations iterations.',
      );
    }
  }

  return x;
}

Vector<T> _minres<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  double tolerance = 1e-10,
  int maxIterations = 1000,
}) {
  final field = a.type.field;
  final zero = field.additiveIdentity;
  final x = x0?.copy() ?? Vector<T>.filled(a.columnCount, zero, type: a.type);
  final n = b.length;
  if (n == 0) return x;

  var r1 = b - a.apply(x);
  final bNorm = b.norm();
  final tolNorm = bNorm == 0.0 ? tolerance : tolerance * bNorm;
  final initNorm = r1.norm();
  if (!initNorm.isFinite) {
    throw StateError('MINRES encountered non-finite residual norm: $initNorm.');
  }
  if (initNorm <= tolNorm) {
    return x;
  }

  var y = preconditioner != null ? preconditioner.apply(r1) : r1.copy();
  var beta1 = (r1.dot(y) as num).toDouble();
  if (beta1 < 0.0 || !beta1.isFinite) {
    throw StateError(
      'MINRES requires a symmetric positive-definite preconditioner.',
    );
  }
  beta1 = math.sqrt(beta1);
  if (beta1 == 0.0) return x;

  var beta = beta1;
  var oldb = 0.0;
  var dbar = 0.0;
  var epsln = 0.0;
  var phibar = beta1;
  var cs = -1.0;
  var sn = 0.0;

  var r2 = r1.copy();
  var w = Vector<T>.filled(n, zero, type: a.type);
  var w2 = Vector<T>.filled(n, zero, type: a.type);

  var converged = false;
  for (var iter = 0; iter < maxIterations; iter++) {
    final invBeta = field.scale(field.multiplicativeIdentity, 1.0 / beta);
    final v = y.scale(invBeta);
    y = a.apply(v);
    if (iter > 0) {
      y.addScaled(r1, field.scale(field.multiplicativeIdentity, -beta / oldb));
    }
    final alfa = (v.dot(y) as num).toDouble();
    y.addScaled(r2, field.scale(field.multiplicativeIdentity, -alfa / beta));
    r1 = r2;
    r2 = y;

    y = preconditioner != null ? preconditioner.apply(r2) : r2.copy();
    oldb = beta;
    final rawBeta = (r2.dot(y) as num).toDouble();
    if (rawBeta < 0.0 || !rawBeta.isFinite) {
      throw StateError(
        'MINRES requires a symmetric positive-definite preconditioner.',
      );
    }
    beta = math.sqrt(rawBeta);

    final oldeps = epsln;
    final delta = cs * dbar + sn * alfa;
    final gbar = sn * dbar - cs * alfa;
    epsln = sn * beta;
    dbar = -cs * beta;

    final gamma = _hypot(gbar, beta);
    if (gamma == 0.0) {
      converged = true;
      break;
    }
    cs = gbar / gamma;
    sn = beta / gamma;
    final phi = cs * phibar;
    phibar = sn * phibar;

    final w1 = w2;
    w2 = w;
    final nextW = v.copy()
      ..addScaled(w2, field.scale(field.multiplicativeIdentity, -delta))
      ..addScaled(w1, field.scale(field.multiplicativeIdentity, -oldeps))
      ..scaleInPlace(field.scale(field.multiplicativeIdentity, 1.0 / gamma));
    w = nextW;

    x.addScaled(w, field.scale(field.multiplicativeIdentity, phi));

    if (phibar.abs() <= tolNorm) {
      final resNorm = (b - a.apply(x)).norm();
      if (resNorm <= tolNorm) {
        converged = true;
        break;
      }
    }
    if (beta == 0.0) {
      final resNorm = (b - a.apply(x)).norm();
      converged = resNorm <= tolNorm;
      break;
    }
  }

  if (!converged) {
    final finalRes = (b - a.apply(x)).norm();
    if (!finalRes.isFinite || finalRes > tolNorm) {
      throw StateError(
        'MINRES failed to converge after $maxIterations iterations.',
      );
    }
  }

  return x;
}

Vector<T> _lsqr<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  double tolerance = 1e-10,
  int maxIterations = 1000,
  double damping = 0.0,
}) {
  final field = a.type.field;
  final zero = field.additiveIdentity;
  final x = x0?.copy() ?? Vector<T>.filled(a.columnCount, zero, type: a.type);
  if (a.rowCount == 0 || a.columnCount == 0) return x;

  var u = b - a.apply(x);
  var beta = u.norm();
  if (!beta.isFinite) {
    throw StateError('LSQR encountered non-finite residual norm: $beta.');
  }
  final bNorm = b.norm();
  final normalRef = math.max(bNorm, 1.0);
  if (beta == 0.0 && damping == 0.0) {
    return x;
  }
  if (beta > 0.0) {
    u.scaleInPlace(field.scale(field.multiplicativeIdentity, 1.0 / beta));
  }

  final atU = a.applyTranspose(u);
  var v = preconditioner != null ? preconditioner.apply(atU) : atU;
  var alpha = v.norm();
  if (!alpha.isFinite) {
    throw StateError('LSQR encountered non-finite gradient norm: $alpha.');
  }
  if (alpha == 0.0) {
    return x;
  }
  v.scaleInPlace(field.scale(field.multiplicativeIdentity, 1.0 / alpha));

  var w = v.copy();
  var phibar = beta;
  var rhobar = alpha;

  // Track solution delta in preconditioned space and lift at exit (or accumulate directly).
  final ySol = Vector<T>.filled(a.columnCount, zero, type: a.type);
  final normalTol = tolerance * normalRef;

  var converged = false;
  for (var iter = 0; iter < maxIterations; iter++) {
    final zv = preconditioner != null ? preconditioner.apply(v) : v;
    u = a.apply(zv) - u.scale(field.scale(field.multiplicativeIdentity, alpha));
    beta = u.norm();
    if (!beta.isFinite) {
      throw StateError('LSQR encountered non-finite norm: $beta.');
    }
    if (beta > 0.0) {
      u.scaleInPlace(field.scale(field.multiplicativeIdentity, 1.0 / beta));
      final atUNext = a.applyTranspose(u);
      final pAtU = preconditioner != null
          ? preconditioner.apply(atUNext)
          : atUNext;
      v = pAtU - v.scale(field.scale(field.multiplicativeIdentity, beta));
      alpha = v.norm();
      if (!alpha.isFinite) {
        throw StateError('LSQR encountered non-finite norm: $alpha.');
      }
      if (alpha > 0.0) {
        v.scaleInPlace(field.scale(field.multiplicativeIdentity, 1.0 / alpha));
      }
    } else {
      alpha = 0.0;
    }

    final rhobar1 = damping > 0.0 ? _hypot(rhobar, damping) : rhobar;
    final cs1 = rhobar1 == 0.0 ? 1.0 : rhobar / rhobar1;
    final sn1 = rhobar1 == 0.0 ? 0.0 : damping / rhobar1;
    final psi = sn1 * phibar;
    phibar = cs1 * phibar;

    final rho = _hypot(rhobar1, beta);
    final cs = rho == 0.0 ? 1.0 : rhobar1 / rho;
    final sn = rho == 0.0 ? 0.0 : beta / rho;
    final theta = sn * alpha;
    rhobar = -cs * alpha;
    final phi = cs * phibar;
    phibar = sn * phibar;

    if (rho > 0.0) {
      ySol.addScaled(w, field.scale(field.multiplicativeIdentity, phi / rho));
      w = v.copy()
        ..addScaled(w, field.scale(field.multiplicativeIdentity, -theta / rho));
    }

    // Check normal-equation residual estimate |A^T r - damping^2 x| ~ phibar * alpha * |cs|.
    final test2 = (phibar * alpha * cs).abs();
    final dampedNorm = psi.abs();
    if (test2 <= normalTol || (beta == 0.0 && alpha == 0.0)) {
      if (damping == 0.0 && test2 <= normalTol) {
        converged = true;
        break;
      }
      if (dampedNorm + test2 <= normalTol * math.max(1.0, dampedNorm + 1.0)) {
        converged = true;
        break;
      }
    }
  }

  final xStep = preconditioner != null ? preconditioner.apply(ySol) : ySol;
  x.addScaled(xStep, field.multiplicativeIdentity);

  if (!converged) {
    final res = b - a.apply(x);
    final grad = a.applyTranspose(res);
    if (damping > 0.0) {
      grad.addScaled(
        x,
        field.scale(field.multiplicativeIdentity, -damping * damping),
      );
    }
    if (grad.norm() > tolerance * math.max(1.0, a.applyTranspose(b).norm())) {
      throw StateError(
        'LSQR failed to converge after $maxIterations iterations.',
      );
    }
  }

  return x;
}

double _hypot(double a, double b) {
  final absA = a.abs();
  final absB = b.abs();
  if (absA == 0.0) return absB;
  if (absB == 0.0) return absA;
  final hi = math.max(absA, absB);
  final lo = math.min(absA, absB);
  if (hi.isInfinite) return double.infinity;
  final ratio = lo / hi;
  return hi * math.sqrt(1.0 + ratio * ratio);
}
