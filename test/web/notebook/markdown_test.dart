import 'dart:io';

import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:petitparser/reflection.dart';
import 'package:test/scaffolding.dart';

import '../../../web/notebook/src/engine/evaluator.dart';
import '../../../web/notebook/src/language/markdown.dart';
import '../../../web/notebook/src/model/examples.dart';
import '../../../web/notebook/src/model/export.dart';
import '../../../web/notebook/src/model/notebook.dart';
import '../../../web/notebook/src/model/value.dart';
import '../../../web/notebook/src/ui/markdown_render.dart';
import '../../../web/shared/html.dart';

void main() {
  group('MarkdownParser', () {
    test('parses headings, lists, code blocks, display math, and tables', () {
      const md = '''
# Heading 1

Paragraph with **bold**, *italic*, `code`, \$x^2 + 1\$, and {{r[1]}}.

\$\$
\\int_0^1 x^2 dx
\$\$

- item 1
- item 2

| A | B |
|---|---|
| 1 | 2 |

```math
diff(sin(x), x)
```
''';
      final blocks = MarkdownParser.parseBlocks(md);
      check(blocks.whereType<MdHeading>().length).equals(1);
      check(blocks.whereType<MdParagraph>().length).equals(1);
      check(blocks.whereType<MdDisplayMath>().length).equals(1);
      check(blocks.whereType<MdUnorderedList>().length).equals(1);
      check(blocks.whereType<MdTable>().length).equals(1);
      check(blocks.whereType<MdCodeBlock>().length).equals(1);

      final para = blocks.whereType<MdParagraph>().first;
      check(para.inlines.whereType<MdBold>().length).equals(1);
      check(para.inlines.whereType<MdItalic>().length).equals(1);
      check(para.inlines.whereType<MdCodeSpan>().length).equals(1);
      check(para.inlines.whereType<MdInlineMath>().length).equals(1);
      final interp = para.inlines.whereType<MdInterpolation>().first;
      check(interp.resultId).equals(1);
    });

    test('extracts result and symbol references', () {
      final refs = MarkdownParser.extractReferences(
        'Value {{r[2]}} and {{alpha}} plus {{2 * beta + r[5]}}.',
      );
      check(refs.results).unorderedEquals({2, 5});
      check(refs.symbols).unorderedEquals({'alpha', 'beta'});
    });

    test('evaluates arbitrary live expressions inside {{...}} without mutating env', () {
      final doc = NotebookDocument();
      final eval = NotebookEvaluator(env: doc.env);
      final c1 = doc.insertMathCell('a := 3');
      c1.value = eval.evaluate(c1.source, currentMathId: c1.id).value;
      final c2 = doc.insertMathCell('f(x) := x^3');
      c2.value = eval.evaluate(c2.source, currentMathId: c2.id).value;

      final html = MarkdownRenderer.renderToHtml(
        'Double: {{2 * a + 1}}, deriv: {{diff(f(x), x)}}, sum: {{r[1] + 4}}, missing: {{nope}}.',
        doc,
      );
      check(html).contains('<mn>7</mn>');
      check(html).contains('<msup><mi>x</mi><mn>2</mn></msup>');
      check(html).contains('nb-interp-missing');
      check(html).contains('{{nope}}');
      check(doc.env.variables.containsKey('nope')).isFalse;
    });

    test(
      'renders all curated example MathML without fallback and evaluates all code blocks',
      testOn: 'vm',
      () {
        final rawJson = File('web/notebook/examples.json').readAsStringSync();
        final examples = NotebookExample.parseJson(rawJson);
        check(examples.length).equals(14);
        final referencedFiles = <String>{
          for (final example in examples) 'web/notebook/${example.file}',
        };
        final actualFiles = Directory('web/notebook/examples')
            .listSync()
            .whereType<File>()
            .map((f) => f.path.replaceAll(r'\', '/'))
            .where((p) => p.endsWith('.md'))
            .toSet();
        check(actualFiles).unorderedEquals(referencedFiles);
        for (final example in examples) {
          final mdFile = File('web/notebook/${example.file}');
          check(
            mdFile.existsSync(),
            because: 'Missing example file ${example.file}',
          ).isTrue;
          final markdown = mdFile.readAsStringSync();
          final doc = NotebookDocument()..loadFromMarkdown(markdown);
          final evaluator = NotebookEvaluator(env: doc.env);
          for (final cell in doc.cells) {
            switch (cell) {
              case MathCell():
                final res = evaluator.evaluate(
                  cell.source,
                  lookupResult: doc.lookupResult,
                  currentMathId: cell.id,
                );
                cell
                  ..value = res.value
                  ..assignedSymbol = res.assignedSymbol
                  ..definedFunction = res.definedFunction;
                check(
                  res.value is ErrorValue,
                  because: '${example.id}: ${cell.source} (${res.value})',
                ).isFalse;
                if (res.value case final ListValue list) {
                  check(
                    list.elements,
                    because: '${example.id}: ${cell.source} returned []',
                  ).isNotEmpty;
                }
                if (res.value case final IntervalSetValue intervals) {
                  check(
                    intervals.intervals,
                    because: '${example.id}: ${cell.source} returned empty set',
                  ).isNotEmpty;
                }
                if (res.value case final TableValue table) {
                  check(
                    table.dataFrame.rowCount,
                    because:
                        '${example.id}: ${cell.source} returned empty table',
                  ).isGreaterThan(0);
                }
                if (res.value case final ExprValue ev) {
                  check(
                    ev.expr.anyNode(
                      (n) =>
                          n is Integral ||
                          n is Limit ||
                          n is Sum ||
                          n is Product,
                    ),
                    because:
                        '${example.id}: ${cell.source} returned unevaluated ${ev.expr}',
                  ).isFalse;
                }
                if (res.value case final PlotValue plot) {
                  for (final expr in plot.expressions) {
                    if (plot.isComplex) {
                      expr.toComplexFunction1D(plot.variable);
                    } else if (plot.plotKind == PlotKind.surface3d ||
                        plot.plotKind == PlotKind.heatmap2d ||
                        plot.plotKind == PlotKind.vectorField2d ||
                        plot.plotKind == PlotKind.ode2d) {
                      expr.toVectorFunction([
                        plot.variable,
                        plot.yVariable ?? 'y',
                      ]);
                    } else if (plot.plotKind == PlotKind.vectorField3d) {
                      expr.toVectorFunction([
                        plot.variable,
                        plot.yVariable ?? 'y',
                        'z',
                      ]);
                    } else {
                      expr.toFunction1D(plot.variable);
                    }
                  }
                }
              case MarkdownCell():
                final lines = cell.source.split('\n');
                for (var i = 1; i < lines.length; i++) {
                  check(
                    RegExp(r'^#{1,6}\s+').hasMatch(lines[i].trim()),
                    because:
                        '${example.id} heading at line $i of MarkdownCell: ${cell.source}',
                  ).isFalse;
                }
                final html = MarkdownRenderer.renderToHtml(cell.source, doc);
                check(
                  html.contains('nb-math-fallback'),
                  because: '${example.id} markdown cell: ${cell.source}',
                ).isFalse;
                check(
                  html.contains('nb-interp-missing'),
                  because: '${example.id} missing interp: ${cell.source}',
                ).isFalse;
                check(
                  RegExp(r'<mi>[a-zA-Z]+_[a-zA-Z0-9]+</mi>').hasMatch(html),
                  because: '${example.id} unsubscripted <mi> in: $html',
                ).isFalse;
                check(
                  RegExp(
                    r'<mi>(alpha|beta|gamma|delta|epsilon|theta|lambda|mu|sigma|omega|phi|psi|tau)</mi>',
                  ).hasMatch(html),
                  because: '${example.id} unconverted Greek <mi> in: $html',
                ).isFalse;
                check(
                  html.contains('<mi>dx</mi>') ||
                      html.contains('<mi>dy</mi>') ||
                      html.contains('<mi>dt</mi>'),
                  because: '${example.id} unparsed differential <mi> in: $html',
                ).isFalse;
            }
          }
          final exportedHtml = NotebookExporter.toHtml(doc);
          final hasPlot = doc.cells.any(
            (c) => c is MathCell && c.value is PlotValue,
          );
          if (hasPlot) {
            check(
              exportedHtml,
              because: '${example.id} standalone HTML export should inline SVG',
            ).contains('<svg ');
          }
        }
      },
    );

    test('inline parser is free of linter defects', () {
      check(linter(MarkdownParser.inlineParser)).isEmpty;
    });

    test('escapeHtml escapes reserved HTML characters safely', () {
      check(
        escapeHtml('<script>"a" & \'b\'</script>'),
      ).equals('&lt;script&gt;&quot;a&quot; &amp; &#39;b&#39;&lt;/script&gt;');
    });

    test('parses and renders common and extended LaTeX snippets to MathML without fallback', () {
      const snippets = [
        r'\frac{a + b}{2}',
        r'\sqrt{x^2 + 1}',
        r'\sqrt[3]{x}',
        r'\sin(\pi x)',
        r'e^{i \pi} + 1 = 0',
        r'\left(\frac{1}{2}\right)^2',
        r'\sum_{k=1}^n k^2',
        r'\sum_{k=1}^{n} k = \frac{n(n+1)}{2}',
        r'\prod_{k=1}^n k',
        r'\int_a^b f(x) \, dx',
        r'\int_{0}^{\pi} \sin(x) \, dx = 2',
        r'\int x^2 \, dx',
        r'\lim_{x \to 0} \frac{\sin(x)}{x}',
        r'\lim_{x \to 0^+} \frac{1}{x}',
        r'\begin{cases} -x & x < 0 \\ x & x \ge 0 \end{cases}',
        r'f(x) = \begin{cases} 0 & \text{if } x < 0 \\ 1 & \text{otherwise} \end{cases}',
        r'\frac{dy}{dt}',
        r'\frac{d^2 f}{dx^2} > 0',
        r'\frac{d^2 y}{dt^2} + \omega^2 y = 0',
      ];
      for (final snippet in snippets) {
        final parsed = MarkdownParser.parseMathSnippet(snippet);
        check(parsed, because: 'Failed to parse $snippet').isNotNull();
        final html = MarkdownRenderer.renderToHtml(
          '\$$snippet\$',
          NotebookDocument(),
        );
        check(html, because: 'Fallback for $snippet').contains('<math');
        check(
          html.contains('nb-math-fallback'),
          because: 'Unexpected fallback for $snippet: $html',
        ).isFalse;
      }
      check(MarkdownParser.parseMathSnippet(r'\sum_{k=1}^n k^2')).isA<Sum>();
      check(MarkdownParser.parseMathSnippet(r'\int_a^b x^2 \, dx'))
          .isA<Integral>();
      check(
        MarkdownParser.parseMathSnippet(
          r'\begin{cases} -x & x < 0 \\ x & \text{otherwise} \end{cases}',
        ),
      ).isA<Piecewise>();
      check(MarkdownParser.parseMathSnippet(r'\frac{dy}{dt}'))
          .equals(Derivative(const Variable('y'), 't'));
      check(MarkdownParser.parseMathSnippet(r'\frac{d^2 f}{dx^2} > 0')).equals(
        Relational(
          RelationalOp.greaterThan,
          Derivative(const Variable('f'), 'x', order: 2),
          IntegerNumber.zero,
        ),
      );
      check(MarkdownParser.parseMathSnippet(r'\frac{d_1}{d_2}') is Derivative)
          .isFalse;
      check(MarkdownParser.parseMathSnippet(r'\frac{data}{day}') is Derivative)
          .isFalse;
      check(MarkdownParser.parseMathSnippet(r'\frac{d + 1}{dx}') is Derivative)
          .isFalse;
    });
  });
}
