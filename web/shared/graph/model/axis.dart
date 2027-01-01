import 'dart:math' as math;

/// Which vertical axis a 2D dataset is plotted against.
enum YAxisSide { left, right }

/// Coordinate scaling applied to an axis.
enum AxisScale { linear, log10 }

/// Configuration for a single coordinate axis.
class AxisConfig {
  /// Creates an axis configuration.
  const new({
    this.label = '',
    this.scale = AxisScale.linear,
    this.min,
    this.max,
    this.isInteger = false,
  });

  /// Human-readable axis label.
  final String label;

  /// Linear or base-10 logarithmic scaling.
  final AxisScale scale;

  /// Optional explicit lower bound.
  final double? min;

  /// Optional explicit upper bound.
  final double? max;

  /// Whether ticks should snap to integer values.
  final bool isInteger;
}

/// Rectangular 2D data bounds with optional secondary Y axis bounds.
class Bounds2D {
  /// Creates 2D bounds.
  const new({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    this.y2Min,
    this.y2Max,
  });

  /// Combines multiple bounds into their minimal enclosing bounding box.
  static Bounds2D? union(Iterable<Bounds2D?> bounds) {
    var hasAny = false;
    var xMin = double.infinity;
    var xMax = double.negativeInfinity;
    var yMin = double.infinity;
    var yMax = double.negativeInfinity;
    var hasY2 = false;
    var y2Min = double.infinity;
    var y2Max = double.negativeInfinity;

    for (final b in bounds) {
      if (b == null || !b.isValid) continue;
      hasAny = true;
      if (b.xMin < xMin) xMin = b.xMin;
      if (b.xMax > xMax) xMax = b.xMax;
      if (b.yMin < yMin) yMin = b.yMin;
      if (b.yMax > yMax) yMax = b.yMax;
      final b2Min = b.y2Min;
      final b2Max = b.y2Max;
      if (b2Min != null && b2Max != null && b2Min.isFinite && b2Max.isFinite) {
        hasY2 = true;
        if (b2Min < y2Min) y2Min = b2Min;
        if (b2Max > y2Max) y2Max = b2Max;
      }
    }

    if (!hasAny) return null;
    return Bounds2D(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
      y2Min: hasY2 ? y2Min : null,
      y2Max: hasY2 ? y2Max : null,
    );
  }

  /// Minimum X coordinate.
  final double xMin;

  /// Maximum X coordinate.
  final double xMax;

  /// Minimum primary Y coordinate.
  final double yMin;

  /// Maximum primary Y coordinate.
  final double yMax;

  /// Optional minimum secondary Y coordinate.
  final double? y2Min;

  /// Optional maximum secondary Y coordinate.
  final double? y2Max;

  /// Horizontal span.
  double get xSpan => xMax - xMin;

  /// Primary vertical span.
  double get ySpan => yMax - yMin;

  /// Secondary vertical span, if both secondary bounds are set.
  double? get y2Span {
    final min2 = y2Min;
    final max2 = y2Max;
    if (min2 == null || max2 == null) return null;
    return max2 - min2;
  }

  /// Whether primary bounds are finite and have positive span.
  bool get isValid =>
      xMin.isFinite &&
      xMax.isFinite &&
      yMin.isFinite &&
      yMax.isFinite &&
      xMax > xMin &&
      yMax > yMin;

  /// Returns a copy with selectively replaced fields.
  Bounds2D copyWith({
    double? xMin,
    double? xMax,
    double? yMin,
    double? yMax,
    double? y2Min,
    double? y2Max,
  }) => Bounds2D(
    xMin: xMin ?? this.xMin,
    xMax: xMax ?? this.xMax,
    yMin: yMin ?? this.yMin,
    yMax: yMax ?? this.yMax,
    y2Min: y2Min ?? this.y2Min,
    y2Max: y2Max ?? this.y2Max,
  );
}

/// Box 3D data bounds.
class Bounds3D {
  /// Creates 3D bounds.
  const new({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.zMin,
    required this.zMax,
  });

  /// Creates padded [Bounds3D] from raw finite min/max extents, expanding any
  /// degenerate zero-span axis by `±0.5`.
  static Bounds3D padded({
    required double xMin,
    required double xMax,
    required double yMin,
    required double yMax,
    required double zMin,
    required double zMax,
  }) => Bounds3D(
    xMin: xMin == xMax ? xMin - 0.5 : xMin,
    xMax: xMin == xMax ? xMax + 0.5 : xMax,
    yMin: yMin == yMax ? yMin - 0.5 : yMin,
    yMax: yMin == yMax ? yMax + 0.5 : yMax,
    zMin: zMin == zMax ? zMin - 0.5 : zMin,
    zMax: zMin == zMax ? zMax + 0.5 : zMax,
  );

  /// Combines multiple 3D bounds into their minimal enclosing bounding box.
  static Bounds3D? union(Iterable<Bounds3D?> bounds) {
    var hasAny = false;
    var xMin = double.infinity;
    var xMax = double.negativeInfinity;
    var yMin = double.infinity;
    var yMax = double.negativeInfinity;
    var zMin = double.infinity;
    var zMax = double.negativeInfinity;

    for (final b in bounds) {
      if (b == null || !b.isValid) continue;
      hasAny = true;
      if (b.xMin < xMin) xMin = b.xMin;
      if (b.xMax > xMax) xMax = b.xMax;
      if (b.yMin < yMin) yMin = b.yMin;
      if (b.yMax > yMax) yMax = b.yMax;
      if (b.zMin < zMin) zMin = b.zMin;
      if (b.zMax > zMax) zMax = b.zMax;
    }

    if (!hasAny) return null;
    return Bounds3D(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
      zMin: zMin,
      zMax: zMax,
    );
  }

  /// Minimum X coordinate.
  final double xMin;

  /// Maximum X coordinate.
  final double xMax;

  /// Minimum Y coordinate.
  final double yMin;

  /// Maximum Y coordinate.
  final double yMax;

  /// Minimum Z coordinate.
  final double zMin;

  /// Maximum Z coordinate.
  final double zMax;

  /// X span.
  double get xSpan => xMax - xMin;

  /// Y span.
  double get ySpan => yMax - yMin;

  /// Z span.
  double get zSpan => zMax - zMin;

  /// Whether all bounds are finite and have positive span.
  bool get isValid =>
      xMin.isFinite &&
      xMax.isFinite &&
      yMin.isFinite &&
      yMax.isFinite &&
      zMin.isFinite &&
      zMax.isFinite &&
      xMax > xMin &&
      yMax > yMin &&
      zMax > zMin;

  /// Returns a copy with selectively replaced fields.
  Bounds3D copyWith({
    double? xMin,
    double? xMax,
    double? yMin,
    double? yMax,
    double? zMin,
    double? zMax,
  }) => Bounds3D(
    xMin: xMin ?? this.xMin,
    xMax: xMax ?? this.xMax,
    yMin: yMin ?? this.yMin,
    yMax: yMax ?? this.yMax,
    zMin: zMin ?? this.zMin,
    zMax: zMax ?? this.zMax,
  );
}

/// Computes a human-friendly "nice" 1-2-5 step size for spanning [span] in
/// roughly [targetCount] subdivisions.
double computeNiceStep(double span, int targetCount, {bool isInteger = false}) {
  final absSpan = span.abs();
  if (!absSpan.isFinite || absSpan == 0.0) return isInteger ? 1.0 : 0.01;
  final rawStep = absSpan / math.max(1, targetCount);
  final mag = math
      .pow(10.0, (math.log(rawStep) / math.ln10).floor())
      .toDouble();
  final norm = rawStep / mag;
  final niceNorm = norm <= 1.5
      ? 1.0
      : norm <= 3.0
      ? 2.0
      : norm <= 7.0
      ? 5.0
      : 10.0;
  var step = niceNorm * mag;
  if (isInteger && step < 1.0) step = 1.0;
  return step;
}

/// Computes nice tick positions across `[minVal, maxVal]` for linear or base-10
/// logarithmic axes.
List<double> computeNiceTicks(
  double minVal,
  double maxVal,
  int targetCount, {
  bool isInteger = false,
  AxisScale scale = AxisScale.linear,
  int maxTicks = 32,
  bool includeLogSubticks = true,
}) {
  if (!minVal.isFinite || !maxVal.isFinite || maxVal <= minVal) {
    return const <double>[];
  }
  if (scale == AxisScale.log10) {
    if (!includeLogSubticks) {
      if (minVal <= 0) return const <double>[];
      final eMin = ((math.log(minVal) / math.ln10) - 1e-12).ceil();
      final eMax = ((math.log(maxVal) / math.ln10) + 1e-12).floor();
      if (eMax < eMin) return const <double>[];
      final count = eMax - eMin + 1;
      final step = count > maxTicks
          ? ((eMax - eMin) / math.max(1, maxTicks - 1)).ceil()
          : 1;
      return [
        for (var e = eMin; e <= eMax; e += step) math.pow(10.0, e).toDouble(),
      ];
    }
    final safeMax = maxVal > 0 ? maxVal : 10.0;
    final safeMin = minVal > 0 ? minVal : math.max(1e-6, safeMax * 1e-6);
    final lo = math.log(safeMin) / math.ln10;
    final hi = math.log(safeMax) / math.ln10;
    final (uMin, uMax) = hi > lo ? (lo, hi) : (lo - 0.5, lo + 0.5);
    final eMin = uMin.floor();
    final eMax = uMax.ceil();
    final decades = eMax - eMin;
    final step = decades > 10 ? (decades / 6).ceil() : 1;
    final ticks = <double>[];
    for (var e = eMin; e <= eMax; e += step) {
      final base = math.pow(10.0, e).toDouble();
      if (base >= minVal * (1 - 1e-9) && base <= maxVal * (1 + 1e-9)) {
        ticks.add(base);
      }
      if (decades < 3) {
        for (final mult in const [2.0, 5.0]) {
          final v = mult * base;
          if (v >= minVal * (1 - 1e-9) && v <= maxVal * (1 + 1e-9)) {
            ticks.add(v);
          }
        }
      }
      if (ticks.length > maxTicks) break;
    }
    ticks.sort();
    return ticks;
  }
  final span = maxVal - minVal;
  if (!span.isFinite) return const <double>[];
  final step = computeNiceStep(span, targetCount, isInteger: isInteger);
  final startRatio = minVal / step;
  if (!startRatio.isFinite) return const <double>[];
  final start = startRatio.ceil() * step;
  final ticks = <double>[];
  for (var v = start; v <= maxVal + step * 1e-6; v += step) {
    ticks.add(v.abs() < step * 1e-9 ? 0.0 : v);
    if (ticks.length > maxTicks) break;
  }
  return ticks;
}
