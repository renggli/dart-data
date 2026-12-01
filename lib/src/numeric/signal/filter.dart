import 'dart:math' as math;
import 'dart:typed_data';

import '../../linear/decomposition/lu.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';

/// Applies a causal linear digital FIR or IIR difference filter
/// `a[0]*y[n] = sum b[i]*x[n - i] - sum_{j >= 1} a[j]*y[n - j]` to signal [x].
///
/// Executes a Direct Form II Transposed filter structure normalized by `a[0]`
/// starting from zero initial filter state.
///
/// Throws [ArgumentError] if [b] or [a] is empty, or if `a[0]` is zero or
/// non-finite.
///
/// ```dart
/// final b = Float64List.fromList([0.5, 0.5]);
/// final a = Float64List.fromList([1.0]);
/// final smoothed = filterSignal(b, a, Float64List.fromList([1.0, 3.0, 5.0]));
/// ```
Float64List filterSignal(Float64List b, Float64List a, Float64List x) {
  final coeffs = _normalizeFilter(b, a);
  if (x.isEmpty) return Float64List(0);
  final state = Float64List(math.max(0, coeffs.order));
  return _filterDirectForm2T(coeffs.b, coeffs.a, x, state);
}

/// Applies zero-phase digital filtering by running [filterSignal] forward and
/// backward over odd-reflected, steady-state-initialized boundary extensions.
///
/// Squares the magnitude response while eliminating phase distortion across all
/// frequencies, doubling the effective filter order.
///
/// Throws [ArgumentError] if [b] or [a] is empty, or if `a[0]` is zero or
/// non-finite.
Float64List filterZeroPhase(Float64List b, Float64List a, Float64List x) {
  final coeffs = _normalizeFilter(b, a);
  final n = x.length;
  if (n == 0) return Float64List(0);

  final bNorm = coeffs.b;
  final aNorm = coeffs.a;
  final order = coeffs.order;
  if (order == 0) {
    final g = bNorm[0] * bNorm[0];
    return Float64List.fromList([for (var i = 0; i < n; i++) x[i] * g]);
  }
  if (n == 1) {
    var sumB = 0.0;
    var sumA = 1.0;
    for (var i = 0; i < bNorm.length; i++) {
      sumB += bNorm[i];
    }
    for (var i = 1; i < aNorm.length; i++) {
      sumA += aNorm[i];
    }
    final dc = sumA != 0.0 ? sumB / sumA : bNorm[0];
    return Float64List.fromList([x[0] * dc * dc]);
  }

  final padLen = math.min(3 * (order + 1), n - 1);
  final paddedLen = n + 2 * padLen;
  final padded = Float64List(paddedLen);
  final xFirst2 = 2.0 * x[0];
  final xLast2 = 2.0 * x[n - 1];
  for (var i = 0; i < padLen; i++) {
    padded[i] = xFirst2 - x[padLen - i];
  }
  padded.setRange(padLen, padLen + n, x);
  for (var i = 0; i < padLen; i++) {
    padded[padLen + n + i] = xLast2 - x[n - 2 - i];
  }

  final zi = _steadyStateInit(bNorm, aNorm, order);

  // Forward pass.
  final forwardState = Float64List(order);
  final p0 = padded[0];
  for (var i = 0; i < order; i++) {
    forwardState[i] = zi[i] * p0;
  }
  final forward = _filterDirectForm2T(bNorm, aNorm, padded, forwardState);

  // Reverse signal for backward pass.
  final rev = Float64List(paddedLen);
  for (var i = 0; i < paddedLen; i++) {
    rev[i] = forward[paddedLen - 1 - i];
  }

  final backwardState = Float64List(order);
  final r0 = rev[0];
  for (var i = 0; i < order; i++) {
    backwardState[i] = zi[i] * r0;
  }
  final backward = _filterDirectForm2T(bNorm, aNorm, rev, backwardState);

  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    out[i] = backward[paddedLen - 1 - padLen - i];
  }
  return out;
}

({Float64List b, Float64List a, int order}) _normalizeFilter(
  Float64List b,
  Float64List a,
) {
  if (b.isEmpty) {
    throw ArgumentError.value(
      b.length,
      'b.length',
      'Numerator coefficients b cannot be empty.',
    );
  }
  if (a.isEmpty) {
    throw ArgumentError.value(
      a.length,
      'a.length',
      'Denominator coefficients a cannot be empty.',
    );
  }
  final a0 = a[0];
  if (a0 == 0.0 || !a0.isFinite) {
    throw ArgumentError.value(a0, 'a[0]', 'a[0] must be non-zero and finite.');
  }
  final len = math.max(b.length, a.length);
  final bNorm = Float64List(len);
  final aNorm = Float64List(len);
  final invA0 = 1.0 / a0;
  for (var i = 0; i < b.length; i++) {
    bNorm[i] = b[i] * invA0;
  }
  aNorm[0] = 1.0;
  for (var i = 1; i < a.length; i++) {
    aNorm[i] = a[i] * invA0;
  }
  return (b: bNorm, a: aNorm, order: len - 1);
}

Float64List _filterDirectForm2T(
  Float64List b,
  Float64List a,
  Float64List x,
  Float64List state,
) {
  final n = x.length;
  final out = Float64List(n);
  final order = state.length;
  final b0 = b[0];
  if (order == 0) {
    for (var i = 0; i < n; i++) {
      out[i] = b0 * x[i];
    }
    return out;
  }

  for (var i = 0; i < n; i++) {
    final xi = x[i];
    final yi = b0 * xi + state[0];
    out[i] = yi;
    for (var j = 0; j < order - 1; j++) {
      state[j] = b[j + 1] * xi - a[j + 1] * yi + state[j + 1];
    }
    state[order - 1] = b[order] * xi - a[order] * yi;
  }
  return out;
}

Float64List _steadyStateInit(Float64List b, Float64List a, int order) {
  // Build (I - A_companion) * zi = b[1:] - a[1:] * b[0].
  final sys = Matrix<double>.filled(order, order, 0.0, type: DataType.float64);
  for (var i = 0; i < order; i++) {
    sys.setUnchecked(i, 0, sys.getUnchecked(i, 0) + a[i + 1]);
    sys.setUnchecked(i, i, sys.getUnchecked(i, i) + 1.0);
    if (i + 1 < order) {
      sys.setUnchecked(i, i + 1, sys.getUnchecked(i, i + 1) - 1.0);
    }
  }
  final b0 = b[0];
  final rhs = Vector<double>.generate(
    order,
    (i) => b[i + 1] - a[i + 1] * b0,
    type: DataType.float64,
  );
  final lu = LuDecomposition<double>(sys);
  if (!lu.isNonsingular) {
    return Float64List(order);
  }
  final sol = lu.solveVector(rhs);
  return Float64List.fromList([
    for (var i = 0; i < order; i++)
      if (sol.getUnchecked(i).isFinite) sol.getUnchecked(i) else 0.0,
  ]);
}
