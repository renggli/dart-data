import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';

/// Sealed hierarchy representing all evaluated values in Nabla.
sealed class NablaValue {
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
  String? approximateSummary({int digits = 10, bool polar = false}) => null;

  @override
  String toString() => toCanonicalText();
}

/// Scalar symbolic expression or relational equation (`Expr`).
final class ExprValue extends NablaValue {
  const new(this.expr);

  final Expr expr;

  /// Whether this expression is a relational equation or inequality.
  bool get isEquation => expr is Relational;

  @override
  String get kind => isEquation ? 'equation' : 'expr';

  @override
  bool get isExact => !expr.hasReal;

  @override
  String toCanonicalText() => expr.toString();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      expr.toMathMl(display: display, root: root);

  @override
  String toLatex() => expr.toLatex();

  @override
  String? approximateSummary({int digits = 10, bool polar = false}) {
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
final class StringValue extends NablaValue {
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
  String toLatex() => '\\text{${escapeLatexText(value)}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is StringValue && value == other.value);

  @override
  int get hashCode => Object.hash(StringValue, value);
}

/// Boolean value (`true` or `false`).
final class BoolValue extends NablaValue {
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
final class VectorValue extends NablaValue {
  const new(this.vector);

  final Vector<Expr> vector;

  @override
  String get kind => 'vector';

  @override
  bool get isExact {
    for (var i = 0; i < vector.length; i++) {
      if (vector.getUnchecked(i).hasReal) return false;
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
final class MatrixValue extends NablaValue {
  const new(this.matrix);

  final Matrix<Expr> matrix;

  @override
  String get kind => 'matrix';

  @override
  bool get isExact {
    for (var r = 0; r < matrix.rowCount; r++) {
      for (var c = 0; c < matrix.columnCount; c++) {
        if (matrix.getUnchecked(r, c).hasReal) return false;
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

/// Ordered list of [NablaValue] elements (e.g. equation solutions).
final class ListValue extends NablaValue {
  const new(this.elements);

  final List<NablaValue> elements;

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
          const ListEquality<NablaValue>().equals(elements, other.elements));

  @override
  int get hashCode => Object.hash(ListValue, Object.hashAll(elements));
}

/// Interval/range value `start..end`.
final class RangeValue extends NablaValue {
  const new(this.start, this.end);

  final Expr start;
  final Expr end;

  @override
  String get kind => 'range';

  @override
  bool get isExact => !start.hasReal && !end.hasReal;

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
final class IntervalSetValue extends NablaValue {
  const new(this.variable, this.intervals);

  final String variable;
  final List<VariableBounds> intervals;

  @override
  String get kind => 'intervals';

  @override
  bool get isExact => intervals.every(
    (b) =>
        (b.lower == null || !b.lower!.hasReal) &&
        (b.upper == null || !b.upper!.hasReal),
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
  const new(this.start, this.end, {this.label});

  final double start;
  final double end;
  final String? label;

  @override
  String toString() =>
      label ?? '${PlotValue.formatBound(start)}..${PlotValue.formatBound(end)}';
}

/// Truncated formal series value wrapping [PuiseuxSeries] (power, Laurent,
/// and fractional Puiseux expansions).
final class SeriesValue extends NablaValue {
  const new(this.series);

  final PuiseuxSeries series;

  /// Expression representation of this series including its asymptotic `O(...)`
  /// remainder term.
  Expr get exprWithOrder => series.toExpr();

  @override
  String get kind => 'series';

  @override
  bool get isExact => !exprWithOrder.hasReal;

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

/// Sealed hierarchy of composable 2D and 3D plot layers.
sealed class PlotLayer {
  const new({this.label, this.color, this.opacity = 1.0, this.visible = true});

  /// Whether this layer belongs in a 3D `plot3D(...)` scene.
  bool get is3d;

  /// Optional legend label.
  final String? label;

  /// Optional CSS color override.
  final String? color;

  /// Opacity in `[0, 1]`.
  final double opacity;

  /// Whether this layer starts visible in the legend.
  final bool visible;

  /// Short layer kind tag used for serialization.
  String get layerKind;

  /// Canonical Nabla command name that constructs this layer.
  String get commandName => is3d ? '${layerKind}3D' : layerKind;
}

/// 2D explicit curve `y = f(x)` or univariate probability distribution layer.
final class CurvePlotLayer extends PlotLayer {
  const new({
    this.expr,
    this.variable,
    this.distribution,
    this.distributionCurve = 'pdf',
    this.minX,
    this.maxX,
    this.mode = 'continuous',
    this.dashed = false,
    this.fill = false,
    this.fillColor,
    this.fillOpacity = 0.2,
    this.fillBaseline = 0.0,
    this.width = 2.0,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  final Expr? expr;
  final String? variable;
  final DistributionValue? distribution;
  final String distributionCurve;
  final double? minX;
  final double? maxX;
  final String mode;
  final bool dashed;
  final bool fill;
  final String? fillColor;
  final double fillOpacity;
  final double fillBaseline;
  final double width;
  final String yAxis;

  @override
  bool get is3d => false;

  @override
  String get layerKind => 'curve';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CurvePlotLayer &&
          expr == other.expr &&
          variable == other.variable &&
          distribution == other.distribution &&
          distributionCurve == other.distributionCurve &&
          minX == other.minX &&
          maxX == other.maxX &&
          mode == other.mode &&
          dashed == other.dashed &&
          fill == other.fill &&
          fillColor == other.fillColor &&
          fillOpacity == other.fillOpacity &&
          fillBaseline == other.fillBaseline &&
          width == other.width &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    CurvePlotLayer,
    expr,
    variable,
    distribution,
    distributionCurve,
    minX,
    maxX,
    mode,
    dashed,
    fill,
    fillColor,
    fillOpacity,
    fillBaseline,
    width,
    yAxis,
    label,
    color,
    opacity,
    visible,
  );
}

/// 3D explicit surface `z = f(x, y)` or multivariate probability distribution.
final class SurfacePlotLayer extends PlotLayer {
  const new({
    this.expr,
    this.xVariable,
    this.yVariable,
    this.distribution,
    this.minX,
    this.maxX,
    this.minY,
    this.maxY,
    this.grid = 48,
    this.colormap = 'viridis',
    this.wireframe = false,
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  final Expr? expr;
  final String? xVariable;
  final String? yVariable;
  final DistributionValue? distribution;
  final double? minX;
  final double? maxX;
  final double? minY;
  final double? maxY;
  final int grid;
  final String colormap;
  final bool wireframe;

  @override
  bool get is3d => true;

  @override
  String get layerKind => 'surface';

  @override
  String get commandName => 'surface';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SurfacePlotLayer &&
          expr == other.expr &&
          xVariable == other.xVariable &&
          yVariable == other.yVariable &&
          distribution == other.distribution &&
          minX == other.minX &&
          maxX == other.maxX &&
          minY == other.minY &&
          maxY == other.maxY &&
          grid == other.grid &&
          colormap == other.colormap &&
          wireframe == other.wireframe &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    SurfacePlotLayer,
    expr,
    xVariable,
    yVariable,
    distribution,
    minX,
    maxX,
    minY,
    maxY,
    grid,
    colormap,
    wireframe,
    label,
    color,
    opacity,
    visible,
  );
}

/// 2D parametric curve, 3D parametric space curve, or 3D parametric surface.
final class ParametricPlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.expressions,
    required this.variables,
    required this.rangeMins,
    required this.rangeMaxs,
    this.grid = 48,
    this.colormap = 'viridis',
    this.width = 2.0,
    this.dashed = false,
    this.wireframe = false,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  @override
  final bool is3d;
  final List<Expr> expressions;
  final List<String> variables;
  final List<double> rangeMins;
  final List<double> rangeMaxs;
  final int grid;
  final String colormap;
  final double width;
  final bool dashed;
  final bool wireframe;
  final String yAxis;

  /// Whether this represents a 2-parameter 3D surface (`parametric3D` with 2 vars).
  bool get isSurface => is3d && variables.length >= 2;

  @override
  String get layerKind => 'parametric';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParametricPlotLayer &&
          is3d == other.is3d &&
          grid == other.grid &&
          colormap == other.colormap &&
          width == other.width &&
          dashed == other.dashed &&
          wireframe == other.wireframe &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<Expr>().equals(expressions, other.expressions) &&
          const ListEquality<String>().equals(variables, other.variables) &&
          const ListEquality<double>().equals(rangeMins, other.rangeMins) &&
          const ListEquality<double>().equals(rangeMaxs, other.rangeMaxs));

  @override
  int get hashCode => Object.hash(
    ParametricPlotLayer,
    is3d,
    grid,
    colormap,
    width,
    dashed,
    wireframe,
    yAxis,
    label,
    color,
    opacity,
    visible,
    Object.hashAll(expressions),
    Object.hashAll(variables),
    Object.hashAll(rangeMins),
    Object.hashAll(rangeMaxs),
  );
}

/// 2D polar curve `r(θ)` or 3D spherical/cylindrical surface.
final class PolarPlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.radius,
    required this.variables,
    required this.rangeMins,
    required this.rangeMaxs,
    this.spherical = true,
    this.grid = 48,
    this.colormap = 'viridis',
    this.width = 2.0,
    this.dashed = false,
    this.wireframe = false,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  @override
  final bool is3d;
  final Expr radius;
  final List<String> variables;
  final List<double> rangeMins;
  final List<double> rangeMaxs;
  final bool spherical;
  final int grid;
  final String colormap;
  final double width;
  final bool dashed;
  final bool wireframe;
  final String yAxis;

  @override
  String get layerKind => 'polar';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PolarPlotLayer &&
          is3d == other.is3d &&
          radius == other.radius &&
          spherical == other.spherical &&
          grid == other.grid &&
          colormap == other.colormap &&
          width == other.width &&
          dashed == other.dashed &&
          wireframe == other.wireframe &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<String>().equals(variables, other.variables) &&
          const ListEquality<double>().equals(rangeMins, other.rangeMins) &&
          const ListEquality<double>().equals(rangeMaxs, other.rangeMaxs));

  @override
  int get hashCode => Object.hash(
    PolarPlotLayer,
    is3d,
    radius,
    spherical,
    grid,
    colormap,
    width,
    dashed,
    wireframe,
    yAxis,
    label,
    color,
    opacity,
    visible,
    Object.hashAll(variables),
    Object.hashAll(rangeMins),
    Object.hashAll(rangeMaxs),
  );
}

/// 2D or 3D scatter/marker cloud supporting per-point styling.
final class ScatterPlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.xs,
    required this.ys,
    this.zs,
    this.colors,
    this.colormap,
    this.colorValues,
    this.size = 4.0,
    this.sizes,
    this.opacities,
    this.shape = 'circle',
    this.stroke,
    this.labels,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 0.9,
    super.visible = true,
  });

  @override
  final bool is3d;
  final List<double> xs;
  final List<double> ys;
  final List<double>? zs;
  final List<String>? colors;
  final String? colormap;
  final List<double>? colorValues;
  final double size;
  final List<double>? sizes;
  final List<double>? opacities;
  final String shape;
  final String? stroke;
  final List<String?>? labels;
  final String yAxis;

  @override
  String get layerKind => 'scatter';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScatterPlotLayer &&
          is3d == other.is3d &&
          colormap == other.colormap &&
          size == other.size &&
          shape == other.shape &&
          stroke == other.stroke &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys) &&
          const ListEquality<double>().equals(zs, other.zs) &&
          const ListEquality<String>().equals(colors, other.colors) &&
          const ListEquality<double>().equals(colorValues, other.colorValues) &&
          const ListEquality<double>().equals(sizes, other.sizes) &&
          const ListEquality<double>().equals(opacities, other.opacities) &&
          const ListEquality<String?>().equals(labels, other.labels));

  @override
  int get hashCode => Object.hash(
    ScatterPlotLayer,
    is3d,
    colormap,
    size,
    shape,
    stroke,
    yAxis,
    label,
    color,
    opacity,
    visible,
    Object.hash(
      Object.hashAll(xs),
      Object.hashAll(ys),
      zs == null ? null : Object.hashAll(zs!),
      colors == null ? null : Object.hashAll(colors!),
      colorValues == null ? null : Object.hashAll(colorValues!),
      sizes == null ? null : Object.hashAll(sizes!),
      opacities == null ? null : Object.hashAll(opacities!),
      labels == null ? null : Object.hashAll(labels!),
    ),
  );
}

/// 2D or 3D polyline through ordered points.
final class LinePlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.xs,
    required this.ys,
    this.zs,
    this.width = 2.0,
    this.dashed = false,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  @override
  final bool is3d;
  final List<double> xs;
  final List<double> ys;
  final List<double>? zs;
  final double width;
  final bool dashed;
  final String yAxis;

  @override
  String get layerKind => 'line';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LinePlotLayer &&
          is3d == other.is3d &&
          width == other.width &&
          dashed == other.dashed &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys) &&
          const ListEquality<double>().equals(zs, other.zs));

  @override
  int get hashCode => Object.hash(
    LinePlotLayer,
    is3d,
    width,
    dashed,
    yAxis,
    label,
    color,
    opacity,
    visible,
    Object.hashAll(xs),
    Object.hashAll(ys),
    zs == null ? null : Object.hashAll(zs!),
  );
}

/// 1D (2D bars) or 2D (3D extruded bars) histogram layer.
final class HistogramPlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.xs,
    this.ys,
    this.bins = 15,
    this.density = false,
    this.colormap = 'viridis',
    this.stroke,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 0.75,
    super.visible = true,
  });

  @override
  final bool is3d;
  final List<double> xs;
  final List<double>? ys;
  final int bins;
  final bool density;
  final String colormap;
  final String? stroke;
  final String yAxis;

  @override
  String get layerKind => 'histogram';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HistogramPlotLayer &&
          is3d == other.is3d &&
          bins == other.bins &&
          density == other.density &&
          colormap == other.colormap &&
          stroke == other.stroke &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys));

  @override
  int get hashCode => Object.hash(
    HistogramPlotLayer,
    is3d,
    bins,
    density,
    colormap,
    stroke,
    yAxis,
    label,
    color,
    opacity,
    visible,
    Object.hashAll(xs),
    ys == null ? null : Object.hashAll(ys!),
  );
}

/// 2D or 3D vector field layer.
final class VectorFieldPlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.expressions,
    required this.variables,
    this.minX,
    this.maxX,
    this.minY,
    this.maxY,
    this.minZ,
    this.maxZ,
    this.grid = 18,
    this.colormap = 'plasma',
    this.scale = 1.0,
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  @override
  final bool is3d;
  final List<Expr> expressions;
  final List<String> variables;
  final double? minX;
  final double? maxX;
  final double? minY;
  final double? maxY;
  final double? minZ;
  final double? maxZ;
  final int grid;
  final String colormap;
  final double scale;

  @override
  String get layerKind => 'vectorField';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VectorFieldPlotLayer &&
          is3d == other.is3d &&
          minX == other.minX &&
          maxX == other.maxX &&
          minY == other.minY &&
          maxY == other.maxY &&
          minZ == other.minZ &&
          maxZ == other.maxZ &&
          grid == other.grid &&
          colormap == other.colormap &&
          scale == other.scale &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<Expr>().equals(expressions, other.expressions) &&
          const ListEquality<String>().equals(variables, other.variables));

  @override
  int get hashCode => Object.hash(
    VectorFieldPlotLayer,
    is3d,
    minX,
    maxX,
    minY,
    maxY,
    minZ,
    maxZ,
    grid,
    colormap,
    scale,
    label,
    color,
    opacity,
    visible,
    Object.hashAll(expressions),
    Object.hashAll(variables),
  );
}

/// 2D scalar field / heatmap layer from an expression, multivariate distribution,
/// or 2D empirical sample draws.
final class ScalarFieldPlotLayer extends PlotLayer {
  const new({
    this.expr,
    this.xVariable,
    this.yVariable,
    this.distribution,
    this.xs,
    this.ys,
    this.minX,
    this.maxX,
    this.minY,
    this.maxY,
    this.grid = 64,
    this.colormap = 'viridis',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  final Expr? expr;
  final String? xVariable;
  final String? yVariable;
  final DistributionValue? distribution;
  final List<double>? xs;
  final List<double>? ys;
  final double? minX;
  final double? maxX;
  final double? minY;
  final double? maxY;
  final int grid;
  final String colormap;

  @override
  bool get is3d => false;

  @override
  String get layerKind => 'scalarField';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScalarFieldPlotLayer &&
          expr == other.expr &&
          xVariable == other.xVariable &&
          yVariable == other.yVariable &&
          distribution == other.distribution &&
          minX == other.minX &&
          maxX == other.maxX &&
          minY == other.minY &&
          maxY == other.maxY &&
          grid == other.grid &&
          colormap == other.colormap &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys));

  @override
  int get hashCode => Object.hash(
    ScalarFieldPlotLayer,
    expr,
    xVariable,
    yVariable,
    distribution,
    minX,
    maxX,
    minY,
    maxY,
    grid,
    colormap,
    label,
    color,
    opacity,
    visible,
    xs == null ? null : Object.hashAll(xs!),
    ys == null ? null : Object.hashAll(ys!),
  );
}

/// 2D complex domain coloring or 3D OKLCH analytic landscape layer.
final class ComplexPlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.expr,
    required this.variable,
    this.minX,
    this.maxX,
    this.minY,
    this.maxY,
    this.grid = 64,
    this.contours = true,
    this.maxHeight = 25.0,
    this.wireframe = false,
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  @override
  final bool is3d;
  final Expr expr;
  final String variable;
  final double? minX;
  final double? maxX;
  final double? minY;
  final double? maxY;
  final int grid;
  final bool contours;
  final double maxHeight;
  final bool wireframe;

  @override
  String get layerKind => 'complex';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ComplexPlotLayer &&
          is3d == other.is3d &&
          expr == other.expr &&
          variable == other.variable &&
          minX == other.minX &&
          maxX == other.maxX &&
          minY == other.minY &&
          maxY == other.maxY &&
          grid == other.grid &&
          contours == other.contours &&
          maxHeight == other.maxHeight &&
          wireframe == other.wireframe &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    ComplexPlotLayer,
    is3d,
    expr,
    variable,
    minX,
    maxX,
    minY,
    maxY,
    grid,
    contours,
    maxHeight,
    wireframe,
    label,
    color,
    opacity,
    visible,
  );
}

/// Pre-solved 2D scalar ODE or 3D system ODE trajectory layer.
final class OdePlotLayer extends PlotLayer {
  const new({
    required this.is3d,
    required this.xs,
    required this.ys,
    this.zs,
    this.ts,
    this.stepXs,
    this.stepYs,
    this.showSteps = false,
    this.method = 'dormandPrince45',
    this.width = 2.0,
    this.dashed = false,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  @override
  final bool is3d;
  final List<double> xs;
  final List<double> ys;
  final List<double>? zs;
  final List<double>? ts;
  final List<double>? stepXs;
  final List<double>? stepYs;
  final bool showSteps;
  final String method;
  final double width;
  final bool dashed;
  final String yAxis;

  @override
  String get layerKind => 'ode';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OdePlotLayer &&
          is3d == other.is3d &&
          showSteps == other.showSteps &&
          method == other.method &&
          width == other.width &&
          dashed == other.dashed &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible &&
          const ListEquality<double>().equals(xs, other.xs) &&
          const ListEquality<double>().equals(ys, other.ys) &&
          const ListEquality<double>().equals(zs, other.zs) &&
          const ListEquality<double>().equals(ts, other.ts) &&
          const ListEquality<double>().equals(stepXs, other.stepXs) &&
          const ListEquality<double>().equals(stepYs, other.stepYs));

  @override
  int get hashCode => Object.hash(
    OdePlotLayer,
    is3d,
    showSteps,
    method,
    width,
    dashed,
    yAxis,
    label,
    color,
    opacity,
    visible,
    Object.hash(
      Object.hashAll(xs),
      Object.hashAll(ys),
      zs == null ? null : Object.hashAll(zs!),
      ts == null ? null : Object.hashAll(ts!),
      stepXs == null ? null : Object.hashAll(stepXs!),
      stepYs == null ? null : Object.hashAll(stepYs!),
    ),
  );
}

/// 2D vertical or horizontal reference line (`value`) or shaded band (`min..max`).
final class ReferencePlotLayer extends PlotLayer {
  const new({
    required this.isVertical,
    this.value,
    this.min,
    this.max,
    this.dashed = true,
    this.width = 1.5,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  final bool isVertical;
  final double? value;
  final double? min;
  final double? max;
  final bool dashed;
  final double width;
  final String yAxis;

  bool get isBand => min != null && max != null;

  @override
  bool get is3d => false;

  @override
  String get layerKind => 'reference';

  @override
  String get commandName => isVertical ? 'vertical' : 'horizontal';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReferencePlotLayer &&
          isVertical == other.isVertical &&
          value == other.value &&
          min == other.min &&
          max == other.max &&
          dashed == other.dashed &&
          width == other.width &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    ReferencePlotLayer,
    isVertical,
    value,
    min,
    max,
    dashed,
    width,
    yAxis,
    label,
    color,
    opacity,
    visible,
  );
}

/// 2D axis-aligned rectangle primitive.
final class RectanglePlotLayer extends PlotLayer {
  const new({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    this.fill = true,
    this.fillOpacity = 0.2,
    this.stroke,
    this.width = 2.0,
    this.dashed = false,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final bool fill;
  final double fillOpacity;
  final String? stroke;
  final double width;
  final bool dashed;
  final String yAxis;

  @override
  bool get is3d => false;

  @override
  String get layerKind => 'rectangle';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RectanglePlotLayer &&
          xMin == other.xMin &&
          xMax == other.xMax &&
          yMin == other.yMin &&
          yMax == other.yMax &&
          fill == other.fill &&
          fillOpacity == other.fillOpacity &&
          stroke == other.stroke &&
          width == other.width &&
          dashed == other.dashed &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    RectanglePlotLayer,
    xMin,
    xMax,
    yMin,
    yMax,
    fill,
    fillOpacity,
    stroke,
    width,
    dashed,
    yAxis,
    label,
    color,
    opacity,
    visible,
  );
}

/// 2D circle primitive.
final class CirclePlotLayer extends PlotLayer {
  const new({
    required this.cx,
    required this.cy,
    required this.radius,
    this.segments = 96,
    this.fill = false,
    this.fillOpacity = 0.2,
    this.stroke,
    this.width = 2.0,
    this.dashed = false,
    this.yAxis = 'left',
    super.label,
    super.color,
    super.opacity = 1.0,
    super.visible = true,
  });

  final double cx;
  final double cy;
  final double radius;
  final int segments;
  final bool fill;
  final double fillOpacity;
  final String? stroke;
  final double width;
  final bool dashed;
  final String yAxis;

  @override
  bool get is3d => false;

  @override
  String get layerKind => 'circle';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CirclePlotLayer &&
          cx == other.cx &&
          cy == other.cy &&
          radius == other.radius &&
          segments == other.segments &&
          fill == other.fill &&
          fillOpacity == other.fillOpacity &&
          stroke == other.stroke &&
          width == other.width &&
          dashed == other.dashed &&
          yAxis == other.yAxis &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    CirclePlotLayer,
    cx,
    cy,
    radius,
    segments,
    fill,
    fillOpacity,
    stroke,
    width,
    dashed,
    yAxis,
    label,
    color,
    opacity,
    visible,
  );
}

/// 3D plane `a*x + b*y + c*z = d` resolved numerically at command time.
final class PlanePlotLayer extends PlotLayer {
  const new({
    required this.a,
    required this.b,
    required this.c,
    required this.d,
    this.wireframe = false,
    super.label,
    super.color,
    super.opacity = 0.35,
    super.visible = true,
  });

  final double a;
  final double b;
  final double c;
  final double d;
  final bool wireframe;

  @override
  bool get is3d => true;

  @override
  String get layerKind => 'plane';

  @override
  String get commandName => 'plane';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlanePlotLayer &&
          a == other.a &&
          b == other.b &&
          c == other.c &&
          d == other.d &&
          wireframe == other.wireframe &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    PlanePlotLayer,
    a,
    b,
    c,
    d,
    wireframe,
    label,
    color,
    opacity,
    visible,
  );
}

/// 3D axis-aligned cuboid/box primitive.
final class BoxPlotLayer extends PlotLayer {
  const new({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.zMin,
    required this.zMax,
    this.wireframe = false,
    super.label,
    super.color,
    super.opacity = 0.85,
    super.visible = true,
  });

  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final double zMin;
  final double zMax;
  final bool wireframe;

  @override
  bool get is3d => true;

  @override
  String get layerKind => 'box';

  @override
  String get commandName => 'box';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BoxPlotLayer &&
          xMin == other.xMin &&
          xMax == other.xMax &&
          yMin == other.yMin &&
          yMax == other.yMax &&
          zMin == other.zMin &&
          zMax == other.zMax &&
          wireframe == other.wireframe &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    BoxPlotLayer,
    xMin,
    xMax,
    yMin,
    yMax,
    zMin,
    zMax,
    wireframe,
    label,
    color,
    opacity,
    visible,
  );
}

/// 3D UV-sphere primitive.
final class SpherePlotLayer extends PlotLayer {
  const new({
    required this.cx,
    required this.cy,
    required this.cz,
    required this.radius,
    this.segments = 32,
    this.wireframe = false,
    super.label,
    super.color,
    super.opacity = 0.85,
    super.visible = true,
  });

  final double cx;
  final double cy;
  final double cz;
  final double radius;
  final int segments;
  final bool wireframe;

  @override
  bool get is3d => true;

  @override
  String get layerKind => 'sphere';

  @override
  String get commandName => 'sphere';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SpherePlotLayer &&
          cx == other.cx &&
          cy == other.cy &&
          cz == other.cz &&
          radius == other.radius &&
          segments == other.segments &&
          wireframe == other.wireframe &&
          label == other.label &&
          color == other.color &&
          opacity == other.opacity &&
          visible == other.visible);

  @override
  int get hashCode => Object.hash(
    SpherePlotLayer,
    cx,
    cy,
    cz,
    radius,
    segments,
    wireframe,
    label,
    color,
    opacity,
    visible,
  );
}

/// First-class composable plot layer value produced by 2D and 3D layer commands.
final class PlotLayerValue extends NablaValue {
  const new(this.layer);

  final PlotLayer layer;

  /// Whether this layer belongs in `plot3D(...)` rather than `plot(...)`.
  bool get is3d => layer.is3d;

  @override
  String get kind => 'plot_layer';

  @override
  bool get isExact => false;

  @override
  String toCanonicalText() {
    final desc = layer.label ?? layer.commandName;
    return '${layer.commandName}($desc)';
  }

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      _textMathMl(toCanonicalText(), display: display, root: root);

  @override
  String toLatex() => '\\text{${escapeLatexText(toCanonicalText())}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlotLayerValue && layer == other.layer);

  @override
  int get hashCode => Object.hash(PlotLayerValue, layer);
}

/// Interactive 2D (`plot(...)`) or 3D (`plot3D(...)`) layered plot scene value.
final class PlotValue extends NablaValue {
  const new({
    required this.is3d,
    required this.layers,
    required this.variable,
    required this.minX,
    required this.maxX,
    this.minY,
    this.maxY,
    this.minZ,
    this.maxZ,
    this.autoX = false,
    this.autoY = false,
    this.autoZ = false,
    this.yVariable,
    this.zVariable,
    this.title,
    this.xLabel,
    this.yLabel,
    this.y2Label,
    this.zLabel,
    this.showGrid = true,
    this.logX = false,
    this.logY = false,
    this.equalAspect,
    this.height,
  });

  final bool is3d;
  final List<PlotLayer> layers;
  final String variable;
  final String? yVariable;
  final String? zVariable;
  final double minX;
  final double maxX;
  final double? minY;
  final double? maxY;
  final double? minZ;
  final double? maxZ;
  final bool autoX;
  final bool autoY;
  final bool autoZ;
  final String? title;
  final String? xLabel;
  final String? yLabel;
  final String? y2Label;
  final String? zLabel;
  final bool showGrid;
  final bool logX;
  final bool logY;
  final bool? equalAspect;
  final double? height;

  @override
  String get kind => 'plot';

  @override
  bool get isExact => false;

  @override
  String toCanonicalText() {
    final fn = is3d ? 'plot3D' : 'plot';
    final inner = layers.map((l) => l.label ?? l.commandName).join(', ');
    final xArg = 'x: ${formatBound(minX)}..${formatBound(maxX)}';
    final yArg = minY != null && maxY != null
        ? ', y: ${formatBound(minY!)}..${formatBound(maxY!)}'
        : '';
    final zArg = is3d && minZ != null && maxZ != null
        ? ', z: ${formatBound(minZ!)}..${formatBound(maxZ!)}'
        : '';
    return '$fn([$inner], $xArg$yArg$zArg)';
  }

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      _textMathMl(toCanonicalText(), display: display, root: root);

  @override
  String toLatex() => '\\text{${escapeLatexText(toCanonicalText())}}';

  /// Formats a numeric plot bound compactly, omitting `.0` for exact integers.
  static String formatBound(double v) =>
      (v % 1 == 0 && v.abs() < 1e9) ? v.toInt().toString() : v.toString();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlotValue &&
          is3d == other.is3d &&
          variable == other.variable &&
          yVariable == other.yVariable &&
          zVariable == other.zVariable &&
          minX == other.minX &&
          maxX == other.maxX &&
          minY == other.minY &&
          maxY == other.maxY &&
          minZ == other.minZ &&
          maxZ == other.maxZ &&
          autoX == other.autoX &&
          autoY == other.autoY &&
          autoZ == other.autoZ &&
          title == other.title &&
          xLabel == other.xLabel &&
          yLabel == other.yLabel &&
          y2Label == other.y2Label &&
          zLabel == other.zLabel &&
          showGrid == other.showGrid &&
          logX == other.logX &&
          logY == other.logY &&
          equalAspect == other.equalAspect &&
          height == other.height &&
          const ListEquality<PlotLayer>().equals(layers, other.layers));

  @override
  int get hashCode => Object.hash(
    PlotValue,
    is3d,
    variable,
    yVariable,
    zVariable,
    minX,
    maxX,
    minY,
    maxY,
    minZ,
    maxZ,
    title,
    xLabel,
    yLabel,
    y2Label,
    zLabel,
    showGrid,
    logX,
    logY,
    Object.hash(
      autoX,
      autoY,
      autoZ,
      equalAspect,
      height,
      Object.hashAll(layers),
    ),
  );
}

/// Interactive control output binding a variable or expression in a notebook
/// cell.
sealed class ControlValue extends NablaValue {
  const new({required this.key, this.symbol, this.label});

  /// Unique key within the containing cell's control map.
  final String key;

  /// Bound variable name, if assigned via `name := ...`.
  final String? symbol;

  /// Optional human-readable label.
  final String? label;

  /// Underlying mathematical value exposed to dependents and `r[id]`.
  NablaValue get unwrapped;

  @override
  String toCanonicalText() => unwrapped.toCanonicalText();

  @override
  String toMathMl({bool display = false, bool root = true}) =>
      unwrapped.toMathMl(display: display, root: root);

  @override
  String toLatex() => unwrapped.toLatex();
}

/// Interactive numeric slider control (`slider(min..max, initial: ..., step: ..., label: ...)`).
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

  /// Numeric expression representation of [value] for binding into the session
  /// environment.
  Expr get exprValue {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() <= 1e-12 * math.max(1.0, value.abs()) &&
        value.abs() < 1e12) {
      return IntegerNumber.of(rounded.round());
    }
    return RealNumber.fromDouble(value);
  }

  @override
  NablaValue get unwrapped => ExprValue(exprValue);

  /// Returns a copy of this slider with updated metadata or clamped [value].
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

/// Interactive formula/value input box (`input(initial, label: ..., simplify: true)`).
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
  final NablaValue evaluated;
  final bool simplify;

  @override
  String get kind => 'input';

  @override
  bool get isExact => evaluated.isExact;

  @override
  NablaValue get unwrapped => evaluated;

  /// Returns a copy of this input control with updated fields.
  InputValue copyWith({
    String? key,
    String? symbol,
    String? label,
    String? source,
    NablaValue? evaluated,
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

/// Interactive boolean toggle control (`toggle([initial = false], label: ...)`).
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
  NablaValue get unwrapped => BoolValue(value);

  /// Returns a copy of this toggle control with updated fields.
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
/// (`select(options, initial: ..., label: ..., labels: ..., groups: ..., style: ...)`).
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

  final List<NablaValue> options;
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
  NablaValue get unwrapped => options[selectedIndex];

  /// Returns a copy of this selector control with updated fields.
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
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SelectValue &&
          key == other.key &&
          symbol == other.symbol &&
          label == other.label &&
          defaultIndex == other.defaultIndex &&
          selectedIndex == other.selectedIndex &&
          style == other.style &&
          const ListEquality<NablaValue>().equals(options, other.options) &&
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

/// Multiple interactive controls produced by statements within a single cell.
final class ControlGroupValue extends NablaValue {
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
final class TableValue extends NablaValue {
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
    final header = [for (final c in cols) '\\text{${escapeLatexText(c.name)}}']
        .join(' & ');
    final rows = [
      for (var r = 0; r < previewRows; r++)
        [
          for (final c in cols)
            '\\text{${escapeLatexText('${c[r] ?? 'null'}')}}',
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
}

/// First-class probability distribution value (continuous, discrete, or
/// multivariate) holding symbolic or numeric constructor parameters.
final class DistributionValue extends NablaValue {
  const new(this.distribution, this.params);

  final DistributionKind distribution;
  final List<NablaValue> params;

  /// Canonical display name of this distribution (e.g. `'NormalDistribution'`).
  String get displayName => distribution.displayName;

  /// Structural family of this distribution (continuous, discrete, or multivariate).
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
          const ListEquality<NablaValue>().equals(params, other.params));

  @override
  int get hashCode =>
      Object.hash(DistributionValue, distribution, Object.hashAll(params));
}

/// Informational text message value.
final class InfoValue extends NablaValue {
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
  String toLatex() => '\\text{${escapeLatexText(message)}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is InfoValue && message == other.message && title == other.title);

  @override
  int get hashCode => Object.hash(InfoValue, message, title);
}

/// Structured error value with optional character offset and suggestion.
final class ErrorValue extends NablaValue {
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
  String toLatex() => '\\text{${escapeLatexText(message)}}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ErrorValue &&
          message == other.message &&
          offset == other.offset &&
          suggestion == other.suggestion &&
          source == other.source);

  @override
  int get hashCode =>
      Object.hash(ErrorValue, message, offset, suggestion, source);
}

/// Formats a finite double to [digits] significant digits, stripping trailing
/// zeros.
String formatRealDigits(double v, int digits) {
  if (v == 0) return '0';
  final abs = v.abs();
  if (abs >= 1e12 || abs < 1e-6) {
    return v
        .toStringAsExponential(math.max(1, digits - 1))
        .replaceFirst(_trailingExpZerosPattern, '');
  }
  final s = v.toStringAsPrecision(digits);
  if (s.contains('e') || s.contains('E')) return s;
  if (!s.contains('.')) return s;
  return s.replaceFirst(_trailingDecZerosPattern, '');
}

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
    RealNumeric() => approx.toDouble(),
    _ => null,
  };
}

/// Extracts the scalar [Expr] sequence from a [VectorValue] or [ListValue],
/// throwing [ArgumentError] if [value] is another kind or contains non-scalar
/// entries.
List<Expr> valueToExprList(NablaValue value) => switch (value) {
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
List<double> valueToDoubleList(NablaValue value) => [
  for (final e in valueToExprList(value))
    exprToDouble(e) ?? (throw ArgumentError('Expected real number, got $e.')),
];

/// Renders [value] to MathML with display truncation for large vectors,
/// matrices, and lists to avoid building huge DOM trees.
({String mathMl, String? meta}) formatDisplayMathMl(
  NablaValue value, {
  bool display = true,
  int maxVectorLength = 20,
  int maxMatrixDim = 10,
}) {
  if (value case VectorValue(:final vector)
      when vector.length > maxVectorLength) {
    return _formatTruncatedSequence(
      length: vector.length,
      itemMathMl: (i) => vector.getUnchecked(i).toMathMl(root: false),
      meta: 'Vector · ${vector.length} elements',
      display: display,
    );
  }
  if (value case ListValue(:final elements)
      when elements.length > maxVectorLength) {
    return _formatTruncatedSequence(
      length: elements.length,
      itemMathMl: (i) => elements[i].toMathMl(root: false),
      meta: 'List · ${elements.length} items',
      display: display,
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

/// Escapes all ten reserved LaTeX text characters (`\`, `{`, `}`, `#`, `$`,
/// `%`, `&`, `_`, `^`, `~`) for embedding plain text in LaTeX documents and
/// `\text{...}` blocks.
String escapeLatexText(String text) => text.replaceAllMapped(
  _latexEscapePattern,
  (m) => switch (m[0]!) {
    r'\' => r'\textbackslash{}',
    '^' => r'\textasciicircum{}',
    '~' => r'\textasciitilde{}',
    final ch => '\\$ch',
  },
);

({String mathMl, String meta}) _formatTruncatedSequence({
  required int length,
  required String Function(int index) itemMathMl,
  required String meta,
  required bool display,
}) {
  const head = 6;
  const tail = 3;
  final parts = <String>[
    for (var i = 0; i < head; i++) itemMathMl(i),
    '<mo>&#x2026;</mo>',
    for (var i = length - tail; i < length; i++) itemMathMl(i),
  ];
  final inner = '<mrow><mo>[</mo>${parts.join('<mo>,</mo>')}<mo>]</mo></mrow>';
  return (mathMl: _wrapMathMl(inner, display: display, root: true), meta: meta);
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

String _formatComplexDigits(double re, double im, int digits) {
  if (im.abs() < 1e-12) return formatRealDigits(re, digits);
  final imStr = formatRealDigits(im.abs(), digits);
  if (re.abs() < 1e-12) {
    return im < 0 ? '-${imStr}i' : '${imStr}i';
  }
  final reStr = formatRealDigits(re, digits);
  return im < 0 ? '$reStr - ${imStr}i' : '$reStr + ${imStr}i';
}

final RegExp _latexEscapePattern = RegExp(r'[\\{}#$%&_~^]');
final RegExp _trailingExpZerosPattern = RegExp(r'\.?0+(?=e)');
final RegExp _trailingDecZerosPattern = RegExp(r'\.?0+$');
