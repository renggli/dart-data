import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

import '../../../web/notebook/src/engine/evaluator.dart';
import '../../../web/notebook/src/model/environment.dart';
import '../../../web/notebook/src/model/export.dart';
import '../../../web/notebook/src/model/notebook.dart';
import '../../../web/notebook/src/model/plot_svg.dart';
import '../../../web/notebook/src/model/serialization.dart';
import '../../../web/notebook/src/model/value.dart';
import '../../../web/shared/graph/model/dataset_2d.dart';

void main() {
  group('NotebookDocument', () {
    test('inserts, moves, converts, and deletes cells with tombstones', () {
      final doc = NotebookDocument();
      final m1 = doc.insertMathCell('a := 5');
      m1
        ..value = ExprValue(IntegerNumber.of(5))
        ..assignedSymbols = {'a'};
      final md = doc.insertMarkdownCell('Result is {{r[1]}} and {{a}}.');
      final m2 = doc.insertMathCell('r[1] + a');
      m2
        ..referencedResults = {1}
        ..referencedSymbols = {'a'};

      check(doc.cells.length).equals(3);
      check(md.referencedResults).contains(1);
      check(md.referencedSymbols).contains('a');

      // Delete m1 -> tombstone preserved for r[1], dependents marked stale
      doc.deleteCell(m1.uid);
      check(doc.lookupResult(1)).equals(ExprValue(IntegerNumber.of(5)));
      check(m2.stale).isTrue;
      check(md.stale).isTrue;

      // Convert markdown to math
      final converted = doc.convertCellType(md.uid);
      check(converted).isA<MathCell>();
    });

    test(
      'deleteCell marks downstream dependents stale for all assigned symbols',
      () {
        final doc = NotebookDocument();
        final multi = doc.insertMathCell('a := 1; b := 2');
        multi
          ..value = ExprValue(IntegerNumber.of(2))
          ..assignedSymbols = {'a', 'b'};
        final usesB = doc.insertMathCell('b + 10')..referencedSymbols = {'b'};
        final mdUsesB = doc.insertMarkdownCell('b = {{b}}');
        final unrelated = doc.insertMathCell('c + 1')
          ..referencedSymbols = {'c'};

        doc.deleteCell(multi.uid);
        check(usesB.stale).isTrue;
        check(mdUsesB.stale).isTrue;
        check(unrelated.stale).isFalse;
      },
    );

    test('exports and imports portable Markdown and JSON snapshots', () {
      final doc = NotebookDocument();
      doc.insertMarkdownCell('# Title\n\nSome prose.');
      doc.insertMathCell('x^2 + 1');

      final mdText = doc.toMarkdown();
      check(mdText).contains('# Title');
      check(mdText).contains('```math\nx^2 + 1\n```');

      final doc2 = NotebookDocument()..loadFromMarkdown(mdText);
      check(doc2.cells.length).equals(2);
      check(doc2.cells[0]).isA<MarkdownCell>();
      check(doc2.cells[1]).isA<MathCell>();

      final doc3 = NotebookDocument()..loadFromJson(doc.toJson());
      check(doc3.cells.length).equals(2);
    });

    test('splits headings to the top of adjacent markdown cells', () {
      const md = '''
# Document Title

Intro paragraph.

## First Section

```python
# comment inside code fence
x = 1
```

Trailing prose.

## Second Section

Follow-up prose.

```math
1 + 1
```
''';
      final doc = NotebookDocument()..loadFromMarkdown(md);
      check(doc.cells.length).equals(4);
      check(doc.cells[0]).isA<MarkdownCell>();
      check(doc.cells[0].source)
        ..startsWith('# Document Title')
        ..contains('Intro paragraph.');
      check(doc.cells[1]).isA<MarkdownCell>();
      check(doc.cells[1].source)
        ..startsWith('## First Section')
        ..contains('# comment inside code fence')
        ..contains('Trailing prose.');
      check(doc.cells[2]).isA<MarkdownCell>();
      check(doc.cells[2].source)
        ..startsWith('## Second Section')
        ..contains('Follow-up prose.');
      check(doc.cells[3]).isA<MathCell>();
      check(doc.cells[3].source).equals('1 + 1');

      final reloaded = NotebookDocument()..loadFromMarkdown(doc.toMarkdown());
      check(reloaded.cells.length).equals(4);
      check(reloaded.cells[2].source).equals(doc.cells[2].source);
    });

    test(
      'serialization preserves factored integer and rational AST structure',
      () {
        for (final raw in ['12', '-12', '360', '12/25']) {
          final factored = Expr.parse(raw).factor();
          final roundTripped =
              valueFromJson(valueToJson(ExprValue(factored))) as ExprValue;
          check(roundTripped.expr.toMathMl()).equals(factored.toMathMl());
          check(roundTripped.expr.toLatex()).equals(factored.toLatex());
        }
      },
    );
  });

  group('NotebookExporter', () {
    test('exports standalone HTML and LaTeX documents', () {
      final doc = NotebookDocument();
      doc.insertMarkdownCell(
        '# Analysis\n\nConsider \$x^2 + 1\$, result {{r[1]}}.',
      );
      final m1 = doc.insertMathCell('x^2 + 1')
        ..value = ExprValue(Expr.parse('x^2 + 1'));
      final m2 = doc.insertMathCell('[[1, 2], [3, 4]]')
        ..value = MatrixValue(
          Matrix<Expr>.fromRows([
            [IntegerNumber.one, IntegerNumber.two],
            [IntegerNumber.of(3), IntegerNumber.of(4)],
          ], type: exprDataType),
        );
      doc.insertMathCell('df').value = TableValue(
        DataFrame.fromColumns({
          'k': ['a', 'b'],
          'v': [1, 2],
        }),
      );
      check(m1.id).equals(1);
      check(m2.id).equals(2);

      final html = NotebookExporter.toHtml(doc, title: 'My Report');
      check(html).contains('<!DOCTYPE html>');
      check(html).contains('<title>My Report</title>');
      check(html).contains('<h1 id="analysis">Analysis</h1>');
      check(html).contains('<math');
      check(html).contains('<table>');
      check(html).contains('<td>a</td>');

      final tex = NotebookExporter.toLatex(doc, title: 'My Report');
      check(tex).contains(r'\documentclass{article}');
      check(tex).contains(r'\title{My Report}');
      check(tex).contains(r'\section{Analysis}');
      check(tex).contains(r'\[');
      check(tex).contains(r'\begin{array}');
      check(tex).contains(r'\end{document}');
    });

    test('exports 2D, field, and 3D plots as inline SVG in HTML', () {
      final eval = NotebookEvaluator();
      final doc = NotebookDocument();

      final cases = <String>[
        "plot([sin(x), cos(x)], x, x: -pi..pi, title: 'Trig')",
        'parametric(cos(t), sin(t), t, t: 0..2*pi)',
        'scatter([1, 2, 3, 4], [1, 4, 9, 16])',
        'histogram([1, 1, 2, 2, 2, 3, 4], bins: 4)',
        'vectorfield(-y, x, x, y, x: -2..2, y: -2..2, grid: 6)',
        'heatmap(x^2 - y^2, x, y, x: -2..2, y: -2..2, grid: 16)',
        'plotcomplex(z^2 - 1, z, re: -2..2, im: -2..2)',
        'ode(-y, y, t, y0: 1, t: 0..2)',
        'plot3d(x^2 + y^2, x, y, x: -2..2, y: -2..2, grid: 12)',
        'vectorfield3d(-y, x, z, x, y, z, x: -1..1, y: -1..1, z: -1..1, grid: 3)',
      ];

      for (final src in cases) {
        final plot = eval.evaluate(src).value as PlotValue;
        final svg = renderPlotToSvg(plot);
        check(
          svg,
          because: src,
        ).startsWith('<svg xmlns="http://www.w3.org/2000/svg"');
        check(svg, because: src).contains('</svg>');
        doc.insertMathCell(src).value = plot;
      }

      final html = NotebookExporter.toHtml(doc, title: 'Plots');
      check(html).contains('<figure class="output-plot"><svg');
      check(html).contains('Trig');
      check(html).contains('<path d="M');
      check(html).contains('<circle cx=');
      check(html).contains('<polygon points=');
      check(html.contains('Plot: <code>')).isFalse;

      // Duplicate plots must receive distinct deterministic clipPath IDs.
      final dupDoc = NotebookDocument();
      final p = eval.evaluate('plot(sin(x), x, x: 0..pi)').value as PlotValue;
      dupDoc.insertMathCell('plot(sin(x), x, x: 0..pi)').value = p;
      dupDoc.insertMathCell('plot(sin(x), x, x: 0..pi)').value = p;
      final dupHtml = NotebookExporter.toHtml(dupDoc, title: 'Dup');
      final clipIds = RegExp(r'clipPath id="([^"]+)"')
          .allMatches(dupHtml)
          .map((m) => m.group(1)!)
          .toList();
      check(clipIds.length).equals(2);
      check(clipIds.toSet().length).equals(2);
    });

    test('round-trips DistributionValue through JSON serialization', () {
      final eval = NotebookEvaluator();
      final samples = [
        eval.evaluate('NormalDistribution(mu, sigma)').value,
        eval.evaluate('BinomialDistribution(10, 0.3)').value,
        eval
            .evaluate(
              'MultivariateNormalDistribution([0, 1], [[1, 0.5], [0.5, 2]])',
            )
            .value,
        eval.evaluate('RademacherDistribution()').value,
      ];
      for (final val in samples) {
        check(val).isA<DistributionValue>();
        final decoded = valueFromJson(valueToJson(val));
        check(decoded).equals(val);
        check(decoded.toMathMl()).contains('<math');
        check(decoded.toLatex()).contains(r'\operatorname{');
      }
    });

    test('uses numeric fast-path serialization and deduplicates varRefs', () {
      final realVec = VectorValue(
        Vector<Expr>.fromList([
          for (var i = 0; i < 50; i++) RealNumber.fromDouble(i * 0.5),
        ], type: exprDataType),
      );
      final realJson = valueToJson(realVec);
      check(realJson.containsKey('reals')).isTrue;
      check(valueFromJson(realJson)).equals(realVec);

      final intVec = VectorValue(
        Vector<Expr>.fromList([
          for (var i = 0; i < 10; i++) IntegerNumber.of(i),
        ], type: exprDataType),
      );
      final intJson = valueToJson(intVec);
      check(intJson.containsKey('ints')).isTrue;
      check(valueFromJson(intJson)).equals(intVec);

      final realMat = MatrixValue(
        Matrix<Expr>.fromRows([
          [RealNumber.fromDouble(1.0), RealNumber.fromDouble(2.5)],
          [RealNumber.fromDouble(-3.0), RealNumber.fromDouble(4.0)],
        ], type: exprDataType),
      );
      final matJson = valueToJson(realMat);
      check(matJson.containsKey('realRows')).isTrue;
      check(valueFromJson(matJson)).equals(realMat);

      // Scalar exact vs real distinction survives JSON round-trip
      final intScalar = ExprValue(IntegerNumber.of(1));
      final realScalar = ExprValue(RealNumber.fromDouble(1.0));
      final fracScalar = ExprValue(
        RationalNumber.of(BigInt.from(3), BigInt.from(7)),
      );
      check(valueFromJson(valueToJson(intScalar))).equals(intScalar);
      check(valueFromJson(valueToJson(realScalar))).equals(realScalar);
      check(valueFromJson(valueToJson(fracScalar))).equals(fracScalar);

      // NotebookDocument deduplicates cell values shared with env.variables
      final doc = NotebookDocument();
      final cell = doc.insertMathCell('v := [1.0, 2.0]')
        ..value = realVec
        ..assignedSymbols = {'v'};
      doc.env.variables['v'] = realVec;
      final docJson = doc.toJson();
      final envVars =
          (docJson['env']! as Map<String, Object?>)['variables']!
              as Map<String, Object?>;
      check(envVars.containsKey('v')).isFalse;
      check((docJson['varRefs']! as Map<String, Object?>)['v'])
          .equals(cell.uid);

      final restored = NotebookDocument()..loadFromJson(docJson);
      check(restored.env.variables['v']).equals(realVec);
    });

    test('truncates large vectors, matrices, and lists for MathML display', () {
      final bigVec = VectorValue(
        Vector<Expr>.fromList([
          for (var i = 0; i < 100; i++) IntegerNumber.of(i),
        ], type: exprDataType),
      );
      final vecFmt = formatDisplayMathMl(bigVec);
      check(vecFmt.mathMl).contains('&#x2026;');
      check(vecFmt.meta).equals('Vector · 100 elements');

      final bigMat = MatrixValue(
        Matrix<Expr>.generate(
          15,
          15,
          (r, c) => IntegerNumber.of(r + c),
          type: exprDataType,
        ),
      );
      final matFmt = formatDisplayMathMl(bigMat);
      check(matFmt.mathMl).contains('&#x22EE;');
      check(matFmt.mathMl).contains('&#x22EF;');
      check(matFmt.meta).equals('Matrix · 15 × 15');
    });

    test('round-trips math fence hide-code and hide-output modifiers across Markdown, JSON, and export', () {
      const md = '''
# Demo

```math hide-code hide-output
a := 2
```

```math hide-code
plot(sin(a*x), x, x: 0..pi)
```

```math hide-output
b := a + 10
```

```math hide-output
1 / 0
```

```math
a + 1
```
''';
      final doc = NotebookDocument()..loadFromMarkdown(md);
      final eval = NotebookEvaluator(env: doc.env);
      for (final cell in doc.cells) {
        if (cell is MathCell) {
          cell.value = eval.evaluate(cell.source).value;
        }
      }
      final mathCells = doc.cells.whereType<MathCell>().toList();
      // hide-code hide-output
      check(mathCells[0].hideCode).isTrue;
      check(mathCells[0].hideOutput).isTrue;
      // hide-code only
      check(mathCells[1].hideCode).isTrue;
      check(mathCells[1].hideOutput).isFalse;
      // hide-output only (normal value)
      check(mathCells[2].hideCode).isFalse;
      check(mathCells[2].hideOutput).isTrue;
      // hide-output only (error value stays visible)
      check(mathCells[3].hideCode).isFalse;
      check(mathCells[3].hideOutput).isTrue;
      // default cell
      check(mathCells[4].hideCode).isFalse;
      check(mathCells[4].hideOutput).isFalse;

      // Force an ErrorValue on mathCells[3] to verify errors always stay visible
      mathCells[3].value = const ErrorValue('Division by zero');

      final exportedMd = doc.toMarkdown();
      check(exportedMd).contains('```math hide-code hide-output\na := 2\n```');
      check(exportedMd).contains('```math hide-code\nplot(sin(a*x)');
      check(exportedMd).contains('```math hide-output\nb := a + 10\n```');

      final restored = NotebookDocument()..loadFromJson(doc.toJson());
      final restoredMath = restored.cells.whereType<MathCell>().toList();
      check(restoredMath[0].hideCode).isTrue;
      check(restoredMath[0].hideOutput).isTrue;
      check(restoredMath[1].hideCode).isTrue;
      check(restoredMath[1].hideOutput).isFalse;
      check(restoredMath[2].hideCode).isFalse;
      check(restoredMath[2].hideOutput).isTrue;

      final html = NotebookExporter.toHtml(doc, title: 'Mods');
      // hide-code + hide-output omitted completely
      check(html.contains('a := 2')).isFalse;
      check(html.contains('id="r1"')).isFalse;
      // hide-code hides source, keeps plot output
      check(html.contains('plot(sin(a*x)')).isFalse;
      check(html).contains('<figure class="output-plot">');
      // hide-output keeps code, omits evaluated output
      check(html).contains('b := a + 10');
      check(html.contains('<mn>12</mn>')).isFalse;
      // hide-output keeps ErrorValue visible
      check(html).contains('Division by zero');
      // default cell shows both
      check(html).contains('a + 1');

      final tex = NotebookExporter.toLatex(doc, title: 'Mods');
      check(tex.contains('a := 2')).isFalse;
      check(tex.contains(r'\label{r1}')).isFalse;
      check(tex.contains('plot(sin(a*x)')).isFalse;
      check(tex).contains(r'\textit{Plot: }');
      check(tex).contains('b := a + 10');
      check(tex.contains('12')).isFalse;
      check(tex).contains(r'\textit{Error: Division by zero}');
      check(tex).contains('a + 1');
    });

    test(
      'renders discrete distribution PMFs as stem plots with integer X-ticks',
      () {
        final eval = NotebookEvaluator();
        final plot =
            eval.evaluate('plot(BinomialDistribution(6, 0.4))').value
                as PlotValue;
        check(plot.plotKind).equals(PlotKind.stem2d);

        final scene = buildPlotScene2D(plot);
        check(scene.xAxis.isInteger).isTrue;
        check(scene.datasets.length).equals(1);
        final ds = scene.datasets.first as Function2DDataset;
        check(ds.mode).equals(CurveRenderMode.stem);

        final svg = renderPlotToSvg(plot);
        check(svg).contains('<line x1=');
        check(svg).contains('<circle cx=');
      },
    );

    test('builds composable multi-layer 2D plots with y2Axis, fill, markers, references, and SVG parity', () {
      final eval = NotebookEvaluator();
      eval.evaluate('d := NormalDistribution(0, 1)');
      eval.evaluate('draws := sample(d, 200, seed: 42)');
      final layered =
          eval
                  .evaluate(
                    "plot([layer(draws, mode: 'histogram', density: true, bins: 15, label: 'Sample'), layer(d, label: 'PDF', fill: true), layer(d, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true), layer(d, curve: 'survival', label: 'Survival', axis: 'right', visible: false), markers([[0, 0.3989]], label: 'Peak'), vline(0, label: 'Mean'), hline(0.2, label: 'Ref')], title: 'Normal Multi-Layer')",
                  )
                  .value
              as PlotValue;
      check(layered.plotKind).equals(PlotKind.layered2d);
      check(valueFromJson(valueToJson(layered))).equals(layered);

      final scene = buildPlotScene2D(layered);
      check(scene.y2Axis).isNotNull();
      check(scene.datasets.length).equals(5);
      final survDs = scene.datasets[3] as Function2DDataset;
      check(survDs.visible).isFalse;
      final hostDs = scene.datasets.first as Function2DDataset;
      check(hostDs.references.length).equals(2);

      final svg = renderPlotToSvg(layered);
      check(svg).contains('Normal Multi-Layer');
      check(svg).contains('stroke-dasharray=');
      check(svg).contains('Mean');
      check(svg).contains('fill-opacity=');
    });

    test(
      'auto-splits complex 1D plots into Re/Im and clamps pole spikes robustly',
      () {
        final eval = NotebookEvaluator();
        final complexPlot =
            eval.evaluate('plot(exp(i*x), x, x: -pi..pi)').value as PlotValue;
        final cScene = buildPlotScene2D(complexPlot);
        check(cScene.datasets.length).equals(2);
        check(cScene.datasets[0].label).startsWith('Re(');
        check(cScene.datasets[1].label).startsWith('Im(');

        final tanPlot =
            eval.evaluate('plot(tan(x), x, x: -3..3)').value as PlotValue;
        final tanScene = buildPlotScene2D(tanPlot);
        check(tanScene.yAxis.min).isNotNull();
        check(tanScene.yAxis.max).isNotNull();
        check(tanScene.yAxis.max! < 50.0).isTrue;
      },
    );

    test('plots all 5 multivariate distribution families directly as 2D heatmaps and 3D surfaces', () {
      final eval = NotebookEvaluator();
      final cases = [
        'MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]])',
        'MultivariateStudentDistribution([0, 0], [[1, 0.4], [0.4, 1]], 5)',
        'DirichletDistribution([2, 3, 5])',
        'MultinomialDistribution(8, [0.2, 0.3, 0.5])',
        'WishartDistribution([[2, 0.5], [0.5, 1]], 6)',
      ];
      for (final expr in cases) {
        final hm = eval.evaluate('heatmap($expr, grid: 16)').value as PlotValue;
        check(hm.plotKind).equals(PlotKind.heatmap2d);
        check(hm.distribution).isNotNull();
        check(valueFromJson(valueToJson(hm))).equals(hm);
        final svg2 = renderPlotToSvg(hm);
        check(svg2, because: expr).startsWith('<svg ');

        final s3 = eval.evaluate('plot3d($expr, grid: 16)').value as PlotValue;
        check(s3.plotKind).equals(PlotKind.surface3d);
        final scene3 = buildPlotScene3D(s3, maxGrid: 16);
        check(scene3, because: expr).isNotNull();
      }
    });

    test('round-trips frontmatter metadata (title, description, author, mode, width) and pin modifier across Markdown, JSON, and export', () {
      const md = '''
---
title: "Interactive: Explorer"
description: "Summary with #hash and \\"quotes\\""
author: Ada Lovelace
mode: presentation
width: wide
---

```math hide-code pin
x := slider(0..5, default: 1)
```

Value is {{x}}.
''';
      final doc = NotebookDocument()..loadFromMarkdown(md);
      check(doc.frontmatter.title).equals('Interactive: Explorer');
      check(doc.frontmatter.description)
          .equals('Summary with #hash and "quotes"');
      check(doc.frontmatter.author).equals('Ada Lovelace');
      check(doc.frontmatter.mode).equals(NotebookMode.presentation);
      check(doc.frontmatter.width).equals(NotebookWidth.wide);

      final firstMath = doc.cells.first as MathCell;
      check(firstMath.hideCode).isTrue;
      check(firstMath.hideOutput).isFalse;
      check(firstMath.pinned).isTrue;

      final exportedMd = doc.toMarkdown();
      check(exportedMd).contains('title: "Interactive: Explorer"');
      check(exportedMd)
          .contains('description: "Summary with #hash and \\"quotes\\""');
      check(exportedMd).contains('author: Ada Lovelace');
      check(exportedMd).contains('mode: presentation');
      check(exportedMd).contains('width: wide');
      check(exportedMd).contains('```math hide-code pin');

      final reparsed = NotebookDocument()..loadFromMarkdown(exportedMd);
      check(reparsed.frontmatter).equals(doc.frontmatter);
      check((reparsed.cells.first as MathCell).pinned).isTrue;
      check(reparsed.cells.length).equals(doc.cells.length);

      final restored = NotebookDocument()..loadFromJson(doc.toJson());
      check(restored.frontmatter).equals(doc.frontmatter);
      check(restored.cells.length).equals(doc.cells.length);

      final html = NotebookExporter.toHtml(doc, title: 'Fallback Title');
      check(html).contains('<title>Interactive: Explorer</title>');
      check(html).contains(
        '<meta name="description" content="Summary with #hash and &quot;quotes&quot;">',
      );
      check(html).contains('<meta name="author" content="Ada Lovelace">');

      final tex = NotebookExporter.toLatex(doc, title: 'Fallback Title');
      check(tex).contains(r'\title{Interactive: Explorer}');
      check(tex).contains(r'\author{Ada Lovelace}');

      // Clearing fields via copyWith returns null/defaults cleanly.
      final cleared = doc.frontmatter.copyWith(
        title: null,
        description: null,
        author: null,
      );
      check(cleared.title).isNull;
      check(cleared.description).isNull;
      check(cleared.author).isNull;
      check(cleared.mode).equals(NotebookMode.presentation);
      check(cleared.width).equals(NotebookWidth.wide);
    });

    test('round-trips non-default evaluation settings in frontmatter and omits defaults', () {
      const md = '''
---
domain: real
digits: 6
complex: polar
timeout: 12
autoSimplify: false
approx: true
implicitMultiplication: false
---

```math
1 + 1
```
''';
      final doc = NotebookDocument()..loadFromMarkdown(md);
      check(doc.env.settings.domain).equals(VariableDomain.real);
      check(doc.env.settings.digits).equals(6);
      check(doc.env.settings.complexDisplay).equals(ComplexDisplayMode.polar);
      check(doc.env.settings.timeoutMs).equals(12000);
      check(doc.env.settings.autoSimplify).isFalse;
      check(doc.env.settings.approxMode).isTrue;
      check(doc.env.settings.implicitMultiplication).isFalse;

      final exported = doc.toMarkdown();
      check(exported).contains('domain: real');
      check(exported).contains('digits: 6');
      check(exported).contains('complex: polar');
      check(exported).contains('timeout: 12');
      check(exported).contains('autoSimplify: false');
      check(exported).contains('approx: true');
      check(exported).contains('implicitMultiplication: false');

      final reparsed = NotebookDocument()..loadFromMarkdown(exported);
      check(reparsed.env.settings).equals(doc.env.settings);

      // Default evaluation settings are omitted cleanly.
      final defaultDoc = NotebookDocument()..insertMathCell('1 + 1');
      check(defaultDoc.toMarkdown().startsWith('---')).isFalse;
    });

    test('encodes non-finite plot coordinates safely through jsonEncode', () {
      const plot = PlotValue(
        expressions: [],
        variable: 'x',
        minX: 0.0,
        maxX: 1.0,
        plotKind: PlotKind.layered2d,
        layers: [
          PlotLayer(
            kind: PlotLayerKind.points,
            xs: [0.0, 0.5, 1.0],
            ys: [double.nan, 1.25, double.infinity],
            label: 'Beta(0.1, 0.1)',
          ),
          PlotLayer(
            kind: PlotLayerKind.vline,
            refValue: double.nan,
            label: 'Undefined mean',
          ),
        ],
      );
      final encoded = jsonEncode(valueToJson(plot));
      final decoded = valueFromJson(
        (jsonDecode(encoded) as Map).cast<String, Object?>(),
      ) as PlotValue;
      check(decoded.layers.first.ys![0].isNaN).isTrue;
      check(decoded.layers.first.ys![1]).equals(1.25);
      check(decoded.layers.first.ys![2].isNaN).isTrue;
      check(decoded.layers[1].refValue).isNull;
    });

    test(
      'round-trips Puiseux SeriesValue with fractional and negative exponents',
      () {
        final ps = PuiseuxSeries('x', IntegerNumber.zero, {
          IntegerNumber.of(-2): IntegerNumber.one,
          RationalNumber.of(BigInt.from(-1), BigInt.from(3)): IntegerNumber.two,
          RationalNumber.of(BigInt.from(4), BigInt.from(3)):
              IntegerNumber.negativeOne,
        }, RationalNumber.of(BigInt.from(10), BigInt.from(3)));
        final encoded = jsonEncode(valueToJson(SeriesValue(ps)));
        final decoded = valueFromJson(
          (jsonDecode(encoded) as Map).cast<String, Object?>(),
        ) as SeriesValue;
        check(decoded.series.order).equals(ps.order);
        check(decoded.series.coefficients.length).equals(3);
        check(decoded.series.coefficients[IntegerNumber.of(-2)])
            .equals(IntegerNumber.one);
      },
    );

    test(
      'keeps distribution X bounds when paired with heavy-tailed samples',
      () {
        final ev = NotebookEvaluator();
        final plot =
            ev
                    .evaluate(
                      'd := CauchyDistribution(0, 1); '
                      's := sample(d, 300, seed: 42); '
                      "plot([layer(s, mode: 'histogram', density: true), layer(d)], x)",
                    )
                    .value
                as PlotValue;
        check(plot.minX).isCloseTo(-6.0, 1e-6);
        check(plot.maxX).isCloseTo(6.0, 1e-6);
      },
    );

    test(
      'aligns discrete empirical histogram bars with PMF and integer X-ticks',
      () {
        final ev = NotebookEvaluator();
        final plot =
            ev
                    .evaluate(
                      'd := BernoulliDistribution(0.5); '
                      's := sample(d, 300, seed: 42); '
                      "plot([layer(s, mode: 'histogram', density: true, bins: 24), layer(d)], x)",
                    )
                    .value
                as PlotValue;
        final scene = buildPlotScene2D(plot);
        check(scene.xAxis.isInteger).isTrue;
        final hist = scene.datasets.first as Function2DDataset;
        check(hist.bounds!.yMax).isLessOrEqual(1.0);
        check(hist.bounds!.yMax).isGreaterThan(0.3);
      },
    );

    test('skips non-compilable secondary layers and hidden reference lines cleanly', () {
      final plot = PlotValue(
        expressions: [Expr.parse('sin(x)')],
        variable: 'x',
        minX: -3.0,
        maxX: 3.0,
        plotKind: PlotKind.layered2d,
        layers: [
          PlotLayer(
            kind: PlotLayerKind.curve,
            expr: Expr.parse('sin(x)'),
            label: 'sin(x)',
          ),
          PlotLayer(
            kind: PlotLayerKind.curve,
            expr: Call.symbolic('unknownOpaqueFn', [const Variable('x')]),
            label: 'Opaque',
          ),
          const PlotLayer(
            kind: PlotLayerKind.vline,
            refValue: 1.0,
            label: 'Hidden ref',
            visible: false,
          ),
        ],
      );
      final scene = buildPlotScene2D(plot);
      check(scene.datasets.length).equals(1);
      final host = scene.datasets.first as Function2DDataset;
      check(host.references).isEmpty;
      check(renderPlotToSvg(plot)).contains('<svg');
    });
  });
}
