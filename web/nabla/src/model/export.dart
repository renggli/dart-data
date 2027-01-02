import 'dart:math' as math;

import 'package:data/symbolic.dart';

import '../../../shared/html.dart';
import '../engine/commands.dart';
import '../language/markdown.dart';
import '../ui/markdown_render.dart';
import 'notebook.dart';
import 'plot_svg.dart';
import 'value.dart';

/// Pure-Dart standalone document exporter for [NotebookDocument] (HTML and
/// LaTeX).
abstract final class NotebookExporter {
  /// Renders [doc] as a self-contained HTML5 document with embedded print CSS
  /// and native MathML.
  static String toHtml(
    NotebookDocument doc, {
    String title = 'Notebook',
    CommandRegistry? registry,
  }) {
    final fm = doc.frontmatter;
    final effectiveTitle = fm.title ?? title;
    final safeTitle = escapeHtml(effectiveTitle);
    final metaTags = StringBuffer();
    if (fm.description != null) {
      metaTags.writeln(
        '  <meta name="description" content="${escapeHtml(fm.description!)}">',
      );
    }
    if (fm.author != null) {
      metaTags.writeln(
        '  <meta name="author" content="${escapeHtml(fm.author!)}">',
      );
    }
    final body = StringBuffer();
    final slugCounts = <String, int>{};

    for (final cell in doc.cells) {
      switch (cell) {
        case MarkdownCell(:final source, :final interpolatedValues):
          final rendered = MarkdownRenderer.renderToHtml(
            source,
            doc,
            registry: registry,
            precomputed: interpolatedValues.isEmpty ? null : interpolatedValues,
            headingSlugCounts: slugCounts,
          );
          body.writeln('<section class="cell-md">$rendered</section>');
        case MathCell(:final id, :final source, :final value):
          final (:showCode, :showOutput) = _mathCellVisibility(cell);
          if (!showCode && !showOutput) continue;
          body.writeln('<section id="r$id" class="cell-math">');
          if (showCode) {
            body.writeln(
              '<pre class="input"><span class="id">r[$id]</span><code>${escapeHtml(source)}</code></pre>',
            );
          }
          if (showOutput) {
            body.writeln(
              '<div class="output">${_htmlOutput(value!, clipIdPrefix: 'nb-plot-r$id')}</div>',
            );
          }
          body.writeln('</section>');
      }
    }

    final wideMax = doc.frontmatter.width == NotebookWidth.wide
        ? '1160px'
        : '820px';

    return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>$safeTitle</title>
$metaTags  <style>
    body { font-family: system-ui, -apple-system, sans-serif; line-height: 1.6; max-width: $wideMax; margin: 2rem auto; padding: 0 1.25rem; color: #18181b; background: #fff; }
    h1, h2, h3 { line-height: 1.25; margin-top: 1.6em; }
    .cell-md { margin: 1rem 0; }
    .cell-math { margin: 1.25rem 0; border-left: 3px solid #e4e4e7; padding-left: 1rem; }
    pre.input { background: #f4f4f5; padding: 0.65rem 0.9rem; border-radius: 6px; overflow-x: auto; font-size: 0.9rem; }
    pre.input .id { color: #64748b; margin-right: 0.75rem; user-select: none; }
    .output { margin-top: 0.5rem; overflow-x: auto; }
    .output-error { color: #b91c1c; background: #fef2f2; padding: 0.5rem 0.75rem; border-radius: 6px; }
    .output-info { background: #f8fafc; padding: 0.5rem 0.75rem; border-radius: 6px; font-size: 0.9rem; }
    .output-plot { margin: 0.5rem 0; }
    .output-plot svg { display: block; max-width: 100%; height: auto; }
    .nb-interp { display: inline-flex; align-items: center; line-height: normal; vertical-align: middle; background: rgba(24, 24, 27, 0.045); border: 1px solid transparent; padding: 3px 8px; border-radius: 6px; }
    td .nb-interp, th .nb-interp { background: transparent; padding: 2px 4px; }
    .nb-interp:has(mtable, mfrac, munderover, munder, mover) { padding: 6px 10px; margin: 2px 1px; border-radius: 7px; }
    .nb-interp-empty, td .nb-interp-empty, th .nb-interp-empty { background: transparent; border-color: transparent; padding: 0; color: #71717a; }
    .nb-interp-missing { background: rgba(220, 38, 38, 0.10); border-color: rgba(220, 38, 38, 0.24); color: #dc2626; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 12px; }
    a.nb-link { color: #2563eb; text-decoration: underline; text-underline-offset: 2px; }
    a.nb-link:hover { color: #1d4ed8; }
    table { border-collapse: collapse; width: 100%; font-size: 0.88rem; }
    th, td { border: 1px solid #e4e4e7; padding: 0.5rem 0.75rem; text-align: left; }
    th { background: #f4f4f5; font-weight: 600; }
    @media print { body { max-width: none; margin: 0; } .cell-math { break-inside: avoid; } }
  </style>
</head>
<body>
${body.toString().trimRight()}
</body>
</html>
''';
  }

  /// Exports [doc] as a compilable LaTeX `article` document.
  static String toLatex(NotebookDocument doc, {String title = 'Notebook'}) {
    final fm = doc.frontmatter;
    final effectiveTitle = fm.title ?? title;
    final buf = StringBuffer()
      ..writeln(r'\documentclass{article}')
      ..writeln(r'\usepackage{amsmath,amssymb,hyperref}')
      ..writeln('\\title{${escapeLatexText(effectiveTitle)}}');
    if (fm.author != null) {
      buf.writeln('\\author{${escapeLatexText(fm.author!)}}');
    }
    buf
      ..writeln(r'\date{}')
      ..writeln(r'\begin{document}')
      ..writeln(r'\maketitle')
      ..writeln();

    final slugCounts = <String, int>{};

    for (final cell in doc.cells) {
      switch (cell) {
        case MarkdownCell(:final source, :final interpolatedValues):
          for (final block in MarkdownParser.parseBlocks(source)) {
            buf
              ..writeln(
                _blockToLatex(block, doc, interpolatedValues, slugCounts),
              )
              ..writeln();
          }
        case MathCell(:final id, :final source, :final value):
          final (:showCode, :showOutput) = _mathCellVisibility(cell);
          if (!showCode && !showOutput) continue;
          buf
            ..writeln('% r[$id]')
            ..writeln('\\label{r$id}');
          if (showCode) {
            buf
              ..writeln(r'\begin{verbatim}')
              ..writeln(source.trim())
              ..writeln(r'\end{verbatim}');
          }
          if (showOutput) {
            if (value is PlotValue) {
              buf.writeln(
                '\\textit{Plot: }\\texttt{${escapeLatexText(value.toCanonicalText())}}',
              );
            } else if (value is ErrorValue) {
              buf.writeln('\\textit{Error: ${escapeLatexText(value.message)}}');
            } else {
              buf
                ..writeln(r'\[')
                ..writeln(value!.toLatex())
                ..writeln(r'\]');
            }
          }
          buf.writeln();
      }
    }

    buf.writeln(r'\end{document}');
    return buf.toString();
  }

  static String _htmlOutput(
    NablaValue value, {
    String clipIdPrefix = 'nb-plot',
  }) => switch (value) {
    ErrorValue(:final message) =>
      '<pre class="output-error">${escapeHtml(message)}</pre>',
    InfoValue(:final message, :final title) =>
      '<pre class="output-info">${title != null && title.isNotEmpty ? '<strong>${escapeHtml(title)}</strong>\n' : ''}${escapeHtml(message)}</pre>',
    PlotValue() =>
      '<figure class="output-plot">${renderPlotToSvg(value, clipIdPrefix: clipIdPrefix)}</figure>',
    TableValue(:final dataFrame) => () {
      final maxRows = math.min(dataFrame.rowCount, 50);
      final headers = [
        for (final c in dataFrame.columns) '<th>${escapeHtml(c.name)}</th>',
      ].join();
      final rows = [
        for (var r = 0; r < maxRows; r++)
          '<tr>${[for (final c in dataFrame.columns) '<td>${escapeHtml('${c[r] ?? 'null'}')}</td>'].join()}</tr>',
      ].join('\n');
      return '<table><thead><tr>$headers</tr></thead><tbody>\n$rows\n</tbody></table>';
    }(),
    _ => value.toMathMl(display: true),
  };

  static String _blockToLatex(
    MdBlock block,
    NotebookDocument doc,
    Map<String, NablaValue> interpolated,
    Map<String, int> slugCounts,
  ) => switch (block) {
    MdHeading(:final level, :final inlines) => () {
      final cmd = switch (level) {
        1 => 'section',
        2 => 'subsection',
        _ => 'subsubsection',
      };
      final slug = MarkdownParser.allocateHeadingSlug(inlines, slugCounts);
      return '\\$cmd{${_inlinesToLatex(inlines, doc, interpolated)}}\\label{$slug}';
    }(),
    MdParagraph(:final inlines) => _inlinesToLatex(inlines, doc, interpolated),
    MdCodeBlock(:final code) => '\\begin{verbatim}\n$code\n\\end{verbatim}',
    MdBlockquote(:final blocks) =>
      '\\begin{quote}\n${[for (final b in blocks) _blockToLatex(b, doc, interpolated, slugCounts)].join('\n\n')}\n\\end{quote}',
    MdUnorderedList(:final items) =>
      '\\begin{itemize}\n${[for (final item in items) '\\item ${_inlinesToLatex(item, doc, interpolated)}'].join('\n')}\n\\end{itemize}',
    MdOrderedList(:final items) =>
      '\\begin{enumerate}\n${[for (final item in items) '\\item ${_inlinesToLatex(item, doc, interpolated)}'].join('\n')}\n\\end{enumerate}',
    MdTable(:final headers, :final rows) => () {
      final align = List.filled(headers.length, 'l').join(' ');
      final head = [
        for (final h in headers) _inlinesToLatex(h, doc, interpolated),
      ].join(' & ');
      final body = [
        for (final r in rows)
          [for (final cell in r) _inlinesToLatex(cell, doc, interpolated)]
              .join(' & '),
      ].join(' \\\\\n');
      return '\\begin{tabular}{$align}\n$head \\\\ \\hline\n$body\n\\end{tabular}';
    }(),
    MdHorizontalRule() => r'\hrulefill',
    MdDisplayMath(:final exprText) => () {
      if (exprText.contains(r'\')) return '\\[\n$exprText\n\\]';
      final parsed = Expr.tryParse(exprText);
      return '\\[\n${parsed != null ? parsed.toLatex() : exprText}\n\\]';
    }(),
  };

  static String _inlinesToLatex(
    List<MdInline> inlines,
    NotebookDocument doc,
    Map<String, NablaValue> interpolated,
  ) => [for (final i in inlines) _inlineToLatex(i, doc, interpolated)].join();

  static String _inlineToLatex(
    MdInline inline,
    NotebookDocument doc,
    Map<String, NablaValue> interpolated,
  ) => switch (inline) {
    MdText(:final text) => escapeLatexText(text),
    MdBold(:final children) =>
      '\\textbf{${_inlinesToLatex(children, doc, interpolated)}}',
    MdItalic(:final children) =>
      '\\emph{${_inlinesToLatex(children, doc, interpolated)}}',
    MdStrike(:final children) => _inlinesToLatex(children, doc, interpolated),
    MdCodeSpan(:final code) => '\\texttt{${escapeLatexText(code)}}',
    MdLink(:final label, :final url) => () {
      final labelLatex = _inlinesToLatex(label, doc, interpolated);
      final sanitized = MarkdownParser.sanitizeLinkUrl(url);
      if (sanitized == null) return labelLatex;
      if (sanitized.isInternal) {
        final normalized = MarkdownParser.normalizeAnchorTarget(sanitized.href);
        final target = RegExp(r'^r\d+$').hasMatch(normalized)
            ? normalized
            : MarkdownParser.slugifyHeading(normalized);
        return '\\hyperref[$target]{$labelLatex}';
      }
      return '\\href{${_escapeLatexUrl(sanitized.href)}}{$labelLatex}';
    }(),
    MdInlineMath(:final exprText) => () {
      if (exprText.contains(r'\')) return '\$$exprText\$';
      final parsed = Expr.tryParse(exprText);
      return '\$${parsed != null ? parsed.toLatex() : exprText}\$';
    }(),
    MdInterpolation(:final target, :final resultId, :final symbol) => () {
      final val =
          interpolated[target] ??
          (resultId != null
              ? doc.lookupResult(resultId)
              : (symbol != null ? doc.environment.variables[symbol] : null));
      if (val == null || val is ErrorValue) {
        return escapeLatexText('{{$target}}');
      }
      return '\$${val.toLatex()}\$';
    }(),
  };

  static String _escapeLatexUrl(String url) => url.replaceAllMapped(
    _latexUrlEscapePattern,
    (m) => switch (m[0]!) {
      r'\' => r'\%5C',
      '{' => r'\%7B',
      '}' => r'\%7D',
      ' ' => r'\%20',
      '#' => r'\#',
      '%' => r'\%',
      final ch => ch,
    },
  );

  static ({bool showCode, bool showOutput}) _mathCellVisibility(MathCell cell) {
    final value = cell.value;
    final hasError = value is ErrorValue;
    return (
      showCode: !cell.hideCode,
      showOutput:
          value != null &&
          !(value is InfoValue && value.message.isEmpty) &&
          !(value is StringValue && value.value.isEmpty) &&
          (!cell.hideOutput || hasError),
    );
  }
}

final RegExp _latexUrlEscapePattern = RegExp(r'[\\{} #%]');
