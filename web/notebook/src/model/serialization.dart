import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';

import 'value.dart';

/// Serializes a [CalcValue] to a JSON-compatible map for worker messaging and
/// snapshot persistence.
Map<String, Object?> valueToJson(CalcValue value) => switch (value) {
  ExprValue(:final expr) => {'type': 'expr', 'expr': _exprToJson(expr)},
  StringValue(:final value) => {'type': 'string', 'value': value},
  BoolValue(:final value) => {'type': 'bool', 'value': value},
  VectorValue(:final vector) => _vectorToJson(vector),
  MatrixValue(:final matrix) => _matrixToJson(matrix),
  ListValue(:final elements) => {
    'type': 'list',
    'elements': [for (final e in elements) valueToJson(e)],
  },
  SeriesValue(:final series) => {
    'type': 'series',
    'variable': series.variable,
    'point': _exprToJson(series.point),
    'order': _exprToJson(series.order),
    'coefficients': {
      for (final entry in series.coefficients.entries)
        entry.key.toString(): _exprToJson(entry.value),
    },
  },
  RangeValue(:final start, :final end) => {
    'type': 'range',
    'start': start.toString(),
    'end': end.toString(),
  },
  IntervalSetValue(:final variable, :final intervals) => {
    'type': 'intervals',
    'variable': variable,
    'intervals': [
      for (final b in intervals)
        {
          if (b.lower != null) 'lower': _exprToJson(b.lower!),
          'lowerInclusive': b.lowerInclusive,
          if (b.upper != null) 'upper': _exprToJson(b.upper!),
          'upperInclusive': b.upperInclusive,
        },
    ],
  },
  PlotValue(
    :final expressions,
    :final variable,
    :final minX,
    :final maxX,
    :final minY,
    :final maxY,
    :final minZ,
    :final maxZ,
    :final minT,
    :final maxT,
    :final odeY0,
    :final odeMethod,
    :final title,
    :final showGrid,
    :final showContours,
    :final plotKind,
    :final yVariable,
    :final zVariable,
    :final gridSize,
    :final height,
    :final xs,
    :final ys,
    :final bins,
    :final density,
    :final logX,
    :final logY,
    :final yLabel,
    :final y2Label,
    :final layers,
    :final distribution,
  ) =>
    {
      'type': 'plot',
      'expressions': [for (final e in expressions) e.toString()],
      'variable': variable,
      'minX': _finiteOrFallback(minX, -10.0),
      'maxX': _finiteOrFallback(maxX, 10.0),
      'minY': ?_finiteOrNull(minY),
      'maxY': ?_finiteOrNull(maxY),
      'minZ': ?_finiteOrNull(minZ),
      'maxZ': ?_finiteOrNull(maxZ),
      'minT': ?_finiteOrNull(minT),
      'maxT': ?_finiteOrNull(maxT),
      'odeY0': ?_finiteOrNull(odeY0),
      'odeMethod': ?odeMethod,
      'title': ?title,
      'showGrid': showGrid,
      'showContours': showContours,
      'plotKind': plotKind.name,
      'yVariable': ?yVariable,
      'zVariable': ?zVariable,
      'gridSize': gridSize,
      'height': ?_finiteOrNull(height),
      if (xs != null) 'xs': _encodeDoubleList(xs),
      if (ys != null) 'ys': _encodeDoubleList(ys),
      'bins': ?bins,
      if (density) 'density': true,
      if (logX) 'logX': true,
      if (logY) 'logY': true,
      'yLabel': ?yLabel,
      'y2Label': ?y2Label,
      if (layers.isNotEmpty)
        'layers': [for (final l in layers) _plotLayerToJson(l)],
      if (distribution != null) 'distribution': valueToJson(distribution),
    },
  PlotLayerValue(:final layer) => {
    'type': 'plot_layer',
    'layer': _plotLayerToJson(layer),
  },
  InfoValue(:final message, :final title) => {
    'type': 'info',
    'message': message,
    'title': ?title,
  },
  TableValue(:final dataFrame) => {
    'type': 'table',
    'data': dataFrame.toJson(orient: JsonOrient.split),
  },
  DistributionValue(:final distribution, :final params) => {
    'type': 'distribution',
    'distribution': distribution.name,
    'params': [for (final p in params) valueToJson(p)],
  },
  SliderValue(
    :final key,
    :final symbol,
    :final label,
    :final min,
    :final max,
    :final step,
    :final defaultValue,
    :final value,
  ) =>
    {
      'type': 'slider',
      'key': key,
      'symbol': ?symbol,
      'label': ?label,
      'min': min,
      'max': max,
      'step': step,
      'defaultValue': defaultValue,
      'value': value,
    },
  InputValue(
    :final key,
    :final symbol,
    :final label,
    :final defaultSource,
    :final source,
    :final evaluated,
    :final simplify,
  ) =>
    {
      'type': 'input',
      'key': key,
      'symbol': ?symbol,
      'label': ?label,
      'defaultSource': defaultSource,
      'source': source,
      'evaluated': valueToJson(evaluated),
      if (!simplify) 'simplify': false,
    },
  ToggleValue(
    :final key,
    :final symbol,
    :final label,
    :final defaultValue,
    :final value,
  ) =>
    {
      'type': 'toggle',
      'key': key,
      'symbol': ?symbol,
      'label': ?label,
      'defaultValue': defaultValue,
      'value': value,
    },
  SelectValue(
    :final key,
    :final symbol,
    :final label,
    :final options,
    :final defaultIndex,
    :final selectedIndex,
    :final labels,
    :final groups,
    :final style,
  ) =>
    {
      'type': 'select',
      'key': key,
      'symbol': ?symbol,
      'label': ?label,
      'options': [for (final opt in options) valueToJson(opt)],
      'defaultIndex': defaultIndex,
      'selectedIndex': selectedIndex,
      'labels': ?labels,
      'groups': ?groups,
      if (style != 'dropdown') 'style': style,
    },
  ButtonValue(
    :final key,
    :final symbol,
    :final label,
    :final defaultValue,
    :final value,
    :final step,
  ) =>
    {
      'type': 'button',
      'key': key,
      'symbol': ?symbol,
      'label': ?label,
      'defaultValue': defaultValue,
      'value': value,
      if (step != 1) 'step': step,
    },
  ControlGroupValue(:final controls) => {
    'type': 'controls',
    'controls': [for (final c in controls) valueToJson(c)],
  },
  ErrorValue(:final message, :final offset, :final suggestion, :final source) =>
    {
      'type': 'error',
      'message': message,
      'offset': ?offset,
      'suggestion': ?suggestion,
      'source': ?source,
    },
};

/// Deserializes a [CalcValue] from a JSON map produced by [valueToJson].
CalcValue valueFromJson(Map<String, Object?> json) {
  final type = json['type']! as String;
  switch (type) {
    case 'expr':
      return ExprValue(_exprFromJson(json['expr']));
    case 'string':
      return StringValue(json['value']! as String);
    case 'bool':
      return BoolValue(json['value']! as bool);
    case 'vector':
      if (json['reals'] case final List<Object?> reals) {
        return VectorValue(
          Vector<Expr>.fromList([
            for (final n in reals)
              RealNumber.fromDouble((n! as num).toDouble()),
          ], type: exprDataType),
        );
      }
      if (json['ints'] case final List<Object?> ints) {
        return VectorValue(
          Vector<Expr>.fromList([
            for (final n in ints) IntegerNumber.of((n! as num).toInt()),
          ], type: exprDataType),
        );
      }
      final elements = [
        for (final s in json['elements']! as List<Object?>) _exprFromJson(s),
      ];
      return VectorValue(Vector<Expr>.fromList(elements, type: exprDataType));
    case 'matrix':
      if (json['realRows'] case final List<Object?> realRows) {
        return MatrixValue(
          Matrix<Expr>.fromRows([
            for (final row in realRows)
              [
                for (final n in row! as List<Object?>)
                  RealNumber.fromDouble((n! as num).toDouble()),
              ],
          ], type: exprDataType),
        );
      }
      final rows = [
        for (final row in json['rows']! as List<Object?>)
          [for (final s in row! as List<Object?>) _exprFromJson(s)],
      ];
      return MatrixValue(Matrix<Expr>.fromRows(rows, type: exprDataType));
    case 'list':
      return ListValue([
        for (final e in json['elements']! as List<Object?>)
          valueFromJson(e! as Map<String, Object?>),
      ]);
    case 'series':
      final variable = json['variable']! as String;
      final point = _exprFromJson(json['point']);
      final order = _rationalFromJson(json['order']);
      final rawCoeffs = json['coefficients']! as Map<String, Object?>;
      final coeffs = <RationalNumber, Expr>{
        for (final entry in rawCoeffs.entries)
          _rationalFromJson(entry.key): _exprFromJson(entry.value),
      };
      return SeriesValue(PuiseuxSeries(variable, point, coeffs, order));
    case 'range':
      return RangeValue(
        Expr.parse(json['start']! as String),
        Expr.parse(json['end']! as String),
      );
    case 'intervals':
      final variable = json['variable']! as String;
      final rawIntervals = json['intervals']! as List<Object?>;
      return IntervalSetValue(variable, [
        for (final entry in rawIntervals)
          () {
            final map = (entry! as Map).cast<String, Object?>();
            return VariableBounds(
              lower: map['lower'] == null ? null : _exprFromJson(map['lower']),
              lowerInclusive: map['lowerInclusive'] as bool? ?? false,
              upper: map['upper'] == null ? null : _exprFromJson(map['upper']),
              upperInclusive: map['upperInclusive'] as bool? ?? false,
            );
          }(),
      ]);
    case 'plot':
      return PlotValue(
        expressions: [
          for (final s in json['expressions']! as List<Object?>)
            Expr.parse(s! as String),
        ],
        variable: json['variable']! as String,
        minX: (json['minX']! as num).toDouble(),
        maxX: (json['maxX']! as num).toDouble(),
        minY: (json['minY'] as num?)?.toDouble(),
        maxY: (json['maxY'] as num?)?.toDouble(),
        minZ: (json['minZ'] as num?)?.toDouble(),
        maxZ: (json['maxZ'] as num?)?.toDouble(),
        minT: (json['minT'] as num?)?.toDouble(),
        maxT: (json['maxT'] as num?)?.toDouble(),
        odeY0: (json['odeY0'] as num?)?.toDouble(),
        odeMethod: json['odeMethod'] as String?,
        title: json['title'] as String?,
        showGrid: json['showGrid'] as bool? ?? true,
        showContours: json['showContours'] as bool? ?? true,
        plotKind: PlotKind.values.firstWhere(
          (k) => k.name == json['plotKind'],
          orElse: () => PlotKind.function2d,
        ),
        yVariable: json['yVariable'] as String?,
        zVariable: json['zVariable'] as String?,
        gridSize: (json['gridSize'] as num?)?.toInt() ?? 48,
        height: (json['height'] as num?)?.toDouble(),
        xs: _decodeDoubleList(json['xs'] as List<Object?>?),
        ys: _decodeDoubleList(json['ys'] as List<Object?>?),
        bins: (json['bins'] as num?)?.toInt(),
        density: json['density'] as bool? ?? false,
        logX: json['logX'] as bool? ?? false,
        logY: json['logY'] as bool? ?? false,
        yLabel: json['yLabel'] as String?,
        y2Label: json['y2Label'] as String?,
        layers: [
          for (final l in json['layers'] as List<Object?>? ?? const [])
            _plotLayerFromJson((l! as Map).cast<String, Object?>()),
        ],
        distribution: json['distribution'] == null
            ? null
            : valueFromJson(
                (json['distribution']! as Map).cast<String, Object?>(),
              ) as DistributionValue,
      );
    case 'plot_layer':
      return PlotLayerValue(
        _plotLayerFromJson((json['layer']! as Map).cast<String, Object?>()),
      );
    case 'info':
      return InfoValue(
        json['message']! as String,
        title: json['title'] as String?,
      );
    case 'table':
      return TableValue(
        DataFrame.fromJson(json['data']! as String, orient: JsonOrient.split),
      );
    case 'distribution':
      final dist = DistributionKind.values.byName(
        json['distribution']! as String,
      );
      final params = [
        for (final p in json['params']! as List<Object?>)
          valueFromJson(p! as Map<String, Object?>),
      ];
      return DistributionValue(dist, params);
    case 'slider':
      return SliderValue(
        key: json['key'] as String? ?? '',
        symbol: json['symbol'] as String?,
        label: json['label'] as String?,
        min: (json['min']! as num).toDouble(),
        max: (json['max']! as num).toDouble(),
        step: (json['step']! as num).toDouble(),
        defaultValue: (json['defaultValue']! as num).toDouble(),
        value: (json['value']! as num).toDouble(),
      );
    case 'input':
      return InputValue(
        key: json['key'] as String? ?? '',
        symbol: json['symbol'] as String?,
        label: json['label'] as String?,
        defaultSource: json['defaultSource']! as String,
        source: json['source']! as String,
        evaluated: valueFromJson(json['evaluated']! as Map<String, Object?>),
        simplify: json['simplify'] as bool? ?? true,
      );
    case 'toggle':
      return ToggleValue(
        key: json['key'] as String? ?? '',
        symbol: json['symbol'] as String?,
        label: json['label'] as String?,
        defaultValue: json['defaultValue']! as bool,
        value: json['value']! as bool,
      );
    case 'select':
      final opts = [
        for (final o in json['options']! as List<Object?>)
          valueFromJson(o! as Map<String, Object?>),
      ];
      return SelectValue(
        key: json['key'] as String? ?? '',
        symbol: json['symbol'] as String?,
        label: json['label'] as String?,
        options: opts,
        defaultIndex: (json['defaultIndex']! as num).toInt(),
        selectedIndex: (json['selectedIndex']! as num).toInt(),
        labels: (json['labels'] as List<Object?>?)
            ?.map((e) => e! as String)
            .toList(),
        groups: (json['groups'] as List<Object?>?)
            ?.map((e) => e! as String)
            .toList(),
        style: json['style'] as String? ?? 'dropdown',
      );
    case 'button':
      return ButtonValue(
        key: json['key'] as String? ?? '',
        symbol: json['symbol'] as String?,
        label: json['label'] as String?,
        defaultValue: (json['defaultValue']! as num).toInt(),
        value: (json['value']! as num).toInt(),
        step: (json['step'] as num?)?.toInt() ?? 1,
      );
    case 'controls':
      return ControlGroupValue([
        for (final c in json['controls']! as List<Object?>)
          valueFromJson(c! as Map<String, Object?>) as ControlValue,
      ]);
    case 'error':
      return ErrorValue(
        json['message']! as String,
        offset: (json['offset'] as num?)?.toInt(),
        suggestion: json['suggestion'] as String?,
        source: json['source'] as String?,
      );
    default:
      throw FormatException('Unknown CalcValue type: $type');
  }
}

const int _kMaxSafeInt = 9007199254740991;

Map<String, Object?> _plotLayerToJson(PlotLayer l) => {
  'kind': l.kind.name,
  if (l.expr != null) 'expr': l.expr.toString(),
  if (l.distribution != null) 'distribution': valueToJson(l.distribution!),
  if (l.distributionCurve != 'pdf') 'distributionCurve': l.distributionCurve,
  if (l.xs != null) 'xs': _encodeDoubleList(l.xs!),
  if (l.ys != null) 'ys': _encodeDoubleList(l.ys!),
  'markerLabels': ?l.markerLabels,
  'refValue': ?_finiteOrNull(l.refValue),
  'label': ?l.label,
  'color': ?l.color,
  if (l.mode != 'continuous') 'mode': l.mode,
  if (l.dashed) 'dashed': true,
  if (l.fill) 'fill': true,
  if (l.fillOpacity != 0.2) 'fillOpacity': l.fillOpacity,
  if (l.fillBaseline != 0.0) 'fillBaseline': l.fillBaseline,
  if (l.yAxis != 'left') 'yAxis': l.yAxis,
  if (!l.visible) 'visible': false,
  if (l.width != 2.0) 'width': l.width,
  'bins': ?l.bins,
  if (l.density) 'density': true,
  if (l.isIntegerX) 'isIntegerX': true,
};

PlotLayer _plotLayerFromJson(Map<String, Object?> json) => PlotLayer(
  kind: PlotLayerKind.values.byName(json['kind']! as String),
  expr: json['expr'] == null ? null : Expr.parse(json['expr']! as String),
  distribution: json['distribution'] == null
      ? null
      : valueFromJson((json['distribution']! as Map).cast<String, Object?>())
            as DistributionValue,
  distributionCurve: json['distributionCurve'] as String? ?? 'pdf',
  xs: _decodeDoubleList(json['xs'] as List<Object?>?),
  ys: _decodeDoubleList(json['ys'] as List<Object?>?),
  markerLabels: (json['markerLabels'] as List<Object?>?)
      ?.map((e) => e as String?)
      .toList(),
  refValue: (json['refValue'] as num?)?.toDouble(),
  label: json['label'] as String?,
  color: json['color'] as String?,
  mode: json['mode'] as String? ?? 'continuous',
  dashed: json['dashed'] as bool? ?? false,
  fill: json['fill'] as bool? ?? false,
  fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 0.2,
  fillBaseline: (json['fillBaseline'] as num?)?.toDouble() ?? 0.0,
  yAxis: json['yAxis'] as String? ?? 'left',
  visible: json['visible'] as bool? ?? true,
  width: (json['width'] as num?)?.toDouble() ?? 2.0,
  bins: (json['bins'] as num?)?.toInt(),
  density: json['density'] as bool? ?? false,
  isIntegerX: json['isIntegerX'] as bool? ?? false,
);

Map<String, Object?> _vectorToJson(Vector<Expr> vector) {
  final n = vector.length;
  if (n > 0) {
    var allReals = true;
    var allSafeInts = true;
    for (var i = 0; i < n; i++) {
      final el = vector.getUnchecked(i);
      if (allReals && (el is! RealNumber || !el.value.isFinite)) {
        allReals = false;
      }
      if (allSafeInts) {
        if (el case IntegerNumber(asInt: final v?)) {
          if (v.abs() > _kMaxSafeInt) allSafeInts = false;
        } else {
          allSafeInts = false;
        }
      }
      if (!allReals && !allSafeInts) break;
    }
    if (allReals) {
      return {
        'type': 'vector',
        'reals': [
          for (var i = 0; i < n; i++)
            (vector.getUnchecked(i) as RealNumber).value,
        ],
      };
    }
    if (allSafeInts) {
      return {
        'type': 'vector',
        'ints': [
          for (var i = 0; i < n; i++)
            (vector.getUnchecked(i) as IntegerNumber).asInt!,
        ],
      };
    }
  }
  return {
    'type': 'vector',
    'elements': [
      for (var i = 0; i < n; i++) _exprToJson(vector.getUnchecked(i)),
    ],
  };
}

Map<String, Object?> _matrixToJson(Matrix<Expr> matrix) {
  final rCount = matrix.rowCount;
  final cCount = matrix.columnCount;
  if (rCount > 0 && cCount > 0) {
    var allReals = true;
    outer:
    for (var r = 0; r < rCount; r++) {
      for (var c = 0; c < cCount; c++) {
        final el = matrix.getUnchecked(r, c);
        if (el is! RealNumber || !el.value.isFinite) {
          allReals = false;
          break outer;
        }
      }
    }
    if (allReals) {
      return {
        'type': 'matrix',
        'realRows': [
          for (var r = 0; r < rCount; r++)
            [
              for (var c = 0; c < cCount; c++)
                (matrix.getUnchecked(r, c) as RealNumber).value,
            ],
        ],
      };
    }
  }
  return {
    'type': 'matrix',
    'rows': [
      for (var r = 0; r < rCount; r++)
        [
          for (var c = 0; c < cCount; c++)
            _exprToJson(matrix.getUnchecked(r, c)),
        ],
    ],
  };
}

bool _needsStructuralEncoding(Expr expr) => switch (expr) {
  Mul(:final factors) =>
    factors.whereType<Number>().length > 1 ||
        factors.any(_needsStructuralEncoding),
  Pow(:final base, :final exponent) =>
    (base is Number && exponent is Number) ||
        _needsStructuralEncoding(base) ||
        _needsStructuralEncoding(exponent),
  _ => false,
};

Object _exprToJson(Expr expr) {
  if (expr case IntegerNumber(asInt: final i?) when i.abs() <= _kMaxSafeInt) {
    return i;
  }
  if (expr case RealNumber(:final value) when value.isFinite) {
    return {'k': 'r', 'v': value};
  }
  if (expr case FractionNumber(:final numerator, :final denominator)
      when numerator.isValidInt &&
          denominator.isValidInt &&
          numerator.toInt().abs() <= _kMaxSafeInt &&
          denominator.toInt().abs() <= _kMaxSafeInt) {
    return {'k': 'q', 'n': numerator.toInt(), 'd': denominator.toInt()};
  }
  if (!_needsStructuralEncoding(expr)) return expr.toString();
  return switch (expr) {
    Mul(:final factors) => {
      'k': 'mul',
      'f': [for (final f in factors) _exprToJson(f)],
    },
    Pow(:final base, :final exponent) => {
      'k': 'pow',
      'b': _exprToJson(base),
      'e': _exprToJson(exponent),
    },
    _ => expr.toString(),
  };
}

Expr _exprFromJson(Object? raw) {
  if (raw is num) return IntegerNumber.of(raw.toInt());
  if (raw is String) return Expr.parse(raw);
  if (raw is Map) {
    final map = raw.cast<String, Object?>();
    switch (map['k']) {
      case 'r':
        return RealNumber.fromDouble((map['v']! as num).toDouble());
      case 'q':
        return RationalNumber.of(
          BigInt.from((map['n']! as num).toInt()),
          BigInt.from((map['d']! as num).toInt()),
        );
      case 'mul':
        final rawFactors = map['f']! as List<Object?>;
        return Mul.raw([for (final f in rawFactors) _exprFromJson(f)]);
      case 'pow':
        return Pow.raw(_exprFromJson(map['b']), _exprFromJson(map['e']));
    }
  }
  throw FormatException('Invalid serialized expression: $raw');
}

RationalNumber _rationalFromJson(Object? raw) {
  final expr = _exprFromJson(raw);
  if (expr is RationalNumber) return expr;
  final simplified = expr.simplify();
  if (simplified is RationalNumber) return simplified;
  throw FormatException('Expected rational number, got: $raw');
}

double _finiteOrFallback(double value, double fallback) =>
    value.isFinite ? value : fallback;

double? _finiteOrNull(double? value) =>
    value != null && value.isFinite ? value : null;

List<double?> _encodeDoubleList(List<double> values) => [
  for (final v in values)
    if (v.isFinite) v else null,
];

List<double>? _decodeDoubleList(List<Object?>? raw) => raw == null
    ? null
    : [
        for (final e in raw)
          if (e == null) double.nan else (e as num).toDouble(),
      ];
