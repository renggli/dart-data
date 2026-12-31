import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

import '../../../web/notebook/src/engine/evaluator.dart';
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
        ..assignedSymbol = 'a';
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
        ..assignedSymbol = 'v';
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

    test('round-trips math fence hide and silent modifiers across Markdown, JSON, and export', () {
      const md = '''
# Demo

```math silent
a := 2
```

```math hide
plot(sin(a*x), x, x: 0..pi)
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
      check(mathCells[0].silent).isTrue;
      check(mathCells[0].hideInput).isTrue;
      check(mathCells[1].silent).isFalse;
      check(mathCells[1].hideInput).isTrue;
      check(mathCells[2].silent).isFalse;
      check(mathCells[2].hideInput).isFalse;

      final exportedMd = doc.toMarkdown();
      check(exportedMd).contains('```math silent\na := 2\n```');
      check(exportedMd).contains('```math hide\nplot(sin(a*x)');

      final restored = NotebookDocument()..loadFromJson(doc.toJson());
      final restoredMath = restored.cells.whereType<MathCell>().toList();
      check(restoredMath[0].silent).isTrue;
      check(restoredMath[1].hideInput).isTrue;

      final html = NotebookExporter.toHtml(doc, title: 'Mods');
      check(html.contains('a := 2')).isFalse;
      check(html.contains('plot(sin(a*x)')).isFalse;
      check(html).contains('<figure class="output-plot">');
      check(html).contains('a + 1');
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
  });
}
