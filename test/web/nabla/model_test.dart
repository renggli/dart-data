import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

import '../../../web/nabla/src/engine/evaluator.dart';
import '../../../web/nabla/src/language/signature.dart';
import '../../../web/nabla/src/model/environment.dart';
import '../../../web/nabla/src/model/examples.dart';
import '../../../web/nabla/src/model/export.dart';
import '../../../web/nabla/src/model/notebook.dart';
import '../../../web/nabla/src/model/plot_svg.dart';
import '../../../web/nabla/src/model/serialization.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/shared/assumptions.dart';
import '../../../web/shared/graph/model/axis.dart';
import '../../../web/shared/graph/model/dataset_2d.dart';
import '../../../web/shared/graph/model/style.dart';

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
          ], type: ExprDataType.instance),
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
      final eval = NablaEvaluator();
      final doc = NotebookDocument();

      final cases = <String>[
        "plot([sin(x), cos(x)], x: -pi..pi, title: 'Trig')",
        'plot(parametric([cos(t), sin(t)], t, range: 0..2*pi))',
        'plot(scatter([1, 2, 3, 4], [1, 4, 9, 16]))',
        'plot(histogram([1, 1, 2, 2, 2, 3, 4], bins: 4))',
        'plot(vectorField([-y, x], [x, y], grid: 6), x: -2..2, y: -2..2)',
        'plot(scalarField(x^2 - y^2, [x, y], grid: 16), x: -2..2, y: -2..2)',
        'plot(complex(z^2 - 1, z), x: -2..2, y: -2..2)',
        'plot(ode(-y, y, t, initialValue: 1, range: 0..2))',
        'plot3D(surface(x^2 + y^2, [x, y], grid: 12), x: -2..2, y: -2..2)',
        'plot3D(vectorField3D([-y, x, z], [x, y, z], grid: 3), x: -1..1, y: -1..1, z: -1..1)',
        'plot3D([surface(x^2 + y^2, [x, y]), plane(z = 2, opacity: 0.35), sphere(0.5, center: [0, 0, 1]), scatter3D([[0, 0, 0]], size: 5)], x: -2..2, y: -2..2)',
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
      final p = eval.evaluate('plot(sin(x), x: 0..pi)').value as PlotValue;
      dupDoc.insertMathCell('plot(sin(x), x: 0..pi)').value = p;
      dupDoc.insertMathCell('plot(sin(x), x: 0..pi)').value = p;
      final dupHtml = NotebookExporter.toHtml(dupDoc, title: 'Dup');
      final clipIds = RegExp(r'clipPath id="([^"]+)"')
          .allMatches(dupHtml)
          .map((m) => m.group(1)!)
          .toList();
      check(clipIds.length).equals(2);
      check(clipIds.toSet().length).equals(2);
    });

    test('round-trips DistributionValue through JSON serialization', () {
      final eval = NablaEvaluator();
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
        ], type: ExprDataType.instance),
      );
      final realJson = valueToJson(realVec);
      check(realJson.containsKey('reals')).isTrue;
      check(valueFromJson(realJson)).equals(realVec);

      final intVec = VectorValue(
        Vector<Expr>.fromList([
          for (var i = 0; i < 10; i++) IntegerNumber.of(i),
        ], type: ExprDataType.instance),
      );
      final intJson = valueToJson(intVec);
      check(intJson.containsKey('ints')).isTrue;
      check(valueFromJson(intJson)).equals(intVec);

      final realMat = MatrixValue(
        Matrix<Expr>.fromRows([
          [RealNumber.fromDouble(1.0), RealNumber.fromDouble(2.5)],
          [RealNumber.fromDouble(-3.0), RealNumber.fromDouble(4.0)],
        ], type: ExprDataType.instance),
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
      doc.environment.variables['v'] = realVec;
      final docJson = doc.toJson();
      final envVars =
          (docJson['environment']! as Map<String, Object?>)['variables']!
              as Map<String, Object?>;
      check(envVars.containsKey('v')).isFalse;
      check((docJson['varRefs']! as Map<String, Object?>)['v'])
          .equals(cell.uid);

      final restored = NotebookDocument()..loadFromJson(docJson);
      check(restored.environment.variables['v']).equals(realVec);
    });

    test('truncates large vectors, matrices, and lists for MathML display', () {
      final bigVec = VectorValue(
        Vector<Expr>.fromList([
          for (var i = 0; i < 100; i++) IntegerNumber.of(i),
        ], type: ExprDataType.instance),
      );
      final vecFmt = formatDisplayMathMl(bigVec);
      check(vecFmt.mathMl).contains('&#x2026;');
      check(vecFmt.meta).equals('Vector · 100 elements');

      final bigMat = MatrixValue(
        Matrix<Expr>.generate(
          15,
          15,
          (r, c) => IntegerNumber.of(r + c),
          type: ExprDataType.instance,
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
plot(sin(a*x), x: 0..pi)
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
      final eval = NablaEvaluator(environment: doc.environment);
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
        final eval = NablaEvaluator();
        final plot =
            eval.evaluate('plot(BinomialDistribution(6, 0.4))').value
                as PlotValue;
        check(plot.is3d).isFalse;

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
      final eval = NablaEvaluator();
      eval.evaluate('d := NormalDistribution(0, 1)');
      eval.evaluate('draws := sample(d, 200, seed: 42)');
      final layered =
          eval
                  .evaluate(
                    "plot([histogram(draws, density: true, bins: 15, label: 'Sample'), curve(d, label: 'PDF', fill: true), curve(d, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true), curve(d, curve: 'survival', label: 'Survival', axis: 'right', visible: false), scatter([[0, 0.3989]], label: 'Peak'), vertical(0, label: 'Mean'), horizontal(0.2, label: 'Ref')], title: 'Normal Multi-Layer')",
                  )
                  .value
              as PlotValue;
      check(layered.is3d).isFalse;
      check(valueFromJson(valueToJson(layered))).equals(layered);

      final scene = buildPlotScene2D(layered);
      check(scene.y2Axis).isNotNull();
      check(scene.datasets.length).equals(5);
      final survDs = scene.datasets[3] as Function2DDataset;
      check(survDs.visible).isFalse;
      check(scene.references.length).equals(2);

      final svg = renderPlotToSvg(layered);
      check(svg).contains('Normal Multi-Layer');
      check(svg).contains('stroke-dasharray=');
      check(svg).contains('Mean');
      check(svg).contains('fill-opacity=');
    });

    test(
      'auto-splits complex 1D plots into Re/Im and clamps pole spikes robustly',
      () {
        final eval = NablaEvaluator();
        final complexPlot =
            eval.evaluate('plot(exp(i*x), x: -pi..pi)').value as PlotValue;
        final cScene = buildPlotScene2D(complexPlot);
        check(cScene.datasets.length).equals(2);
        check(cScene.datasets[0].label).startsWith('Re(');
        check(cScene.datasets[1].label).startsWith('Im(');

        final tanPlot =
            eval.evaluate('plot(tan(x), x: -3..3)').value as PlotValue;
        final tanScene = buildPlotScene2D(tanPlot);
        check(tanScene.yAxis.min).isNotNull();
        check(tanScene.yAxis.max).isNotNull();
        check(tanScene.yAxis.max! < 50.0).isTrue;
      },
    );

    test('plots all 5 multivariate distribution families directly as 2D heatmaps and 3D surfaces', () {
      final eval = NablaEvaluator();
      final cases = [
        'MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]])',
        'MultivariateStudentDistribution([0, 0], [[1, 0.4], [0.4, 1]], 5)',
        'DirichletDistribution([2, 3, 5])',
        'MultinomialDistribution(8, [0.2, 0.3, 0.5])',
        'WishartDistribution([[2, 0.5], [0.5, 1]], 6)',
      ];
      for (final expr in cases) {
        final hm =
            eval.evaluate('plot(scalarField($expr, grid: 16))').value
                as PlotValue;
        check(hm.is3d).isFalse;
        check(hm.layers.single is ScalarFieldPlotLayer).isTrue;
        check(valueFromJson(valueToJson(hm))).equals(hm);
        final svg2 = renderPlotToSvg(hm);
        check(svg2, because: expr).startsWith('<svg ');

        final s3 =
            eval.evaluate('plot3D(surface($expr, grid: 16))').value
                as PlotValue;
        check(s3.is3d).isTrue;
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
x := slider(0..5, initial: 1)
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
---

```math
1 + 1
```
''';
      final doc = NotebookDocument()..loadFromMarkdown(md);
      check(doc.environment.settings.domain).equals(VariableDomain.real);
      check(doc.environment.settings.digits).equals(6);
      check(doc.environment.settings.complexDisplay)
          .equals(ComplexDisplayMode.polar);
      check(doc.environment.settings.timeoutMs).equals(12000);
      check(doc.environment.settings.autoSimplify).isFalse;

      final exported = doc.toMarkdown();
      check(exported).contains('domain: real');
      check(exported).contains('digits: 6');
      check(exported).contains('complex: polar');
      check(exported).contains('timeout: 12');
      check(exported).contains('autoSimplify: false');

      final reparsed = NotebookDocument()..loadFromMarkdown(exported);
      check(reparsed.environment.settings).equals(doc.environment.settings);

      // Default evaluation settings are omitted cleanly.
      final defaultDoc = NotebookDocument()..insertMathCell('1 + 1');
      check(defaultDoc.toMarkdown().startsWith('---')).isFalse;
    });

    test('encodes non-finite plot coordinates safely through jsonEncode', () {
      const plot = PlotValue(
        is3d: false,
        variable: 'x',
        minX: 0.0,
        maxX: 1.0,
        layers: [
          ScatterPlotLayer(
            is3d: false,
            xs: [0.0, 0.5, 1.0],
            ys: [double.nan, 1.25, double.infinity],
            label: 'Beta(0.1, 0.1)',
          ),
          ReferencePlotLayer(
            isVertical: true,
            value: double.nan,
            label: 'Undefined mean',
          ),
        ],
      );
      final encoded = jsonEncode(valueToJson(plot));
      final decoded = valueFromJson(
        (jsonDecode(encoded) as Map).cast<String, Object?>(),
      ) as PlotValue;
      final sc = decoded.layers.first as ScatterPlotLayer;
      check(sc.ys[0].isNaN).isTrue;
      check(sc.ys[1]).equals(1.25);
      check(sc.ys[2].isNaN).isTrue;
      check((decoded.layers[1] as ReferencePlotLayer).value).isNull;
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
        final ev = NablaEvaluator();
        final plot =
            ev
                    .evaluate(
                      'd := CauchyDistribution(0, 1); '
                      's := sample(d, 300, seed: 42); '
                      'plot([histogram(s, density: true), curve(d)])',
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
        final ev = NablaEvaluator();
        final plot =
            ev
                    .evaluate(
                      'd := BernoulliDistribution(0.5); '
                      's := sample(d, 300, seed: 42); '
                      'plot([histogram(s, density: true, bins: 24), curve(d)])',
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
        is3d: false,
        variable: 'x',
        minX: -3.0,
        maxX: 3.0,
        layers: [
          CurvePlotLayer(expr: Expr.parse('sin(x)'), label: 'sin(x)'),
          CurvePlotLayer(
            expr: Call.symbolic('unknownOpaqueFn', [const Variable('x')]),
            label: 'Opaque',
          ),
          const ReferencePlotLayer(
            isVertical: true,
            value: 1.0,
            label: 'Hidden ref',
            visible: false,
          ),
        ],
      );
      final scene = buildPlotScene2D(plot);
      check(scene.datasets.length).equals(1);
      check(scene.references).isEmpty;
      check(renderPlotToSvg(plot)).contains('<svg');
    });
  });

  group('NablaValue Formatting, Equality & Summaries', () {
    test('covers kind, isExact, toMathMl, toLatex, equality, and hashCode across value types', () {
      final vec = Vector<Expr>.fromList([
        IntegerNumber.one,
        IntegerNumber.two,
      ], type: ExprDataType.instance);
      final mat = Matrix<Expr>.identity(2, type: ExprDataType.instance);
      final df = DataFrame.fromColumns({
        'a': [1, 2],
        'b': ['x', null],
      });
      const slider = SliderValue(
        key: 'a',
        symbol: 'a',
        label: 'A',
        min: 0.0,
        max: 1.0,
        step: 0.1,
        defaultValue: 0.5,
        value: 0.5,
      );
      const input = InputValue(
        key: 'f',
        symbol: 'f',
        label: 'F',
        defaultSource: 'x',
        source: 'x',
        evaluated: ExprValue(Variable('x')),
      );
      const toggle = ToggleValue(
        key: 'g',
        symbol: 'g',
        label: 'G',
        defaultValue: true,
        value: true,
      );
      const select = SelectValue(
        key: 'm',
        symbol: 'm',
        label: 'M',
        options: [StringValue('a'), StringValue('b')],
        defaultIndex: 0,
        selectedIndex: 0,
        labels: ['A', 'B'],
        groups: ['G1', 'G1'],
      );
      const group = ControlGroupValue([slider, toggle]);
      const layer = ScatterPlotLayer(
        is3d: false,
        xs: [1.0],
        ys: [2.0],
        labels: ['P'],
        label: 'Pts',
      );
      const layerVal = PlotLayerValue(layer);
      final plot = PlotValue(
        is3d: false,
        layers: [CurvePlotLayer(expr: Expr.parse('sin(x)'), label: 'sin(x)')],
        variable: 'x',
        minX: -1.0,
        maxX: 1.0,
      );
      final ps = PuiseuxSeries('x', IntegerNumber.zero, {
        IntegerNumber.zero: IntegerNumber.one,
      }, IntegerNumber.two);
      final dist = DistributionValue(DistributionKind.normal, [
        ExprValue(IntegerNumber.zero),
        ExprValue(IntegerNumber.one),
      ]);
      final intervals = IntervalSetValue('x', [
        VariableBounds(lower: IntegerNumber.one, upper: IntegerNumber.one),
      ]);
      const allReals = IntervalSetValue('x', [VariableBounds()]);

      final values = <NablaValue>[
        ExprValue(Relational.equal(const Variable('x'), IntegerNumber.one)),
        const StringValue('hello'),
        const BoolValue(true),
        const BoolValue(false),
        VectorValue(vec),
        MatrixValue(mat),
        ListValue([ExprValue(IntegerNumber.one), const StringValue('a')]),
        RangeValue(IntegerNumber.zero, IntegerNumber.one),
        intervals,
        allReals,
        SeriesValue(ps),
        layerVal,
        plot,
        slider,
        input,
        toggle,
        select,
        group,
        TableValue(df),
        dist,
        const InfoValue('ok', title: 'Status'),
        const ErrorValue('bad', offset: 1, suggestion: 'fix', source: 'x'),
      ];

      for (final v in values) {
        check(v.kind).isNotEmpty;
        check(v.isExact).isA<bool>();
        check(v.toCanonicalText()).isNotEmpty;
        check(v.toMathMl()).contains('<math');
        check(v.toLatex()).isNotEmpty;
        check(v == v).isTrue;
        check(v.hashCode).isA<int>();
      }

      check(const StringValue('hi').approximateSummary()).isNull;
      check(slider.copyWith(value: 0.8) == slider).isFalse;
      check(slider.copyWith() == slider).isTrue;
      check(input.copyWith(source: 'y') == input).isFalse;
      check(input.copyWith() == input).isTrue;
      check(toggle.copyWith(value: false) == toggle).isFalse;
      check(toggle.copyWith() == toggle).isTrue;
      check(select.copyWith(selectedIndex: 1) == select).isFalse;
      check(select.copyWith() == select).isTrue;
      check(const ControlGroupValue([slider, toggle]) == group).isTrue;
      check(const PlotLayerValue(layer) == layerVal).isTrue;
      check(
        const ErrorValue('bad', offset: 1, suggestion: 'fix', source: 'x') ==
            const ErrorValue('bad', offset: 1, suggestion: 'fix', source: 'x'),
      ).isTrue;
    });

    test('formats approximateSummary for real, complex, polar, and scientific values', () {
      check(const ExprValue(Constant.pi).approximateSummary(digits: 5))
          .equals('3.1416');
      check(
        ExprValue(RationalNumber.of(BigInt.one, BigInt.from(10000000)))
            .approximateSummary(digits: 4),
      ).isNotNull().contains('e');
      check(
        ExprValue(ComplexNumber.of(IntegerNumber.of(3), IntegerNumber.of(4)))
            .approximateSummary(digits: 4),
      ).equals('3 + 4i');
      check(
        ExprValue(ComplexNumber.of(IntegerNumber.of(3), IntegerNumber.of(-4)))
            .approximateSummary(digits: 4),
      ).equals('3 - 4i');
      check(
        ExprValue(ComplexNumber.of(IntegerNumber.zero, IntegerNumber.of(2)))
            .approximateSummary(digits: 4),
      ).equals('2i');
      check(
        ExprValue(ComplexNumber.of(IntegerNumber.zero, IntegerNumber.of(-2)))
            .approximateSummary(digits: 4),
      ).equals('-2i');
      check(
        ExprValue(ComplexNumber.of(IntegerNumber.of(1), IntegerNumber.of(1)))
            .approximateSummary(digits: 4, polar: true),
      ).isNotNull().contains('∠');
    });

    test('truncates large list and matrix MathML previews cleanly', () {
      final bigList = ListValue([
        for (var i = 0; i < 40; i++) ExprValue(IntegerNumber.of(i)),
      ]);
      final listPreview = formatDisplayMathMl(bigList);
      check(listPreview.meta).equals('List · 40 items');
      check(listPreview.mathMl).contains('&#x2026;');

      final tallMat = Matrix<Expr>.generate(
        15,
        2,
        (r, c) => IntegerNumber.of(r + c),
        type: ExprDataType.instance,
      );
      check(formatDisplayMathMl(MatrixValue(tallMat)).mathMl)
          .contains('&#x22EE;');

      final wideMat = Matrix<Expr>.generate(
        2,
        15,
        (r, c) => IntegerNumber.of(r + c),
        type: ExprDataType.instance,
      );
      check(formatDisplayMathMl(MatrixValue(wideMat)).mathMl)
          .contains('&#x22EF;');
    });
  });

  group('NotebookExporter, Environment & Examples Coverage', () {
    test('exports all Markdown block and inline constructs to LaTeX', () {
      final doc = NotebookDocument();
      doc.frontmatter = const NotebookFrontmatter(
        title: 'Full Export',
        author: 'Nabla',
        description: 'Demo',
      );
      final m = doc.insertMathCell('a := 2');
      m
        ..value = ExprValue(IntegerNumber.two)
        ..assignedSymbols = {'a'};
      doc.environment.variables['a'] = ExprValue(IntegerNumber.two);
      doc.insertMarkdownCell(
        '# Title\n\n'
        '## Subtitle\n\n'
        '### Deep\n\n'
        '**Bold**, *italic*, ~~strike~~, `code`, '
        '[ext](https://example.com), [sec](#title), [bad](javascript:alert(1)), '
        r'$x^2$, $\frac{1}{2}$, {{a}}.'
        '\n\n'
        '```dart\nfinal x = 1;\n```\n\n'
        '> Quoted line\n\n'
        '- one\n- two\n\n'
        '1. first\n2. second\n\n'
        '| H1 | H2 |\n| --- | --- |\n| 1 | 2 |\n\n'
        '---\n\n'
        r'$$\int_0^1 x \, dx$$'
        '\n\n'
        '??\n\n'
        '\$\$x^2 + 1\$\$',
      );
      final tex = NotebookExporter.toLatex(doc);
      check(tex).contains(r'\author{Nabla}');
      check(tex).contains(r'\textbf{Bold}');
      check(tex).contains(r'\emph{italic}');
      check(tex).contains(r'\texttt{code}');
      check(tex).contains(r'\href{https://example.com}{ext}');
      check(tex).contains(r'\hyperref[title]{sec}');
      check(tex).contains(r'\begin{verbatim}');
      check(tex).contains(r'\begin{quote}');
      check(tex).contains(r'\begin{itemize}');
      check(tex).contains(r'\begin{enumerate}');
      check(tex).contains(r'\begin{tabular}');
      check(tex).contains(r'\hrulefill');
    });

    test('handles unknown assumptions, settings fallbacks, hashCode, and clearNames relations', () {
      check(() => parseVariableAssumption('bogus'))
          .throws<ArgumentBindingException>();
      check(parseVariableAssumptions({'x': 'invalid'})['x'])
          .equals(VariableAssumption.unknown);
      final settings = NotebookSettings.fromJson({
        'complexDisplay': 'invalid',
        'domain': 'invalid',
      });
      check(settings.complexDisplay).equals(ComplexDisplayMode.rectangular);
      check(settings.domain).equals(VariableDomain.complex);
      check(settings.hashCode).equals(const NotebookSettings().hashCode);

      final env = Environment(
        settings: NotebookSettings(
          assumedRelations: [
            Relational.greaterThan(const Variable('x'), IntegerNumber.zero),
            Relational.greaterThan(const Variable('y'), IntegerNumber.zero),
          ],
        ),
      );
      final removed = env.clearNames(['x']);
      check(removed).deepEquals(['x']);
      check(env.settings.assumedRelations.length).equals(1);
    });

    test('parses NotebookExample JSON arrays and non-list fallbacks', () {
      check(NotebookExample.parseJson('{}')).isEmpty;
      final examples = NotebookExample.parseJson(
        '[{"id":"demo","title":"Demo","description":"Desc","presentation":true}]',
      );
      check(examples.length).equals(1);
      check(examples.first.file).equals('notebooks/demo.md');
      check(examples.first.openUrl).equals('?open=notebooks/demo.md');
      check(examples.first.presentation).isTrue;

      const special = NotebookExample(
        id: 'special',
        category: 'Test',
        title: 'Special',
        description: 'Desc',
        file: 'notebooks/a&b c.md',
      );
      check(special.openUrl).equals('?open=notebooks/a%26b%20c.md');
    });

    test('covers frontmatter copyWith/hashCode, YAML unescape/fallbacks, tombstones, and applyCellProgress', () {
      final fm = const NotebookFrontmatter().copyWith(
        title: 'T',
        description: 'D',
        author: 'A',
      );
      check(fm.title).equals('T');
      check(fm.description).equals('D');
      check(fm.author).equals('A');
      check(fm.hashCode).equals(
        const NotebookFrontmatter(
          title: 'T',
          description: 'D',
          author: 'A',
        ).hashCode,
      );

      // Unknown frontmatter enum values + escaped double-quoted & single-quoted strings
      const mdWithEscapes =
          '---\n'
          'title: "Line1\\nLine2\\r\\t\\\\\\x"\n'
          "author: 'O''Brien'\n"
          'mode: bogus\n'
          'width: bogus\n'
          'domain: bogus\n'
          'complexDisplay: bogus\n'
          '---\n\n'
          'Hello\n';
      final parsed = NotebookDocument()..loadFromMarkdown(mdWithEscapes);
      check(parsed.frontmatter.title).equals('Line1\nLine2\r\t\\\\x');
      check(parsed.frontmatter.author).equals("O'Brien");
      check(parsed.frontmatter.mode).equals(NotebookMode.notebook);
      check(parsed.frontmatter.width).equals(NotebookWidth.editorial);
      check(parsed.environment.settings.domain).equals(VariableDomain.complex);
      check(parsed.environment.settings.complexDisplay)
          .equals(ComplexDisplayMode.rectangular);

      // No-op markDependentsStale when nothing changed
      parsed.markDependentsStale();

      // Tombstones serialize & restore in toJson/loadFromJson + applyCellProgress on MarkdownCell
      final doc = NotebookDocument();
      final mCell = doc.insertMathCell('a := 42')
        ..value = ExprValue(IntegerNumber.of(42));
      doc.insertMathCell('r[${mCell.id}] + 1').referencedResults = {mCell.id};
      final mdCell = doc.insertMarkdownCell('Old');
      doc.deleteCell(mCell.uid);
      final json = doc.toJson();
      final restored = NotebookDocument()..loadFromJson(json);
      check(restored.lookupResult(mCell.id))
          .equals(ExprValue(IntegerNumber.of(42)));
      restored.applyCellProgress(
        MarkdownCell(uid: mdCell.uid, source: 'Updated').toJson(),
      );
      check((restored.cellByUid(mdCell.uid)! as MarkdownCell).source)
          .equals('Updated');
    });

    test('covers NablaValue equality, IntervalSet point formatting, valueToExprList, and serialization edge cases', () {
      // IntervalSetValue point formatting (lo == hi inclusive)
      final ptIv = IntervalSetValue('x', [
        VariableBounds(
          lower: IntegerNumber.of(3),
          lowerInclusive: true,
          upper: IntegerNumber.of(3),
          upperInclusive: true,
        ),
      ]);
      check(ptIv.toMathMl()).contains('<mo>=</mo>');
      check(ptIv.toLatex()).equals('x = 3');

      // PlotLayerValue, ControlGroupValue, ErrorValue equality
      final layerVal = PlotLayerValue(
        CurvePlotLayer(
          distribution: DistributionValue(DistributionKind.normal, [
            ExprValue(IntegerNumber.zero),
            ExprValue(IntegerNumber.one),
          ]),
        ),
      );
      check(layerVal == PlotLayerValue(layerVal.layer)).isTrue;
      check(valueFromJson(valueToJson(layerVal))).equals(layerVal);

      const ctrl1 = SliderValue(
        key: 'k',
        min: 0,
        max: 1,
        step: 0.1,
        defaultValue: 0.5,
        value: 0.5,
      );
      const grpA = ControlGroupValue([ctrl1]);
      const grpB = ControlGroupValue([ctrl1]);
      check(grpA == grpB).isTrue;

      const errA = ErrorValue('msg', offset: 1, suggestion: 'fix', source: 's');
      const errB = ErrorValue('msg', offset: 1, suggestion: 'fix', source: 's');
      check(errA == errB).isTrue;
      check(valueFromJson(valueToJson(errA))).equals(errA);

      // valueToExprList with ListValue of ExprValue
      check(
        valueToExprList(
          ListValue([
            ExprValue(IntegerNumber.one),
            ExprValue(IntegerNumber.two),
          ]),
        ),
      ).deepEquals([IntegerNumber.one, IntegerNumber.two]);

      // Default is3d is false; unknown NablaValue type & bad expr throw
      final plotFallback = valueFromJson({
        'type': 'plot',
        'layers': <Object?>[],
        'variable': 'x',
        'minX': -1.0,
        'maxX': 1.0,
      }) as PlotValue;
      check(plotFallback.is3d).isFalse;
      check(() => valueFromJson({'type': 'bogusType'}))
          .throws<FormatException>();
      check(
        () => valueFromJson({
          'type': 'expr',
          'expr': {'k': 'bogus'},
        }),
      ).throws<FormatException>();
      check(
        () => valueFromJson({
          'type': 'series',
          'variable': 'x',
          'point': 0,
          'order': 'x',
          'coefficients': <String, Object?>{},
        }),
      ).throws<FormatException>();
      final psWithExprOrder = valueFromJson({
        'type': 'series',
        'variable': 'x',
        'point': 0,
        'order': '1 + 2',
        'coefficients': <String, Object?>{},
      });
      check(psWithExprOrder).isA<SeriesValue>();
    });

    test('renders PlotSvg edge cases (step fill, discontinuity fill, log clamp, labeled markers, flat bounds, empty 3D)', () {
      final eval = NablaEvaluator();

      // Step curve with fill + discontinuity with fill + log scale clamping non-positive x
      final stepFill =
          eval
                  .evaluate(
                    "plot([curve(PoissonDistribution(3), curve: 'cdf', fill: true), curve(1 / x, fill: true)], x: -2..5)",
                  )
                  .value
              as PlotValue;
      check(renderPlotToSvg(stepFill)).contains('<svg');

      final logClamp =
          eval.evaluate("plot(x^2, x: -2..5, xScale: 'log')").value
              as PlotValue;
      check(renderPlotToSvg(logClamp)).contains('<svg');

      // Labeled point markers via extrema(...)
      final extPlot =
          eval
                  .evaluate(
                    'plot([x^3 - 3*x, scatter(extrema(x^3 - 3*x, x))], x: -3..3)',
                  )
                  .value
              as PlotValue;
      check(renderPlotToSvg(extPlot)).contains('<text');

      // Flat y bounds (constant function) + single-point scatter (degenerate x/y bounds)
      final flatPlot = eval.evaluate('plot(5, x: 0..2)').value as PlotValue;
      check(renderPlotToSvg(flatPlot)).contains('<svg');
      final singleScatter =
          eval.evaluate('plot(scatter([2], [3]))').value as PlotValue;
      check(renderPlotToSvg(singleScatter)).contains('<svg');

      // Empty 2D plot & empty 3D plot (NaN everywhere)
      const empty2d = PlotValue(
        is3d: false,
        layers: [],
        variable: 'x',
        minX: -1,
        maxX: 1,
      );
      check(renderPlotToSvg(empty2d)).contains('<svg');
      final empty3d =
          eval
                  .evaluate(
                    'plot3D(surface(sqrt(-x^2 - y^2 - 1), [x, y], grid: 12), x: -1..1, y: -1..1)',
                  )
                  .value
              as PlotValue;
      check(renderPlotToSvg(empty3d)).contains('</svg>');

      // ScalarField with custom gridSize and inferred second variable
      final hm =
          eval.evaluate('plot(scalarField(a + b, grid: 20))').value
              as PlotValue;
      check(renderPlotToSvg(hm)).contains('<svg');

      // Discrete distribution plotted on explicit positive domain
      final discreteRange =
          eval.evaluate('plot(BinomialDistribution(5, 0.5), x: 1..4)').value
              as PlotValue;
      check(renderPlotToSvg(discreteRange)).contains('<svg');

      // ControlGroupValue hashCode and NotebookFrontmatter copyWith default fallbacks
      const cg1 = ControlGroupValue([
        SliderValue(
          key: 'a',
          label: 'a',
          min: 0,
          max: 10,
          step: 1,
          value: 2,
          defaultValue: 2,
        ),
        ToggleValue(key: 'b', label: 'b', value: true, defaultValue: true),
      ]);
      final cg2 = ControlGroupValue(cg1.controls);
      check(cg1.hashCode).equals(cg2.hashCode);
      final fmDefault = const NotebookFrontmatter(
        title: 'Title',
        description: 'Desc',
        author: 'Author',
      ).copyWith();
      check(fmDefault.title).equals('Title');
      check(fmDefault.description).equals('Desc');
      check(fmDefault.author).equals('Author');
    });

    test('escapes all LaTeX special characters consistently across values and exporter', () {
      const sample = r'\a{b} #1 $5 50% & x_0 x^2 ~y';
      const expected =
          r'\textbackslash{}a\{b\} \#1 \$5 50\% \& x\_0 x\textasciicircum{}2 \textasciitilde{}y';
      check(escapeLatexText(sample)).equals(expected);
      check(const StringValue(sample).toLatex()).equals('\\text{$expected}');
      check(const InfoValue(sample).toLatex()).equals('\\text{$expected}');
      check(const ErrorValue(sample).toLatex()).equals('\\text{$expected}');
      final doc = NotebookDocument()..loadFromMarkdown('Inline `x^2 ~ y`.');
      final tex = NotebookExporter.toLatex(doc);
      check(tex).contains(r'\texttt{x\textasciicircum{}2 \textasciitilde{} y}');
    });

    test(
      'preserves URL characters in LaTeX href while escaping TeX delimiters',
      () {
        final doc = NotebookDocument()
          ..loadFromMarkdown(
            r'See [a & ~c^2](https://example.com/~user/a_b?x=1&y=2^3&q=50%20off#sec_1), [braces](https://example.com/a{b}\c), and [doc](<https://example.com/my file.pdf>).',
          );
        final tex = NotebookExporter.toLatex(doc);
        check(tex).contains(
          r'\href{https://example.com/~user/a_b?x=1&y=2^3&q=50\%20off\#sec_1}{a \& \textasciitilde{}c\textasciicircum{}2}',
        );
        check(tex)
            .contains(r'\href{https://example.com/a\%7Bb\%7D\%5Cc}{braces}');
        check(tex).contains(r'\href{https://example.com/my\%20file.pdf}{doc}');
      },
    );

    test('escapes PlotValue canonical text in LaTeX without breaking on pipe characters', () {
      final doc = NotebookDocument();
      final cell = doc.insertMathCell(
        "plot([curve(sin(x), label: 'a | b_1')])",
      );
      cell.value = const PlotValue(
        is3d: false,
        variable: 'x',
        minX: -1,
        maxX: 1,
        layers: [CurvePlotLayer(label: 'a | b_1')],
      );
      final tex = NotebookExporter.toLatex(doc);
      check(tex)
          .contains(r'\textit{Plot: }\texttt{plot([a | b\_1], x: -1..1)}');
      check(tex.contains(r'\verb|')).isFalse;
    });

    test('omits hide-code cells with empty StringValue output in HTML and LaTeX export', () {
      final doc = NotebookDocument();
      doc.insertMathCell("if(false, 1, '')")
        ..hideCode = true
        ..value = const StringValue('');
      final html = NotebookExporter.toHtml(doc);
      check(html.contains('nb-output')).isFalse;
      final tex = NotebookExporter.toLatex(doc);
      check(tex.contains(r'\text{}')).isFalse;
    });

    test(
      'propagates xLabel/yLabel and auto-pads Y bounds on scatter plots',
      () {
        const plot = PlotValue(
          is3d: false,
          xLabel: 'W₁₁',
          yLabel: 'W₂₂',
          variable: 'x',
          minX: 1,
          maxX: 3,
          minY: 2,
          maxY: 4,
          layers: [
            ScatterPlotLayer(is3d: false, xs: [1.0, 3.0], ys: [2.0, 4.0]),
          ],
        );
        final scene = buildPlotScene2D(plot);
        check(scene.xAxis.label).equals('W₁₁');
        check(scene.yAxis.label).equals('W₂₂');

        // Degenerate constant-Y / single-point scatter must keep valid positive Y span
        const flat = PlotValue(
          is3d: false,
          variable: 'x',
          yLabel: 'y',
          minX: 1,
          maxX: 3,
          layers: [
            ScatterPlotLayer(
              is3d: false,
              xs: [1.0, 2.0, 3.0],
              ys: [5.0, 5.0, 5.0],
            ),
          ],
        );
        final flatScene = buildPlotScene2D(flat);
        final flatBounds = flatScene.computeBounds();
        check(flatBounds).isNotNull();
        check(flatBounds!.isValid).isTrue;
        check(flatBounds.ySpan).isGreaterThan(0.0);
        final flatSvg = renderPlotToSvg(flat);
        check(flatSvg).contains('<svg ');
        check(flatSvg.contains('NaN')).isFalse;
      },
    );

    test('evaluates empirical frequencies for sample scalarField plots', () {
      const discrete = PlotValue(
        is3d: false,
        variable: 'k₁',
        yVariable: 'k₂',
        xLabel: 'k₁',
        yLabel: 'k₂',
        minX: 0,
        maxX: 4,
        minY: 0,
        maxY: 4,
        layers: [
          ScalarFieldPlotLayer(
            xs: [1.0, 1.0, 1.0, 3.0],
            ys: [2.0, 2.0, 2.0, 0.0],
            minX: 0,
            maxX: 4,
            minY: 0,
            maxY: 4,
          ),
        ],
      );
      final scene = buildPlotScene2D(
        discrete,
        lazyFields: false,
        fieldCols: 16,
        fieldRows: 16,
      );
      check(scene.xAxis.label).equals('k₁');
      check(scene.yAxis.label).equals('k₂');
      check(scene.xAxis.isInteger).isTrue;
      final field = scene.datasets.single as Field2DDataset;
      check(field.evaluator!(1.0, 2.0).scalar).isCloseTo(0.75, 1e-12);
      check(field.evaluator!(3.0, 0.0).scalar).isCloseTo(0.25, 1e-12);
      check(field.evaluator!(0.0, 0.0).scalar).isCloseTo(0.0, 1e-12);

      const continuous = PlotValue(
        is3d: false,
        variable: 'x₁',
        yVariable: 'x₂',
        minX: 0,
        maxX: 2,
        minY: 0,
        maxY: 2,
        layers: [
          ScalarFieldPlotLayer(
            xs: [0.25, 0.3, 1.75, 1.8],
            ys: [0.25, 0.3, 1.75, 1.8],
            minX: 0,
            maxX: 2,
            minY: 0,
            maxY: 2,
          ),
        ],
      );
      final contScene = buildPlotScene2D(
        continuous,
        lazyFields: false,
        fieldCols: 16,
        fieldRows: 16,
      );
      check(contScene.xAxis.isInteger).isFalse;
      final contField = contScene.datasets.single as Field2DDataset;
      check(contField.evaluator!(0.25, 0.25).scalar).isGreaterThan(0.0);
      check(contField.evaluator!(0.25, 1.75).scalar).equals(0.0);
    });

    test('detects floating-point complex numbers in NablaValue.isExact', () {
      check(
        ExprValue(ComplexNumber(const RealNumber(1.5), const RealNumber(2.5)))
            .isExact,
      ).isFalse;
      check(
        ExprValue(ComplexNumber(IntegerNumber.one, IntegerNumber.two)).isExact,
      ).isTrue;
      check(
        ExprValue(
          Add.of([
            const Variable('x'),
            ComplexNumber(const RealNumber(0.0), const RealNumber(2.5)),
          ]),
        ).isExact,
      ).isFalse;
    });

    test('preserves ODE solver steps and labels in PlotValue', () {
      final eval = NablaEvaluator();
      final defaultPlot =
          eval
                  .evaluate('plot(ode(-y, y, t, initialValue: 1, range: 0..2))')
                  .value
              as PlotValue;
      final defaultScene = buildPlotScene2D(defaultPlot);
      check(defaultScene.datasets.length).equals(1);
      final defaultLabel = defaultScene.datasets.single.label;
      check(defaultLabel).contains('Dormand-Prince 45');

      final steppedPlot =
          eval
                  .evaluate(
                    "plot(ode(y * (1 - y), y, t, initialValue: 0.2, range: 0..8, method: 'rk4', stepSize: 0.25, showSteps: true))",
                  )
                  .value
              as PlotValue;
      final roundTrip = valueFromJson(valueToJson(steppedPlot)) as PlotValue;
      final odeLayer = roundTrip.layers.single as OdePlotLayer;
      check(odeLayer.showSteps).isTrue;
      check(odeLayer.method).equals('rk4');
      check(odeLayer.stepXs).isNotNull().length.equals(33);
      check(odeLayer.stepYs).isNotNull().length.equals(33);
      check(roundTrip).equals(steppedPlot);
      check(roundTrip.hashCode).equals(steppedPlot.hashCode);

      final scene = buildPlotScene2D(steppedPlot);
      check(scene.datasets.length).equals(2);
      check(scene.datasets[0].label).equals('y(t) (RK4)');
      final stepDataset = scene.datasets[1] as Points2DDataset;
      check(stepDataset.label).equals('ODE steps');
      check(stepDataset.xs.length).equals(33);
      check(stepDataset.ys.length).equals(33);
      final svg = renderPlotToSvg(steppedPlot);
      check(svg).contains('<circle');
    });

    test(
      'round-trips PlotLayer opacity 1.0 losslessly across all layer types',
      () {
        final eval = NablaEvaluator();
        final opaqueLayers = [
          'scatter([[0, 0], [1, 1]], opacity: 1)',
          'histogram([1, 2, 2, 3], opacity: 1)',
          'plane(z = 1, opacity: 1)',
          'box(-1..1, -1..1, -1..1, opacity: 1)',
          'sphere(1, opacity: 1)',
          'scatter3D([[0, 0, 0], [1, 1, 1]], opacity: 1)',
          'histogram3D([0, 1], [0, 1], opacity: 1)',
        ];
        for (final src in opaqueLayers) {
          final layer = eval.evaluate(src).value as PlotLayerValue;
          check(layer.layer.opacity, because: src).equals(1.0);
          final roundTrip = valueFromJson(valueToJson(layer)) as PlotLayerValue;
          check(roundTrip.layer.opacity, because: src).equals(1.0);
          check(roundTrip, because: src).equals(layer);
        }
      },
    );

    test('assigns consecutive palette colors to real curves and propagates vector scale, histogram stroke, and 3D point shapes', () {
      final eval = NablaEvaluator();
      final multi =
          eval.evaluate('plot([sin(x), cos(x), x], x: -1..1)').value
              as PlotValue;
      final scene = buildPlotScene2D(multi);
      check(scene.datasets.length).equals(3);
      check((scene.datasets[0] as Function2DDataset).color)
          .equals(defaultGraphPalette[0]);
      check((scene.datasets[1] as Function2DDataset).color)
          .equals(defaultGraphPalette[1]);
      check((scene.datasets[2] as Function2DDataset).color)
          .equals(defaultGraphPalette[2]);

      final vf =
          eval
                  .evaluate(
                    'plot(vectorField([1, 1], [x, y], grid: 4, scale: 2.0), x: 0..10, y: 0..1)',
                  )
                  .value
              as PlotValue;
      final vfScene = buildPlotScene2D(vf);
      check((vfScene.datasets.single as Field2DDataset).scale).equals(2.0);
      check(renderPlotToSvg(vf)).contains('<polygon points=');

      final hist =
          eval
                  .evaluate(
                    "plot(histogram([1, 2, 2, 3, 4], bins: 4, stroke: '#111111'))",
                  )
                  .value
              as PlotValue;
      final histScene = buildPlotScene2D(hist);
      check((histScene.datasets.single as Function2DDataset).stroke)
          .equals('#111111');
      check(renderPlotToSvg(hist)).contains('stroke="#111111"');

      for (final (shape, expectedTag) in [
        ('square', '<rect '),
        ('diamond', '<polygon points='),
        ('triangle', '<polygon points='),
        ('cross', '<g stroke='),
      ]) {
        final p3 =
            eval
                    .evaluate(
                      "plot3D(scatter3D([[0, 0, 0], [1, 1, 1]], shape: '$shape'))",
                    )
                    .value
                as PlotValue;
        check(
          renderPlotToSvg(p3),
          because: 'shape=$shape',
        ).contains(expectedTag);
      }
    });

    test('preserves partial explicit 3D bounds, multi-layer 3D auto-bounds, and autoX 2D padding', () {
      final eval = NablaEvaluator();

      // Partial z: on plot3D(sphere(5)) must preserve sphere's auto X/Y bounds.
      final sphereZ =
          eval.evaluate('plot3D(sphere(5), z: -10..10)').value as PlotValue;
      check(sphereZ.autoX).isTrue;
      check(sphereZ.autoY).isTrue;
      check(valueFromJson(valueToJson(sphereZ))).equals(sphereZ);
      final sphereBounds = buildPlotScene3D(sphereZ)!.computeBounds()!;
      check(sphereBounds.xMin).isCloseTo(-5.0, 0.2);
      check(sphereBounds.xMax).isCloseTo(5.0, 0.2);
      check(sphereBounds.yMin).isCloseTo(-5.0, 0.2);
      check(sphereBounds.yMax).isCloseTo(5.0, 0.2);
      check(sphereBounds.zMin).equals(-10.0);
      check(sphereBounds.zMax).equals(10.0);

      // Partial x:/y: on plot3D(scatter3D(...)) must be honored without z:.
      final scatterXY =
          eval
                  .evaluate(
                    'plot3D(scatter3D([[1, 2, 3], [2, 3, 7]]), x: -5..5, y: -6..6)',
                  )
                  .value
              as PlotValue;
      final scatterBounds = buildPlotScene3D(scatterXY)!.computeBounds()!;
      check(scatterBounds.xMin).equals(-5.0);
      check(scatterBounds.xMax).equals(5.0);
      check(scatterBounds.yMin).equals(-6.0);
      check(scatterBounds.yMax).equals(6.0);
      check(scatterBounds.zMin).equals(3.0);
      check(scatterBounds.zMax).equals(7.0);

      // Layer-level z: on vectorField3D must not be skipped when x:/y: are explicit,
      // and must not lock scene Z bounds when plot3D() omits z:.
      final vfZ =
          eval
                  .evaluate(
                    'plot3D(vectorField3D([-y, x, z], [x, y, z], z: -5..5, grid: 3), x: -2..2, y: -2..2)',
                  )
                  .value
              as PlotValue;
      check(vfZ.minZ).equals(-5.0);
      check(vfZ.maxZ).equals(5.0);
      check(vfZ.autoZ).isTrue;
      check(valueFromJson(valueToJson(vfZ))).equals(vfZ);

      final vfWithSphere =
          eval
                  .evaluate(
                    'plot3D([vectorField3D([-y, x, z], [x, y, z], x: -1..1, y: -1..1, z: -1..1, grid: 3), sphere(5)])',
                  )
                  .value
              as PlotValue;
      check(vfWithSphere.autoZ).isTrue;
      final vfSphereBounds = buildPlotScene3D(vfWithSphere)!.computeBounds()!;
      check(vfSphereBounds.zMin).isCloseTo(-5.0, 0.2);
      check(vfSphereBounds.zMax).isCloseTo(5.0, 0.2);

      // Multi-layer surface bounds union instead of only taking first layer.
      final multiSurf =
          eval
                  .evaluate(
                    'plot3D([surface(x^2 + y^2, [x, y], x: -1..1, y: -1..1), surface(-x^2 - y^2, [x, y], x: -5..5, y: -4..4)])',
                  )
                  .value
              as PlotValue;
      check(multiSurf.minX).equals(-5.0);
      check(multiSurf.maxX).equals(5.0);
      check(multiSurf.minY).equals(-4.0);
      check(multiSurf.maxY).equals(4.0);

      // Auto-bounded 2D scatter leaves xAxis.min/max null so renderers add horizontal margin.
      final autoScatter =
          eval.evaluate('plot(scatter([1, 2, 3], [1, 4, 9]))').value
              as PlotValue;
      check(autoScatter.autoX).isTrue;
      final autoScene = buildPlotScene2D(autoScatter);
      check(autoScene.xAxis.min).isNull;
      check(autoScene.xAxis.max).isNull;
      final fixedScatter =
          eval.evaluate('plot(scatter([1, 2, 3], [1, 4, 9]), x: 0..4)').value
              as PlotValue;
      check(fixedScatter.autoX).isFalse;
      final fixedScene = buildPlotScene2D(fixedScatter);
      check(fixedScene.xAxis.min).equals(0.0);
      check(fixedScene.xAxis.max).equals(4.0);

      // Right-axis horizontal reference line and band round-trip and bind to y2.
      final dualRef =
          eval
                  .evaluate(
                    "plot([curve(NormalDistribution(0, 1)), curve(NormalDistribution(0, 1), curve: 'cdf', axis: 'right'), horizontal(0.5, axis: 'right', label: 'Median'), horizontal(0.25..0.75, axis: 'right', label: 'IQR')], x: -3..3)",
                  )
                  .value
              as PlotValue;
      check(valueFromJson(valueToJson(dualRef))).equals(dualRef);
      final dualScene = buildPlotScene2D(dualRef);
      check(dualScene.y2Axis).isNotNull();
      check(dualScene.references.single.yAxis).equals(YAxisSide.right);
      check(dualScene.bands.single.yAxis).equals(YAxisSide.right);
      final dualSvg = renderPlotToSvg(dualRef);
      check(dualSvg).contains('Median');
      check(dualSvg).contains('IQR');

      // Reference-only right axis must not fall into isProbLike (0..1.05) due
      // to +/-infinity defaults, must survive empty-dataset pruning, and must
      // render y2 ticks/label in SVG export.
      final refOnlyRight =
          eval
                  .evaluate(
                    "plot([sin(x), horizontal(5, axis: 'right', label: 'Target')], x: -3..3, y2Label: 'Scale')",
                  )
                  .value
              as PlotValue;
      final refOnlyScene = buildPlotScene2D(refOnlyRight);
      check(refOnlyScene.y2Axis).isNotNull();
      check(refOnlyScene.y2Axis!.min).isNotNull().isLessThan(5.0);
      check(refOnlyScene.y2Axis!.max).isNotNull().isGreaterThan(5.0);
      final refOnlySvg = renderPlotToSvg(refOnlyRight);
      check(refOnlySvg).contains('Target');
      check(refOnlySvg).contains('Scale');

      final prunedRight =
          eval
                  .evaluate(
                    "plot([sin(x), curve(ln(-1 - x^2), x), horizontal(0.5, axis: 'right')], x: -3..3)",
                  )
                  .value
              as PlotValue;
      final prunedScene = buildPlotScene2D(prunedRight);
      check(prunedScene.y2Axis).isNotNull();

      // Log-scale SVG export must never emit NaN or Infinity for filled curves,
      // parametric/polyline paths, shapes, or reference bands crossing <= 0.
      final logMixed =
          eval
                  .evaluate(
                    "plot([curve(exp(-x), x, fill: true), parametric([cos(t), exp(-t)], t, range: 0..2*pi), circle(1, center: [0, 1]), vertical(-1..2, label: 'Band'), vertical(-2, label: 'Skip'), horizontal(-1..1, label: 'HBand')], x: 0.1..5, xScale: 'log', yScale: 'log')",
                  )
                  .value
              as PlotValue;
      final logSvg = renderPlotToSvg(logMixed);
      check(logSvg.contains('NaN')).isFalse;
      check(logSvg.contains('Infinity')).isFalse;
      check(logSvg).contains('<path d="M');
    });
  });
}
