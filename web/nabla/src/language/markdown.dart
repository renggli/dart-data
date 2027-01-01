import 'package:data/symbolic.dart';
import 'package:meta/meta.dart';
import 'package:petitparser/petitparser.dart';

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

/// Pure-Dart Markdown + inline/display math + live interpolation parser.
abstract final class MarkdownParser {
  static final RegExp _headingRe = RegExp(r'^(#{1,6})\s+(.*)$');
  static final RegExp _hrRe = RegExp(r'^(\*{3,}|-{3,}|_{3,})\s*$');
  static final RegExp _ulRe = RegExp(r'^[-*+]\s+(.*)$');
  static final RegExp _olRe = RegExp(r'^(\d+)\.\s+(.*)$');
  static final RegExp _interpRe = RegExp(r'\{\{\s*([^}]+?)\s*\}\}');
  static final RegExp _resultRefRe = RegExp(r'^r\[(\d+)\]$');
  static final RegExp _embeddedResultRefRe = RegExp(r'\br\[(\d+)\]');
  static final RegExp _identRe = RegExp(r'\b[a-zA-Z_]\w*\b');
  static final ExprSyntax _latexSyntax = ExprSyntax(
    implicitMultiplication: true,
  );
  static const Map<String, String> _latexOperators = {
    'cdot': '*',
    'times': '*',
    'div': '/',
    'le': '<=',
    'leq': '<=',
    'ge': '>=',
    'geq': '>=',
    'ne': '!=',
    'neq': '!=',
    'infty': 'infinity',
    'pi': 'pi',
  };
  static const Set<String> _ignoredCommands = {
    'left',
    'right',
    'quad',
    'qquad',
    'displaystyle',
  };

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
    return _parseExtendedLatex(trimmed) ??
        _latexSyntax.tryParse(_normalizeLatex(trimmed));
  }

  /// Extracts unique trimmed `{{...}}` interpolation target strings from a
  /// Markdown source string.
  static Set<String> extractInterpolations(String source) => {
    for (final m in _interpRe.allMatches(source)) m.group(1)!.trim(),
  };

  /// Extracts `r[n]` result IDs and identifier symbol names referenced inside
  /// `{{...}}` interpolations in a Markdown source string.
  static ({Set<int> results, Set<String> symbols}) extractReferences(
    String source,
  ) {
    final results = <int>{};
    final symbols = <String>{};
    for (final m in _interpRe.allMatches(source)) {
      final raw = m.group(1)!.trim();
      final rMatch = _resultRefRe.firstMatch(raw);
      if (rMatch != null) {
        results.add(int.parse(rMatch.group(1)!));
        continue;
      }
      for (final rm in _embeddedResultRefRe.allMatches(raw)) {
        results.add(int.parse(rm.group(1)!));
      }
      final withoutRefs = raw.replaceAll(_embeddedResultRefRe, '');
      for (final im in _identRe.allMatches(withoutRefs)) {
        symbols.add(im.group(0)!);
      }
    }
    return (results: results, symbols: symbols);
  }

  /// Parses [source] into a list of [MdBlock] nodes.
  static List<MdBlock> parseBlocks(String source) {
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    final blocks = <MdBlock>[];
    var i = 0;

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        i++;
        continue;
      }

      // Fenced code block ```lang
      if (trimmed.startsWith('```')) {
        final lang = trimmed.substring(3).trim();
        i++;
        final codeLines = <String>[];
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // consume closing ```
        blocks.add(MdCodeBlock(lang, codeLines.join('\n')));
        continue;
      }

      // Display math block $$...$$
      if (trimmed.startsWith(r'$$')) {
        if (trimmed.length > 4 && trimmed.endsWith(r'$$')) {
          blocks.add(
            MdDisplayMath(trimmed.substring(2, trimmed.length - 2).trim()),
          );
          i++;
          continue;
        }
        final firstRest = trimmed.substring(2).trim();
        final mathLines = <String>[if (firstRest.isNotEmpty) firstRest];
        i++;
        while (i < lines.length && !lines[i].trim().endsWith(r'$$')) {
          mathLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) {
          final last = lines[i].trim();
          final beforeClose = last.substring(0, last.length - 2).trim();
          if (beforeClose.isNotEmpty) mathLines.add(beforeClose);
          i++;
        }
        blocks.add(MdDisplayMath(mathLines.join('\n').trim()));
        continue;
      }

      // Horizontal rule
      if (_hrRe.hasMatch(trimmed)) {
        blocks.add(const MdHorizontalRule());
        i++;
        continue;
      }

      // Heading
      final hMatch = _headingRe.firstMatch(trimmed);
      if (hMatch != null) {
        final level = hMatch.group(1)!.length;
        final text = hMatch.group(2)!.trim();
        blocks.add(MdHeading(level, parseInlines(text)));
        i++;
        continue;
      }

      // Blockquote
      if (trimmed.startsWith('>')) {
        final quoteLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          final q = lines[i].trim().substring(1);
          quoteLines.add(q.startsWith(' ') ? q.substring(1) : q);
          i++;
        }
        blocks.add(MdBlockquote(parseBlocks(quoteLines.join('\n'))));
        continue;
      }

      // Table (header | separator | rows)
      if (trimmed.contains('|') &&
          i + 1 < lines.length &&
          _isTableSeparator(lines[i + 1])) {
        final headers = _splitTableRow(trimmed).map(parseInlines).toList();
        i += 2;
        final rows = <List<List<MdInline>>>[];
        while (i < lines.length &&
            lines[i].trim().contains('|') &&
            lines[i].trim().isNotEmpty) {
          rows.add(_splitTableRow(lines[i].trim()).map(parseInlines).toList());
          i++;
        }
        blocks.add(MdTable(headers, rows));
        continue;
      }

      // Unordered list
      if (_ulRe.hasMatch(trimmed)) {
        final items = <List<MdInline>>[];
        while (i < lines.length) {
          final m = _ulRe.firstMatch(lines[i].trim());
          if (m == null) break;
          items.add(parseInlines(m.group(1)!));
          i++;
        }
        blocks.add(MdUnorderedList(items));
        continue;
      }

      // Ordered list
      final olFirst = _olRe.firstMatch(trimmed);
      if (olFirst != null) {
        final start = int.parse(olFirst.group(1)!);
        final items = <List<MdInline>>[];
        while (i < lines.length) {
          final m = _olRe.firstMatch(lines[i].trim());
          if (m == null) break;
          items.add(parseInlines(m.group(2)!));
          i++;
        }
        blocks.add(MdOrderedList(items, start: start));
        continue;
      }

      // Paragraph (accumulate until blank line or block starter)
      final paraLines = <String>[line.trim()];
      i++;
      while (i < lines.length) {
        final next = lines[i].trim();
        if (next.isEmpty ||
            next.startsWith('```') ||
            next.startsWith(r'$$') ||
            next.startsWith('>') ||
            _headingRe.hasMatch(next) ||
            _hrRe.hasMatch(next) ||
            _ulRe.hasMatch(next) ||
            _olRe.hasMatch(next)) {
          break;
        }
        paraLines.add(next);
        i++;
      }
      blocks.add(MdParagraph(parseInlines(paraLines.join(' '))));
    }

    return blocks;
  }

  /// Underlying anchored PetitParser [Parser] for inline Markdown spans.
  @visibleForTesting
  static Parser<List<MdInline>> get inlineParser => _inlineParser;

  static final Parser<List<MdInline>> _inlineParser = _buildInlineParser();

  static final RegExp _unsafeControlRe = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _schemeRe = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):');
  static final RegExp _slugStripRe = RegExp(r'[^\p{L}\p{N}\s-]', unicode: true);
  static final RegExp _slugDashRe = RegExp(r'[\s-]+');
  static final RegExp _cellRefAnchorRe = RegExp(
    r'^r\[(\d+)\]$',
    caseSensitive: false,
  );
  static const Set<String> _allowedSchemes = {'http', 'https', 'mailto'};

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
        .replaceAll(RegExp(r'^-+|-+$'), '');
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
    if (_unsafeControlRe.hasMatch(trimmed)) return null;
    if (trimmed.startsWith('#')) {
      final fragment = trimmed.substring(1).trim();
      if (fragment.isEmpty) return null;
      return (href: '#$fragment', isInternal: true);
    }
    final schemeMatch = _schemeRe.firstMatch(trimmed);
    if (schemeMatch != null) {
      final scheme = schemeMatch.group(1)!.toLowerCase();
      if (!_allowedSchemes.contains(scheme)) return null;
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
    final cellRef = _cellRefAnchorRe.firstMatch(target);
    if (cellRef != null) return 'r${cellRef.group(1)!}';
    return target;
  }

  /// Parses inline Markdown spans including `$expr$` and `{{ref}}`.
  static List<MdInline> parseInlines(String text) {
    if (text.isEmpty) return const [];
    final res = _inlineParser.parse(text);
    if (res is Success<List<MdInline>>) {
      return _coalesceText(res.value);
    }
    return [MdText(text)];
  }

  static Parser<List<MdInline>> _buildInlineParser() {
    final inline = undefined<MdInline>();

    final codeSpan = seq3(
      char('`'),
      noneOf('`').plusString(),
      char('`'),
    ).map3((_, code, _) => MdCodeSpan(code));

    final inlineMath = seq3(
      char(r'$'),
      noneOf(r'$').plusString(),
      char(r'$'),
    ).map3((_, expr, _) => MdInlineMath(expr.trim()));

    final interpolation =
        seq3(string('{{'), string('}}').neg().plusString(), string('}}')).map3((
          _,
          raw,
          _,
        ) {
          final target = raw.trim();
          final rMatch = _resultRefRe.firstMatch(target);
          if (rMatch != null) {
            return MdInterpolation(
              target,
              resultId: int.parse(rMatch.group(1)!),
            );
          }
          return MdInterpolation(target, symbol: target);
        });

    final boldStar = seq3(
      string('**'),
      seq2(string('**').not(), inline).map2((_, node) => node).plus(),
      string('**'),
    ).map3((_, children, _) => MdBold(children));

    final boldUnder = seq3(
      string('__'),
      seq2(string('__').not(), inline).map2((_, node) => node).plus(),
      string('__'),
    ).map3((_, children, _) => MdBold(children));

    final strike = seq3(
      string('~~'),
      seq2(string('~~').not(), inline).map2((_, node) => node).plus(),
      string('~~'),
    ).map3((_, children, _) => MdStrike(children));

    final italicStar = seq3(
      char('*'),
      seq2(char('*').not(), inline).map2((_, node) => node).plus(),
      char('*'),
    ).map3((_, children, _) => MdItalic(children));

    final italicUnder = seq3(
      char('_'),
      seq2(char('_').not(), inline).map2((_, node) => node).plus(),
      char('_'),
    ).map3((_, children, _) => MdItalic(children));

    final angleUrl = seq3(
      char('<'),
      noneOf('>\n').plusString(),
      char('>'),
    ).map3((_, url, _) => url);

    final parenUrlSegment = undefined<Object>();
    parenUrlSegment.set(
      seq3(
        char('('),
        <Parser<Object>>[
          parenUrlSegment,
          noneOf('() \t\n').plus(),
        ].toChoiceParser().star(),
        char(')'),
      ),
    );
    final bareUrl = <Parser<Object>>[
      parenUrlSegment,
      noneOf('() \t\n').plus(),
    ].toChoiceParser().plus().flatten();

    final linkTitle = <Parser<String>>[
      seq4(
        pattern(' \t').plus(),
        char('"'),
        noneOf('"\n').starString(),
        char('"'),
      ).map4((_, _, title, _) => title),
      seq4(
        pattern(' \t').plus(),
        char("'"),
        noneOf("'\n").starString(),
        char("'"),
      ).map4((_, _, title, _) => title),
    ].toChoiceParser();

    final escaped = seq2(char(r'\'), any()).map2((_, c) => MdText(c));
    final plainChar = any().map(MdText.new);

    final linkLabelPart = undefined<List<MdInline>>();
    final bracketedLabel = seq3(char('['), linkLabelPart.star(), char(']'))
        .map3(
          (_, parts, _) => <MdInline>[
            const MdText('['),
            for (final part in parts) ...part,
            const MdText(']'),
          ],
        );
    final labelInline = <Parser<MdInline>>[
      escaped,
      codeSpan,
      interpolation,
      inlineMath,
      boldStar,
      boldUnder,
      strike,
      italicStar,
      italicUnder,
      noneOf('[]').map(MdText.new),
    ].toChoiceParser();
    linkLabelPart.set(
      <Parser<List<MdInline>>>[
        bracketedLabel,
        labelInline.map((node) => [node]),
      ].toChoiceParser(),
    );

    final link =
        seq6(
          seq3(
            char('['),
            linkLabelPart.plus().map((parts) => [for (final p in parts) ...p]),
            char(']'),
          ),
          char('('),
          pattern(' \t').star(),
          <Parser<String>>[angleUrl, bareUrl].toChoiceParser(),
          linkTitle.optional(),
          seq2(pattern(' \t').star(), char(')')),
        ).map6((labelPart, _, _, url, title, _) {
          final (_, label, _) = labelPart;
          return MdLink(_coalesceText(label), url, title: title);
        });

    final autolink =
        seq3(
          char('<'),
          seq2(
            <Parser<String>>[
              string('https://'),
              string('http://'),
              string('mailto:'),
            ].toChoiceParser(),
            noneOf('> \t\n').plusString(),
          ).flatten(),
          char('>'),
        ).map3((_, url, _) {
          final display = url.startsWith('mailto:') ? url.substring(7) : url;
          return MdLink([MdText(display)], url);
        });

    inline.set(
      <Parser<MdInline>>[
        escaped,
        codeSpan,
        interpolation,
        inlineMath,
        link,
        autolink,
        boldStar,
        boldUnder,
        strike,
        italicStar,
        italicUnder,
        plainChar,
      ].toChoiceParser(),
    );

    return resolve(inline.star().end());
  }

  static List<MdInline> _coalesceText(List<MdInline> nodes) {
    final out = <MdInline>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) {
        out.add(MdText(buf.toString()));
        buf.clear();
      }
    }

    for (final n in nodes) {
      if (n is MdText) {
        buf.write(n.text);
      } else {
        flush();
        out.add(n);
      }
    }
    flush();
    return out;
  }

  static bool _isTableSeparator(String line) {
    final trimmed = line.trim();
    if (!trimmed.contains('|')) return false;
    final stripped = trimmed.replaceAll('|', '').replaceAll(' ', '');
    return stripped.isNotEmpty && RegExp(r'^[-:]+$').hasMatch(stripped);
  }

  static List<String> _splitTableRow(String line) {
    var s = line.trim();
    if (s.startsWith('|')) s = s.substring(1);
    if (s.endsWith('|')) {
      var backslashes = 0;
      for (var j = s.length - 2; j >= 0 && s[j] == r'\'; j--) {
        backslashes++;
      }
      if (backslashes.isEven) {
        s = s.substring(0, s.length - 1);
      }
    }
    final cells = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == r'\' && i + 1 < s.length) {
        final next = s[i + 1];
        if (next == '|') {
          buf.write('|');
          i++;
          continue;
        }
        if (next == r'\') {
          buf.write(r'\\');
          i++;
          continue;
        }
      }
      if (ch == '|') {
        cells.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    cells.add(buf.toString().trim());
    return cells;
  }

  static ({String content, int next})? _readBraceGroup(String s, int start) =>
      _readDelimitedGroup(s, start, '{', '}');

  static ({String content, int next})? _readBracketGroup(String s, int start) =>
      _readDelimitedGroup(s, start, '[', ']');

  static ({String content, int next})? _readDelimitedGroup(
    String s,
    int start,
    String open,
    String close,
  ) {
    var i = start;
    while (i < s.length && s[i] == ' ') {
      i++;
    }
    if (i >= s.length || s[i] != open) return null;
    var depth = 0;
    final bodyStart = i + 1;
    while (i < s.length) {
      final ch = s[i];
      if (ch == open) {
        depth++;
      } else if (ch == close) {
        depth--;
        if (depth == 0) {
          return (content: s.substring(bodyStart, i), next: i + 1);
        }
      }
      i++;
    }
    return null;
  }

  static String _normalizeLatex(String input) {
    final out = StringBuffer();
    var i = 0;
    while (i < input.length) {
      final ch = input[i];
      if (ch == r'\') {
        if (i + 1 >= input.length) break;
        final nextCu = input.codeUnitAt(i + 1);
        if (!_isAsciiLetter(nextCu)) {
          final nextCh = input[i + 1];
          // Skip spacing commands like \, \; \! or emit literal delimiter.
          if (nextCh == '{' || nextCh == '}') {
            out.write(nextCh == '{' ? '(' : ')');
          } else if (nextCh != ',' && nextCh != ';' && nextCh != '!') {
            out.write(' ');
          }
          i += 2;
          continue;
        }
        var end = i + 1;
        while (end < input.length && _isAsciiLetter(input.codeUnitAt(end))) {
          end++;
        }
        final cmd = input.substring(i + 1, end);
        if (_ignoredCommands.contains(cmd)) {
          i = end;
          continue;
        }
        if (cmd == 'frac' || cmd == 'dfrac' || cmd == 'tfrac') {
          final num = _readBraceGroup(input, end);
          final den = num != null ? _readBraceGroup(input, num.next) : null;
          if (num != null && den != null) {
            final deriv = _tryNormalizeLeibnizDerivative(
              num.content,
              den.content,
            );
            if (deriv != null) {
              out.write(deriv);
              i = den.next;
              continue;
            }
            out.write(
              '((${_normalizeLatex(num.content)})/(${_normalizeLatex(den.content)}))',
            );
            i = den.next;
            continue;
          }
        }
        if (cmd == 'sqrt') {
          final opt = _readBracketGroup(input, end);
          final argStart = opt?.next ?? end;
          final arg = _readBraceGroup(input, argStart);
          if (arg != null) {
            final inner = _normalizeLatex(arg.content);
            if (opt != null) {
              out.write('(($inner)^(1/(${_normalizeLatex(opt.content)})))');
            } else {
              out.write('sqrt($inner)');
            }
            i = arg.next;
            continue;
          }
        }
        if (cmd == 'mathrm' || cmd == 'text') {
          final arg = _readBraceGroup(input, end);
          if (arg != null) {
            out.write(_normalizeLatex(arg.content));
            i = arg.next;
            continue;
          }
        }
        if (_latexOperators[cmd] case final op?) {
          out.write(' $op ');
          i = end;
          continue;
        }
        // Standard functions (e.g. \sin, \ln) and Greek/symbol identifiers.
        out.write(cmd);
        if (end < input.length && _isAsciiAlphaNum(input.codeUnitAt(end))) {
          out.write(' ');
        }
        i = end;
        continue;
      }
      if (ch == '{') {
        out.write('(');
      } else if (ch == '}') {
        out.write(')');
      } else {
        out.write(ch);
      }
      i++;
    }
    return out.toString();
  }

  static Expr? _parseExtendedLatex(String raw) {
    final trimmed = _stripLatexDisplayPrefix(raw.trim());
    if (trimmed.isEmpty) return null;

    // Split top-level relational operators (=, <=, >=, !=, <, >) outside groups
    // and environments so equations like `f(x) = \begin{cases}...\end{cases}`
    // or `\sum_{k=1}^n k = \frac{n(n+1)}{2}` parse structurally.
    final rel = _splitTopLevelRelation(trimmed);
    if (rel != null) {
      final lhs = parseMathSnippet(rel.left);
      final rhs = parseMathSnippet(rel.right);
      if (lhs != null && rhs != null) {
        return Relational(rel.op, lhs, rhs);
      }
    }

    if (trimmed.startsWith(r'\begin{cases}') &&
        trimmed.endsWith(r'\end{cases}')) {
      return _parseLatexCases(trimmed);
    }
    if (trimmed.startsWith(r'\sum') && _isCommandBoundary(trimmed, 4)) {
      return _parseLatexIterated(trimmed.substring(4), isProduct: false);
    }
    if (trimmed.startsWith(r'\prod') && _isCommandBoundary(trimmed, 5)) {
      return _parseLatexIterated(trimmed.substring(5), isProduct: true);
    }
    if (trimmed.startsWith(r'\int') && _isCommandBoundary(trimmed, 4)) {
      return _parseLatexIntegral(trimmed.substring(4));
    }
    if (trimmed.startsWith(r'\lim') && _isCommandBoundary(trimmed, 4)) {
      return _parseLatexLimit(trimmed.substring(4));
    }
    if (trimmed.startsWith(r'\nabla') && _isCommandBoundary(trimmed, 6)) {
      return _parseLatexPrefixOp('nabla', trimmed.substring(6));
    }
    if (trimmed.startsWith(r'\Delta') && _isCommandBoundary(trimmed, 6)) {
      return _parseLatexPrefixOp('Delta', trimmed.substring(6));
    }
    return null;
  }

  static String _stripLatexDisplayPrefix(String s) {
    var cur = s;
    while (cur.startsWith(r'\displaystyle')) {
      cur = cur.substring(r'\displaystyle'.length).trimLeft();
    }
    return cur;
  }

  static bool _isCommandBoundary(String s, int end) =>
      end >= s.length || !_isAsciiLetter(s.codeUnitAt(end));

  static ({RelationalOp op, String left, String right})? _splitTopLevelRelation(
    String s,
  ) {
    var braceDepth = 0;
    var parenDepth = 0;
    var envDepth = 0;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '{') {
        braceDepth++;
        continue;
      }
      if (ch == '}') {
        if (braceDepth > 0) braceDepth--;
        continue;
      }
      if (ch == '(') {
        parenDepth++;
        continue;
      }
      if (ch == ')') {
        if (parenDepth > 0) parenDepth--;
        continue;
      }
      if (ch == r'\') {
        if (s.startsWith(r'\begin{', i)) {
          envDepth++;
          i += 6;
          continue;
        }
        if (s.startsWith(r'\end{', i)) {
          if (envDepth > 0) envDepth--;
          i += 4;
          continue;
        }
        if (braceDepth == 0 && parenDepth == 0 && envDepth == 0) {
          for (final (:token, :op) in const <({String token, RelationalOp op})>[
            (token: r'\leq', op: RelationalOp.lessEqual),
            (token: r'\le', op: RelationalOp.lessEqual),
            (token: r'\geq', op: RelationalOp.greaterEqual),
            (token: r'\ge', op: RelationalOp.greaterEqual),
            (token: r'\neq', op: RelationalOp.notEqual),
            (token: r'\ne', op: RelationalOp.notEqual),
          ]) {
            if (s.startsWith(token, i) &&
                _isCommandBoundary(s, i + token.length)) {
              final left = s.substring(0, i).trim();
              final right = s.substring(i + token.length).trim();
              if (left.isNotEmpty && right.isNotEmpty) {
                return (op: op, left: left, right: right);
              }
            }
          }
        }
        continue;
      }
      if (braceDepth == 0 && parenDepth == 0 && envDepth == 0) {
        for (final (:token, :op) in const <({String token, RelationalOp op})>[
          (token: '<=', op: RelationalOp.lessEqual),
          (token: '>=', op: RelationalOp.greaterEqual),
          (token: '!=', op: RelationalOp.notEqual),
          (token: '==', op: RelationalOp.equal),
        ]) {
          if (s.startsWith(token, i)) {
            return (
              op: op,
              left: s.substring(0, i).trim(),
              right: s.substring(i + 2).trim(),
            );
          }
        }
        if (ch == '=' || ch == '<' || ch == '>') {
          final left = s.substring(0, i).trim();
          final right = s.substring(i + 1).trim();
          if (left.isNotEmpty && right.isNotEmpty) {
            final op = switch (ch) {
              '<' => RelationalOp.lessThan,
              '>' => RelationalOp.greaterThan,
              _ => RelationalOp.equal,
            };
            return (op: op, left: left, right: right);
          }
        }
      }
    }
    return null;
  }

  static Expr? _parseLatexCases(String raw) {
    final inner = raw
        .substring(r'\begin{cases}'.length, raw.length - r'\end{cases}'.length)
        .trim();
    if (inner.isEmpty) return null;
    final rows = inner.split(r'\\');
    final branches = <PiecewiseBranch>[];
    Expr? otherwise;
    for (final rawRow in rows) {
      final row = rawRow.trim();
      if (row.isEmpty) continue;
      final amp = row.indexOf('&');
      final exprText = (amp < 0 ? row : row.substring(0, amp)).trim();
      final condRaw = amp < 0 ? '' : row.substring(amp + 1).trim();
      final expr = parseMathSnippet(exprText);
      if (expr == null) return null;

      final condText = _cleanCaseCondition(condRaw);
      final lowerCond = condText.toLowerCase();
      if (condText.isEmpty || lowerCond == 'otherwise' || lowerCond == 'else') {
        otherwise = expr;
      } else {
        final cond = parseMathSnippet(condText);
        if (cond is! Relational) return null;
        branches.add((relation: cond, expr: expr));
      }
    }
    if (branches.isEmpty && otherwise == null) return null;
    return Piecewise(branches, otherwise: otherwise);
  }

  static String _cleanCaseCondition(String raw) {
    var s = raw.trim();
    // Strip leading `\text{if }` / `\text{for }` / `\text{otherwise}` wrappers.
    s = s.replaceAllMapped(_latexTextWrapperPattern, (m) => ' ${m.group(1)!} ');
    s = s.trim();
    s = s.replaceFirst(_leadingCaseKeywordPattern, '');
    return s.trim();
  }

  static ({String? sub, String? sup, int next}) _readScriptLimits(String s) {
    String? sub;
    String? sup;
    var i = 0;
    while (i < s.length) {
      while (i < s.length && s[i] == ' ') {
        i++;
      }
      if (i >= s.length) break;
      final ch = s[i];
      if (ch == '_' && sub == null) {
        final arg = _readScriptArg(s, i + 1);
        if (arg == null) break;
        sub = arg.content;
        i = arg.next;
      } else if (ch == '^' && sup == null) {
        final arg = _readScriptArg(s, i + 1);
        if (arg == null) break;
        sup = arg.content;
        i = arg.next;
      } else {
        break;
      }
    }
    return (sub: sub, sup: sup, next: i);
  }

  static ({String content, int next})? _readScriptArg(String s, int start) {
    var i = start;
    while (i < s.length && s[i] == ' ') {
      i++;
    }
    if (i >= s.length) return null;
    if (s[i] == '{') return _readBraceGroup(s, i);
    if (s[i] == r'\') {
      var end = i + 1;
      while (end < s.length && _isAsciiLetter(s.codeUnitAt(end))) {
        end++;
      }
      return (content: s.substring(i, end), next: end);
    }
    return (content: s[i], next: i + 1);
  }

  static Expr? _parseLatexIterated(String rest, {required bool isProduct}) {
    final limits = _readScriptLimits(rest);
    if (limits.sub == null || limits.sup == null) return null;
    final eqIdx = limits.sub!.indexOf('=');
    if (eqIdx <= 0) return null;
    final varName = limits.sub!.substring(0, eqIdx).trim();
    if (!_identPattern.hasMatch(varName)) return null;
    final lower = parseMathSnippet(limits.sub!.substring(eqIdx + 1));
    final upper = parseMathSnippet(limits.sup!);
    final bodyText = rest.substring(limits.next).trim();
    final body = parseMathSnippet(bodyText);
    if (lower == null || upper == null || body == null) return null;
    return isProduct
        ? Product(body, varName, lower, upper)
        : Sum(body, varName, lower, upper);
  }

  static Expr? _parseLatexIntegral(String rest) {
    final limits = _readScriptLimits(rest);
    final bodyRaw = rest.substring(limits.next).trim();
    if (bodyRaw.isEmpty) return null;

    // Match trailing differential: `\, dx`, `\mathrm{d}x`, `dx`, `d x`.
    final diffMatch = _latexDiffPattern.firstMatch(bodyRaw);
    if (diffMatch == null) return null;
    final varName = diffMatch.group(1)!;
    final integrandRaw = bodyRaw.substring(0, diffMatch.start).trim();
    final integrand = integrandRaw.isEmpty
        ? IntegerNumber.one
        : parseMathSnippet(integrandRaw);
    if (integrand == null) return null;

    if (limits.sub != null && limits.sup != null) {
      final lower = parseMathSnippet(limits.sub!);
      final upper = parseMathSnippet(limits.sup!);
      if (lower == null || upper == null) return null;
      return Integral(integrand, varName, lower: lower, upper: upper);
    }
    if (limits.sub == null && limits.sup == null) {
      return Integral(integrand, varName);
    }
    return null;
  }

  static Expr? _parseLatexLimit(String rest) {
    final limits = _readScriptLimits(rest);
    if (limits.sub == null) return null;
    final arrowMatch = _latexArrowPattern.firstMatch(limits.sub!);
    if (arrowMatch == null) return null;
    final varName = limits.sub!.substring(0, arrowMatch.start).trim();
    if (!_identPattern.hasMatch(varName)) return null;
    var pointRaw = limits.sub!.substring(arrowMatch.end).trim();
    var direction = LimitDirection.both;
    if (pointRaw.endsWith('^{+}') || pointRaw.endsWith('^+')) {
      direction = LimitDirection.fromAbove;
      pointRaw = pointRaw.replaceFirst(_trailingPlusSupPattern, '').trim();
    } else if (pointRaw.endsWith('^{-}') || pointRaw.endsWith('^-')) {
      direction = LimitDirection.fromBelow;
      pointRaw = pointRaw.replaceFirst(_trailingMinusSupPattern, '').trim();
    }
    final point = parseMathSnippet(pointRaw);
    final body = parseMathSnippet(rest.substring(limits.next).trim());
    if (point == null || body == null) return null;
    return Limit(body, varName, point, direction: direction);
  }

  static String? _tryNormalizeLeibnizDerivative(String numRaw, String denRaw) {
    final num = numRaw.replaceAll(r'\mathrm{d}', 'd').trim();
    final den = denRaw.replaceAll(r'\mathrm{d}', 'd').trim();
    final denMatch = _leibnizDenPattern.firstMatch(den);
    if (denMatch == null) return null;
    final varName = denMatch.group(1)!;
    final order = denMatch.group(2) == null ? 1 : int.parse(denMatch.group(2)!);
    final String targetRaw;
    if (order == 1) {
      final numMatch = _leibnizNum1Pattern.firstMatch(num);
      if (numMatch == null) return null;
      targetRaw = (numMatch.group(1) ?? numMatch.group(2))!.trim();
    } else {
      final numMatch = _leibnizNumNPattern.firstMatch(num);
      if (numMatch == null) return null;
      if (int.parse(numMatch.group(1)!) != order) return null;
      targetRaw = numMatch.group(2)!.trim();
    }
    if (targetRaw.isEmpty) return null;
    final target = _normalizeLatex(targetRaw);
    return order == 1
        ? 'derivative($target, $varName)'
        : 'derivative($target, $varName, $order)';
  }

  static Expr? _parseLatexPrefixOp(String opName, String rest) {
    final bodyText = rest.trim();
    if (bodyText.isEmpty) return null;
    if (!_isAsciiLetter(bodyText.codeUnitAt(0)) && bodyText[0] != r'\') {
      return null;
    }
    final body = parseMathSnippet(bodyText);
    if (body is Variable || body is Call) {
      return Mul.raw([Variable(opName), body!]);
    }
    return null;
  }

  static bool _isAsciiLetter(int cu) =>
      (cu >= 65 && cu <= 90) || (cu >= 97 && cu <= 122);

  static bool _isAsciiAlphaNum(int cu) =>
      _isAsciiLetter(cu) || (cu >= 48 && cu <= 57);

  static final RegExp _latexTextWrapperPattern = RegExp(
    r'\\(?:text|mathrm)\{([^}]*)\}',
  );
  static final RegExp _leadingCaseKeywordPattern = RegExp(
    r'^(?:if|for)\s+',
    caseSensitive: false,
  );
  static final RegExp _identPattern = RegExp(r'^[a-zA-Z_]\w*$');
  static final RegExp _latexDiffPattern = RegExp(
    r'(?:\\[,;!]|\\quad|\s)*(?:\\mathrm\{d\}|d)\s*([a-zA-Z])\s*$',
  );
  static final RegExp _latexArrowPattern = RegExp(r'\\rightarrow|\\to|->');
  static final RegExp _trailingPlusSupPattern = RegExp(r'\^\{\+\}$|\^\+$');
  static final RegExp _trailingMinusSupPattern = RegExp(r'\^\{-\}$|\^-$');
  static final RegExp _leibnizDenPattern = RegExp(
    r'^d\s*([a-zA-Z])(?:\^\{?([1-9]\d*)\}?)?$',
  );
  static final RegExp _leibnizNum1Pattern = RegExp(
    r'^d(?:\s+([a-zA-Z\\(].*)|([a-zA-Z](?:\([^)]*\))?))$',
  );
  static final RegExp _leibnizNumNPattern = RegExp(
    r'^d\^\{?([1-9]\d*)\}?\s*([a-zA-Z\\(].*)$',
  );
}
