import 'dart:math' as math;

/// Method used for numerical quadrature.
enum IntegrationMethod {
  /// Adaptive Gauss-Kronrod 15-point rule (GK15).
  gaussKronrod,

  /// Adaptive Simpson's 3-point parabolic rule.
  simpson,
}

/// Integration warnings triggered for poorly behaving functions or recursion
/// limits.
enum IntegrationWarning {
  /// Quadrature failed to converge to the requested tolerance within max depth.
  doesNotConverge,

  /// Quadrature reached maximum recursion depth.
  depthTooShallow,
}

/// Error thrown when numerical integration fails to converge and no warning
/// callback handles it.
final class IntegrationError extends Error {
  /// Creates an [IntegrationError].
  new(this.type, this.x);

  /// The integration warning thrown.
  final IntegrationWarning type;

  /// The approximate position of the integration warning.
  final double x;

  @override
  String toString() => 'IntegrationError: $type near x = $x';
}

/// Computes the definite or improper integral ∫_a^b f(x) dx using the
/// specified quadrature [method].
///
/// Conceptually, calculating an integral evaluates the total accumulated area
/// underneath a curve between two boundary points `x = a` and `x = b`.
/// Formally, it recursively subdivides intervals using the selected [method]
/// ([IntegrationMethod.gaussKronrod] by default, or
/// [IntegrationMethod.simpson]).
///
/// Supports:
/// - Infinite and semi-infinite integration domains (`[-∞, +∞]`, `[-∞, b]`,
///   `[a, +∞)`) via reciprocal coordinate transformations (`t ∈ (0, 1]`).
/// - Known poles and non-differentiable singularities via interval partitioning
///   ([poles]).
/// - Convergence error diagnostics and handling via [IntegrationWarning],
///   [IntegrationError], and [onWarning].
///
/// ```dart
/// final area = integrate((x) => x * x, 0.0, 3.0); // 9.0
/// final improper =
///     integrate((x) => math.exp(-x), 0.0, double.infinity); // 1.0
/// ```
double integrate(
  double Function(double) function,
  double a,
  double b, {
  IntegrationMethod method = IntegrationMethod.gaussKronrod,
  double tolerance = 1e-9,
  int maxDepth = 25,
  Iterable<double> poles = const [],
  void Function(IntegrationWarning type, double x)? onWarning,
}) {
  if (a.isNaN) {
    throw ArgumentError.value(a, 'a', 'Invalid lower bound');
  }
  if (b.isNaN) {
    throw ArgumentError.value(b, 'b', 'Invalid upper bound');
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
  if (a == b) return 0.0;
  if (a > b) {
    return -integrate(
      function,
      b,
      a,
      method: method,
      tolerance: tolerance,
      maxDepth: maxDepth,
      poles: poles,
      onWarning: onWarning,
    );
  }

  // Split off infinite bounds before processing interior poles on finite intervals
  if (a == double.negativeInfinity || b == double.infinity) {
    if (poles.isNotEmpty) {
      final finitePoles =
          poles.where((p) => p.isFinite && p >= a && p <= b).toList()..sort();
      if (finitePoles.isNotEmpty) {
        final pMin = finitePoles.first;
        final pMax = finitePoles.last;
        final leftBound = a == double.negativeInfinity
            ? math.min(b, pMin - 1.0)
            : a;
        final rightBound = b == double.infinity ? math.max(a, pMax + 1.0) : b;
        var sum = 0.0;
        if (a == double.negativeInfinity) {
          sum += integrate(
            function,
            a,
            leftBound,
            method: method,
            tolerance: tolerance * 0.33,
            maxDepth: maxDepth,
            onWarning: onWarning,
          );
        }
        sum += integrate(
          function,
          leftBound,
          rightBound,
          method: method,
          tolerance: tolerance * 0.34,
          maxDepth: maxDepth,
          poles: finitePoles,
          onWarning: onWarning,
        );
        if (b == double.infinity) {
          sum += integrate(
            function,
            rightBound,
            b,
            method: method,
            tolerance: tolerance * 0.33,
            maxDepth: maxDepth,
            onWarning: onWarning,
          );
        }
        return sum;
      }
    }
  }

  // Handle interior poles by interval decomposition
  if (poles.isNotEmpty) {
    return _integratePoles(
      function,
      a,
      b,
      method: method,
      tolerance: tolerance,
      maxDepth: maxDepth,
      poles: poles,
      onWarning: onWarning,
    );
  }

  // Handle infinite bounds
  if (a == double.negativeInfinity && b == double.infinity) {
    return integrate(
          function,
          a,
          0.0,
          method: method,
          tolerance: tolerance * 0.5,
          maxDepth: maxDepth,
          onWarning: onWarning,
        ) +
        integrate(
          function,
          0.0,
          b,
          method: method,
          tolerance: tolerance * 0.5,
          maxDepth: maxDepth,
          onWarning: onWarning,
        );
  } else if (a == double.negativeInfinity) {
    return integrate(
      (t) {
        if (t <= 0.0) return 0.0;
        final t2 = t * t;
        final fx = function(b - (1.0 - t2) / t2);
        if (fx == 0.0) return 0.0;
        final res = 2.0 * fx / (t2 * t);
        return res.isNaN && t < 1e-6 ? 0.0 : res;
      },
      0.0,
      1.0,
      method: method,
      tolerance: tolerance,
      maxDepth: maxDepth,
      onWarning: onWarning,
    );
  } else if (b == double.infinity) {
    return integrate(
      (t) {
        if (t <= 0.0) return 0.0;
        final t2 = t * t;
        final fx = function(a + (1.0 - t2) / t2);
        if (fx == 0.0) return 0.0;
        final res = 2.0 * fx / (t2 * t);
        return res.isNaN && t < 1e-6 ? 0.0 : res;
      },
      0.0,
      1.0,
      method: method,
      tolerance: tolerance,
      maxDepth: maxDepth,
      onWarning: onWarning,
    );
  }

  switch (method) {
    case IntegrationMethod.gaussKronrod:
      return _gaussKronrodStep(function, a, b, tolerance, maxDepth, onWarning);
    case IntegrationMethod.simpson:
      final mid = 0.5 * a + 0.5 * b;
      final fa = function(a);
      final fb = function(b);
      final fMid = function(mid);
      final whole = (b - a) * (fa + 4.0 * fMid + fb) / 6.0;
      return _adaptiveSimpsonStep(
        function,
        a,
        b,
        fa,
        fb,
        fMid,
        whole,
        tolerance,
        maxDepth,
        onWarning,
      );
  }
}

double _integratePoles(
  double Function(double) function,
  double a,
  double b, {
  required IntegrationMethod method,
  required double tolerance,
  required int maxDepth,
  required Iterable<double> poles,
  required void Function(IntegrationWarning type, double x)? onWarning,
}) {
  final normalized = poles.where((p) => p >= a && p <= b).toSet().toList()
    ..sort();
  if (normalized.isEmpty) {
    return integrate(
      function,
      a,
      b,
      method: method,
      tolerance: tolerance,
      maxDepth: maxDepth,
      poles: const [],
      onWarning: onWarning,
    );
  }

  // Filter and merge close poles (< 1e-6)
  final mergedPoles = <double>[normalized.first];
  for (var i = 1; i < normalized.length; i++) {
    if ((normalized[i] - mergedPoles.last).abs() >= 1e-6) {
      mergedPoles.add(normalized[i]);
    }
  }

  // Partition [a, b] into segments with endpoints in sortedPts
  final sortedPts = <double>{a, ...mergedPoles, b}.toList()..sort();
  final poleSet = mergedPoles.toSet();
  final subTol = tolerance / (sortedPts.length - 1);

  double integrateSubinterval(double u, double v, double tol) {
    if ((v - u).abs() <= 1e-15) return 0.0;
    final uIsPole = poleSet.any((p) => (p - u).abs() < 1e-9);
    final vIsPole = poleSet.any((p) => (p - v).abs() < 1e-9);

    if (uIsPole && vIsPole) {
      final m = 0.5 * u + 0.5 * v;
      return integrateSubinterval(u, m, 0.5 * tol) +
          integrateSubinterval(m, v, 0.5 * tol);
    }

    if (uIsPole) {
      return _integrateEndpointPole(
        function,
        pole: u,
        otherEnd: v,
        sign: 1.0,
        method: method,
        tolerance: tol,
        maxDepth: maxDepth,
        onWarning: onWarning,
      );
    }

    if (vIsPole) {
      return _integrateEndpointPole(
        function,
        pole: v,
        otherEnd: u,
        sign: -1.0,
        method: method,
        tolerance: tol,
        maxDepth: maxDepth,
        onWarning: onWarning,
      );
    }

    // coverage:ignore-start
    return integrate(
      function,
      u,
      v,
      method: method,
      tolerance: tol,
      maxDepth: maxDepth,
      poles: const [],
      onWarning: onWarning,
    );
    // coverage:ignore-end
  }

  var total = 0.0;
  for (var i = 0; i < sortedPts.length - 1; i++) {
    total += integrateSubinterval(sortedPts[i], sortedPts[i + 1], subTol);
  }
  return total;
}

double _integrateEndpointPole(
  double Function(double) function, {
  required double pole,
  required double otherEnd,
  required double sign,
  required IntegrationMethod method,
  required double tolerance,
  required int maxDepth,
  required void Function(IntegrationWarning type, double x)? onWarning,
}) {
  final length = (otherEnd - pole).abs();
  final limit = math.sqrt(length);
  final minOffset = math.sqrt(
    16.0 * 2.220446049250313e-16 * math.max(1.0, pole.abs()),
  );
  final delta = math.min(0.5 * limit, math.max(1e-7, minOffset));

  double evalTransformed(double t) {
    final tEff = t == 0.0 ? delta : t;
    final x = pole + sign * tEff * tEff;
    if (x == pole) return double.nan;
    try {
      final fx = function(x);
      if (!fx.isFinite) return double.nan;
      final res = 2.0 * tEff * fx;
      return res.isFinite ? res : double.nan;
    } on ArgumentError {
      return double.nan;
    }
  }

  return integrate(
    evalTransformed,
    0.0,
    limit,
    method: method,
    tolerance: tolerance,
    maxDepth: maxDepth,
    poles: const [],
    onWarning: onWarning,
  );
}

double _adaptiveSimpsonStep(
  double Function(double) fn,
  double a,
  double b,
  double fa,
  double fb,
  double fMid,
  double whole,
  double tol,
  int depth,
  void Function(IntegrationWarning type, double x)? onWarning,
) {
  final mid = 0.5 * a + 0.5 * b;
  final leftMid = 0.5 * a + 0.5 * mid;
  final rightMid = 0.5 * mid + 0.5 * b;
  final fd = fn(leftMid);
  final fe = fn(rightMid);

  final left = (mid - a) * (fa + 4.0 * fd + fMid) / 6.0;
  final right = (b - mid) * (fMid + 4.0 * fe + fb) / 6.0;
  final sum = left + right;
  final delta = sum - whole;

  if (sum.isNaN || delta.isNaN || sum.isInfinite || delta.isInfinite) {
    if (onWarning != null) {
      onWarning(IntegrationWarning.doesNotConverge, mid);
    } else {
      throw IntegrationError(IntegrationWarning.doesNotConverge, mid);
    }
    return sum;
  }

  final threshold = math.max(
    15.0 * tol,
    64.0 * 2.220446049250313e-16 * sum.abs(),
  );
  if (delta.abs() <= threshold) {
    return sum + delta / 15.0;
  }

  if (depth <= 0) {
    if (onWarning != null) {
      onWarning(IntegrationWarning.depthTooShallow, mid);
    } else {
      throw IntegrationError(IntegrationWarning.depthTooShallow, mid);
    }
    return sum + delta / 15.0;
  }

  return _adaptiveSimpsonStep(
        fn,
        a,
        mid,
        fa,
        fMid,
        fd,
        left,
        tol * 0.5,
        depth - 1,
        onWarning,
      ) +
      _adaptiveSimpsonStep(
        fn,
        mid,
        b,
        fMid,
        fb,
        fe,
        right,
        tol * 0.5,
        depth - 1,
        onWarning,
      );
}

// Gauss-Kronrod 15-point rule abscissae and weights on [-1, 1]
const _gk15Nodes = [
  0.0,
  0.2077849550078985,
  0.4058451513773972,
  0.5860872354676911,
  0.7415311855993944,
  0.8648644233597691,
  0.9491079123427585,
  0.9914553711208126,
];

const _gk15WeightsKronrod = [
  0.2094821410847278,
  0.2044329400752989,
  0.1903505780647854,
  0.1690047266392680,
  0.1406532597155259,
  0.1047900103222502,
  0.0630920926299786,
  0.0229353220105292,
];

// 7-point Gauss weights (corresponding to indices 1, 3, 5, 7 of positive nodes)
const _gk7WeightsGauss = [
  0.4179591836734694, // node at 0.0
  0.3818300505051189, // node at 0.4058451513773972 (index 2)
  0.2797053914892767, // node at 0.7415311855993944 (index 4)
  0.1294849661688697, // node at 0.9491079123427585 (index 6)
];

double _gaussKronrodStep(
  double Function(double) fn,
  double a,
  double b,
  double tol,
  int depth,
  void Function(IntegrationWarning type, double x)? onWarning,
) {
  final center = 0.5 * a + 0.5 * b;
  final halfWidth = 0.5 * b - 0.5 * a;

  final fCenter = fn(center);
  var kronrodSum = _gk15WeightsKronrod[0] * fCenter;
  var gaussSum = _gk7WeightsGauss[0] * fCenter;

  for (var i = 1; i < 8; i++) {
    final xNode = halfWidth * _gk15Nodes[i];
    final f1 = fn(center - xNode);
    final f2 = fn(center + xNode);
    final fSum = f1 + f2;

    kronrodSum += _gk15WeightsKronrod[i] * fSum;

    if (i == 2) {
      gaussSum += _gk7WeightsGauss[1] * fSum;
    } else if (i == 4) {
      gaussSum += _gk7WeightsGauss[2] * fSum;
    } else if (i == 6) {
      gaussSum += _gk7WeightsGauss[3] * fSum;
    }
  }

  final kronrodResult = halfWidth * kronrodSum;
  final gaussResult = halfWidth * gaussSum;
  final error = (kronrodResult - gaussResult).abs();

  if (error.isNaN ||
      kronrodResult.isNaN ||
      error.isInfinite ||
      kronrodResult.isInfinite) {
    if (onWarning != null) {
      onWarning(IntegrationWarning.doesNotConverge, center);
    } else {
      throw IntegrationError(IntegrationWarning.doesNotConverge, center);
    }
    return kronrodResult;
  }

  final threshold = math.max(
    tol,
    64.0 * 2.220446049250313e-16 * kronrodResult.abs(),
  );
  if (error <= threshold) {
    return kronrodResult;
  }

  if (depth <= 0) {
    if (onWarning != null) {
      onWarning(IntegrationWarning.depthTooShallow, center);
    } else {
      throw IntegrationError(IntegrationWarning.depthTooShallow, center);
    }
    return kronrodResult;
  }

  return _gaussKronrodStep(fn, a, center, tol * 0.5, depth - 1, onWarning) +
      _gaussKronrodStep(fn, center, b, tol * 0.5, depth - 1, onWarning);
}
