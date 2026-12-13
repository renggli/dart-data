import 'dart:math' as math;
import 'dart:typed_data';

import 'package:collection/collection.dart' show ListEquality;

import '../acceleration/fft/fft.dart';
import '../linear/decomposition/eigenvalue.dart';
import '../linear/matrix.dart';
import '../type/data_type.dart';
import 'impl/formatting.dart';
import 'polynomial.dart';

/// Chebyshev polynomial series expansion `∑_{k=0}^n c_k T_k(u)` on a compact
/// interval `[a, b]`.
///
/// Conceptually, a Chebyshev series approximates smooth functions near machine
/// precision without the Runge boundary oscillations or ill-conditioned
/// Vandermonde systems of monomial basis expansions. Formally, affine
/// coordinate mapping `u(x) = (2x - (a + b)) / (b - a)` maps `[a, b]` onto
/// `[-1, 1]`, enabling O(n log n) Chebyshev-Lobatto interpolation via DCT/FFT,
/// O(n) Clenshaw evaluation, O(n) spectral differentiation and integration,
/// O(n log n) convolution multiplication, and stable colleague-matrix root
/// isolation.
///
/// ```dart
/// final series = ChebyshevSeries.fromFunction(
///   (x) => 1.0 / (1.0 + 25.0 * x * x),
///   80,
/// );
/// final approx = series.evaluate(0.3);
/// ```
final class ChebyshevSeries {
  /// Constructs a Chebyshev series from [coefficients] in ascending order
  /// `[c_0, c_1, ..., c_n]` over the domain `[a, b]` (defaulting to `[-1, 1]`).
  ///
  /// Throws an [ArgumentError] if [a] or [b] is non-finite, if `a >= b`, or if
  /// any coefficient is non-finite.
  factory fromCoefficients(
    List<double> coefficients, {
    double a = -1.0,
    double b = 1.0,
  }) {
    _validateDomain(a, b);
    for (var i = 0; i < coefficients.length; i++) {
      if (!coefficients[i].isFinite) {
        throw ArgumentError('Chebyshev coefficients must be finite.');
      }
    }
    var last = coefficients.length - 1;
    while (last >= 0 && coefficients[last] == 0.0) {
      last--;
    }
    if (last < 0) {
      return ChebyshevSeries._(
        const <double>[],
        _normalizeZero(a),
        _normalizeZero(b),
      );
    }
    final cleaned = Float64List(last + 1);
    for (var i = 0; i <= last; i++) {
      cleaned[i] = _normalizeZero(coefficients[i]);
    }
    return ChebyshevSeries._(
      cleaned.asUnmodifiableView(),
      _normalizeZero(a),
      _normalizeZero(b),
    );
  }

  /// Constructs a degree-[degree] Chebyshev interpolant of [f] sampled at the
  /// Chebyshev-Lobatto points of `[a, b]` using a Type-I DCT via [Fft.fft].
  ///
  /// Throws a [RangeError] if [degree] is negative, or an [ArgumentError] if
  /// [a] or [b] is non-finite, `a >= b`, or any function sample is non-finite.
  factory fromFunction(
    double Function(double x) f,
    int degree, {
    double a = -1.0,
    double b = 1.0,
  }) {
    RangeError.checkNotNegative(degree, 'degree');
    _validateDomain(a, b);
    final mid = 0.5 * (a + b);
    final halfWidth = 0.5 * (b - a);
    if (degree == 0) {
      final y = f(mid);
      if (!y.isFinite) {
        throw ArgumentError(
          'Function evaluation at $mid produced non-finite $y.',
        );
      }
      return ChebyshevSeries.fromCoefficients([y], a: a, b: b);
    }

    final n = degree;
    final len = 2 * n;
    final buf = DataType.complex.newList(len);
    final data = buf.data;
    for (var j = 0; j <= n; j++) {
      final x = mid + halfWidth * math.cos(j * math.pi / n);
      final y = f(x);
      if (!y.isFinite) {
        throw ArgumentError(
          'Function evaluation at $x produced non-finite $y.',
        );
      }
      data[2 * j] = y;
      if (j > 0 && j < n) {
        data[2 * (len - j)] = y;
      }
    }
    Fft.fft(buffer: buf);

    final coeffs = Float64List(n + 1);
    coeffs[0] = data[0] / len;
    for (var k = 1; k < n; k++) {
      coeffs[k] = data[2 * k] / n;
    }
    coeffs[n] = data[2 * n] / len;
    return ChebyshevSeries.fromCoefficients(coeffs, a: a, b: b);
  }

  const new _(this._coefficients, this.a, this.b);

  /// The lower endpoint of the approximation domain `[a, b]`.
  final double a;

  /// The upper endpoint of the approximation domain `[a, b]`.
  final double b;

  final List<double> _coefficients;

  /// The unmodifiable Chebyshev coefficients `[c_0, c_1, ..., c_n]` in
  /// ascending order.
  List<double> get coefficients => _coefficients;

  /// The degree of this Chebyshev series (`-1` when identically zero).
  int get degree => _coefficients.length - 1;

  /// Whether this Chebyshev series is identically zero.
  bool get isZero => _coefficients.isEmpty;

  /// Returns the `k`-th Chebyshev coefficient `c_k`, or `0.0` if out of range.
  double operator [](int index) =>
      index >= 0 && index < _coefficients.length ? _coefficients[index] : 0.0;

  /// Evaluates this Chebyshev series at [x] in O(n) time via Clenshaw's
  /// recurrence.
  double evaluate(double x) {
    final n = degree;
    if (n < 0) return 0.0;
    final u = (2.0 * x - (a + b)) / (b - a);
    return _evaluateUnit(_coefficients, n, u);
  }

  /// Chebyshev series addition on identical domains.
  ChebyshevSeries operator +(ChebyshevSeries other) {
    _checkSameDomain(other);
    final maxLen = math.max(_coefficients.length, other._coefficients.length);
    if (maxLen == 0) return this;
    final coeffs = Float64List(maxLen);
    for (var i = 0; i < maxLen; i++) {
      coeffs[i] = this[i] + other[i];
    }
    return ChebyshevSeries.fromCoefficients(coeffs, a: a, b: b);
  }

  /// Chebyshev series subtraction on identical domains.
  ChebyshevSeries operator -(ChebyshevSeries other) {
    _checkSameDomain(other);
    final maxLen = math.max(_coefficients.length, other._coefficients.length);
    if (maxLen == 0) return this;
    final coeffs = Float64List(maxLen);
    for (var i = 0; i < maxLen; i++) {
      coeffs[i] = this[i] - other[i];
    }
    return ChebyshevSeries.fromCoefficients(coeffs, a: a, b: b);
  }

  /// Unary negation `-p(x)`.
  ChebyshevSeries operator -() {
    if (isZero) return this;
    final coeffs = Float64List(_coefficients.length);
    for (var i = 0; i < _coefficients.length; i++) {
      coeffs[i] = -_coefficients[i];
    }
    return ChebyshevSeries.fromCoefficients(coeffs, a: a, b: b);
  }

  /// Scales every Chebyshev coefficient by finite [scalar].
  ChebyshevSeries scale(double scalar) {
    if (!scalar.isFinite) {
      throw ArgumentError.value(scalar, 'scalar', 'Scalar must be finite.');
    }
    if (isZero || scalar == 1.0) return this;
    if (scalar == 0.0) {
      return ChebyshevSeries.fromCoefficients(const <double>[], a: a, b: b);
    }
    final coeffs = Float64List(_coefficients.length);
    for (var i = 0; i < _coefficients.length; i++) {
      coeffs[i] = _coefficients[i] * scalar;
    }
    return ChebyshevSeries.fromCoefficients(coeffs, a: a, b: b);
  }

  /// Multiplies two Chebyshev series on the same `[a, b]` domain using direct
  /// linearization `T_j T_k = (T_{j+k} + T_{|j-k|}) / 2` for small degrees and
  /// even-extended FFT convolution for high degrees.
  ChebyshevSeries operator *(ChebyshevSeries other) {
    _checkSameDomain(other);
    final deg1 = degree;
    final deg2 = other.degree;
    if (deg1 < 0 || deg2 < 0) {
      return ChebyshevSeries.fromCoefficients(const <double>[], a: a, b: b);
    }
    final outDeg = deg1 + deg2;
    if (outDeg >= 64 && math.min(deg1, deg2) >= 16) {
      return _multiplyFft(other, deg1, deg2, outDeg);
    }
    final res = Float64List(outDeg + 1);
    for (var j = 0; j <= deg1; j++) {
      final cj = _coefficients[j];
      if (cj == 0.0) continue;
      for (var k = 0; k <= deg2; k++) {
        final ck = other._coefficients[k];
        if (ck == 0.0) continue;
        final halfProd = 0.5 * cj * ck;
        res[j + k] += halfProd;
        res[(j - k).abs()] += halfProd;
      }
    }
    return ChebyshevSeries.fromCoefficients(res, a: a, b: b);
  }

  /// Computes the [order]-th derivative of this Chebyshev series on `[a, b]`.
  ///
  /// Throws a [RangeError] if [order] is negative.
  ChebyshevSeries derivative({int order = 1}) {
    RangeError.checkNotNegative(order, 'order');
    if (order == 0) return this;
    if (order > degree) {
      return ChebyshevSeries.fromCoefficients(const <double>[], a: a, b: b);
    }
    var current = _coefficients;
    final scaleFactor = 2.0 / (b - a);
    for (var step = 0; step < order; step++) {
      current = _derivativeCoeffs(current, scaleFactor);
    }
    return ChebyshevSeries.fromCoefficients(current, a: a, b: b);
  }

  /// Computes the antiderivative `F(x) = constant + ∫_a^x p(t) dt` on `[a, b]`.
  ///
  /// Throws an [ArgumentError] if [constant] is non-finite.
  ChebyshevSeries integrate({double constant = 0.0}) {
    if (!constant.isFinite) {
      throw ArgumentError.value(
        constant,
        'constant',
        'Integration constant must be finite.',
      );
    }
    final n = degree;
    if (n < 0) {
      return ChebyshevSeries.fromCoefficients([constant], a: a, b: b);
    }
    final halfWidth = 0.5 * (b - a);
    final res = Float64List(n + 2);
    final c2 = n >= 2 ? _coefficients[2] : 0.0;
    res[1] = halfWidth * (_coefficients[0] - 0.5 * c2);
    for (var k = 2; k <= n; k++) {
      final cNext = k + 1 <= n ? _coefficients[k + 1] : 0.0;
      res[k] = halfWidth * (_coefficients[k - 1] - cNext) / (2.0 * k);
    }
    if (n >= 1) {
      res[n + 1] = halfWidth * _coefficients[n] / (2.0 * (n + 1));
    }

    var sumAtLeft = 0.0;
    var sign = -1.0;
    for (var k = 1; k <= n + 1; k++) {
      sumAtLeft += sign * res[k];
      sign = -sign;
    }
    res[0] = constant - sumAtLeft;
    return ChebyshevSeries.fromCoefficients(res, a: a, b: b);
  }

  /// Computes all real roots of this Chebyshev series in `[a, b]` using
  /// balanced colleague-matrix eigenvalues and guarded Newton refinement.
  ///
  /// Throws an [ArgumentError] if [tolerance] is negative or non-finite, or an
  /// [UnsupportedError] if the effective degree exceeds `1000`.
  List<double> realRoots({double tolerance = 1e-12}) {
    if (!tolerance.isFinite || tolerance < 0.0) {
      throw ArgumentError.value(
        tolerance,
        'tolerance',
        'Tolerance must be finite and non-negative.',
      );
    }
    if (isZero) return const <double>[];

    var maxAbs = 0.0;
    for (final c in _coefficients) {
      final absC = c.abs();
      if (absC > maxAbs) maxAbs = absC;
    }
    if (maxAbs == 0.0) return const <double>[];

    var effDeg = _coefficients.length - 1;
    final trimTol = 1e-14 * maxAbs;
    while (effDeg >= 0 && _coefficients[effDeg].abs() <= trimTol) {
      effDeg--;
    }
    if (effDeg <= 0) return const <double>[];

    final mid = 0.5 * (a + b);
    final halfWidth = 0.5 * (b - a);
    if (effDeg == 1) {
      final u = -_coefficients[0] / _coefficients[1];
      if (u >= -1.0 - tolerance && u <= 1.0 + tolerance) {
        final clamped = u.clamp(-1.0, 1.0);
        return <double>[_normalizeZero(mid + halfWidth * clamped)];
      }
      return const <double>[];
    }

    if (effDeg > 1000) {
      throw UnsupportedError(
        'Colleague matrix root finding is not supported above degree 1000 '
        '(effective degree $effDeg).',
      );
    }

    final colleague = Matrix<double>.filled(
      effDeg,
      effDeg,
      0.0,
      type: DataType.float64,
    );
    colleague.setUnchecked(0, 1, 1.0);
    for (var k = 1; k <= effDeg - 2; k++) {
      colleague.setUnchecked(k, k - 1, 0.5);
      colleague.setUnchecked(k, k + 1, 0.5);
    }
    final cn = _coefficients[effDeg];
    final inv2Cn = -0.5 / cn;
    for (var j = 0; j < effDeg; j++) {
      colleague.setUnchecked(effDeg - 1, j, _coefficients[j] * inv2Cn);
    }
    colleague.setUnchecked(
      effDeg - 1,
      effDeg - 2,
      colleague.getUnchecked(effDeg - 1, effDeg - 2) + 0.5,
    );

    balanceMatrix(effDeg, (i, j) => colleague.getUnchecked(i, j).abs(), (
      i,
      invF,
      f,
    ) {
      for (var j = 0; j < effDeg; j++) {
        if (j != i) {
          colleague.setUnchecked(i, j, colleague.getUnchecked(i, j) * invF);
          colleague.setUnchecked(j, i, colleague.getUnchecked(j, i) * f);
        }
      }
    });

    final rawEigenvalues = colleague.eigenvalue.eigenvalues;
    final derivCoeffs = _derivativeCoeffs(
      _coefficients.sublist(0, effDeg + 1),
      1.0,
    );
    final roots = <double>[];
    for (final z in rawEigenvalues) {
      if (z.b.abs() <= tolerance &&
          z.a >= -1.0 - tolerance &&
          z.a <= 1.0 + tolerance) {
        var u = z.a.toDouble().clamp(-1.0, 1.0);
        for (var step = 0; step < 2; step++) {
          final fVal = _evaluateUnit(_coefficients, effDeg, u);
          final dfVal = derivCoeffs.isEmpty
              ? 0.0
              : _evaluateUnit(derivCoeffs, derivCoeffs.length - 1, u);
          if (dfVal == 0.0 || !dfVal.isFinite) break;
          final candidate = u - fVal / dfVal;
          if (candidate < -1.0 || candidate > 1.0) break;
          if (_evaluateUnit(_coefficients, effDeg, candidate).abs() <
              fVal.abs()) {
            u = candidate;
          } else {
            break;
          }
        }
        roots.add(_normalizeZero(mid + halfWidth * u));
      }
    }
    roots.sort();
    return roots;
  }

  /// Converts this Chebyshev series into a power-basis [Polynomial<double>] on
  /// `[a, b]`.
  Polynomial<double> toPolynomial() {
    final n = degree;
    if (n < 0) return Polynomial<double>.zero(type: DataType.float64);
    if (n == 0) {
      return Polynomial<double>.fromCoefficients([
        _coefficients[0],
      ], type: DataType.float64);
    }

    final mono = Float64List(n + 1);
    var prev = Float64List(n + 1);
    var curr = Float64List(n + 1);
    var next = Float64List(n + 1);
    prev[0] = 1.0;
    curr[1] = 1.0;

    mono[0] = _coefficients[0] * prev[0] + _coefficients[1] * curr[0];
    mono[1] = _coefficients[1] * curr[1];

    for (var k = 1; k < n; k++) {
      next[0] = -prev[0];
      for (var i = 1; i <= k; i++) {
        next[i] = 2.0 * curr[i - 1] - prev[i];
      }
      next[k + 1] = 2.0 * curr[k];

      final ck1 = _coefficients[k + 1];
      if (ck1 != 0.0) {
        for (var i = 0; i <= k + 1; i++) {
          mono[i] += ck1 * next[i];
        }
      }
      final rotated = prev;
      prev = curr;
      curr = next;
      next = rotated;
    }

    final polyU = Polynomial<double>.fromCoefficients(
      mono,
      type: DataType.float64,
    );
    if (a == -1.0 && b == 1.0) return polyU;
    final invHalfWidth = 2.0 / (b - a);
    final affineU = Polynomial<double>.fromCoefficients([
      -(a + b) / (b - a),
      invHalfWidth,
    ], type: DataType.float64);
    return polyU.compose(affineU);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChebyshevSeries &&
          a == other.a &&
          b == other.b &&
          const ListEquality<double>().equals(
            _coefficients,
            other._coefficients,
          );

  @override
  int get hashCode =>
      Object.hash(ChebyshevSeries, a, b, Object.hashAll(_coefficients));

  @override
  String toString() =>
      'ChebyshevSeries(coefficients: $_coefficients, [$a, $b])';

  ChebyshevSeries _multiplyFft(
    ChebyshevSeries other,
    int deg1,
    int deg2,
    int outDeg,
  ) {
    final m = Fft.nextPowerOf2(value: outDeg + 1);
    final len = 2 * m;
    // Pack both real even-symmetric sequences into a single complex buffer
    // z = a + i*b. Because a and b are real and even-symmetric, their DFTs A
    // and B are purely real, so DFT(z)[k] = A[k] + i*B[k], reducing 3 FFTs to
    // 2 FFTs and cutting buffer allocations in half.
    final buf = DataType.complex.newList(len);
    final data = buf.data;
    data[0] = _coefficients[0];
    data[1] = other._coefficients[0];
    for (var k = 1; k <= deg1; k++) {
      final half = 0.5 * _coefficients[k];
      data[2 * k] = half;
      data[2 * (len - k)] = half;
    }
    for (var k = 1; k <= deg2; k++) {
      final half = 0.5 * other._coefficients[k];
      data[2 * k + 1] = half;
      data[2 * (len - k) + 1] = half;
    }

    Fft.fft(buffer: buf);
    for (var i = 0; i < len; i++) {
      final idx = 2 * i;
      data[idx] = data[idx] * data[idx + 1];
      data[idx + 1] = 0.0;
    }
    Fft.fft(buffer: buf, inverse: true);

    var last = outDeg;
    while (last > 0 && 2.0 * data[2 * last] == 0.0) {
      last--;
    }
    if (last == 0 && data[0] == 0.0) {
      return ChebyshevSeries._(const <double>[], a, b);
    }
    final res = Float64List(last + 1);
    res[0] = _normalizeZero(data[0]);
    for (var k = 1; k <= last; k++) {
      res[k] = _normalizeZero(2.0 * data[2 * k]);
    }
    return ChebyshevSeries._(res.asUnmodifiableView(), a, b);
  }

  void _checkSameDomain(ChebyshevSeries other) {
    if (a != other.a || b != other.b) {
      throw ArgumentError(
        'ChebyshevSeries domains must match: [$a, $b] != [${other.a}, ${other.b}].',
      );
    }
  }

  static void _validateDomain(double a, double b) {
    if (!a.isFinite || !b.isFinite || a >= b) {
      throw ArgumentError(
        'Approximation domain [a, b] must be finite with a < b (got [$a, $b]).',
      );
    }
  }

  static double _normalizeZero(double v) => v == 0.0 ? 0.0 : v;

  static double _evaluateUnit(List<double> coeffs, int degree, double u) {
    if (degree == 0) return coeffs[0];
    var b2 = 0.0;
    var b1 = 0.0;
    for (var k = degree; k >= 1; k--) {
      final b0 = coeffs[k] + 2.0 * u * b1 - b2;
      b2 = b1;
      b1 = b0;
    }
    return coeffs[0] + u * b1 - b2;
  }

  static List<double> _derivativeCoeffs(
    List<double> coeffs,
    double scaleFactor,
  ) {
    final n = coeffs.length - 1;
    if (n <= 0) return const <double>[];
    final deriv = Float64List(n);
    deriv[n - 1] = 2.0 * n * coeffs[n];
    if (n >= 2) {
      deriv[n - 2] = 2.0 * (n - 1) * coeffs[n - 1];
    }
    for (var k = n - 3; k >= 0; k--) {
      deriv[k] = deriv[k + 2] + 2.0 * (k + 1) * coeffs[k + 1];
    }
    deriv[0] *= 0.5;
    if (scaleFactor != 1.0) {
      for (var k = 0; k < n; k++) {
        deriv[k] *= scaleFactor;
      }
    }
    return deriv;
  }
}
