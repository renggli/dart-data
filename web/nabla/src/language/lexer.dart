import 'package:meta/meta.dart';
import 'package:petitparser/petitparser.dart' hide Token;
import 'package:petitparser/petitparser.dart' as pp show Token;

/// Lexical token categories for the notebook math language.
enum TokenKind {
  number,
  string,
  boolean,
  constant,
  command,
  mathFunc,
  userFunc,
  variable,
  paramLabel,
  resultRef,
  operator,
  lparen,
  rparen,
  lbracket,
  rbracket,
  lbrace,
  rbrace,
  comma,
  colon,
  semicolon,
  newline,
  comment,
  whitespace,
  error,
}

/// A single source-span token produced by [NablaLexer].
final class Token {
  const new(this.kind, this.start, this.end, this.text);

  final TokenKind kind;
  final int start;
  final int end;
  final String text;

  /// Character length of this token span.
  int get length => end - start;

  @override
  String toString() => 'Token($kind, $start..$end, "$text")';
}

/// PetitParser-backed, span-preserving lexer for the notebook math language.
///
/// Never throws; every character in `[0, source.length)` is covered by exactly
/// one [Token] in order.
abstract final class NablaLexer {
  /// Built-in mathematical constant identifiers highlighted by the lexer.
  static const Set<String> defaultConstants = {
    'pi',
    'π',
    'e',
    'i',
    'infinity',
    '∞',
    'undefined',
  };

  /// Underlying anchored PetitParser [Parser] for lexing math cell source.
  @visibleForTesting
  static Parser<List<Token>> get parser => _tokenStreamParser;

  /// Returns `true` if [ch] is an ASCII identifier or digit code unit
  /// (`A-Z`, `a-z`, `0-9`, or `_`).
  static bool isIdentPart(int ch) =>
      (ch >= 65 && ch <= 90) ||
      (ch >= 97 && ch <= 122) ||
      (ch >= 48 && ch <= 57) ||
      ch == 95;

  /// Tokenizes [source] into contiguous [Token] spans.
  static List<Token> tokenize(
    String source, {
    Set<String> commands = const {},
    Set<String> mathFuncs = const {},
    Set<String> userFuncs = const {},
  }) {
    if (source.isEmpty) return const [];
    final raw = _tokenStreamParser.parse(source).value;
    if (commands.isEmpty && mathFuncs.isEmpty && userFuncs.isEmpty) {
      return raw;
    }
    return [
      for (final tok in raw)
        if (tok.kind == TokenKind.variable)
          _classifyVariable(
            tok,
            commands: commands,
            mathFuncs: mathFuncs,
            userFuncs: userFuncs,
          )
        else
          tok,
    ];
  }

  static Token _classifyVariable(
    Token tok, {
    required Set<String> commands,
    required Set<String> mathFuncs,
    required Set<String> userFuncs,
  }) {
    final text = tok.text;
    if (commands.contains(text)) {
      return Token(TokenKind.command, tok.start, tok.end, text);
    }
    if (userFuncs.contains(text)) {
      return Token(TokenKind.userFunc, tok.start, tok.end, text);
    }
    if (mathFuncs.contains(text)) {
      return Token(TokenKind.mathFunc, tok.start, tok.end, text);
    }
    return tok;
  }

  static final Parser<List<Token>> _tokenStreamParser = _buildParser();

  static Parser<List<Token>> _buildParser() {
    Token makeToken(TokenKind kind, pp.Token<Object> tok) =>
        Token(kind, tok.start, tok.stop, tok.input);

    final nl = <Parser<String>>[
      string('\r\n'),
      anyOf('\r\n'),
    ].toChoiceParser().token().map((tok) => makeToken(TokenKind.newline, tok));

    final hSpace = anyOf(' \t')
        .plusString()
        .token()
        .map((tok) => makeToken(TokenKind.whitespace, tok));

    final comment = seq2(
      string('//'),
      noneOf('\r\n').starString(),
    ).token().map((tok) => makeToken(TokenKind.comment, tok));

    Parser<Token> quotedString(String quote) {
      final charPart = <Parser<Object>>[
        seq2(char(r'\'), noneOf('\r\n').optional()),
        noneOf('$quote\\\r\n'),
      ].toChoiceParser();
      return seq3(
        char(quote),
        charPart.star(),
        char(quote).optional(),
      ).token().map((tok) {
        final (_, _, closing) = tok.value;
        return Token(
          closing != null ? TokenKind.string : TokenKind.error,
          tok.start,
          tok.stop,
          tok.input,
        );
      });
    }

    final resultRef = seq4(
      string('r['),
      char('-').optional(),
      digit().plusString(),
      char(']'),
    ).token().map((tok) => makeToken(TokenKind.resultRef, tok));

    final multiCharOp = <Parser<String>>[
      string('..'),
      string('<='),
      string('>='),
      string('!='),
      string('=='),
      string(':='),
    ].toChoiceParser().token().map((tok) => makeToken(TokenKind.operator, tok));

    final exponent = seq3(
      anyOf('eE'),
      anyOf('+-').optional(),
      digit().plusString(),
    );
    final intWithOptFrac = seq2<String, Object?>(
      digit().plusString(),
      seq2(char('.'), seq2(char('.').not(), digit().starString())).optional(),
    );
    final leadingFrac = seq2(char('.'), digit().plusString());
    final number = seq2<Object, Object?>(
      <Parser<Object>>[intWithOptFrac, leadingFrac].toChoiceParser(),
      exponent.optional(),
    ).token().map((tok) => makeToken(TokenKind.number, tok));

    final delim = anyOf('()[]{},;:').token().map((tok) {
      final kind = switch (tok.value) {
        '(' => TokenKind.lparen,
        ')' => TokenKind.rparen,
        '[' => TokenKind.lbracket,
        ']' => TokenKind.rbracket,
        '{' => TokenKind.lbrace,
        '}' => TokenKind.rbrace,
        ',' => TokenKind.comma,
        ';' => TokenKind.semicolon,
        _ => TokenKind.colon,
      };
      return makeToken(kind, tok);
    });

    final singleCharOp = anyOf('+-*/^ˆ\u0302‸＾=<>!≤≥≠×·÷−–√²³⁴')
        .token()
        .map((tok) => makeToken(TokenKind.operator, tok));

    final unicodeConst = anyOf('π∞')
        .token()
        .map((tok) => makeToken(TokenKind.constant, tok));

    final paramLabelLookahead = seq3(
      anyOf(' \t').star(),
      char(':'),
      char('=').not(),
    ).and();

    final ident =
        seq2(
          noneOf(_nonIdentChars).plusString().token(),
          paramLabelLookahead.optional(),
        ).map2((tok, isParamLabel) {
          final text = tok.value;
          final TokenKind kind;
          if (isParamLabel != null) {
            kind = TokenKind.paramLabel;
          } else if (text == 'and' || text == 'or' || text == 'not') {
            kind = TokenKind.operator;
          } else if (text == 'true' || text == 'false') {
            kind = TokenKind.boolean;
          } else if (defaultConstants.contains(text)) {
            kind = TokenKind.constant;
          } else {
            kind = TokenKind.variable;
          }
          return Token(kind, tok.start, tok.stop, text);
        });

    final fallback = any().token().map(
      (tok) => makeToken(TokenKind.error, tok),
    );

    return <Parser<Token>>[
      nl,
      hSpace,
      comment,
      quotedString("'"),
      quotedString('"'),
      resultRef,
      multiCharOp,
      number,
      delim,
      singleCharOp,
      unicodeConst,
      ident,
      fallback,
    ].toChoiceParser().star().end();
  }

  static const String _nonIdentChars =
      ' \t\r\n+-*/^ˆ\u0302‸＾()[]{},;:.=<>!&|~?@#\$%\\\'"`´¨˜−–×·÷≤≥≠²³⁴√π∞';
}
