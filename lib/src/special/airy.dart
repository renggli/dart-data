import 'dart:math';

import 'bessel.dart';

const double _c1 = 0.35502805388781723926; // Ai(0) = 1 / (3^(2/3) * Gamma(2/3))
const double _c2 =
    0.25881940379280679840; // -Ai'(0) = 1 / (3^(1/3) * Gamma(1/3))
const double _sqrt3 = 1.73205080756887729353;
const double _invSqrt3 = 0.57735026918962576451;

/// Evaluates the Airy functions `Ai(x)`, `Bi(x)` and their first derivatives
/// `Ai'(x)`, `Bi'(x)` simultaneously at real argument [x].
///
/// Airy functions are the two linearly independent solutions to Airy's
/// differential equation `y''(x) - x * y(x) = 0`, satisfying the constant
/// Wronskian `Ai(x) * Bi'(x) - Ai'(x) * Bi(x) = 1 / π`.
///
/// Uses convergent Maclaurin series near the origin (`|x| <= 1.5`) and exact
/// fractional-order Bessel function identities (`±1/3`, `±2/3`) for larger
/// positive and negative arguments.
///
/// ```dart
/// final res = airy(0.0);
/// print(res.ai); // ~0.3550280538878172
/// print(res.bi); // ~0.6149266274460007
/// ```
({double ai, double aip, double bi, double bip}) airy(num x) {
  if (x.isNaN) {
    return (ai: double.nan, aip: double.nan, bi: double.nan, bip: double.nan);
  }
  final xd = x.toDouble();
  if (xd == double.infinity) {
    return (ai: 0.0, aip: 0.0, bi: double.infinity, bip: double.infinity);
  }
  if (xd == double.negativeInfinity) {
    return (ai: 0.0, aip: double.nan, bi: 0.0, bip: double.nan);
  }
  if (xd == 0.0) {
    return (ai: _c1, aip: -_c2, bi: _sqrt3 * _c1, bip: _sqrt3 * _c2);
  }
  if (xd.abs() <= 1.5) {
    return _airySeries(xd);
  }
  if (xd > 0.0) {
    final sqrtX = sqrt(xd);
    final zeta = (2.0 / 3.0) * xd * sqrtX;
    final k13 = besselK(1.0 / 3.0, zeta);
    final k23 = besselK(2.0 / 3.0, zeta);
    final i13 = besselI(1.0 / 3.0, zeta);
    final im13 = besselI(-1.0 / 3.0, zeta);
    final i23 = besselI(2.0 / 3.0, zeta);
    final im23 = besselI(-2.0 / 3.0, zeta);

    final s = sqrtX * _invSqrt3;
    final ai = (s / pi) * k13;
    final aip = -(xd * _invSqrt3 / pi) * k23;
    final bi = s * (im13 + i13);
    final bip = xd * _invSqrt3 * (im23 + i23);
    return (ai: ai, aip: aip, bi: bi, bip: bip);
  }

  // Negative x: let t = -x > 0, zeta = (2/3) * t^(3/2).
  final t = -xd;
  final sqrtT = sqrt(t);
  final zeta = (2.0 / 3.0) * t * sqrtT;
  final j13 = besselJ(1.0 / 3.0, zeta);
  final jm13 = besselJ(-1.0 / 3.0, zeta);
  final j23 = besselJ(2.0 / 3.0, zeta);
  final jm23 = besselJ(-2.0 / 3.0, zeta);

  final ai = (sqrtT / 3.0) * (j13 + jm13);
  final aip = -(t / 3.0) * (jm23 - j23);
  final bi = (sqrtT * _invSqrt3) * (jm13 - j13);
  final bip = (t * _invSqrt3) * (jm23 + j23);
  return (ai: ai, aip: aip, bi: bi, bip: bip);
}

/// Returns the Airy function of the first kind `Ai(x)` for real [x].
///
/// Decays exponentially for `x > 0` and oscillates with decreasing amplitude
/// for `x < 0`.
double airyAi(num x) => airy(x).ai;

/// Returns the derivative `Ai'(x)` of the Airy function of the first kind.
double airyAiPrime(num x) => airy(x).aip;

/// Returns the Airy function of the second kind `Bi(x)` for real [x].
///
/// Grows exponentially for `x > 0` and oscillates out of phase with `Ai(x)`
/// for `x < 0`.
double airyBi(num x) => airy(x).bi;

/// Returns the derivative `Bi'(x)` of the Airy function of the second kind.
double airyBiPrime(num x) => airy(x).bip;

({double ai, double aip, double bi, double bip}) _airySeries(double x) {
  final x3 = x * x * x;
  var fTerm = 1.0;
  var gTerm = x;
  var fSum = fTerm;
  var gSum = gTerm;
  var fpSum = 0.0;
  var gpSum = 1.0;

  for (var k = 1; k <= 30; k++) {
    fTerm *= x3 / ((3 * k - 1) * (3 * k));
    fSum += fTerm;
    fpSum += (3 * k) * fTerm / x;

    gTerm *= x3 / ((3 * k) * (3 * k + 1));
    gSum += gTerm;
    gpSum += (3 * k + 1) * gTerm / x;

    if (fTerm.abs() <= 1e-16 * fSum.abs() &&
        gTerm.abs() <= 1e-16 * gSum.abs()) {
      break;
    }
  }

  final ai = _c1 * fSum - _c2 * gSum;
  final aip = _c1 * fpSum - _c2 * gpSum;
  final bi = _sqrt3 * (_c1 * fSum + _c2 * gSum);
  final bip = _sqrt3 * (_c1 * fpSum + _c2 * gpSum);
  return (ai: ai, aip: aip, bi: bi, bip: bip);
}
