import 'package:data/symbolic.dart';

import '../../../shared/html.dart';
import '../engine/commands.dart';
import '../engine/evaluator.dart';
import '../language/markdown.dart';
import '../model/notebook.dart';
import '../model/value.dart';
import 'highlighter.dart';

/// Renders [MdBlock] / [MdInline] ASTs into clean semantic HTML with native
/// MathML (`$...$`, `$$...$$`), syntax-highlighted `math` code blocks, and
/// live `{{...}}` document interpolations.
abstract final class MarkdownRenderer {
  /// Parses [source] Markdown and renders it into HTML with MathML and live
  /// interpolations resolved against [doc].
  static String renderToHtml(
    String source,
    NotebookDocument doc, {
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
    Map<String, int>? headingSlugCounts,
  }) {
    final blocks = MarkdownParser.parseBlocks(source);
    if (blocks.isEmpty) {
      return '<p class="nb-md-empty">Empty text cell — click to write Markdown or \$math\$.</p>';
    }
    final slugs = headingSlugCounts ?? <String, int>{};
    return [
      for (final b in blocks)
        _renderBlock(b, doc, registry, precomputed, slugs),
    ].join('\n');
  }

  /// Computes the heading slug occurrence map for all [MarkdownCell]s appearing
  /// before [targetCellUid] in [doc] so every cell renders unique, stable
  /// document-wide heading IDs.
  static Map<String, int> computeHeadingSlugCountsBefore(
    NotebookDocument doc,
    String targetCellUid,
  ) {
    final slugs = <String, int>{};
    for (final cell in doc.cells) {
      if (cell.uid == targetCellUid) break;
      if (cell is! MarkdownCell) continue;
      _collectHeadingSlugs(MarkdownParser.parseBlocks(cell.source), slugs);
    }
    return slugs;
  }

  static void _collectHeadingSlugs(
    List<MdBlock> blocks,
    Map<String, int> slugs,
  ) {
    for (final block in blocks) {
      switch (block) {
        case MdHeading(:final inlines):
          MarkdownParser.allocateHeadingSlug(inlines, slugs);
        case MdBlockquote(:final blocks):
          _collectHeadingSlugs(blocks, slugs);
        default:
          break;
      }
    }
  }

  static String _renderBlock(
    MdBlock block,
    NotebookDocument doc,
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
    Map<String, int> headingSlugCounts,
  ) => switch (block) {
    MdHeading(:final level, :final inlines) => () {
      final slug = MarkdownParser.allocateHeadingSlug(
        inlines,
        headingSlugCounts,
      );
      return '<h$level id="${escapeHtml(slug)}">${_renderInlines(inlines, doc, registry, precomputed)}</h$level>';
    }(),
    MdParagraph(:final inlines) =>
      '<p>${_renderInlines(inlines, doc, registry, precomputed)}</p>',
    MdCodeBlock(:final language, :final code) =>
      language == 'math'
          ? '<pre class="nb-md-code"><code>${SyntaxHighlighter.highlightMathHtml(code, registry: registry, environment: doc.environment)}</code></pre>'
          : '<pre class="nb-md-code"><code>${escapeHtml(code)}</code></pre>',
    MdBlockquote(:final blocks) =>
      '<blockquote>${[for (final b in blocks) _renderBlock(b, doc, registry, precomputed, headingSlugCounts)].join('\n')}</blockquote>',
    MdUnorderedList(:final items) =>
      '<ul>${[for (final item in items) '<li>${_renderInlines(item, doc, registry, precomputed)}</li>'].join()}</ul>',
    MdOrderedList(:final items, :final start) =>
      '<ol start="$start">${[for (final item in items) '<li>${_renderInlines(item, doc, registry, precomputed)}</li>'].join()}</ol>',
    MdTable(:final headers, :final rows) => () {
      final th = [
        for (final h in headers)
          '<th>${_renderInlines(h, doc, registry, precomputed)}</th>',
      ].join();
      final trs = [
        for (final r in rows)
          '<tr>${[for (final cell in r) '<td>${_renderInlines(cell, doc, registry, precomputed)}</td>'].join()}</tr>',
      ].join();
      return '<table><thead><tr>$th</tr></thead><tbody>$trs</tbody></table>';
    }(),
    MdHorizontalRule() => '<hr>',
    MdDisplayMath(:final exprText) =>
      '<div class="nb-md-display-math">${_renderMathMl(exprText, display: true)}</div>',
  };

  static String _renderInlines(
    List<MdInline> inlines,
    NotebookDocument doc,
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
  ) =>
      [for (final i in inlines) _renderInline(i, doc, registry, precomputed)]
          .join();

  static String _renderInline(
    MdInline inline,
    NotebookDocument doc,
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
  ) => switch (inline) {
    MdText(:final text) => escapeHtml(text),
    MdBold(:final children) =>
      '<strong>${_renderInlines(children, doc, registry, precomputed)}</strong>',
    MdItalic(:final children) =>
      '<em>${_renderInlines(children, doc, registry, precomputed)}</em>',
    MdStrike(:final children) =>
      '<del>${_renderInlines(children, doc, registry, precomputed)}</del>',
    MdCodeSpan(:final code) => '<code>${escapeHtml(code)}</code>',
    MdLink(:final label, :final url, :final title) => _renderLink(
      label,
      url,
      title,
      doc,
      registry,
      precomputed,
    ),
    MdInlineMath(:final exprText) => _renderMathMl(exprText, display: false),
    MdInterpolation(:final target) => _renderInterpolation(
      target,
      doc,
      registry,
      precomputed,
    ),
  };

  static String _renderLink(
    List<MdInline> label,
    String url,
    String? title,
    NotebookDocument doc,
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
  ) {
    final labelHtml = _renderInlines(label, doc, registry, precomputed);
    final sanitized = MarkdownParser.sanitizeLinkUrl(url);
    if (sanitized == null) {
      return '<span class="nb-link-invalid">$labelHtml</span>';
    }
    final titleAttr = title != null && title.isNotEmpty
        ? ' title="${escapeHtml(title)}"'
        : '';
    if (sanitized.isInternal) {
      final anchor = sanitized.href.substring(1);
      return '<a href="${escapeHtml(sanitized.href)}" class="nb-link nb-link-internal" data-nb-anchor="${escapeHtml(anchor)}"$titleAttr>$labelHtml</a>';
    }
    return '<a href="${escapeHtml(sanitized.href)}" target="_blank" rel="noopener noreferrer" class="nb-link nb-link-external"$titleAttr>$labelHtml</a>';
  }

  /// Computes the rendered attributes and inner HTML for a single `{{target}}`
  /// interpolation span so mounted views can patch it in-place without
  /// rebuilding surrounding Markdown DOM.
  static ({String className, String? copyText, String title, String innerHtml})
  formatInterpolation(
    String target,
    NotebookDocument doc, {
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
  }) {
    final val = precomputed != null
        ? precomputed[target]
        : NablaEvaluator.evaluateInterpolation(target, doc, registry: registry);
    if (val is ErrorValue) {
      return (
        className: 'nb-interp nb-interp-missing',
        copyText: null,
        title: val.message,
        innerHtml: '{{${escapeHtml(target)}}}',
      );
    }
    if (val == null) {
      return (
        className: 'nb-interp nb-interp-missing',
        copyText: null,
        title: 'Unresolved: $target',
        innerHtml: '{{${escapeHtml(target)}}}',
      );
    }
    if (val is StringValue && val.value == '—') {
      return (
        className: 'nb-interp nb-interp-empty',
        copyText: null,
        title: '',
        innerHtml: '—',
      );
    }
    return (
      className: 'nb-interp',
      copyText: val.toCanonicalText(),
      title: 'Click to copy · $target',
      innerHtml: formatDisplayMathMl(val, display: false).mathMl,
    );
  }

  static String _renderInterpolation(
    String target,
    NotebookDocument doc,
    CommandRegistry? registry,
    Map<String, NablaValue>? precomputed,
  ) {
    final part = formatInterpolation(
      target,
      doc,
      registry: registry,
      precomputed: precomputed,
    );
    final copyAttr = part.copyText == null
        ? ''
        : ' data-nb-copy="${escapeHtml(part.copyText!)}"';
    final titleAttr = part.title.isEmpty
        ? ''
        : ' title="${escapeHtml(part.title)}"';
    return '<span class="${part.className}" data-nb-interp="${escapeHtml(target)}"$copyAttr$titleAttr>${part.innerHtml}</span>';
  }

  static String _renderMathMl(String exprText, {required bool display}) {
    final parsed = MarkdownParser.parseMathSnippet(exprText);
    if (parsed != null) {
      return parsed.toMathMl(display: display);
    }
    return '<code class="nb-math-fallback">${escapeHtml(exprText)}</code>';
  }
}
