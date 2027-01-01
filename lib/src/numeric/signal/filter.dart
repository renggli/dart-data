import 'dart:math' as math;
import 'dart:typed_data';

import 'package:more/number.dart';

import '../../linear/decomposition/lu.dart';
import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'spectral.dart' as spectral show window;
import 'spectral.dart' show WindowType;

/// Frequency-response shape for digital filter design.
enum FilterType {
  /// Passes frequencies below the cutoff frequency.
  lowPass,

  /// Passes frequencies above the cutoff frequency.
  highPass,

  /// Passes frequencies between the lower and upper cutoff frequencies.
  bandPass,

  /// Attenuates frequencies between the lower and upper cutoff frequencies.
  bandStop,
}

/// Transfer-function numerator [b] and denominator [a] coefficients for a
/// digital filter compatible with [filterSignal] and [filterZeroPhase].
final class FilterCoefficients {
  /// Creates a digital filter coefficient pair normalized so `a[0] == 1.0`.
  const new(this.b, this.a);

  /// Feed-forward (numerator) coefficients.
  final Float64List b;

  /// Feedback (denominator) coefficients.
  final Float64List a;
}

/// Designs a digital Butterworth IIR filter of the given [order] using the
/// bilinear z-transform with frequency pre-warping.
///
/// [cutoff] (and [highCutoff] for [FilterType.bandPass] /
/// [FilterType.bandStop]) are specified in the same frequency units as
/// [sampleRate] (default `2.0`, so normalized cutoff lies in `(0, 1)`).
///
/// The resulting [FilterCoefficients] have maximally flat passband magnitude,
/// unit gain at the passband reference frequency, and `-3 dB` (`1 / sqrt(2)`)
/// magnitude at the cutoff edge(s).
///
/// Throws [ArgumentError] if [order], [sampleRate], [cutoff], or [highCutoff]
/// is invalid for [type].
FilterCoefficients designButterworth(
  int order, {
  required double cutoff,
  double? highCutoff,
  FilterType type = FilterType.lowPass,
  double sampleRate = 2.0,
}) {
  if (order < 1) {
    throw ArgumentError.value(order, 'order', 'Filter order must be >= 1.');
  }
  _validateFilterCutoffs(
    cutoff: cutoff,
    highCutoff: highCutoff,
    type: type,
    sampleRate: sampleRate,
  );

  // Analog Butterworth prototype poles in the open left half-plane.
  final protoPoles = <Complex>[
    for (var k = 0; k < order; k++)
      () {
        final theta = math.pi * (2 * k + order + 1) / (2 * order);
        return Complex(math.cos(theta), math.sin(theta));
      }(),
  ];

  // Pre-warped analog angular frequencies (bilinear scaling c = 2).
  final w1 = 2.0 * math.tan(math.pi * cutoff / sampleRate);
  final w2 = highCutoff == null
      ? 0.0
      : 2.0 * math.tan(math.pi * highCutoff / sampleRate);

  final analogPoles = <Complex>[];
  final analogZeros = <Complex>[];
  double refOmega;

  switch (type) {
    case FilterType.lowPass:
      for (final p in protoPoles) {
        analogPoles.add(Complex(p.a * w1, p.b * w1));
      }
      refOmega = 0.0;
    case FilterType.highPass:
      for (final p in protoPoles) {
        analogPoles.add(Complex(w1, 0.0) / p);
        analogZeros.add(Complex.zero);
      }
      refOmega = math.pi;
    case FilterType.bandPass:
      final w0 = math.sqrt(w1 * w2);
      final bw = w2 - w1;
      final fourW0Sq = Complex(4.0 * w0 * w0, 0.0);
      for (final p in protoPoles) {
        final bTerm = Complex(p.a * bw, p.b * bw);
        final disc = (bTerm * bTerm - fourW0Sq).sqrt();
        analogPoles
          ..add((bTerm + disc) / const Complex(2.0, 0.0))
          ..add((bTerm - disc) / const Complex(2.0, 0.0));
        analogZeros.add(Complex.zero);
      }
      refOmega = 2.0 * math.atan(w0 / 2.0);
    case FilterType.bandStop:
      final w0 = math.sqrt(w1 * w2);
      final bw = w2 - w1;
      final fourW0Sq = Complex(4.0 * w0 * w0, 0.0);
      for (final p in protoPoles) {
        final bTerm = Complex(bw, 0.0) / p;
        final disc = (bTerm * bTerm - fourW0Sq).sqrt();
        analogPoles
          ..add((bTerm + disc) / const Complex(2.0, 0.0))
          ..add((bTerm - disc) / const Complex(2.0, 0.0));
        analogZeros
          ..add(Complex(0.0, w0))
          ..add(Complex(0.0, -w0));
      }
      refOmega = 0.0;
  }

  // Bilinear z-transform: z = (2 + s) / (2 - s).
  const two = Complex(2.0, 0.0);
  final digitalPoles = <Complex>[
    for (final s in analogPoles) (two + s) / (two - s),
  ];
  final digitalZeros = <Complex>[
    for (final s in analogZeros) (two + s) / (two - s),
  ];
  while (digitalZeros.length < digitalPoles.length) {
    digitalZeros.add(const Complex(-1.0, 0.0));
  }

  final b = _expandRoots(digitalZeros);
  final a = _expandRoots(digitalPoles);
  final refMag = _evalMagnitude(b, a, refOmega);
  if (refMag > 0.0 && refMag.isFinite) {
    final inv = 1.0 / refMag;
    for (var i = 0; i < b.length; i++) {
      b[i] *= inv;
    }
  }
  return FilterCoefficients(b, a);
}

/// Designs a linear-phase windowed-sinc FIR filter with [taps] taps.
///
/// [cutoff] (and [highCutoff] for [FilterType.bandPass] /
/// [FilterType.bandStop]) are specified in the same frequency units as
/// [sampleRate] (default `2.0`, so normalized cutoff lies in `(0, 1)`).
///
/// High-pass and band-stop filters require an odd [taps] count because
/// even-length Type II symmetric FIR filters always vanish at the Nyquist
/// frequency.
///
/// Throws [ArgumentError] if any parameter is invalid for [type].
Float64List designFir(
  int taps, {
  required double cutoff,
  double? highCutoff,
  FilterType type = FilterType.lowPass,
  double sampleRate = 2.0,
  WindowType window = WindowType.hamming,
  double beta = 14.0,
}) {
  if (taps < 1) {
    throw ArgumentError.value(taps, 'taps', 'taps must be >= 1.');
  }
  if ((type == FilterType.highPass || type == FilterType.bandStop) &&
      taps.isEven) {
    throw ArgumentError.value(
      taps,
      'taps',
      'High-pass and band-stop FIR filters require an odd number of taps.',
    );
  }
  _validateFilterCutoffs(
    cutoff: cutoff,
    highCutoff: highCutoff,
    type: type,
    sampleRate: sampleRate,
  );

  final win = spectral.window(window, taps, periodic: false, beta: beta);
  final fc1 = cutoff / sampleRate;
  final fc2 = highCutoff == null ? 0.0 : highCutoff / sampleRate;
  final unitA = Float64List.fromList([1.0]);

  switch (type) {
    case FilterType.lowPass:
      return _normalizedLowPassFir(taps, fc1, win);
    case FilterType.highPass:
      final lp = _normalizedLowPassFir(taps, fc1, win);
      final h = Float64List(taps);
      for (var i = 0; i < taps; i++) {
        h[i] = -lp[i];
      }
      h[taps ~/ 2] += 1.0;
      return h;
    case FilterType.bandPass:
      final lp1 = _idealLowPassFir(taps, fc1, win);
      final lp2 = _idealLowPassFir(taps, fc2, win);
      final h = Float64List(taps);
      for (var i = 0; i < taps; i++) {
        h[i] = lp2[i] - lp1[i];
      }
      final refOmega = math.pi * (fc1 + fc2);
      final mag = _evalMagnitude(h, unitA, refOmega);
      if (mag > 0.0 && mag.isFinite) {
        final inv = 1.0 / mag;
        for (var i = 0; i < taps; i++) {
          h[i] *= inv;
        }
      }
      return h;
    case FilterType.bandStop:
      final lp1 = _normalizedLowPassFir(taps, fc1, win);
      final lp2 = _normalizedLowPassFir(taps, fc2, win);
      final h = Float64List(taps);
      for (var i = 0; i < taps; i++) {
        h[i] = lp1[i] - lp2[i];
      }
      h[taps ~/ 2] += 1.0;
      final mag = _evalMagnitude(h, unitA, 0.0);
      if (mag > 0.0 && mag.isFinite) {
        final inv = 1.0 / mag;
        for (var i = 0; i < taps; i++) {
          h[i] *= inv;
        }
      }
      return h;
  }
}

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

void _validateFilterCutoffs({
  required double cutoff,
  required double? highCutoff,
  required FilterType type,
  required double sampleRate,
}) {
  if (!sampleRate.isFinite || sampleRate <= 0.0) {
    throw ArgumentError.value(
      sampleRate,
      'sampleRate',
      'sampleRate must be positive and finite.',
    );
  }
  final nyquist = sampleRate / 2.0;
  if (!cutoff.isFinite || cutoff <= 0.0 || cutoff >= nyquist) {
    throw ArgumentError.value(
      cutoff,
      'cutoff',
      'cutoff must be strictly between 0 and sampleRate / 2 ($nyquist).',
    );
  }
  final isBand = type == FilterType.bandPass || type == FilterType.bandStop;
  if (isBand) {
    if (highCutoff == null ||
        !highCutoff.isFinite ||
        highCutoff <= cutoff ||
        highCutoff >= nyquist) {
      throw ArgumentError.value(
        highCutoff,
        'highCutoff',
        'highCutoff must be strictly between cutoff ($cutoff) and sampleRate / 2 ($nyquist).',
      );
    }
  } else if (highCutoff != null) {
    throw ArgumentError.value(
      highCutoff,
      'highCutoff',
      'highCutoff must be null for $type filters.',
    );
  }
}

Float64List _expandRoots(List<Complex> roots) {
  var coeffs = <Complex>[Complex.one];
  for (final r in roots) {
    final next = List<Complex>.filled(coeffs.length + 1, Complex.zero);
    for (var i = 0; i < coeffs.length; i++) {
      next[i] += coeffs[i];
      next[i + 1] -= coeffs[i] * r;
    }
    coeffs = next;
  }
  return Float64List.fromList([for (final c in coeffs) c.a.toDouble()]);
}

double _evalMagnitude(Float64List b, Float64List a, double omega) {
  var bRe = 0.0;
  var bIm = 0.0;
  for (var i = 0; i < b.length; i++) {
    final angle = -omega * i;
    bRe += b[i] * math.cos(angle);
    bIm += b[i] * math.sin(angle);
  }
  var aRe = 0.0;
  var aIm = 0.0;
  for (var i = 0; i < a.length; i++) {
    final angle = -omega * i;
    aRe += a[i] * math.cos(angle);
    aIm += a[i] * math.sin(angle);
  }
  final den = math.sqrt(aRe * aRe + aIm * aIm);
  return den == 0.0 ? 0.0 : math.sqrt(bRe * bRe + bIm * bIm) / den;
}

Float64List _idealLowPassFir(int numTaps, double fcNorm, Float64List win) {
  final alpha = (numTaps - 1) / 2.0;
  final h = Float64List(numTaps);
  for (var i = 0; i < numTaps; i++) {
    final x = i - alpha;
    final sinc = x == 0.0
        ? 2.0 * fcNorm
        : math.sin(2.0 * math.pi * fcNorm * x) / (math.pi * x);
    h[i] = sinc * win[i];
  }
  return h;
}

Float64List _normalizedLowPassFir(int numTaps, double fcNorm, Float64List win) {
  final h = _idealLowPassFir(numTaps, fcNorm, win);
  var sum = 0.0;
  for (var i = 0; i < numTaps; i++) {
    sum += h[i];
  }
  if (sum != 0.0 && sum.isFinite) {
    final inv = 1.0 / sum;
    for (var i = 0; i < numTaps; i++) {
      h[i] *= inv;
    }
  }
  return h;
}
