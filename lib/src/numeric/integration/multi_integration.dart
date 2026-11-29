import 'dart:math' as math;

import '../../linear/vector.dart';
import '../../type/data_type.dart';
import 'integration.dart';

/// Computes the 2-dimensional definite integral of [function] over the region
/// `x in [ax, bx]`, `y in [ay(x), by(x)]`.
///
/// Evaluates iterated 1-dimensional quadrature via [integrate] using [method]
/// ([IntegrationMethod.gaussKronrod] by default or
/// [IntegrationMethod.simpson]), supporting curved/variable `y` limits and
/// improper bounds.
///
/// Throws [ArgumentError] if [ax] or [bx] is `NaN`, [tolerance] is not
/// positive and finite, or [maxDepth] is negative. Throws [IntegrateError] on
/// non-convergence unless [onWarning] is supplied.
///
/// ```dart
/// // Area of the unit quarter disk: int_0^1 int_0^{sqrt(1 - x^2)} 1 dy dx = pi / 4
/// final area = integrate2D(
///   (x, y) => 1.0,
///   0.0,
///   1.0,
///   (x) => 0.0,
///   (x) => math.sqrt(math.max(0.0, 1.0 - x * x)),
/// );
/// ```
double integrate2D(
  double Function(double x, double y) function,
  double ax,
  double bx,
  double Function(double x) ay,
  double Function(double x) by, {
  IntegrationMethod method = IntegrationMethod.gaussKronrod,
  double tolerance = 1e-8,
  int maxDepth = 25,
  void Function(IntegrateWarning type, double x)? onWarning,
}) {
  if (ax.isNaN) {
    throw ArgumentError.value(ax, 'ax', 'Invalid lower x bound');
  }
  if (bx.isNaN) {
    throw ArgumentError.value(bx, 'bx', 'Invalid upper x bound');
  }
  if (tolerance <= 0 || !tolerance.isFinite) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite',
    );
  }
  if (maxDepth < 0) {
    throw ArgumentError.value(
      maxDepth,
      'maxDepth',
      'Max depth must be non-negative',
    );
  }
  if (ax == bx) return 0.0;

  final innerTol = math.min(tolerance * 0.1, 1e-10);
  return integrate(
    (x) => integrate(
      (y) => function(x, y),
      ay(x),
      by(x),
      method: method,
      tolerance: innerTol,
      maxDepth: maxDepth,
      onWarning: onWarning,
    ),
    ax,
    bx,
    method: method,
    tolerance: tolerance,
    maxDepth: maxDepth,
    onWarning: onWarning,
  );
}

/// Computes the N-dimensional definite integral of [function] over the
/// hyperrectangle bounded by [lower] and [upper].
///
/// For `n == 1`, delegates directly to [integrate]. For `2 <= n <= 10`, executes
/// adaptive Genz-Malik (1980) degree-7 / degree-5 embedded cubature using a
/// max-heap of subregions and 4th-difference axis bisection. For `n > 10`, uses
/// an adaptive embedded degree-5 / degree-3 Stroud rule (`2*n^2 + 1` points per
/// subregion) to avoid exponential vertex growth.
///
/// Throws [ArgumentError] if dimensions disagree, bounds are empty or
/// non-finite, [tolerance] is not positive and finite, or [maxEvaluations] is
/// non-positive. Throws [IntegrateError] if [maxEvaluations] is exceeded
/// before reaching [tolerance] unless [onWarning] is provided.
double integrateN(
  double Function(Vector<double> x) function,
  Vector<double> lower,
  Vector<double> upper, {
  double tolerance = 1e-6,
  int maxEvaluations = 100000,
  void Function(IntegrateWarning type, double x)? onWarning,
}) {
  final n = lower.length;
  if (n == 0) {
    throw ArgumentError.value(
      n,
      'lower.length',
      'Bounds vectors cannot be empty',
    );
  }
  if (upper.length != n) {
    throw ArgumentError(
      'Bounds dimension mismatch: lower ($n) vs upper (${upper.length}).',
    );
  }
  if (tolerance <= 0 || !tolerance.isFinite) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite',
    );
  }
  if (maxEvaluations <= 0) {
    throw ArgumentError.value(
      maxEvaluations,
      'maxEvaluations',
      'Max evaluations must be positive',
    );
  }

  final a = List<double>.filled(n, 0.0);
  final b = List<double>.filled(n, 0.0);
  var sign = 1.0;
  for (var i = 0; i < n; i++) {
    final lo = lower.getUnchecked(i);
    final hi = upper.getUnchecked(i);
    if (!lo.isFinite || !hi.isFinite) {
      throw ArgumentError('All integration bounds must be finite.');
    }
    if (lo == hi) return 0.0;
    if (lo > hi) {
      a[i] = hi;
      b[i] = lo;
      sign = -sign;
    } else {
      a[i] = lo;
      b[i] = hi;
    }
  }

  if (n == 1) {
    final res = integrate(
      (x) => function(Vector<double>.fromList([x], type: DataType.float64)),
      a[0],
      b[0],
      tolerance: tolerance,
      onWarning: onWarning,
    );
    return sign * res;
  }

  final initCenter = List<double>.filled(n, 0.0);
  final initHalf = List<double>.filled(n, 0.0);
  for (var i = 0; i < n; i++) {
    initHalf[i] = 0.5 * (b[i] - a[i]);
    initCenter[i] = a[i] + initHalf[i];
  }

  final scratch = Vector<double>.filled(n, 0.0, type: DataType.float64);
  double evalPoint(List<double> coords) {
    for (var i = 0; i < n; i++) {
      scratch.setUnchecked(i, coords[i]);
    }
    return function(scratch);
  }

  final evaluator = n <= 10
      ? _GenzMalikEvaluator(n, evalPoint)
      : _StroudEvaluator(n, evalPoint);

  final root = evaluator.evaluate(initCenter, initHalf);
  var totalIntegral = root.estimate;
  var totalError = root.error;
  var evaluations = root.evaluations;

  final heap = _RegionMaxHeap()..push(root);

  while (totalError > tolerance * math.max(1.0, totalIntegral.abs())) {
    if (evaluations + 2 * root.evaluations > maxEvaluations) {
      final worstCoord = heap.peek().center[0];
      if (onWarning != null) {
        onWarning(IntegrateWarning.doesNotConverge, worstCoord);
        return sign * totalIntegral;
      }
      throw IntegrateError(IntegrateWarning.doesNotConverge, worstCoord);
    }

    final region = heap.pop();
    totalIntegral -= region.estimate;
    totalError -= region.error;

    final axis = region.splitAxis;
    final newHalf = region.halfWidth[axis] * 0.5;

    final leftCenter = List<double>.of(region.center);
    final rightCenter = List<double>.of(region.center);
    leftCenter[axis] -= newHalf;
    rightCenter[axis] += newHalf;

    final leftHalf = List<double>.of(region.halfWidth);
    final rightHalf = List<double>.of(region.halfWidth);
    leftHalf[axis] = newHalf;
    rightHalf[axis] = newHalf;

    final left = evaluator.evaluate(leftCenter, leftHalf);
    final right = evaluator.evaluate(rightCenter, rightHalf);
    evaluations += left.evaluations + right.evaluations;

    totalIntegral += left.estimate + right.estimate;
    totalError += left.error + right.error;
    heap.push(left);
    heap.push(right);
  }

  return sign * totalIntegral;
}

class _SubRegion {
  const new({
    required this.center,
    required this.halfWidth,
    required this.estimate,
    required this.error,
    required this.splitAxis,
    required this.evaluations,
  });

  final List<double> center;
  final List<double> halfWidth;
  final double estimate;
  final double error;
  final int splitAxis;
  final int evaluations;
}

abstract interface class _CubatureEvaluator {
  _SubRegion evaluate(List<double> center, List<double> halfWidth);
}

class _GenzMalikEvaluator implements _CubatureEvaluator {
  new(this.n, this.evalPoint)
    : lambda2 = math.sqrt(9.0 / 70.0),
      lambda4 = math.sqrt(9.0 / 10.0),
      lambda5 = math.sqrt(9.0 / 19.0),
      twoPowN = 1 << n,
      point = List<double>.filled(n, 0.0) {
    w4 = 200.0 / 19683.0;
    w2 = 980.0 / 6561.0;
    w3 = (1420.0 - 400.0 * (n - 1)) / 19683.0;
    w5 = (6859.0 / 19683.0) / twoPowN;
    w1 =
        1.0 - 2.0 * n * (w2 + w3) - 2.0 * n * (n - 1) * w4 - (6859.0 / 19683.0);

    wp4 = 25.0 / 729.0;
    wp2 = 245.0 / 486.0;
    wp3 = 55.0 / 486.0 - 2.0 * (n - 1) * wp4;
    wp1 = 1.0 - 2.0 * n * (wp2 + wp3) - 2.0 * n * (n - 1) * wp4;
  }

  final int n;
  final double Function(List<double>) evalPoint;
  final double lambda2;
  final double lambda4;
  final double lambda5;
  final int twoPowN;
  final List<double> point;

  late final double w1;
  late final double w2;
  late final double w3;
  late final double w4;
  late final double w5;

  late final double wp1;
  late final double wp2;
  late final double wp3;
  late final double wp4;

  @override
  _SubRegion evaluate(List<double> center, List<double> halfWidth) {
    var volume = 1.0;
    for (var i = 0; i < n; i++) {
      volume *= 2.0 * halfWidth[i];
      point[i] = center[i];
    }

    final f0 = evalPoint(point);
    var count = 1;

    var sum2 = 0.0;
    var sum3 = 0.0;
    var splitAxis = 0;
    var maxDif = -1.0;
    const ratioSq = 9.0 / 70.0 / (9.0 / 10.0); // (lambda2 / lambda4)^2 = 1/7

    for (var i = 0; i < n; i++) {
      final hi = halfWidth[i];
      final d2 = hi * lambda2;
      point[i] = center[i] + d2;
      final f2p = evalPoint(point);
      point[i] = center[i] - d2;
      final f2m = evalPoint(point);
      final s2 = f2p + f2m;
      sum2 += s2;

      final d4 = hi * lambda4;
      point[i] = center[i] + d4;
      final f4p = evalPoint(point);
      point[i] = center[i] - d4;
      final f4m = evalPoint(point);
      final s4 = f4p + f4m;
      sum3 += s4;
      point[i] = center[i];
      count += 4;

      final dif = ((s2 - 2.0 * f0) - ratioSq * (s4 - 2.0 * f0)).abs();
      if (dif > maxDif + 1e-14 ||
          ((dif - maxDif).abs() <= 1e-14 && hi > halfWidth[splitAxis])) {
        maxDif = dif;
        splitAxis = i;
      }
    }

    var sum4 = 0.0;
    for (var i = 0; i < n; i++) {
      final d4i = halfWidth[i] * lambda4;
      for (var j = i + 1; j < n; j++) {
        final d4j = halfWidth[j] * lambda4;
        for (final si in const [1.0, -1.0]) {
          point[i] = center[i] + si * d4i;
          for (final sj in const [1.0, -1.0]) {
            point[j] = center[j] + sj * d4j;
            sum4 += evalPoint(point);
            count++;
          }
        }
        point[j] = center[j];
      }
      point[i] = center[i];
    }

    var sum5 = 0.0;
    for (var mask = 0; mask < twoPowN; mask++) {
      for (var i = 0; i < n; i++) {
        final sgn = (mask & (1 << i)) == 0 ? 1.0 : -1.0;
        point[i] = center[i] + sgn * lambda5 * halfWidth[i];
      }
      sum5 += evalPoint(point);
      count++;
    }

    final rule7 =
        volume * (w1 * f0 + w2 * sum2 + w3 * sum3 + w4 * sum4 + w5 * sum5);
    final rule5 = volume * (wp1 * f0 + wp2 * sum2 + wp3 * sum3 + wp4 * sum4);
    final err = (rule7 - rule5).abs();
    return _SubRegion(
      center: center,
      halfWidth: halfWidth,
      estimate: rule7,
      error: err.isNaN ? double.infinity : err,
      splitAxis: splitAxis,
      evaluations: count,
    );
  }
}

class _StroudEvaluator implements _CubatureEvaluator {
  new(this.n, this.evalPoint)
    : r = math.sqrt(3.0 / 5.0),
      point = List<double>.filled(n, 0.0) {
    u2 = 25.0 / 324.0;
    u1 = 5.0 / 18.0 - 2.0 * (n - 1) * u2;
    u0 = 1.0 - 2.0 * n * u1 - 2.0 * n * (n - 1) * u2;
    up1 = 5.0 / 18.0;
    up0 = 1.0 - 2.0 * n * up1;
  }

  final int n;
  final double Function(List<double>) evalPoint;
  final double r;
  final List<double> point;
  late final double u0;
  late final double u1;
  late final double u2;
  late final double up0;
  late final double up1;

  @override
  _SubRegion evaluate(List<double> center, List<double> halfWidth) {
    var volume = 1.0;
    for (var i = 0; i < n; i++) {
      volume *= 2.0 * halfWidth[i];
      point[i] = center[i];
    }

    final f0 = evalPoint(point);
    var count = 1;
    var sum1 = 0.0;
    var splitAxis = 0;
    var maxCurv = -1.0;

    for (var i = 0; i < n; i++) {
      final d = halfWidth[i] * r;
      point[i] = center[i] + d;
      final fp = evalPoint(point);
      point[i] = center[i] - d;
      final fm = evalPoint(point);
      point[i] = center[i];
      final s = fp + fm;
      sum1 += s;
      count += 2;

      final curv = (s - 2.0 * f0).abs();
      if (curv > maxCurv + 1e-14 ||
          ((curv - maxCurv).abs() <= 1e-14 &&
              halfWidth[i] > halfWidth[splitAxis])) {
        maxCurv = curv;
        splitAxis = i;
      }
    }

    var sum2 = 0.0;
    for (var i = 0; i < n; i++) {
      final di = halfWidth[i] * r;
      for (var j = i + 1; j < n; j++) {
        final dj = halfWidth[j] * r;
        for (final si in const [1.0, -1.0]) {
          point[i] = center[i] + si * di;
          for (final sj in const [1.0, -1.0]) {
            point[j] = center[j] + sj * dj;
            sum2 += evalPoint(point);
            count++;
          }
        }
        point[j] = center[j];
      }
      point[i] = center[i];
    }

    final rule5 = volume * (u0 * f0 + u1 * sum1 + u2 * sum2);
    final rule3 = volume * (up0 * f0 + up1 * sum1);
    final err = (rule5 - rule3).abs();
    return _SubRegion(
      center: center,
      halfWidth: halfWidth,
      estimate: rule5,
      error: err.isNaN ? double.infinity : err,
      splitAxis: splitAxis,
      evaluations: count,
    );
  }
}

class _RegionMaxHeap {
  final List<_SubRegion> _items = [];

  _SubRegion peek() => _items.first;

  void push(_SubRegion item) {
    _items.add(item);
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_items[parent].error >= _items[i].error) break;
      final tmp = _items[parent];
      _items[parent] = _items[i];
      _items[i] = tmp;
      i = parent;
    }
  }

  _SubRegion pop() {
    final top = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      var i = 0;
      final len = _items.length;
      while (true) {
        final left = 2 * i + 1;
        final right = left + 1;
        var largest = i;
        if (left < len && _items[left].error > _items[largest].error) {
          largest = left;
        }
        if (right < len && _items[right].error > _items[largest].error) {
          largest = right;
        }
        if (largest == i) break;
        final tmp = _items[i];
        _items[i] = _items[largest];
        _items[largest] = tmp;
        i = largest;
      }
    }
    return top;
  }
}
