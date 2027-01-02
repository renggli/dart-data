import 'dart:convert';
import 'dart:io';

import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:petitparser/reflection.dart';
import 'package:test/scaffolding.dart';

import '../../../web/nabla/src/engine/evaluator.dart';
import '../../../web/nabla/src/language/markdown.dart';
import '../../../web/nabla/src/model/examples.dart';
import '../../../web/nabla/src/model/export.dart';
import '../../../web/nabla/src/model/notebook.dart';
import '../../../web/nabla/src/model/plot_svg.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/nabla/src/ui/highlighter.dart';
import '../../../web/nabla/src/ui/markdown_render.dart';
import '../../../web/nabla/src/worker/protocol.dart';
import '../../../web/shared/graph/model/dataset_2d.dart';
import '../../../web/shared/graph/model/dataset_3d.dart';
import '../../../web/shared/html.dart';

void _verifyPlotClean(PlotValue plot, String context) {
  if (plot.is3d) {
    final scene = buildPlotScene3D(plot, maxGrid: 12);
    check(scene, because: '$context: 3D scene is null').isNotNull();
    check(scene!.datasets, because: '$context: 3D datasets empty').isNotEmpty;
    for (final ds in scene.datasets) {
      check(
        ds.bounds,
        because: '$context: 3D dataset has no finite bounds',
      ).isNotNull();
      if (ds case final Surface3DDataset surf) {
        final finite = surf.zs.where((z) => z.isFinite).length;
        final isSimplex = plot.layers.any(
          (l) =>
              l is SurfacePlotLayer &&
              (l.distribution?.distribution == DistributionKind.dirichlet ||
                  l.distribution?.distribution == DistributionKind.multinomial),
        );
        final minFinite = isSimplex ? surf.zs.length ~/ 4 : surf.zs.length ~/ 2;
        check(
          finite,
          because:
              '$context: Surface3D has only $finite/${surf.zs.length} finite samples',
        ).isGreaterThan(minFinite);
      }
    }
  } else {
    final scene = buildPlotScene2D(
      plot,
      lazyFields: false,
      fieldCols: 16,
      fieldRows: 12,
    );
    check(scene.datasets, because: '$context: 2D datasets empty').isNotEmpty;
    for (final ds in scene.datasets) {
      check(
        ds.bounds,
        because: '$context: 2D dataset (${ds.label}) has no finite bounds',
      ).isNotNull();
      switch (ds) {
        case Function2DDataset(:final ys):
          final finite = ys.where((y) => y.isFinite).length;
          check(
            finite,
            because:
                '$context: Function2D has only $finite/${ys.length} finite points',
          ).isGreaterThan(0);
          if (plot.logY) {
            final nonPos = ys.where((y) => !y.isFinite || y <= 0).length;
            check(
              nonPos,
              because:
                  '$context: logY plot has $nonPos/${ys.length} non-positive points',
            ).equals(0);
          }
        case Parametric2DDataset(:final xs, :final ys):
          var finite = 0;
          for (var i = 0; i < xs.length && i < ys.length; i++) {
            if (xs[i].isFinite && ys[i].isFinite) finite++;
          }
          check(
            finite,
            because:
                '$context: Parametric2D has only $finite/${xs.length} finite points',
          ).isGreaterThan(xs.length ~/ 2);
        case Field2DDataset(:final samples):
          final finite = samples.where((s) => s.scalar.isFinite).length;
          final isSimplex = plot.layers.any(
            (l) =>
                l is ScalarFieldPlotLayer &&
                (l.distribution?.distribution == DistributionKind.dirichlet ||
                    l.distribution?.distribution ==
                        DistributionKind.multinomial),
          );
          final minFinite = isSimplex
              ? samples.length ~/ 4
              : samples.length ~/ 2;
          check(
            finite,
            because:
                '$context: Field2D has only $finite/${samples.length} finite samples',
          ).isGreaterThan(minFinite);
        case Points2DDataset(:final xs, :final ys):
          var finite = 0;
          for (var i = 0; i < xs.length && i < ys.length; i++) {
            if (xs[i].isFinite && ys[i].isFinite) finite++;
          }
          check(
            finite,
            because:
                '$context: Points2D has only $finite/${xs.length} finite points',
          ).isGreaterThan(0);
        case Shape2DDataset(:final xs, :final ys):
          var finite = 0;
          for (var i = 0; i < xs.length && i < ys.length; i++) {
            if (xs[i].isFinite && ys[i].isFinite) finite++;
          }
          check(
            finite,
            because:
                '$context: Shape2D has only $finite/${xs.length} finite vertices',
          ).isGreaterThan(0);
      }
    }
  }
  final svg = renderPlotToSvg(plot);
  check(svg, because: '$context: SVG missing').contains('<svg ');
  check(svg.contains('NaN'), because: '$context: SVG contains NaN').isFalse;
  check(
    svg.contains('Infinity'),
    because: '$context: SVG contains Infinity',
  ).isFalse;
}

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
derivative(sin(x), x)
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

    test('preserves escaped pipes inside Markdown table cells', () {
      const md = r'''
| Command | Signature | Notes |
|---|---|---|
| `plot` | `plot(expr \| [e1, e2], x)` | a \| b |
| `split` | x \\| y |
| `tail` | | a \|
''';
      final table = MarkdownParser.parseBlocks(md).whereType<MdTable>().single;
      check(table.headers.length).equals(3);
      check(table.rows.length).equals(3);

      check(table.rows[0].length).equals(3);
      final sigSpan = table.rows[0][1].single as MdCodeSpan;
      check(sigSpan.code).equals('plot(expr | [e1, e2], x)');
      check((table.rows[0][2].single as MdText).text).equals('a | b');

      final html = MarkdownRenderer.renderToHtml(md, NotebookDocument());
      check(html).contains('<code>plot(expr | [e1, e2], x)</code>');
      check(html).contains('<td>a | b</td>');

      check(table.rows[1].length).equals(3);
      check((table.rows[1][1].single as MdText).text).equals(r'x \');
      check((table.rows[1][2].single as MdText).text).equals('y');

      check(table.rows[2].length).equals(3);
      check(table.rows[2][1]).isEmpty;
      check((table.rows[2][2].single as MdText).text).equals('a |');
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
      final eval = NablaEvaluator(environment: doc.environment);
      final c1 = doc.insertMathCell('a := 3');
      c1.value = eval.evaluate(c1.source, currentMathId: c1.id).value;
      final c2 = doc.insertMathCell('f(x) := x^3');
      c2.value = eval.evaluate(c2.source, currentMathId: c2.id).value;

      final html = MarkdownRenderer.renderToHtml(
        'Double: {{2 * a + 1}}, deriv: {{derivative(f(x), x)}}, sum: {{r[1] + 4}}, missing: {{nope}}.',
        doc,
      );
      check(html).contains('<mn>7</mn>');
      check(html).contains('<msup><mi>x</mi><mn>2</mn></msup>');
      check(html).contains('nb-interp-missing');
      check(html).contains('{{nope}}');
      check(doc.environment.variables.containsKey('nope')).isFalse;
    });

    test(
      'renders all curated notebook MathML without fallback and evaluates all code blocks',
      testOn: 'vm',
      () {
        final rawJson = File('web/nabla/notebooks/index.json')
            .readAsStringSync();
        final examples = NotebookExample.parseJson(rawJson);
        check(examples.length).equals(30);
        final presentations = examples.where((e) => e.presentation).toList();
        check(presentations.map((e) => e.id).toList())
            .deepEquals(['distributions', 'expressions']);
        check(examples.take(2).every((e) => e.presentation)).isTrue;
        check(examples.skip(2).every((e) => !e.presentation)).isTrue;
        check(Directory('web/nabla/apps').existsSync()).isFalse;
        check(Directory('web/nabla/examples').existsSync()).isFalse;
        for (final example in examples) {
          check(
            example.description.contains(r'$'),
            because:
                '${example.id}: description renders as plain text, avoid raw \$ LaTeX',
          ).isFalse;
        }
        final referencedFiles = <String>{
          for (final example in examples) 'web/nabla/${example.file}',
        };
        final actualFiles = Directory('web/nabla/notebooks')
            .listSync()
            .whereType<File>()
            .map((f) => f.path.replaceAll(r'\', '/'))
            .where((p) => p.endsWith('.md'))
            .toSet();
        check(actualFiles).unorderedEquals(referencedFiles);
        for (final example in examples) {
          final mdFile = File('web/nabla/${example.file}');
          check(
            mdFile.existsSync(),
            because: 'Missing example file ${example.file}',
          ).isTrue;
          final markdown = mdFile.readAsStringSync();
          final doc = NotebookDocument()..loadFromMarkdown(markdown);
          final evaluator = NablaEvaluator(environment: doc.environment);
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
                  ..assignedSymbols = res.assignedSymbols
                  ..definedFunctions = res.definedFunctions;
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
                if (res.value case final SelectValue sel) {
                  for (var i = 0; i < sel.options.length; i++) {
                    final label = sel.labelAt(i);
                    check(
                      label.length,
                      because:
                          '${example.id}: select option label too long for dropdown: $label',
                    ).isLessOrEqual(40);
                  }
                } else if (res.value case final ControlGroupValue group) {
                  for (final ctrl in group.controls) {
                    if (ctrl is SelectValue) {
                      for (var i = 0; i < ctrl.options.length; i++) {
                        final label = ctrl.labelAt(i);
                        check(
                          label.length,
                          because:
                              '${example.id}: select option label too long for dropdown: $label',
                        ).isLessOrEqual(40);
                      }
                    }
                  }
                }
                if (res.value case final PlotValue plot) {
                  check(
                    plot.height,
                    because:
                        '${example.id}: ${cell.source} must specify explicit height',
                  ).isNotNull();
                  final minHeight = plot.is3d
                      ? 400.0
                      : plot.layers.any((l) => l is ComplexPlotLayer)
                      ? 480.0
                      : plot.layers.any(
                          (l) =>
                              l is ParametricPlotLayer ||
                              l is VectorFieldPlotLayer ||
                              l is ScalarFieldPlotLayer,
                        )
                      ? 420.0
                      : 360.0;
                  check(
                    plot.height!,
                    because:
                        '${example.id}: ${cell.source} height ${plot.height} < $minHeight',
                  ).isGreaterOrEqual(minHeight);
                  final curveExprs = [
                    for (final l in plot.layers)
                      if (l is CurvePlotLayer && l.expr != null)
                        l.expr.toString(),
                  ];
                  if (curveExprs.length > 1) {
                    check(
                      curveExprs.toSet().length,
                      because:
                          '${example.id}: duplicate curve in ${cell.source} -> $curveExprs',
                    ).equals(curveExprs.length);
                  }
                  _verifyPlotClean(plot, '${example.id}: ${cell.source}');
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
                for (final block in MarkdownParser.parseBlocks(cell.source)) {
                  if (block is MdTable) {
                    for (final row in block.rows) {
                      check(
                        row.length,
                        because:
                            '${example.id}: table row has ${row.length} columns, expected ${block.headers.length}',
                      ).equals(block.headers.length);
                    }
                  }
                }
                for (final target in MarkdownParser.extractInterpolations(
                  cell.source,
                )) {
                  final interpVal = NablaEvaluator.evaluateInterpolation(
                    target,
                    doc,
                  );
                  check(
                    interpVal,
                    because:
                        '${example.id} unresolved interpolation {{$target}}',
                  ).isNotNull();
                  check(
                    interpVal is ErrorValue || interpVal is PlotValue,
                    because:
                        '${example.id} invalid interpolation {{$target}} -> $interpVal',
                  ).isFalse;
                }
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

    test(
      'curated example notebooks evaluate cleanly across control boundary and intermediate values',
      testOn: 'vm',
      () {
        final rawJson = File('web/nabla/notebooks/index.json')
            .readAsStringSync();
        final examples = NotebookExample.parseJson(rawJson)
            .where((e) => !e.presentation);
        for (final example in examples) {
          final markdown = File('web/nabla/${example.file}').readAsStringSync();

          void runWithOverrides(
            String label,
            Map<String, Object?> Function(ControlValue c) pickOverride,
          ) {
            final doc = NotebookDocument()..loadFromMarkdown(markdown);
            final evaluator = NablaEvaluator(environment: doc.environment);
            for (final cell in doc.cells) {
              if (cell is MathCell) {
                final initial = evaluator.evaluate(
                  cell.source,
                  lookupResult: doc.lookupResult,
                  currentMathId: cell.id,
                );
                final overrides = <String, Object?>{};
                void collect(NablaValue v) {
                  if (v is ControlGroupValue) {
                    for (final child in v.controls) {
                      overrides.addAll(pickOverride(child));
                    }
                  } else if (v is ControlValue) {
                    overrides.addAll(pickOverride(v));
                  }
                }

                collect(initial.value);
                final res = overrides.isEmpty
                    ? initial
                    : evaluator.evaluate(
                        cell.source,
                        lookupResult: doc.lookupResult,
                        currentMathId: cell.id,
                        controlOverrides: overrides,
                      );
                cell
                  ..value = res.value
                  ..assignedSymbols = res.assignedSymbols
                  ..definedFunctions = res.definedFunctions;
                check(
                  res.value is ErrorValue,
                  because:
                      '${example.id} [$label]: ${cell.source} (${res.value})',
                ).isFalse;
                if (res.value case final PlotValue plot) {
                  final curveExprs = [
                    for (final l in plot.layers)
                      if (l is CurvePlotLayer && l.expr != null)
                        l.expr.toString(),
                  ];
                  if (curveExprs.length > 1) {
                    check(
                      curveExprs.toSet().length,
                      because:
                          '${example.id} [$label]: duplicate curve in ${cell.source} -> $curveExprs',
                    ).equals(curveExprs.length);
                  }
                  _verifyPlotClean(
                    plot,
                    '${example.id} [$label]: ${cell.source}',
                  );
                }
              } else if (cell is MarkdownCell) {
                for (final target in MarkdownParser.extractInterpolations(
                  cell.source,
                )) {
                  final interpVal = NablaEvaluator.evaluateInterpolation(
                    target,
                    doc,
                  );
                  check(
                    interpVal,
                    because: '${example.id} [$label] unresolved {{$target}}',
                  ).isNotNull();
                  check(
                    interpVal is ErrorValue || interpVal is PlotValue,
                    because:
                        '${example.id} [$label] invalid {{$target}} -> $interpVal',
                  ).isFalse;
                }
              }
            }
            // Verify JSON transport round-trip at control boundaries (catching
            // non-finite JSON values and parser round-trip regressions).
            final encoded = jsonEncode(doc.toJson());
            final restored = NotebookDocument()
              ..loadFromJson(
                (jsonDecode(encoded) as Map).cast<String, Object?>(),
              );
            check(restored.cells.length).equals(doc.cells.length);
          }

          double snapStep(SliderValue s, double target) {
            final steps = ((target - s.min) / s.step).round();
            return (s.min + steps * s.step).clamp(s.min, s.max);
          }

          runWithOverrides(
            'min',
            (c) => switch (c) {
              SliderValue(:final key, :final min) => {key: min},
              ToggleValue(:final key) => {key: false},
              SelectValue(:final key) => {key: 0},
              InputValue() => const {},
            },
          );
          runWithOverrides(
            'max',
            (c) => switch (c) {
              SliderValue(:final key, :final max) => {key: max},
              ToggleValue(:final key) => {key: true},
              SelectValue(:final key, :final options) => {
                key: options.length - 1,
              },
              InputValue() => const {},
            },
          );
          runWithOverrides(
            'mid',
            (c) => switch (c) {
              SliderValue(:final key) => {
                key: snapStep(c, 0.5 * (c.min + c.max)),
              },
              ToggleValue(:final key) => {key: true},
              SelectValue(:final key, :final options) => {
                key: options.length ~/ 2,
              },
              InputValue() => const {},
            },
          );
          runWithOverrides(
            'zero-crossing',
            (c) => switch (c) {
              SliderValue(:final key, :final min, :final max) =>
                (min <= 0 && max >= 0) ? {key: 0.0} : const {},
              ToggleValue(:final key) => {key: false},
              SelectValue(:final key, :final options) => {
                key: options.length > 1 ? 1 : 0,
              },
              InputValue() => const {},
            },
          );
          // Sweep every remaining select option index (up to 6).
          for (var optIdx = 0; optIdx < 6; optIdx++) {
            runWithOverrides(
              'select-$optIdx',
              (c) => switch (c) {
                SelectValue(:final key, :final options)
                    when optIdx < options.length =>
                  {key: optIdx},
                _ => const {},
              },
            );
          }
        }
      },
    );

    test('presentation notebooks evaluate cleanly across all controls', testOn: 'vm', () {
      final rawExamplesJson = File('web/nabla/notebooks/index.json')
          .readAsStringSync();
      final examples = NotebookExample.parseJson(rawExamplesJson);
      final presentationPaths = {
        for (final ex in examples)
          if (ex.presentation) ex.file,
      };
      const appFiles = [
        'notebooks/distributions.md',
        'notebooks/expressions.md',
      ];

      for (final relPath in appFiles) {
        check(
          presentationPaths.contains(relPath),
          because:
              '$relPath must be registered as a presentation in notebooks/index.json',
        ).isTrue;

        final mdFile = File('web/nabla/$relPath');
        check(
          mdFile.existsSync(),
          because: 'Missing prototype notebook $relPath',
        ).isTrue;
        final markdown = mdFile.readAsStringSync();

        // Determine maximum option count across all selects in the file.
        var maxOptions = 0;
        {
          final doc = NotebookDocument()..loadFromMarkdown(markdown);
          check(
            doc.frontmatter.mode,
            because: '$relPath must use mode: presentation',
          ).equals(NotebookMode.presentation);
          final mathCells = doc.cells.whereType<MathCell>().toList();
          check(
            mathCells.any((c) => c.hideCode && c.pinned),
            because: '$relPath should have a pinned hide-code control bar',
          ).isTrue;
          check(
            mathCells.any((c) => c.hideCode && c.hideOutput),
            because: '$relPath should have hidden setup cells',
          ).isTrue;
          final evaluator = NablaEvaluator(environment: doc.environment);
          for (final cell in doc.cells) {
            if (cell is! MathCell) continue;
            final res = evaluator.evaluate(
              cell.source,
              lookupResult: doc.lookupResult,
              currentMathId: cell.id,
            );
            cell
              ..value = res.value
              ..assignedSymbols = res.assignedSymbols
              ..definedFunctions = res.definedFunctions;
            if (res.value case final SelectValue sel) {
              if (sel.options.length > maxOptions) {
                maxOptions = sel.options.length;
              }
            }
          }
        }

        void verifyPass(
          String label,
          Map<String, Object?> Function(ControlValue c) pickOverride,
        ) {
          final doc = NotebookDocument()..loadFromMarkdown(markdown);
          final evaluator = NablaEvaluator(environment: doc.environment);
          for (final cell in doc.cells) {
            if (cell is MathCell) {
              final initial = evaluator.evaluate(
                cell.source,
                lookupResult: doc.lookupResult,
                currentMathId: cell.id,
              );
              final overrides = <String, Object?>{};
              void collect(NablaValue v) {
                if (v is ControlGroupValue) {
                  for (final child in v.controls) {
                    overrides.addAll(pickOverride(child));
                  }
                } else if (v is ControlValue) {
                  overrides.addAll(pickOverride(v));
                }
              }

              collect(initial.value);
              final res = overrides.isEmpty
                  ? initial
                  : evaluator.evaluate(
                      cell.source,
                      lookupResult: doc.lookupResult,
                      currentMathId: cell.id,
                      controlOverrides: overrides,
                    );
              cell
                ..value = res.value
                ..assignedSymbols = res.assignedSymbols
                ..definedFunctions = res.definedFunctions;
              check(
                res.value is ErrorValue,
                because: '$relPath [$label]: ${cell.source} (${res.value})',
              ).isFalse;
              if (res.value case final PlotValue plot) {
                _verifyPlotClean(plot, '$relPath [$label]: ${cell.source}');
              }
            } else if (cell is MarkdownCell) {
              final html = MarkdownRenderer.renderToHtml(cell.source, doc);
              check(
                html.contains('nb-math-fallback'),
                because: '$relPath [$label] MathML fallback in: ${cell.source}',
              ).isFalse;
              check(
                html.contains('nb-interp-missing'),
                because: '$relPath [$label] missing interp in: ${cell.source}',
              ).isFalse;
              check(
                RegExp(r'<mi>[a-zA-Z]+_[a-zA-Z0-9]*</mi>').hasMatch(html),
                because: '$relPath [$label] malformed subscript <mi> in: $html',
              ).isFalse;
              check(
                RegExp(
                  r'<mi>(alpha|beta|gamma|delta|epsilon|theta|lambda|mu|sigma|omega|phi|psi|tau|mathcal|iint|nabla|Delta)</mi>',
                ).hasMatch(html),
                because: '$relPath [$label] unconverted LaTeX <mi> in: $html',
              ).isFalse;
              check(
                html.contains('<mi>dx</mi>') ||
                    html.contains('<mi>dy</mi>') ||
                    html.contains('<mi>dt</mi>') ||
                    html.contains('<mi>S</mi></mfrac>') ||
                    html.contains('<mi>Δ</mi></mfrac>') ||
                    html.contains('<mi>f</mi><mi>∇</mi>') ||
                    html.contains('<mi>ln</mi><mrow><mi>f</mi>'),
                because:
                    '$relPath [$label] broken MathML operator/differential in: $html',
              ).isFalse;
              for (final target in MarkdownParser.extractInterpolations(
                cell.source,
              )) {
                final interpVal = NablaEvaluator.evaluateInterpolation(
                  target,
                  doc,
                );
                check(
                  interpVal,
                  because: '$relPath [$label] unresolved {{$target}}',
                ).isNotNull();
                check(
                  interpVal is ErrorValue || interpVal is PlotValue,
                  because:
                      '$relPath [$label] invalid {{$target}} -> $interpVal',
                ).isFalse;
              }
            }
          }
          // Verify JSON transport round-trip at control boundaries (catching
          // non-finite JSON values and parser round-trip regressions).
          final encoded = jsonEncode(doc.toJson());
          final restored = NotebookDocument()
            ..loadFromJson(
              (jsonDecode(encoded) as Map).cast<String, Object?>(),
            );
          check(restored.cells.length).equals(doc.cells.length);
        }

        verifyPass('default', (_) => const {});
        verifyPass(
          'min',
          (c) => switch (c) {
            SliderValue(:final key, :final min) => {key: min},
            ToggleValue(:final key) => {key: false},
            SelectValue(:final key) => {key: 0},
            InputValue() => const {},
          },
        );
        verifyPass(
          'max',
          (c) => switch (c) {
            SliderValue(:final key, :final max) => {key: max},
            ToggleValue(:final key) => {key: true},
            SelectValue(:final key, :final options) => {
              key: options.length - 1,
            },
            InputValue() => const {},
          },
        );
        for (var optIdx = 0; optIdx < maxOptions; optIdx++) {
          verifyPass(
            'select-$optIdx',
            (c) => switch (c) {
              SelectValue(:final key, :final options)
                  when optIdx < options.length =>
                {key: optIdx},
              _ => const {},
            },
          );
        }

        // Sweep every primary selector option (`fam` in distributions.md,
        // `preset` in expressions.md) via single `updateControl` + real JSON
        // delta round-trip through WorkerDispatcher.
        final dispatcher = WorkerDispatcher();
        final impRes = dispatcher.handle({
          'id': 1,
          'type': 'importMarkdown',
          'markdown': markdown,
        });
        check(impRes['ok']).equals(true);
        final mirror = NotebookDocument()
          ..loadFromJson(
            ((jsonDecode(jsonEncode(impRes)) as Map)['snapshot']! as Map)
                .cast<String, Object?>(),
          );
        final primaryKey = relPath.contains('distributions') ? 'fam' : 'preset';
        final expectedCount = relPath.contains('distributions') ? 30 : 27;
        String? primaryUid;
        SelectValue? primarySelect;
        for (final c in mirror.cells) {
          if (c is! MathCell) continue;
          final val = c.value;
          if (val is SelectValue && val.key == primaryKey) {
            primaryUid = c.uid;
            primarySelect = val;
            break;
          }
          if (val is ControlGroupValue) {
            for (final ctrl in val.controls) {
              if (ctrl is SelectValue && ctrl.key == primaryKey) {
                primaryUid = c.uid;
                primarySelect = ctrl;
                break;
              }
            }
          }
          if (primaryUid != null) break;
        }
        check(
          primaryUid,
          because: '$relPath missing $primaryKey selector',
        ).isNotNull();
        check(
          primarySelect!.options.length,
          because: '$relPath $primaryKey option count mismatch',
        ).equals(expectedCount);
        var reqId = 2;
        for (var optIdx = 0; optIdx < primarySelect.options.length; optIdx++) {
          final label = primarySelect.labelAt(optIdx);
          final res = dispatcher.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': primaryUid,
            'key': primaryKey,
            'value': optIdx,
            'recordUndo': false,
          });
          check(
            res['ok'],
            because: '$relPath [$primaryKey:$label]: ${res['error']}',
          ).equals(true);
          // Round-trip worker delta response through real JSON encoding.
          final decodedRes = (jsonDecode(jsonEncode(res)) as Map)
              .cast<String, Object?>();
          if (decodedRes['delta'] case final Map<Object?, Object?> deltaMap) {
            mirror.applyDelta(deltaMap.cast<String, Object?>());
          }
          for (final cell in mirror.cells) {
            if (cell is MathCell) {
              check(
                cell.value is ErrorValue,
                because:
                    '$relPath [$primaryKey:$label]: ${cell.source} -> ${cell.value}',
              ).isFalse;
              if (cell.value case final PlotValue plot) {
                _verifyPlotClean(plot, '$relPath [$primaryKey:$label]');
              }
            } else if (cell is MarkdownCell) {
              for (final entry in cell.interpolatedValues.entries) {
                check(
                  entry.value is ErrorValue || entry.value is PlotValue,
                  because:
                      '$relPath [$primaryKey:$label] invalid {{${entry.key}}} -> ${entry.value}',
                ).isFalse;
              }
            }
          }
        }

        // Verify all internal #anchor links resolve to actual heading slugs.
        final slugCounts = <String, int>{};
        final validSlugs = <String>{};
        for (final c in mirror.cells) {
          if (c is! MarkdownCell) continue;
          for (final b in MarkdownParser.parseBlocks(c.source)) {
            if (b is MdHeading) {
              validSlugs.add(
                MarkdownParser.allocateHeadingSlug(b.inlines, slugCounts),
              );
            }
          }
        }
        for (final c in mirror.cells) {
          if (c is! MarkdownCell) continue;
          for (final b in MarkdownParser.parseBlocks(c.source)) {
            if (b is MdParagraph) {
              for (final inl in b.inlines) {
                if (inl is MdLink && inl.url.startsWith('#')) {
                  final slug = inl.url.substring(1);
                  check(
                    validSlugs.contains(slug),
                    because:
                        '$relPath broken internal link #$slug (valid: $validSlugs)',
                  ).isTrue;
                }
              }
            }
          }
        }
      }
    });

    test(
      'expressions notebook preset resets all dependent controls while dom preserves custom f',
      testOn: 'vm',
      () {
        final md = File('web/nabla/notebooks/expressions.md')
            .readAsStringSync();
        final d = WorkerDispatcher();
        final imp = d.handle({
          'id': 1,
          'type': 'importMarkdown',
          'markdown': md,
        });
        check(imp['ok']).equals(true);

        String uidForControl(String key) {
          for (final c in d.document.cells) {
            if (c is! MathCell) continue;
            final v = c.value;
            if (v is ControlValue && v.key == key) return c.uid;
            if (v is ControlGroupValue && v.controls.any((x) => x.key == key)) {
              return c.uid;
            }
          }
          throw StateError('Control "$key" not found in expressions.md');
        }

        var reqId = 2;
        void setCtrl(String key, Object? value) {
          final res = d.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': uidForControl(key),
            'key': key,
            'value': value,
          });
          check(res['ok'], because: 'Failed setting $key=$value').equals(true);
        }

        // Customize f and every section control.
        setCtrl('f', 'x^5 + 1');
        setCtrl('dom', 3); // positive
        setCtrl('rel', 'x > 5');
        setCtrl('xmin', -10.0);
        setCtrl('xmax', 10.0);
        setCtrl('intA', '1');
        setCtrl('intB', '7');
        setCtrl('s0', '2');
        setCtrl('order', 7);
        setCtrl('x0', '3');

        check(d.document.environment.variables['f']?.toCanonicalText())
            .equals('1 + x ^ 5');
        check(d.document.environment.variables['dom']?.toCanonicalText())
            .equals("'positive'");
        check(d.document.environment.variables['rel']?.toCanonicalText())
            .equals('x > 5');
        check(d.document.environment.variables['xmin']?.toCanonicalText())
            .equals('-10');
        check(d.document.environment.variables['xmax']?.toCanonicalText())
            .equals('10');
        check(d.document.environment.variables['intA']?.toCanonicalText())
            .equals('1');
        check(d.document.environment.variables['intB']?.toCanonicalText())
            .equals('7');
        check(d.document.environment.variables['s0']?.toCanonicalText())
            .equals('2');
        check(d.document.environment.variables['order']?.toCanonicalText())
            .equals('7');
        check(d.document.environment.variables['x0']?.toCanonicalText())
            .equals('3');

        // Editing dom alone must NOT reset custom f or section settings.
        setCtrl('dom', 2); // real
        check(d.document.environment.variables['f']?.toCanonicalText())
            .equals('1 + x ^ 5');
        check(d.document.environment.variables['s0']?.toCanonicalText())
            .equals('2');
        check(d.document.environment.variables['x0']?.toCanonicalText())
            .equals('3');
        check(d.document.environment.variables['intA']?.toCanonicalText())
            .equals('1');

        // Selecting preset 4 ('Domain-Aware Radical √(x²)') resets all
        // dependent controls across every section to that preset's defaults.
        setCtrl('preset', 4);
        check(d.document.environment.variables['f']?.toCanonicalText())
            .equals('abs(x) + sqrt(x ^ 2)');
        check(d.document.environment.variables['dom']?.toCanonicalText())
            .equals("'positive'");
        check(d.document.environment.variables['rel']?.toCanonicalText())
            .equals("''");
        check(d.document.environment.variables['xmin']?.toCanonicalText())
            .equals('-3');
        check(d.document.environment.variables['xmax']?.toCanonicalText())
            .equals('3');
        check(d.document.environment.variables['intA']?.toCanonicalText())
            .equals('-2');
        check(d.document.environment.variables['intB']?.toCanonicalText())
            .equals('2');
        check(d.document.environment.variables['s0']?.toCanonicalText())
            .equals('0');
        check(d.document.environment.variables['order']?.toCanonicalText())
            .equals('4');
        check(d.document.environment.variables['x0']?.toCanonicalText())
            .equals('0');

        // Customize again, then switch to preset 1 ('Sophie Germain Quartic').
        setCtrl('f', 'cos(x)');
        setCtrl('dom', 8); // integer
        setCtrl('order', 6);
        setCtrl('intA', '0');
        setCtrl('x0', '5');
        setCtrl('preset', 1);
        check(d.document.environment.variables['f']?.toCanonicalText())
            .equals('4 + x ^ 4');
        check(d.document.environment.variables['dom']?.toCanonicalText())
            .equals("'unknown'");
        check(d.document.environment.variables['order']?.toCanonicalText())
            .equals('4');
        check(d.document.environment.variables['intA']?.toCanonicalText())
            .equals('-2');
        check(d.document.environment.variables['x0']?.toCanonicalText())
            .equals('0');
        for (final key in [
          'f',
          'dom',
          'rel',
          'xmin',
          'xmax',
          'intA',
          'intB',
          's0',
          'order',
          'x0',
        ]) {
          final cell = d.document.cellByUid(uidForControl(key))! as MathCell;
          check(
            cell.controlValues.containsKey(key),
            because: 'Stale override left for $key',
          ).isFalse;
        }
      },
    );

    test(
      'app notebooks support all secondary plot views across presets and multivariate families',
      testOn: 'vm',
      () {
        // Test expressions.md plotView (complex domain for 1D, heatmap & gradient for 2D)
        final exprMd = File('web/nabla/notebooks/expressions.md')
            .readAsStringSync();
        final ed = WorkerDispatcher();
        check(
          ed.handle({
            'id': 1,
            'type': 'importMarkdown',
            'markdown': exprMd,
          })['ok'],
        ).equals(true);
        String findUid(WorkerDispatcher disp, String key) {
          for (final c in disp.document.cells) {
            if (c is! MathCell) continue;
            final v = c.value;
            if (v is ControlValue && v.key == key) return c.uid;
            if (v is ControlGroupValue && v.controls.any((x) => x.key == key)) {
              return c.uid;
            }
          }
          throw StateError('Missing control $key');
        }

        final presetUid = findUid(ed, 'preset');
        final plotViewUid = findUid(ed, 'plotView');
        final presetCell = ed.document.cellByUid(presetUid)! as MathCell;
        final presetCtrl = (presetCell.value as ControlGroupValue).controls
            .whereType<SelectValue>()
            .firstWhere((c) => c.key == 'preset');
        var reqId = 2;
        for (var i = 0; i < presetCtrl.options.length; i++) {
          final label = presetCtrl.labelAt(i);
          check(
            ed.handle({
              'id': reqId++,
              'type': 'updateControl',
              'uid': presetUid,
              'key': 'preset',
              'value': i,
            })['ok'],
          ).equals(true);
          final pvCell = ed.document.cellByUid(plotViewUid)! as MathCell;
          final pvCtrl = (pvCell.value as ControlGroupValue).controls
              .whereType<SelectValue>()
              .firstWhere((c) => c.key == 'plotView');
          for (var viewIdx = 1; viewIdx < pvCtrl.options.length; viewIdx++) {
            final viewLabel = pvCtrl.labelAt(viewIdx);
            check(
              ed.handle({
                'id': reqId++,
                'type': 'updateControl',
                'uid': plotViewUid,
                'key': 'plotView',
                'value': viewIdx,
              })['ok'],
            ).equals(true);
            for (final cell in ed.document.cells.whereType<MathCell>()) {
              check(
                cell.value is ErrorValue,
                because: 'expressions [$label / $viewLabel]: ${cell.value}',
              ).isFalse;
              if (cell.value case final PlotValue plot) {
                _verifyPlotClean(plot, 'expressions [$label / $viewLabel]');
              }
            }
          }
        }

        NablaValue findInterp(NotebookDocument doc, String pattern) {
          for (final c in doc.cells.whereType<MarkdownCell>()) {
            for (final entry in c.interpolatedValues.entries) {
              if (entry.key.contains(pattern)) return entry.value;
            }
          }
          throw StateError('No interpolation matching "$pattern"');
        }

        // Verify expressions.md keeps only the assumptions setup cell hidden.
        check(
          ed.document.cells
              .whereType<MathCell>()
              .where((c) => c.hideCode && c.hideOutput)
              .length,
        ).equals(1);

        // Verify 3-variable, non-x 1D, and parametric expressions handle Plot cleanly without errors
        for (final customExpr in ['x^2 + y^2 + z^2', 'a * x^2 + 1', 'sin(t)']) {
          check(
            ed.handle({
              'id': reqId++,
              'type': 'updateControl',
              'uid': presetUid,
              'key': 'f',
              'value': customExpr,
            })['ok'],
          ).equals(true);
          for (final cell in ed.document.cells.whereType<MathCell>()) {
            check(
              cell.value is ErrorValue,
              because: 'expressions [$customExpr]: ${cell.value}',
            ).isFalse;
            if (cell.value case final PlotValue plot) {
              _verifyPlotClean(plot, 'expressions [$customExpr]');
            }
          }
          if (customExpr == 'x^2 + y^2 + z^2') {
            check(
              ed.document.cells.whereType<MathCell>().any(
                (c) =>
                    c.value is PlotValue &&
                    (c.value! as PlotValue).is3d &&
                    (c.value! as PlotValue).layers.any(
                      (l) => l is VectorFieldPlotLayer && l.is3d,
                    ),
              ),
              because: '3D scalar field should render vectorField3d gradient',
            ).isTrue;
            check(
              findInterp(
                ed.document,
                'try(gradient(f, freeVariables(f))',
              ).toCanonicalText(),
            ).equals('[2 * x, 2 * y, 2 * z]');
            check(
              findInterp(
                ed.document,
                'solveSystem(gradient(f, freeVariables(f))',
              ).toCanonicalText(),
            ).equals('[[x == 0, y == 0, z == 0]]');
          } else {
            check(
              ed.document.cells.whereType<MathCell>().any(
                (c) => c.value is PlotValue,
              ),
              because: '$customExpr should not render a bogus plot',
            ).isFalse;
          }
          for (final cell in ed.document.cells.whereType<MarkdownCell>()) {
            for (final entry in cell.interpolatedValues.entries) {
              check(
                entry.value is ErrorValue || entry.value is PlotValue,
                because:
                    'expressions [$customExpr] {{${entry.key}}} -> ${entry.value}',
              ).isFalse;
            }
          }
        }

        // Test distributions.md across all secondary plot views (Hazard, Log-Density,
        // Log-PMF, 3D Surface), symbolic forms, discrete hazard, range central interval,
        // Multivariate Student scatter, Wishart variance, and xEval reset
        final distMd = File('web/nabla/notebooks/distributions.md')
            .readAsStringSync();
        final dd = WorkerDispatcher();
        check(
          dd.handle({
            'id': 1,
            'type': 'importMarkdown',
            'markdown': distMd,
          })['ok'],
        ).equals(true);
        final famUid = findUid(dd, 'fam');
        final famCell = dd.document.cellByUid(famUid)! as MathCell;
        final famCtrl = famCell.value as SelectValue;
        reqId = 2;

        // Normal (index 0): central interval is an inline RangeValue, and Log-Density
        // view gets its own negative Y-axis instead of clipping off-screen
        check(findInterp(dd.document, 'quantile(d, (1 - pProb) / 2)'))
            .isA<RangeValue>();
        final plotViewDistUid = findUid(dd, 'plotView');
        check(
          dd.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': plotViewDistUid,
            'key': 'plotView',
            'value': 2, // Log-Density
          })['ok'],
        ).equals(true);
        final logPlot = dd.document.cells
            .whereType<MathCell>()
            .map((c) => c.value)
            .whereType<PlotValue>()
            .first;
        final logScene = buildPlotScene2D(logPlot);
        check(
          (logScene.yAxis.min ?? 0) < 0,
          because: 'Log-Density view must expose negative Y-axis range',
        ).isTrue;

        // Exponential (index 3) exposes analytic PDF, CDF, Survival, and Quantile
        check(
          dd.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': famUid,
            'key': 'fam',
            'value': 3,
          })['ok'],
        ).equals(true);
        check(findInterp(dd.document, "'DirichletDistribution', try(pdf(d"))
            .isA<ExprValue>();
        check(findInterp(dd.document, 'try(cdf(d, if(isDiscrete, k, x))'))
            .isA<ExprValue>();
        check(findInterp(dd.document, 'try(survival(d, if(isDiscrete, k, x))'))
            .isA<ExprValue>();
        check(findInterp(dd.document, 'try(quantile(d, p)')).isA<ExprValue>();

        // Degenerate (index 15, k = 0) uses discrete point-mass hazard h(0) = 1.0
        // and consistent 'Probability Mass' y-axis labels across plots
        check(
          dd.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': famUid,
            'key': 'fam',
            'value': 15,
          })['ok'],
        ).equals(true);
        check(
          findInterp(
            dd.document,
            'pdf(d, xEval) / (pdf(d, xEval) + survival(d, xEval))',
          ).toCanonicalText(),
        ).equals('1.0');
        final degPlots = dd.document.cells
            .whereType<MathCell>()
            .map((c) => c.value)
            .whereType<PlotValue>()
            .toList();
        check(degPlots.length).equals(2);
        for (final p in degPlots) {
          check(p.yLabel).equals('Probability Mass');
        }

        // Geometric (index 19, p = 0.5) has constant discrete hazard rate h(k) = p = 0.5
        check(
          dd.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': famUid,
            'key': 'fam',
            'value': 19,
          })['ok'],
        ).equals(true);
        check(
          findInterp(
            dd.document,
            'pdf(d, xEval) / (pdf(d, xEval) + survival(d, xEval))',
          ).toCanonicalText(),
        ).equals('0.5');

        // Customizing xEval then switching fam resets xEval cleanly
        final evalUid = findUid(dd, 'xEval');
        check(
          dd.handle({
            'id': reqId++,
            'type': 'updateControl',
            'uid': evalUid,
            'key': 'xEval',
            'value': '2.5',
          })['ok'],
        ).equals(true);
        check(dd.document.environment.variables['xEval']?.toCanonicalText())
            .equals('2.5');

        // Sweep every secondary plotView across all 30 distributions
        for (var i = 0; i < famCtrl.options.length; i++) {
          final label = famCtrl.labelAt(i);
          check(
            dd.handle({
              'id': reqId++,
              'type': 'updateControl',
              'uid': famUid,
              'key': 'fam',
              'value': i,
            })['ok'],
          ).equals(true);
          if (i == 26) {
            // Multivariate Student renders a 2D scatter plot of draws
            check(
              dd.document.cells.whereType<MathCell>().any(
                (c) =>
                    c.value is PlotValue &&
                    !(c.value! as PlotValue).is3d &&
                    (c.value! as PlotValue).layers.any(
                      (l) => l is ScatterPlotLayer && !l.is3d,
                    ),
              ),
              because: 'Multivariate Student should scatter-plot sample draws',
            ).isTrue;
          }
          if (i == 27) {
            // Dirichlet exposes closed-form 3-simplex symbolic PDF
            check(findInterp(dd.document, "'DirichletDistribution', try(pdf(d"))
                .isA<ExprValue>();
          }
          if (i == 29) {
            // Wishart exposes 2x2 variance matrix
            check(findInterp(dd.document, 'covariance(d), variance(d)'))
                .isA<MatrixValue>();
          }
          final pvCell = dd.document.cellByUid(plotViewDistUid)! as MathCell;
          final pvVal = pvCell.value;
          final pvCtrl = switch (pvVal) {
            SelectValue() when pvVal.key == 'plotView' => pvVal,
            ControlGroupValue(:final controls) =>
              controls
                  .whereType<SelectValue>()
                  .where((c) => c.key == 'plotView')
                  .firstOrNull,
            _ => null,
          };
          if (pvCtrl == null) continue;
          for (var viewIdx = 1; viewIdx < pvCtrl.options.length; viewIdx++) {
            final viewLabel = pvCtrl.labelAt(viewIdx);
            check(
              dd.handle({
                'id': reqId++,
                'type': 'updateControl',
                'uid': plotViewDistUid,
                'key': 'plotView',
                'value': viewIdx,
              })['ok'],
            ).equals(true);
            for (final cell in dd.document.cells.whereType<MathCell>()) {
              check(
                cell.value is ErrorValue,
                because: 'distributions [$label / $viewLabel]: ${cell.value}',
              ).isFalse;
              if (cell.value case final PlotValue plot) {
                _verifyPlotClean(plot, 'distributions [$label / $viewLabel]');
              }
            }
          }
        }
        final evalCell = dd.document.cellByUid(evalUid)! as MathCell;
        check(evalCell.controlValues.containsKey('xEval')).isFalse;
      },
    );

    test(
      'curated notebook mathematical identities simplify as advertised',
      testOn: 'vm',
      () {
        NablaValue evalFinal(String file, String symbol) {
          final md = File('web/nabla/notebooks/$file').readAsStringSync();
          final doc = NotebookDocument()..loadFromMarkdown(md);
          final evaluator = NablaEvaluator(environment: doc.environment);
          for (final cell in doc.cells) {
            if (cell is! MathCell) continue;
            final res = evaluator.evaluate(
              cell.source,
              lookupResult: doc.lookupResult,
              currentMathId: cell.id,
            );
            cell
              ..value = res.value
              ..assignedSymbols = res.assignedSymbols
              ..definedFunctions = res.definedFunctions;
          }
          return doc.environment.variables[symbol]!;
        }

        check(evalFinal('combinatorics-series.md', 'binet').toCanonicalText())
            .equals('55');
        check(
          evalFinal('fourier-series.md', 'parsevalEnergy').toCanonicalText(),
        ).equals('1');
        check(
          evalFinal('primes-modular-arithmetic.md', 'fermat').toCanonicalText(),
        ).equals('1');
        check(evalFinal('polar-geometry.md', 'cardioidArea').toCanonicalText())
            .equals('3/2 * pi');
        check(
          evalFinal('roulettes-epicycloids.md', 'quadArc').toCanonicalText(),
        ).equals('3/2');
        check(evalFinal('scalar-fields.md', 'detOrigin').toCanonicalText())
            .equals('-4');
        check(evalFinal('vector-fields.md', 'jacPolar').toCanonicalText())
            .equals('r');
        check(evalFinal('vector-fields.md', 'jacSpherical').toCanonicalText())
            .equals('sin(phi) * rho ^ 2');
        check(
          evalFinal('roulettes-epicycloids.md', 'speedSq').toCanonicalText(),
        ).equals('9 * cos(t) ^ 2 * sin(t) ^ 2');
        check(
          evalFinal('orthogonal-polynomials.md', 'chebCheck').toCanonicalText(),
        ).equals('0');
        check(
          evalFinal('combinatorics-series.md', 'nicomachus').toCanonicalText(),
        ).equals('0');
        check(
          evalFinal('optimization-landscapes.md', 'detAtMin').toCanonicalText(),
        ).equals('80');
        check(evalFinal('taylor-series.md', 'poly').toCanonicalText())
            .equals('1 - 1/2 * x ^ 2 + 1/24 * x ^ 4 - 1/720 * x ^ 6');
        check(
          evalFinal('integration-quadrature.md', 'recovered').toCanonicalText(),
        ).equals('exp(-x) * x ^ 2');
        check(evalFinal('combinatorics-series.md', 'teleSum').toCanonicalText())
            .equals('1 - 1 / (1 + N)');
      },
    );

    test('all markdown and LaTeX parsers are free of linter defects', () {
      for (final parser in MarkdownParser.allParsers) {
        final issues = linter(parser, excludedTypes: const {});
        check(because: issues.join('\n'), issues).isEmpty;
      }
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
        r'\nabla f',
        r'\nabla f = 0',
        r'\Delta A',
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
      check(MarkdownRenderer.renderToHtml(r'$\nabla f$', NotebookDocument()))
          .contains('<mi>∇</mi><mi>f</mi>');
      check(
        MarkdownRenderer.renderToHtml(r'$\nabla f = 0$', NotebookDocument()),
      ).contains('<mrow><mi>∇</mi><mi>f</mi></mrow><mo>=</mo><mn>0</mn>');
      check(MarkdownRenderer.renderToHtml(r'$\Delta A$', NotebookDocument()))
          .contains('<mi>Δ</mi><mi>A</mi>');
      check(MarkdownParser.parseMathSnippet(r'\Delta + 1')).isA<Add>();
    });

    test(
      'inline interpolation highlight styles enclose tall MathML and render dash placeholders cleanly',
      testOn: 'vm',
      () {
        final css = File('web/nabla/style.css').readAsStringSync();
        check(css).contains('.nb-interp {');
        check(css).contains('display: inline-flex;');
        check(css).contains('.nb-interp:has(mtable, mfrac');
        check(css).contains('.nb-interp-empty');

        final html = NotebookExporter.toHtml(NotebookDocument());
        check(html).contains('.nb-interp {');
        check(html).contains('display: inline-flex;');
        check(html).contains('.nb-interp:has(mtable, mfrac');
        check(html).contains('.nb-interp-empty');

        final doc = NotebookDocument();
        doc.environment.variables['emptyVal'] = const StringValue('—');
        final rendered = MarkdownRenderer.renderToHtml(
          "Dash: {{emptyVal}} and literal {{'—'}}",
          doc,
        );
        check(rendered).contains(
          '<span class="nb-interp nb-interp-empty" data-nb-interp="emptyVal">—</span>',
        );
        check(rendered).contains(
          '<span class="nb-interp nb-interp-empty" data-nb-interp="&#39;—&#39;">—</span>',
        );
        check(rendered.contains('data-nb-copy')).isFalse;
        check(rendered.contains('<math')).isFalse;
        check(rendered.contains('title=')).isFalse;
      },
    );

    test(
      'pinned cells dock flush with frosted backdrop and gradient fade in CSS',
      testOn: 'vm',
      () {
        final css = File('web/nabla/style.css').readAsStringSync();
        check(css).contains('padding: 0 24px 96px;');
        final mainRule = RegExp(r'\.main-content\.nb-main\s*\{([^}]*)\}')
            .firstMatch(css);
        check(mainRule).isNotNull();
        check(mainRule!.group(1)!.contains('scroll-padding-top')).isFalse;
        check(mainRule.group(1)!).contains('overflow-anchor: none;');
        check(css).contains(
          '.nb-cell:not(.nb-cell-pinned),\n.nb-md-prose :is(h1, h2, h3, h4, h5, h6) {\n  scroll-margin-top: calc(var(--nb-pinned-stack-height, 0px) + 12px);\n}',
        );
        check(css).contains('padding-top: 24px;');
        check(css).contains('top: var(--nb-pin-top, 0px);');
        check(css)
            .contains('.nb-cell-pinned.nb-pinned-stuck:not(.focused)::before');
        check(css).contains('backdrop-filter: blur(8px);');
        check(
          css,
        ).contains('.nb-cell-pinned.nb-pinned-stuck-tail:not(.focused)::after');
        check(css).contains('linear-gradient(');
        final pinnedRule = RegExp(
          r'\.nb-cell-pinned:not\(\.focused\)\s*\{([^}]*)\}',
        ).firstMatch(css);
        check(pinnedRule).isNotNull();
        check(pinnedRule!.group(1)!).contains('overflow-anchor: none;');
        check(pinnedRule.group(1)!.contains('border-bottom')).isFalse;
        check(pinnedRule.group(1)!.contains('margin-bottom')).isFalse;
      },
    );

    test(
      'notebook CSS references only defined tokens and styles segmented buttons with theme contrast',
      testOn: 'vm',
      () {
        final sharedCss = File('web/shared/style.css').readAsStringSync();
        final nbCss = File('web/nabla/style.css').readAsStringSync();
        final defined = {
          for (final m in RegExp(
            r'(--[a-zA-Z0-9_-]+)\s*:',
          ).allMatches('$sharedCss\n$nbCss'))
            m.group(1)!,
          // Dynamically assigned by NotebookView.syncPinnedLayout().
          '--nb-pin-top',
          '--nb-pin-z',
          '--nb-pinned-stack-height',
        };
        final used = {
          for (final m in RegExp(r'var\((--[a-zA-Z0-9_-]+)').allMatches(nbCss))
            m.group(1)!,
        };
        final missing = used.difference(defined).toList()..sort();
        check(
          missing,
          because: 'Undefined CSS custom properties in web/nabla/style.css',
        ).isEmpty;

        check(nbCss).contains(
          ".nb-ctrl-seg-btn.active,\n.nb-ctrl-seg-btn[aria-checked='true'] {\n  background: var(--accent-blue-tint);",
        );
        check(nbCss).contains('color: var(--accent-blue);');
        check(nbCss).contains('.nb-ctrl-seg-btn:focus-visible');
        check(nbCss).contains('@media (forced-colors: active)');
      },
    );

    test(
      'root homepage and standalone notebook HTML link cleanly and own manifest',
      testOn: 'vm',
      () {
        check(Directory('web/distributions').existsSync()).isFalse;
        check(Directory('web/expressions').existsSync()).isFalse;
        check(Directory('web/notebook').existsSync()).isFalse;
        check(File('web/manifest.webmanifest').existsSync()).isFalse;

        final manifestFile = File('web/nabla/manifest.webmanifest');
        check(manifestFile.existsSync()).isTrue;
        final manifest =
            jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>;
        check(manifest['name']).equals('Nabla');
        check(manifest['short_name']).equals('Nabla');
        check(manifest['start_url']).equals('./');
        check(manifest['scope']).equals('./');
        check(manifest['display']).equals('standalone');
        final icons = (manifest['icons']! as List).cast<Map<String, Object?>>();
        check(icons).isNotEmpty;
        var hasMaskable = false;
        for (final icon in icons) {
          final src = icon['src']! as String;
          final purpose = (icon['purpose'] as String? ?? 'any').trim();
          check(
            purpose.contains(' '),
            because: 'Do not combine any and maskable in a single icon entry',
          ).isFalse;
          if (purpose == 'maskable') {
            hasMaskable = true;
          }
          check(
            File('web/nabla/$src').existsSync(),
            because: 'Manifest icon web/nabla/$src must exist',
          ).isTrue;
        }
        check(hasMaskable).isTrue;

        final homeHtml = File('web/index.html').readAsStringSync();
        check(homeHtml).contains('href="nabla/"');
        check(homeHtml)
            .contains('href="nabla/?open=notebooks/distributions.md"');
        check(homeHtml).contains('href="nabla/?open=notebooks/expressions.md"');
        check(homeHtml.contains('href="notebook/"')).isFalse;
        check(homeHtml.contains('manifest.webmanifest')).isFalse;
        check(homeHtml.contains('Example Application')).isFalse;
        check(homeHtml.contains('href="distributions/"')).isFalse;
        check(homeHtml.contains('href="expressions/"')).isFalse;
        check(homeHtml.contains('apps/distributions.md')).isFalse;
        check(homeHtml.contains('apps/expressions.md')).isFalse;

        check(homeHtml).contains('<span class="app-brand">');
        check(homeHtml).contains('background-clip: text;');
        check(homeHtml).contains('class="index-row index-row-link"');
        check(homeHtml.contains('>Copy<')).isFalse;
        check(homeHtml.contains('nabla-split')).isFalse;
        check(homeHtml.contains('subsystem-row')).isFalse;
        check(homeHtml.contains('href="./"')).isFalse;
        check(homeHtml.contains('app-brand-link')).isFalse;
        check(homeHtml.contains('app-brand-current')).isFalse;

        final nbHtml = File('web/nabla/index.html').readAsStringSync();
        check(nbHtml.contains('Dart Data')).isFalse;
        check(nbHtml.contains('href="../"')).isFalse;
        check(nbHtml).contains('<title>Nabla</title>');
        check(nbHtml).contains('<span>Nabla</span>');
        check(nbHtml).contains('id="nabla-mount"');
        check(nbHtml).contains('__nablaInstallPrompt');
        check(nbHtml).contains('<span class="app-brand">');
        check(nbHtml.contains('href="./"')).isFalse;
        check(nbHtml.contains('app-brand-link')).isFalse;
        check(nbHtml.contains('app-brand-current')).isFalse;
        check(nbHtml).contains('href="manifest.webmanifest"');
        check(nbHtml).contains('href="icon.svg"');
        check(nbHtml.contains('id="nb-install-btn"')).isFalse;
        check(nbHtml).contains("'appinstalled'");
        check(nbHtml).contains('class="nb-loading-state"');
        check(nbHtml).contains('class="nb-loading-spinner"');
        check(nbHtml.contains('<progress')).isFalse;
        check(nbHtml.contains('../distributions/')).isFalse;
        check(nbHtml.contains('../expressions/')).isFalse;

        for (final docPath in ['README.md', 'example/README.md']) {
          final doc = File(docPath).readAsStringSync();
          check(
            doc,
            because: '$docPath must link to distributions presentation',
          ).contains('nabla/?open=notebooks/distributions.md');
          check(
            doc,
            because: '$docPath must link to expressions presentation',
          ).contains('nabla/?open=notebooks/expressions.md');
          check(
            doc.contains('dart-data/notebook/'),
            because: '$docPath must not link to old notebook path',
          ).isFalse;
          check(
            doc.contains('localhost:8080/notebook/'),
            because: '$docPath must not link to local old notebook path',
          ).isFalse;
          check(
            doc.contains('dart-data/distributions/'),
            because: '$docPath must not link to deleted distributions app',
          ).isFalse;
          check(
            doc.contains('dart-data/expressions/'),
            because: '$docPath must not link to deleted expressions app',
          ).isFalse;
          check(
            doc.contains('localhost:8080/distributions/'),
            because:
                '$docPath must not link to local deleted distributions app',
          ).isFalse;
          check(
            doc.contains('localhost:8080/expressions/'),
            because: '$docPath must not link to local deleted expressions app',
          ).isFalse;
        }
      },
    );

    test(
      'parses external links with balanced parens, titles, and autolinks',
      () {
        const md =
            'Read [Normal (stats)](https://en.wikipedia.org/wiki/Normal_distribution_(statistics) "Wiki") '
            'and <https://dart.dev/effective-dart> or <mailto:hi@example.com>.';
        final inlines = MarkdownParser.parseInlines(md);
        final links = inlines.whereType<MdLink>().toList();
        check(links.length).equals(3);
        check(links[0].url).equals(
          'https://en.wikipedia.org/wiki/Normal_distribution_(statistics)',
        );
        check(links[0].title).equals('Wiki');
        check(links[1].url).equals('https://dart.dev/effective-dart');
        check(links[2].url).equals('mailto:hi@example.com');
        check(MarkdownParser.plainTextOf(links[2].label))
            .equals('hi@example.com');

        final html = MarkdownRenderer.renderToHtml(md, NotebookDocument());
        check(html).contains('target="_blank"');
        check(html).contains('rel="noopener noreferrer"');
        check(html).contains('class="nb-link nb-link-external"');
        check(html).contains('title="Wiki"');
      },
    );

    test('renders internal heading and cell links without target=_blank and deduplicates slugs', () {
      final doc = NotebookDocument()
        ..insertMarkdownCell(
          '# Overview\n\nJump to [Second](#overview-1) or [Cell 1](#r[1]).',
        )
        ..insertMathCell('1 + 1')
        ..insertMarkdownCell('## Overview');

      final html1 = MarkdownRenderer.renderToHtml(
        doc.cells[0].source,
        doc,
        headingSlugCounts: MarkdownRenderer.computeHeadingSlugCountsBefore(
          doc,
          doc.cells[0].uid,
        ),
      );
      check(html1).contains('<h1 id="overview">Overview</h1>');
      check(html1).contains('class="nb-link nb-link-internal"');
      check(html1).contains('data-nb-anchor="overview-1"');
      check(html1).contains('data-nb-anchor="r[1]"');
      check(html1.contains('target="_blank"')).isFalse;

      final html3 = MarkdownRenderer.renderToHtml(
        doc.cells[2].source,
        doc,
        headingSlugCounts: MarkdownRenderer.computeHeadingSlugCountsBefore(
          doc,
          doc.cells[2].uid,
        ),
      );
      check(html3).contains('<h2 id="overview-1">Overview</h2>');

      final exportedHtml = NotebookExporter.toHtml(doc);
      check(exportedHtml).contains('<h1 id="overview">Overview</h1>');
      check(exportedHtml).contains('<section id="r1" class="cell-math">');
      check(exportedHtml).contains('<h2 id="overview-1">Overview</h2>');

      final exportedLatex = NotebookExporter.toLatex(doc);
      check(exportedLatex).contains(r'\section{Overview}\label{overview}');
      check(exportedLatex).contains(r'\label{r1}');
      check(exportedLatex).contains(r'\subsection{Overview}\label{overview-1}');
      check(exportedLatex).contains(r'\hyperref[overview-1]{Second}');
      check(exportedLatex).contains(r'\hyperref[r1]{Cell 1}');
    });

    test('sanitizes unsafe link schemes and preserves safe links', () {
      check(MarkdownParser.sanitizeLinkUrl('javascript:alert(1)')).isNull;
      check(MarkdownParser.sanitizeLinkUrl('  JaVaScRiPt:void(0)')).isNull;
      check(MarkdownParser.sanitizeLinkUrl('data:text/html,<b>x</b>')).isNull;
      check(MarkdownParser.sanitizeLinkUrl('vbscript:msgbox(1)')).isNull;
      check(MarkdownParser.sanitizeLinkUrl('//evil.example/a')).isNull;
      check(MarkdownParser.sanitizeLinkUrl('#')).isNull;
      check(MarkdownParser.sanitizeLinkUrl('')).isNull;

      check(MarkdownParser.sanitizeLinkUrl('#my-section'))
          .equals((href: '#my-section', isInternal: true));
      check(MarkdownParser.sanitizeLinkUrl('https://example.com'))
          .equals((href: 'https://example.com', isInternal: false));
      check(MarkdownParser.sanitizeLinkUrl('./docs/guide.md'))
          .equals((href: './docs/guide.md', isInternal: false));

      final html = MarkdownRenderer.renderToHtml(
        'Click [bad](javascript:alert(1)) safely.',
        NotebookDocument(),
      );
      check(html).contains('<span class="nb-link-invalid">bad</span>');
      check(html.contains('javascript:')).isFalse;
    });

    test('handles nested parentheses in URLs, Unicode heading slugs, and safe LaTeX hyperref targets', () {
      const md = 'See [Nested](https://example.com/a(b(c)) "Deep").';
      final links = MarkdownParser.parseInlines(md)
          .whereType<MdLink>()
          .toList();
      check(links.length).equals(1);
      check(links.first.url).equals('https://example.com/a(b(c))');
      check(links.first.title).equals('Deep');

      check(MarkdownParser.slugifyHeading('α & β')).equals('α-β');
      check(MarkdownParser.slugifyHeading('Überprüfung')).equals('überprüfung');

      final doc = NotebookDocument()
        ..insertMarkdownCell(
          '## My Section\n\nJump to [encoded](#My%20Section) and [brackets](#foo]bar).',
        );
      final latex = NotebookExporter.toLatex(doc);
      check(latex).contains(r'\subsection{My Section}\label{my-section}');
      check(latex).contains(r'\hyperref[my-section]{encoded}');
      check(latex).contains(r'\hyperref[foobar]{brackets}');
    });

    test('supports balanced brackets inside Markdown link labels and highlights them', () {
      const md =
          'Compare [the calculation in r[1]](#r[1]), [**bold** r[2]](#r2), and [x] with [Dart](https://dart.dev).';
      final links = MarkdownParser.parseInlines(md)
          .whereType<MdLink>()
          .toList();
      check(links.length).equals(3);
      check(MarkdownParser.plainTextOf(links[0].label))
          .equals('the calculation in r[1]');
      check(links[0].url).equals('#r[1]');
      check(MarkdownParser.plainTextOf(links[1].label)).equals('bold r[2]');
      check(links[1].url).equals('#r2');
      check(MarkdownParser.plainTextOf(links[2].label)).equals('Dart');
      check(links[2].url).equals('https://dart.dev');

      final html = MarkdownRenderer.renderToHtml(md, NotebookDocument());
      check(html).contains(
        '<a href="#r[1]" class="nb-link nb-link-internal" data-nb-anchor="r[1]">the calculation in r[1]</a>',
      );
      check(html).contains(
        '<a href="https://dart.dev" target="_blank" rel="noopener noreferrer" class="nb-link nb-link-external">Dart</a>',
      );

      final highlighted = SyntaxHighlighter.highlightMarkdownHtml(
        'Compare [the calculation in r[1]](#r[1]).',
      );
      check(highlighted).contains(
        '<span class="tok-command">[the calculation in r[1]]</span><span class="tok-string">(#r[1])</span>',
      );
    });

    test('renders blockquote headings, generic code blocks, strikethrough, precomputed errors, and math fallback', () {
      final doc = NotebookDocument();
      final c1 = doc.insertMarkdownCell('> # Quoted Heading');
      final c2 = doc.insertMarkdownCell('# Quoted Heading');
      final slugs = MarkdownRenderer.computeHeadingSlugCountsBefore(
        doc,
        c2.uid,
      );
      check(slugs['quoted-heading']).equals(1);

      final html = MarkdownRenderer.renderToHtml(
        '```dart\nfinal x = 1;\n```\n\n~~removed~~ and \$1 + +\$\n\n{{bad}}',
        doc,
        precomputed: {'bad': const ErrorValue('broken')},
      );
      check(c1.source).contains('Quoted Heading');
      check(html).contains('<pre class="nb-md-code"><code>final x = 1;');
      check(html).contains('<del>removed</del>');
      check(html).contains('<code class="nb-math-fallback">1 + +</code>');
      check(html).contains('title="broken"');
      check(html).contains('{{bad}}');

      // Multi-line paragraph, heading with inline math & interpolation, LaTeX
      // normalization (\displaystyle, \{ \}, \mathrm, \ , relational <=/>=/!=)
      final blocks = MarkdownParser.parseBlocks(
        '# Heading \$x^2\$ {{a}}\n\n'
        'Line one\nLine two\n1. ordered item\n\n'
        '\$\$\\displaystyle \\mathrm{sin}\\, x \\{a + b\\} <= 1\$\$\n\n'
        '\$\$\\text{f} != 0\$\$\n',
      );
      check(blocks.length).isGreaterOrEqual(4);
      final plain = MarkdownParser.plainTextOf(
        (blocks.first as MdHeading).inlines,
      );
      check(plain).contains('x^2');
      check(plain).contains('a');
      final latexHtml = MarkdownRenderer.renderToHtml(
        '\$\$\\displaystyle \\mathrm{x}\\; + \\{1 + 2\\} <= 5\$\$\n\n'
        '\$\$\\text{a}\\ b >= 0\$\$\n\n'
        '\$\$\\sin x != 1\$\$\n\n'
        '\$\$\\frac{d}{dx} x^2\$\$',
        doc,
      );
      check(latexHtml).contains('<math');
    });

    test(
      'notebook header omits standalone Presentation mode toggle button',
      testOn: 'vm',
      () {
        final html = File('web/nabla/index.html').readAsStringSync();
        check(html.contains('nb-mode-toggle')).isFalse;
      },
    );

    test('handles empty, whitespace-only, and CRLF documents cleanly', () {
      check(MarkdownParser.parseBlocks('')).isEmpty;
      check(MarkdownParser.parseBlocks('   \n\t\n  ')).isEmpty;
      check(MarkdownParser.parseInlines('')).isEmpty;

      final blocks = MarkdownParser.parseBlocks(
        '# Title\r\n\r\nLine 1\r\nLine 2\r\n',
      );
      check(blocks.length).equals(2);
      check((blocks[0] as MdHeading).level).equals(1);
      check(MarkdownParser.plainTextOf((blocks[1] as MdParagraph).inlines))
          .equals('Line 1 Line 2');
    });

    test(
      'terminates display math blocks before immediately following blocks',
      () {
        final single = MarkdownParser.parseBlocks('\$\$x^2 + 1\$\$\nNext line');
        check(single.length).equals(2);
        check((single[0] as MdDisplayMath).exprText).equals('x^2 + 1');
        check(MarkdownParser.plainTextOf((single[1] as MdParagraph).inlines))
            .equals('Next line');

        final multi = MarkdownParser.parseBlocks(
          '\$\$\nx^2 + 1\n\$\$\nNext line',
        );
        check(multi.length).equals(2);
        check((multi[0] as MdDisplayMath).exprText).equals('x^2 + 1');
        check(MarkdownParser.plainTextOf((multi[1] as MdParagraph).inlines))
            .equals('Next line');

        final inlineEdges = MarkdownParser.parseBlocks(
          '\$\$ a +\nb \$\$\nAfter',
        );
        check(inlineEdges.length).equals(2);
        check((inlineEdges[0] as MdDisplayMath).exprText).equals('a +\nb');
        check(
          MarkdownParser.plainTextOf((inlineEdges[1] as MdParagraph).inlines),
        ).equals('After');

        final unclosed = MarkdownParser.parseBlocks('\$\$\nx + 1');
        check(unclosed.length).equals(1);
        check((unclosed[0] as MdDisplayMath).exprText).equals('x + 1');
      },
    );

    test(
      'handles fenced code block edge cases including unclosed EOF blocks',
      () {
        final blocks = MarkdownParser.parseBlocks(
          '```dart\na\n\nb\n  ```\nAfter fence',
        );
        check(blocks.length).equals(2);
        final code = blocks[0] as MdCodeBlock;
        check(code.language).equals('dart');
        check(code.code).equals('a\n\nb');
        check(MarkdownParser.plainTextOf((blocks[1] as MdParagraph).inlines))
            .equals('After fence');

        final empty = MarkdownParser.parseBlocks('```\n```');
        check((empty.single as MdCodeBlock).code).equals('');

        final unclosed = MarkdownParser.parseBlocks('```math\nx + 1\ny + 2');
        check((unclosed.single as MdCodeBlock).language).equals('math');
        check((unclosed.single as MdCodeBlock).code).equals('x + 1\ny + 2');

        final fenceOnly = MarkdownParser.parseBlocks('```dart');
        check((fenceOnly.single as MdCodeBlock).language).equals('dart');
        check((fenceOnly.single as MdCodeBlock).code).equals('');
      },
    );

    test('parses outer-pipe-free tables, alignment colons, empty bodies, and non-tables', () {
      final compact = MarkdownParser.parseBlocks(
        'A | B\n---|---\n1 | 2\nAfter',
      );
      check(compact.length).equals(2);
      final table = compact[0] as MdTable;
      check(table.headers.length).equals(2);
      check(table.rows.length).equals(1);
      check(MarkdownParser.plainTextOf((compact[1] as MdParagraph).inlines))
          .equals('After');

      final emptyBody = MarkdownParser.parseBlocks(
        '| L | C | R |\n| :--- | :---: | ---: |',
      );
      final aligned = emptyBody.single as MdTable;
      check(aligned.headers.length).equals(3);
      check(aligned.rows).isEmpty;

      final colonOnly = MarkdownParser.parseBlocks(
        '| A | B |\n| : | : |\n| 1 | 2 |',
      );
      check(colonOnly.single).isA<MdTable>();

      final notATable = MarkdownParser.parseBlocks(
        '| A | B |\n| | |\n| 1 | 2 |',
      );
      check(notATable.whereType<MdTable>()).isEmpty;
    });

    test('parses nested blockquotes, lists with custom start, and horizontal rules', () {
      final blocks = MarkdownParser.parseBlocks(
        '> p1\n>\n> > nested\n\n***\n\n___\n\n---\n\n3. third\n4. fourth\n\n# ',
      );
      final quote = blocks[0] as MdBlockquote;
      check(quote.blocks.length).equals(2);
      check(quote.blocks[0]).isA<MdParagraph>();
      check((quote.blocks[1] as MdBlockquote).blocks.single).isA<MdParagraph>();

      check(blocks.whereType<MdHorizontalRule>().length).equals(3);

      final ordered = blocks.whereType<MdOrderedList>().single;
      check(ordered.start).equals(3);
      check(ordered.items.length).equals(2);

      // Bare `# ` without heading text falls back to a paragraph.
      check(blocks.last).isA<MdParagraph>();
    });

    test('extractInterpolations ignores code blocks/spans and visits nested inlines', () {
      const md = '''
`{{in_code_span}}` and **{{a}}** and [{{b}}](#sec) and {{   }}.

```math
{{in_code_block}}
```

> - {{c}}

| {{d}} |
|---|
| {{if(flag, 'literal', r[3])}} |
''';
      final interps = MarkdownParser.extractInterpolations(md);
      check(interps)
          .unorderedEquals({'a', 'b', 'c', 'd', "if(flag, 'literal', r[3])"});

      final refs = MarkdownParser.extractReferences(md);
      check(refs.results).unorderedEquals({3});
      check(refs.symbols).contains('a');
      check(refs.symbols).contains('flag');
      check(refs.symbols.contains('literal')).isFalse;
      check(refs.symbols.contains('in_code_span')).isFalse;
      check(refs.symbols.contains('in_code_block')).isFalse;
    });

    test('parses extended LaTeX boundary cases cleanly', () {
      // Reversed subscript/superscript order on integral and sum.
      final revInt = MarkdownParser.parseMathSnippet(r'\int^1_0 x^2 \, dx');
      check(revInt).isA<Integral>();
      final revSum = MarkdownParser.parseMathSnippet(r'\sum^n_{k=1} k');
      check(revSum).isA<Sum>();

      // Implicit unit integrand.
      final unitInt = MarkdownParser.parseMathSnippet(r'\int dx');
      check(unitInt).equals(Integral(IntegerNumber.one, 'x'));

      // Limit directions (fromBelow, fromAbove, both).
      final limLeft = MarkdownParser.parseMathSnippet(r'\lim_{x \to 0^-} f(x)');
      check((limLeft! as Limit).direction).equals(LimitDirection.fromBelow);
      final limRight = MarkdownParser.parseMathSnippet(
        r'\lim_{x \rightarrow 0^{+}} f(x)',
      );
      check((limRight! as Limit).direction).equals(LimitDirection.fromAbove);

      // Leibniz derivative with \mathrm{d}.
      check(
        MarkdownParser.parseMathSnippet(
          r'\frac{\mathrm{d}^2 f}{\mathrm{d}x^2}',
        ),
      ).equals(Derivative(const Variable('f'), 'x', order: 2));

      // Cases with \text{for } and else branch.
      final cases = MarkdownParser.parseMathSnippet(
        r'\begin{cases} 1 & \text{for } x > 0 \\ 0 & \text{else} \end{cases}',
      );
      check(cases).isA<Piecewise>();

      // Factorial before `=` and dfrac/tfrac/nth-root.
      check(MarkdownParser.parseMathSnippet(r'n! = 120')).isA<Relational>();
      check(MarkdownParser.parseMathSnippet(r'\dfrac{a}{b} + \tfrac{1}{2}'))
          .isNotNull();
      check(MarkdownParser.parseMathSnippet(r'\sqrt[3]{x + 1}')).isNotNull();

      // Empty or malformed LaTeX snippets fail cleanly with null.
      check(MarkdownParser.parseMathSnippet('')).isNull;
      check(MarkdownParser.parseMathSnippet('   ')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\begin{cases}\end{cases}'))
          .isNull;
      check(MarkdownParser.parseMathSnippet(r'f(x) = \begin{cases}\end{cases}'))
          .isNull;
      check(MarkdownParser.parseMathSnippet(r'\int_0 x \, dx')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\sum_k x')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\frac{a}')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\sqrt{x')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\sqrt')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\sum_{k=1}^n')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\lim_{x \to 0}')).isNull;
      check(MarkdownParser.parseMathSnippet(r'-\lim_{x \to 0}')).isNull;
      check(MarkdownParser.parseMathSnippet(r'1 + \sum_k x')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\frac{\int_0^1 odd}{2}')).isNull;
    });

    test('handles overflowing integer literals safely without throwing', () {
      const huge = '99999999999999999999999999999999';
      final hugeListBlocks = MarkdownParser.parseBlocks('$huge. hello');
      check(hugeListBlocks.single).isA<MdParagraph>();

      final maxSafeBlocks = MarkdownParser.parseBlocks(
        '9007199254740991. safe\n',
      );
      check((maxSafeBlocks.single as MdOrderedList).start)
          .equals(9007199254740991);
      final aboveSafeBlocks = MarkdownParser.parseBlocks(
        '9007199254740992. overflow\n',
      );
      check(aboveSafeBlocks.single).isA<MdParagraph>();

      final hugeInterp =
          MarkdownParser.parseInlines('{{r[$huge]}}').single as MdInterpolation;
      check(hugeInterp.resultId).isNull;
      check(hugeInterp.symbol).equals('r[$huge]');

      check(MarkdownParser.normalizeAnchorTarget('#r[$huge]'))
          .equals('r[$huge]');
      check(
        MarkdownParser.parseMathSnippet(
          r'\frac{d^{'
          '$huge'
          r'} f}{dx^{'
          '$huge'
          r'}}',
        ),
      ).isNotNull();
    });

    test(
      'handles empty display math and adjacent CRLF/LF block boundaries',
      () {
        final emptyMath = MarkdownParser.parseBlocks(
          '\$\$\$\$\n# Heading\nParagraph',
        );
        check(emptyMath.length).equals(3);
        check((emptyMath[0] as MdDisplayMath).exprText).equals('');
        check((emptyMath[1] as MdHeading).level).equals(1);
        check(MarkdownParser.plainTextOf((emptyMath[2] as MdParagraph).inlines))
            .equals('Paragraph');

        final mixed = MarkdownParser.parseBlocks(
          'Intro\r\n'
          '| A | B |\r\n'
          '|---|---|\r\n'
          '| 1 | 2 |\n'
          '\$\$x^2\$\$\r\n'
          '- bullet\n'
          '> quote\r\n'
          '```math\r\nx + 1\r\n```\n'
          '---',
        );
        check(mixed.map((b) => b.runtimeType).toList()).deepEquals([
          MdParagraph,
          MdTable,
          MdDisplayMath,
          MdUnorderedList,
          MdBlockquote,
          MdCodeBlock,
          MdHorizontalRule,
        ]);
      },
    );

    test('handles nested LaTeX binders, cases, differentials, and escaped braces', () {
      // Do not split trailing identifiers ending in d<letter> as differentials.
      check(MarkdownParser.parseMathSnippet(r'\int_0^1 odd')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\int_0^1 idx')).isNull;
      check(MarkdownParser.parseMathSnippet(r'\int_0^1 \frac{dx}{x}')).isNull;

      // Support \qquad and escaped-space differentials and relational integrands.
      check(MarkdownParser.parseMathSnippet(r'\int_0^1 x \qquad dx'))
          .isA<Integral>();
      check(MarkdownParser.parseMathSnippet(r'\int_0^1 x \ dx'))
          .isA<Integral>();
      final relInt = MarkdownParser.parseMathSnippet(r'\int_0^1 x < 1 \, dx');
      check(relInt).isA<Integral>();
      check((relInt! as Integral).integrand).isA<Relational>();

      // Nested cases environments and nested braces inside \text conditions.
      final nestedCases = MarkdownParser.parseMathSnippet(
        r'\begin{cases} 1 & x > 0 \\ '
        r'\begin{cases} 2 & y > 0 \\ 3 & \text{else} \end{cases} & x \le 0 '
        r'\end{cases}',
      );
      check(nestedCases).isA<Piecewise>();
      final outerBranches = (nestedCases! as Piecewise).branches;
      check(outerBranches.length).equals(2);
      check(outerBranches[1].expr).isA<Piecewise>();

      final nestedBraceCond = MarkdownParser.parseMathSnippet(
        r'\begin{cases} 1 & \text{if {x} > 0} \\ 0 & \text{else} \end{cases}',
      );
      check(nestedBraceCond).isA<Piecewise>();

      // Embedded binders inside \frac and \sqrt, plus escaped braces in \frac.
      final fracInt = MarkdownParser.parseMathSnippet(
        r'\frac{\int_0^1 x \, dx}{2}',
      );
      check(fracInt).isNotNull();
      check(fracInt!.anyNode((n) => n is Integral)).isTrue;

      final sqrtInt = MarkdownParser.parseMathSnippet(
        r'\sqrt{\int_0^1 f(x) \, dx}',
      );
      check(sqrtInt).isNotNull();
      check(sqrtInt!.anyNode((n) => n is Integral)).isTrue;

      check(MarkdownParser.parseMathSnippet(r'\frac{\{a + b\}}{2}'))
          .isNotNull();

      // Additive binder combinations preserve left-to-right subtraction sign.
      final addedSums = MarkdownParser.parseMathSnippet(
        r'\sum_{k=1}^n a_k + \sum_{k=1}^n b_k',
      );
      check(addedSums).isA<Add>();

      final threeSums = MarkdownParser.parseMathSnippet(
        r'\sum_{k=1}^n a_k - \sum_{k=1}^n b_k + \sum_{k=1}^n c_k',
      );
      check(threeSums).equals(
        Sum(
              const Variable('a_k'),
              'k',
              IntegerNumber.one,
              const Variable('n'),
            ) -
            Sum(
              const Variable('b_k'),
              'k',
              IntegerNumber.one,
              const Variable('n'),
            ) +
            Sum(
              const Variable('c_k'),
              'k',
              IntegerNumber.one,
              const Variable('n'),
            ),
      );

      final constPlusSum = MarkdownParser.parseMathSnippet(
        r'1 + \sum_{k=1}^n k',
      );
      check(constPlusSum).isA<Add>();

      final negSum = MarkdownParser.parseMathSnippet(r'-\sum_{k=1}^n k');
      check(negSum).equals(
        -Sum(const Variable('k'), 'k', IntegerNumber.one, const Variable('n')),
      );

      final sumEq = MarkdownParser.parseMathSnippet(
        r'\sum_{k=1}^n a_k + \sum_{k=1}^n b_k = \sum_{k=1}^n (a_k + b_k)',
      );
      check(sumEq).isA<Relational>();
    });
  });
}
