import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';

/// Sealed hierarchy representing all evaluated values in the symbolic notebook.
sealed class CalcValue {
  const new();

  /// Short string identifier for the value kind.
  String get kind;

  /// Whether this value is symbolically exact (no [RealNumber] nodes).
  bool get isExact;

  /// Canonical text representation that round-trips through the parser.
  String toCanonicalText();

  /// W3C MathML representation.
  String toMathMl({bool display = false, bool root = true});

  /// LaTeX representation.
  String toLatex();

  /// Formatted numeric approximation summary when applicable, or `null`.
  String? approxSummary({int digits = 10, bool polar = false}) => null;

  @override
  String toString() => toCanonicalText();
}

/// Scalar symbolic expression or relational equation (`Expr`).
final class ExprValue extends CalcValue {
  const new(this.expr);

  final Expr expr;

  bool get isEquation => expr is Relational;

  @override
  String get kind => isEquation ? 'equation' : 'expr';

  @override
  bool get isExact => !_containsRealNumber(expr);

  @override
  String toCanonicalText() => expr.toString();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      expr.toMathMl(display: display, root: root);

  @override
  String toLatex() => expr.toLatex();

  @override
  String? approxSummary({int digits = 10, bool polar = false}) {
    if (!isExact) return null;
    if (expr is IntegerNumber || expr is Relational) return null;
    if (expr.freeVariables.isNotEmpty) return null;
    if (expr == Constant.infinity ||
        expr == -Constant.infinity ||
        expr == Constant.undefined) {
      return null;
    }
    final approx = expr.approximate();
    if (approx == expr) return null;
    if (approx is RealNumber) {
      final v = approx.value;
      if (v.isNaN || v.isInfinite) return null;
      return formatRealDigits(v, digits);
    }
    if (approx is ComplexNumber) {
      final re = approx.real.toDouble();
      final im = approx.imaginary.toDouble();
      if (re.isNaN || im.isNaN) return null;
      if (polar && im.abs() >= 1e-12) {
        final r = math.sqrt(re * re + im * im);
        final theta = math.atan2(im, re);
        return '${formatRealDigits(r, digits)} ∠ ${formatRealDigits(theta, digits)} rad';
      }
      return _formatComplexDigits(re, im, digits);
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ExprValue && expr == other.expr);

  @override
  int get hashCode => Object.hash(ExprValue, expr);
}

/// String literal or text value.
final class StringValue extends CalcValue {
  const new(this.value);

  final String value;

  @override
  String get kind => 'string';

  @override
  bool get isExact => true;

  @override
  String toCanonicalText() => "'${value.replaceAll("'", "\\'")}'";

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      _textMathMl(value, display: display, root: root);

  @override
  String toLatex() => '\\text{${_escapeLatexText(value)}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is StringValue && value == other.value);

  @override
  int get hashCode => Object.hash(StringValue, value);
}

/// Boolean value (`true` or `false`).
final class BoolValue extends CalcValue {
  const new(this.value);

  final bool value;

  @override
  String get kind => 'bool';

  @override
  bool get isExact => true;

  @override
  String toCanonicalText() => value ? 'true' : 'false';

  @override
  String toMathMl({bool display = false, bool root = true}) => _wrapMathMl(
    '<mi>${value ? 'true' : 'false'}</mi>',
    display: display,
    root: root,
  );

  @override
  String toLatex() => '\\text{${value ? 'true' : 'false'}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is BoolValue && value == other.value);

  @override
  int get hashCode => Object.hash(BoolValue, value);
}

/// Symbolic vector value (`[e1, e2, ...]`).
final class VectorValue extends CalcValue {
  const new(this.vector);

  final Vector<Expr> vector;

  @override
  String get kind => 'vector';

  @override
  bool get isExact {
    for (var i = 0; i < vector.length; i++) {
      if (_containsRealNumber(vector.getUnchecked(i))) return false;
    }
    return true;
  }

  @override
  String toCanonicalText() =>
      '[${[for (var i = 0; i < vector.length; i++) vector.getUnchecked(i)].join(', ')}]';

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      vector.toMathMl(display: display, root: root);

  @override
  String toLatex() => vector.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VectorValue && vector == other.vector);

  @override
  int get hashCode => Object.hash(VectorValue, vector);
}

/// Symbolic matrix value (`[[a, b], [c, d]]`).
final class MatrixValue extends CalcValue {
  const new(this.matrix);

  final Matrix<Expr> matrix;

  @override
  String get kind => 'matrix';

  @override
  bool get isExact {
    for (var r = 0; r < matrix.rowCount; r++) {
      for (var c = 0; c < matrix.columnCount; c++) {
        if (_containsRealNumber(matrix.getUnchecked(r, c))) return false;
      }
    }
    return true;
  }

  @override
  String toCanonicalText() {
    final rows = [
      for (var r = 0; r < matrix.rowCount; r++)
        '[${[for (var c = 0; c < matrix.columnCount; c++) matrix.getUnchecked(r, c)].join(', ')}]',
    ];
    return '[${rows.join(', ')}]';
  }

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      matrix.toMathMl(display: display, root: root);

  @override
  String toLatex() => matrix.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MatrixValue && matrix == other.matrix);

  @override
  int get hashCode => Object.hash(MatrixValue, matrix);
}

/// Ordered list of [CalcValue] elements (e.g. equation solutions).
final class ListValue extends CalcValue {
  const new(this.elements);

  final List<CalcValue> elements;

  @override
  String get kind => 'list';

  @override
  bool get isExact => elements.every((e) => e.isExact);

  @override
  String toCanonicalText() =>
      '[${elements.map((e) => e.toCanonicalText()).join(', ')}]';

  @override
  String toMathMl({bool display = false, bool root = true}) {
    final inner = elements
        .map((e) => e.toMathMl(root: false))
        .join('<mo>,</mo>');
    return _wrapMathMl(
      '<mrow><mo>[</mo>$inner<mo>]</mo></mrow>',
      display: display,
      root: root,
    );
  }

  @override
  String toLatex() =>
      '\\left[${elements.map((e) => e.toLatex()).join(', ')}\\right]';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ListValue &&
          const ListEquality<CalcValue>().equals(elements, other.elements));

  @override
  int get hashCode => Object.hash(ListValue, Object.hashAll(elements));
}

/// Interval/range value `start..end`.
final class RangeValue extends CalcValue {
  const new(this.start, this.end);

  final Expr start;
  final Expr end;

  @override
  String get kind => 'range';

  @override
  bool get isExact => !_containsRealNumber(start) && !_containsRealNumber(end);

  /// Evaluates both endpoints to floating-point bounds, or `null` if either
  /// endpoint does not evaluate to a real number (or infinity when
  /// [allowInfinite] is `true`).
  ({double start, double end})? toNumericBounds({bool allowInfinite = false}) {
    final s = exprToDouble(start, allowInfinite: allowInfinite);
    final e = exprToDouble(end, allowInfinite: allowInfinite);
    if (s == null || e == null) return null;
    return (start: s, end: e);
  }

  @override
  String toCanonicalText() => '$start..$end';

  @override
  String toMathMl({bool display = false, bool root = true}) => _wrapMathMl(
    '<mrow>${start.toMathMl(root: false)}<mo>..</mo>${end.toMathMl(root: false)}</mrow>',
    display: display,
    root: root,
  );

  @override
  String toLatex() => '${start.toLatex()} \\mathbin{..} ${end.toLatex()}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RangeValue && start == other.start && end == other.end);

  @override
  int get hashCode => Object.hash(RangeValue, start, end);
}

/// Real-line interval solution set returned by symbolic inequality solving.
final class IntervalSetValue extends CalcValue {
  const new(this.variable, this.intervals);

  final String variable;
  final List<VariableBounds> intervals;

  @override
  String get kind => 'intervals';

  @override
  bool get isExact => intervals.every(
    (b) =>
        (b.lower == null || !_containsRealNumber(b.lower!)) &&
        (b.upper == null || !_containsRealNumber(b.upper!)),
  );

  @override
  String toCanonicalText() {
    if (intervals.isEmpty) return '∅';
    return intervals.map(_formatIntervalText).join(' or ');
  }

  @override
  String toMathMl({bool display = false, bool root = true}) {
    final String inner;
    if (intervals.isEmpty) {
      inner = '<mi>&#x2205;</mi>';
    } else if (intervals.length == 1) {
      inner = _formatIntervalMathMl(intervals.first);
    } else {
      inner =
          '<mrow>${intervals.map(_formatIntervalMathMl).join('<mo>&#x2228;</mo>')}</mrow>';
    }
    return _wrapMathMl(inner, display: display, root: root);
  }

  @override
  String toLatex() {
    if (intervals.isEmpty) return r'\emptyset';
    return intervals.map(_formatIntervalLatex).join(r' \lor ');
  }

  String _formatIntervalText(VariableBounds b) {
    final lo = b.lower;
    final hi = b.upper;
    if (lo == null && hi == null) return '$variable in (-oo, oo)';
    if (lo != null && hi != null) {
      if (lo == hi && b.lowerInclusive && b.upperInclusive) {
        return '$variable = $lo';
      }
      final leftOp = b.lowerInclusive ? '<=' : '<';
      final rightOp = b.upperInclusive ? '<=' : '<';
      return '$lo $leftOp $variable $rightOp $hi';
    }
    if (lo != null) {
      return '$variable ${b.lowerInclusive ? '>=' : '>'} $lo';
    }
    return '$variable ${b.upperInclusive ? '<=' : '<'} $hi';
  }

  String _formatIntervalMathMl(VariableBounds b) {
    final v = Variable(variable).toMathMl(root: false);
    final lo = b.lower;
    final hi = b.upper;
    if (lo == null && hi == null) {
      return '<mrow>$v<mo>&#x2208;</mo><mi>&#x211D;</mi></mrow>';
    }
    if (lo != null && hi != null) {
      if (lo == hi && b.lowerInclusive && b.upperInclusive) {
        return '<mrow>$v<mo>=</mo>${lo.toMathMl(root: false)}</mrow>';
      }
      final leftOp = b.lowerInclusive ? '&#x2264;' : '&lt;';
      final rightOp = b.upperInclusive ? '&#x2264;' : '&lt;';
      return '<mrow>${lo.toMathMl(root: false)}<mo>$leftOp</mo>$v<mo>$rightOp</mo>${hi.toMathMl(root: false)}</mrow>';
    }
    if (lo != null) {
      final op = b.lowerInclusive ? '&#x2265;' : '&gt;';
      return '<mrow>$v<mo>$op</mo>${lo.toMathMl(root: false)}</mrow>';
    }
    final op = b.upperInclusive ? '&#x2264;' : '&lt;';
    return '<mrow>$v<mo>$op</mo>${hi!.toMathMl(root: false)}</mrow>';
  }

  String _formatIntervalLatex(VariableBounds b) {
    final v = Variable(variable).toLatex();
    final lo = b.lower;
    final hi = b.upper;
    if (lo == null && hi == null) return '$v \\in \\mathbb{R}';
    if (lo != null && hi != null) {
      if (lo == hi && b.lowerInclusive && b.upperInclusive) {
        return '$v = ${lo.toLatex()}';
      }
      final leftOp = b.lowerInclusive ? r'\le' : '<';
      final rightOp = b.upperInclusive ? r'\le' : '<';
      return '${lo.toLatex()} $leftOp $v $rightOp ${hi.toLatex()}';
    }
    if (lo != null) {
      final op = b.lowerInclusive ? r'\ge' : '>';
      return '$v $op ${lo.toLatex()}';
    }
    final op = b.upperInclusive ? r'\le' : '<';
    return '$v $op ${hi!.toLatex()}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IntervalSetValue &&
          variable == other.variable &&
          const ListEquality<VariableBounds>().equals(
            intervals,
            other.intervals,
          ));

  @override
  int get hashCode =>
      Object.hash(IntervalSetValue, variable, Object.hashAll(intervals));
}

/// Lightweight compile-time range specification for parameter defaults.
final class NumericRange {
  const new(this.start, this.end);

  final double start;
  final double end;

  @override
  String toString() =>
      '${PlotValue.fmtBound(start)}..${PlotValue.fmtBound(end)}';
}

/// Truncated formal series value wrapping [PuiseuxSeries] (power, Laurent,
/// and fractional Puiseux expansions).
final class SeriesValue extends CalcValue {
  const new(this.series);

  final PuiseuxSeries series;

  Expr get exprWithOrder => series.toExpr();

  @override
  String get kind => 'series';

  @override
  bool get isExact => !_containsRealNumber(exprWithOrder);

  @override
  String toCanonicalText() => exprWithOrder.toString();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      exprWithOrder.toMathMl(display: display, root: root);

  @override
  String toLatex() => exprWithOrder.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SeriesValue && exprWithOrder == other.exprWithOrder);

  @override
  int get hashCode => Object.hash(SeriesValue, exprWithOrder);
}

/// Kind of plot represented by a [PlotValue] across worker boundaries.
enum PlotKind {
  function2d,
  parametric2d,
  complex2d,
  ode2d,
  vectorField2d,
  heatmap2d,
  scatter2d,
  stem2d,
  histogram2d,
  layered2d,
  surface3d,
  complex3d,
  vectorField3d,
}

/// Kind of composable layer inside a multi-layer 2D [PlotValue].
enum PlotLayerKind { curve, points, markers, vline, hline }

/// Serializable specification for a single composable 2D plot layer.
final class PlotLayer {
  const new({
    required this.kind,
    this.expr,
    this.distribution,
    this.distributionCurve = 'pdf',
    this.xs,
    this.ys,
    this.markerLabels,
    this.refValue,
    this.label,
    this.color,
    this.mode = 'continuous',
    this.dashed = false,
    this.fill = false,
    this.fillOpacity = 0.2,
    this.fillBaseline = 0.0,
    this.yAxis = 'left',
    this.visible = true,
    this.width = 2.0,
    this.bins,
    this.density = false,
    this.isIntegerX = false,
  });

  final PlotLayerKind kind;
  final Expr? expr;
  final DistributionValue? distribution;
  final String distributionCurve;
  final List<double>? xs;
  final List<double>? ys;
  final List<String?>? markerLabels;
  final double? refValue;
  final String? label;
  final String? color;
  final String mode;
  final bool dashed;
  final bool fill;
  final double fillOpacity;
  final double fillBaseline;
  final String yAxis;
  final bool visible;
  final double width;
  final int? bins;
  final bool density;
  final bool isIntegerX;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlotLayer &&
          kind == other.kind &&
          expr == other.expr &&
          distribution == other.distribution &&
          distributionCurve == other.distributionCurve &&
          refValue == other.refValue &&
          label == other.label &&
          color == other.color &&
          mode == other.mode &&
          dashed == other.dashed &&
          fill == other.fill &&
          fillOpacity == other.fillOpacity &&
          fillBaseline == other.fillBaseline &&
          yAxis == other.yAxis &&
          visible == other.visible &&
          width == other.width &&
          bins == other.bins &&
          density == other.density &&
          isIntegerX == other.isIntegerX &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys) &&
          const ListEquality<String?>().equals(
            markerLabels,
            other.markerLabels,
          ));

  @override
  int get hashCode => Object.hash(
    PlotLayer,
    kind,
    expr,
    distribution,
    distributionCurve,
    refValue,
    label,
    color,
    mode,
    dashed,
    fill,
    fillOpacity,
    fillBaseline,
    yAxis,
    visible,
    width,
    bins,
    density,
    isIntegerX,
    Object.hash(
      xs == null ? null : Object.hashAll(xs!),
      ys == null ? null : Object.hashAll(ys!),
      markerLabels == null ? null : Object.hashAll(markerLabels!),
    ),
  );
}

/// First-class composable plot layer value produced by `layer(...)`,
/// `markers(...)`, `vline(...)`, and `hline(...)`.
final class PlotLayerValue extends CalcValue {
  const new(this.layer);

  final PlotLayer layer;

  @override
  String get kind => 'plot_layer';

  @override
  bool get isExact => false;

  @override
  String toCanonicalText() =>
      'layer(${layer.label ?? layer.expr?.toString() ?? layer.kind.name})';

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      _textMathMl(toCanonicalText(), display: display, root: root);

  @override
  String toLatex() => '\\text{${_escapeLatexText(toCanonicalText())}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlotLayerValue && layer == other.layer);

  @override
  int get hashCode => Object.hash(PlotLayerValue, layer);
}

/// Interactive 2D, 3D, or complex domain-coloring plot value.
final class PlotValue extends CalcValue {
  const new({
    required this.expressions,
    required this.variable,
    required this.minX,
    required this.maxX,
    this.minY,
    this.maxY,
    this.minZ,
    this.maxZ,
    this.minT,
    this.maxT,
    this.odeY0,
    this.odeMethod,
    this.title,
    this.showGrid = true,
    this.showContours = true,
    this.plotKind = PlotKind.function2d,
    this.yVariable,
    this.zVariable,
    this.gridSize = 48,
    this.height,
    this.xs,
    this.ys,
    this.bins,
    this.density = false,
    this.logX = false,
    this.logY = false,
    this.yLabel,
    this.y2Label,
    this.layers = const [],
    this.distribution,
  });

  final List<Expr> expressions;
  final String variable;
  final double minX;
  final double maxX;
  final double? minY;
  final double? maxY;
  final double? minZ;
  final double? maxZ;
  final double? minT;
  final double? maxT;
  final double? odeY0;
  final String? odeMethod;
  final String? title;
  final bool showGrid;
  final bool showContours;
  final PlotKind plotKind;
  final String? yVariable;
  final String? zVariable;
  final int gridSize;
  final double? height;
  final List<double>? xs;
  final List<double>? ys;
  final int? bins;
  final bool density;
  final bool logX;
  final bool logY;
  final String? yLabel;
  final String? y2Label;
  final List<PlotLayer> layers;
  final DistributionValue? distribution;

  bool get isParametric => plotKind == PlotKind.parametric2d;
  bool get isComplex =>
      plotKind == PlotKind.complex2d || plotKind == PlotKind.complex3d;
  bool get isOde => plotKind == PlotKind.ode2d;

  bool get is3d =>
      plotKind == PlotKind.surface3d ||
      plotKind == PlotKind.complex3d ||
      plotKind == PlotKind.vectorField3d;

  @override
  String get kind => 'plot';

  @override
  bool get isExact => false;

  @override
  String toCanonicalText() {
    final y0 = minY ?? -3.0;
    final y1 = maxY ?? 3.0;
    switch (plotKind) {
      case PlotKind.complex3d when expressions.isNotEmpty:
        return 'plotcomplex3d(${expressions.first}, $variable, re: ${fmtBound(minX)}..${fmtBound(maxX)}, im: ${fmtBound(y0)}..${fmtBound(y1)})';
      case PlotKind.surface3d when distribution != null:
        return 'plot3d(${distribution!.toCanonicalText()})';
      case PlotKind.surface3d when expressions.isNotEmpty:
        return 'plot3d(${expressions.first}, $variable, ${yVariable ?? 'y'}, x: ${fmtBound(minX)}..${fmtBound(maxX)}, y: ${fmtBound(y0)}..${fmtBound(y1)})';
      case PlotKind.vectorField3d when expressions.length >= 3:
        final z0 = minZ ?? minX;
        final z1 = maxZ ?? maxX;
        return 'vectorfield3d(${expressions[0]}, ${expressions[1]}, ${expressions[2]}, $variable, ${yVariable ?? 'y'}, ${zVariable ?? 'z'}, x: ${fmtBound(minX)}..${fmtBound(maxX)}, y: ${fmtBound(y0)}..${fmtBound(y1)}, z: ${fmtBound(z0)}..${fmtBound(z1)})';
      case PlotKind.complex2d when expressions.isNotEmpty:
        return 'plotcomplex(${expressions.first}, $variable, re: ${fmtBound(minX)}..${fmtBound(maxX)}, im: ${fmtBound(y0)}..${fmtBound(y1)})';
      case PlotKind.parametric2d when expressions.length >= 2:
        final t0 = minT ?? minX;
        final t1 = maxT ?? maxX;
        return 'parametric(${expressions[0]}, ${expressions[1]}, $variable, t: ${fmtBound(t0)}..${fmtBound(t1)})';
      case PlotKind.vectorField2d when expressions.length >= 2:
        return 'vectorfield(${expressions[0]}, ${expressions[1]}, $variable, ${yVariable ?? 'y'}, x: ${fmtBound(minX)}..${fmtBound(maxX)}, y: ${fmtBound(y0)}..${fmtBound(y1)})';
      case PlotKind.heatmap2d when distribution != null:
        return 'heatmap(${distribution!.toCanonicalText()})';
      case PlotKind.heatmap2d when expressions.isNotEmpty:
        return 'heatmap(${expressions.first}, $variable, ${yVariable ?? 'y'}, x: ${fmtBound(minX)}..${fmtBound(maxX)}, y: ${fmtBound(y0)}..${fmtBound(y1)})';
      case PlotKind.layered2d:
        return 'plot([${layers.map((l) => l.label ?? l.expr?.toString() ?? l.kind.name).join(', ')}])';
      case PlotKind.scatter2d when xs != null && ys != null:
        return 'scatter([${xs!.map(fmtBound).join(', ')}], [${ys!.map(fmtBound).join(', ')}])';
      case PlotKind.stem2d when xs != null && ys != null:
        return 'scatter([${xs!.map(fmtBound).join(', ')}], [${ys!.map(fmtBound).join(', ')}])';
      case PlotKind.histogram2d when xs != null:
        return 'histogram([${xs!.map(fmtBound).join(', ')}], bins: ${bins ?? 15})';
      case PlotKind.ode2d when expressions.isNotEmpty:
        return 'ode(${expressions.first}, ${yVariable ?? 'y'}, $variable, y0: ${fmtBound(odeY0 ?? 1.0)}, t: ${fmtBound(minX)}..${fmtBound(maxX)})';
      default:
        final yArg = minY != null && maxY != null
            ? ', y: ${fmtBound(minY!)}..${fmtBound(maxY!)}'
            : '';
        if (expressions.length == 1) {
          return 'plot(${expressions.first}, $variable, x: ${fmtBound(minX)}..${fmtBound(maxX)}$yArg)';
        }
        return 'plot([${expressions.join(', ')}], $variable, x: ${fmtBound(minX)}..${fmtBound(maxX)}$yArg)';
    }
  }

  @override
  String toMathMl({bool display = false, bool root = true}) {
    final inner = expressions
        .map((e) => e.toMathMl(root: false))
        .join('<mo>,</mo><mspace width="0.4em"/>');
    return _wrapMathMl('<mrow>$inner</mrow>', display: display, root: root);
  }

  @override
  String toLatex() => expressions.map((e) => e.toLatex()).join(', ');

  static String fmtBound(double v) =>
      (v % 1 == 0 && v.abs() < 1e9) ? v.toInt().toString() : v.toString();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlotValue &&
          plotKind == other.plotKind &&
          variable == other.variable &&
          yVariable == other.yVariable &&
          zVariable == other.zVariable &&
          minX == other.minX &&
          maxX == other.maxX &&
          minY == other.minY &&
          maxY == other.maxY &&
          minZ == other.minZ &&
          maxZ == other.maxZ &&
          minT == other.minT &&
          maxT == other.maxT &&
          odeY0 == other.odeY0 &&
          odeMethod == other.odeMethod &&
          showGrid == other.showGrid &&
          showContours == other.showContours &&
          gridSize == other.gridSize &&
          title == other.title &&
          height == other.height &&
          bins == other.bins &&
          density == other.density &&
          logX == other.logX &&
          logY == other.logY &&
          yLabel == other.yLabel &&
          y2Label == other.y2Label &&
          distribution == other.distribution &&
          const ListEquality<PlotLayer>().equals(layers, other.layers) &&
          const ListEquality<Expr>().equals(expressions, other.expressions) &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys));

  @override
  int get hashCode => Object.hash(
    PlotValue,
    plotKind,
    variable,
    yVariable,
    zVariable,
    minX,
    maxX,
    minY,
    maxY,
    minZ,
    maxZ,
    minT,
    maxT,
    odeY0,
    odeMethod,
    showGrid,
    showContours,
    gridSize,
    title,
    Object.hash(
      height,
      bins,
      density,
      logX,
      logY,
      yLabel,
      y2Label,
      distribution,
      Object.hashAll(layers),
      Object.hashAll(expressions),
      xs == null ? null : Object.hashAll(xs!),
      ys == null ? null : Object.hashAll(ys!),
    ),
  );
}

/// Interactive control output binding a variable or expression in a notebook
/// cell.
sealed class ControlValue extends CalcValue {
  const new({required this.key, this.symbol, this.label});

  /// Unique key within the containing cell's control map.
  final String key;

  /// Bound variable name, if assigned via `name := ...`.
  final String? symbol;

  /// Optional human-readable label.
  final String? label;

  /// Underlying mathematical value exposed to dependents and `r[id]`.
  CalcValue get unwrapped;
}

/// Interactive numeric slider control (`slider(min..max, default: ..., step: ..., label: ...)`).
final class SliderValue extends ControlValue {
  const new({
    required super.key,
    required this.min,
    required this.max,
    required this.step,
    required this.defaultValue,
    required this.value,
    super.symbol,
    super.label,
  });

  final double min;
  final double max;
  final double step;
  final double defaultValue;
  final double value;

  @override
  String get kind => 'slider';

  @override
  bool get isExact => false;

  /// Numeric expression representation of [value] for binding into `env`.
  Expr get exprValue {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() <= 1e-12 * math.max(1.0, value.abs()) &&
        value.abs() < 1e12) {
      return IntegerNumber.of(rounded.round());
    }
    return RealNumber.fromDouble(value);
  }

  @override
  CalcValue get unwrapped => ExprValue(exprValue);

  SliderValue copyWith({
    String? key,
    String? symbol,
    String? label,
    double? value,
  }) => SliderValue(
    key: key ?? this.key,
    symbol: symbol ?? this.symbol,
    label: label ?? this.label,
    min: min,
    max: max,
    step: step,
    defaultValue: defaultValue,
    value: (value ?? this.value).clamp(min, max),
  );

  @override
  String toCanonicalText() => unwrapped.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      unwrapped.toMathMl(display: display, root: root);

  @override
  String toLatex() => unwrapped.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SliderValue &&
          key == other.key &&
          symbol == other.symbol &&
          label == other.label &&
          min == other.min &&
          max == other.max &&
          step == other.step &&
          defaultValue == other.defaultValue &&
          value == other.value);

  @override
  int get hashCode => Object.hash(
    SliderValue,
    key,
    symbol,
    label,
    min,
    max,
    step,
    defaultValue,
    value,
  );
}

/// Interactive formula/value input box (`input(defaultExpr, label: ..., simplify: true)`).
final class InputValue extends ControlValue {
  const new({
    required super.key,
    required this.defaultSource,
    required this.source,
    required this.evaluated,
    this.simplify = true,
    super.symbol,
    super.label,
  });

  final String defaultSource;
  final String source;
  final CalcValue evaluated;
  final bool simplify;

  @override
  String get kind => 'input';

  @override
  bool get isExact => evaluated.isExact;

  @override
  CalcValue get unwrapped => evaluated;

  InputValue copyWith({
    String? key,
    String? symbol,
    String? label,
    String? source,
    CalcValue? evaluated,
    bool? simplify,
  }) => InputValue(
    key: key ?? this.key,
    symbol: symbol ?? this.symbol,
    label: label ?? this.label,
    defaultSource: defaultSource,
    source: source ?? this.source,
    evaluated: evaluated ?? this.evaluated,
    simplify: simplify ?? this.simplify,
  );

  @override
  String toCanonicalText() => evaluated.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      evaluated.toMathMl(display: display, root: root);

  @override
  String toLatex() => evaluated.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InputValue &&
          key == other.key &&
          symbol == other.symbol &&
          label == other.label &&
          defaultSource == other.defaultSource &&
          source == other.source &&
          evaluated == other.evaluated &&
          simplify == other.simplify);

  @override
  int get hashCode => Object.hash(
    InputValue,
    key,
    symbol,
    label,
    defaultSource,
    source,
    evaluated,
    simplify,
  );
}

/// Interactive boolean toggle control (`toggle([default = false], label: ...)`).
final class ToggleValue extends ControlValue {
  const new({
    required super.key,
    required this.defaultValue,
    required this.value,
    super.symbol,
    super.label,
  });

  final bool defaultValue;
  final bool value;

  @override
  String get kind => 'toggle';

  @override
  bool get isExact => true;

  @override
  CalcValue get unwrapped => BoolValue(value);

  ToggleValue copyWith({
    String? key,
    String? symbol,
    String? label,
    bool? value,
  }) => ToggleValue(
    key: key ?? this.key,
    symbol: symbol ?? this.symbol,
    label: label ?? this.label,
    defaultValue: defaultValue,
    value: value ?? this.value,
  );

  @override
  String toCanonicalText() => unwrapped.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      unwrapped.toMathMl(display: display, root: root);

  @override
  String toLatex() => unwrapped.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ToggleValue &&
          key == other.key &&
          symbol == other.symbol &&
          label == other.label &&
          defaultValue == other.defaultValue &&
          value == other.value);

  @override
  int get hashCode =>
      Object.hash(ToggleValue, key, symbol, label, defaultValue, value);
}

/// Interactive dropdown or segmented selection control
/// (`select(options, default: ..., label: ..., labels: ..., groups: ..., style: ...)`).
final class SelectValue extends ControlValue {
  const new({
    required super.key,
    required this.options,
    required this.defaultIndex,
    required this.selectedIndex,
    this.labels,
    this.groups,
    this.style = 'dropdown',
    super.symbol,
    super.label,
  });

  final List<CalcValue> options;
  final int defaultIndex;
  final int selectedIndex;
  final List<String>? labels;
  final List<String>? groups;
  final String style;

  /// Human-readable display label for option at [index].
  String labelAt(int index) {
    final ls = labels;
    if (ls != null && index >= 0 && index < ls.length && ls[index].isNotEmpty) {
      return ls[index];
    }
    final opt = options[index];
    return opt is StringValue ? opt.value : opt.toCanonicalText();
  }

  @override
  String get kind => 'select';

  @override
  bool get isExact => unwrapped.isExact;

  @override
  CalcValue get unwrapped => options[selectedIndex];

  SelectValue copyWith({
    String? key,
    String? symbol,
    String? label,
    int? selectedIndex,
    List<String>? labels,
    List<String>? groups,
    String? style,
  }) => SelectValue(
    key: key ?? this.key,
    symbol: symbol ?? this.symbol,
    label: label ?? this.label,
    options: options,
    defaultIndex: defaultIndex,
    selectedIndex: (selectedIndex ?? this.selectedIndex).clamp(
      0,
      options.length - 1,
    ),
    labels: labels ?? this.labels,
    groups: groups ?? this.groups,
    style: style ?? this.style,
  );

  @override
  String toCanonicalText() => unwrapped.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      unwrapped.toMathMl(display: display, root: root);

  @override
  String toLatex() => unwrapped.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SelectValue &&
          key == other.key &&
          symbol == other.symbol &&
          label == other.label &&
          defaultIndex == other.defaultIndex &&
          selectedIndex == other.selectedIndex &&
          style == other.style &&
          const ListEquality<CalcValue>().equals(options, other.options) &&
          const ListEquality<String>().equals(labels, other.labels) &&
          const ListEquality<String>().equals(groups, other.groups));

  @override
  int get hashCode => Object.hash(
    SelectValue,
    key,
    symbol,
    label,
    defaultIndex,
    selectedIndex,
    style,
    Object.hashAll(options),
    labels == null ? null : Object.hashAll(labels!),
    groups == null ? null : Object.hashAll(groups!),
  );
}

/// Interactive action button control (`button(label, initial: ..., step: ...)`)
/// producing a reproducible integer counter that increments on each click.
final class ButtonValue extends ControlValue {
  const new({
    required super.key,
    required this.defaultValue,
    required this.value,
    this.step = 1,
    super.symbol,
    super.label,
  });

  final int defaultValue;
  final int value;
  final int step;

  @override
  String get kind => 'button';

  @override
  bool get isExact => true;

  @override
  CalcValue get unwrapped => ExprValue(IntegerNumber.of(value));

  ButtonValue copyWith({
    String? key,
    String? symbol,
    String? label,
    int? value,
  }) => ButtonValue(
    key: key ?? this.key,
    symbol: symbol ?? this.symbol,
    label: label ?? this.label,
    defaultValue: defaultValue,
    value: value ?? this.value,
    step: step,
  );

  @override
  String toCanonicalText() => unwrapped.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      unwrapped.toMathMl(display: display, root: root);

  @override
  String toLatex() => unwrapped.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ButtonValue &&
          key == other.key &&
          symbol == other.symbol &&
          label == other.label &&
          defaultValue == other.defaultValue &&
          value == other.value &&
          step == other.step);

  @override
  int get hashCode =>
      Object.hash(ButtonValue, key, symbol, label, defaultValue, value, step);
}

/// Multiple interactive controls produced by statements within a single cell.
final class ControlGroupValue extends CalcValue {
  const new(this.controls);

  final List<ControlValue> controls;

  @override
  String get kind => 'controls';

  @override
  bool get isExact => controls.every((c) => c.isExact);

  @override
  String toCanonicalText() => controls.last.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      controls.last.toMathMl(display: display, root: root);

  @override
  String toLatex() => controls.last.toLatex();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ControlGroupValue &&
          const ListEquality<ControlValue>().equals(controls, other.controls));

  @override
  int get hashCode => Object.hash(ControlGroupValue, Object.hashAll(controls));
}

/// Tabular DataFrame value wrapping [DataFrame].
final class TableValue extends CalcValue {
  const new(this.dataFrame);

  final DataFrame dataFrame;

  @override
  String get kind => 'table';

  @override
  bool get isExact => false;

  @override
  String toCanonicalText() => dataFrame.toString();

  @override
  String toMathMl({bool display = false, bool root = true}) {
    final cols = dataFrame.columns;
    final previewRows = math.min(dataFrame.rowCount, 10);
    final headerCells = [
      for (final c in cols) '<mtd><mtext>${_escapeXml(c.name)}</mtext></mtd>',
    ].join();
    final bodyRows = [
      for (var r = 0; r < previewRows; r++)
        '<mtr>${[for (final c in cols) '<mtd><mtext>${_escapeXml('${c[r] ?? 'null'}')}</mtext></mtd>'].join()}</mtr>',
    ].join();
    final table = '<mtable><mtr>$headerCells</mtr>$bodyRows</mtable>';
    return _wrapMathMl(table, display: display, root: root);
  }

  @override
  String toLatex() {
    final cols = dataFrame.columns;
    final previewRows = math.min(dataFrame.rowCount, 10);
    final align = List.filled(cols.length, 'l').join(' ');
    final header = [for (final c in cols) '\\text{${_escapeLatexText(c.name)}}']
        .join(' & ');
    final rows = [
      for (var r = 0; r < previewRows; r++)
        [
          for (final c in cols)
            '\\text{${_escapeLatexText('${c[r] ?? 'null'}')}}',
        ].join(' & '),
    ].join(' \\\\ ');
    return '\\begin{array}{$align} $header \\\\ \\hline $rows \\end{array}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TableValue) return false;
    return dataFrame.toJson(orient: JsonOrient.split) ==
        other.dataFrame.toJson(orient: JsonOrient.split);
  }

  @override
  int get hashCode =>
      Object.hash(TableValue, dataFrame.toJson(orient: JsonOrient.split));
}

/// Structural family of a probability distribution in the notebook.
enum DistributionFamily { continuous, discrete, multivariate }

/// Identifier for every probability distribution supported by the notebook.
enum DistributionKind {
  // Continuous (16)
  normal('NormalDistribution', DistributionFamily.continuous),
  uniform('UniformDistribution', DistributionFamily.continuous),
  exponential('ExponentialDistribution', DistributionFamily.continuous),
  gamma('GammaDistribution', DistributionFamily.continuous),
  inverseGamma('InverseGammaDistribution', DistributionFamily.continuous),
  beta('BetaDistribution', DistributionFamily.continuous),
  chiSquared('ChiSquaredDistribution', DistributionFamily.continuous),
  student('StudentDistribution', DistributionFamily.continuous),
  f('FDistribution', DistributionFamily.continuous),
  logNormal('LogNormalDistribution', DistributionFamily.continuous),
  weibull('WeibullDistribution', DistributionFamily.continuous),
  cauchy('CauchyDistribution', DistributionFamily.continuous),
  laplace('LaplaceDistribution', DistributionFamily.continuous),
  logistic('LogisticDistribution', DistributionFamily.continuous),
  pareto('ParetoDistribution', DistributionFamily.continuous),
  degenerate('DegenerateDistribution', DistributionFamily.continuous),
  // Discrete (9)
  bernoulli('BernoulliDistribution', DistributionFamily.discrete),
  binomial('BinomialDistribution', DistributionFamily.discrete),
  poisson('PoissonDistribution', DistributionFamily.discrete),
  geometric('GeometricDistribution', DistributionFamily.discrete),
  negativeBinomial('NegativeBinomialDistribution', DistributionFamily.discrete),
  hypergeometric('HypergeometricDistribution', DistributionFamily.discrete),
  discreteUniform('DiscreteUniformDistribution', DistributionFamily.discrete),
  categorical('CategoricalDistribution', DistributionFamily.discrete),
  rademacher('RademacherDistribution', DistributionFamily.discrete),
  // Multivariate (5)
  multivariateNormal(
    'MultivariateNormalDistribution',
    DistributionFamily.multivariate,
  ),
  multivariateStudent(
    'MultivariateStudentDistribution',
    DistributionFamily.multivariate,
  ),
  dirichlet('DirichletDistribution', DistributionFamily.multivariate),
  multinomial('MultinomialDistribution', DistributionFamily.multivariate),
  wishart('WishartDistribution', DistributionFamily.multivariate);

  new(this.displayName, this.family);

  final String displayName;
  final DistributionFamily family;

  /// Looks up a [DistributionKind] by its canonical constructor [name] (such
  /// as `'NormalDistribution'`), or returns `null`.
  static DistributionKind? byDisplayName(String name) {
    for (final kind in values) {
      if (kind.displayName == name) return kind;
    }
    return null;
  }
}

/// First-class probability distribution value (continuous, discrete, or
/// multivariate) holding symbolic or numeric constructor parameters.
final class DistributionValue extends CalcValue {
  const new(this.distribution, this.params);

  final DistributionKind distribution;
  final List<CalcValue> params;

  String get displayName => distribution.displayName;
  DistributionFamily get family => distribution.family;

  @override
  String get kind => 'distribution';

  @override
  bool get isExact => params.every((p) => p.isExact);

  @override
  String toCanonicalText() =>
      '$displayName(${params.map((p) => p.toCanonicalText()).join(', ')})';

  @override
  String toMathMl({bool display = false, bool root = true}) {
    final args = params
        .map((p) => p.toMathMl(root: false))
        .join('<mo>,</mo><mspace width="0.25em"/>');
    return _wrapMathMl(
      '<mrow><mi mathvariant="normal">${_escapeXml(displayName)}</mi><mo>(</mo>$args<mo>)</mo></mrow>',
      display: display,
      root: root,
    );
  }

  @override
  String toLatex() =>
      '\\operatorname{$displayName}\\left(${params.map((p) => p.toLatex()).join(', ')}\\right)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DistributionValue &&
          distribution == other.distribution &&
          const ListEquality<CalcValue>().equals(params, other.params));

  @override
  int get hashCode =>
      Object.hash(DistributionValue, distribution, Object.hashAll(params));
}

/// Informational text message value.
final class InfoValue extends CalcValue {
  const new(this.message, {this.title});

  final String message;
  final String? title;

  @override
  String get kind => 'info';

  @override
  bool get isExact => true;

  @override
  String toCanonicalText() => message;

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      _textMathMl(message, display: display, root: root);

  @override
  String toLatex() => '\\text{${_escapeLatexText(message)}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InfoValue && message == other.message && title == other.title);

  @override
  int get hashCode => Object.hash(InfoValue, message, title);
}

/// Structured error value with optional character offset and suggestion.
final class ErrorValue extends CalcValue {
  const new(this.message, {this.offset, this.suggestion, this.source});

  final String message;
  final int? offset;
  final String? suggestion;
  final String? source;

  @override
  String get kind => 'error';

  @override
  bool get isExact => true;

  @override
  String toCanonicalText() => message;

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      _textMathMl(message, display: display, root: root);

  @override
  String toLatex() => '\\text{${_escapeLatexText(message)}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ErrorValue &&
          message == other.message &&
          offset == other.offset &&
          suggestion == other.suggestion &&
          source == other.source);

  @override
  int get hashCode => Object.hash(ErrorValue, message, offset, suggestion);
}

/// Formats a finite double to [digits] significant digits, stripping trailing
/// zeros.
String formatRealDigits(double v, int digits) {
  if (v == 0) return '0';
  final abs = v.abs();
  if (abs >= 1e12 || abs < 1e-6) {
    return v
        .toStringAsExponential(math.max(1, digits - 1))
        .replaceFirst(RegExp(r'\.?0+(?=e)'), '');
  }
  final s = v.toStringAsPrecision(digits);
  if (s.contains('e') || s.contains('E')) return s;
  if (!s.contains('.')) return s;
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _formatComplexDigits(double re, double im, int digits) {
  if (im.abs() < 1e-12) return formatRealDigits(re, digits);
  final imStr = formatRealDigits(im.abs(), digits);
  if (re.abs() < 1e-12) {
    return im < 0 ? '-${imStr}i' : '${imStr}i';
  }
  final reStr = formatRealDigits(re, digits);
  return im < 0 ? '$reStr - ${imStr}i' : '$reStr + ${imStr}i';
}

bool _containsRealNumber(Expr expr) => expr.anyNode((n) => n is RealNumber);

/// Evaluates [expr] to a real `double`, or returns `null` if it does not
/// approximate to a finite real number (or infinity when [allowInfinite] is
/// `true`).
double? exprToDouble(Expr expr, {bool allowInfinite = false}) {
  if (expr == Constant.infinity) {
    return allowInfinite ? double.infinity : null;
  }
  if (expr == -Constant.infinity) {
    return allowInfinite ? double.negativeInfinity : null;
  }
  final approx = expr.approximate();
  if (approx == Constant.infinity) {
    return allowInfinite ? double.infinity : null;
  }
  if (approx == -Constant.infinity) {
    return allowInfinite ? double.negativeInfinity : null;
  }
  return switch (approx) {
    RealNumber(:final value) =>
      value.isFinite || (allowInfinite && value.isInfinite) ? value : null,
    IntegerNumber(:final value) => value.toDouble(),
    FractionNumber(:final numerator, :final denominator) =>
      numerator.toDouble() / denominator.toDouble(),
    _ => null,
  };
}

/// Extracts the scalar [Expr] sequence from a [VectorValue] or [ListValue],
/// throwing [ArgumentError] if [value] is another kind or contains non-scalar
/// entries.
List<Expr> valueToExprList(CalcValue value) => switch (value) {
  VectorValue(:final vector) => [
    for (var i = 0; i < vector.length; i++) vector.getUnchecked(i),
  ],
  ListValue(:final elements) => [
    for (final el in elements)
      if (el case ExprValue(:final expr))
        expr
      else
        throw ArgumentError('Expected numeric expression, got ${el.kind}.'),
  ],
  _ => throw ArgumentError('Expected vector or list, got ${value.kind}.'),
};

/// Converts a [VectorValue] or [ListValue] of real scalar expressions into a
/// `List<double>`, throwing [ArgumentError] on non-numeric entries.
List<double> valueToDoubleList(CalcValue value) => [
  for (final e in valueToExprList(value))
    exprToDouble(e) ?? (throw ArgumentError('Expected real number, got $e.')),
];

/// Renders [value] to MathML with display truncation for large vectors,
/// matrices, and lists to avoid building huge DOM trees.
({String mathMl, String? meta}) formatDisplayMathMl(
  CalcValue value, {
  bool display = true,
  int maxVectorLength = 20,
  int maxMatrixDim = 10,
}) {
  if (value case VectorValue(:final vector)
      when vector.length > maxVectorLength) {
    const head = 6;
    const tail = 3;
    final parts = <String>[
      for (var i = 0; i < head; i++)
        vector.getUnchecked(i).toMathMl(root: false),
      '<mo>&#x2026;</mo>',
      for (var i = vector.length - tail; i < vector.length; i++)
        vector.getUnchecked(i).toMathMl(root: false),
    ];
    final inner =
        '<mrow><mo>[</mo>${parts.join('<mo>,</mo>')}<mo>]</mo></mrow>';
    return (
      mathMl: _wrapMathMl(inner, display: display, root: true),
      meta: 'Vector · ${vector.length} elements',
    );
  }
  if (value case ListValue(:final elements)
      when elements.length > maxVectorLength) {
    const head = 6;
    const tail = 3;
    final parts = <String>[
      for (var i = 0; i < head; i++) elements[i].toMathMl(root: false),
      '<mo>&#x2026;</mo>',
      for (var i = elements.length - tail; i < elements.length; i++)
        elements[i].toMathMl(root: false),
    ];
    final inner =
        '<mrow><mo>[</mo>${parts.join('<mo>,</mo>')}<mo>]</mo></mrow>';
    return (
      mathMl: _wrapMathMl(inner, display: display, root: true),
      meta: 'List · ${elements.length} items',
    );
  }
  if (value case MatrixValue(:final matrix)
      when matrix.rowCount > maxMatrixDim ||
          matrix.columnCount > maxMatrixDim) {
    const head = 4;
    const tail = 2;
    final truncRows = matrix.rowCount > maxMatrixDim;
    final truncCols = matrix.columnCount > maxMatrixDim;
    final rowIndices = truncRows
        ? <int?>[
            for (var r = 0; r < head; r++) r,
            null,
            for (var r = matrix.rowCount - tail; r < matrix.rowCount; r++) r,
          ]
        : <int?>[for (var r = 0; r < matrix.rowCount; r++) r];
    final colIndices = truncCols
        ? <int?>[
            for (var c = 0; c < head; c++) c,
            null,
            for (var c = matrix.columnCount - tail; c < matrix.columnCount; c++)
              c,
          ]
        : <int?>[for (var c = 0; c < matrix.columnCount; c++) c];
    final rowsHtml = <String>[];
    for (final r in rowIndices) {
      final cellsHtml = <String>[];
      for (final c in colIndices) {
        if (r == null && c == null) {
          cellsHtml.add('<mtd><mo>&#x22F1;</mo></mtd>');
        } else if (r == null) {
          cellsHtml.add('<mtd><mo>&#x22EE;</mo></mtd>');
        } else if (c == null) {
          cellsHtml.add('<mtd><mo>&#x22EF;</mo></mtd>');
        } else {
          cellsHtml.add(
            '<mtd>${matrix.getUnchecked(r, c).toMathMl(root: false)}</mtd>',
          );
        }
      }
      rowsHtml.add('<mtr>${cellsHtml.join()}</mtr>');
    }
    final inner =
        '<mrow><mo>[</mo><mtable>${rowsHtml.join()}</mtable><mo>]</mo></mrow>';
    return (
      mathMl: _wrapMathMl(inner, display: display, root: true),
      meta: 'Matrix · ${matrix.rowCount} × ${matrix.columnCount}',
    );
  }
  return (mathMl: value.toMathMl(display: display), meta: null);
}

String _wrapMathMl(String inner, {required bool display, required bool root}) {
  if (!root) return inner;
  final attr = display ? ' display="block"' : '';
  return '<math$attr>$inner</math>';
}

String _textMathMl(String text, {required bool display, required bool root}) =>
    _wrapMathMl(
      '<mtext>${_escapeXml(text)}</mtext>',
      display: display,
      root: root,
    );

String _escapeXml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _escapeLatexText(String text) => text
    .replaceAll(r'\', r'\textbackslash{}')
    .replaceAll('{', r'\{')
    .replaceAll('}', r'\}')
    .replaceAll('_', r'\_')
    .replaceAll('%', r'\%')
    .replaceAll('&', r'\&');
