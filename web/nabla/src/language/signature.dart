import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/symbolic.dart';

import '../model/value.dart';
import 'ast.dart';

/// Expected parameter type for declarative command & function binding.
enum ParamType {
  any,
  expr,
  symbol,
  equation,
  number,
  integer,
  string,
  boolean,
  range,
  vector,
  matrix,
  exprList,
  symbolList,
  rangeList,
  distribution,
}

/// Specification of a single positional or named parameter.
final class ParamSpec {
  const new positional(
    this.name, {
    this.type = ParamType.expr,
    this.enumValues,
    this.doc = '',
  }) : isPositional = true,
       isRequired = true,
       defaultValue = null,
       scopedSymbols = const [];

  const new optional(
    this.name, {
    this.type = ParamType.expr,
    this.defaultValue,
    this.enumValues,
    this.doc = '',
  }) : isPositional = true,
       isRequired = false,
       scopedSymbols = const [];

  const new named(
    this.name, {
    this.type = ParamType.any,
    bool required = false,
    this.defaultValue,
    this.enumValues,
    this.scopedSymbols = const [],
    this.doc = '',
  }) : isPositional = false,
       isRequired = required;

  final String name;
  final ParamType type;
  final bool isPositional;
  final bool isRequired;
  final Object? defaultValue;
  final List<String>? enumValues;
  final List<String> scopedSymbols;
  final String doc;
}

/// Declarative signature for a command or function.
final class FunctionSignature {
  const new({
    this.positional = const [],
    this.named = const [],
    this.variadic = false,
    this.variadicType = ParamType.any,
  });

  final List<ParamSpec> positional;
  final List<ParamSpec> named;
  final bool variadic;
  final ParamType variadicType;

  /// Formats a human-readable signature string such as
  /// `curve(target, [variable], {x: -10..10})`.
  String format(String name) {
    final parts = <String>[];
    for (final p in positional) {
      final enumVals = p.enumValues;
      final label = (enumVals != null && enumVals.isNotEmpty)
          ? '${p.name}: ${_formatEnum(enumVals)}'
          : p.name;
      parts.add(p.isRequired ? label : '[$label]');
    }
    if (variadic) {
      parts.add('...');
    }
    if (named.isNotEmpty) {
      final namedParts = [
        for (final n in named)
          if (n.enumValues != null && n.enumValues!.isNotEmpty)
            '${n.name}: ${_formatEnum(n.enumValues!)}'
          else if (n.defaultValue != null)
            '${n.name}: ${_formatDefault(n.defaultValue!)}'
          else
            n.name,
      ];
      parts.add('{${namedParts.join(', ')}}');
    }
    return '$name(${parts.join(', ')})';
  }

  static String _formatEnum(List<String> values) =>
      values.map((v) => "'$v'").join(' | ');

  static String _formatDefault(Object value) {
    if (value is NumericRange) {
      return value.toString();
    }
    if (value is double &&
        value.isFinite &&
        value == value.truncateToDouble()) {
      return value.toInt().toString();
    }
    return value.toString();
  }
}

/// Error thrown when arguments fail signature validation.
final class ArgumentBindingException implements Exception {
  const new(this.message, {this.offset, this.suggestion});

  final String message;
  final int? offset;
  final String? suggestion;

  @override
  String toString() => 'ArgumentBindingException: $message';
}

/// Typed view over bound positional, named, and variadic arguments.
final class BoundArgs {
  const new(this._values, this.rest);

  final Map<String, Object?> _values;
  final List<Object?> rest;

  /// Returns `true` if a non-null argument was bound for [name].
  bool has(String name) => _values[name] != null;

  /// Returns the raw bound value for [name], or `null` if omitted.
  Object? raw(String name) => _values[name];

  /// Returns the symbolic [Expr] bound to [name].
  Expr expr(String name) {
    final v = _values[name];
    if (v is Expr) return v;
    if (v is ExprValue) return v.expr;
    throw ArgumentBindingException("Expected expression for '$name'");
  }

  /// Returns the optional symbolic [Expr] bound to [name], or `null`.
  Expr? exprOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is Expr) return v;
    if (v is ExprValue) return v.expr;
    throw ArgumentBindingException("Expected expression for '$name'");
  }

  /// Returns the variable symbol name bound to [name].
  String symbol(String name) {
    final v = _values[name];
    if (v is String) return v;
    throw ArgumentBindingException("Expected symbol name for '$name'");
  }

  /// Returns the optional variable symbol name bound to [name], or `null`.
  String? symbolOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is String) return v;
    throw ArgumentBindingException("Expected symbol name for '$name'");
  }

  /// Returns the numeric `double` bound to [name].
  double number(String name) {
    final v = _values[name];
    if (v is double) return v;
    if (v is int) return v.toDouble();
    throw ArgumentBindingException("Expected number for '$name'");
  }

  /// Returns the optional numeric `double` bound to [name], or `null`.
  double? numberOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    throw ArgumentBindingException("Expected number for '$name'");
  }

  /// Returns the integer bound to [name].
  int integer(String name) {
    final v = _values[name];
    if (v is int) return v;
    if (v is BigInt) {
      throw ArgumentBindingException(
        "Argument '$name' exceeds safe integer range",
      );
    }
    if (v is double && v % 1 == 0) return v.toInt();
    throw ArgumentBindingException("Expected integer for '$name'");
  }

  /// Returns the optional integer bound to [name], or `null`.
  int? integerOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is int) return v;
    if (v is BigInt) {
      throw ArgumentBindingException(
        "Argument '$name' exceeds safe integer range",
      );
    }
    if (v is double && v % 1 == 0) return v.toInt();
    throw ArgumentBindingException("Expected integer for '$name'");
  }

  /// Returns the arbitrary-precision [IntegerNumber] bound to [name].
  IntegerNumber integerNumber(String name) {
    final v = _values[name];
    if (v is int) return IntegerNumber.of(v);
    if (v is BigInt) return IntegerNumber(v);
    if (v is double && v % 1 == 0) return IntegerNumber.of(v.toInt());
    throw ArgumentBindingException("Expected integer for '$name'");
  }

  /// Returns the string bound to [name].
  String string(String name) {
    final v = _values[name];
    if (v is String) return v;
    throw ArgumentBindingException("Expected string for '$name'");
  }

  /// Returns the optional string bound to [name], or `null`.
  String? stringOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is String) return v;
    throw ArgumentBindingException("Expected string for '$name'");
  }

  /// Returns the boolean bound to [name].
  bool boolean(String name) {
    final v = _values[name];
    if (v is bool) return v;
    throw ArgumentBindingException("Expected boolean for '$name'");
  }

  /// Returns the optional boolean bound to [name], or `null`.
  bool? booleanOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is bool) return v;
    throw ArgumentBindingException("Expected boolean for '$name'");
  }

  /// Returns the symbolic [Matrix] bound to [name].
  Matrix<Expr> matrix(String name) {
    final v = _values[name];
    if (v is Matrix<Expr>) return v;
    if (v is MatrixValue) return v.matrix;
    throw ArgumentBindingException("Expected matrix for '$name'");
  }

  /// Returns the symbolic [Vector] bound to [name].
  Vector<Expr> vector(String name) {
    final v = _values[name];
    if (v is Vector<Expr>) return v;
    if (v is VectorValue) return v.vector;
    throw ArgumentBindingException("Expected vector for '$name'");
  }

  /// Returns the list of symbolic [Expr] values bound to [name].
  List<Expr> exprList(String name) {
    final v = _values[name];
    if (v is List<Expr>) return v;
    throw ArgumentBindingException("Expected list of expressions for '$name'");
  }

  /// Returns the list of symbol names bound to [name].
  List<String> symbolList(String name) {
    final v = _values[name];
    if (v is List<String>) return v;
    throw ArgumentBindingException("Expected list of symbols for '$name'");
  }

  /// Returns the symbolic [RangeValue] bound to [name].
  RangeValue range(String name) {
    final r = rangeOrNull(name);
    if (r == null) {
      throw ArgumentBindingException("Expected range for '$name'");
    }
    return r;
  }

  /// Returns the optional symbolic [RangeValue] bound to [name], or `null`.
  RangeValue? rangeOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is RangeValue) return v;
    if (v is NumericRange) {
      return RangeValue(
        RealNumber.fromDouble(v.start),
        RealNumber.fromDouble(v.end),
      );
    }
    throw ArgumentBindingException("Expected range for '$name'");
  }

  /// Returns the numeric `(start, end)` bounds for [name].
  ({double start, double end}) numericRange(
    String name, {
    bool allowInfinite = false,
    bool requireOrdered = true,
  }) {
    final bounds = numericRangeOrNull(
      name,
      allowInfinite: allowInfinite,
      requireOrdered: requireOrdered,
    );
    if (bounds == null) {
      throw ArgumentBindingException("Expected numeric range for '$name'");
    }
    return bounds;
  }

  /// Returns the optional numeric `(start, end)` bounds for [name], or `null`.
  ({double start, double end})? numericRangeOrNull(
    String name, {
    bool allowInfinite = false,
    bool requireOrdered = true,
  }) {
    final v = _values[name];
    if (v == null) return null;
    final ({double start, double end}) bounds;
    if (v is NumericRange) {
      if (!allowInfinite && (!v.start.isFinite || !v.end.isFinite)) {
        throw ArgumentBindingException(
          "Range endpoints for '$name' must be finite",
        );
      }
      bounds = (start: v.start, end: v.end);
    } else if (v is RangeValue) {
      final converted = v.toNumericBounds(allowInfinite: allowInfinite);
      if (converted == null) {
        throw ArgumentBindingException(
          "Range endpoints for '$name' must be real numbers",
        );
      }
      bounds = converted;
    } else {
      throw ArgumentBindingException("Expected numeric range for '$name'");
    }
    if (requireOrdered && bounds.start >= bounds.end) {
      throw ArgumentBindingException(
        "Range '$name' must have start < end (got ${PlotValue.formatBound(bounds.start)}..${PlotValue.formatBound(bounds.end)})",
      );
    }
    return bounds;
  }

  /// Returns the optional list of [RangeValue] bounds for [name], or `null`.
  List<RangeValue>? rangeListOrNull(String name) {
    final v = _values[name];
    if (v == null) return null;
    if (v is List<RangeValue>) return v;
    throw ArgumentBindingException("Expected list of ranges for '$name'");
  }

  /// Returns the [DistributionValue] bound to [name].
  DistributionValue distribution(String name) {
    final v = _values[name];
    if (v is DistributionValue) return v;
    throw ArgumentBindingException(
      "Expected probability distribution for '$name'",
    );
  }
}

/// Callback used by [ArgumentBinder] to evaluate an argument AST node.
typedef NodeEvaluator = NablaValue Function(
  NablaNode node, {
  Set<String> boundSymbols,
});

/// Binds raw [CallNode] positional & named arguments against a
/// [FunctionSignature].
abstract final class ArgumentBinder {
  /// Validates and binds [positionalArgs] and [namedArgs] against [sig].
  static BoundArgs bind(
    String callName,
    FunctionSignature sig,
    List<NablaNode> positionalArgs,
    List<NamedArg> namedArgs,
    NodeEvaluator eval, {
    int? callOffset,
  }) {
    final minPos = sig.positional.where((p) => p.isRequired).length;
    final maxPos = sig.positional.length;

    if (positionalArgs.length < minPos) {
      throw ArgumentBindingException(
        '$callName expects at least $minPos positional argument(s), '
        'got ${positionalArgs.length}. Signature: ${sig.format(callName)}',
        offset: callOffset,
      );
    }
    if (!sig.variadic && positionalArgs.length > maxPos) {
      throw ArgumentBindingException(
        '$callName expects at most $maxPos positional argument(s), '
        'got ${positionalArgs.length}. Signature: ${sig.format(callName)}',
        offset: positionalArgs[maxPos].offset,
      );
    }

    // Collect symbol names from positional symbol/symbolList arguments so
    // earlier `expr` args can treat them as free variables (e.g. derivative(x^2, x)).
    final scopedSymbols = <String>{};
    final preEvaluated = <int, NablaValue>{};
    final preEvaluatedElements = <int, List<NablaValue?>>{};
    for (
      var i = 0;
      i < positionalArgs.length && i < sig.positional.length;
      i++
    ) {
      final spec = sig.positional[i];
      final node = positionalArgs[i];
      if (spec.type == ParamType.symbol && node is SymbolNode) {
        scopedSymbols.add(node.name);
      } else if (spec.type == ParamType.symbolList) {
        if (node is VectorLiteralNode) {
          final cached = List<NablaValue?>.filled(node.elements.length, null);
          for (var j = 0; j < node.elements.length; j++) {
            final el = node.elements[j];
            if (el is SymbolNode) {
              scopedSymbols.add(el.name);
            } else {
              final resolvedEl = eval(el, boundSymbols: const {});
              cached[j] = resolvedEl;
              if (resolvedEl case StringValue(:final value)
                  when value.isNotEmpty) {
                scopedSymbols.add(value);
              } else if (resolvedEl case ExprValue(
                expr: Variable(name: final v),
              )) {
                scopedSymbols.add(v);
              }
            }
          }
          preEvaluatedElements[i] = cached;
        } else {
          final resolved = eval(node, boundSymbols: const {});
          preEvaluated[i] = resolved;
          if (resolved is ListValue) {
            for (final el in resolved.elements) {
              if (el case StringValue(:final value) when value.isNotEmpty) {
                scopedSymbols.add(value);
              } else if (el case ExprValue(expr: Variable(name: final v))) {
                scopedSymbols.add(v);
              }
            }
          } else if (resolved is VectorValue) {
            for (var k = 0; k < resolved.vector.length; k++) {
              if (resolved.vector.getUnchecked(k) case Variable(
                name: final v,
              )) {
                scopedSymbols.add(v);
              }
            }
          } else if (resolved case StringValue(:final value)
              when value.isNotEmpty) {
            scopedSymbols.add(value);
          } else if (node is SymbolNode) {
            scopedSymbols.add(node.name);
          }
        }
      }
    }

    final bound = <String, Object?>{};
    final rest = <Object?>[];

    for (var i = 0; i < positionalArgs.length; i++) {
      final node = positionalArgs[i];
      if (i < sig.positional.length) {
        final spec = sig.positional[i];
        bound[spec.name] = _convertArg(
          spec.name,
          spec.type,
          node,
          eval,
          scopedSymbols,
          enumValues: spec.enumValues,
          preEvaluated: preEvaluated[i],
          preEvaluatedElements: preEvaluatedElements[i],
        );
      } else {
        rest.add(
          _convertArg(
            'arg${i + 1}',
            sig.variadicType,
            node,
            eval,
            scopedSymbols,
          ),
        );
      }
    }

    // Fill omitted optional positional defaults
    for (var i = positionalArgs.length; i < sig.positional.length; i++) {
      final spec = sig.positional[i];
      bound[spec.name] = spec.defaultValue;
    }

    // Bind named arguments
    final namedMap = {for (final n in sig.named) n.name: n};
    for (final arg in namedArgs) {
      final spec = namedMap[arg.name];
      if (spec == null) {
        final suggestion = _closestMatch(arg.name, namedMap.keys);
        final hint = suggestion != null ? " Did you mean '$suggestion'?" : '';
        throw ArgumentBindingException(
          "Unknown named argument '${arg.name}' for $callName.$hint",
          offset: arg.offset,
          suggestion: suggestion,
        );
      }
      final argScoped = spec.scopedSymbols.isEmpty
          ? scopedSymbols
          : {...scopedSymbols, ...spec.scopedSymbols};
      bound[spec.name] = _convertArg(
        spec.name,
        spec.type,
        arg.value,
        eval,
        argScoped,
        enumValues: spec.enumValues,
      );
    }

    // Check required named args and fill defaults
    for (final spec in sig.named) {
      if (!bound.containsKey(spec.name)) {
        if (spec.isRequired) {
          throw ArgumentBindingException(
            "Missing required named argument '${spec.name}' for $callName",
            offset: callOffset,
          );
        }
        bound[spec.name] = spec.defaultValue;
      }
    }

    return BoundArgs(bound, rest);
  }

  static Object? _convertArg(
    String name,
    ParamType type,
    NablaNode node,
    NodeEvaluator eval,
    Set<String> scopedSymbols, {
    List<String>? enumValues,
    NablaValue? preEvaluated,
    List<NablaValue?>? preEvaluatedElements,
  }) {
    switch (type) {
      case ParamType.symbol:
        if (node is SymbolNode) return node.name;
        if (node is ExprLeafNode && node.expr is Variable) {
          return (node.expr as Variable).name;
        }
        // Allow constants like `e` or `i` if used as dummy variable
        if (node is ExprLeafNode) {
          if (node.expr == Constant.e) return 'e';
          if (node.expr == ComplexNumber.i) return 'i';
        }
        throw ArgumentBindingException(
          "Argument '$name' must be a variable symbol",
          offset: node.offset,
        );

      case ParamType.symbolList:
        if (node is VectorLiteralNode) {
          return [
            for (var j = 0; j < node.elements.length; j++)
              if (node.elements[j] case SymbolNode(:final name))
                name
              else
                _extractSymbolName(
                  preEvaluatedElements?[j] ??
                      eval(node.elements[j], boundSymbols: scopedSymbols),
                  name: name,
                  offset: node.elements[j].offset,
                ),
          ];
        }
        final evaluated = preEvaluated ?? eval(node, boundSymbols: const {});
        if (evaluated is ListValue) {
          return [
            for (final el in evaluated.elements)
              _extractSymbolName(el, name: name, offset: node.offset),
          ];
        }
        if (evaluated is VectorValue) {
          return [
            for (var k = 0; k < evaluated.vector.length; k++)
              _extractSymbolName(
                ExprValue(evaluated.vector.getUnchecked(k)),
                name: name,
                offset: node.offset,
              ),
          ];
        }
        if (evaluated case StringValue(:final value) when value.isNotEmpty) {
          return <String>[value];
        }
        if (node is SymbolNode) return <String>[node.name];
        throw ArgumentBindingException(
          "Argument '$name' must be a symbol or list of symbols",
          offset: node.offset,
        );

      case ParamType.equation:
        // Keep equation LHS/RHS evaluated with scoped symbols
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is ExprValue) return val.expr;
        throw ArgumentBindingException(
          "Argument '$name' must be an equation or expression",
          offset: node.offset,
        );

      case ParamType.expr:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is ExprValue) return val.expr;
        if (val is SeriesValue) return val.exprWithOrder;
        throw ArgumentBindingException(
          "Argument '$name' must be a symbolic expression (got ${val.kind})",
          offset: node.offset,
        );

      case ParamType.exprList:
        if (node is VectorLiteralNode) {
          final out = <Expr>[];
          for (final el in node.elements) {
            final val = eval(el, boundSymbols: scopedSymbols);
            if (val is ExprValue) {
              out.add(val.expr);
            } else {
              throw ArgumentBindingException(
                "All elements of '$name' must be expressions",
                offset: el.offset,
              );
            }
          }
          return out;
        }
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is ExprValue) return <Expr>[val.expr];
        if (val is VectorValue) {
          return [
            for (var i = 0; i < val.vector.length; i++)
              val.vector.getUnchecked(i),
          ];
        }
        if (val is ListValue) {
          return [
            for (final el in val.elements)
              if (el is ExprValue)
                el.expr
              else
                throw ArgumentBindingException(
                  "All elements of '$name' must be expressions",
                  offset: node.offset,
                ),
          ];
        }
        throw ArgumentBindingException(
          "Argument '$name' must be an expression or list of expressions",
          offset: node.offset,
        );

      case ParamType.number:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is ExprValue) {
          final numVal = exprToDouble(val.expr, allowInfinite: true);
          if (numVal != null) return numVal;
        }
        throw ArgumentBindingException(
          "Argument '$name' must evaluate to a real number",
          offset: node.offset,
        );

      case ParamType.integer:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is ExprValue) {
          if (val.expr case final IntegerNumber n) return n.asInt ?? n.value;
        }
        throw ArgumentBindingException(
          "Argument '$name' must be an integer",
          offset: node.offset,
        );

      case ParamType.string:
        final val = eval(node, boundSymbols: scopedSymbols);
        final String s;
        if (val is StringValue) {
          s = val.value;
        } else {
          throw ArgumentBindingException(
            "Argument '$name' must be a string",
            offset: node.offset,
          );
        }
        if (enumValues != null && !enumValues.contains(s)) {
          final suggestion = _closestMatch(s, enumValues);
          final hint = suggestion != null ? " Did you mean '$suggestion'?" : '';
          throw ArgumentBindingException(
            "Invalid value '$s' for '$name'. Expected one of: ${enumValues.join(', ')}.$hint",
            offset: node.offset,
            suggestion: suggestion,
          );
        }
        return s;

      case ParamType.boolean:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is BoolValue) return val.value;
        throw ArgumentBindingException(
          "Argument '$name' must be a boolean (true or false)",
          offset: node.offset,
        );

      case ParamType.vector:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is VectorValue) return val.vector;
        throw ArgumentBindingException(
          "Argument '$name' must be a vector",
          offset: node.offset,
        );

      case ParamType.matrix:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is MatrixValue) return val.matrix;
        throw ArgumentBindingException(
          "Argument '$name' must be a matrix",
          offset: node.offset,
        );

      case ParamType.range:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is RangeValue) return val;
        throw ArgumentBindingException(
          "Argument '$name' must be a range (e.g. -2..2)",
          offset: node.offset,
        );

      case ParamType.rangeList:
        if (node is VectorLiteralNode) {
          final out = <RangeValue>[];
          for (final el in node.elements) {
            final val = eval(el, boundSymbols: scopedSymbols);
            if (val is RangeValue) {
              out.add(val);
            } else {
              throw ArgumentBindingException(
                "All elements of '$name' must be ranges (e.g. 0..1)",
                offset: el.offset,
              );
            }
          }
          return out;
        }
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is RangeValue) return <RangeValue>[val];
        if (val is ListValue) {
          return [
            for (final el in val.elements)
              if (el is RangeValue)
                el
              else
                throw ArgumentBindingException(
                  "All elements of '$name' must be ranges (e.g. 0..1)",
                  offset: node.offset,
                ),
          ];
        }
        throw ArgumentBindingException(
          "Argument '$name' must be a range or list of ranges",
          offset: node.offset,
        );

      case ParamType.distribution:
        final val = eval(node, boundSymbols: scopedSymbols);
        if (val is DistributionValue) return val;
        throw ArgumentBindingException(
          "Argument '$name' must be a probability distribution (got ${val.kind})",
          offset: node.offset,
        );

      case ParamType.any:
        return eval(node, boundSymbols: scopedSymbols);
    }
  }

  static String _extractSymbolName(
    NablaValue val, {
    required String name,
    required int offset,
  }) => switch (val) {
    StringValue(:final value) when value.isNotEmpty => value,
    ExprValue(expr: Variable(name: final v)) => v,
    _ => throw ArgumentBindingException(
      "All elements of '$name' must be variable symbols",
      offset: offset,
    ),
  };

  static String? _closestMatch(String input, Iterable<String> candidates) {
    String? best;
    var bestDist = 3; // Max edit distance threshold
    for (final c in candidates) {
      final d = _levenshtein(input.toLowerCase(), c.toLowerCase());
      if (d < bestDist) {
        bestDist = d;
        best = c;
      }
    }
    return best;
  }

  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (j) => j);
    var curr = List<int>.filled(b.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[b.length];
  }
}
