import 'dart:math' as math;

import 'package:more/number.dart' show Complex;

import '../linear/decomposition/svd.dart';
import '../linear/matrix.dart';
import '../linear/vector.dart';
import '../type/data_type.dart';
import 'impl/compressed_polynomial.dart';
import 'impl/dense_polynomial.dart';
import 'polynomial.dart';

/// Rational function `R(x) = P(x) / Q(x)` representing the ratio of two
/// [Polynomial] instances.
///
/// Conceptually, a rational function is an algebraic fraction where both
/// numerator and denominator are polynomials (such as `(x + 1) / (x^2 - 4)`).
/// Formally, this models elements of the field of rational functions
/// `K(x) = Frac(K[x])`, supporting formal algebra, differentiation,
/// canonical simplification via GCD reduction, and evaluation.
///
/// ```dart
/// final num = Polynomial.fromCoefficients([1.0, 1.0]); // x + 1
/// final den = Polynomial.fromCoefficients([2.0, 1.0]); // x + 2
/// final r = RationalFunction(num, den);
/// final y = r.evaluateDouble(0.0); // 1.0 / 2.0 = 0.5
/// ```
final class RationalFunction<T> {
  /// Constructs a rational function with [numerator] and [denominator].
  ///
  /// Throws an [ArgumentError] if [numerator] and [denominator] have different
  /// [DataType]s, or an [UnsupportedError] if [denominator] is zero.
  new(this.numerator, this.denominator) : type = numerator.type {
    if (numerator.type != denominator.type) {
      throw ArgumentError(
        'Numerator and denominator must have the same DataType: '
        '${numerator.type} != ${denominator.type}.',
      );
    }
    if (denominator.isZero) {
      throw UnsupportedError('Denominator cannot be zero polynomial.');
    }
  }

  /// Constructs a rational function and simplifies it by cancelling `gcd(P, Q)`.
  factory simplified(Polynomial<T> numerator, Polynomial<T> denominator) =>
      RationalFunction(numerator, denominator).simplify();

  /// Constructs a rational function from a single [polynomial] with denominator
  /// `1`, preserving sparse compressed representation when applicable.
  factory fromPolynomial(Polynomial<T> polynomial) =>
      RationalFunction(polynomial, _oneLike(polynomial));

  /// Computes the `[numeratorDegree / denominatorDegree]` Padé approximant
  /// `P(x) / Q(x)` from [taylorCoefficients] expanded around `x = 0`.
  ///
  /// Given Taylor series coefficients `[c_0, c_1, ..., c_{m+n}]`, determines
  /// polynomials `P` of degree at most [numeratorDegree] and `Q` (with
  /// `Q(0) = 1`) of degree at most [denominatorDegree] matching the power series
  /// through degree `numeratorDegree + denominatorDegree`.
  ///
  /// Uses SVD on the Toeplitz denominator system to detect degenerate or
  /// over-specified rational functions and reduce [denominatorDegree] when
  /// consistent, eliminating spurious Froissart doublets. Throws a
  /// [RangeError] if either degree is negative, an [ArgumentError] if too few
  /// or non-finite coefficients are provided, or a [StateError] if no Padé
  /// approximant exists with non-zero `Q(0)` (degenerate Baker condition).
  ///
  /// ```dart
  /// // [1/1] Pade approximant to exp(x) from 1 + x + x^2 / 2
  /// final padeExp = RationalFunction.pade([1.0, 1.0, 0.5], 1, 1);
  /// // (1 + 0.5x) / (1 - 0.5x)
  /// ```
  static RationalFunction<double> pade(
    List<double> taylorCoefficients,
    int numeratorDegree,
    int denominatorDegree,
  ) {
    RangeError.checkNotNegative(numeratorDegree, 'numeratorDegree');
    RangeError.checkNotNegative(denominatorDegree, 'denominatorDegree');
    final needed = numeratorDegree + denominatorDegree + 1;
    if (taylorCoefficients.length < needed) {
      throw ArgumentError(
        'Padé approximant [$numeratorDegree/$denominatorDegree] requires at least '
        '$needed Taylor coefficients, got ${taylorCoefficients.length}.',
      );
    }
    var scale = 0.0;
    for (var i = 0; i < needed; i++) {
      final c = taylorCoefficients[i];
      if (!c.isFinite) {
        throw ArgumentError('Taylor coefficients must be finite.');
      }
      final a = c.abs();
      if (a > scale) scale = a;
    }

    if (denominatorDegree == 0) {
      return RationalFunction<double>.fromPolynomial(
        Polynomial<double>.fromCoefficients(
          taylorCoefficients.sublist(0, numeratorDegree + 1),
          type: DataType.float64,
        ),
      );
    }
    if (scale == 0.0) {
      return RationalFunction<double>.fromPolynomial(
        Polynomial<double>.zero(type: DataType.float64),
      );
    }

    final bVec = Vector<double>.generate(
      denominatorDegree,
      (i) => -taylorCoefficients[numeratorDegree + 1 + i],
      type: DataType.float64,
    );
    var bNormSq = 0.0;
    for (var i = 0; i < denominatorDegree; i++) {
      final bi = bVec[i];
      bNormSq += bi * bi;
    }
    final bNorm = math.sqrt(bNormSq);

    final fullMat = _padeToeplitz(
      taylorCoefficients,
      numeratorDegree,
      denominatorDegree,
      denominatorDegree,
    );
    final fullSvd = fullMat.svd(fullMatrices: false);
    final fullS0 = fullSvd.s[0];
    final fullRankTol = 1e-12 * math.max(fullS0, scale);

    late final List<double> qTail;
    if (fullSvd.s[denominatorDegree - 1] > fullRankTol) {
      final sol = fullSvd.solveVector(bVec);
      qTail = List<double>.generate(
        denominatorDegree,
        (i) => sol[i],
        growable: false,
      );
    } else {
      final solLs = fullSvd.solveVector(bVec, tolerance: fullRankTol);
      if (!_isPadeConsistent(fullMat, solLs, bVec, bNorm, scale)) {
        throw StateError(
          'Degenerate Padé system [$numeratorDegree/$denominatorDegree]: '
          'Toeplitz system is singular and inconsistent with Q(0) = 1.',
        );
      }

      List<double>? reduced;
      if (bNorm <= 1e-10 * scale) {
        reduced = const <double>[];
      } else {
        for (var effN = 1; effN < denominatorDegree; effN++) {
          final subMat = _padeToeplitz(
            taylorCoefficients,
            numeratorDegree,
            denominatorDegree,
            effN,
          );
          final subSvd = subMat.svd(fullMatrices: false);
          final subTol = 1e-12 * math.max(subSvd.s[0], scale);
          if (subSvd.s[effN - 1] <= subTol) continue;
          final subSol = subSvd.solveVector(bVec, tolerance: subTol);
          if (_isPadeConsistent(subMat, subSol, bVec, bNorm, scale)) {
            reduced = List<double>.generate(
              effN,
              (i) => subSol[i],
              growable: false,
            );
            break;
          }
        }
      }
      qTail =
          reduced ?? List<double>.generate(denominatorDegree, (i) => solLs[i]);
    }

    final effDen = qTail.length;
    final qCoeffs = List<double>.filled(effDen + 1, 0.0, growable: false);
    qCoeffs[0] = 1.0;
    var qScale = 1.0;
    for (var j = 0; j < effDen; j++) {
      qCoeffs[j + 1] = qTail[j];
      final absQ = qTail[j].abs();
      if (absQ > qScale) qScale = absQ;
    }
    for (var j = 1; j <= effDen; j++) {
      if (qCoeffs[j].abs() <= 1e-14 * qScale) {
        qCoeffs[j] = 0.0;
      }
    }

    final pCoeffs = List<double>.filled(
      numeratorDegree + 1,
      0.0,
      growable: false,
    );
    var pScale = 0.0;
    for (var k = 0; k <= numeratorDegree; k++) {
      var sum = 0.0;
      final limit = math.min(k, effDen);
      for (var j = 0; j <= limit; j++) {
        sum += taylorCoefficients[k - j] * qCoeffs[j];
      }
      pCoeffs[k] = sum;
      if (sum.abs() > pScale) pScale = sum.abs();
    }
    final pTol = 1e-14 * math.max(pScale, scale * qScale);
    for (var k = 0; k <= numeratorDegree; k++) {
      if (pCoeffs[k].abs() <= pTol) {
        pCoeffs[k] = 0.0;
      }
    }

    return RationalFunction<double>(
      Polynomial<double>.fromCoefficients(pCoeffs, type: DataType.float64),
      Polynomial<double>.fromCoefficients(qCoeffs, type: DataType.float64),
    );
  }

  /// The numerator polynomial `P(x)`.
  final Polynomial<T> numerator;

  /// The denominator polynomial `Q(x)`.
  final Polynomial<T> denominator;

  /// The data type of the polynomial coefficients.
  final DataType<T> type;

  /// Cached canonical simplified rational function.
  late final RationalFunction<T> _canonical = simplify();

  /// Whether this rational function is identically zero (`numerator.isZero`).
  bool get isZero => numerator.isZero;

  /// Whether this rational function reduces to a polynomial
  /// (`denominator.degree == 0`).
  bool get isPolynomial => denominator.degree == 0;

  /// Simplifies this rational function by cancelling `gcd(P, Q)` and
  /// normalizing the denominator to monic form when invertible.
  RationalFunction<T> simplify() {
    final preferCompressed =
        numerator is CompressedPolynomial<T> ||
        denominator is CompressedPolynomial<T>;
    if (numerator.isZero) {
      final onePoly = _oneLikeType(type, compressed: preferCompressed);
      return denominator == onePoly
          ? this
          : RationalFunction(numerator, onePoly);
    }

    final g = numerator.gcd(denominator);
    var num = numerator;
    var den = denominator;
    if (g.degree > 0) {
      num = num / g;
      den = den / g;
    }

    final lead = den.leadingCoefficient;
    final field = type.field;
    final one = field.multiplicativeIdentity;
    if (lead != one && lead != field.additiveIdentity) {
      final inv = field.div(one, lead);
      if (inv != field.additiveIdentity) {
        den = den.monic();
        num = _divideByScalar(num, lead);
      }
    }

    if (num == numerator && den == denominator) {
      return this;
    }
    return RationalFunction(num, den);
  }

  /// Evaluates `R(x) = P(x) / Q(x)` at [x].
  ///
  /// Throws an [UnsupportedError] if `Q(x) == 0`.
  T evaluate(T x) {
    final numVal = numerator.evaluate(x);
    final denVal = denominator.evaluate(x);
    final field = type.field;
    if (denVal == field.additiveIdentity) {
      throw UnsupportedError('Evaluation resulted in division by zero.');
    }
    return field.div(numVal, denVal);
  }

  /// Evaluates `R(x)` for a numeric value [x] as a `double`.
  ///
  /// Throws an [UnsupportedError] if `Q(x) == 0`.
  double evaluateDouble(num x) {
    final numVal = numerator.evaluateDouble(x);
    final denVal = denominator.evaluateDouble(x);
    if (denVal == 0.0) {
      throw UnsupportedError('Evaluation resulted in division by zero.');
    }
    return numVal / denVal;
  }

  /// Evaluates `R(z) = P(z) / Q(z)` for a complex argument [z].
  ///
  /// Throws an [UnsupportedError] if `Q(z) == 0`.
  Complex evaluateComplex(Complex z) {
    final numVal = numerator.evaluateComplex(z);
    final denVal = denominator.evaluateComplex(z);
    if (denVal == Complex.zero) {
      throw UnsupportedError('Evaluation resulted in division by zero.');
    }
    return numVal / denVal;
  }

  /// Scales this rational function by [scalar].
  RationalFunction<T> scale(T scalar) {
    if (scalar == type.field.additiveIdentity) {
      final zeroPoly = numerator is CompressedPolynomial<T>
          ? CompressedPolynomial<T>.zero(type: type)
          : Polynomial<T>.zero(type: type);
      return RationalFunction.fromPolynomial(zeroPoly);
    }
    return RationalFunction(numerator.scale(scalar), denominator).simplify();
  }

  /// Returns the multiplicative inverse `Q(x) / P(x)`.
  ///
  /// Throws an [UnsupportedError] if [isZero] is true.
  RationalFunction<T> reciprocal() {
    if (isZero) {
      throw UnsupportedError('Reciprocal of zero rational function.');
    }
    return RationalFunction(denominator, numerator).simplify();
  }

  /// Raises this rational function to the integer power [exponent].
  ///
  /// Negative exponents compute `(Q / P)^(-exponent)`. Throws an
  /// [UnsupportedError] if [exponent] is negative and [isZero] is true.
  RationalFunction<T> pow(int exponent) {
    if (exponent == 0) {
      final preferCompressed =
          numerator is CompressedPolynomial<T> ||
          denominator is CompressedPolynomial<T>;
      final onePoly = _oneLikeType(type, compressed: preferCompressed);
      return RationalFunction(onePoly, onePoly);
    }
    if (exponent < 0) {
      if (isZero) {
        throw UnsupportedError(
          'Cannot raise zero rational function to negative power ($exponent).',
        );
      }
      final absExp = -exponent;
      return RationalFunction(
        denominator.pow(absExp),
        numerator.pow(absExp),
      ).simplify();
    }
    if (exponent == 1) return simplify();
    if (isZero) {
      final preferCompressed =
          numerator is CompressedPolynomial<T> ||
          denominator is CompressedPolynomial<T>;
      return RationalFunction(
        numerator,
        _oneLikeType(type, compressed: preferCompressed),
      );
    }
    return RationalFunction(
      numerator.pow(exponent),
      denominator.pow(exponent),
    ).simplify();
  }

  /// Addition: `P_1 / Q_1 + P_2 / Q_2 = (P_1 Q_2 + P_2 Q_1) / (Q_1 Q_2)`.
  RationalFunction<T> operator +(RationalFunction<T> other) {
    _checkType(other);
    final numVal =
        (numerator * other.denominator) + (other.numerator * denominator);
    final denVal = denominator * other.denominator;
    return RationalFunction(numVal, denVal).simplify();
  }

  /// Subtraction: `P_1 / Q_1 - P_2 / Q_2 = (P_1 Q_2 - P_2 Q_1) / (Q_1 Q_2)`.
  RationalFunction<T> operator -(RationalFunction<T> other) {
    _checkType(other);
    final numVal =
        (numerator * other.denominator) - (other.numerator * denominator);
    final denVal = denominator * other.denominator;
    return RationalFunction(numVal, denVal).simplify();
  }

  /// Negation: `-(P / Q) = (-P) / Q`.
  RationalFunction<T> operator -() => RationalFunction(-numerator, denominator);

  /// Multiplication: `(P_1 / Q_1) * (P_2 / Q_2) = (P_1 P_2) / (Q_1 Q_2)`.
  RationalFunction<T> operator *(RationalFunction<T> other) {
    _checkType(other);
    final numVal = numerator * other.numerator;
    final denVal = denominator * other.denominator;
    return RationalFunction(numVal, denVal).simplify();
  }

  /// Division: `(P_1 / Q_1) / (P_2 / Q_2) = (P_1 Q_2) / (Q_1 P_2)`.
  RationalFunction<T> operator /(RationalFunction<T> other) {
    _checkType(other);
    if (other.isZero) {
      throw UnsupportedError('Division by zero rational function.');
    }
    final numVal = numerator * other.denominator;
    final denVal = denominator * other.numerator;
    return RationalFunction(numVal, denVal).simplify();
  }

  /// Computes the [order]-th formal derivative using the quotient rule
  /// `(P / Q)' = (P' Q - P Q') / Q^2`.
  ///
  /// Throws a [RangeError] if [order] is negative.
  RationalFunction<T> derivative({int order = 1}) {
    RangeError.checkNotNegative(order, 'order');
    if (order == 0) return this;
    var current = _derivativeOnce();
    for (var k = 1; k < order; k++) {
      if (current.isZero) return current;
      current = current._derivativeOnce();
    }
    return current;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RationalFunction<T> || type != other.type) return false;
    final s1 = _canonical;
    final s2 = other._canonical;
    return s1.numerator == s2.numerator && s1.denominator == s2.denominator;
  }

  @override
  int get hashCode {
    final s = _canonical;
    return Object.hash(RationalFunction, s.numerator, s.denominator);
  }

  @override
  String toString() => '($numerator) / ($denominator)';

  RationalFunction<T> _derivativeOnce() {
    if (numerator.isZero) return simplify();
    final pPrime = numerator.derivative();
    final qPrime = denominator.derivative();
    final numVal = (pPrime * denominator) - (numerator * qPrime);
    final denVal = denominator * denominator;
    return RationalFunction(numVal, denVal).simplify();
  }

  void _checkType(RationalFunction<T> other) {
    if (type != other.type) {
      throw ArgumentError(
        'Rational functions must have the same DataType: '
        '$type != ${other.type}.',
      );
    }
  }

  static Polynomial<T> _oneLike<T>(Polynomial<T> template) => _oneLikeType(
    template.type,
    compressed: template is CompressedPolynomial<T>,
  );

  static Polynomial<T> _oneLikeType<T>(
    DataType<T> type, {
    required bool compressed,
  }) {
    final one = type.field.multiplicativeIdentity;
    return compressed
        ? CompressedPolynomial<T>([0], [one], type: type)
        : DensePolynomial<T>.fromCoefficients([one], type: type);
  }

  static Polynomial<T> _divideByScalar<T>(Polynomial<T> poly, T scalar) {
    final field = poly.type.field;
    if (poly is CompressedPolynomial<T>) {
      final exps = <int>[];
      final coeffs = <T>[];
      for (final term in poly.nonZeroTerms) {
        exps.add(term.exponent);
        coeffs.add(field.div(term.coefficient, scalar));
      }
      return CompressedPolynomial<T>(exps, coeffs, type: poly.type);
    }
    return DensePolynomial<T>.fromCoefficients(
      List<T>.generate(
        poly.degree + 1,
        (i) => field.div(poly[i], scalar),
        growable: false,
      ),
      type: poly.type,
    );
  }

  static Matrix<double> _padeToeplitz(
    List<double> c,
    int m,
    int rows,
    int cols,
  ) => Matrix<double>.generate(rows, cols, (i, j) {
    final idx = m + i - j;
    return idx >= 0 ? c[idx] : 0.0;
  }, type: DataType.float64);

  static bool _isPadeConsistent(
    Matrix<double> a,
    Vector<double> x,
    Vector<double> b,
    double bNorm,
    double scale,
  ) {
    var xNormSq = 0.0;
    for (var j = 0; j < x.length; j++) {
      final xj = x[j];
      xNormSq += xj * xj;
    }
    var resSq = 0.0;
    for (var i = 0; i < a.rowCount; i++) {
      var dot = 0.0;
      for (var j = 0; j < a.columnCount; j++) {
        dot += a.getUnchecked(i, j) * x[j];
      }
      final diff = dot - b[i];
      resSq += diff * diff;
    }
    return math.sqrt(resSq) <= 1e-10 * (bNorm + scale * math.sqrt(xNormSq));
  }
}
