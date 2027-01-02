import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';

import 'value.dart';

/// Serializes a [NablaValue] to a JSON-compatible map for worker messaging and
/// snapshot persistence.
Map<String, Object?> valueToJson(NablaValue value) => switch (value) {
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
    :final is3d,
    :final layers,
    :final variable,
    :final yVariable,
    :final zVariable,
    :final minX,
    :final maxX,
    :final minY,
    :final maxY,
    :final minZ,
    :final maxZ,
    :final autoX,
    :final autoY,
    :final autoZ,
    :final title,
    :final xLabel,
    :final yLabel,
    :final y2Label,
    :final zLabel,
    :final showGrid,
    :final logX,
    :final logY,
    :final equalAspect,
    :final height,
  ) =>
    {
      'type': 'plot',
      if (is3d) 'is3d': true,
      'layers': [for (final l in layers) _plotLayerToJson(l)],
      'variable': variable,
      'yVariable': ?yVariable,
      'zVariable': ?zVariable,
      'minX': _finiteOrFallback(minX, -10.0),
      'maxX': _finiteOrFallback(maxX, 10.0),
      'minY': ?_finiteOrNull(minY),
      'maxY': ?_finiteOrNull(maxY),
      'minZ': ?_finiteOrNull(minZ),
      'maxZ': ?_finiteOrNull(maxZ),
      if (autoX) 'autoX': true,
      if (autoY) 'autoY': true,
      if (autoZ) 'autoZ': true,
      'title': ?title,
      'xLabel': ?xLabel,
      'yLabel': ?yLabel,
      'y2Label': ?y2Label,
      'zLabel': ?zLabel,
      if (!showGrid) 'showGrid': false,
      if (logX) 'logX': true,
      if (logY) 'logY': true,
      'equalAspect': ?equalAspect,
      'height': ?_finiteOrNull(height),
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

/// Deserializes a [NablaValue] from a JSON map produced by [valueToJson].
NablaValue valueFromJson(Map<String, Object?> json) {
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
          ], type: ExprDataType.instance),
        );
      }
      if (json['ints'] case final List<Object?> ints) {
        return VectorValue(
          Vector<Expr>.fromList([
            for (final n in ints) IntegerNumber.of((n! as num).toInt()),
          ], type: ExprDataType.instance),
        );
      }
      final elements = [
        for (final s in json['elements']! as List<Object?>) _exprFromJson(s),
      ];
      return VectorValue(
        Vector<Expr>.fromList(elements, type: ExprDataType.instance),
      );
    case 'matrix':
      if (json['realRows'] case final List<Object?> realRows) {
        return MatrixValue(
          Matrix<Expr>.fromRows([
            for (final row in realRows)
              [
                for (final n in row! as List<Object?>)
                  RealNumber.fromDouble((n! as num).toDouble()),
              ],
          ], type: ExprDataType.instance),
        );
      }
      final rows = [
        for (final row in json['rows']! as List<Object?>)
          [for (final s in row! as List<Object?>) _exprFromJson(s)],
      ];
      return MatrixValue(
        Matrix<Expr>.fromRows(rows, type: ExprDataType.instance),
      );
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
        is3d: json['is3d'] as bool? ?? false,
        layers: [
          for (final l in json['layers'] as List<Object?>? ?? const [])
            _plotLayerFromJson((l! as Map).cast<String, Object?>()),
        ],
        variable: json['variable'] as String? ?? 'x',
        yVariable: json['yVariable'] as String?,
        zVariable: json['zVariable'] as String?,
        minX: (json['minX']! as num).toDouble(),
        maxX: (json['maxX']! as num).toDouble(),
        minY: (json['minY'] as num?)?.toDouble(),
        maxY: (json['maxY'] as num?)?.toDouble(),
        minZ: (json['minZ'] as num?)?.toDouble(),
        maxZ: (json['maxZ'] as num?)?.toDouble(),
        autoX: json['autoX'] as bool? ?? false,
        autoY: json['autoY'] as bool? ?? false,
        autoZ: json['autoZ'] as bool? ?? false,
        title: json['title'] as String?,
        xLabel: json['xLabel'] as String?,
        yLabel: json['yLabel'] as String?,
        y2Label: json['y2Label'] as String?,
        zLabel: json['zLabel'] as String?,
        showGrid: json['showGrid'] as bool? ?? true,
        logX: json['logX'] as bool? ?? false,
        logY: json['logY'] as bool? ?? false,
        equalAspect: json['equalAspect'] as bool?,
        height: (json['height'] as num?)?.toDouble(),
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
      throw FormatException('Unknown NablaValue type: $type');
  }
}

const int _kMaxSafeInt = 9007199254740991;

Map<String, Object?> _plotLayerToJson(PlotLayer l) {
  final base = <String, Object?>{
    'kind': l.layerKind,
    'label': ?l.label,
    'color': ?l.color,
    if (l.opacity != 1.0) 'opacity': l.opacity,
    if (!l.visible) 'visible': false,
  };
  switch (l) {
    case CurvePlotLayer():
      if (l.expr != null) base['expr'] = l.expr.toString();
      if (l.variable != null) base['variable'] = l.variable;
      if (l.distribution != null) {
        base['distribution'] = valueToJson(l.distribution!);
      }
      if (l.distributionCurve != 'pdf') {
        base['distributionCurve'] = l.distributionCurve;
      }
      if (l.minX != null) base['minX'] = _finiteOrNull(l.minX);
      if (l.maxX != null) base['maxX'] = _finiteOrNull(l.maxX);
      if (l.mode != 'continuous') base['mode'] = l.mode;
      if (l.dashed) base['dashed'] = true;
      if (l.fill) base['fill'] = true;
      if (l.fillColor != null) base['fillColor'] = l.fillColor;
      if (l.fillOpacity != 0.2) base['fillOpacity'] = l.fillOpacity;
      if (l.fillBaseline != 0.0) base['fillBaseline'] = l.fillBaseline;
      if (l.width != 2.0) base['width'] = l.width;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case SurfacePlotLayer():
      if (l.expr != null) base['expr'] = l.expr.toString();
      if (l.xVariable != null) base['xVariable'] = l.xVariable;
      if (l.yVariable != null) base['yVariable'] = l.yVariable;
      if (l.distribution != null) {
        base['distribution'] = valueToJson(l.distribution!);
      }
      if (l.minX != null) base['minX'] = _finiteOrNull(l.minX);
      if (l.maxX != null) base['maxX'] = _finiteOrNull(l.maxX);
      if (l.minY != null) base['minY'] = _finiteOrNull(l.minY);
      if (l.maxY != null) base['maxY'] = _finiteOrNull(l.maxY);
      if (l.grid != 48) base['grid'] = l.grid;
      if (l.colormap != 'viridis') base['colormap'] = l.colormap;
      if (l.wireframe) base['wireframe'] = true;
    case ParametricPlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['expressions'] = [for (final e in l.expressions) e.toString()];
      base['variables'] = l.variables;
      base['rangeMins'] = _encodeDoubleList(l.rangeMins);
      base['rangeMaxs'] = _encodeDoubleList(l.rangeMaxs);
      if (l.grid != 48) base['grid'] = l.grid;
      if (l.colormap != 'viridis') base['colormap'] = l.colormap;
      if (l.width != 2.0) base['width'] = l.width;
      if (l.dashed) base['dashed'] = true;
      if (l.wireframe) base['wireframe'] = true;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case PolarPlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['radius'] = l.radius.toString();
      base['variables'] = l.variables;
      base['rangeMins'] = _encodeDoubleList(l.rangeMins);
      base['rangeMaxs'] = _encodeDoubleList(l.rangeMaxs);
      if (!l.spherical) base['spherical'] = false;
      if (l.grid != 48) base['grid'] = l.grid;
      if (l.colormap != 'viridis') base['colormap'] = l.colormap;
      if (l.width != 2.0) base['width'] = l.width;
      if (l.dashed) base['dashed'] = true;
      if (l.wireframe) base['wireframe'] = true;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case ScatterPlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['xs'] = _encodeDoubleList(l.xs);
      base['ys'] = _encodeDoubleList(l.ys);
      if (l.zs != null) base['zs'] = _encodeDoubleList(l.zs!);
      if (l.colors != null) base['colors'] = l.colors;
      if (l.colormap != null) base['colormap'] = l.colormap;
      if (l.colorValues != null) {
        base['colorValues'] = _encodeDoubleList(l.colorValues!);
      }
      if (l.size != 4.0) base['size'] = l.size;
      if (l.sizes != null) base['sizes'] = _encodeDoubleList(l.sizes!);
      if (l.opacities != null) {
        base['opacities'] = _encodeDoubleList(l.opacities!);
      }
      if (l.shape != 'circle') base['shape'] = l.shape;
      if (l.stroke != null) base['stroke'] = l.stroke;
      if (l.labels != null) base['labels'] = l.labels;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case LinePlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['xs'] = _encodeDoubleList(l.xs);
      base['ys'] = _encodeDoubleList(l.ys);
      if (l.zs != null) base['zs'] = _encodeDoubleList(l.zs!);
      if (l.width != 2.0) base['width'] = l.width;
      if (l.dashed) base['dashed'] = true;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case HistogramPlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['xs'] = _encodeDoubleList(l.xs);
      if (l.ys != null) base['ys'] = _encodeDoubleList(l.ys!);
      if (l.bins != 15) base['bins'] = l.bins;
      if (l.density) base['density'] = true;
      if (l.colormap != 'viridis') base['colormap'] = l.colormap;
      if (l.stroke != null) base['stroke'] = l.stroke;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case VectorFieldPlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['expressions'] = [for (final e in l.expressions) e.toString()];
      base['variables'] = l.variables;
      if (l.minX != null) base['minX'] = _finiteOrNull(l.minX);
      if (l.maxX != null) base['maxX'] = _finiteOrNull(l.maxX);
      if (l.minY != null) base['minY'] = _finiteOrNull(l.minY);
      if (l.maxY != null) base['maxY'] = _finiteOrNull(l.maxY);
      if (l.minZ != null) base['minZ'] = _finiteOrNull(l.minZ);
      if (l.maxZ != null) base['maxZ'] = _finiteOrNull(l.maxZ);
      base['grid'] = l.grid;
      if (l.colormap != 'plasma') base['colormap'] = l.colormap;
      if (l.scale != 1.0) base['scale'] = l.scale;
    case ScalarFieldPlotLayer():
      if (l.expr != null) base['expr'] = l.expr.toString();
      if (l.xVariable != null) base['xVariable'] = l.xVariable;
      if (l.yVariable != null) base['yVariable'] = l.yVariable;
      if (l.distribution != null) {
        base['distribution'] = valueToJson(l.distribution!);
      }
      if (l.xs != null) base['xs'] = _encodeDoubleList(l.xs!);
      if (l.ys != null) base['ys'] = _encodeDoubleList(l.ys!);
      if (l.minX != null) base['minX'] = _finiteOrNull(l.minX);
      if (l.maxX != null) base['maxX'] = _finiteOrNull(l.maxX);
      if (l.minY != null) base['minY'] = _finiteOrNull(l.minY);
      if (l.maxY != null) base['maxY'] = _finiteOrNull(l.maxY);
      if (l.grid != 64) base['grid'] = l.grid;
      if (l.colormap != 'viridis') base['colormap'] = l.colormap;
    case ComplexPlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['expr'] = l.expr.toString();
      base['variable'] = l.variable;
      if (l.minX != null) base['minX'] = _finiteOrNull(l.minX);
      if (l.maxX != null) base['maxX'] = _finiteOrNull(l.maxX);
      if (l.minY != null) base['minY'] = _finiteOrNull(l.minY);
      if (l.maxY != null) base['maxY'] = _finiteOrNull(l.maxY);
      if (l.grid != 64) base['grid'] = l.grid;
      if (!l.contours) base['contours'] = false;
      if (l.maxHeight != 25.0) base['maxHeight'] = l.maxHeight;
      if (l.wireframe) base['wireframe'] = true;
    case OdePlotLayer():
      if (l.is3d) base['is3d'] = true;
      base['xs'] = _encodeDoubleList(l.xs);
      base['ys'] = _encodeDoubleList(l.ys);
      if (l.zs != null) base['zs'] = _encodeDoubleList(l.zs!);
      if (l.ts != null) base['ts'] = _encodeDoubleList(l.ts!);
      if (l.stepXs != null) base['stepXs'] = _encodeDoubleList(l.stepXs!);
      if (l.stepYs != null) base['stepYs'] = _encodeDoubleList(l.stepYs!);
      if (l.showSteps) base['showSteps'] = true;
      if (l.method != 'dormandPrince45') base['method'] = l.method;
      if (l.width != 2.0) base['width'] = l.width;
      if (l.dashed) base['dashed'] = true;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case ReferencePlotLayer():
      base['isVertical'] = l.isVertical;
      if (l.value != null) base['value'] = _finiteOrNull(l.value);
      if (l.min != null) base['min'] = _finiteOrNull(l.min);
      if (l.max != null) base['max'] = _finiteOrNull(l.max);
      if (!l.dashed) base['dashed'] = false;
      if (l.width != 1.5) base['width'] = l.width;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case RectanglePlotLayer():
      base['xMin'] = l.xMin;
      base['xMax'] = l.xMax;
      base['yMin'] = l.yMin;
      base['yMax'] = l.yMax;
      if (!l.fill) base['fill'] = false;
      if (l.fillOpacity != 0.2) base['fillOpacity'] = l.fillOpacity;
      if (l.stroke != null) base['stroke'] = l.stroke;
      if (l.width != 2.0) base['width'] = l.width;
      if (l.dashed) base['dashed'] = true;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case CirclePlotLayer():
      base['cx'] = l.cx;
      base['cy'] = l.cy;
      base['radius'] = l.radius;
      if (l.segments != 96) base['segments'] = l.segments;
      if (l.fill) base['fill'] = true;
      if (l.fillOpacity != 0.2) base['fillOpacity'] = l.fillOpacity;
      if (l.stroke != null) base['stroke'] = l.stroke;
      if (l.width != 2.0) base['width'] = l.width;
      if (l.dashed) base['dashed'] = true;
      if (l.yAxis != 'left') base['yAxis'] = l.yAxis;
    case PlanePlotLayer():
      base['a'] = l.a;
      base['b'] = l.b;
      base['c'] = l.c;
      base['d'] = l.d;
      if (l.wireframe) base['wireframe'] = true;
    case BoxPlotLayer():
      base['xMin'] = l.xMin;
      base['xMax'] = l.xMax;
      base['yMin'] = l.yMin;
      base['yMax'] = l.yMax;
      base['zMin'] = l.zMin;
      base['zMax'] = l.zMax;
      if (l.wireframe) base['wireframe'] = true;
    case SpherePlotLayer():
      base['cx'] = l.cx;
      base['cy'] = l.cy;
      base['cz'] = l.cz;
      base['radius'] = l.radius;
      if (l.segments != 32) base['segments'] = l.segments;
      if (l.wireframe) base['wireframe'] = true;
  }
  return base;
}

PlotLayer _plotLayerFromJson(Map<String, Object?> json) {
  final kind = json['kind']! as String;
  final label = json['label'] as String?;
  final color = json['color'] as String?;
  final opacity = (json['opacity'] as num?)?.toDouble() ?? 1.0;
  final visible = json['visible'] as bool? ?? true;
  final is3d = json['is3d'] as bool? ?? false;

  switch (kind) {
    case 'curve':
      return CurvePlotLayer(
        expr: json['expr'] == null ? null : Expr.parse(json['expr']! as String),
        variable: json['variable'] as String?,
        distribution: json['distribution'] == null
            ? null
            : valueFromJson(
                (json['distribution']! as Map).cast<String, Object?>(),
              ) as DistributionValue,
        distributionCurve: json['distributionCurve'] as String? ?? 'pdf',
        minX: (json['minX'] as num?)?.toDouble(),
        maxX: (json['maxX'] as num?)?.toDouble(),
        mode: json['mode'] as String? ?? 'continuous',
        dashed: json['dashed'] as bool? ?? false,
        fill: json['fill'] as bool? ?? false,
        fillColor: json['fillColor'] as String?,
        fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 0.2,
        fillBaseline: (json['fillBaseline'] as num?)?.toDouble() ?? 0.0,
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'surface':
      return SurfacePlotLayer(
        expr: json['expr'] == null ? null : Expr.parse(json['expr']! as String),
        xVariable: json['xVariable'] as String?,
        yVariable: json['yVariable'] as String?,
        distribution: json['distribution'] == null
            ? null
            : valueFromJson(
                (json['distribution']! as Map).cast<String, Object?>(),
              ) as DistributionValue,
        minX: (json['minX'] as num?)?.toDouble(),
        maxX: (json['maxX'] as num?)?.toDouble(),
        minY: (json['minY'] as num?)?.toDouble(),
        maxY: (json['maxY'] as num?)?.toDouble(),
        grid: (json['grid'] as num?)?.toInt() ?? 48,
        colormap: json['colormap'] as String? ?? 'viridis',
        wireframe: json['wireframe'] as bool? ?? false,
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'parametric':
      return ParametricPlotLayer(
        is3d: is3d,
        expressions: [
          for (final s in json['expressions']! as List<Object?>)
            Expr.parse(s! as String),
        ],
        variables: [
          for (final s in json['variables']! as List<Object?>) s! as String,
        ],
        rangeMins:
            _decodeDoubleList(json['rangeMins'] as List<Object?>?) ?? const [],
        rangeMaxs:
            _decodeDoubleList(json['rangeMaxs'] as List<Object?>?) ?? const [],
        grid: (json['grid'] as num?)?.toInt() ?? 48,
        colormap: json['colormap'] as String? ?? 'viridis',
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        dashed: json['dashed'] as bool? ?? false,
        wireframe: json['wireframe'] as bool? ?? false,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'polar':
      return PolarPlotLayer(
        is3d: is3d,
        radius: Expr.parse(json['radius']! as String),
        variables: [
          for (final s in json['variables']! as List<Object?>) s! as String,
        ],
        rangeMins:
            _decodeDoubleList(json['rangeMins'] as List<Object?>?) ?? const [],
        rangeMaxs:
            _decodeDoubleList(json['rangeMaxs'] as List<Object?>?) ?? const [],
        spherical: json['spherical'] as bool? ?? true,
        grid: (json['grid'] as num?)?.toInt() ?? 48,
        colormap: json['colormap'] as String? ?? 'viridis',
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        dashed: json['dashed'] as bool? ?? false,
        wireframe: json['wireframe'] as bool? ?? false,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'scatter':
      return ScatterPlotLayer(
        is3d: is3d,
        xs: _decodeDoubleList(json['xs'] as List<Object?>?) ?? const [],
        ys: _decodeDoubleList(json['ys'] as List<Object?>?) ?? const [],
        zs: _decodeDoubleList(json['zs'] as List<Object?>?),
        colors: (json['colors'] as List<Object?>?)
            ?.map((e) => e! as String)
            .toList(),
        colormap: json['colormap'] as String?,
        colorValues: _decodeDoubleList(json['colorValues'] as List<Object?>?),
        size: (json['size'] as num?)?.toDouble() ?? 4.0,
        sizes: _decodeDoubleList(json['sizes'] as List<Object?>?),
        opacities: _decodeDoubleList(json['opacities'] as List<Object?>?),
        shape: json['shape'] as String? ?? 'circle',
        stroke: json['stroke'] as String?,
        labels: (json['labels'] as List<Object?>?)
            ?.map((e) => e as String?)
            .toList(),
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'line':
      return LinePlotLayer(
        is3d: is3d,
        xs: _decodeDoubleList(json['xs'] as List<Object?>?) ?? const [],
        ys: _decodeDoubleList(json['ys'] as List<Object?>?) ?? const [],
        zs: _decodeDoubleList(json['zs'] as List<Object?>?),
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        dashed: json['dashed'] as bool? ?? false,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'histogram':
      return HistogramPlotLayer(
        is3d: is3d,
        xs: _decodeDoubleList(json['xs'] as List<Object?>?) ?? const [],
        ys: _decodeDoubleList(json['ys'] as List<Object?>?),
        bins: (json['bins'] as num?)?.toInt() ?? 15,
        density: json['density'] as bool? ?? false,
        colormap: json['colormap'] as String? ?? 'viridis',
        stroke: json['stroke'] as String?,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'vectorField':
      return VectorFieldPlotLayer(
        is3d: is3d,
        expressions: [
          for (final s in json['expressions']! as List<Object?>)
            Expr.parse(s! as String),
        ],
        variables: [
          for (final s in json['variables']! as List<Object?>) s! as String,
        ],
        minX: (json['minX'] as num?)?.toDouble(),
        maxX: (json['maxX'] as num?)?.toDouble(),
        minY: (json['minY'] as num?)?.toDouble(),
        maxY: (json['maxY'] as num?)?.toDouble(),
        minZ: (json['minZ'] as num?)?.toDouble(),
        maxZ: (json['maxZ'] as num?)?.toDouble(),
        grid: (json['grid'] as num?)?.toInt() ?? (is3d ? 6 : 18),
        colormap: json['colormap'] as String? ?? 'plasma',
        scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'scalarField':
      return ScalarFieldPlotLayer(
        expr: json['expr'] == null ? null : Expr.parse(json['expr']! as String),
        xVariable: json['xVariable'] as String?,
        yVariable: json['yVariable'] as String?,
        distribution: json['distribution'] == null
            ? null
            : valueFromJson(
                (json['distribution']! as Map).cast<String, Object?>(),
              ) as DistributionValue,
        xs: _decodeDoubleList(json['xs'] as List<Object?>?),
        ys: _decodeDoubleList(json['ys'] as List<Object?>?),
        minX: (json['minX'] as num?)?.toDouble(),
        maxX: (json['maxX'] as num?)?.toDouble(),
        minY: (json['minY'] as num?)?.toDouble(),
        maxY: (json['maxY'] as num?)?.toDouble(),
        grid: (json['grid'] as num?)?.toInt() ?? 64,
        colormap: json['colormap'] as String? ?? 'viridis',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'complex':
      return ComplexPlotLayer(
        is3d: is3d,
        expr: Expr.parse(json['expr']! as String),
        variable: json['variable']! as String,
        minX: (json['minX'] as num?)?.toDouble(),
        maxX: (json['maxX'] as num?)?.toDouble(),
        minY: (json['minY'] as num?)?.toDouble(),
        maxY: (json['maxY'] as num?)?.toDouble(),
        grid: (json['grid'] as num?)?.toInt() ?? 64,
        contours: json['contours'] as bool? ?? true,
        maxHeight: (json['maxHeight'] as num?)?.toDouble() ?? 25.0,
        wireframe: json['wireframe'] as bool? ?? false,
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'ode':
      return OdePlotLayer(
        is3d: is3d,
        xs: _decodeDoubleList(json['xs'] as List<Object?>?) ?? const [],
        ys: _decodeDoubleList(json['ys'] as List<Object?>?) ?? const [],
        zs: _decodeDoubleList(json['zs'] as List<Object?>?),
        ts: _decodeDoubleList(json['ts'] as List<Object?>?),
        stepXs: _decodeDoubleList(json['stepXs'] as List<Object?>?),
        stepYs: _decodeDoubleList(json['stepYs'] as List<Object?>?),
        showSteps: json['showSteps'] as bool? ?? false,
        method: json['method'] as String? ?? 'dormandPrince45',
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        dashed: json['dashed'] as bool? ?? false,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'reference':
      return ReferencePlotLayer(
        isVertical: json['isVertical'] as bool? ?? true,
        value: (json['value'] as num?)?.toDouble(),
        min: (json['min'] as num?)?.toDouble(),
        max: (json['max'] as num?)?.toDouble(),
        dashed: json['dashed'] as bool? ?? true,
        width: (json['width'] as num?)?.toDouble() ?? 1.5,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'rectangle':
      return RectanglePlotLayer(
        xMin: (json['xMin']! as num).toDouble(),
        xMax: (json['xMax']! as num).toDouble(),
        yMin: (json['yMin']! as num).toDouble(),
        yMax: (json['yMax']! as num).toDouble(),
        fill: json['fill'] as bool? ?? true,
        fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 0.2,
        stroke: json['stroke'] as String?,
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        dashed: json['dashed'] as bool? ?? false,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'circle':
      return CirclePlotLayer(
        cx: (json['cx'] as num?)?.toDouble() ?? 0.0,
        cy: (json['cy'] as num?)?.toDouble() ?? 0.0,
        radius: (json['radius']! as num).toDouble(),
        segments: (json['segments'] as num?)?.toInt() ?? 96,
        fill: json['fill'] as bool? ?? false,
        fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 0.2,
        stroke: json['stroke'] as String?,
        width: (json['width'] as num?)?.toDouble() ?? 2.0,
        dashed: json['dashed'] as bool? ?? false,
        yAxis: json['yAxis'] as String? ?? 'left',
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'plane':
      return PlanePlotLayer(
        a: (json['a']! as num).toDouble(),
        b: (json['b']! as num).toDouble(),
        c: (json['c']! as num).toDouble(),
        d: (json['d']! as num).toDouble(),
        wireframe: json['wireframe'] as bool? ?? false,
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'box':
      return BoxPlotLayer(
        xMin: (json['xMin']! as num).toDouble(),
        xMax: (json['xMax']! as num).toDouble(),
        yMin: (json['yMin']! as num).toDouble(),
        yMax: (json['yMax']! as num).toDouble(),
        zMin: (json['zMin']! as num).toDouble(),
        zMax: (json['zMax']! as num).toDouble(),
        wireframe: json['wireframe'] as bool? ?? false,
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    case 'sphere':
      return SpherePlotLayer(
        cx: (json['cx'] as num?)?.toDouble() ?? 0.0,
        cy: (json['cy'] as num?)?.toDouble() ?? 0.0,
        cz: (json['cz'] as num?)?.toDouble() ?? 0.0,
        radius: (json['radius']! as num).toDouble(),
        segments: (json['segments'] as num?)?.toInt() ?? 32,
        wireframe: json['wireframe'] as bool? ?? false,
        label: label,
        color: color,
        opacity: opacity,
        visible: visible,
      );
    default:
      throw FormatException('Unknown PlotLayer kind: $kind');
  }
}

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
