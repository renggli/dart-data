import 'dart:math' as math;

import 'package:more/number.dart' show Complex;

/// Computes `sqrt(a^2 + b^2)` without spurious overflow or underflow.
double hypot(double a, double b) {
  final absA = a.abs();
  final absB = b.abs();
  if (absA.isInfinite || absB.isInfinite) return double.infinity;
  if (absA.isNaN || absB.isNaN) return double.nan;
  if (absA > absB) {
    final ratio = absB / absA;
    return absA * math.sqrt(1.0 + ratio * ratio);
  }
  if (absB == 0.0) return 0.0;
  final ratio = absA / absB;
  return absB * math.sqrt(1.0 + ratio * ratio);
}

/// Computes a Givens rotation `(cs, sn)` such that
/// `[[cs, sn], [-sn, cs]] * [a, b]^T = [r, 0]^T` without overflow or underflow.
({double cs, double sn}) givensRotation(double a, double b) {
  if (b == 0.0) return (cs: 1.0, sn: 0.0);
  if (a == 0.0) return (cs: 0.0, sn: b >= 0.0 ? 1.0 : -1.0);
  if (a.abs() >= b.abs()) {
    final t = b / a;
    final cs = (a >= 0.0 ? 1.0 : -1.0) / math.sqrt(1.0 + t * t);
    return (cs: cs, sn: cs * t);
  }
  final t = a / b;
  final sn = (b >= 0.0 ? 1.0 : -1.0) / math.sqrt(1.0 + t * t);
  return (cs: sn * t, sn: sn);
}

/// Computes the non-negative greatest common divisor of two integers [a] and
/// [b] using the Euclidean algorithm.
int intGcd(int a, int b) {
  var x = a < 0 ? -a : a;
  var y = b < 0 ? -b : b;
  while (y != 0) {
    final t = x % y;
    x = y;
    y = t;
  }
  return x;
}

/// Normalizes negative zeros (`-0.0`) on real and imaginary parts of [z] to
/// `+0.0` so complex branch-cut and root operations follow principal-branch
/// semantics consistently across VM, JavaScript, and WebAssembly.
Complex normalizeComplexZero(Complex z) =>
    Complex(z.a == 0.0 ? 0.0 : z.a, z.b == 0.0 ? 0.0 : z.b);
