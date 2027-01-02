import 'package:data/symbolic.dart';
import 'package:meta/meta.dart';
import 'package:petitparser/petitparser.dart';

import 'lexer.dart';

/// Block-level Markdown AST node.
sealed class MdBlock {
  const new();
}

/// ATX heading block (`#` through `######`).
final class MdHeading extends MdBlock {
  const new(this.level, this.inlines);

  final int level;
  final List<MdInline> inlines;
}

/// Paragraph block containing inline Markdown elements.
final class MdParagraph extends MdBlock {
  const new(this.inlines);

  final List<MdInline> inlines;
}

/// Fenced code block (` ```language ... ``` `).
final class MdCodeBlock extends MdBlock {
  const new(this.language, this.code);

  final String language;
  final String code;
}

/// Blockquote container wrapping nested block elements (`> ...`).
final class MdBlockquote extends MdBlock {
  const new(this.blocks);

  final List<MdBlock> blocks;
}

/// Unordered bullet list block (`-`, `*`, or `+`).
final class MdUnorderedList extends MdBlock {
  const new(this.items);

  final List<List<MdInline>> items;
}

/// Ordered numbered list block (`1.`, `2.`, ...).
final class MdOrderedList extends MdBlock {
  const new(this.items, {this.start = 1});

  final List<List<MdInline>> items;
  final int start;
}

/// Pipe-delimited Markdown table block with header and body rows.
final class MdTable extends MdBlock {
  const new(this.headers, this.rows);

  final List<List<MdInline>> headers;
  final List<List<List<MdInline>>> rows;
}

/// Horizontal thematic break (`---`, `***`, or `___`).
final class MdHorizontalRule extends MdBlock {
  const new();
}

/// Display-mode mathematical formula block (`$$ ... $$`).
final class MdDisplayMath extends MdBlock {
  const new(this.exprText);

  final String exprText;
}

/// Inline-level Markdown AST node.
sealed class MdInline {
  const new();
}

/// Plain text inline run.
final class MdText extends MdInline {
  const new(this.text);

  final String text;
}

/// Strong emphasis inline span (`**...**` or `__...__`).
final class MdBold extends MdInline {
  const new(this.children);

  final List<MdInline> children;
}

/// Italic emphasis inline span (`*...*` or `_..._`).
final class MdItalic extends MdInline {
  const new(this.children);

  final List<MdInline> children;
}

/// Strikethrough inline span (`~~...~~`).
final class MdStrike extends MdInline {
  const new(this.children);

  final List<MdInline> children;
}

/// Inline monospace code span (`` `...` ``).
final class MdCodeSpan extends MdInline {
  const new(this.code);

  final String code;
}

/// Hyperlink inline span (`[label](url "title")`).
final class MdLink extends MdInline {
  const new(this.label, this.url, {this.title});

  final List<MdInline> label;
  final String url;
  final String? title;
}

/// Inline mathematical formula span (`$...$`).
final class MdInlineMath extends MdInline {
  const new(this.exprText);

  final String exprText;
}

/// Live evaluated interpolation span (`{{expr}}`, `{{symbol}}`, or `{{r[n]}}`).
final class MdInterpolation extends MdInline {
  const new(this.target, {this.resultId, this.symbol});

  final String target;
  final int? resultId;
  final String? symbol;
}

/// PetitParser-backed Markdown + inline/display math + live interpolation parser.
abstract final class MarkdownParser {
  /// Underlying anchored PetitParser [Parser] for block-level Markdown documents.
  @visibleForTesting
  static Parser<List<MdBlock>> get blockParser => _blockGrammar.parser;

  /// Underlying anchored PetitParser [Parser] for inline Markdown spans.
  @visibleForTesting
  static Parser<List<MdInline>> get inlineParser => _inlineGrammar.parser;

  /// Underlying anchored PetitParser [Parser] for extended LaTeX expressions.
  @visibleForTesting
  static Parser<Expr?> get latexExtendedParser => _latexExtendedGrammar.parser;

  /// Underlying anchored PetitParser [Parser] for LaTeX-to-Expr normalization.
  @visibleForTesting
  static Parser<String> get latexNormalizerParser =>
      _latexNormalizerGrammar.parser;

  /// All internal PetitParser sub-parsers exposed for grammar linting.
  @visibleForTesting
  static List<Parser<Object?>> get allParsers => [
    blockParser,
    inlineParser,
    latexExtendedParser,
    latexNormalizerParser,
    _resultRefParser,
    _resultRefIgnoreCaseParser,
    _uriSchemeParser,
    _LatexExtendedGrammar.iteratedSubParser,
    _LatexExtendedGrammar.limitSubParser,
    _LatexExtendedGrammar.caseConditionUnwrapParser,
    _LatexExtendedGrammar.caseConditionCleanParser,
    _LatexNormalizerGrammar.leibnizDenParser,
    _LatexNormalizerGrammar.leibnizNum1Parser,
    _LatexNormalizerGrammar.leibnizNumNParser,
  ];

  /// Parses an inline or display math snippet written in either canonical
  /// `Expr` syntax or common LaTeX notation (`\frac`, `\sqrt`, Greek letters,
  /// `\sin`, `^{...}`, `\left`/`\right`, `\begin{cases}`, `\sum`, `\prod`,
  /// `\int`, `\lim`).
  static Expr? parseMathSnippet(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final direct = Expr.tryParse(trimmed);
    if (direct != null) return direct;
    if (!trimmed.contains(r'\') && !trimmed.contains('{')) {
      return _latexSyntax.tryParse(trimmed);
    }
    final extended = _latexExtendedGrammar.parseExtended(trimmed);
    if (extended != null) return extended;
    final normalized = _latexNormalizerGrammar.normalize(trimmed);
    return normalized == null ? null : _latexSyntax.tryParse(normalized);
  }

  /// Extracts unique trimmed `{{...}}` interpolation target strings from a
  /// Markdown source string.
  static Set<String> extractInterpolations(String source) {
    final targets = <String>{};
    void visitInlines(List<MdInline> inlines) {
      for (final node in inlines) {
        switch (node) {
          case MdInterpolation(:final target):
            targets.add(target);
          case MdBold(:final children) ||
              MdItalic(:final children) ||
              MdStrike(:final children) ||
              MdLink(label: final children):
            visitInlines(children);
          case MdText() || MdCodeSpan() || MdInlineMath():
            break;
        }
      }
    }

    void visitBlocks(List<MdBlock> blocks) {
      for (final block in blocks) {
        switch (block) {
          case MdHeading(:final inlines) || MdParagraph(:final inlines):
            visitInlines(inlines);
          case MdBlockquote(:final blocks):
            visitBlocks(blocks);
          case MdUnorderedList(:final items) || MdOrderedList(:final items):
            for (final item in items) {
              visitInlines(item);
            }
          case MdTable(:final headers, :final rows):
            for (final header in headers) {
              visitInlines(header);
            }
            for (final row in rows) {
              for (final cell in row) {
                visitInlines(cell);
              }
            }
          case MdCodeBlock() || MdHorizontalRule() || MdDisplayMath():
            break;
        }
      }
    }

    visitBlocks(parseBlocks(source));
    return targets;
  }

  /// Extracts `r[n]` result IDs and identifier symbol names referenced inside
  /// `{{...}}` interpolations in a Markdown source string.
  static ({Set<int> results, Set<String> symbols}) extractReferences(
    String source,
  ) {
    final results = <int>{};
    final symbols = <String>{};
    for (final raw in extractInterpolations(source)) {
      final directRef = _parseResultRefId(raw);
      if (directRef != null) {
        results.add(directRef);
        continue;
      }
      for (final token in NablaLexer.tokenize(raw)) {
        if (token.kind == TokenKind.resultRef) {
          final id = _parseResultRefId(token.text);
          if (id != null) results.add(id);
        } else if (token.kind == TokenKind.variable ||
            token.kind == TokenKind.constant) {
          symbols.add(token.text);
        }
      }
    }
    return (results: results, symbols: symbols);
  }

  /// Parses [source] into a list of [MdBlock] nodes.
  static List<MdBlock> parseBlocks(String source) {
    if (source.isEmpty) return const [];
    final result = _blockGrammar.parser.parse(source);
    if (result is Success<List<MdBlock>>) {
      return result.value;
    }
    return [MdParagraph(parseInlines(source.trim()))];
  }

  /// Parses inline Markdown spans including `$expr$` and `{{ref}}`.
  static List<MdInline> parseInlines(String text) {
    if (text.isEmpty) return const [];
    final result = _inlineGrammar.parser.parse(text);
    if (result is Success<List<MdInline>>) {
      return result.value;
    }
    return [MdText(text)];
  }

  /// Extracts plain text from parsed inline nodes (used for heading slugs).
  static String plainTextOf(List<MdInline> inlines) {
    final buf = StringBuffer();
    void walk(List<MdInline> nodes) {
      for (final node in nodes) {
        switch (node) {
          case MdText(:final text):
            buf.write(text);
          case MdBold(:final children) ||
              MdItalic(:final children) ||
              MdStrike(:final children) ||
              MdLink(label: final children):
            walk(children);
          case MdCodeSpan(:final code):
            buf.write(code);
          case MdInlineMath(:final exprText):
            buf.write(exprText);
          case MdInterpolation(:final target):
            buf.write(target);
        }
      }
    }

    walk(inlines);
    return buf.toString();
  }

  /// Generates a deterministic GitHub-style URL slug for a Markdown heading.
  static String slugifyHeading(String text) {
    final cleaned = text
        .trim()
        .toLowerCase()
        .replaceAll(_slugStripRe, '')
        .replaceAll(_slugDashRe, '-')
        .replaceAll(_slugEdgeDashRe, '');
    return cleaned.isEmpty ? 'section' : cleaned;
  }

  /// Allocates a unique heading slug for [inlines] within a document, appending
  /// `-1`, `-2`, ... when identical heading titles repeat.
  static String allocateHeadingSlug(
    List<MdInline> inlines,
    Map<String, int> slugCounts,
  ) {
    final base = slugifyHeading(plainTextOf(inlines));
    final count = slugCounts[base] ?? 0;
    slugCounts[base] = count + 1;
    return count == 0 ? base : '$base-$count';
  }

  /// Validates and classifies a Markdown link URL.
  ///
  /// Allows internal `#anchor` links, `http:`, `https:`, `mailto:`, and
  /// relative paths. Rejects unsafe schemes (`javascript:`, `data:`,
  /// `vbscript:`, etc.) by returning `null`.
  static ({String href, bool isInternal})? sanitizeLinkUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    for (var i = 0; i < trimmed.length; i++) {
      final cu = trimmed.codeUnitAt(i);
      if (cu <= 0x1F || cu == 0x7F) return null;
    }
    if (trimmed.startsWith('#')) {
      final fragment = trimmed.substring(1).trim();
      if (fragment.isEmpty) return null;
      return (href: '#$fragment', isInternal: true);
    }
    if (_uriSchemeParser.parse(trimmed) case Success<String>(
      value: final scheme,
    )) {
      if (!_allowedSchemes.contains(scheme.toLowerCase())) return null;
      return (href: trimmed, isInternal: false);
    }
    // Reject protocol-relative `//...` URLs without an explicit scheme.
    if (trimmed.startsWith('//')) return null;
    return (href: trimmed, isInternal: false);
  }

  /// Normalizes an internal anchor fragment (e.g. `#r[1]` -> `r1`,
  /// `#My%20Section` -> `My Section`).
  static String normalizeAnchorTarget(String raw) {
    var target = raw.trim();
    if (target.startsWith('#')) target = target.substring(1).trim();
    try {
      target = Uri.decodeComponent(target);
    } on ArgumentError {
      // Keep raw target if percent-encoding is malformed.
    }
    final cellRef = _parseResultRefId(target, ignoreCase: true);
    if (cellRef != null) return 'r$cellRef';
    return target;
  }

  static final _MarkdownInlineGrammar _inlineGrammar = _MarkdownInlineGrammar();
  static final _MarkdownBlockGrammar _blockGrammar = _MarkdownBlockGrammar();
  static final _LatexExtendedGrammar _latexExtendedGrammar =
      _LatexExtendedGrammar();
  static final _LatexNormalizerGrammar _latexNormalizerGrammar =
      _LatexNormalizerGrammar();
  static final ExprSyntax _latexSyntax = ExprSyntax(
    implicitMultiplication: true,
  );

  static final Parser<int> _resultRefParser = seq3(
    string('r['),
    digit().plusString().map(int.parse),
    char(']'),
  ).map3((_, id, _) => id).end();

  static final Parser<int> _resultRefIgnoreCaseParser = seq3(
    string('r[', ignoreCase: true),
    digit().plusString().map(int.parse),
    char(']'),
  ).map3((_, id, _) => id).end();

  static final Parser<String> _uriSchemeParser = seq2(
    seq2(
      pattern('a-zA-Z'),
      pattern('a-zA-Z0-9+.-').starString(),
    ).flatten(message: 'URI scheme expected'),
    char(':'),
  ).map2((scheme, _) => scheme);

  static final RegExp _slugStripRe = RegExp(r'[^\p{L}\p{N}\s-]', unicode: true);
  static final RegExp _slugDashRe = RegExp(r'[\s-]+');
  static final RegExp _slugEdgeDashRe = RegExp(r'^-+|-+$');
  static const Set<String> _allowedSchemes = {'http', 'https', 'mailto'};

  static int? _parseResultRefId(String raw, {bool ignoreCase = false}) {
    final parser = ignoreCase ? _resultRefIgnoreCaseParser : _resultRefParser;
    return switch (parser.parse(raw)) {
      Success<int>(:final value) => value,
      Failure() => null,
    };
  }
}

/// PetitParser [GrammarDefinition] for block-level Markdown documents
/// (headings, fenced code blocks, `$$...$$` display math, thematic breaks,
/// blockquotes, pipe tables with escaped pipes, lists, and paragraphs).
final class _MarkdownBlockGrammar extends GrammarDefinition<List<MdBlock>> {
  late final Parser<List<MdBlock>> parser = build();

  @override
  Parser<List<MdBlock>> start() => ref0(document).end();

  Parser<String> hSpace() => anyOf(' \t').starString();

  Parser<String> hSpacePlus() => anyOf(' \t').plusString();

  Parser<String> lineRest() => noneOf('\r\n').starString();

  Parser<void> eolOrEnd() => [newline(), endOfInput()].toChoiceParser();

  Parser<void> blankLine() => seq2(ref0(hSpace), newline());

  Parser<List<MdBlock>> document() => seq3(
    ref0(blockItem).star(),
    ref0(blankLine).star(),
    ref0(hSpace),
  ).map3((blocks, _, _) => blocks);

  Parser<MdBlock> blockItem() =>
      seq2(ref0(blankLine).star(), ref0(block)).map2((_, b) => b);

  Parser<MdBlock> block() => [
    ref0(fencedCodeBlock),
    ref0(displayMath),
    ref0(horizontalRule),
    ref0(heading),
    ref0(blockquote),
    ref0(table),
    ref0(unorderedList),
    ref0(orderedList),
    ref0(paragraph),
  ].toChoiceParser();

  Parser<void> codeFenceClose() => seq2(ref0(hSpace), string('```'));

  Parser<String> codeBodyFullLine() => seq3(
    ref0(codeFenceClose).not(),
    ref0(lineRest),
    newline(),
  ).map3((_, line, _) => line);

  Parser<String> codeBodyFinalLine() => seq2(
    ref0(codeFenceClose).not(),
    noneOf('\r\n').plusString(),
  ).map2((_, line) => line);

  Parser<void> codeFenceCloseLine() =>
      seq3(ref0(codeFenceClose), ref0(lineRest), ref0(eolOrEnd));

  Parser<MdCodeBlock> fencedCodeBlock() => seq4(
    ref0(hSpace),
    string('```'),
    ref0(lineRest),
    [
      seq3(
        newline(),
        ref0(codeBodyFullLine).star(),
        [
          ref0(codeFenceCloseLine).map((_) => const <String>[]),
          ref0(codeBodyFinalLine).map((line) => [line]),
          endOfInput().map((_) => const <String>[]),
        ].toChoiceParser(),
      ).map3((_, fullLines, tail) => [...fullLines, ...tail]),
      endOfInput().map((_) => const <String>[]),
    ].toChoiceParser(),
  ).map4((_, _, lang, lines) => MdCodeBlock(lang.trim(), lines.join('\n')));

  Parser<void> displayMathCloseMarker() =>
      seq3(string(r'$$'), ref0(hSpace), ref0(eolOrEnd));

  Parser<MdDisplayMath> displayMathSingleLine() => seq4(
    ref0(hSpace),
    string(r'$$'),
    noneOf('\r\n')
        .plusLazy(ref0(displayMathCloseMarker))
        .flatten(message: 'display math expression expected'),
    ref0(displayMathCloseMarker),
  ).map4((_, _, expr, _) => MdDisplayMath(expr.trim()));

  Parser<String> displayMathClosingLine() => seq2(
    noneOf('\r\n')
        .starLazy(ref0(displayMathCloseMarker))
        .flatten(message: 'display math closing line expected'),
    ref0(displayMathCloseMarker),
  ).map2((beforeClose, _) => beforeClose.trim());

  Parser<String> displayMathBodyFullLine() => seq3(
    ref0(displayMathClosingLine).not(),
    ref0(lineRest),
    newline(),
  ).map3((_, line, _) => line);

  Parser<String> displayMathBodyFinalLine() => seq2(
    ref0(displayMathClosingLine).not(),
    noneOf('\r\n').plusString(),
  ).map2((_, line) => line);

  Parser<MdDisplayMath> displayMathMultiLine() =>
      seq4(
        ref0(hSpace),
        string(r'$$'),
        ref0(lineRest),
        [
          seq3(
            newline(),
            ref0(displayMathBodyFullLine).star(),
            [
              ref0(displayMathClosingLine).map(
                (beforeClose) =>
                    beforeClose.isEmpty ? const <String>[] : [beforeClose],
              ),
              ref0(displayMathBodyFinalLine).map((line) => [line]),
              endOfInput().map((_) => const <String>[]),
            ].toChoiceParser(),
          ).map3((_, fullLines, tail) => [...fullLines, ...tail]),
          endOfInput().map((_) => const <String>[]),
        ].toChoiceParser(),
      ).map4((_, _, firstRest, bodyLines) {
        final first = firstRest.trim();
        final allLines = <String>[if (first.isNotEmpty) first, ...bodyLines];
        return MdDisplayMath(allLines.join('\n').trim());
      });

  Parser<MdDisplayMath> displayMath() => [
    ref0(displayMathSingleLine),
    ref0(displayMathMultiLine),
  ].toChoiceParser();

  Parser<MdHorizontalRule> horizontalRule() => seq4(
    ref0(hSpace),
    [
      char('*').repeatString(3, unbounded),
      char('-').repeatString(3, unbounded),
      char('_').repeatString(3, unbounded),
    ].toChoiceParser(),
    ref0(hSpace),
    ref0(eolOrEnd),
  ).map4((_, _, _, _) => const MdHorizontalRule());

  Parser<String> nonEmptyLineContent() => seq2(
    noneOf(' \t\r\n'),
    ref0(lineRest),
  ).flatten(message: 'line content expected');

  Parser<MdHeading> heading() =>
      seq5(
        ref0(hSpace),
        char('#').repeatString(1, 6),
        ref0(hSpacePlus),
        ref0(nonEmptyLineContent),
        ref0(eolOrEnd),
      ).map5(
        (_, hashes, _, text, _) =>
            MdHeading(hashes.length, MarkdownParser.parseInlines(text.trim())),
      );

  Parser<String> blockquoteLine() => seq5(
    ref0(hSpace),
    char('>'),
    char(' ').optional(),
    ref0(lineRest),
    ref0(eolOrEnd),
  ).map5((_, _, _, content, _) => content.trimRight());

  Parser<MdBlockquote> blockquote() => ref0(blockquoteLine).plus().map(
    (lines) => MdBlockquote(MarkdownParser.parseBlocks(lines.join('\n'))),
  );

  Parser<String> tableCellSegment() => [
    string(r'\|').map((_) => '|'),
    string(r'\\'),
    noneOf('|\\\r\n').plusString(),
    char(r'\'),
  ].toChoiceParser();

  Parser<String> tableCellRaw() =>
      ref0(tableCellSegment).star().map((parts) => parts.join().trim());

  Parser<String> tableCellNonEmptyRaw() =>
      ref0(tableCellSegment).plus().map((parts) => parts.join().trim());

  Parser<List<String>> tableRowCells() => [
    seq2(
      char('|'),
      ref0(tableCellRaw).plusSeparated(char('|')),
    ).map2((_, sep) => _stripTrailingEmptyCell(sep.elements)),
    seq2(
      ref0(tableCellNonEmptyRaw),
      seq2(char('|'), ref0(tableCellRaw)).map2((_, cell) => cell).plus(),
    ).map2((first, rest) => _stripTrailingEmptyCell([first, ...rest])),
  ].toChoiceParser();

  Parser<List<String>> tableHeaderRow() => seq3(
    ref0(hSpace),
    ref0(tableRowCells),
    newline(),
  ).map3((_, cells, _) => cells);

  Parser<void> tableSeparatorLine() => seq4(
    ref0(hSpace),
    seq2(
      seq2(anyOf(' \t|').star(), anyOf('-:')).and(),
      seq2(anyOf(' \t-:').star(), char('|')).and(),
    ),
    anyOf(' \t|-:').plusString(),
    ref0(eolOrEnd),
  );

  Parser<List<String>> tableDataRow() => seq3(
    ref0(hSpace),
    ref0(tableRowCells),
    ref0(eolOrEnd),
  ).map3((_, cells, _) => cells);

  Parser<MdTable> table() =>
      seq3(
        ref0(tableHeaderRow),
        ref0(tableSeparatorLine),
        ref0(tableDataRow).star(),
      ).map3(
        (headers, _, rows) => MdTable(
          [for (final cell in headers) MarkdownParser.parseInlines(cell)],
          [
            for (final row in rows)
              [for (final cell in row) MarkdownParser.parseInlines(cell)],
          ],
        ),
      );

  Parser<List<MdInline>> unorderedListItem() => seq5(
    ref0(hSpace),
    anyOf('-*+'),
    ref0(hSpacePlus),
    ref0(nonEmptyLineContent),
    ref0(eolOrEnd),
  ).map5((_, _, _, text, _) => MarkdownParser.parseInlines(text.trim()));

  Parser<MdUnorderedList> unorderedList() =>
      ref0(unorderedListItem).plus().map(MdUnorderedList.new);

  Parser<({int number, List<MdInline> inlines})> orderedListItem() =>
      seq6(
        ref0(hSpace),
        digit().plusString().map(int.parse),
        char('.'),
        ref0(hSpacePlus),
        ref0(nonEmptyLineContent),
        ref0(eolOrEnd),
      ).map6(
        (_, number, _, _, text, _) =>
            (number: number, inlines: MarkdownParser.parseInlines(text.trim())),
      );

  Parser<MdOrderedList> orderedList() => ref0(orderedListItem).plus().map(
    (items) => MdOrderedList([
      for (final item in items) item.inlines,
    ], start: items.first.number),
  );

  Parser<void> paragraphInterrupt() => [
    ref0(blankLine),
    ref0(codeFenceClose),
    seq2(ref0(hSpace), string(r'$$')),
    seq2(ref0(hSpace), char('>')),
    ref0(horizontalRule),
    seq4(
      ref0(hSpace),
      char('#').repeatString(1, 6),
      ref0(hSpacePlus),
      noneOf(' \t\r\n'),
    ),
    seq4(ref0(hSpace), anyOf('-*+'), ref0(hSpacePlus), noneOf(' \t\r\n')),
    seq5(
      ref0(hSpace),
      digit().plusString(),
      char('.'),
      ref0(hSpacePlus),
      noneOf(' \t\r\n'),
    ),
    seq2(ref0(tableHeaderRow), ref0(tableSeparatorLine)),
  ].toChoiceParser();

  Parser<String> paragraphLine() => seq3(
    ref0(hSpace),
    ref0(nonEmptyLineContent),
    ref0(eolOrEnd),
  ).map3((_, content, _) => content.trimRight());

  Parser<MdParagraph> paragraph() =>
      seq2(
        ref0(paragraphLine),
        seq2(
          ref0(paragraphInterrupt).not(),
          ref0(paragraphLine),
        ).map2((_, line) => line).star(),
      ).map2(
        (first, rest) => MdParagraph(
          MarkdownParser.parseInlines([first, ...rest].join(' ')),
        ),
      );

  static List<String> _stripTrailingEmptyCell(List<String> elements) {
    if (elements.length >= 2 && elements.last.isEmpty) {
      return elements.sublist(0, elements.length - 1);
    }
    return elements;
  }
}

/// PetitParser [GrammarDefinition] for inline Markdown spans (emphasis, code,
/// links with balanced brackets/parens, autolinks, `$...$` math, and
/// `{{...}}` interpolations).
final class _MarkdownInlineGrammar extends GrammarDefinition<List<MdInline>> {
  late final Parser<List<MdInline>> parser = build();

  @override
  Parser<List<MdInline>> start() =>
      ref0(inline).star().map(_coalesceText).end();

  Parser<String> hSpace() => anyOf(' \t').starString();

  Parser<String> hSpacePlus() => anyOf(' \t').plusString();

  Parser<MdInline> inline() => [
    ref0(escapedInline),
    ref0(codeSpan),
    ref0(interpolation),
    ref0(inlineMath),
    ref0(link),
    ref0(autolink),
    ref0(boldStar),
    ref0(boldUnder),
    ref0(strike),
    ref0(italicStar),
    ref0(italicUnder),
    ref0(plainTextRun),
    ref0(plainChar),
  ].toChoiceParser();

  Parser<MdInline> escapedInline() =>
      seq2(char(r'\'), any()).map2((_, c) => MdText(c));

  Parser<MdCodeSpan> codeSpan() => seq3(
    char('`'),
    noneOf('`').plusString(),
    char('`'),
  ).map3((_, code, _) => MdCodeSpan(code));

  Parser<MdInlineMath> inlineMath() => seq3(
    char(r'$'),
    noneOf(r'$').plusString(),
    char(r'$'),
  ).map3((_, expr, _) => MdInlineMath(expr.trim()));

  Parser<MdInterpolation> interpolation() =>
      seq3(
        string('{{'),
        string('}}').neg().plusString().where(
          (raw) => raw.trim().isNotEmpty,
          message: 'expression expected',
        ),
        string('}}'),
      ).map3((_, raw, _) {
        final target = raw.trim();
        final resultId = MarkdownParser._parseResultRefId(target);
        if (resultId != null) {
          return MdInterpolation(target, resultId: resultId);
        }
        return MdInterpolation(target, symbol: target);
      });

  Parser<MdBold> boldStar() => seq3(
    string('**'),
    seq2(string('**').not(), ref0(inline)).map2((_, node) => node).plus(),
    string('**'),
  ).map3((_, children, _) => MdBold(_coalesceText(children)));

  Parser<MdBold> boldUnder() => seq3(
    string('__'),
    seq2(string('__').not(), ref0(inline)).map2((_, node) => node).plus(),
    string('__'),
  ).map3((_, children, _) => MdBold(_coalesceText(children)));

  Parser<MdStrike> strike() => seq3(
    string('~~'),
    seq2(string('~~').not(), ref0(inline)).map2((_, node) => node).plus(),
    string('~~'),
  ).map3((_, children, _) => MdStrike(_coalesceText(children)));

  Parser<MdItalic> italicStar() => seq3(
    char('*'),
    seq2(char('*').not(), ref0(inline)).map2((_, node) => node).plus(),
    char('*'),
  ).map3((_, children, _) => MdItalic(_coalesceText(children)));

  Parser<MdItalic> italicUnder() => seq3(
    char('_'),
    seq2(char('_').not(), ref0(inline)).map2((_, node) => node).plus(),
    char('_'),
  ).map3((_, children, _) => MdItalic(_coalesceText(children)));

  Parser<String> angleUrl() => seq3(
    char('<'),
    noneOf('>\n').plusString(),
    char('>'),
  ).map3((_, url, _) => url);

  Parser<void> parenUrlSegment() => seq3(
    char('('),
    [
      ref0(parenUrlSegment),
      noneOf('() \t\n').plusString(),
    ].toChoiceParser().star(),
    char(')'),
  );

  Parser<String> bareUrl() => [
    ref0(parenUrlSegment),
    noneOf('() \t\n').plusString(),
  ].toChoiceParser().plus().flatten(message: 'URL expected');

  Parser<String> linkTitle() => [
    seq4(
      ref0(hSpacePlus),
      char('"'),
      noneOf('"\n').starString(),
      char('"'),
    ).map4((_, _, title, _) => title),
    seq4(
      ref0(hSpacePlus),
      char("'"),
      noneOf("'\n").starString(),
      char("'"),
    ).map4((_, _, title, _) => title),
  ].toChoiceParser();

  Parser<MdInline> labelInline() => [
    ref0(escapedInline),
    ref0(codeSpan),
    ref0(interpolation),
    ref0(inlineMath),
    ref0(boldStar),
    ref0(boldUnder),
    ref0(strike),
    ref0(italicStar),
    ref0(italicUnder),
    noneOf(r'[]\`${*_~').plusString().map(MdText.new),
    noneOf('[]').map(MdText.new),
  ].toChoiceParser();

  Parser<List<MdInline>> bracketedLabel() =>
      seq3(char('['), ref0(linkLabelPart).star(), char(']')).map3(
        (_, parts, _) => <MdInline>[
          const MdText('['),
          for (final part in parts) ...part,
          const MdText(']'),
        ],
      );

  Parser<List<MdInline>> linkLabelPart() => [
    ref0(bracketedLabel),
    ref0(labelInline).map((node) => [node]),
  ].toChoiceParser();

  Parser<MdLink> link() =>
      seq6(
        seq3(
          char('['),
          ref0(linkLabelPart)
              .plus()
              .map((parts) => [for (final p in parts) ...p]),
          char(']'),
        ),
        char('('),
        ref0(hSpace),
        [ref0(angleUrl), ref0(bareUrl)].toChoiceParser(),
        ref0(linkTitle).optional(),
        seq2(ref0(hSpace), char(')')),
      ).map6((labelPart, _, _, url, title, _) {
        final (_, label, _) = labelPart;
        return MdLink(_coalesceText(label), url, title: title);
      });

  Parser<MdLink> autolink() =>
      seq3(
        char('<'),
        seq2(
          [
            string('https://'),
            string('http://'),
            string('mailto:'),
          ].toChoiceParser(),
          noneOf('> \t\n').plusString(),
        ).flatten(message: 'autolink URL expected'),
        char('>'),
      ).map3((_, url, _) {
        final display = url.startsWith('mailto:') ? url.substring(7) : url;
        return MdLink([MdText(display)], url);
      });

  Parser<MdInline> plainTextRun() =>
      noneOf(r'\`${[<*_~').plusString().map(MdText.new);

  Parser<MdInline> plainChar() => any().map(MdText.new);

  static List<MdInline> _coalesceText(List<MdInline> nodes) {
    final out = <MdInline>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) {
        out.add(MdText(buf.toString()));
        buf.clear();
      }
    }

    for (final node in nodes) {
      if (node is MdText) {
        buf.write(node.text);
      } else {
        flush();
        out.add(node);
      }
    }
    flush();
    return out;
  }
}

/// Shared lexical and balanced-brace rules for LaTeX snippet grammars.
mixin _LatexLexicalGrammar<T> on GrammarDefinition<T> {
  Parser<void> ws() => whitespace().star();

  Parser<String> asciiLetter() => pattern('a-zA-Z');

  Parser<String> commandWord(String name) =>
      seq2(string('\\$name'), ref0(asciiLetter).not()).map2((_, _) => name);

  Parser<void> braceGroupRaw() =>
      seq3(char('{'), ref0(braceContent).star(), char('}'));

  Parser<String> braceGroup() => seq3(
    char('{'),
    ref0(braceContent).star().flatten(message: 'brace content expected'),
    char('}'),
  ).map3((_, inner, _) => inner);

  Parser<void> braceContent() =>
      [ref0(braceGroupRaw), noneOf('{}').plusString()].toChoiceParser();
}

/// PetitParser [GrammarDefinition] for extended LaTeX expressions
/// (`\begin{cases}`, `\sum`, `\prod`, `\int`, `\lim`, `\nabla`/`\Delta`, and
/// top-level relations).
final class _LatexExtendedGrammar extends GrammarDefinition<Expr?>
    with _LatexLexicalGrammar<Expr?> {
  late final Parser<Expr?> parser = build();

  @override
  Parser<Expr?> start() => ref0(extended).end();

  /// Attempts to parse [raw] as an extended LaTeX expression.
  Expr? parseExtended(String raw) => switch (parser.parse(raw)) {
    Success<Expr?>(:final value) => value,
    Failure() => null,
  };

  Parser<void> parenGroup() =>
      seq3(char('('), ref0(parenContent).star(), char(')'));

  Parser<void> parenContent() =>
      [ref0(parenGroup), noneOf('()').plusString()].toChoiceParser();

  Parser<void> envGroup() => seq3(
    seq2(string(r'\begin'), ref0(braceGroupRaw)),
    ref0(envContent).star(),
    seq2(string(r'\end'), ref0(braceGroupRaw)),
  );

  Parser<void> envContent() => [
    ref0(envGroup),
    noneOf(r'\').plusString(),
    seq2(string(r'\end{').not(), char(r'\')),
  ].toChoiceParser();

  Parser<String> scriptArg() => seq2(
    ref0(ws),
    [
      ref0(braceGroup),
      seq2(
        char(r'\'),
        pattern('a-zA-Z').plusString(),
      ).map2((_, cmd) => '\\$cmd'),
      any(),
    ].toChoiceParser(),
  ).map2((_, arg) => arg);

  Parser<String> subScript() =>
      seq3(ref0(ws), char('_'), ref0(scriptArg)).map3((_, _, arg) => arg);

  Parser<String> supScript() =>
      seq3(ref0(ws), char('^'), ref0(scriptArg)).map3((_, _, arg) => arg);

  Parser<({String? sub, String? sup})> scriptLimits() => [
    seq2(
      ref0(subScript),
      ref0(supScript).optional(),
    ).map2((sub, sup) => (sub: sub, sup: sup)),
    seq2(
      ref0(supScript),
      ref0(subScript).optional(),
    ).map2((sup, sub) => (sub: sub, sup: sup)),
  ].toChoiceParser();

  Parser<void> displayPrefix() =>
      seq2(ref1(commandWord, 'displaystyle'), ref0(ws)).star();

  Parser<Expr?> extended() => seq3(
    ref0(ws),
    ref0(displayPrefix),
    [
      ref0(topLevelRelation),
      ref0(casesExpr),
      ref0(sumExpr),
      ref0(prodExpr),
      ref0(integralExpr),
      ref0(limitExpr),
      ref0(prefixOpExpr),
    ].toChoiceParser(),
  ).map3((_, _, expr) => expr);

  Parser<RelationalOp> relationalOp() => [
    ref1(commandWord, 'leq').map((_) => RelationalOp.lessEqual),
    ref1(commandWord, 'le').map((_) => RelationalOp.lessEqual),
    ref1(commandWord, 'geq').map((_) => RelationalOp.greaterEqual),
    ref1(commandWord, 'ge').map((_) => RelationalOp.greaterEqual),
    ref1(commandWord, 'neq').map((_) => RelationalOp.notEqual),
    ref1(commandWord, 'ne').map((_) => RelationalOp.notEqual),
    string('<=').map((_) => RelationalOp.lessEqual),
    string('>=').map((_) => RelationalOp.greaterEqual),
    string('!=').map((_) => RelationalOp.notEqual),
    string('==').map((_) => RelationalOp.equal),
    char('=').map((_) => RelationalOp.equal),
    char('<').map((_) => RelationalOp.lessThan),
    char('>').map((_) => RelationalOp.greaterThan),
  ].toChoiceParser();

  Parser<void> nonRelationAtom() => [
    ref0(envGroup),
    ref0(braceGroupRaw),
    ref0(parenGroup),
    seq2(
      ref0(relationalOp).not(),
      [noneOf(r'{}()\=<>!').plusString(), any()].toChoiceParser(),
    ),
  ].toChoiceParser();

  Parser<Expr?> topLevelRelation() =>
      seq3(
        ref0(nonRelationAtom)
            .plus()
            .flatten(message: 'left-hand expression expected')
            .where(
              (s) => s.trim().isNotEmpty,
              message: 'left operand expected',
            ),
        ref0(relationalOp),
        any().plusString().where(
          (s) => s.trim().isNotEmpty,
          message: 'right operand expected',
        ),
      ).map3((leftRaw, op, rightRaw) {
        final lhs = MarkdownParser.parseMathSnippet(leftRaw.trim());
        final rhs = MarkdownParser.parseMathSnippet(rightRaw.trim());
        if (lhs == null || rhs == null) return null;
        return Relational(op, lhs, rhs);
      });

  Parser<void> caseRowEnd() =>
      [string(r'\\'), string(r'\end{cases}')].toChoiceParser();

  Parser<String> caseRowText() =>
      any().starLazy(ref0(caseRowEnd)).flatten(message: 'case row expected');

  Parser<Expr?> casesExpr() =>
      seq4(
        string(r'\begin{cases}'),
        ref0(caseRowText).plusSeparated(string(r'\\')),
        string(r'\end{cases}'),
        ref0(ws),
      ).map4((_, separated, _, _) {
        final branches = <PiecewiseBranch>[];
        Expr? otherwise;
        for (final rawRow in separated.elements) {
          final row = rawRow.trim();
          if (row.isEmpty) continue;
          final amp = row.indexOf('&');
          final exprText = (amp < 0 ? row : row.substring(0, amp)).trim();
          final condRaw = amp < 0 ? '' : row.substring(amp + 1).trim();
          final expr = MarkdownParser.parseMathSnippet(exprText);
          if (expr == null) return null;

          final condText = _cleanCaseCondition(condRaw);
          final lowerCond = condText.toLowerCase();
          if (condText.isEmpty ||
              lowerCond == 'otherwise' ||
              lowerCond == 'else') {
            otherwise = expr;
          } else {
            final cond = MarkdownParser.parseMathSnippet(condText);
            if (cond is! Relational) return null;
            branches.add((relation: cond, expr: expr));
          }
        }
        if (branches.isEmpty && otherwise == null) return null;
        return Piecewise(branches, otherwise: otherwise);
      });

  Parser<Expr?> sumExpr() =>
      seq3(
        ref1(commandWord, 'sum'),
        ref0(scriptLimits),
        any().plusString(),
      ).map3(
        (_, limits, bodyRaw) =>
            _buildIterated(limits, bodyRaw, isProduct: false),
      );

  Parser<Expr?> prodExpr() =>
      seq3(
        ref1(commandWord, 'prod'),
        ref0(scriptLimits),
        any().plusString(),
      ).map3(
        (_, limits, bodyRaw) =>
            _buildIterated(limits, bodyRaw, isProduct: true),
      );

  Parser<void> diffSpacing() => [
    seq2(char(r'\'), anyOf(',;!')),
    ref1(commandWord, 'quad'),
    whitespace(),
  ].toChoiceParser();

  Parser<String> trailingDifferential() => seq4(
    ref0(diffSpacing).star(),
    [string(r'\mathrm{d}'), char('d')].toChoiceParser(),
    ref0(ws),
    ref0(asciiLetter),
  ).map4((_, _, _, varName) => varName);

  Parser<void> integralDiffTail() =>
      seq3(ref0(trailingDifferential), ref0(ws), endOfInput());

  Parser<Expr?> integralExpr() =>
      seq5(
        ref1(commandWord, 'int'),
        ref0(scriptLimits).optional(),
        any()
            .starLazy(ref0(integralDiffTail))
            .flatten(message: 'integrand expected'),
        ref0(trailingDifferential),
        ref0(ws),
      ).map5((_, limits, integrandRaw, varName, _) {
        final trimmedIntegrand = integrandRaw.trim();
        final integrand = trimmedIntegrand.isEmpty
            ? IntegerNumber.one
            : MarkdownParser.parseMathSnippet(trimmedIntegrand);
        if (integrand == null) return null;
        if (limits == null) {
          return Integral(integrand, varName);
        }
        if (limits.sub != null && limits.sup != null) {
          final lower = MarkdownParser.parseMathSnippet(limits.sub!);
          final upper = MarkdownParser.parseMathSnippet(limits.sup!);
          if (lower == null || upper == null) return null;
          return Integral(integrand, varName, lower: lower, upper: upper);
        }
        return null;
      });

  Parser<Expr?> limitExpr() =>
      seq3(
        ref1(commandWord, 'lim'),
        ref0(scriptLimits),
        any().plusString(),
      ).map3((_, limits, bodyRaw) {
        final sub = limits.sub;
        if (sub == null) return null;
        final parsedSub = limitSubParser.parse(sub);
        if (parsedSub
            is! Success<
              ({String varName, String point, LimitDirection direction})
            >) {
          return null;
        }
        final (:varName, :point, :direction) = parsedSub.value;
        final pointExpr = MarkdownParser.parseMathSnippet(point);
        final body = MarkdownParser.parseMathSnippet(bodyRaw.trim());
        if (pointExpr == null || body == null) return null;
        return Limit(body, varName, pointExpr, direction: direction);
      });

  Parser<Expr?> prefixOpExpr() =>
      seq4(
        [
          ref1(commandWord, 'nabla'),
          ref1(commandWord, 'Delta'),
        ].toChoiceParser(),
        ref0(ws),
        pattern(r'a-zA-Z\').and(),
        any().plusString(),
      ).map4((opName, _, _, bodyRaw) {
        final body = MarkdownParser.parseMathSnippet(bodyRaw.trim());
        if (body is Variable || body is Call) {
          return Mul.raw([Variable(opName), body!]);
        }
        return null;
      });

  static final Parser<({String varName, String lower})> iteratedSubParser =
      seq4(
            whitespace().star(),
            seq2(
              pattern('a-zA-Z_'),
              pattern('a-zA-Z0-9_').starString(),
            ).flatten(message: 'identifier expected'),
            char('=').trim(),
            any().plusString(),
          )
          .map4(
            (_, varName, _, lower) => (varName: varName, lower: lower.trim()),
          )
          .end();

  static final Parser<
    ({String varName, String point, LimitDirection direction})
  >
  limitSubParser = _buildLimitSubParser();

  static final Parser<String> caseConditionUnwrapParser = [
    seq3(
      [
        seq2(string(r'\text'), pattern('a-zA-Z').not()),
        seq2(string(r'\mathrm'), pattern('a-zA-Z').not()),
      ].toChoiceParser(),
      whitespace().star(),
      seq3(char('{'), noneOf('}').starString(), char('}')).map3((_, s, _) => s),
    ).map3((_, _, inner) => ' $inner '),
    noneOf(r'\').plusString(),
    char(r'\'),
  ].toChoiceParser().star().map((parts) => parts.join().trim()).end();

  static final Parser<String> caseConditionCleanParser = seq3(
    whitespace().star(),
    seq2(
      [
        string('if', ignoreCase: true),
        string('for', ignoreCase: true),
      ].toChoiceParser(),
      whitespace().plusString(),
    ).optional(),
    any().starString(),
  ).map3((_, _, rest) => rest.trim()).end();

  static Parser<({String varName, String point, LimitDirection direction})>
  _buildLimitSubParser() {
    final ident = seq2(
      pattern('a-zA-Z_'),
      pattern('a-zA-Z0-9_').starString(),
    ).flatten(message: 'identifier expected');
    final arrow = [
      seq2(string(r'\rightarrow'), pattern('a-zA-Z').not()),
      seq2(string(r'\to'), pattern('a-zA-Z').not()),
      string('->'),
    ].toChoiceParser();
    final dirSuffix = [
      string('^{+}').map((_) => LimitDirection.fromAbove),
      string('^+').map((_) => LimitDirection.fromAbove),
      string('^{-}').map((_) => LimitDirection.fromBelow),
      string('^-').map((_) => LimitDirection.fromBelow),
    ].toChoiceParser();
    final dirTail = seq3(dirSuffix, whitespace().star(), endOfInput());
    final target = [
      seq3(
        any().plusLazy(dirTail).flatten(message: 'limit point expected'),
        dirSuffix,
        whitespace().star(),
      ).map3(
        (point, direction, _) => (point: point.trim(), direction: direction),
      ),
      any().plusString().map(
        (point) => (point: point.trim(), direction: LimitDirection.both),
      ),
    ].toChoiceParser();
    return seq5(
          whitespace().star(),
          ident,
          seq3(whitespace().star(), arrow, whitespace().star()),
          target,
          whitespace().star(),
        )
        .map5(
          (_, varName, _, parsedTarget, _) => (
            varName: varName,
            point: parsedTarget.point,
            direction: parsedTarget.direction,
          ),
        )
        .end();
  }

  static String _cleanCaseCondition(String raw) {
    final unwrapped = switch (caseConditionUnwrapParser.parse(raw.trim())) {
      Success<String>(:final value) => value,
      Failure() => raw.trim(),
    };
    return switch (caseConditionCleanParser.parse(unwrapped)) {
      Success<String>(:final value) => value,
      Failure() => unwrapped,
    };
  }

  static Expr? _buildIterated(
    ({String? sub, String? sup}) limits,
    String bodyRaw, {
    required bool isProduct,
  }) {
    final sub = limits.sub;
    final sup = limits.sup;
    if (sub == null || sup == null) return null;
    final parsedSub = iteratedSubParser.parse(sub);
    if (parsedSub is! Success<({String varName, String lower})>) return null;
    final (:varName, :lower) = parsedSub.value;
    final lowerExpr = MarkdownParser.parseMathSnippet(lower);
    final upperExpr = MarkdownParser.parseMathSnippet(sup);
    final body = MarkdownParser.parseMathSnippet(bodyRaw.trim());
    if (lowerExpr == null || upperExpr == null || body == null) return null;
    return isProduct
        ? Product(body, varName, lowerExpr, upperExpr)
        : Sum(body, varName, lowerExpr, upperExpr);
  }
}

/// PetitParser [GrammarDefinition] that normalizes LaTeX math notation
/// (`\frac`, `\sqrt`, Leibniz derivatives, operators, Greek symbols, braces)
/// into `ExprSyntax` source text.
final class _LatexNormalizerGrammar extends GrammarDefinition<String>
    with _LatexLexicalGrammar<String> {
  late final Parser<String> parser = build();

  @override
  Parser<String> start() =>
      ref0(normalizeChunk).star().map((parts) => parts.join()).end();

  /// Normalizes a LaTeX expression string into `ExprSyntax` source text, or
  /// returns `null` when it contains unsupported structural LaTeX commands.
  String? normalize(String raw) => switch (parser.parse(raw)) {
    Success<String>(:final value) => value,
    Failure() => null,
  };

  Parser<String> asciiAlphaNum() => pattern('a-zA-Z0-9');

  Parser<void> bracketGroupRaw() =>
      seq3(char('['), ref0(bracketContent).star(), char(']'));

  Parser<String> bracketGroup() => seq3(
    char('['),
    ref0(bracketContent).star().flatten(message: 'bracket content expected'),
    char(']'),
  ).map3((_, inner, _) => inner);

  Parser<void> bracketContent() =>
      [ref0(bracketGroupRaw), noneOf('[]').plusString()].toChoiceParser();

  Parser<String> normalizeChunk() => [
    ref0(fracChunk),
    ref0(sqrtChunk),
    ref0(textWrapperChunk),
    ref0(ignoredCommandChunk),
    ref0(operatorCommandChunk),
    ref0(genericCommandChunk),
    ref0(escapedNonLetterChunk),
    char('{').map((_) => '('),
    char('}').map((_) => ')'),
    noneOf(r'\{}').plusString(),
  ].toChoiceParser();

  Parser<String> fracChunk() =>
      seq5(
            [
              ref1(commandWord, 'dfrac'),
              ref1(commandWord, 'tfrac'),
              ref1(commandWord, 'frac'),
            ].toChoiceParser(),
            ref0(ws),
            ref0(braceGroup),
            ref0(ws),
            ref0(braceGroup),
          )
          .map5((_, _, numerator, _, denominator) {
            final deriv = _tryNormalizeLeibnizDerivative(
              numerator,
              denominator,
            );
            if (deriv != null) return deriv;
            final normNum = normalize(numerator);
            final normDen = normalize(denominator);
            if (normNum == null || normDen == null) return null;
            return '(($normNum)/($normDen))';
          })
          .where((s) => s != null, message: 'valid fraction expected')
          .map((s) => s ?? '');

  Parser<String> sqrtChunk() =>
      seq4(
            ref1(commandWord, 'sqrt'),
            seq2(ref0(ws), ref0(bracketGroup)).map2((_, opt) => opt).optional(),
            ref0(ws),
            ref0(braceGroup),
          )
          .map4((_, opt, _, arg) {
            final inner = normalize(arg);
            if (inner == null) return null;
            if (opt != null) {
              final normOpt = normalize(opt);
              if (normOpt == null) return null;
              return '(($inner)^(1/($normOpt)))';
            }
            return 'sqrt($inner)';
          })
          .where((s) => s != null, message: 'valid radical expected')
          .map((s) => s ?? '');

  Parser<String> textWrapperChunk() =>
      seq3(
            [
              ref1(commandWord, 'mathrm'),
              ref1(commandWord, 'text'),
            ].toChoiceParser(),
            ref0(ws),
            ref0(braceGroup),
          )
          .map3((_, _, arg) => normalize(arg))
          .where((s) => s != null, message: 'valid text wrapper expected')
          .map((s) => s ?? '');

  Parser<String> ignoredCommandChunk() => [
    ref1(commandWord, 'displaystyle'),
    ref1(commandWord, 'qquad'),
    ref1(commandWord, 'quad'),
    ref1(commandWord, 'right'),
    ref1(commandWord, 'left'),
  ].toChoiceParser().map((_) => '');

  Parser<String> operatorCommandChunk() => [
    ref1(commandWord, 'cdot').map((_) => ' * '),
    ref1(commandWord, 'times').map((_) => ' * '),
    ref1(commandWord, 'div').map((_) => ' / '),
    ref1(commandWord, 'leq').map((_) => ' <= '),
    ref1(commandWord, 'le').map((_) => ' <= '),
    ref1(commandWord, 'geq').map((_) => ' >= '),
    ref1(commandWord, 'ge').map((_) => ' >= '),
    ref1(commandWord, 'neq').map((_) => ' != '),
    ref1(commandWord, 'ne').map((_) => ' != '),
    ref1(commandWord, 'infty').map((_) => ' infinity '),
    ref1(commandWord, 'pi').map((_) => ' pi '),
  ].toChoiceParser();

  Parser<String> genericCommandChunk() => seq3(
    char(r'\'),
    pattern('a-zA-Z').plusString().where(
      (cmd) => !_nonNormalizableCommands.contains(cmd),
      message: 'normalizable LaTeX command expected',
    ),
    ref0(asciiAlphaNum).and().optional(),
  ).map3((_, cmd, nextAlphaNum) => nextAlphaNum != null ? '$cmd ' : cmd);

  Parser<String> escapedNonLetterChunk() =>
      seq3(char(r'\'), ref0(asciiLetter).not(), any().optional()).map3((
        _,
        _,
        nextCh,
      ) {
        if (nextCh == null) return '';
        if (nextCh == '{') return '(';
        if (nextCh == '}') return ')';
        if (nextCh == ',' || nextCh == ';' || nextCh == '!') return '';
        return ' ';
      });

  static final Parser<({String varName, int order})> leibnizDenParser =
      seq4(
            _dSymbol(),
            whitespace().star(),
            pattern('a-zA-Z'),
            _orderExponent().optional(),
          )
          .trim()
          .map4((_, _, varName, order) => (varName: varName, order: order ?? 1))
          .end();

  static final Parser<String> leibnizNum1Parser = seq2(
    _dSymbol(),
    [
      seq2(
        whitespace().plusString(),
        _leibnizTargetTail(),
      ).map2((_, target) => target),
      seq2(
        pattern('a-zA-Z'),
        seq3(char('('), noneOf(')').starString(), char(')')).optional(),
      ).flatten(message: 'derivative target expected'),
    ].toChoiceParser(),
  ).trim().map2((_, target) => target.trim()).end();

  static final Parser<({int order, String target})> leibnizNumNParser =
      seq4(
            _dSymbol(),
            _orderExponent(),
            whitespace().star(),
            _leibnizTargetTail(),
          )
          .trim()
          .map4((_, order, _, target) => (order: order, target: target.trim()))
          .end();

  String? _tryNormalizeLeibnizDerivative(String numRaw, String denRaw) {
    final denParsed = leibnizDenParser.parse(denRaw);
    if (denParsed is! Success<({String varName, int order})>) return null;
    final (:varName, :order) = denParsed.value;
    final String targetRaw;
    if (order == 1) {
      final numParsed = leibnizNum1Parser.parse(numRaw);
      if (numParsed is! Success<String>) return null;
      targetRaw = numParsed.value;
    } else {
      final numParsed = leibnizNumNParser.parse(numRaw);
      if (numParsed is! Success<({int order, String target})>) return null;
      if (numParsed.value.order != order) return null;
      targetRaw = numParsed.value.target;
    }
    if (targetRaw.isEmpty) return null;
    final target = normalize(targetRaw);
    if (target == null) return null;
    return order == 1
        ? 'derivative($target, $varName)'
        : 'derivative($target, $varName, $order)';
  }

  static Parser<void> _dSymbol() =>
      [string(r'\mathrm{d}'), char('d')].toChoiceParser();

  static Parser<int> _orderExponent() {
    final positiveOrder = seq2(
      pattern('1-9'),
      digit().starString(),
    ).flatten(message: 'positive order expected').map(int.parse);
    return seq2(
      char('^'),
      [
        positiveOrder.skip(before: char('{'), after: char('}')),
        positiveOrder,
      ].toChoiceParser(),
    ).map2((_, order) => order);
  }

  static Parser<String> _leibnizTargetTail() => seq2(
    pattern(r'a-zA-Z\('),
    any().starString(),
  ).flatten(message: 'derivative target expected');

  static const Set<String> _nonNormalizableCommands = {
    'begin',
    'end',
    'sum',
    'prod',
    'int',
    'lim',
  };
}
