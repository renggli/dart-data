import 'dart:math' as math;

import 'package:more/number.dart' show Complex;

import 'gamma.dart';
import 'utils.dart';
import 'zeta.dart';

/// Returns the real-valued polylogarithm `Li_s(z) = ∑_{k=1}^∞ z^k / k^s`.
///
/// Defined on R for `z <= 1` (and `z < 1` when `s <= 1`).
/// Returns `double.nan` on the branch cut `z > 1` or for `NaN` arguments.
///
/// See https://en.wikipedia.org/wiki/Polylogarithm for details.
double polylog(num s, num z) {
  if (s.isNaN || z.isNaN) return double.nan;
  final sd = s.toDouble();
  final zd = z.toDouble();
  if (!sd.isFinite || zd > 1.0) return double.nan;
  if (zd == 0.0) return 0.0;
  if (sd == 1.0) {
    if (zd == 1.0) return double.infinity;
    if (zd == double.negativeInfinity) return double.negativeInfinity;
    return zd.abs() < 0.5 ? -log1p(-zd) : -math.log(1.0 - zd);
  }
  if (sd == 0.0) {
    if (zd == 1.0) return double.infinity;
    if (zd == double.negativeInfinity) return -1.0;
    return zd / (1.0 - zd);
  }
  if (sd == -1.0) {
    if (zd == 1.0) return double.infinity;
    if (zd == double.negativeInfinity) return 0.0;
    return zd / ((1.0 - zd) * (1.0 - zd));
  }
  if (zd == 1.0) {
    return sd > 1.0 ? zeta(sd) : double.infinity;
  }
  if (zd == double.negativeInfinity) {
    if (sd > 0.0) return double.negativeInfinity;
    return 0.0;
  }
  if (sd < 0.0 && sd.roundToDouble() == sd && sd >= -20.0) {
    return _polylogNegInt((-sd).round(), Complex(zd)).a.toDouble();
  }
  final res = polylogComplex(Complex(sd), Complex(zd));
  return res.a.toDouble();
}

/// Returns the complex-valued polylogarithm `Li_s(z)`.
///
/// See https://en.wikipedia.org/wiki/Polylogarithm for details.
Complex polylogComplex(Complex s, Complex z) {
  if (s.isNaN || z.isNaN) return Complex.nan;
  if (!s.a.isFinite || !s.b.isFinite || !z.a.isFinite || !z.b.isFinite) {
    return Complex.nan;
  }
  if (z.a == 0.0 && z.b == 0.0) return Complex.zero;

  if (s.b == 0.0) {
    final sr = s.a.toDouble();
    if (sr == 1.0) return -(Complex.one - z).log();
    if (sr == 0.0) return z / (Complex.one - z);
    if (sr == -1.0) {
      final omz = Complex.one - z;
      return z / (omz * omz);
    }
    if (sr < 0.0 && sr.roundToDouble() == sr && sr >= -20.0) {
      return _polylogNegInt((-sr).round(), z);
    }
    if (z.a == 1.0 && z.b == 0.0) {
      return sr > 1.0 ? Complex(zeta(sr)) : const Complex(double.infinity);
    }
    if (z.a == -1.0 && z.b == 0.0) {
      if (sr == 0.0) return const Complex(-0.5);
      return Complex(-(1.0 - math.pow(2.0, 1.0 - sr)) * zeta(sr));
    }
  }

  final absZ = z.abs();
  if (s.b == 0.0 && s.a == 2.0 && z.a < 0.0 && absZ >= 0.5 && absZ <= 1.0) {
    final w = z / (z - 1);
    if (w.abs() < absZ) {
      final log1mZ = (Complex.one - z).log();
      return -polylogComplex(const Complex(2.0), w) - log1mZ.square() * 0.5;
    }
  }
  if (absZ <= 0.95 &&
      (z - Complex.one).abs() >= 0.4 &&
      (z + Complex.one).abs() >= 0.4) {
    return _polylogSeries(s, z, maxTerms: 600);
  }

  if (s.b == 0.0 && s.a == s.a.roundToDouble() && s.a >= 2) {
    final n = s.a.toInt();
    if (absZ > 1.0) {
      return _polylogInversion(n, z);
    }
    if ((z - Complex.one).abs() < 0.4) {
      return _polylogLogExpansion(n, z);
    }
    if ((z + Complex.one).abs() < 0.4 && z != const Complex(-1.0)) {
      return Complex(math.pow(2.0, 1 - n).toDouble()) *
              polylogComplex(s, z * z) -
          polylogComplex(s, -z);
    }
    return _polylogSeries(s, z, maxTerms: 2000);
  }

  return _polylogJonquiere(s, z);
}

Complex _polylogJonquiere(Complex s, Complex z) {
  // DLMF 25.12.13: analytic continuation of Li_s(z) via Hurwitz zeta.
  final oneMinusS = Complex.one - s;
  final rawNegZ = -z;
  final negZ = rawNegZ.b == 0.0 ? Complex(rawNegZ.a, 0.0) : rawNegZ;
  final w = negZ.log() / const Complex(0.0, 2.0 * math.pi);
  final a1 = const Complex(0.5) + w;
  final a2 = const Complex(0.5) - w;
  final iPow1 = (const Complex(0.0, 0.5 * math.pi) * oneMinusS).exp();
  final iPow2 = (const Complex(0.0, -0.5 * math.pi) * oneMinusS).exp();
  final pre =
      (logGammaComplex(oneMinusS) -
              oneMinusS * Complex(math.log(2.0 * math.pi)))
          .exp();
  return pre *
      (iPow1 * hurwitzZetaComplex(oneMinusS, a1) +
          iPow2 * hurwitzZetaComplex(oneMinusS, a2));
}

Complex _polylogSeries(Complex s, Complex z, {int maxTerms = 200}) {
  var sum = Complex.zero;
  var zk = z;
  for (var k = 1; k <= maxTerms; k++) {
    final term = zk / Complex(k.toDouble()).pow(s);
    sum = sum + term;
    if (term.abs() <= 1e-15 * math.max(1e-30, sum.abs())) break;
    zk = zk * z;
  }
  return sum;
}

Complex _polylogNegInt(int n, Complex z) {
  // Li_{-n}(z) = sum_{k=0}^{n-1} A(n, k) * z^{k+1} / (1 - z)^{n+1}
  if (z == Complex.one) return const Complex(double.infinity);
  var row = <double>[1.0];
  for (var m = 2; m <= n; m++) {
    final next = List<double>.filled(m, 0.0);
    for (var k = 0; k < m; k++) {
      final a1 = k < row.length ? (k + 1) * row[k] : 0.0;
      final a2 = k > 0 ? (m - k) * row[k - 1] : 0.0;
      next[k] = a1 + a2;
    }
    row = next;
  }
  var poly = Complex.zero;
  var zk = z;
  for (final a in row) {
    poly += zk * a;
    zk *= z;
  }
  return poly / (Complex.one - z).pow(n + 1);
}

Complex _polylogInversion(int n, Complex z) {
  final inv = polylogComplex(Complex(n.toDouble()), z.reciprocal());
  final sign = n.isEven ? -1.0 : 1.0;
  final logNegZ = (-z).log();

  var polySum = Complex.zero;
  var fact2k = 1.0;
  var twoPiIPow = Complex.one;
  final twoPiISq =
      const Complex(0.0, 2.0 * math.pi) * const Complex(0.0, 2.0 * math.pi);

  final bernoulliEven = _evenBernoulli(n ~/ 2);
  for (var k = 0; 2 * k <= n; k++) {
    final rem = n - 2 * k;
    var factRem = 1.0;
    for (var j = 2; j <= rem; j++) {
      factRem *= j;
    }
    final bernoulliShift = k == 0
        ? 1.0
        : (math.pow(2.0, 1 - 2 * k) - 1.0) * bernoulliEven[k];
    final coeff = twoPiIPow * Complex(bernoulliShift / (fact2k * factRem));
    final logPow = rem == 0
        ? Complex.one
        : logNegZ.pow(Complex(rem.toDouble()));
    polySum = polySum + coeff * logPow;

    twoPiIPow = twoPiIPow * twoPiISq;
    fact2k *= (2 * k + 1) * (2 * k + 2);
  }

  return Complex(sign) * inv - polySum;
}

Complex _polylogLogExpansion(int n, Complex z) {
  final mu = z.log();
  var harmonic = 0.0;
  var factNMinus1 = 1.0;
  for (var j = 1; j < n; j++) {
    harmonic += 1.0 / j;
    factNMinus1 *= j;
  }
  final singularTerm =
      mu.pow(Complex((n - 1).toDouble())) *
      Complex(1.0 / factNMinus1) *
      (Complex(harmonic) - (-mu).log());

  var sum = singularTerm;
  var muPow = Complex.one;
  var factK = 1.0;
  for (var k = 0; k <= 60; k++) {
    if (k != n - 1) {
      final zVal = zeta((n - k).toDouble());
      final term = muPow * Complex(zVal / factK);
      sum = sum + term;
      if (k > n &&
          zVal != 0.0 &&
          term.abs() <= 1e-15 * math.max(1e-30, sum.abs())) {
        break;
      }
    }
    muPow = muPow * mu;
    factK *= k + 1;
  }
  return sum;
}

/// Computes even Bernoulli numbers `B_0, B_2, ..., B_{2*maxK}` via the
/// Akiyama-Tanigawa algorithm.
List<double> _evenBernoulli(int maxK) {
  final nMax = 2 * maxK;
  final a = List<double>.filled(nMax + 1, 0.0);
  final result = List<double>.filled(maxK + 1, 0.0);
  for (var m = 0; m <= nMax; m++) {
    a[m] = 1.0 / (m + 1);
    for (var j = m; j >= 1; j--) {
      a[j - 1] = j * (a[j - 1] - a[j]);
    }
    if (m.isEven) {
      result[m ~/ 2] = a[0];
    }
  }
  return result;
}
