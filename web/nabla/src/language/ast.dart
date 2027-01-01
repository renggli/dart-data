import 'package:data/symbolic.dart';

/// Top-level statement in a notebook math cell.
sealed class NablaStatement {
  const new();

  int get offset;
}

/// Variable assignment statement: `x := expr`.
final class AssignmentStatement extends NablaStatement {
  const new(this.name, this.value, {required this.offset});

  final String name;
  final NablaNode value;

  @override
  final int offset;

  @override
  String toString() => '$name := $value';
}

/// Passing convention of a parameter in a [FunctionDefStatement].
enum ParamKind {
  /// Required positional parameter (`x`).
  positional,

  /// Optional positional parameter (`[a = 1, b = 2]`).
  optionalPositional,

  /// Named parameter (`{scale = 2, offset = 0}`).
  named,
}

/// Parameter definition in a [FunctionDefStatement].
final class ParamDef {
  const new(this.name, {this.kind = ParamKind.positional, this.defaultExpr});

  final String name;
  final ParamKind kind;
  final NablaNode? defaultExpr;

  /// Formats a single parameter item without enclosing group delimiters.
  String formatItem() => defaultExpr == null ? name : '$name = $defaultExpr';

  @override
  String toString() => switch (kind) {
    ParamKind.positional => name,
    ParamKind.optionalPositional => '[${formatItem()}]',
    ParamKind.named => '{${formatItem()}}',
  };
}

/// Formats [params] in grouped Dart-style parameter list syntax, e.g.
/// `x, [a = 1, b = 2], {scale = 2, offset = 0}`.
String formatParamDefs(List<ParamDef> params) {
  final req = <String>[];
  final opt = <String>[];
  final named = <String>[];
  for (final p in params) {
    switch (p.kind) {
      case ParamKind.positional:
        req.add(p.name);
      case ParamKind.optionalPositional:
        opt.add(p.formatItem());
      case ParamKind.named:
        named.add(p.formatItem());
    }
  }
  return [
    ...req,
    if (opt.isNotEmpty) '[${opt.join(', ')}]',
    if (named.isNotEmpty) '{${named.join(', ')}}',
  ].join(', ');
}

/// User-defined function statement:
/// `f(x, [a = 1, b = 2], {scale = 2, offset = 0}) := body`.
final class FunctionDefStatement extends NablaStatement {
  const new(this.name, this.params, this.body, {required this.offset});

  final String name;
  final List<ParamDef> params;
  final NablaNode body;

  @override
  final int offset;

  @override
  String toString() => '$name(${formatParamDefs(params)}) := $body';
}

/// Expression or command evaluation statement.
final class EvalStatement extends NablaStatement {
  const new(this.node);

  final NablaNode node;

  @override
  int get offset => node.offset;

  @override
  String toString() => '$node';
}

/// Multiple semicolon- or newline-separated statements in one cell.
final class MultiStatement extends NablaStatement {
  const new(this.statements, {required this.offset});

  final List<NablaStatement> statements;

  @override
  final int offset;

  @override
  String toString() => statements.join('; ');
}

/// Named argument in a [CallNode]: `name: value`.
final class NamedArg {
  const new(this.name, this.value, {required this.offset});

  final String name;
  final NablaNode value;
  final int offset;

  @override
  String toString() => '$name: $value';
}

/// Expression AST node for the notebook language.
sealed class NablaNode {
  const new(this.offset);

  final int offset;
}

/// Literal symbolic [Expr] leaf (number or constant).
final class ExprLeafNode extends NablaNode {
  const new(this.expr, int offset) : super(offset);

  final Expr expr;

  @override
  String toString() => '$expr';
}

/// String literal node: `'...'` or `"..."`.
final class StringLiteralNode extends NablaNode {
  const new(this.value, int offset) : super(offset);

  final String value;

  @override
  String toString() => "'$value'";
}

/// Boolean literal node: `true` or `false`.
final class BoolLiteralNode extends NablaNode {
  const new(this.value, int offset) : super(offset);

  final bool value;

  @override
  String toString() => value ? 'true' : 'false';
}

/// Identifier / symbol reference node.
final class SymbolNode extends NablaNode {
  const new(this.name, int offset) : super(offset);

  final String name;

  @override
  String toString() => name;
}

/// Result reference node: `r[n]` or `r[-n]`.
final class ResultRefNode extends NablaNode {
  const new(this.index, int offset) : super(offset);

  final int index;

  @override
  String toString() => 'r[$index]';
}

/// Vector literal node: `[a, b, c]`.
final class VectorLiteralNode extends NablaNode {
  const new(this.elements, int offset) : super(offset);

  final List<NablaNode> elements;

  @override
  String toString() => '[${elements.join(', ')}]';
}

/// Matrix literal node: `[[a, b], [c, d]]`.
final class MatrixLiteralNode extends NablaNode {
  const new(this.rows, int offset) : super(offset);

  final List<List<NablaNode>> rows;

  @override
  String toString() => '[${rows.map((r) => '[${r.join(', ')}]').join(', ')}]';
}

/// Function or command call node with positional and named arguments.
final class CallNode extends NablaNode {
  const new(this.name, this.positionalArgs, this.namedArgs, int offset)
    : super(offset);

  final String name;
  final List<NablaNode> positionalArgs;
  final List<NamedArg> namedArgs;

  @override
  String toString() {
    final parts = [
      for (final p in positionalArgs) '$p',
      for (final n in namedArgs) '$n',
    ];
    return '$name(${parts.join(', ')})';
  }
}

/// Prefix unary operation (`-`, `not`, `√`).
final class UnaryOpNode extends NablaNode {
  const new(this.op, this.operand, int offset) : super(offset);

  final String op;
  final NablaNode operand;

  @override
  String toString() => '$op$operand';
}

/// Postfix unary operation (`!`).
final class PostfixOpNode extends NablaNode {
  const new(this.op, this.operand, int offset) : super(offset);

  final String op;
  final NablaNode operand;

  @override
  String toString() => '$operand$op';
}

/// Postfix indexing operation (`target[i]` or `target[r, c]`).
final class IndexNode extends NablaNode {
  const new(this.target, this.indices, int offset) : super(offset);

  final NablaNode target;
  final List<NablaNode> indices;

  @override
  String toString() => '$target[${indices.join(', ')}]';
}

/// Infix binary operation (`+`, `-`, `*`, `/`, `^`, `=`, `<`, `<=`, `>`, `>=`, `!=`).
final class BinaryOpNode extends NablaNode {
  const new(this.op, this.left, this.right, int offset) : super(offset);

  final String op;
  final NablaNode left;
  final NablaNode right;

  @override
  String toString() => '($left $op $right)';
}

/// Range literal node (`start..end`).
final class RangeNode extends NablaNode {
  const new(this.start, this.end, int offset) : super(offset);

  final NablaNode start;
  final NablaNode end;

  @override
  String toString() => '$start..$end';
}
