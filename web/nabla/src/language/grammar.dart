import 'package:data/symbolic.dart';
import 'package:meta/meta.dart';
import 'package:petitparser/petitparser.dart';

import 'ast.dart';

/// Offset-rich parse error thrown by [NablaGrammar].
final class NablaParseException implements FormatException {
  const new(
    this.message, {
    required this.offset,
    this.source = '',
    this.suggestion,
  });

  @override
  final String message;

  @override
  final int offset;

  @override
  final String source;

  final String? suggestion;

  @override
  String toString() => 'NablaParseException($offset): $message';
}

/// PetitParser-based grammar for the notebook symbolic language.
final class NablaGrammar {
  new();

  /// Underlying anchored PetitParser [Parser] for notebook statements.
  @visibleForTesting
  Parser<NablaStatement> get parser => _programParser;

  late final Parser<NablaStatement> _programParser = _buildProgramParser();

  /// Normalizes macOS/US-International dead-key sequences (`ˆ`, `\u0302`, `´`).
  static String normalizeDeadKeys(String input) => input
      .replaceAll('ˆ', '^')
      .replaceAll('\u0302', '^')
      .replaceAll('‸', '^')
      .replaceAll('＾', '^')
      .replaceAll('−', '-')
      .replaceAll('–', '-')
      .replaceAll('×', '*')
      .replaceAll('·', '*')
      .replaceAll('÷', '/')
      .replaceAll('≤', '<=')
      .replaceAll('≥', '>=')
      .replaceAll('≠', '!=');

  /// Parses [input] into a [NablaStatement], throwing [NablaParseException] on
  /// syntax errors.
  NablaStatement parse(String input) {
    final normalized = normalizeDeadKeys(input);
    switch (_programParser.parse(normalized)) {
      case Success(:final value):
        return value;
      case Failure(:final message, :final position):
        throw NablaParseException(
          message,
          offset: position,
          source: normalized,
        );
    }
  }

  /// Horizontal whitespace + `// ...` line comment trivia.
  static final Parser<void> _lineComment = seq2(
    string('//'),
    anyOf('\r\n').neg().star(),
  );

  static final Parser<void> _hSpace = <Parser<void>>[
    anyOf(' \t'),
    _lineComment,
  ].toChoiceParser().star();

  static final Parser<void> _anyTrivia = <Parser<void>>[
    whitespace(),
    _lineComment,
  ].toChoiceParser().star();

  static Parser<T> _htrim<T>(Parser<T> parser) =>
      parser.skip(before: _hSpace, after: _hSpace);

  static Parser<T> _trim<T>(Parser<T> parser) =>
      parser.skip(before: _anyTrivia, after: _anyTrivia);

  static Parser<String> _keyword(String word) =>
      seq2(string(word), pattern('a-zA-Z0-9_').not()).map2((w, _) => w);

  static final Parser<String> _logicalKeyword = <Parser<String>>[
    _keyword('and'),
    _keyword('or'),
    _keyword('not'),
  ].toChoiceParser();

  Parser<NablaStatement> _buildProgramParser() {
    final exprParser = _buildExprParser();

    final ident = ExprSyntax.identifierTokenParser;

    // Parameter definition in `f(x, [a = 1, b = 2], {scale = 2, offset = 0}) := body`
    final reqParam = ident.map(ParamDef.new);
    final defaultSuffix = exprParser.skip(before: _trim(char('='))).optional();

    final optGroup = seq2(ident, defaultSuffix)
        .map2(
          (name, defaultExpr) => ParamDef(
            name,
            kind: ParamKind.optionalPositional,
            defaultExpr: defaultExpr,
          ),
        )
        .plusSeparated(_trim(char(',')))
        .map((list) => list.elements)
        .skip(before: _trim(char('[')), after: _trim(char(']')));

    final namedGroup = seq2(ident, defaultSuffix)
        .map2(
          (name, defaultExpr) =>
              ParamDef(name, kind: ParamKind.named, defaultExpr: defaultExpr),
        )
        .plusSeparated(_trim(char(',')))
        .map((list) => list.elements)
        .skip(before: _trim(char('{')), after: _trim(char('}')));

    final reqSection = reqParam
        .plusSeparated(_trim(char(',')))
        .map((list) => list.elements);

    final trailingOptAndNamed = seq2(
      optGroup,
      namedGroup.skip(before: _trim(char(','))).optional(),
    ).map2((opts, named) => <ParamDef>[...opts, ...?named]);

    final trailingGroup = <Parser<List<ParamDef>>>[
      trailingOptAndNamed,
      namedGroup,
    ].toChoiceParser();

    final nonEmptyParams = <Parser<List<ParamDef>>>[
      seq2(
        reqSection,
        trailingGroup.skip(before: _trim(char(','))).optional(),
      ).map2((req, tail) => <ParamDef>[...req, ...?tail]),
      trailingOptAndNamed,
      namedGroup,
    ].toChoiceParser();

    final paramList = nonEmptyParams
        .optionalWith(const <ParamDef>[])
        .skip(before: _trim(char('(')), after: _trim(char(')')));

    final funcDef =
        seq4(
          _htrim(ident).token(),
          paramList,
          _htrim(string(':=')),
          exprParser,
        ).map4((nameTok, params, _, body) {
          final seen = <String>{};
          for (final param in params) {
            if (!seen.add(param.name)) {
              throw NablaParseException(
                "Duplicate parameter '${param.name}'",
                offset: nameTok.start,
              );
            }
          }
          return FunctionDefStatement(
            nameTok.value,
            params,
            body,
            offset: nameTok.start,
          );
        });

    final assignStmt =
        seq3(_htrim(ident).token(), _htrim(string(':=')), exprParser).map3(
          (nameTok, _, value) =>
              AssignmentStatement(nameTok.value, value, offset: nameTok.start),
        );

    final evalStmt = exprParser.map(EvalStatement.new);

    final singleStmt = <Parser<NablaStatement>>[
      funcDef,
      assignStmt,
      evalStmt,
    ].toChoiceParser();

    final sep = <Parser<void>>[
      _htrim(char(';')),
      _htrim(anyOf('\r\n')).plus(),
    ].toChoiceParser().plus();

    return singleStmt
        .plusSeparated(sep)
        .skip(
          before: _anyTrivia,
          after: seq2(_htrim(char(';')).star(), _anyTrivia),
        )
        .end()
        .map((list) {
          final stmts = list.elements;
          if (stmts.length == 1) return stmts.first;
          return MultiStatement(stmts, offset: stmts.first.offset);
        });
  }

  Parser<NablaNode> _buildExprParser() {
    final builder = ExpressionBuilder<NablaNode>();

    // String literal
    Parser<StringLiteralNode> quotedString(String quote) =>
        <Parser<String>>[
              seq2(char(r'\'), noneOf('\r\n')).map2((_, c) => _unescape(c)),
              noneOf('$quote\\\r\n'),
            ]
            .toChoiceParser()
            .star()
            .map((chars) => chars.join())
            .skip(before: char(quote), after: char(quote))
            .token()
            .map((tok) => StringLiteralNode(tok.value, tok.start));

    final singleQuoted = quotedString("'");
    final doubleQuoted = quotedString('"');

    // Result reference: r[n] or r[-n]
    final resultRef = seq2(char('-').optional(), digit().plusString())
        .flatten()
        .skip(before: string('r['), after: char(']'))
        .token()
        .map((tok) => ResultRefNode(int.parse(tok.value), tok.start));

    // Number literal (avoid swallowing the first `.` of a `..` range operator)
    final numberLit = _numberParser().token().map(
      (tok) => ExprLeafNode(tok.value, tok.start),
    );

    // Call arguments: positional or named (`name: expr`)
    final namedArg =
        seq3(
          ExprSyntax.identifierTokenParser.token(),
          _trim(char(':')),
          builder.loopback,
        ).map3(
          (tok, _, val) =>
              _ParsedArg.named(NamedArg(tok.value, val, offset: tok.start)),
        );

    final posArg = builder.loopback.map(_ParsedArg.positional);

    final argList = <Parser<_ParsedArg>>[
      namedArg,
      posArg,
    ].toChoiceParser().starSeparated(_trim(char(',')));

    // Identifier, boolean, constant, or call
    final identOrCall =
        seq2(
          seq2(
            _logicalKeyword.not(),
            ExprSyntax.identifierTokenParser.token(),
          ).map2((_, tok) => tok),
          argList
              .skip(
                before: seq3(_hSpace, char('('), _anyTrivia),
                after: seq2(_anyTrivia, char(')')),
              )
              .optional(),
        ).map2((nameTok, args) {
          final name = nameTok.value;
          final offset = nameTok.start;
          if (args == null) {
            if (name == 'true') return BoolLiteralNode(true, offset);
            if (name == 'false') return BoolLiteralNode(false, offset);
            final constant = ExprSyntax.standardConstants[name];
            if (constant != null) return ExprLeafNode(constant, offset);
            return SymbolNode(name, offset);
          }

          final positional = <NablaNode>[];
          final named = <NamedArg>[];
          final seenNamed = <String>{};
          var sawNamed = false;

          for (final item in args.elements) {
            if (item.named case final n?) {
              if (!seenNamed.add(n.name)) {
                throw NablaParseException(
                  "Duplicate named argument '${n.name}'",
                  offset: n.offset,
                );
              }
              sawNamed = true;
              named.add(n);
            } else if (item.positional case final p?) {
              if (sawNamed) {
                throw NablaParseException(
                  'Positional argument cannot follow a named argument',
                  offset: p.offset,
                );
              }
              positional.add(p);
            }
          }
          return CallNode(name, positional, named, offset);
        });

    // Vector or Matrix literal
    final bracketLiteral = builder.loopback
        .starSeparated(_trim(char(',')))
        .skip(
          before: seq3(_hSpace, char('['), _anyTrivia),
          after: seq2(_anyTrivia, char(']')),
        )
        .token()
        .map((tok) {
          final elements = tok.value.elements;
          if (elements.isNotEmpty &&
              elements.every((e) => e is VectorLiteralNode)) {
            final rows = [
              for (final e in elements) (e as VectorLiteralNode).elements,
            ];
            return MatrixLiteralNode(rows, tok.start);
          }
          return VectorLiteralNode(elements, tok.start);
        });

    // Unicode constants π, ∞
    final unicodeConst = anyOf('π∞').token().map((tok) {
      final expr = tok.value == 'π' ? Constant.pi : Constant.infinity;
      return ExprLeafNode(expr, tok.start);
    });

    builder
      ..primitive(_htrim(singleQuoted))
      ..primitive(_htrim(doubleQuoted))
      ..primitive(_htrim(resultRef))
      ..primitive(_htrim(numberLit))
      ..primitive(_htrim(unicodeConst))
      ..primitive(_htrim(identOrCall))
      ..primitive(_htrim(bracketLiteral));

    // Parentheses (allow internal line breaks like calls and brackets)
    builder.wrapper(
      seq3(_hSpace, char('('), _anyTrivia),
      seq3(_anyTrivia, char(')'), _hSpace),
      (_, value, _) => value,
    );

    // Postfix factorial (`!`, not `!=`) and Unicode superscripts (², ³, ⁴)
    builder.group()
      ..postfix(
        _htrim(seq2(char('!'), char('=').not()).flatten()),
        (a, _) => PostfixOpNode('!', a, a.offset),
      )
      ..postfix(
        _htrim(char('²')),
        (a, _) => BinaryOpNode(
          '^',
          a,
          ExprLeafNode(IntegerNumber.two, a.offset),
          a.offset,
        ),
      )
      ..postfix(
        _htrim(char('³')),
        (a, _) => BinaryOpNode(
          '^',
          a,
          ExprLeafNode(IntegerNumber.of(3), a.offset),
          a.offset,
        ),
      )
      ..postfix(
        _htrim(char('⁴')),
        (a, _) => BinaryOpNode(
          '^',
          a,
          ExprLeafNode(IntegerNumber.of(4), a.offset),
          a.offset,
        ),
      )
      ..postfix(
        builder.loopback
            .plusSeparated(_trim(char(',')))
            .map((list) => list.elements)
            .skip(before: char('['), after: _htrim(char(']'))),
        (target, indices) => IndexNode(target, indices, target.offset),
      );

    // Prefix √
    builder.group().prefix(
      _htrim(char('√')),
      (_, a) => UnaryOpNode('√', a, a.offset),
    );

    // Exponentiation (right-associative)
    builder.group().right(
      _htrim(char('^')),
      (a, _, b) => BinaryOpNode('^', a, b, a.offset),
    );

    // Unary prefix (+, -)
    builder.group()
      ..prefix(_htrim(char('+')), (_, a) => a)
      ..prefix(_htrim(char('-')), (_, a) => UnaryOpNode('-', a, a.offset));

    // Multiplicative (*, /, implicit juxtaposition)
    builder.group()
      ..left(_htrim(char('*')), (a, _, b) => BinaryOpNode('*', a, b, a.offset))
      ..left(_htrim(char('/')), (a, _, b) => BinaryOpNode('/', a, b, a.offset))
      ..left(
        <Parser<void>>[
          string('..'),
          anyOf('+-*/^)=<>!,;:]\r\n'),
          _logicalKeyword,
          endOfInput(),
        ].toChoiceParser().skip(before: _hSpace).not(),
        (a, _, b) => BinaryOpNode('*', a, b, a.offset),
      );

    // Additive (+, -)
    builder.group()
      ..left(_htrim(char('+')), (a, _, b) => BinaryOpNode('+', a, b, a.offset))
      ..left(_htrim(char('-')), (a, _, b) => BinaryOpNode('-', a, b, a.offset));

    // Range (start..end), looser than arithmetic and tighter than relational
    builder.group().left(_htrim(string('..')).token(), (a, op, b) {
      if (a is RangeNode) {
        throw NablaParseException(
          'Chained range operator .. is not allowed',
          offset: op.start,
        );
      }
      return RangeNode(a, b, op.start);
    });

    // Relational (=, ==, !=, <=, >=, <, >)
    builder.group()
      ..left(
        _htrim(string('<=')),
        (a, _, b) => BinaryOpNode('<=', a, b, a.offset),
      )
      ..left(
        _htrim(string('>=')),
        (a, _, b) => BinaryOpNode('>=', a, b, a.offset),
      )
      ..left(
        _htrim(string('!=')),
        (a, _, b) => BinaryOpNode('!=', a, b, a.offset),
      )
      ..left(
        _htrim(string('==')),
        (a, _, b) => BinaryOpNode('==', a, b, a.offset),
      )
      ..left(_htrim(char('<')), (a, _, b) => BinaryOpNode('<', a, b, a.offset))
      ..left(_htrim(char('>')), (a, _, b) => BinaryOpNode('>', a, b, a.offset))
      ..left(
        _htrim(seq2(char('='), char('=').not()).flatten()),
        (a, _, b) => BinaryOpNode('=', a, b, a.offset),
      );

    // Logical negation (`not`)
    builder.group().prefix(
      _htrim(_keyword('not')),
      (_, a) => UnaryOpNode('not', a, a.offset),
    );

    // Logical conjunction (`and`)
    builder.group().left(
      _htrim(_keyword('and')),
      (a, _, b) => BinaryOpNode('and', a, b, a.offset),
    );

    // Logical disjunction (`or`)
    builder.group().left(
      _htrim(_keyword('or')),
      (a, _, b) => BinaryOpNode('or', a, b, a.offset),
    );

    return builder.build();
  }

  static Parser<Expr> _numberParser() {
    final exponent = seq3(
      anyOf('eE'),
      anyOf('+-').optional(),
      digit().plusString(),
    );
    final intWithOptFrac = seq2<String, void>(
      digit().plusString(),
      seq2<String, void>(
        char('.'),
        seq2(char('.').not(), digit().starString()),
      ).optional(),
    );
    final leadingFrac = seq2<String, String>(char('.'), digit().plusString());
    return seq2<Object, Object?>(
      <Parser<Object>>[intWithOptFrac, leadingFrac].toChoiceParser(),
      exponent.optional(),
    ).flatten().map((raw) => ExprSyntax.numberTokenParser.parse(raw).value);
  }

  static String _unescape(String c) => switch (c) {
    'n' => '\n',
    't' => '\t',
    'r' => '\r',
    _ => c,
  };
}

final class _ParsedArg {
  const new positional(this.positional) : named = null;
  const new named(this.named) : positional = null;

  final NablaNode? positional;
  final NamedArg? named;
}
