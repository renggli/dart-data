import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:petitparser/reflection.dart';
import 'package:test/scaffolding.dart';

import '../../../web/nabla/src/engine/commands.dart';
import '../../../web/nabla/src/language/ast.dart';
import '../../../web/nabla/src/language/completion.dart';
import '../../../web/nabla/src/language/grammar.dart';
import '../../../web/nabla/src/language/lexer.dart';
import '../../../web/nabla/src/language/signature.dart';
import '../../../web/nabla/src/model/environment.dart';
import '../../../web/nabla/src/model/serialization.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/nabla/src/ui/highlighter.dart';

void main() {
  group('NablaLexer', () {
    test('covers entire input without gaps and classifies tokens', () {
      const src =
          "plot(sin(x), x, x: -π..π, title: 'Wave') // comment\n"
          'r[1] + true + 2..5 + 2.5..5.5';
      final tokens = NablaLexer.tokenize(
        src,
        commands: {'plot'},
        mathFuncs: {'sin'},
      );
      check(tokens.map((t) => t.text).join()).equals(src);
      for (var i = 0; i < tokens.length; i++) {
        if (i == 0) check(tokens[i].start).equals(0);
        if (i > 0) check(tokens[i].start).equals(tokens[i - 1].end);
      }
      check(tokens.last.end).equals(src.length);

      check(tokens.any((t) => t.kind == TokenKind.command && t.text == 'plot'))
          .isTrue;
      check(tokens.any((t) => t.kind == TokenKind.mathFunc && t.text == 'sin'))
          .isTrue;
      check(
        tokens.any((t) => t.kind == TokenKind.paramLabel && t.text == 'title'),
      ).isTrue;
      check(
        tokens
            .where((t) => t.kind == TokenKind.operator && t.text == '..')
            .length,
      ).equals(3);
      check(tokens.any((t) => t.kind == TokenKind.number && t.text == '2'))
          .isTrue;
      check(tokens.any((t) => t.kind == TokenKind.number && t.text == '2.5'))
          .isTrue;
      check(tokens.any((t) => t.kind == TokenKind.constant && t.text == 'π'))
          .isTrue;
      check(tokens.any((t) => t.kind == TokenKind.string && t.text == "'Wave'"))
          .isTrue;
      check(
        tokens.any(
          (t) => t.kind == TokenKind.comment && t.text == '// comment',
        ),
      ).isTrue;
      check(
        tokens.any((t) => t.kind == TokenKind.resultRef && t.text == 'r[1]'),
      ).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.boolean && t.text == 'true'))
          .isTrue;
    });

    test(
      'does not merge unsupported -> sequence into a single operator token',
      () {
        final tokens = NablaLexer.tokenize('a -> b');
        final ops = tokens.where((t) => t.kind == TokenKind.operator).toList();
        check(ops.map((t) => t.text).toList()).deepEquals(['-', '>']);
      },
    );

    test('lexer and markdown highlighter parsers pass linter', () {
      check(linter(NablaLexer.parser)).isEmpty;
      check(linter(SyntaxHighlighter.markdownInlineParser)).isEmpty;
    });

    test(
      'terminates unclosed strings with trailing backslash at newline or EOF',
      () {
        final multiline = NablaLexer.tokenize("'abc\\\ndef'");
        check(multiline.map((t) => (t.kind, t.text)).toList()).deepEquals([
          (TokenKind.error, "'abc\\"),
          (TokenKind.newline, '\n'),
          (TokenKind.variable, 'def'),
          (TokenKind.error, "'"),
        ]);

        final atEof = NablaLexer.tokenize("'abc\\");
        check(atEof.map((t) => (t.kind, t.text)).toList())
            .deepEquals([(TokenKind.error, "'abc\\")]);
      },
    );
  });

  group('NablaGrammar', () {
    final grammar = NablaGrammar();

    test('parses range expressions, named arguments, and precedence', () {
      final stmt = grammar.parse('complex(z^2 - 1, z, x: -2..2)');
      check(stmt).isA<EvalStatement>();
      final call = (stmt as EvalStatement).node as CallNode;
      check(call.name).equals('complex');
      check(call.positionalArgs.length).equals(2);
      check(call.namedArgs.length).equals(1);
      check(call.namedArgs[0].name).equals('x');
      check(call.namedArgs[0].value).isA<RangeNode>();

      final rangeStmt = grammar.parse('a + 1..2 * pi') as EvalStatement;
      check(rangeStmt.node).isA<RangeNode>();
      final rng = rangeStmt.node as RangeNode;
      check(rng.start).isA<BinaryOpNode>();
      check(rng.end).isA<BinaryOpNode>();

      check(() => grammar.parse('1..2..3')).throws<NablaParseException>();
    });

    test(
      'parses user function definitions with optional and named defaults',
      () {
        final stmt = grammar.parse(
          'wave(x, [amp = 1, phase = 0], {freq = 2, offset = 0}) := amp * sin(freq * x + phase) + offset',
        );
        check(stmt).isA<FunctionDefStatement>();
        final def = stmt as FunctionDefStatement;
        check(def.name).equals('wave');
        check(def.params.length).equals(5);
        check(def.params[0].kind).equals(ParamKind.positional);
        check(def.params[1].kind).equals(ParamKind.optionalPositional);
        check(def.params[1].defaultExpr).isNotNull();
        check(def.params[2].kind).equals(ParamKind.optionalPositional);
        check(def.params[2].defaultExpr).isNotNull();
        check(def.params[3].kind).equals(ParamKind.named);
        check(def.params[3].defaultExpr).isNotNull();
        check(def.params[4].kind).equals(ParamKind.named);
        check(def.params[4].defaultExpr).isNotNull();
        check(def.toString()).startsWith(
          'wave(x, [amp = 1, phase = 0], {freq = 2, offset = 0}) := ',
        );

        // Grouped optional-only and named-only definitions
        final optOnly =
            grammar.parse('g([a = 1, b = 2]) := a + b') as FunctionDefStatement;
        check(optOnly.params.map((p) => p.name).toList())
            .deepEquals(['a', 'b']);
        check(
          optOnly.params.every((p) => p.kind == ParamKind.optionalPositional),
        ).isTrue;

        final namedOnly = grammar.parse(
          'h({scale = 2, offset = 0}) := scale + offset',
        ) as FunctionDefStatement;
        check(namedOnly.params.map((p) => p.name).toList())
            .deepEquals(['scale', 'offset']);
        check(namedOnly.params.every((p) => p.kind == ParamKind.named)).isTrue;

        // Legacy colon syntax, out-of-order groups, and duplicate parameter
        // names are rejected
        check(() => grammar.parse('bad(x, {scale: 2}) := x'))
            .throws<NablaParseException>();
        check(() => grammar.parse('bad([a = 1], x) := a + x'))
            .throws<NablaParseException>();
        check(() => grammar.parse('bad({a = 1}, [b = 2]) := a + b'))
            .throws<NablaParseException>();
        check(() => grammar.parse('bad(x, x) := x'))
            .throws<NablaParseException>();
        check(() => grammar.parse('bad(x, [x = 1]) := x'))
            .throws<NablaParseException>();
        check(() => grammar.parse('bad(x, {x = 1}) := x'))
            .throws<NablaParseException>();
        check(() => grammar.parse('bad({a = 1, a = 2}) := a'))
            .throws<NablaParseException>();
        check(() => grammar.parse("'abc\\\ndef'"))
            .throws<NablaParseException>();
      },
    );

    test('rejects positional-after-named and duplicate named arguments', () {
      check(() => grammar.parse('plot(sin(x), from: 0, x)'))
          .throws<NablaParseException>();
      check(() => grammar.parse('plot(sin(x), from: 0, from: 1)'))
          .throws<NablaParseException>();
    });

    test('normalizes macOS dead keys and ignores line comments', () {
      final stmt = grammar.parse('xˆ2 + 1 // quadratic');
      check(stmt).isA<EvalStatement>();
      final bin = (stmt as EvalStatement).node as BinaryOpNode;
      check(bin.op).equals('+');
    });

    test('distinguishes == from = and parses and/or/not precedence', () {
      final eq = (grammar.parse('x = 2') as EvalStatement).node as BinaryOpNode;
      check(eq.op).equals('=');

      final valEq =
          (grammar.parse('x == 2') as EvalStatement).node as BinaryOpNode;
      check(valEq.op).equals('==');

      final logic =
          (grammar.parse('a == 1 and not b == 2 or c') as EvalStatement).node
              as BinaryOpNode;
      check(logic.op).equals('or');
      final leftAnd = logic.left as BinaryOpNode;
      check(leftAnd.op).equals('and');
      check(leftAnd.right).isA<UnaryOpNode>();
      check((leftAnd.right as UnaryOpNode).op).equals('not');

      // Identifiers starting with keywords still parse as symbols.
      final sym =
          (grammar.parse('note + order + android') as EvalStatement).node
              as BinaryOpNode;
      check(sym.op).equals('+');
    });

    test('parses postfix indexing while preserving result references', () {
      final vIdx = (grammar.parse('v[0]') as EvalStatement).node as IndexNode;
      check(vIdx.target).isA<SymbolNode>();
      check(vIdx.indices.length).equals(1);

      final vNeg = (grammar.parse('v[-1]') as EvalStatement).node as IndexNode;
      check(vNeg.indices.length).equals(1);

      final mIdx =
          (grammar.parse('M[0, 1]') as EvalStatement).node as IndexNode;
      check(mIdx.indices.length).equals(2);

      final rNested =
          (grammar.parse('r[1][0]') as EvalStatement).node as IndexNode;
      check(rNested.target).isA<ResultRefNode>();

      final callIdx =
          (grammar.parse('solve(x^2 - 1, x)[0]') as EvalStatement).node
              as IndexNode;
      check(callIdx.target).isA<CallNode>();

      check(linter(grammar.parser)).isEmpty;
    });

    test('parser is free of linter defects', () {
      check(linter(NablaGrammar().parser)).isEmpty;
    });

    test('unescapes escape sequences in single- and double-quoted strings', () {
      final single =
          (grammar.parse(r"'a\nb\tc\'\\'") as EvalStatement).node
              as StringLiteralNode;
      check(single.value).equals("a\nb\tc'\\");

      final doubleQuoted =
          (grammar.parse(r'"a\nb\tc\"\\"') as EvalStatement).node
              as StringLiteralNode;
      check(doubleQuoted.value).equals('a\nb\tc"\\');
    });
  });

  group('FunctionSignature & ArgumentBinder', () {
    const sig = FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'range',
          type: ParamType.range,
          defaultValue: NumericRange(-5.0, 5.0),
        ),
        ParamSpec.named(
          'direction',
          type: ParamType.string,
          defaultValue: 'both',
          enumValues: ['both', 'left', 'right'],
        ),
      ],
    );

    NablaValue evalNode(
      NablaNode node, {
      Set<String> boundSymbols = const {},
    }) => switch (node) {
      ExprLeafNode(:final expr) => ExprValue(expr),
      StringLiteralNode(:final value) => StringValue(value),
      BoolLiteralNode(:final value) => BoolValue(value),
      SymbolNode(:final name) => ExprValue(Variable(name)),
      UnaryOpNode(op: '-', :final operand) => ExprValue(
        -(evalNode(operand, boundSymbols: boundSymbols) as ExprValue).expr,
      ),
      RangeNode(:final start, :final end) => RangeValue(
        (evalNode(start, boundSymbols: boundSymbols) as ExprValue).expr,
        (evalNode(end, boundSymbols: boundSymbols) as ExprValue).expr,
      ),
      _ => throw ArgumentBindingException('Unsupported node: $node'),
    };

    test('formats signature and binds defaults', () {
      check(sig.format('limit')).equals(
        "limit(expr, [var], {range: -5..5, direction: 'both' | 'left' | 'right'})",
      );
      final bound = ArgumentBinder.bind(
        'limit',
        sig,
        [const SymbolNode('x', 0)],
        [const NamedArg('direction', StringLiteralNode('right', 5), offset: 5)],
        evalNode,
      );
      check(bound.expr('expr')).equals(const Variable('x'));
      check(bound.symbolOrNull('var')).isNull;
      check(bound.numericRange('range')).equals((start: -5.0, end: 5.0));
      check(bound.string('direction')).equals('right');
    });

    test('suggests closest named arg and validates enum values', () {
      check(
            () => ArgumentBinder.bind(
              'limit',
              sig,
              [const SymbolNode('x', 0)],
              [
                const NamedArg(
                  'directon',
                  StringLiteralNode('left', 5),
                  offset: 5,
                ),
              ],
              evalNode,
            ),
          )
          .throws<ArgumentBindingException>()
          .has('suggestion', (ArgumentBindingException e) => e.suggestion)
          .equals('direction');

      check(
        () => ArgumentBinder.bind(
          'limit',
          sig,
          [const SymbolNode('x', 0)],
          [const NamedArg('direction', StringLiteralNode('up', 5), offset: 5)],
          evalNode,
        ),
      ).throws<ArgumentBindingException>();
    });
  });

  group('NablaValue serialization', () {
    test('round-trips ExprValue, StringValue, BoolValue, RangeValue, and ListValue', () {
      final values = <NablaValue>[
        ExprValue(Expr.parse('x^2 + 1')),
        const StringValue('hello'),
        const BoolValue(true),
        RangeValue(IntegerNumber.of(-2), IntegerNumber.two),
        ListValue([ExprValue(IntegerNumber.two), const BoolValue(false)]),
      ];
      for (final v in values) {
        final decoded = valueFromJson(valueToJson(v));
        check(decoded).equals(v);
      }
    });
  });

  group('NablaCompletion & SyntaxHighlighter', () {
    final registry = CommandRegistry();
    final env = Environment();

    test('suggests commands, math functions, named params, and enum values in context', () {
      final topRes = NablaCompletion.suggest(
        'cheb',
        4,
        registry: registry,
        environment: env,
      );
      check(topRes.items.any((i) => i.label == 'chebyshevT')).isTrue;
      check(topRes.items.first.cursorBackOffset).equals(1);

      const srcNamed = 'complex(z^2, z, ';
      final namedRes = NablaCompletion.suggest(
        srcNamed,
        srcNamed.length,
        registry: registry,
        environment: env,
      );
      check(namedRes.items.any((i) => i.label == 'x:')).isTrue;
      check(namedRes.items.any((i) => i.label == 'y:')).isTrue;
      check(namedRes.signatureHint?.functionName).equals('complex');

      const srcEnum = "limit(1/x, x, 0, direction: 'r";
      final enumRes = NablaCompletion.suggest(
        srcEnum,
        srcEnum.length,
        registry: registry,
        environment: env,
      );
      check(enumRes.items.any((i) => i.label == "'right'")).isTrue;
      check(enumRes.signatureHint?.activeParamName).equals('direction');

      // Context suppression checks:
      // 1. Inside comment -> empty
      const commentSrc = 'x + 1 // pl';
      check(
        NablaCompletion.suggest(
          commentSrc,
          commentSrc.length,
          registry: registry,
          environment: env,
        ).items,
      ).isEmpty;

      // 2. Inside non-enum string -> empty items
      const strSrc = "plot(sin(x), title: 'si";
      check(
        NablaCompletion.suggest(
          strSrc,
          strSrc.length,
          registry: registry,
          environment: env,
        ).items,
      ).isEmpty;

      // 3. Inside function definition head -> empty
      const fnHeadSrc = 'f(x, p';
      const fnHeadFull = 'f(x, pl) := x';
      check(
        NablaCompletion.suggest(
          fnHeadFull,
          fnHeadSrc.length,
          registry: registry,
          environment: env,
        ).items,
      ).isEmpty;

      // 4. Before required first positional arg in plot(|) -> no named params
      const reqPosSrc = 'plot(';
      check(
        NablaCompletion.suggest(
          reqPosSrc,
          reqPosSrc.length,
          registry: registry,
          environment: env,
        ).items,
      ).isEmpty;

      // 5. After param: value slot (`x: `) -> no other named param labels
      const afterColonSrc = 'complex(z^2, z, x: ';
      final afterColonRes = NablaCompletion.suggest(
        afterColonSrc,
        afterColonSrc.length,
        registry: registry,
        environment: env,
      );
      check(afterColonRes.items.any((i) => i.kind == CompletionKind.paramLabel))
          .isFalse;
      check(afterColonRes.signatureHint?.activeParamName).equals('x');

      // 6. Nested call suppresses top-level plot/session commands & filters layers by dimension
      const nestedSrc = 'sin(plo';
      final nestedRes = NablaCompletion.suggest(
        nestedSrc,
        nestedSrc.length,
        registry: registry,
        environment: env,
      );
      check(nestedRes.items.any((i) => i.label == 'plot')).isFalse;

      const inPlot2dSrc = 'plot([sc';
      final inPlot2dRes = NablaCompletion.suggest(
        inPlot2dSrc,
        inPlot2dSrc.length,
        registry: registry,
        environment: env,
      );
      check(inPlot2dRes.items.any((i) => i.label == 'scatter')).isTrue;
      check(inPlot2dRes.items.any((i) => i.label == 'scatter3D')).isFalse;

      const inPlot3dSrc = 'plot3D([sc';
      final inPlot3dRes = NablaCompletion.suggest(
        inPlot3dSrc,
        inPlot3dSrc.length,
        registry: registry,
        environment: env,
      );
      check(inPlot3dRes.items.any((i) => i.label == 'scatter3D')).isTrue;
      check(inPlot3dRes.items.any((i) => i.label == 'scatter')).isFalse;

      const inMathNested = 'sin(sc';
      final inMathRes = NablaCompletion.suggest(
        inMathNested,
        inMathNested.length,
        registry: registry,
        environment: env,
      );
      check(inMathRes.items.any((i) => i.label == 'scatter')).isFalse;
      check(inMathRes.items.any((i) => i.label == 'surface')).isFalse;

      const inNamedVal = 'plot(curve(sin(x), color: sc';
      final inNamedRes = NablaCompletion.suggest(
        inNamedVal,
        inNamedVal.length,
        registry: registry,
        environment: env,
      );
      check(inNamedRes.items.any((i) => i.label == 'scatter')).isFalse;

      const dedupSrc = 'ab';
      final dedupRes = NablaCompletion.suggest(
        dedupSrc,
        dedupSrc.length,
        registry: registry,
        environment: env,
      );
      check(dedupRes.items.where((i) => i.label == 'abs').length).equals(1);
    });

    test('highlights math and markdown into .tok-* spans', () {
      final mathHtml = SyntaxHighlighter.highlightMathHtml(
        'plot(sin(x), x: -2..2)',
        registry: registry,
        environment: env,
        cursorOffset: 4,
      );
      check(mathHtml).contains('tok-command');
      check(mathHtml).contains('tok-math-func');
      check(mathHtml).contains('tok-param-label');
      check(mathHtml).contains('tok-bracket-match');

      final mdHtml = SyntaxHighlighter.highlightMarkdownHtml(
        '# Title\nValue {{r[1]}} and \$x^2\$ and \$\$y^2 + 1\$\$ and \$5',
      );
      check(mdHtml).contains('tok-command');
      check(mdHtml).contains('tok-result-ref');
      check(mdHtml).contains('<span class="tok-math-func">\$x^2\$</span>');
      check(mdHtml)
          .contains('<span class="tok-math-func">\$\$y^2 + 1\$\$</span>');
      check(mdHtml).endsWith(' and \$5');
    });

    test('highlights mismatched brackets and rich markdown constructs', () {
      final mismatch = SyntaxHighlighter.highlightMathHtml(
        '([1, 2}) + {',
        registry: registry,
        environment: env,
      );
      check(mismatch).contains('tok-bracket-mismatch');

      final matched = SyntaxHighlighter.highlightMathHtml(
        '[{1}]',
        registry: registry,
        environment: env,
        cursorOffset: 1,
      );
      check(matched).contains('tok-bracket-match');

      final richMd = SyntaxHighlighter.highlightMarkdownHtml(
        '```math\nsin(x)\n```\n'
        '```dart\nfinal a = 1;\n```\n'
        'Use `code`, [nested [link]\\]](https://example.com), and <https://dart.dev>.',
      );
      check(richMd).contains('tok-comment');
      check(richMd).contains('tok-math-func');
      check(richMd).contains('tok-string');
    });

    test('suggests booleans, user functions, variables, and enum values inside strings', () {
      final richEnv = Environment()
        ..variables['alpha'] = ExprValue(IntegerNumber.of(3))
        ..functions['myFn'] = UserFunction(
          name: 'myFn',
          params: [
            const ParamDef('x'),
            ParamDef(
              'scale',
              kind: ParamKind.named,
              defaultExpr: ExprLeafNode(IntegerNumber.two, 0),
            ),
          ],
          body: const SymbolNode('x', 0),
          source: 'myFn(x, {scale = 2}) := x',
        );

      const boolSrc = 'plot(sin(x), grid: t';
      final boolRes = NablaCompletion.suggest(
        boolSrc,
        boolSrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(boolRes.items.any((i) => i.label == 'true')).isTrue;

      const boolEmptySrc = 'plot(sin(x), grid: ';
      final boolEmptyRes = NablaCompletion.suggest(
        boolEmptySrc,
        boolEmptySrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(boolEmptyRes.items.length).equals(2);

      const userNamedSrc = 'myFn(1, ';
      final userNamedRes = NablaCompletion.suggest(
        userNamedSrc,
        userNamedSrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(userNamedRes.items.any((i) => i.label == 'scale:')).isTrue;
      check(userNamedRes.signatureHint?.functionName).equals('myFn');

      const userCallSrc = 'myF';
      final userCallRes = NablaCompletion.suggest(
        userCallSrc,
        userCallSrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(userCallRes.items.any((i) => i.kind == CompletionKind.userFunc))
          .isTrue;

      const varSrc = 'alp';
      final varRes = NablaCompletion.suggest(
        varSrc,
        varSrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(varRes.items.any((i) => i.kind == CompletionKind.variable)).isTrue;

      const quotedEnumSrc = "rewrite(sin(x), 'e')";
      final quotedEnumRes = NablaCompletion.suggest(
        quotedEnumSrc,
        quotedEnumSrc.length - 2,
        registry: registry,
        environment: richEnv,
      );
      check(quotedEnumRes.items.any((i) => i.insertText == 'exp')).isTrue;

      const multiStmtSrc = 'a := 1; plot([sin(x)], x, ';
      final multiRes = NablaCompletion.suggest(
        multiStmtSrc,
        multiStmtSrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(multiRes.signatureHint?.functionName).equals('plot');

      const mathFnSrc = 'sin(x';
      final mathFnRes = NablaCompletion.suggest(
        mathFnSrc,
        mathFnSrc.length,
        registry: registry,
        environment: richEnv,
      );
      check(mathFnRes.signatureHint?.functionName).equals('sin');

      // Right after numeric literal suppresses completions
      final afterNum = NablaCompletion.suggest(
        '42',
        2,
        registry: registry,
        environment: richEnv,
      );
      check(afterNum.items).isEmpty;

      // Enum value completion both unquoted (wraps quotes) and quoted, plus
      // user-function positional parameter signature hint
      final unquotedEnum = NablaCompletion.suggest(
        'rewrite(sin(x), e',
        'rewrite(sin(x), e'.length,
        registry: registry,
        environment: richEnv,
      );
      check(unquotedEnum.items.any((i) => i.insertText == "'exp'")).isTrue;

      final namedEnum = NablaCompletion.suggest(
        'plot(sin(x), xScale: l',
        'plot(sin(x), xScale: l'.length,
        registry: registry,
        environment: richEnv,
      );
      check(namedEnum.items.any((i) => i.insertText == "'log'")).isTrue;

      final userFnHint = NablaCompletion.suggest(
        'myFn(x',
        'myFn(x'.length,
        registry: registry,
        environment: richEnv,
      );
      check(userFnHint.signatureHint?.functionName).equals('myFn');
      check(userFnHint.signatureHint?.activeParamName).equals('x');
    });
  });

  group('AST, Lexer & Signature Edge Cases', () {
    test('formats every AST statement and expression node via toString', () {
      final assign = AssignmentStatement(
        'a',
        ExprLeafNode(IntegerNumber.of(1), 5),
        offset: 0,
      );
      check(assign.toString()).equals('a := 1');
      check(const EvalStatement(SymbolNode('x', 0)).toString()).equals('x');
      check(
        MultiStatement([
          assign,
          const EvalStatement(SymbolNode('a', 8)),
        ], offset: 0).toString(),
      ).equals('a := 1; a');
      check(
        NamedArg(
          'order',
          ExprLeafNode(IntegerNumber.two, 7),
          offset: 0,
        ).toString(),
      ).equals('order: 2');
      check(const StringLiteralNode('hi', 0).toString()).equals("'hi'");
      check(const BoolLiteralNode(true, 0).toString()).equals('true');
      check(const BoolLiteralNode(false, 0).toString()).equals('false');
      check(const ResultRefNode(-1, 0).toString()).equals('r[-1]');
      check(
        VectorLiteralNode([ExprLeafNode(IntegerNumber.one, 1)], 0).toString(),
      ).equals('[1]');
      check(
        MatrixLiteralNode([
          [ExprLeafNode(IntegerNumber.one, 2)],
        ], 0).toString(),
      ).equals('[[1]]');
      check(const PostfixOpNode('!', SymbolNode('n', 0), 0).toString())
          .equals('n!');
      check(
        IndexNode(const SymbolNode('m', 0), [
          ExprLeafNode(IntegerNumber.zero, 2),
        ], 0).toString(),
      ).equals('m[0]');
      check(
        RangeNode(
          ExprLeafNode(IntegerNumber.zero, 0),
          ExprLeafNode(IntegerNumber.one, 3),
          0,
        ).toString(),
      ).equals('0..1');
    });

    test('lexes CRLF, escapes, brackets, scientific notation, and invalid characters', () {
      const src = "1.5e-3 + 2E+4; [a, {b}]; 'it\\'s' @\r\n";
      final tokens = NablaLexer.tokenize(src);
      check(tokens.map((t) => t.text).join()).equals(src);
      check(tokens.first.length).equals(6);
      check(tokens.first.toString()).contains('TokenKind.number');
      check(tokens.any((t) => t.kind == TokenKind.lbracket)).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.rbracket)).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.lbrace)).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.rbrace)).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.semicolon)).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.error)).isTrue;
      check(tokens.any((t) => t.kind == TokenKind.newline && t.text == '\r\n'))
          .isTrue;
    });

    test(
      'formats FunctionSignature with enums, variadics, and numeric defaults',
      () {
        const sig = FunctionSignature(
          positional: [
            ParamSpec.positional(
              'mode',
              type: ParamType.string,
              enumValues: ['a', 'b'],
            ),
            ParamSpec.optional('n', type: ParamType.number, defaultValue: 2.0),
          ],
          named: [
            ParamSpec.named('step', type: ParamType.number, defaultValue: 1.0),
            ParamSpec.named(
              'range',
              type: ParamType.range,
              defaultValue: NumericRange(0.0, 5.0),
            ),
          ],
          variadic: true,
        );
        final formatted = sig.format('demo');
        check(formatted).contains("mode: 'a' | 'b'");
        check(formatted).contains('...');
        check(formatted).contains('step: 1');
        check(formatted).contains('range: 0..5');
        check(const ArgumentBindingException('bad').toString())
            .equals('ArgumentBindingException: bad');
      },
    );

    test('validates BoundArgs typed accessors and error paths', () {
      final mat = Matrix<Expr>.identity(2, type: ExprDataType.instance);
      final vec = Vector<Expr>.fromList([
        IntegerNumber.one,
      ], type: ExprDataType.instance);
      final args = BoundArgs({
        'e': ExprValue(IntegerNumber.one),
        's': 'x',
        'numInt': 3,
        'intDbl': 4.0,
        'b': true,
        'matVal': MatrixValue(mat),
        'vecVal': VectorValue(vec),
        'numRange': const NumericRange(0.0, 2.0),
        'infRange': const NumericRange(0.0, double.infinity),
        'revRange': const NumericRange(5.0, 1.0),
        'symRange': const RangeValue(Variable('a'), Variable('b')),
        'bad': const InfoValue('oops'),
      }, const []);

      check(args.expr('e')).equals(IntegerNumber.one);
      check(args.exprOrNull('e')).equals(IntegerNumber.one);
      check(args.exprOrNull('missing')).isNull;
      check(() => args.expr('bad')).throws<ArgumentBindingException>();
      check(() => args.exprOrNull('bad')).throws<ArgumentBindingException>();
      check(() => args.symbol('bad')).throws<ArgumentBindingException>();
      check(() => args.symbolOrNull('bad')).throws<ArgumentBindingException>();
      check(args.number('numInt')).equals(3.0);
      check(args.numberOrNull('numInt')).equals(3.0);
      check(() => args.number('bad')).throws<ArgumentBindingException>();
      check(() => args.numberOrNull('bad')).throws<ArgumentBindingException>();
      check(args.integer('intDbl')).equals(4);
      check(args.integerOrNull('intDbl')).equals(4);
      check(() => args.integer('bad')).throws<ArgumentBindingException>();
      check(() => args.integerOrNull('bad')).throws<ArgumentBindingException>();
      check(() => args.string('bad')).throws<ArgumentBindingException>();
      check(() => args.stringOrNull('bad')).throws<ArgumentBindingException>();
      check(args.boolean('b')).isTrue;
      check(() => args.boolean('bad')).throws<ArgumentBindingException>();
      check(args.matrix('matVal')).equals(mat);
      check(() => args.matrix('bad')).throws<ArgumentBindingException>();
      check(args.vector('vecVal')).equals(vec);
      check(() => args.vector('bad')).throws<ArgumentBindingException>();
      check(() => args.exprList('bad')).throws<ArgumentBindingException>();
      check(() => args.symbolList('bad')).throws<ArgumentBindingException>();
      check(args.range('numRange').start).equals(const RealNumber(0.0));
      check(() => args.range('missing')).throws<ArgumentBindingException>();
      check(() => args.rangeOrNull('bad')).throws<ArgumentBindingException>();
      check(() => args.numericRange('missing'))
          .throws<ArgumentBindingException>();
      check(() => args.numericRange('infRange'))
          .throws<ArgumentBindingException>();
      check(args.numericRange('infRange', allowInfinite: true).end)
          .equals(double.infinity);
      check(() => args.numericRange('symRange'))
          .throws<ArgumentBindingException>();
      check(() => args.numericRange('revRange'))
          .throws<ArgumentBindingException>();
      check(() => args.numericRange('bad')).throws<ArgumentBindingException>();
      check(() => args.rangeListOrNull('bad'))
          .throws<ArgumentBindingException>();
      check(() => args.distribution('bad')).throws<ArgumentBindingException>();
    });

    test('binds and rejects all ArgumentBinder parameter types cleanly', () {
      NablaValue evalNode(NablaNode n, {Set<String> boundSymbols = const {}}) =>
          switch (n) {
            ExprLeafNode(:final expr) => ExprValue(expr),
            StringLiteralNode(:final value) => StringValue(value),
            BoolLiteralNode(:final value) => BoolValue(value),
            SymbolNode(:final name) => ExprValue(Variable(name)),
            RangeNode(:final start, :final end) => RangeValue(
              (evalNode(start) as ExprValue).expr,
              (evalNode(end) as ExprValue).expr,
            ),
            VectorLiteralNode(:final elements) => ListValue([
              for (final el in elements) evalNode(el),
            ]),
            _ => const InfoValue('other'),
          };

      // Symbol edge cases: ExprLeafNode Variable, Constant.e, ComplexNumber.i, error
      const symSig = FunctionSignature(
        positional: [ParamSpec.positional('v', type: ParamType.symbol)],
      );
      check(
        ArgumentBinder.bind(
          'f',
          symSig,
          [const ExprLeafNode(Variable('t'), 0)],
          const [],
          evalNode,
        ).symbol('v'),
      ).equals('t');
      check(
        ArgumentBinder.bind(
          'f',
          symSig,
          [const ExprLeafNode(Constant.e, 0)],
          const [],
          evalNode,
        ).symbol('v'),
      ).equals('e');
      check(
        ArgumentBinder.bind(
          'f',
          symSig,
          [ExprLeafNode(ComplexNumber.i, 0)],
          const [],
          evalNode,
        ).symbol('v'),
      ).equals('i');
      check(
        () => ArgumentBinder.bind(
          'f',
          symSig,
          [const StringLiteralNode('x', 0)],
          const [],
          evalNode,
        ),
      ).throws<ArgumentBindingException>();

      // Required named argument missing
      const reqNamedSig = FunctionSignature(
        named: [ParamSpec.named('req', type: ParamType.string, required: true)],
      );
      check(
        () =>
            ArgumentBinder.bind('f', reqNamedSig, const [], const [], evalNode),
      ).throws<ArgumentBindingException>();

      // Type conversion errors across ParamType variants
      void expectBindError(
        ParamType type,
        NablaNode node, {
        List<String>? enums,
      }) {
        final sig = FunctionSignature(
          positional: [
            ParamSpec.positional('p', type: type, enumValues: enums),
          ],
        );
        check(() => ArgumentBinder.bind('f', sig, [node], const [], evalNode))
            .throws<ArgumentBindingException>();
      }

      expectBindError(ParamType.equation, const StringLiteralNode('no', 0));
      expectBindError(ParamType.expr, const StringLiteralNode('no', 0));
      expectBindError(ParamType.exprList, const StringLiteralNode('no', 0));
      expectBindError(
        ParamType.exprList,
        const VectorLiteralNode([StringLiteralNode('no', 0)], 0),
      );
      expectBindError(ParamType.number, const StringLiteralNode('no', 0));
      expectBindError(ParamType.integer, const StringLiteralNode('no', 0));
      expectBindError(ParamType.string, ExprLeafNode(IntegerNumber.one, 0));
      expectBindError(
        ParamType.string,
        const StringLiteralNode('rigth', 0),
        enums: const ['left', 'right'],
      );
      expectBindError(ParamType.boolean, ExprLeafNode(IntegerNumber.one, 0));
      expectBindError(ParamType.vector, ExprLeafNode(IntegerNumber.one, 0));
      expectBindError(ParamType.matrix, ExprLeafNode(IntegerNumber.one, 0));
      expectBindError(ParamType.range, ExprLeafNode(IntegerNumber.one, 0));
      expectBindError(ParamType.rangeList, ExprLeafNode(IntegerNumber.one, 0));
      expectBindError(
        ParamType.rangeList,
        VectorLiteralNode([ExprLeafNode(IntegerNumber.one, 0)], 0),
      );
      expectBindError(
        ParamType.distribution,
        ExprLeafNode(IntegerNumber.one, 0),
      );
      expectBindError(ParamType.symbolList, ExprLeafNode(IntegerNumber.one, 0));

      // Number edge cases: Integer, Fraction, +infinity, -infinity
      const numSig = FunctionSignature(
        positional: [ParamSpec.positional('x', type: ParamType.number)],
      );
      check(
        ArgumentBinder.bind(
          'f',
          numSig,
          [const ExprLeafNode(FractionNumber.half, 0)],
          const [],
          evalNode,
        ).number('x'),
      ).equals(0.5);
      check(
        ArgumentBinder.bind(
          'f',
          numSig,
          [const ExprLeafNode(Constant.infinity, 0)],
          const [],
          evalNode,
        ).number('x'),
      ).equals(double.infinity);
      check(
        ArgumentBinder.bind(
          'f',
          numSig,
          [ExprLeafNode(-Constant.infinity, 0)],
          const [],
          evalNode,
        ).number('x'),
      ).equals(double.negativeInfinity);

      // Rejects legacy Python-style ** exponentiation
      check(() => NablaGrammar().parse('2 ** 3')).throws<NablaParseException>();
      final starTokens = NablaLexer.tokenize('2 ** 3')
          .where((t) => t.kind == TokenKind.operator)
          .map((t) => t.text)
          .toList();
      check(starTokens).deepEquals(['*', '*']);

      // Bare symbol is rejected for ParamType.string (quoted string required)
      const strSig = FunctionSignature(
        positional: [ParamSpec.positional('s', type: ParamType.string)],
      );
      check(
        () => ArgumentBinder.bind(
          'f',
          strSig,
          [const SymbolNode('bare', 0)],
          const [],
          evalNode,
        ),
      ).throws<ArgumentBindingException>();
      check(
        ArgumentBinder.bind(
          'f',
          strSig,
          [const StringLiteralNode('quoted', 0)],
          const [],
          evalNode,
        ).string('s'),
      ).equals('quoted');

      const rangeListSig = FunctionSignature(
        positional: [ParamSpec.positional('rs', type: ParamType.rangeList)],
      );
      final singleRange = RangeNode(
        ExprLeafNode(IntegerNumber.zero, 0),
        ExprLeafNode(IntegerNumber.one, 3),
        0,
      );
      check(
        ArgumentBinder.bind(
          'f',
          rangeListSig,
          [singleRange],
          const [],
          evalNode,
        ).rangeListOrNull('rs')?.length,
      ).equals(1);

      // Too few and too many positional arguments
      const twoArgSig = FunctionSignature(
        positional: [ParamSpec.positional('a'), ParamSpec.positional('b')],
      );
      check(
        () => ArgumentBinder.bind(
          'f',
          twoArgSig,
          [ExprLeafNode(IntegerNumber.one, 0)],
          const [],
          evalNode,
        ),
      ).throws<ArgumentBindingException>();
      check(
        () => ArgumentBinder.bind(
          'f',
          twoArgSig,
          [
            ExprLeafNode(IntegerNumber.one, 0),
            ExprLeafNode(IntegerNumber.two, 2),
            ExprLeafNode(IntegerNumber.of(3), 4),
          ],
          const [],
          evalNode,
        ),
      ).throws<ArgumentBindingException>();

      // BoundArgs.boolean / booleanOrNull
      const boolArgs = BoundArgs({'t': true, 'bad': 'yes'}, []);
      check(boolArgs.boolean('t')).isTrue;
      check(boolArgs.booleanOrNull('t')).equals(true);
      check(boolArgs.booleanOrNull('missing')).isNull;
      check(() => boolArgs.boolean('missing'))
          .throws<ArgumentBindingException>();
      check(() => boolArgs.booleanOrNull('bad'))
          .throws<ArgumentBindingException>();

      // symbolList from VectorValue, ListValue of ExprValue(Variable), and errors
      const symListSig = FunctionSignature(
        positional: [
          ParamSpec.positional('expr'),
          ParamSpec.positional('vars', type: ParamType.symbolList),
        ],
      );
      NablaValue customEval(
        NablaNode n, {
        Set<String> boundSymbols = const {},
      }) {
        if (n case SymbolNode(name: 'vecVars')) {
          return VectorValue(
            Vector<Expr>.fromList(const [
              Variable('x'),
              Variable('y'),
            ], type: ExprDataType.instance),
          );
        }
        if (n case SymbolNode(name: 'listVars')) {
          return const ListValue([
            ExprValue(Variable('x')),
            ExprValue(Variable('y')),
          ]);
        }
        if (n case SymbolNode(name: 'badList')) {
          return ListValue([ExprValue(IntegerNumber.one)]);
        }
        if (n case SymbolNode(name: 'exprListVal')) {
          return ListValue([
            ExprValue(IntegerNumber.one),
            ExprValue(IntegerNumber.two),
          ]);
        }
        if (n case SymbolNode(name: 'badExprList')) {
          return const ListValue([StringValue('nope')]);
        }
        if (n case SymbolNode(name: 'rangeListVal')) {
          return ListValue([RangeValue(IntegerNumber.zero, IntegerNumber.one)]);
        }
        if (n case SymbolNode(name: 'badRangeList')) {
          return const ListValue([StringValue('nope')]);
        }
        return evalNode(n, boundSymbols: boundSymbols);
      }

      check(
        ArgumentBinder.bind(
          'f',
          symListSig,
          [const SymbolNode('x', 0), const SymbolNode('vecVars', 2)],
          const [],
          customEval,
        ).symbolList('vars'),
      ).deepEquals(['x', 'y']);
      check(
        ArgumentBinder.bind(
          'f',
          symListSig,
          [const SymbolNode('x', 0), const SymbolNode('listVars', 2)],
          const [],
          customEval,
        ).symbolList('vars'),
      ).deepEquals(['x', 'y']);
      check(
        () => ArgumentBinder.bind(
          'f',
          symListSig,
          [const SymbolNode('x', 0), const SymbolNode('badList', 2)],
          const [],
          customEval,
        ),
      ).throws<ArgumentBindingException>();

      // exprList and rangeList from ListValue (valid and invalid)
      const exprListSig = FunctionSignature(
        positional: [ParamSpec.positional('es', type: ParamType.exprList)],
      );
      check(
        ArgumentBinder.bind(
          'f',
          exprListSig,
          [const SymbolNode('exprListVal', 0)],
          const [],
          customEval,
        ).exprList('es').length,
      ).equals(2);
      check(
        () => ArgumentBinder.bind(
          'f',
          exprListSig,
          [const SymbolNode('badExprList', 0)],
          const [],
          customEval,
        ),
      ).throws<ArgumentBindingException>();
      check(
        ArgumentBinder.bind(
          'f',
          rangeListSig,
          [const SymbolNode('rangeListVal', 0)],
          const [],
          customEval,
        ).rangeListOrNull('rs')?.length,
      ).equals(1);
      check(
        () => ArgumentBinder.bind(
          'f',
          rangeListSig,
          [const SymbolNode('badRangeList', 0)],
          const [],
          customEval,
        ),
      ).throws<ArgumentBindingException>();
    });

    test('parses Unicode constants, superscripts, implicit multiplication, and formats NablaParseException', () {
      final grammar = NablaGrammar();
      check(grammar.parse('π + ∞').toString()).equals('(pi + infinity)');
      check(grammar.parse('x² + x³ + x⁴').toString())
          .equals('(((x ^ 2) + (x ^ 3)) + (x ^ 4))');
      check(grammar.parse('2x + 3(x + 1)').toString())
          .equals('((2 * x) + (3 * (x + 1)))');
      try {
        grammar.parse('1 + +');
        check(false, because: 'expected NablaParseException').isTrue;
      } on NablaParseException catch (e) {
        check(e.toString()).contains('NablaParseException(');
      }
    });

    test('highlights comment lines, nested parentheses, and autolinks', () {
      final mathHtml = SyntaxHighlighter.highlightMathHtml('// comment\n((x))');
      check(mathHtml).contains('tok-comment');
      final mdHtml = SyntaxHighlighter.highlightMarkdownHtml(
        'Visit <http://example.com> or <mailto:a@b.c> and [a (b)](https://example.com).',
      );
      check(mdHtml).contains('http://example.com');
      check(mdHtml).contains('mailto:a@b.c');
    });

    test('binds arbitrary-precision integers via ParamType.integer and rejects overflow for machine int accessors', () {
      final big = BigInt.parse('2305843009213693951');
      const bigSig = FunctionSignature(
        positional: [ParamSpec.positional('n', type: ParamType.integer)],
      );
      final bound = ArgumentBinder.bind(
        'isPrime',
        bigSig,
        [ExprLeafNode(IntegerNumber(big), 0)],
        const [],
        (node, {boundSymbols = const {}}) =>
            ExprValue((node as ExprLeafNode).expr),
      );
      check(bound.integerNumber('n')).equals(IntegerNumber(big));
      check(() => bound.integer('n'))
          .throws<ArgumentBindingException>()
          .has('message', (e) => e.message)
          .contains('exceeds safe integer range');
      check(() => bound.integerOrNull('n'))
          .throws<ArgumentBindingException>()
          .has('message', (e) => e.message)
          .contains('exceeds safe integer range');
    });
  });
}
