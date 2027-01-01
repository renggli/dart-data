import 'package:data/symbolic.dart';
import 'package:meta/meta.dart';
import 'package:petitparser/petitparser.dart' hide Token;

import '../../../shared/html.dart';
import '../engine/commands.dart';
import '../language/lexer.dart';
import '../model/environment.dart';

/// Shared HTML syntax highlighter for math expressions and Markdown prose.
abstract final class SyntaxHighlighter {
  static final Set<String> _mathFuncNames = {
    for (final f in ExprSyntax.standardFunctions) f.name,
    ...ExprSyntax.standardUnaryFunctions.keys,
    ...ExprSyntax.standardBinaryFunctions.keys,
    ...ExprSyntax.standardVariadicFunctions.keys,
  };

  /// Highlights a notebook math expression into `.tok-*` HTML `<span>`s with
  /// depth-colored and cursor-matched brackets.
  static String highlightMathHtml(
    String source, {
    CommandRegistry? registry,
    Environment? environment,
    int? cursorOffset,
  }) {
    if (source.isEmpty) return '';
    final tokens = NablaLexer.tokenize(
      source,
      commands: registry?.allNames ?? const {},
      mathFuncs: _mathFuncNames,
      userFuncs: environment?.functions.keys.toSet() ?? const {},
    );

    final matchPair = _computeBracketMatches(tokens, cursorOffset);
    final buf = StringBuffer();
    var depth = 0;

    for (var i = 0; i < tokens.length; i++) {
      final tok = tokens[i];
      final escaped = escapeHtml(tok.text);

      if (_isOpenBracket(tok.kind) || _isCloseBracket(tok.kind)) {
        final isOpen = _isOpenBracket(tok.kind);
        if (!isOpen && depth > 0) depth--;
        final cls = StringBuffer('tok-bracket-${depth % 3}');
        if (matchPair.matchedIndices.contains(i)) {
          cls.write(' tok-bracket-match');
        }
        if (matchPair.mismatchedIndices.contains(i)) {
          cls.write(' tok-bracket-mismatch');
        }
        buf.write('<span class="$cls">$escaped</span>');
        if (isOpen) depth++;
        continue;
      }

      final cls = _tokenClass(tok.kind);
      if (cls == null) {
        buf.write(escaped);
      } else {
        buf.write('<span class="$cls">$escaped</span>');
      }
    }

    return buf.toString();
  }

  /// Highlights Markdown source with subtle syntax coloring for headings,
  /// `$...$` math spans, `{{...}}` interpolations, and fenced blocks.
  static String highlightMarkdownHtml(String source) {
    if (source.isEmpty) return '';
    final lines = source.split('\n');
    final out = <String>[];
    var inMathBlock = false;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed == '```math') {
        inMathBlock = true;
        out.add('<span class="tok-comment">${escapeHtml(line)}</span>');
        continue;
      }
      if (trimmed == '```' && inMathBlock) {
        inMathBlock = false;
        out.add('<span class="tok-comment">${escapeHtml(line)}</span>');
        continue;
      }
      if (inMathBlock) {
        out.add(highlightMathHtml(line));
        continue;
      }
      if (trimmed.startsWith('#')) {
        out.add('<span class="tok-command">${escapeHtml(line)}</span>');
        continue;
      }
      if (trimmed.startsWith('>')) {
        out.add('<span class="tok-comment">${escapeHtml(line)}</span>');
        continue;
      }
      out.add(_highlightMarkdownInline(line));
    }
    return out.join('\n');
  }

  /// Underlying anchored PetitParser [Parser] for Markdown inline highlighting.
  @visibleForTesting
  static Parser<List<String>> get markdownInlineParser =>
      _markdownInlineHighlighter;

  static final Parser<List<String>> _markdownInlineHighlighter =
      _buildMarkdownInlineHighlighter();

  static String _highlightMarkdownInline(String line) {
    if (line.isEmpty) return '';
    return _markdownInlineHighlighter.parse(line).value.join();
  }

  static Parser<List<String>> _buildMarkdownInlineHighlighter() {
    final interpolation =
        seq3(
          string('{{'),
          string('}}').neg().star(),
          string('}}'),
        ).flatten().map(
          (raw) => '<span class="tok-result-ref">${escapeHtml(raw)}</span>',
        );

    final displayMath =
        seq3(
          string(r'$$'),
          string(r'$$').neg().plus(),
          string(r'$$'),
        ).flatten().map(
          (raw) => '<span class="tok-math-func">${escapeHtml(raw)}</span>',
        );

    final inlineMath = seq3(char(r'$'), noneOf(r'$').plus(), char(r'$'))
        .flatten()
        .map((raw) => '<span class="tok-math-func">${escapeHtml(raw)}</span>');

    final inlineCode = seq3(char('`'), noneOf('`').star(), char('`'))
        .flatten()
        .map((raw) => '<span class="tok-string">${escapeHtml(raw)}</span>');

    final labelSegment = undefined<Object>();
    labelSegment.set(
      seq3(
        char('['),
        <Parser<Object>>[
          seq2(char(r'\'), any()),
          labelSegment,
          noneOf(r'[]\'),
        ].toChoiceParser().star(),
        char(']'),
      ),
    );

    final urlSegment = undefined<Object>();
    urlSegment.set(
      seq3(
        char('('),
        <Parser<Object>>[urlSegment, noneOf('()')].toChoiceParser().star(),
        char(')'),
      ),
    );

    final link = seq2(labelSegment.flatten(), urlSegment.flatten()).map2(
      (label, url) =>
          '<span class="tok-command">${escapeHtml(label)}</span>'
          '<span class="tok-string">${escapeHtml(url)}</span>',
    );

    final autolink =
        seq3(
          <Parser<String>>[
            string('<https://'),
            string('<http://'),
            string('<mailto:'),
          ].toChoiceParser(),
          noneOf('>').star(),
          char('>'),
        ).flatten().map(
          (raw) => '<span class="tok-string">${escapeHtml(raw)}</span>',
        );

    final plainRun = noneOf(r'{$`[<').plusString().map(escapeHtml);
    final plainChar = any().map(escapeHtml);

    return resolve(
      <Parser<String>>[
        interpolation,
        displayMath,
        inlineMath,
        inlineCode,
        link,
        autolink,
        plainRun,
        plainChar,
      ].toChoiceParser().star().end(),
    );
  }

  static ({Set<int> matchedIndices, Set<int> mismatchedIndices})
  _computeBracketMatches(List<Token> tokens, int? cursor) {
    final stack = <({int index, TokenKind kind})>[];
    final pairs = <int, int>{};
    final mismatched = <int>{};

    for (var i = 0; i < tokens.length; i++) {
      final k = tokens[i].kind;
      if (_isOpenBracket(k)) {
        stack.add((index: i, kind: k));
      } else if (_isCloseBracket(k)) {
        if (stack.isNotEmpty && _bracketsMatch(stack.last.kind, k)) {
          final open = stack.removeLast();
          pairs[open.index] = i;
          pairs[i] = open.index;
        } else {
          mismatched.add(i);
        }
      }
    }
    for (final unclosed in stack) {
      mismatched.add(unclosed.index);
    }

    final matched = <int>{};
    if (cursor != null) {
      for (var i = 0; i < tokens.length; i++) {
        final tok = tokens[i];
        if ((tok.start == cursor || tok.end == cursor) &&
            pairs.containsKey(i)) {
          matched.add(i);
          matched.add(pairs[i]!);
        }
      }
    }
    return (matchedIndices: matched, mismatchedIndices: mismatched);
  }

  static bool _isOpenBracket(TokenKind k) =>
      k == TokenKind.lparen || k == TokenKind.lbracket || k == TokenKind.lbrace;

  static bool _isCloseBracket(TokenKind k) =>
      k == TokenKind.rparen || k == TokenKind.rbracket || k == TokenKind.rbrace;

  static bool _bracketsMatch(TokenKind open, TokenKind close) =>
      (open == TokenKind.lparen && close == TokenKind.rparen) ||
      (open == TokenKind.lbracket && close == TokenKind.rbracket) ||
      (open == TokenKind.lbrace && close == TokenKind.rbrace);

  static String? _tokenClass(TokenKind kind) => switch (kind) {
    TokenKind.number => 'tok-number',
    TokenKind.string => 'tok-string',
    TokenKind.boolean => 'tok-boolean',
    TokenKind.constant => 'tok-constant',
    TokenKind.command => 'tok-command',
    TokenKind.mathFunc => 'tok-math-func',
    TokenKind.userFunc => 'tok-user-func',
    TokenKind.variable => 'tok-variable',
    TokenKind.paramLabel => 'tok-param-label',
    TokenKind.resultRef => 'tok-result-ref',
    TokenKind.operator => 'tok-operator',
    TokenKind.comment => 'tok-comment',
    TokenKind.error => 'tok-error',
    _ => null,
  };
}
