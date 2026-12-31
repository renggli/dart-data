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
    final safeTitle = escapeHtml(doc.frontmatter.title ?? title);
    final body = StringBuffer();
    final slugCounts = <String, int>{};

    _writeHtmlCellRange(
      body: body,
      doc: doc,
      start: 0,
      end: doc.cells.length,
      depth: 0,
      registry: registry,
      slugCounts: slugCounts,
    );

    final wideMax = doc.frontmatter.width == NotebookWidth.wide
        ? '1160px'
        : '820px';

    return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>$safeTitle</title>
  <style>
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
    .nb-interp { display: inline-flex; align-items: center; line-height: normal; vertical-align: middle; background: rgba(37, 99, 235, 0.045); border: 1px solid rgba(37, 99, 235, 0.11); padding: 1px 5px; border-radius: 5px; }
    .nb-interp:has(mtable, mfrac, munderover, munder, mover) { padding: 4px 7px; margin: 2px 1px; border-radius: 6px; }
    .nb-interp-missing { background: rgba(220, 38, 38, 0.10); border-color: rgba(220, 38, 38, 0.24); color: #dc2626; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 12px; }
    a.nb-link { color: #2563eb; text-decoration: underline; text-underline-offset: 2px; }
    a.nb-link:hover { color: #1d4ed8; }
    .nb-layout-grid { display: grid; grid-template-columns: repeat(var(--nb-grid-cols, 2), minmax(0, 1fr)); gap: 1rem; margin: 1rem 0; align-items: start; }
    .nb-layout-card { border: 1px solid #e4e4e7; border-radius: 8px; padding: 0.85rem 1rem; background: #fafafa; }
    .nb-layout-card-title { font-size: 0.78rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #52525b; padding-bottom: 0.45rem; margin-bottom: 0.5rem; border-bottom: 1px solid #e4e4e7; }
    .nb-layout-tab-section { margin: 1rem 0; }
    .nb-layout-tab-heading { font-size: 1.05rem; font-weight: 600; margin: 0 0 0.5rem; color: #27272a; border-bottom: 1px solid #e4e4e7; padding-bottom: 0.3rem; }
    .nb-layout-details { border: 1px solid #e4e4e7; border-radius: 8px; padding: 0.65rem 0.9rem; margin: 0.85rem 0; background: #fafafa; }
    .nb-layout-details-summary { font-weight: 600; cursor: pointer; }
    table { border-collapse: collapse; width: 100%; font-size: 0.88rem; }
    th, td { border: 1px solid #e4e4e7; padding: 0.4rem 0.65rem; text-align: left; }
    th { background: #f4f4f5; font-weight: 600; }
    @media (max-width: 720px) { .nb-layout-grid { grid-template-columns: 1fr; } }
    @media print { body { max-width: none; margin: 0; } .cell-math, .nb-layout-card { break-inside: avoid; } }
  </style>
</head>
<body>
${body.toString().trimRight()}
</body>
</html>
''';
  }

  static void _writeHtmlCellRange({
    required StringBuffer body,
    required NotebookDocument doc,
    required int start,
    required int end,
    required int depth,
    required CommandRegistry? registry,
    required Map<String, int> slugCounts,
  }) {
    var i = start;
    while (i < end) {
      final cell = doc.cells[i];
      if (cell.layoutPath.length > depth) {
        final container = cell.layoutPath[depth];
        var j = i + 1;
        while (j < end &&
            doc.cells[j].layoutPath.length > depth &&
            doc.cells[j].layoutPath[depth] == container) {
          j++;
        }
        switch (container.kind) {
          case 'grid':
            final cols = (int.tryParse(container.arg) ?? 2).clamp(1, 4);
            body.writeln(
              '<div class="nb-layout-grid" style="--nb-grid-cols: $cols">',
            );
            _writeHtmlCellRange(
              body: body,
              doc: doc,
              start: i,
              end: j,
              depth: depth + 1,
              registry: registry,
              slugCounts: slugCounts,
            );
            body.writeln('</div>');
          case 'card':
            body.writeln('<section class="nb-layout-card">');
            if (container.arg.isNotEmpty) {
              body.writeln(
                '<header class="nb-layout-card-title">${escapeHtml(container.arg)}</header>',
              );
            }
            _writeHtmlCellRange(
              body: body,
              doc: doc,
              start: i,
              end: j,
              depth: depth + 1,
              registry: registry,
              slugCounts: slugCounts,
            );
            body.writeln('</section>');
          case 'details':
            body.writeln(
              '<details class="nb-layout-details" open><summary class="nb-layout-details-summary">${escapeHtml(container.arg.isEmpty ? 'Details' : container.arg)}</summary>',
            );
            _writeHtmlCellRange(
              body: body,
              doc: doc,
              start: i,
              end: j,
              depth: depth + 1,
              registry: registry,
              slugCounts: slugCounts,
            );
            body.writeln('</details>');
          case 'tab':
            body.writeln('<section class="nb-layout-tab-section">');
            if (container.arg.isNotEmpty) {
              body.writeln(
                '<h3 class="nb-layout-tab-heading">${escapeHtml(container.arg)}</h3>',
              );
            }
            _writeHtmlCellRange(
              body: body,
              doc: doc,
              start: i,
              end: j,
              depth: depth + 1,
              registry: registry,
              slugCounts: slugCounts,
            );
            body.writeln('</section>');
          default:
            body.writeln(
              '<div class="nb-layout-${escapeHtml(container.kind)}">',
            );
            _writeHtmlCellRange(
              body: body,
              doc: doc,
              start: i,
              end: j,
              depth: depth + 1,
              registry: registry,
              slugCounts: slugCounts,
            );
            body.writeln('</div>');
        }
        i = j;
        continue;
      }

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
        case MathCell(
          :final id,
          :final source,
          :final value,
          :final hideInput,
          :final silent,
        ):
          if (!silent) {
            body.writeln('<section id="r$id" class="cell-math">');
            if (!hideInput) {
              body.writeln(
                '<pre class="input"><span class="id">r[$id]</span><code>${escapeHtml(source)}</code></pre>',
              );
            }
            if (value != null &&
                !(value is InfoValue && value.message.isEmpty)) {
              body.writeln(
                '<div class="output">${_htmlOutput(value, clipIdPrefix: 'nb-plot-r$id')}</div>',
              );
            }
            body.writeln('</section>');
          }
      }
      i++;
    }
  }

  /// Exports [doc] as a compilable LaTeX `article` document.
  static String toLatex(NotebookDocument doc, {String title = 'Notebook'}) {
    final buf = StringBuffer()
      ..writeln(r'\documentclass{article}')
      ..writeln(r'\usepackage{amsmath,amssymb,hyperref}')
      ..writeln('\\title{${_escapeLatex(doc.frontmatter.title ?? title)}}')
      ..writeln(r'\date{}')
      ..writeln(r'\begin{document}')
      ..writeln(r'\maketitle')
      ..writeln();

    final slugCounts = <String, int>{};
    final emittedContainers = <String>{};

    for (final cell in doc.cells) {
      for (final container in cell.layoutPath) {
        if ((container.kind == 'card' ||
                container.kind == 'tab' ||
                container.kind == 'details') &&
            container.arg.isNotEmpty &&
            emittedContainers.add(container.id)) {
          buf
            ..writeln('\\subsection*{${_escapeLatex(container.arg)}}')
            ..writeln();
        }
      }
      switch (cell) {
        case MarkdownCell(:final source, :final interpolatedValues):
          for (final block in MarkdownParser.parseBlocks(source)) {
            buf
              ..writeln(
                _blockToLatex(block, doc, interpolatedValues, slugCounts),
              )
              ..writeln();
          }
        case MathCell(
          :final id,
          :final source,
          :final value,
          :final hideInput,
          :final silent,
        ):
          if (silent) continue;
          buf
            ..writeln('% r[$id]')
            ..writeln('\\label{r$id}');
          if (!hideInput) {
            buf
              ..writeln(r'\begin{verbatim}')
              ..writeln(source.trim())
              ..writeln(r'\end{verbatim}');
          }
          if (value != null &&
              value is! PlotValue &&
              value is! ErrorValue &&
              !(value is InfoValue && value.message.isEmpty)) {
            buf
              ..writeln(r'\[')
              ..writeln(value.toLatex())
              ..writeln(r'\]');
          } else if (value is PlotValue) {
            buf.writeln('\\textit{Plot: }\\verb|${value.toCanonicalText()}|');
          } else if (value is ErrorValue) {
            buf.writeln('\\textit{Error: ${_escapeLatex(value.message)}}');
          }
          buf.writeln();
      }
    }

    buf.writeln(r'\end{document}');
    return buf.toString();
  }

  static String _htmlOutput(
    CalcValue value, {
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
    Map<String, CalcValue> interpolated,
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
    MdContainer(:final arg, :final blocks) => () {
      final heading = arg.isNotEmpty
          ? '\\subsection*{${_escapeLatex(arg)}}\n\n'
          : '';
      final inner = [
        for (final b in blocks) _blockToLatex(b, doc, interpolated, slugCounts),
      ].join('\n\n');
      return '$heading$inner';
    }(),
  };

  static String _inlinesToLatex(
    List<MdInline> inlines,
    NotebookDocument doc,
    Map<String, CalcValue> interpolated,
  ) => [for (final i in inlines) _inlineToLatex(i, doc, interpolated)].join();

  static String _inlineToLatex(
    MdInline inline,
    NotebookDocument doc,
    Map<String, CalcValue> interpolated,
  ) => switch (inline) {
    MdText(:final text) => _escapeLatex(text),
    MdBold(:final children) =>
      '\\textbf{${_inlinesToLatex(children, doc, interpolated)}}',
    MdItalic(:final children) =>
      '\\emph{${_inlinesToLatex(children, doc, interpolated)}}',
    MdStrike(:final children) => _inlinesToLatex(children, doc, interpolated),
    MdCodeSpan(:final code) => '\\texttt{${_escapeLatex(code)}}',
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
      return '\\href{${_escapeLatex(sanitized.href)}}{$labelLatex}';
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
              : (symbol != null ? doc.env.variables[symbol] : null));
      if (val == null || val is ErrorValue) return _escapeLatex('{{$target}}');
      return '\$${val.toLatex()}\$';
    }(),
  };

  static String _escapeLatex(String text) => text
      .replaceAll(r'\', r'\textbackslash{}')
      .replaceAll('{', r'\{')
      .replaceAll('}', r'\}')
      .replaceAll('#', r'\#')
      .replaceAll(r'$', r'\$')
      .replaceAll('%', r'\%')
      .replaceAll('&', r'\&')
      .replaceAll('_', r'\_');
}
