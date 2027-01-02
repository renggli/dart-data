@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';
import 'package:web/web.dart' as web;

import '../../../web/nabla/src/engine/commands.dart';
import '../../../web/nabla/src/model/environment.dart';
import '../../../web/nabla/src/model/examples.dart';
import '../../../web/nabla/src/model/help_docs.dart';
import '../../../web/nabla/src/model/notebook.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/nabla/src/ui/app.dart';
import '../../../web/nabla/src/ui/chips.dart';
import '../../../web/nabla/src/ui/control_view.dart';
import '../../../web/nabla/src/ui/find_bar.dart';
import '../../../web/nabla/src/ui/help.dart';
import '../../../web/nabla/src/ui/left_sidebar.dart';
import '../../../web/nabla/src/ui/markdown_cell_view.dart';
import '../../../web/nabla/src/ui/math_cell_view.dart';
import '../../../web/nabla/src/ui/notebook_view.dart';
import '../../../web/nabla/src/ui/palette.dart';
import '../../../web/nabla/src/ui/persistence.dart';
import '../../../web/nabla/src/ui/plot_view.dart';
import '../../../web/nabla/src/ui/shortcuts.dart';
import '../../../web/nabla/src/ui/ui_helpers.dart';
import '../../../web/nabla/src/worker/engine_client.dart';
import '../../../web/shared/graph/model/axis.dart';
import '../../../web/shared/graph/model/dataset_2d.dart';
import '../../../web/shared/graph/model/dataset_3d.dart';
import '../../../web/shared/graph/model/style.dart';
import '../../../web/shared/graph/render/renderer_3d.dart';
import '../../../web/shared/graph/sampling/sampler_3d.dart';
import '../../../web/shared/graph/ui/graph_widget.dart';

void main() {
  final registry = CommandRegistry();

  MathCellView buildMathView(MathCell cell, Environment env) => MathCellView(
    cell: cell,
    environment: env,
    registry: registry,
    isFocused: false,
    onFocus: ({int? caretOffset}) {},
    onRun: (_, {required advance, required approximate}) {},
    onControlChanged: (_, _, {required recordUndo}) {},
    onInsertFollowUp: (_) {},
    onMoveUp: () {},
    onMoveDown: () {},
    onDuplicate: () {},
    onConvertToText: () {},
    onDelete: () {},
    onBlurExit: () {},
  );

  group('MathCellView', () {
    test('renders MathML, ErrorValue, and TableValue DOM', () {
      final env = Environment();

      final exprCell = MathCell(
        uid: 'm1',
        source: 'x^2 + 1',
        id: 1,
        value: ExprValue(Expr.parse('x^2 + 1')),
      );
      final exprView = buildMathView(exprCell, env);
      check(exprView.root.querySelector('.nb-output-math math')).isNotNull();
      exprView.dispose();

      final errCell = MathCell(
        uid: 'm2',
        source: 'bad(',
        id: 2,
        value: const ErrorValue(
          'Syntax error',
          suggestion: 'Close parenthesis',
        ),
      );
      final errView = buildMathView(errCell, env);
      final errEl = errView.root.querySelector('.nb-output-error');
      check(errEl).isNotNull();
      check(errEl!.textContent).isNotNull().contains('Syntax error');
      errView.dispose();

      final df = DataFrame.fromColumns({
        'dept': ['Eng', 'Sales'],
        'salary': [120.0, 90.0],
      });
      final tableCell = MathCell(
        uid: 'm3',
        source: 'df',
        id: 3,
        value: TableValue(df),
      );
      final tableView = buildMathView(tableCell, env);
      check(tableView.root.querySelectorAll('.nb-table th').length).equals(2);
      check(tableView.root.querySelectorAll('.nb-table tbody tr').length)
          .equals(2);
      check(tableView.root.querySelector('.nb-table-meta')?.textContent)
          .equals('2 rows × 2 cols');
      tableView.dispose();
    });

    test('renders PlotView for curve, scatter, and histogram layers', () {
      final plots = [
        PlotValue(
          is3d: false,
          layers: [CurvePlotLayer(expr: Expr.parse('sin(x)'), label: 'sin(x)')],
          variable: 'x',
          minX: -3.14,
          maxX: 3.14,
          showGrid: false,
        ),
        const PlotValue(
          is3d: false,
          layers: [
            ScatterPlotLayer(is3d: false, xs: [1, 2, 3], ys: [2, 4, 6]),
          ],
          variable: 'x',
          minX: 1,
          maxX: 3,
          minY: 2,
          maxY: 6,
        ),
        const PlotValue(
          is3d: false,
          layers: [
            HistogramPlotLayer(is3d: false, xs: [1, 2, 2, 3, 4, 5], bins: 4),
          ],
          variable: 'x',
          minX: 1,
          maxX: 5,
        ),
        const PlotValue(
          is3d: false,
          layers: [
            ScatterPlotLayer(
              is3d: false,
              xs: [1, 10, 100],
              ys: [1, 100, 10000],
            ),
          ],
          variable: 'x',
          minX: 1,
          maxX: 100,
          minY: 1,
          maxY: 10000,
          logX: true,
          logY: true,
        ),
        PlotValue(
          is3d: false,
          layers: [
            CurvePlotLayer(
              expr: Expr.parse('exp(-x)'),
              variable: 'x',
              fill: true,
            ),
            ParametricPlotLayer(
              is3d: false,
              expressions: [Expr.parse('cos(t)'), Expr.parse('exp(-t)')],
              variables: const ['t'],
              rangeMins: const [0.0],
              rangeMaxs: const [6.283185307179586],
            ),
            const ReferencePlotLayer(
              isVertical: true,
              min: -1.0,
              max: 2.0,
              label: 'Band',
            ),
            const ReferencePlotLayer(
              isVertical: false,
              value: 0.5,
              yAxis: 'right',
              label: 'RightRef',
            ),
          ],
          variable: 'x',
          minX: 0.1,
          maxX: 5.0,
          logX: true,
          logY: true,
        ),
        PlotValue(
          is3d: true,
          layers: [
            const SpherePlotLayer(
              cx: 0,
              cy: 0,
              cz: 0,
              radius: 1.0,
              wireframe: true,
              opacity: 1.0,
            ),
            VectorFieldPlotLayer(
              is3d: true,
              expressions: [
                Expr.parse('-y'),
                Expr.parse('x'),
                Expr.parse('0.5'),
              ],
              variables: const ['x', 'y', 'z'],
              grid: 3,
            ),
            const ScatterPlotLayer(
              is3d: true,
              xs: [0, 1],
              ys: [0, 1],
              zs: [0, 1],
              colorValues: [0, 1],
              colormap: 'plasma',
              sizes: [4, 7],
            ),
          ],
          variable: 'x',
          minX: -2,
          maxX: 2,
          minY: -2,
          maxY: 2,
          minZ: -2,
          maxZ: 2,
        ),
        const PlotValue(
          is3d: true,
          layers: [
            BoxPlotLayer(
              xMin: -1.5,
              xMax: 1.5,
              yMin: -1.5,
              yMax: 1.5,
              zMin: -1.5,
              zMax: 1.5,
              opacity: 0.2,
              wireframe: true,
              color: '#64748b',
              label: 'Bounds',
            ),
            SpherePlotLayer(
              cx: 0,
              cy: 0,
              cz: 0,
              radius: 1.0,
              color: '#3b82f6',
              opacity: 0.85,
              label: 'Unit Sphere',
            ),
            ScatterPlotLayer(
              is3d: true,
              xs: [1, 0, 0],
              ys: [0, 1, 0],
              zs: [0, 0, 1],
              color: '#ef4444',
              sizes: [6, 6, 6],
              labels: ['+x', '+y', '+z'],
              label: 'Poles',
            ),
          ],
          variable: 'x',
          minX: -1.5,
          maxX: 1.5,
          minY: -1.5,
          maxY: 1.5,
          minZ: -1.5,
          maxZ: 1.5,
          equalAspect: true,
          title: 'Equal-Aspect 3D Box, Sphere & Depth-Tested Markers',
        ),
      ];

      for (final p in plots) {
        final pv = PlotView(p);
        web.document.body?.append(pv.root);
        check(pv.root.querySelector('.graph-root')).isNotNull();
        pv.root.remove();
        pv.dispose();
      }

      // Toggle legend item visibility on the translucent box + sphere scene.
      final pv = PlotView(plots.last);
      web.document.body?.append(pv.root);
      try {
        final legendButtons = pv.root.querySelectorAll('.graph-legend-item');
        check(legendButtons.length).equals(3);
        for (var i = 0; i < legendButtons.length; i++) {
          (legendButtons.item(i)! as web.HTMLElement).click();
        }
        for (var i = 0; i < legendButtons.length; i++) {
          (legendButtons.item(i)! as web.HTMLElement).click();
        }
      } finally {
        pv.root.remove();
        pv.dispose();
      }
    });
  });

  group('ControlView', () {
    test('renders slider, input, toggle, and select and updates in place', () {
      const initial = ControlGroupValue([
        SliderValue(
          key: 'a',
          min: 0,
          max: 10,
          step: 1,
          defaultValue: 2,
          value: 2,
          label: 'a',
        ),
        InputValue(
          key: 'b',
          defaultSource: 'pi',
          source: 'pi',
          evaluated: ExprValue(Constant.pi),
          label: 'b',
        ),
        ToggleValue(key: 'c', defaultValue: false, value: false, label: 'c'),
        SelectValue(
          key: 'd',
          options: [StringValue('rk4'), StringValue('radau5')],
          defaultIndex: 0,
          selectedIndex: 0,
          label: 'd',
        ),
      ]);

      final cv = ControlView(
        initial,
        digits: 6,
        onChanged: (_, _, {required recordUndo}) {},
      );
      final firstRow = cv.root.children.item(0);
      check(cv.root.querySelector('input[type="range"]')).isNotNull();
      check(cv.root.querySelector('input[type="text"]')).isNotNull();
      check(cv.root.querySelector('input[type="checkbox"]')).isNotNull();
      final selectEl = cv.root.querySelector('select.nb-ctrl-select');
      check(selectEl).isNotNull();
      check(selectEl!.classList.contains('custom-select')).isTrue;
      final resetButtons = cv.root.querySelectorAll('button.nb-ctrl-reset');
      check(resetButtons.length).equals(4);
      for (var i = 0; i < resetButtons.length; i++) {
        final btn = resetButtons.item(i)! as web.HTMLButtonElement;
        check(btn.hasAttribute('hidden')).isFalse;
        check(btn.disabled).isTrue;
      }

      const updated = ControlGroupValue([
        SliderValue(
          key: 'a',
          min: 0,
          max: 10,
          step: 1,
          defaultValue: 2,
          value: 5,
          label: 'a',
        ),
        InputValue(
          key: 'b',
          defaultSource: 'pi',
          source: 'pi',
          evaluated: ExprValue(Constant.pi),
          label: 'b',
        ),
        ToggleValue(key: 'c', defaultValue: false, value: true, label: 'c'),
        SelectValue(
          key: 'd',
          options: [StringValue('rk4'), StringValue('radau5')],
          defaultIndex: 0,
          selectedIndex: 1,
          label: 'd',
        ),
      ]);

      check(cv.tryUpdateInPlace(updated, digits: 6)).isTrue;
      check(cv.root.children.item(0)).equals(firstRow);
      check((resetButtons.item(0)! as web.HTMLButtonElement).disabled).isFalse;
      check((resetButtons.item(1)! as web.HTMLButtonElement).disabled).isTrue;
      check((resetButtons.item(2)! as web.HTMLButtonElement).disabled).isFalse;
      check((resetButtons.item(3)! as web.HTMLButtonElement).disabled).isFalse;
      check(
        (cv.root.querySelector('input[type="checkbox"]')!
                as web.HTMLInputElement)
            .checked,
      ).isTrue;
      check(
        (cv.root.querySelector('select.nb-ctrl-select')!
                as web.HTMLSelectElement)
            .value,
      ).equals('1');
      cv.dispose();
    });
  });

  group('MarkdownCellView', () {
    test('renders precomputed worker interpolations without local eval', () {
      final doc = NotebookDocument();
      final cell = MarkdownCell(
        uid: 'md1',
        source: '# Title\n\nAnswer is {{x}} and missing {{nope}}.',
        interpolatedValues: {'x': ExprValue(IntegerNumber.of(42))},
      )..refreshReferences();

      final view = MarkdownCellView(
        cell: cell,
        document: doc,
        registry: registry,
        isEditing: false,
        onStartEdit: () {},
        onCommit: (_, {required advance}) {},
        onMoveUp: () {},
        onMoveDown: () {},
        onDuplicate: () {},
        onConvertToMath: () {},
        onDelete: () {},
      );
      check(view.root.querySelector('h1')?.textContent).equals('Title');
      check(view.root.querySelector('.nb-interp math mn')?.textContent)
          .equals('42');
      check(view.root.querySelector('.nb-interp-missing')?.textContent)
          .equals('{{nope}}');
      (view.root.querySelector('.nb-cell-more-btn')! as web.HTMLButtonElement)
          .click();
      final mdMenuText =
          view.root.querySelector('.nb-cell-menu')?.textContent ?? '';
      check(mdMenuText.contains('Insert math below')).isFalse;
      check(mdMenuText.contains('Insert text below')).isFalse;
      view.dispose();
    });

    test('renders matrix and fraction interpolations inside .nb-interp', () {
      final doc = NotebookDocument();
      final inv = Matrix<Expr>.fromRows([
        [
          FractionNumber(BigInt.from(1), BigInt.from(3)),
          FractionNumber(BigInt.from(-1), BigInt.from(3)),
        ],
        [
          FractionNumber(BigInt.from(-1), BigInt.from(3)),
          FractionNumber(BigInt.from(5), BigInt.from(6)),
        ],
      ], type: ExprDataType.instance);
      final cell = MarkdownCell(
        uid: 'md2',
        source: 'The inverse is {{inv}}.',
        interpolatedValues: {'inv': MatrixValue(inv)},
      )..refreshReferences();

      final view = MarkdownCellView(
        cell: cell,
        document: doc,
        registry: registry,
        isEditing: false,
        onStartEdit: () {},
        onCommit: (_, {required advance}) {},
        onMoveUp: () {},
        onMoveDown: () {},
        onDuplicate: () {},
        onConvertToMath: () {},
        onDelete: () {},
      );
      check(view.root.querySelector('.nb-interp > math mtable')).isNotNull();
      check(view.root.querySelector('.nb-interp > math mfrac')).isNotNull();
      view.dispose();
    });

    test(
      'internal links trigger anchor navigation without entering edit mode',
      () async {
        final client = EngineClient();
        await client.insertMarkdown(
          '# Introduction\n\nSee [Details](#details) and [Result](#r[1]) and [Dart](https://dart.dev).',
        );
        await client.evaluateCell('2 + 3');
        await client.insertMarkdown('## Details\n\nMore info.');

        final view = NotebookView(client);
        web.document.body!.append(view.root);
        try {
          check(view.root.querySelector('#introduction')).isNotNull();
          check(view.root.querySelector('#details')).isNotNull();
          check(view.root.querySelector('#r1')).isNotNull();

          final internalLink =
              view.root.querySelector('a[data-nb-anchor="details"]')!
                  as web.HTMLAnchorElement;
          internalLink.click();
          check(view.focusedUid).isNull;
          check(
            view.root
                .querySelector('#details')!
                .closest('.nb-cell')!
                .classList
                .contains('nb-anchor-flash'),
          ).isTrue;

          final cellLink =
              view.root.querySelector('a[data-nb-anchor="r[1]"]')!
                  as web.HTMLAnchorElement;
          cellLink.click();
          check(view.focusedUid).isNull;
          check(
            view.root
                .querySelector('#r1')!
                .classList
                .contains('nb-anchor-flash'),
          ).isTrue;

          final extLink =
              view.root.querySelector('a.nb-link-external')!
                  as web.HTMLAnchorElement;
          check(extLink.target).equals('_blank');
          check(extLink.rel).equals('noopener noreferrer');

          // Clicking a resolved interpolation pill copies without entering edit mode.
          await client.insertMarkdown('Result is {{r[1]}}');
          view.render();
          final interpPill =
              view.root.querySelector('.nb-interp[data-nb-copy]')!
                  as web.HTMLElement;
          check(interpPill.getAttribute('data-nb-copy')).isNotNull();
          interpPill.click();
          check(view.focusedUid).isNull;

          // Em-dash placeholders patch in-place to/from real values without rebuilding .nb-md-prose.
          await client.evaluateCell("v := '—'");
          final dashMdUid = (await client.insertMarkdown('Status: {{v}}'))!;
          view.render();
          final mdEl = view.root.querySelector('[data-uid="$dashMdUid"]')!;
          final proseBefore = mdEl.querySelector('.nb-md-prose')!;
          final spanBefore =
              proseBefore.querySelector('span[data-nb-interp="v"]')!
                  as web.HTMLSpanElement;
          check(spanBefore.className).equals('nb-interp nb-interp-empty');
          check(spanBefore.hasAttribute('data-nb-copy')).isFalse;
          check(spanBefore.hasAttribute('title')).isFalse;
          check(spanBefore.textContent).equals('—');
          check(spanBefore.querySelector('math')).isNull;

          await client.evaluateCell('v := 42');
          view.render();
          check(mdEl.querySelector('.nb-md-prose')).equals(proseBefore);
          check(spanBefore.className).equals('nb-interp');
          check(spanBefore.getAttribute('data-nb-copy')).equals('42');
          check(spanBefore.hasAttribute('title')).isTrue;
          check(spanBefore.querySelector('math')).isNotNull();

          await client.evaluateCell("v := '—'");
          view.render();
          check(mdEl.querySelector('.nb-md-prose')).equals(proseBefore);
          check(spanBefore.className).equals('nb-interp nb-interp-empty');
          check(spanBefore.hasAttribute('data-nb-copy')).isFalse;
          check(spanBefore.hasAttribute('title')).isFalse;
          check(spanBefore.textContent).equals('—');

          // Navigating to a heading inside a currently-edited Markdown cell
          // renders unsaved draft headings immediately before anchor lookup.
          final detailsUid = client.document.cells[2].uid;
          view.focusCell(detailsUid);
          check(view.focusedUid).equals(detailsUid);
          final textarea =
              view.root.querySelector('[data-uid="$detailsUid"] textarea')!
                  as web.HTMLTextAreaElement;
          textarea
            ..value = '## Details\n\n### Newly Typed Section\n\nDraft text.'
            ..dispatchEvent(web.Event('input'));
          check(view.navigateToAnchor('newly-typed-section')).isTrue;
          check(view.focusedUid).isNull;
          check(view.root.querySelector('#newly-typed-section')).isNotNull();
        } finally {
          view.root.remove();
        }
      },
    );
  });

  group('NablaPersistence', () {
    test('creates, saves, renames, reloads from IndexedDB, deletes, and builds compact share URLs', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      final entry = NablaPersistence.createFile(name: 'Demo');
      final doc = NotebookDocument()..insertMathCell('2 + 3');
      NablaPersistence.saveFile(entry.id, doc);

      NablaPersistence.renameFile(entry.id, 'Renamed');
      check(NablaPersistence.findFile(entry.id)?.name).equals('Renamed');
      check(
        (NablaPersistence.findFile(entry.id)?.snapshot['frontmatter']
            as Map<Object?, Object?>)['title'],
      ).equals('Renamed');

      final shareUrl = NablaPersistence.buildShareUrl(doc);
      check(shareUrl).contains('#nb=');
      check(Uri.decodeComponent(shareUrl.split('#nb=').last))
          .equals('```math\n2 + 3\n```');

      await NablaPersistence.flush();
      await NablaPersistence.init();
      final reloaded = NablaPersistence.findFile(entry.id);
      check(reloaded).isNotNull();
      check(reloaded!.name).equals('Renamed');
      check(reloaded.cellCount).equals(1);
      check(reloaded.toJson().containsKey('name')).isFalse;
      check(NablaPersistence.activeFileId()).equals(entry.id);

      NablaPersistence.renameFile(entry.id, '   ');
      final cleared = NablaPersistence.findFile(entry.id)!;
      check(cleared.name).equals(NablaPersistence.defaultNotebookName);
      check(cleared.snapshot['frontmatter']).isNull;

      NablaPersistence.deleteFile(entry.id);
      await NablaPersistence.flush();
      check(NablaPersistence.findFile(entry.id)).isNull;
      await NablaPersistence.clearAll();
    });

    test('parseOpenNotebookPath allows only safe relative .md paths', () {
      check(
        NablaPersistence.parseOpenNotebookPath(
          '?open=notebooks/distributions.md',
        ),
      ).equals('notebooks/distributions.md');
      check(
        NablaPersistence.parseOpenNotebookPath(
          'open=notebooks/expressions.md&foo=1',
        ),
      ).equals('notebooks/expressions.md');
      check(
        NablaPersistence.parseOpenNotebookPath('?open=standalone_demo-1.md'),
      ).equals('standalone_demo-1.md');

      for (final bad in [
        '',
        '?',
        '?other=notebooks/distributions.md',
        '?open=',
        '?open=../secret.md',
        '?open=notebooks/../secret.md',
        '?open=/abs/path.md',
        '?open=https://evil.example/a.md',
        r'?open=notebooks\distributions.md',
        '?open=notebooks/distributions.txt',
        '?open=notebooks/distributions.md%3Fx=1',
        '?open=notebooks/dir%20name.md',
      ]) {
        check(
          NablaPersistence.parseOpenNotebookPath(bad),
          because: 'Expected null for $bad',
        ).isNull;
      }
    });

    test('extractNotebookTitle ignores fenced blocks and falls back', () {
      check(
        NablaPersistence.extractNotebookTitle(
          '```math\n# comment\n```\n\n# Real Title\n\nBody',
          fallback: 'Fallback',
        ),
      ).equals('Real Title');
      check(
        NablaPersistence.extractNotebookTitle(
          '## Only H2\n\nBody',
          fallback: 'Fallback',
        ),
      ).equals('Fallback');
      check(
        NablaPersistence.extractNotebookTitle(
          '```\n# Inside fence\n```',
          fallback: 'Fallback',
        ),
      ).equals('Fallback');
    });
  });

  group('FindBar', () {
    test('keeps input focus while typing, highlights matches, replaces, and clears on close', () async {
      final client = EngineClient();
      final c1 = client.document.insertMathCell('alpha := 1');
      final c2 = client.document.insertMarkdownCell('Use Alpha here.');
      final view = NotebookView(client);

      final bar = FindBar(
        getCells: () => client.document.cells,
        onHighlightMatches: view.highlightSearchMatches,
        onReplaceCell: (cell, nextSource) async {
          cell.source = nextSource;
          view.render();
        },
      );

      web.document.body!.append(view.root);
      web.document.body!.append(bar.root);

      try {
        check(bar.root.hasAttribute('hidden')).isTrue;
        bar.open();
        check(bar.root.hasAttribute('hidden')).isFalse;

        final inputs = bar.root.querySelectorAll('input.nb-find-input');
        final findInput = inputs.item(0)! as web.HTMLInputElement;
        final replaceInput = inputs.item(1)! as web.HTMLInputElement;

        for (final partial in ['a', 'al', 'alpha']) {
          findInput.value = partial;
          bar.refreshMatches();
          check(web.document.activeElement).equals(findInput);
        }

        check(bar.matchedUids).deepEquals([c1.uid, c2.uid]);
        check(view.root.querySelectorAll('.nb-find-match').length).equals(2);
        check(
          view.root
              .querySelector('[data-uid="${c1.uid}"]')
              ?.classList
              .contains('nb-find-active'),
        ).equals(true);
        check(view.root.querySelectorAll('mark.nb-find-mark').length).equals(2);

        bar.step(1);
        check(web.document.activeElement).equals(findInput);
        check(
          view.root
              .querySelector('[data-uid="${c2.uid}"]')
              ?.classList
              .contains('nb-find-active'),
        ).equals(true);

        replaceInput.value = 'beta';
        await bar.replaceAll();
        check(c1.source).equals('beta := 1');
        check(c2.source).equals('Use beta here.');
        check(bar.matchedUids).isEmpty;
        check(view.root.querySelectorAll('mark.nb-find-mark').length).equals(0);

        bar.close();
        check(bar.isOpen).isFalse;
        check(bar.root.hasAttribute('hidden')).isTrue;
        check(view.root.querySelectorAll('.nb-find-match').length).equals(0);
        check(view.root.querySelectorAll('.nb-find-active').length).equals(0);
      } finally {
        view.root.remove();
        bar.root.remove();
      }
    });

    test('hides replace row, blocks mutations, and skips hide-code cells in read-only Presentation mode', () async {
      final client = EngineClient();
      final hidden = client.document.insertMathCell(
        'alpha := 1',
        hideCode: true,
      );
      final visible = client.document.insertMathCell('alpha + 2');
      final prose = client.document.insertMarkdownCell('See alpha here.');
      final view = NotebookView(client);

      var readOnly = true;
      var replaceCalls = 0;
      final bar = FindBar(
        getCells: () => client.document.cells,
        onHighlightMatches: view.highlightSearchMatches,
        onReplaceCell: (cell, nextSource) async {
          replaceCalls++;
          cell.source = nextSource;
        },
        isReadOnly: () => readOnly,
      );

      web.document.body!.append(view.root);
      web.document.body!.append(bar.root);
      try {
        bar.open();
        final rows = bar.root.querySelectorAll('.nb-find-row');
        final replaceRow = rows.item(1)! as web.HTMLElement;
        check(replaceRow.hasAttribute('hidden')).isTrue;

        final findInput =
            bar.root.querySelectorAll('input.nb-find-input').item(0)!
                as web.HTMLInputElement;
        final replaceInput =
            bar.root.querySelectorAll('input.nb-find-input').item(1)!
                as web.HTMLInputElement;
        findInput.value = 'alpha';
        replaceInput.value = 'beta';
        bar.refreshMatches();

        // Skips hide-code math cell in Presentation mode
        check(bar.matchedUids).deepEquals([visible.uid, prose.uid]);

        // Replace actions are no-ops in Presentation mode
        await bar.replaceCurrent();
        await bar.replaceAll();
        check(replaceCalls).equals(0);
        check(visible.source).equals('alpha + 2');
        check(prose.source).equals('See alpha here.');

        // Switching back to Notebook mode reveals replace row and includes hide-code cells
        readOnly = false;
        bar.syncMode();
        check(replaceRow.hasAttribute('hidden')).isFalse;
        check(bar.matchedUids).deepEquals([hidden.uid, visible.uid, prose.uid]);
      } finally {
        view.root.remove();
        bar.root.remove();
      }
    });

    test('filters notebooks on the empty home page by title, category, description, and multi-word query, then clears on close', () {
      final client = EngineClient();
      final view = NotebookView(client);
      const examples = [
        NotebookExample(
          id: 'distributions',
          category: 'Probability & Statistics',
          title: 'Probability Distributions Explorer',
          description:
              'Interactive explorer for continuous and discrete distributions.',
          file: 'notebooks/distributions.md',
          presentation: true,
        ),
        NotebookExample(
          id: 'conic-sections',
          category: 'Geometry',
          title: 'Conic Sections & Plane Intersections',
          description:
              'Circular, elliptic, parabolic, and hyperbolic cuts of a cone.',
          file: 'notebooks/conic-sections.md',
        ),
        NotebookExample(
          id: 'riemann-zeta',
          category: 'Number Theory',
          title: 'The Riemann Zeta Function',
          description: 'Dirichlet series, analytic continuation, and critical-strip spirals.',
          file: 'notebooks/riemann-zeta.md',
        ),
      ];
      view.setExamples(examples);

      final bar = FindBar(
        getCells: () => client.document.cells,
        onHighlightMatches: view.highlightSearchMatches,
        onReplaceCell: (_, _) async {},
        onFilterEmptyNotebooks: view.filterEmptyNotebooks,
      );

      web.document.body!.append(view.root);
      web.document.body!.append(bar.root);
      try {
        bar.open();
        final findInput =
            bar.root.querySelectorAll('input.nb-find-input').item(0)!
                as web.HTMLInputElement;
        final rows = bar.root.querySelectorAll('.nb-find-row');
        final replaceRow = rows.item(1)! as web.HTMLElement;
        final prevBtn =
            bar.root.querySelector('button[aria-label="Previous match"]')!
                as web.HTMLElement;
        final nextBtn =
            bar.root.querySelector('button[aria-label="Next match"]')!
                as web.HTMLElement;
        final countEl = bar.root.querySelector('.nb-find-count')!;

        check(findInput.placeholder).equals('Filter notebooks...');
        check(replaceRow.hasAttribute('hidden')).isTrue;
        check(prevBtn.hasAttribute('hidden')).isTrue;
        check(nextBtn.hasAttribute('hidden')).isTrue;
        check(countEl.textContent).equals('');

        List<String> visibleCardIds() {
          final cards = view.root.querySelectorAll('.nb-empty-example-card');
          final ids = <String>[];
          for (var i = 0; i < cards.length; i++) {
            final el = cards.item(i)! as web.HTMLElement;
            if (!el.hasAttribute('hidden')) {
              ids.add(el.getAttribute('data-example-id') ?? '');
            }
          }
          return ids;
        }

        int visibleSections() {
          final secs = view.root.querySelectorAll('.nb-empty-examples');
          var count = 0;
          for (var i = 0; i < secs.length; i++) {
            final el = secs.item(i)! as web.HTMLElement;
            if (!el.hasAttribute('hidden')) count++;
          }
          return count;
        }

        final noMatchesEl =
            view.root.querySelector('.nb-empty-no-matches')! as web.HTMLElement;
        check(visibleCardIds().length).equals(3);
        check(visibleSections()).equals(2);
        check(noMatchesEl.hasAttribute('hidden')).isTrue;

        // Multi-word query spanning category + description matches Conic Sections only
        findInput.value = 'geometry hyperbolic';
        bar.refreshMatches();
        check(countEl.textContent).equals('1 / 3');
        check(visibleCardIds()).deepEquals(['conic-sections']);
        check(visibleSections()).equals(1);
        check(noMatchesEl.hasAttribute('hidden')).isTrue;
        check(view.root.querySelectorAll('mark.nb-find-mark').length)
            .isGreaterThan(0);

        // Preserves filter if setExamples rerenders the empty state
        view.setExamples(examples);
        check(visibleCardIds()).deepEquals(['conic-sections']);

        // Non-matching query displays 0 matches and empty message
        findInput.value = 'nonexistent-topic';
        bar.refreshMatches();
        check(countEl.textContent).equals('0 matches');
        check(visibleCardIds()).isEmpty;
        check(visibleSections()).equals(0);
        check(
          (view.root.querySelector('.nb-empty-no-matches')! as web.HTMLElement)
              .hasAttribute('hidden'),
        ).isFalse;

        // Closing FindBar restores all notebooks and unwraps highlights
        bar.close();
        check(visibleCardIds().length).equals(3);
        check(visibleSections()).equals(2);
        check(view.root.querySelectorAll('mark.nb-find-mark').length).equals(0);
        check(
          (view.root.querySelector('.nb-empty-no-matches')! as web.HTMLElement)
              .hasAttribute('hidden'),
        ).isTrue;

        // Adding a cell and syncing switches FindBar back to cell search mode
        client.document.insertMathCell('hyperbolic := 1');
        view.render();
        bar.open();
        findInput.value = 'hyperbolic';
        bar.syncMode();
        check(findInput.placeholder).equals('Find in cells...');
        check(replaceRow.hasAttribute('hidden')).isFalse;
        check(prevBtn.hasAttribute('hidden')).isFalse;
        check(nextBtn.hasAttribute('hidden')).isFalse;
        check(bar.matchedUids.length).equals(1);
      } finally {
        view.root.remove();
        bar.root.remove();
      }
    });
  });

  group('NotebookView scrolling', () {
    test('scrollToTop resets .nb-main scrollTop to 0', () {
      final scroller = (web.document.createElement('main') as web.HTMLElement)
        ..className = 'nb-main'
        ..style.height = '120px'
        ..style.overflowY = 'auto';
      final client = EngineClient();
      for (var i = 0; i < 8; i++) {
        client.document.insertMarkdownCell('Line $i\n\nParagraph text here.');
      }
      final view = NotebookView(client);
      scroller.append(view.root);
      web.document.body!.append(scroller);
      try {
        scroller.scrollTop = 200;
        view.scrollToTop();
        check(scroller.scrollTop).equals(0);
      } finally {
        scroller.remove();
      }
    });

    test('moveFocusedCell reorders the focused cell up and down', () async {
      final client = EngineClient();
      final uid1 = await client.evaluateCell('1 + 1');
      final uid2 = await client.evaluateCell('2 + 2');
      final uid3 = await client.evaluateCell('3 + 3');
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        view.focusCell(uid2);
        await view.moveFocusedCell(-1);
        check(client.document.cells.map((c) => c.uid).toList())
            .deepEquals([uid2, uid1, uid3]);
        check(view.focusedUid).equals(uid2);

        await view.moveFocusedCell(1);
        await view.moveFocusedCell(1);
        check(client.document.cells.map((c) => c.uid).toList())
            .deepEquals([uid1, uid3, uid2]);
        check(view.focusedUid).equals(uid2);
      } finally {
        view.root.remove();
      }
    });
  });

  group('NablaPersistence UI metadata', () {
    test('persists rightSidebarOpen preference in IndexedDB', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      check(NablaPersistence.rightSidebarOpen()).isFalse;

      NablaPersistence.setRightSidebarOpen(true);
      await NablaPersistence.flush();

      await NablaPersistence.init();
      check(NablaPersistence.rightSidebarOpen()).isTrue;

      NablaPersistence.setRightSidebarOpen(false);
      await NablaPersistence.flush();
      await NablaPersistence.init();
      check(NablaPersistence.rightSidebarOpen()).isFalse;
      await NablaPersistence.clearAll();
    });
  });

  group('NablaApp', () {
    test(
      'initializes without late-initialization errors and mounts UI',
      () async {
        await NablaPersistence.init();
        await NablaPersistence.clearAll();

        final mounted = <web.Element>[];
        web.Element mount(String tag, String id) {
          final el = web.document.createElement(tag)..id = id;
          web.document.body!.append(el);
          mounted.add(el);
          return el;
        }

        mount('span', 'nb-busy');
        mount('button', 'nb-palette-btn');
        mount('button', 'nb-undo');
        mount('button', 'nb-redo');
        mount('button', 'nb-help-btn');
        final left = mount('aside', 'nb-left-sidebar');
        final right = mount('aside', 'nb-right-sidebar');
        final main = mount('div', 'nabla-mount');

        try {
          final app = NablaApp();
          await app.ready;
          check(left.children.length).isGreaterThan(0);
          check(right.children.length).isGreaterThan(0);
          check(main.children.length).isGreaterThan(0);
          final findBar = web.document.querySelector('.nb-find-bar');
          check(findBar).isNotNull();
          check(findBar!.hasAttribute('hidden')).isTrue;
        } finally {
          for (final el in mounted) {
            el.remove();
          }
          web.document.querySelector('.modal-backdrop')?.remove();
          web.document.querySelector('.nb-find-bar')?.remove();
          await NablaPersistence.clearAll();
        }
      },
    );

    test('syncs Presentation mode, FindBar read-only state, and Undo/Redo end-to-end', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      mount('button', 'nb-palette-btn');
      final undoBtn = mount('button', 'nb-undo') as web.HTMLButtonElement;
      final redoBtn = mount('button', 'nb-redo') as web.HTMLButtonElement;
      mount('button', 'nb-help-btn');
      final left = mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      mount('div', 'nabla-mount');

      try {
        final app = NablaApp();
        await app.ready;

        // Open Settings tab and toggle Presentation mode ON
        final tabs = left.querySelectorAll('[role="tab"]');
        (tabs.item(2)! as web.HTMLButtonElement).click();
        final presToggle =
            left.querySelector('.toggle-input')! as web.HTMLInputElement;
        check(presToggle.checked).isFalse;
        presToggle.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        check(web.document.body!.classList.contains('nb-presentation-mode'))
            .isTrue;
        final replaceRow =
            web.document.querySelectorAll('.nb-find-bar .nb-find-row').item(1)!
                as web.HTMLElement;
        check(replaceRow.hasAttribute('hidden')).isTrue;

        // Structure tab hides add/delete buttons in Presentation mode
        (tabs.item(1)! as web.HTMLButtonElement).click();
        final structurePane = left.querySelector(
          '[id^="nb-left-panel-structure-"]',
        )!;
        check(structurePane.querySelector('.nb-structure-actions')).isNull;
        check(structurePane.querySelectorAll('.nb-row-actions').length)
            .equals(0);

        // Undo reverts Presentation mode and re-enables editing chrome
        check(undoBtn.disabled).isFalse;
        undoBtn.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        check(web.document.body!.classList.contains('nb-presentation-mode'))
            .isFalse;
        check(replaceRow.hasAttribute('hidden')).isFalse;
        check(structurePane.querySelector('.nb-structure-actions')).isNotNull();

        // Redo re-applies Presentation mode cleanly
        check(redoBtn.disabled).isFalse;
        redoBtn.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        check(web.document.body!.classList.contains('nb-presentation-mode'))
            .isTrue;
        check(replaceRow.hasAttribute('hidden')).isTrue;
      } finally {
        web.document.body!.classList
          ..remove('nb-presentation-mode')
          ..remove('nb-wide-layout');
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });

    test('orders reference tabs Guide, Math, Text and renders icons on empty-state buttons', () {
      final sidebar = RightSidebar(
        registry: registry,
        environment: Environment(),
        onInsertMathExample: (_) {},
        onInsertTextExample: (_) {},
        onMobileExampleInserted: () {},
      );
      final tabLabels = [
        for (
          var i = 0;
          i < sidebar.root.querySelectorAll('[role="tab"]').length;
          i++
        )
          sidebar.root.querySelectorAll('[role="tab"]').item(i)!.textContent,
      ];
      check(tabLabels).deepEquals(['Guide', 'Math', 'Text']);

      final view = NotebookView(EngineClient());
      final actions = view.root.querySelectorAll('.nb-empty-actions button');
      check(actions.length).equals(2);
      final first = actions.item(0)! as web.HTMLButtonElement;
      final second = actions.item(1)! as web.HTMLButtonElement;
      check(first.textContent).equals('New Math Cell');
      check(first.querySelector('.nb-tool-icon svg')).isNotNull();
      check(second.textContent).equals('New Text Cell');
      check(second.querySelector('.nb-tool-icon svg')).isNotNull();
    });

    test('duplicates live updated source of math and markdown cells', () async {
      final client = EngineClient();
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        final mathUid = await client.evaluateCell('1 + 1');
        view.render();
        await client.evaluateCell('2 + 3', uid: mathUid);
        view.render();

        final mathMoreBtn =
            view.root.querySelector('.nb-cell-more-btn')!
                as web.HTMLButtonElement;
        mathMoreBtn.click();
        final mathDupBtn = [
          for (
            var i = 0;
            i < view.root.querySelectorAll('.nb-cell-menu button').length;
            i++
          )
            view.root.querySelectorAll('.nb-cell-menu button').item(i)!
                as web.HTMLButtonElement,
        ].firstWhere((b) => (b.textContent ?? '').contains('Duplicate cell'));
        mathDupBtn.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        view.render();

        check(client.document.cells.length).equals(2);
        check(client.document.cells[1].source).equals('2 + 3');

        final mdUid = (await client.insertMarkdown('initial'))!;
        view.render();
        await client.updateMarkdown(mdUid, 'updated');
        view.render();

        final mdCellEl = view.root.querySelector('[data-uid="$mdUid"]')!;
        final mdMoreBtn =
            mdCellEl.querySelector('.nb-cell-more-btn')!
                as web.HTMLButtonElement;
        mdMoreBtn.click();
        final mdDupBtn = [
          for (
            var i = 0;
            i < mdCellEl.querySelectorAll('.nb-cell-menu button').length;
            i++
          )
            mdCellEl.querySelectorAll('.nb-cell-menu button').item(i)!
                as web.HTMLButtonElement,
        ].firstWhere((b) => (b.textContent ?? '').contains('Duplicate cell'));
        mdDupBtn.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        view.render();

        check(client.document.cells.length).equals(4);
        check(client.document.cells[3].source).equals('updated');
      } finally {
        view.root.remove();
      }
    });
  });

  group('UI helpers and views', () {
    test(
      'typed DOM builders set tags, classes, text, title, and input types',
      () {
        final div = createDiv(className: 'box', text: 'hello');
        check(div.tagName.toLowerCase()).equals('div');
        check(div.className).equals('box');
        check(div.textContent).equals('hello');

        final span = createSpan(className: 'tag', text: 'x');
        check(span.tagName.toLowerCase()).equals('span');
        check(span.className).equals('tag');
        check(span.textContent).equals('x');

        final btn = createButton(
          className: 'btn',
          text: 'Run',
          title: 'Run cell',
        );
        check(btn.tagName.toLowerCase()).equals('button');
        check(btn.type).equals('button');
        check(btn.className).equals('btn');
        check(btn.textContent).equals('Run');
        check(btn.title).equals('Run cell');

        final input = createInput(type: 'search', className: 'search-box');
        check(input.tagName.toLowerCase()).equals('input');
        check(input.type).equals('search');
        check(input.className).equals('search-box');

        final kbd = createElement('kbd', className: 'shortcut', text: 'Esc');
        check(kbd.tagName.toLowerCase()).equals('kbd');
        check(kbd.className).equals('shortcut');
        check(kbd.textContent).equals('Esc');

        final grouped = groupFilteredCommands(registry.all, 'integrate');
        check(grouped.values.expand((c) => c).any((c) => c.name == 'integrate'))
            .isTrue;
      },
    );

    test('flashElement cancels overlapping timers on rapid repeated calls', () {
      final timers = <_FakeTimer>[];
      final el = createDiv(className: 'nb-flash-test')
        ..id = 'nb-flash-overlap-test';
      final other = createDiv(className: 'nb-flash-test')
        ..id = 'nb-flash-other-test';
      web.document.body!.append(el);
      web.document.body!.append(other);
      try {
        runZoned(
          () {
            flashElement(el);
            flashElement(other);
            check(timers.length).equals(2);
            check(timers[0].duration)
                .equals(const Duration(milliseconds: 1200));
            check(timers[0].isActive).isTrue;
            check(timers[1].isActive).isTrue;
            check(el.classList.contains('nb-anchor-flash')).isTrue;
            check(other.classList.contains('nb-anchor-flash')).isTrue;

            // Re-trigger via a freshly queried DOM handle to ensure timer
            // cancellation holds across JS interop wrappers (dart2js &
            // dart2wasm).
            final queried = web.document.getElementById(
              'nb-flash-overlap-test',
            )!;
            flashElement(queried);
            check(timers.length).equals(3);
            check(timers[0].isActive).isFalse;
            check(timers[1].isActive).isTrue;
            check(timers[2].isActive).isTrue;
            check(el.classList.contains('nb-anchor-flash')).isTrue;

            // First timer was cancelled; firing `other`'s timer clears only
            // `other` and leaves `el` flashing.
            timers[1].fire();
            check(other.classList.contains('nb-anchor-flash')).isFalse;
            check(el.classList.contains('nb-anchor-flash')).isTrue;

            // Firing `el`'s replacement timer removes the flash class and
            // cleans up internal timer tracking.
            timers[2].fire();
            check(el.classList.contains('nb-anchor-flash')).isFalse;

            // Subsequent flashes on the same element schedule cleanly.
            flashElement(el);
            check(timers.length).equals(4);
            check(el.classList.contains('nb-anchor-flash')).isTrue;
            timers[3].fire();
            check(el.classList.contains('nb-anchor-flash')).isFalse;
          },
          zoneSpecification: ZoneSpecification(
            createTimer: (_, _, _, duration, callback) {
              final timer = _FakeTimer(duration, callback);
              timers.add(timer);
              return timer;
            },
          ),
        );
      } finally {
        for (final timer in timers) {
          timer.cancel();
        }
        el.remove();
        other.remove();
      }
    });

    test('CommandPalette opens, filters by category and query, runs action, and closes', () {
      var ranAction = false;
      String? insertedSnippet;
      final palette = CommandPalette(
        registry: registry,
        actions: [
          PaletteAction(
            id: 'clear_everything',
            label: 'Clear Everything',
            description: 'Custom test action',
            category: 'Workspace',
            onRun: () => ranAction = true,
          ),
        ],
        onInsert: (s) => insertedSnippet = s,
      );
      web.document.body!.append(palette.backdrop);
      try {
        check(palette.backdrop.style.display).equals('none');
        palette.open();
        check(palette.backdrop.style.display).equals('flex');
        check(palette.backdrop.querySelectorAll('.nb-palette-item').length)
            .isGreaterThan(0);

        // Switch to Actions filter and click the custom action.
        final filterBtns = palette.backdrop.querySelectorAll(
          '.nb-palette-filters button',
        );
        check(filterBtns.length).equals(PaletteCategory.values.length);
        (filterBtns.item(1)! as web.HTMLButtonElement).click();
        final actionItems = palette.backdrop.querySelectorAll(
          '.nb-palette-item',
        );
        check(actionItems.length).equals(1);
        (actionItems.item(0)! as web.HTMLButtonElement).click();
        check(ranAction).isTrue;
        check(palette.backdrop.style.display).equals('none');

        // Re-open, filter for a command, and verify insertion callback.
        palette.open();
        (filterBtns.item(2)! as web.HTMLButtonElement).click();
        final input =
            palette.backdrop.querySelector('.nb-palette-input')!
                as web.HTMLInputElement;
        input
          ..value = 'integrate'
          ..dispatchEvent(web.Event('input'));
        final cmdItems = palette.backdrop.querySelectorAll('.nb-palette-item');
        check(cmdItems.length).isGreaterThan(0);
        (cmdItems.item(0)! as web.HTMLButtonElement).click();
        check(insertedSnippet).isNotNull();
      } finally {
        palette.backdrop.remove();
      }
    });

    test(
      'LeftSidebar switches across Files, Structure, and Settings panes',
      () {
        final client = EngineClient();
        client.document
          ..insertMathCell('a := 1')
          ..insertMarkdownCell('# Intro')
          ..insertMathCell('x^2 + 1')
          ..insertMarkdownCell('## Details')
          ..insertMathCell('y := 2')
          ..insertMarkdownCell('### Deep')
          ..insertMathCell('z := 3');

        final sidebar = LeftSidebar(
          client: client,
          getActiveFileId: () => null,
          getFocusedUid: () => client.document.cells.first.uid,
          onNewFile: () {},
          onOpenFile: (_) {},
          onRenameFile: (_, _) {},
          onDeleteFile: (_) {},
          onImportFile: (_, _) {},
          onExportMarkdown: () {},
          onCopyShareUrl: () {},
          onSelectCell: (_) {},
          onDeleteCell: (_) {},
          onInsertMathCell: () {},
          onInsertTextCell: () {},
          onTerminalAction: () {},
        );
        final secondSidebar = LeftSidebar(
          client: client,
          getActiveFileId: () => null,
          getFocusedUid: () => null,
          onNewFile: () {},
          onOpenFile: (_) {},
          onRenameFile: (_, _) {},
          onDeleteFile: (_) {},
          onImportFile: (_, _) {},
          onExportMarkdown: () {},
          onCopyShareUrl: () {},
          onSelectCell: (_) {},
          onDeleteCell: (_) {},
          onInsertMathCell: () {},
          onInsertTextCell: () {},
          onTerminalAction: () {},
        );
        web.document.body!.append(sidebar.root);
        web.document.body!.append(secondSidebar.root);
        try {
          check(sidebar.activeTab).equals(LeftSidebarTab.files);
          final tabs = sidebar.root.querySelectorAll('[role="tab"]');
          check(tabs.length).equals(3);
          for (var i = 0; i < tabs.length; i++) {
            final tab = tabs.item(i)! as web.HTMLButtonElement;
            final panelId = tab.getAttribute('aria-controls');
            check(panelId).isNotNull().isNotEmpty;
            final panel = sidebar.root.querySelector('#$panelId');
            check(panel).isNotNull();
            check(panel!.getAttribute('aria-labelledby')).equals(tab.id);
          }

          sidebar.setTab(LeftSidebarTab.structure);
          check(sidebar.activeTab).equals(LeftSidebarTab.structure);
          check(
            sidebar.root
                .querySelector('.nb-structure-heading-label')
                ?.textContent,
          ).equals('Intro');
          final cells = sidebar.root.querySelectorAll('.nb-structure-cell');
          check(cells.length).equals(4);
          check(
            (cells.item(0)! as web.HTMLElement).classList.contains(
              'nb-structure-depth-1',
            ),
          ).isFalse;
          check(
            (cells.item(1)! as web.HTMLElement).classList.contains(
              'nb-structure-depth-1',
            ),
          ).isTrue;
          check(
            (cells.item(2)! as web.HTMLElement).classList.contains(
              'nb-structure-depth-2',
            ),
          ).isTrue;
          check(
            (cells.item(3)! as web.HTMLElement).classList.contains(
              'nb-structure-depth-3',
            ),
          ).isTrue;

          sidebar.setTab(LeftSidebarTab.settings);
          secondSidebar.setTab(LeftSidebarTab.settings);
          check(sidebar.activeTab).equals(LeftSidebarTab.settings);
          check(sidebar.root.querySelectorAll('.nb-setting-row').length)
              .isGreaterThan(0);
          check(sidebar.root.querySelectorAll('.nb-setting-toggle').length)
              .isGreaterThan(0);

          final digitsInput =
              sidebar.root.querySelector('input[type="number"]')!
                  as web.HTMLInputElement;
          final secondDigitsInput =
              secondSidebar.root.querySelector('input[type="number"]')!
                  as web.HTMLInputElement;
          check(digitsInput.id).isNotEmpty;
          check(digitsInput.id == secondDigitsInput.id).isFalse;
          check(sidebar.root.querySelector('label[for="${digitsInput.id}"]'))
              .isNotNull();

          final domainTrigger =
              sidebar.root.querySelector('.nb-select-trigger')!
                  as web.HTMLButtonElement;
          final domainValue =
              domainTrigger.querySelector('.nb-select-label')!
                  as web.HTMLSpanElement;
          final domainLabel =
              sidebar.root.querySelector('label[for="${domainTrigger.id}"]')!
                  as web.HTMLLabelElement;
          check(domainTrigger.getAttribute('aria-labelledby'))
              .equals('${domainLabel.id} ${domainValue.id}');

          // Keyboard navigation across sidebar tabs updates roving tabindex.
          final settingsTab = tabs.item(2)! as web.HTMLButtonElement;
          check(settingsTab.tabIndex).equals(0);
          check((tabs.item(0)! as web.HTMLButtonElement).tabIndex).equals(-1);
          settingsTab.dispatchEvent(
            web.KeyboardEvent(
              'keydown',
              web.KeyboardEventInit(key: 'ArrowRight', cancelable: true),
            ),
          );
          check(sidebar.activeTab).equals(LeftSidebarTab.files);
          check((tabs.item(0)! as web.HTMLButtonElement).tabIndex).equals(0);
          check(settingsTab.tabIndex).equals(-1);
          (tabs.item(0)! as web.HTMLButtonElement).dispatchEvent(
            web.KeyboardEvent(
              'keydown',
              web.KeyboardEventInit(key: 'End', cancelable: true),
            ),
          );
          check(sidebar.activeTab).equals(LeftSidebarTab.settings);
        } finally {
          sidebar.root.remove();
          secondSidebar.root.remove();
        }
      },
    );

    test('RightSidebar switches tabs and filters Math reference entries', () {
      String? insertedMath;
      String? insertedText;
      final sidebar = RightSidebar(
        registry: registry,
        environment: Environment(),
        onInsertMathExample: (ex) => insertedMath = ex,
        onInsertTextExample: (ex) => insertedText = ex,
        onMobileExampleInserted: () {},
      );
      web.document.body!.append(sidebar.root);
      try {
        final tabs = sidebar.root.querySelectorAll('[role="tab"]');
        // Guide pane fallback cards are all collapsed by default and start with
        // Capabilities right after the intro text.
        final guidePane = sidebar.root.querySelector('.nb-guide-pane')!;
        check(guidePane.children.item(0)?.className).equals('nb-guide-intro');
        final guideCards = guidePane.querySelectorAll('details.nb-guide-card');
        check(guideCards.length).equals(3);
        check(
          [
            for (var i = 0; i < guideCards.length; i++)
              (guideCards.item(i)! as web.Element)
                  .querySelector('.nb-guide-card-title')
                  ?.textContent,
          ],
        ).deepEquals(['Capabilities', 'Notebook syntax', 'Keyboard shortcuts']);
        for (var i = 0; i < guideCards.length; i++) {
          check((guideCards.item(i)! as web.HTMLDetailsElement).open).isFalse;
        }

        (tabs.item(1)! as web.HTMLButtonElement).click();
        final search =
            sidebar.root.querySelector('input[type="search"]')!
                as web.HTMLInputElement;
        search
          ..value = 'integrate'
          ..dispatchEvent(web.Event('input'));
        final mathBtns = sidebar.root.querySelectorAll('.nb-help-ex-btn');
        check(mathBtns.length).isGreaterThan(0);
        (mathBtns.item(0)! as web.HTMLButtonElement).click();
        check(insertedMath).isNotNull();

        search
          ..value = 'besselJ'
          ..dispatchEvent(web.Event('input'));
        final besselCard = sidebar.root.querySelector(
          'details.nb-help-card[data-help-name="besselJ"]',
        ) as web.HTMLDetailsElement?;
        check(besselCard).isNotNull();
        check(besselCard!.open).isTrue;

        // Fallback mode preserves variadic signatures like clear(...)
        search
          ..value = 'clear'
          ..dispatchEvent(web.Event('input'));
        final clearCard = sidebar.root.querySelector(
          'details.nb-help-card[data-help-name="clear"]',
        )!;
        check(clearCard.querySelector('.nb-help-fn-params')?.textContent)
            .equals('(...)');

        search
          ..value = 'zzzz_no_such_symbol'
          ..dispatchEvent(web.Event('input'));
        check(sidebar.root.querySelector('.nb-outline-empty')).isNotNull();

        // Selecting the fallback-only Functions chip and then hydrating a
        // HelpCatalog resets the category filter cleanly instead of stranding.
        search
          ..value = ''
          ..dispatchEvent(web.Event('input'));
        final fnChip =
            sidebar.root.querySelector('.nb-ref-chip[data-cat-id="functions"]')!
                as web.HTMLButtonElement;
        fnChip.click();
        check(
          sidebar.root.querySelector(
            'details.nb-help-card[data-help-name="sin"]',
          ),
        ).isNotNull();
        sidebar.setCatalog(
          HelpCatalog(
            categories: const [
              HelpCategoryMeta(
                id: 'calculus',
                label: 'Calculus',
                file: 'help/calculus.json',
                description: 'Calculus commands',
              ),
            ],
            entries: const [
              HelpEntryDoc(
                name: 'integrate',
                category: 'calculus',
                summary: 'Symbolic integral.',
                description: 'Computes symbolic integrals.',
                returns: 'Expr.',
                parameters: [],
                examples: [],
                related: [],
              ),
            ],
          ),
        );
        check(
          sidebar.root.querySelector(
            'details.nb-help-card[data-help-name="integrate"]',
          ),
        ).isNotNull();

        (tabs.item(2)! as web.HTMLButtonElement).click();
        final textBtns = sidebar.root.querySelectorAll('.nb-help-ex-btn');
        check(textBtns.length).isGreaterThan(0);
        (textBtns.item(textBtns.length - 1)! as web.HTMLButtonElement).click();
        check(insertedText).isNotNull();
      } finally {
        sidebar.root.remove();
      }
    });

    test('RightSidebar renders HelpCatalog category chips, expandable details cards, parameters, and related jumps', () {
      String? insertedMath;
      final catalog = HelpCatalog(
        categories: const [
          HelpCategoryMeta(
            id: 'calculus',
            label: 'Calculus',
            file: 'help/calculus.json',
            description: 'Calculus commands',
          ),
          HelpCategoryMeta(
            id: 'distributions',
            label: 'Distributions',
            file: 'help/distributions.json',
            description: 'Probability distributions',
          ),
        ],
        entries: const [
          HelpEntryDoc(
            name: 'integrate',
            category: 'calculus',
            summary: 'Symbolic integral.',
            description: 'Computes `integrate(expr, x)` symbolically.',
            returns: 'Symbolic `Expr`.',
            parameters: [
              HelpParamDoc(
                name: 'expr',
                kind: 'positional',
                required: true,
                type: 'expr',
                description: 'Integrand expression.',
              ),
            ],
            examples: [
              HelpExampleDoc(
                code: 'integrate(x^2, x)',
                explanation: 'Antiderivative of x^2.',
              ),
            ],
            related: ['NormalDistribution'],
          ),
          HelpEntryDoc(
            name: 'NormalDistribution',
            category: 'distributions',
            summary: 'Gaussian distribution.',
            description: 'Creates a normal distribution.',
            returns: '`DistributionValue`.',
            parameters: [
              HelpParamDoc(
                name: 'mean',
                kind: 'positional',
                required: false,
                type: 'expr',
                description: 'Location μ.',
              ),
            ],
            examples: [
              HelpExampleDoc(
                code: 'NormalDistribution(0, 1)',
                explanation: 'Standard normal.',
              ),
            ],
            related: ['integrate'],
          ),
        ],
        guide: const GuideDoc(
          intro: 'Interactive notebook.',
          capabilities: [
            (
              title: 'Symbolic calculus',
              description: 'Differentiate and integrate.',
            ),
          ],
          syntax: [(code: 'a := expr', description: 'Bind a variable.')],
          shortcutGroups: [
            (
              title: 'Evaluate',
              items: [
                (keys: ['Shift', 'Enter'], description: 'Evaluate cell'),
              ],
            ),
            (
              title: 'Cells',
              items: [
                (keys: ['Alt', '↑ / ↓'], description: 'Navigate cells'),
              ],
            ),
            (
              title: 'Workspace',
              items: [
                (keys: ['Cmd/Ctrl', 'F'], description: 'Find in cells'),
              ],
            ),
          ],
          starters: [
            GuideStarterDoc(
              title: 'Quick integral',
              description: 'Run `integrate(x^2, x)` symbolically.',
              cells: [(isMarkdown: false, source: 'integrate(x^2, x)')],
            ),
          ],
        ),
      );

      final sidebar = RightSidebar(
        registry: registry,
        environment: Environment(),
        catalog: catalog,
        onInsertMathExample: (ex) => insertedMath = ex,
        onInsertTextExample: (_) {},
        onMobileExampleInserted: () {},
      );
      web.document.body!.append(sidebar.root);
      try {
        // Guide pane starts with intro followed by Capabilities, and all
        // expandable cards are collapsed by default.
        final guidePane = sidebar.root.querySelector('.nb-guide-pane')!;
        check(guidePane.children.item(0)?.className).equals('nb-guide-intro');
        final guideCards = guidePane.querySelectorAll('details.nb-guide-card');
        check(guideCards.length).equals(4);
        check([
          for (var i = 0; i < guideCards.length; i++)
            (guideCards.item(i)! as web.Element)
                .querySelector('.nb-guide-card-title')
                ?.textContent,
        ]).deepEquals([
          'Capabilities',
          'Notebook syntax',
          'Keyboard shortcuts',
          'Try it',
        ]);
        for (var i = 0; i < guideCards.length; i++) {
          check((guideCards.item(i)! as web.HTMLDetailsElement).open).isFalse;
        }
        final syntaxCard = guidePane.querySelector('.nb-help-syntax-card');
        check(syntaxCard).isNotNull();
        check(syntaxCard!.querySelector('.nb-guide-card-title')?.textContent)
            .equals('Notebook syntax');
        check(syntaxCard.textContent ?? '').contains('a := expr');
        check(guidePane.querySelectorAll('.nb-shortcut-group').length)
            .equals(3);
        check(guidePane.querySelectorAll('.nb-guide-cap-item').length)
            .isGreaterThan(0);
        check(
          guidePane
              .querySelector('.nb-help-starter .nb-help-doc code')
              ?.textContent,
        ).equals('integrate(x^2, x)');

        // Math pane no longer renders Notebook Syntax, and all cards start collapsed.
        sidebar.setTab(RightSidebarTab.math);
        check(sidebar.root.querySelectorAll('.nb-help-syntax-card').length)
            .equals(1); // Only the one inside the hidden Guide pane.
        final allMathCards = sidebar.root.querySelectorAll(
          'details.nb-help-card[data-help-name]',
        );
        for (var i = 0; i < allMathCards.length; i++) {
          check((allMathCards.item(i)! as web.HTMLDetailsElement).open).isFalse;
        }
        final chips = sidebar.root.querySelectorAll('.nb-ref-chip');
        check(chips.length).equals(3); // All, Calculus, Distributions

        // Filter to Distributions only
        final distChip = chips.item(2)! as web.HTMLButtonElement;
        distChip.click();
        check(distChip.getAttribute('aria-pressed')).equals('true');
        final visibleCards = sidebar.root.querySelectorAll(
          'details.nb-help-card[data-help-name]',
        );
        check(visibleCards.length).equals(1);
        final distCard = visibleCards.item(0)! as web.HTMLDetailsElement;
        check(distCard.getAttribute('data-help-name'))
            .equals('NormalDistribution');

        // Parameters, returns, and explained example exist inside <details>
        check(distCard.querySelector('.nb-help-param-name')?.textContent)
            .equals('mean');
        check(distCard.querySelectorAll('.nb-help-param-meta').length)
            .equals(1);
        check(distCard.querySelector('.nb-help-param-meta')?.textContent)
            .equals('expr · optional');
        check(
          distCard
              .querySelector('.nb-help-returns .nb-help-subhead')
              ?.textContent,
        ).equals('Returns');
        check(distCard.querySelector('.nb-help-ex-caption')?.textContent)
            .equals('Standard normal.');
        (distCard.querySelector('.nb-help-ex-btn')! as web.HTMLButtonElement)
            .click();
        check(insertedMath).equals('NormalDistribution(0, 1)');

        // Clicking related chip jumps to and opens `integrate` card
        final relChip =
            distCard.querySelector('.nb-help-related-chip')!
                as web.HTMLButtonElement;
        relChip.click();
        final intCard =
            sidebar.root.querySelector(
                  'details.nb-help-card[data-help-name="integrate"]',
                )!
                as web.HTMLDetailsElement;
        check(intCard.open).isTrue;
      } finally {
        sidebar.root.remove();
      }
    });
  });

  group('NablaShortcuts', () {
    test('handles palette, new cell/notebook, navigation, find, and undo/redo shortcuts', () {
      var paletteCount = 0;
      var findCount = 0;
      var undoCount = 0;
      var redoCount = 0;
      var newMathCount = 0;
      var newTextCount = 0;
      var newNotebookCount = 0;
      var prevCount = 0;
      var nextCount = 0;
      var moveUpCount = 0;
      var moveDownCount = 0;

      NablaShortcuts.attach(
        onOpenPalette: () => paletteCount++,
        onFind: () => findCount++,
        onUndo: () => undoCount++,
        onRedo: () => redoCount++,
        onNewMathCell: () => newMathCount++,
        onNewTextCell: () => newTextCount++,
        onNewNotebook: () => newNotebookCount++,
        onPrevCell: () => prevCount++,
        onNextCell: () => nextCount++,
        onMoveCellUp: () => moveUpCount++,
        onMoveCellDown: () => moveDownCount++,
      );

      void dispatch(
        String key, {
        String code = '',
        bool metaKey = false,
        bool ctrlKey = false,
        bool altKey = false,
        bool shiftKey = false,
      }) {
        web.window.dispatchEvent(
          web.KeyboardEvent(
            'keydown',
            web.KeyboardEventInit(
              key: key,
              code: code,
              metaKey: metaKey,
              ctrlKey: ctrlKey,
              altKey: altKey,
              shiftKey: shiftKey,
              cancelable: true,
            ),
          ),
        );
      }

      try {
        // Command Palette uses Cmd/Ctrl+Shift+P (Cmd/Ctrl+K is unbound).
        dispatch('P', code: 'KeyP', metaKey: true, shiftKey: true);
        dispatch('p', code: 'KeyP', ctrlKey: true, shiftKey: true);
        dispatch('k', code: 'KeyK', metaKey: true);
        dispatch('k', code: 'KeyK', ctrlKey: true);
        check(paletteCount).equals(2);

        // Alt+Shift+M/T/N work even with macOS Option+Shift remapped keys.
        dispatch('Â', code: 'KeyM', altKey: true, shiftKey: true);
        dispatch('ˇ', code: 'KeyT', altKey: true, shiftKey: true);
        dispatch('˜', code: 'KeyN', altKey: true, shiftKey: true);
        check(newMathCount).equals(1);
        check(newTextCount).equals(1);
        check(newNotebookCount).equals(1);

        // Cell navigation and reordering.
        dispatch('ArrowUp', code: 'ArrowUp', altKey: true);
        dispatch('ArrowDown', code: 'ArrowDown', altKey: true);
        dispatch('ArrowUp', code: 'ArrowUp', altKey: true, shiftKey: true);
        dispatch('ArrowDown', code: 'ArrowDown', altKey: true, shiftKey: true);
        check(prevCount).equals(1);
        check(nextCount).equals(1);
        check(moveUpCount).equals(1);
        check(moveDownCount).equals(1);

        // Find and undo/redo.
        dispatch('f', code: 'KeyF', metaKey: true);
        dispatch('z', code: 'KeyZ', metaKey: true);
        dispatch('Z', code: 'KeyZ', metaKey: true, shiftKey: true);
        check(findCount).equals(1);
        check(undoCount).equals(1);
        check(redoCount).equals(1);
      } finally {
        web.window.onkeydown = null;
      }
    });
  });

  group('Dynamic ControlView and Presentation Mode', () {
    test(
      'reconciles dynamic slider bounds and segmented/grouped select in place',
      () {
        final view = ControlView(
          const ControlGroupValue([
            SliderValue(
              key: 'p1',
              min: 0,
              max: 10,
              step: 0.5,
              defaultValue: 2,
              value: 2,
              label: 'alpha',
            ),
            SelectValue(
              key: 'mode',
              options: [StringValue('a'), StringValue('b')],
              labels: ['Alpha', 'Beta'],
              style: 'segmented',
              defaultIndex: 0,
              selectedIndex: 0,
              label: 'Mode',
            ),
          ]),
          digits: 6,
          onChanged: (_, _, {required recordUndo}) {},
        );

        final rangeBefore =
            view.root.querySelector('input[type="range"]')!
                as web.HTMLInputElement;
        check(double.parse(rangeBefore.min)).equals(0);
        check(double.parse(rangeBefore.max)).equals(10);

        // Updating bounds/label in-place preserves the exact range DOM element
        final updated = view.tryUpdateInPlace(
          const ControlGroupValue([
            SliderValue(
              key: 'p1',
              min: -5,
              max: 5,
              step: 0.1,
              defaultValue: 0,
              value: 0,
              label: 'mu',
            ),
            SelectValue(
              key: 'mode',
              options: [StringValue('a'), StringValue('b')],
              labels: ['Alpha', 'Beta'],
              style: 'segmented',
              defaultIndex: 0,
              selectedIndex: 1,
              label: 'Mode',
            ),
          ]),
          digits: 6,
        );
        check(updated).isTrue;
        final rangeAfter =
            view.root.querySelector('input[type="range"]')!
                as web.HTMLInputElement;
        check(rangeAfter).equals(rangeBefore);
        check(double.parse(rangeAfter.min)).equals(-5);
        check(double.parse(rangeAfter.max)).equals(5);
        check(view.root.querySelector('.nb-ctrl-label')!.textContent)
            .equals('mu');

        // Grouped select renders <optgroup>
        final groupedView = ControlView(
          const SelectValue(
            key: 'fam',
            options: [StringValue('norm'), StringValue('binom')],
            labels: ['Normal', 'Binomial'],
            groups: ['Continuous', 'Discrete'],
            defaultIndex: 0,
            selectedIndex: 0,
          ),
          digits: 6,
          onChanged: (_, _, {required recordUndo}) {},
        );
        check(groupedView.root.querySelectorAll('optgroup').length).equals(2);
        view.dispose();
        groupedView.dispose();
      },
    );

    test('segmented select supports roving tabindex and arrow/home/end keyboard navigation', () {
      final changes = <({String key, Object? value, bool recordUndo})>[];
      late ControlView view;
      view = ControlView(
        const SelectValue(
          key: 'view',
          options: [StringValue('a'), StringValue('b'), StringValue('c')],
          labels: ['First', 'Second', 'Third'],
          style: 'segmented',
          defaultIndex: 0,
          selectedIndex: 0,
          label: 'View',
        ),
        digits: 6,
        onChanged: (key, value, {required recordUndo}) {
          changes.add((key: key, value: value, recordUndo: recordUndo));
          final idx = value! as int;
          view.tryUpdateInPlace(
            SelectValue(
              key: 'view',
              options: const [
                StringValue('a'),
                StringValue('b'),
                StringValue('c'),
              ],
              labels: const ['First', 'Second', 'Third'],
              style: 'segmented',
              defaultIndex: 0,
              selectedIndex: idx,
              label: 'View',
            ),
            digits: 6,
          );
        },
      );
      web.document.body!.append(view.root);
      try {
        List<web.HTMLButtonElement> buttons() {
          final nodes = view.root.querySelectorAll('.nb-ctrl-seg-btn');
          return [
            for (var i = 0; i < nodes.length; i++)
              nodes.item(i)! as web.HTMLButtonElement,
          ];
        }

        List<int> tabIndices() => [for (final b in buttons()) b.tabIndex];

        check(tabIndices()).deepEquals([0, -1, -1]);

        buttons()[0]
          ..focus()
          ..dispatchEvent(
            web.KeyboardEvent(
              'keydown',
              web.KeyboardEventInit(key: 'ArrowRight'),
            ),
          );
        check(tabIndices()).deepEquals([-1, 0, -1]);
        check(web.document.activeElement).equals(buttons()[1]);

        buttons()[1].dispatchEvent(
          web.KeyboardEvent('keydown', web.KeyboardEventInit(key: 'End')),
        );
        check(tabIndices()).deepEquals([-1, -1, 0]);
        check(web.document.activeElement).equals(buttons()[2]);

        buttons()[2].dispatchEvent(
          web.KeyboardEvent(
            'keydown',
            web.KeyboardEventInit(key: 'ArrowRight'),
          ),
        );
        check(tabIndices()).deepEquals([0, -1, -1]);
        check(web.document.activeElement).equals(buttons()[0]);

        buttons()[0].dispatchEvent(
          web.KeyboardEvent('keydown', web.KeyboardEventInit(key: 'ArrowLeft')),
        );
        check(tabIndices()).deepEquals([-1, -1, 0]);
        check(web.document.activeElement).equals(buttons()[2]);

        buttons()[2].dispatchEvent(
          web.KeyboardEvent('keydown', web.KeyboardEventInit(key: 'Home')),
        );
        check(tabIndices()).deepEquals([0, -1, -1]);
        check(web.document.activeElement).equals(buttons()[0]);

        check(changes.map((c) => c.value)).deepEquals([1, 2, 0, 2, 0]);
        check(changes.every((c) => c.recordUndo)).isTrue;
      } finally {
        view.root.remove();
        view.dispose();
      }
    });

    test('NotebookView enforces read-only Presentation mode on prose, math, and keyboard navigation', () async {
      final client = EngineClient();
      await client.importMarkdown('''
---
mode: presentation
width: wide
---

```math hide-code pin
a := slider(0..5, initial: 2)
```

```math
a + 1
```

Value is {{a}}.
''');
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        // Pinned math cell gets nb-cell-pinned class
        final pinned = view.root.querySelector('.nb-cell-pinned');
        check(pinned).isNotNull();

        // In Presentation mode, clicking prose, clicking math code, clicking
        // r[id], and Alt+Arrow navigation do NOT focus/edit any cell.
        web.document.body!.classList.add('nb-presentation-mode');
        try {
          final prose =
              view.root.querySelector('.nb-md-prose')! as web.HTMLElement;
          prose.click();
          check(view.focusedUid).isNull;

          final codeRest =
              view.root.querySelectorAll('.nb-math-input-rest').item(1)!
                  as web.HTMLElement;
          codeRest.click();
          check(view.focusedUid).isNull;

          final marginId =
              view.root.querySelector('.nb-margin-id')! as web.HTMLElement;
          marginId.click();
          check(view.focusedUid).isNull;

          view.focusAdjacentCell(1);
          check(view.focusedUid).isNull;
          view.focusAdjacentCell(-1);
          check(view.focusedUid).isNull;

          // scrollToAndFocusCell scrolls without opening editor in Presentation mode
          view.scrollToAndFocusCell(client.document.cells.first.uid);
          check(view.focusedUid).isNull;
        } finally {
          web.document.body!.classList.remove('nb-presentation-mode');
        }

        // Outside Presentation mode, clicking r[id] focuses a hide-code cell
        final marginId =
            view.root.querySelector('.nb-margin-id')! as web.HTMLElement;
        marginId.click();
        check(view.focusedUid).equals(client.document.cells.first.uid);
      } finally {
        view.root.remove();
      }
    });

    test('NotebookView reveals hide-code cells on Find matches and preserves flags on Duplicate', () async {
      final client = EngineClient();
      await client.importMarkdown('''
```math hide-code hide-output pin
secretVar := 42
```
''');
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        final origUid = client.document.cells.first.uid;
        final cellEl = view.root.querySelector('[data-uid="$origUid"]')!;

        // Find match marks the cell with nb-find-match and highlights inside .nb-math-code-rest
        view.highlightSearchMatches(
          query: 'secretVar',
          matchedUids: {origUid},
          activeUid: origUid,
        );
        check(cellEl.classList.contains('nb-find-match')).isTrue;
        check(cellEl.querySelectorAll('mark.nb-find-mark').length).equals(1);

        // Clearing Find removes nb-find-match so the cell collapses back
        view.highlightSearchMatches(
          query: '',
          matchedUids: const {},
          activeUid: null,
        );
        check(cellEl.classList.contains('nb-find-match')).isFalse;

        // Duplicating a math cell via overflow menu preserves hideCode, hideOutput, pinned
        final moreBtn =
            cellEl.querySelector('.nb-cell-more-btn')! as web.HTMLButtonElement;
        moreBtn.click();
        final menuBtns = cellEl.querySelectorAll('.dropdown-menu-item');
        web.HTMLButtonElement? dupBtn;
        for (var i = 0; i < menuBtns.length; i++) {
          final b = menuBtns.item(i)! as web.HTMLButtonElement;
          if ((b.textContent ?? '').contains('Duplicate cell')) {
            dupBtn = b;
            break;
          }
        }
        check(dupBtn).isNotNull();
        dupBtn!.click();
        await Future<void>.delayed(Duration.zero);

        check(client.document.cells.length).equals(2);
        final dup = client.document.cells[1] as MathCell;
        check(dup.source).equals('secretVar := 42');
        check(dup.hideCode).isTrue;
        check(dup.hideOutput).isTrue;
        check(dup.pinned).isTrue;
      } finally {
        view.root.remove();
      }
    });

    test(
      'PlotView updates dynamic title in-place without rebuilding widget',
      () {
        final p1 = PlotValue(
          is3d: false,
          variable: 'x',
          layers: [CurvePlotLayer(expr: Expr.parse('sin(x)'), variable: 'x')],
          minX: -3.0,
          maxX: 3.0,
          title: 'Initial Title',
        );
        final pv = PlotView(p1);
        web.document.body!.append(pv.root);
        try {
          final canvasBefore = pv.root.querySelector('canvas');
          final p2 = PlotValue(
            is3d: false,
            variable: 'x',
            layers: [CurvePlotLayer(expr: Expr.parse('cos(x)'), variable: 'x')],
            minX: -3.0,
            maxX: 3.0,
            title: 'Updated Title',
          );
          check(pv.update(p2)).isTrue;
          check(pv.root.querySelector('.nb-plot-title')?.textContent)
              .equals('Updated Title');
          check(pv.root.querySelector('canvas')).equals(canvasBefore);

          // Removing title deletes the header without rebuilding
          final p3 = PlotValue(
            is3d: false,
            variable: 'x',
            layers: [CurvePlotLayer(expr: Expr.parse('cos(x)'), variable: 'x')],
            minX: -3.0,
            maxX: 3.0,
          );
          check(pv.update(p3)).isTrue;
          check(pv.root.querySelector('.nb-plot-title')).isNull;
        } finally {
          pv.dispose();
          pv.root.remove();
        }
      },
    );

    test('extractNotebookTitle prefers frontmatter title with heading fallback and ControlView resets slider to null', () {
      check(
        NablaPersistence.extractNotebookTitle(
          '---\ntitle: "Frontmatter: Title"\nmode: presentation\n---\n\n# Real Heading\n',
          fallback: 'Fallback',
        ),
      ).equals('Frontmatter: Title');
      check(
        NablaPersistence.extractNotebookTitle(
          '---\nmode: presentation\nwidth: wide\n---\n\n# Real Heading\n',
          fallback: 'Fallback',
        ),
      ).equals('Real Heading');

      final events = <(String, Object?, bool)>[];
      const initial = ControlGroupValue([
        SliderValue(
          key: 'a',
          min: 0,
          max: 10,
          step: 1,
          defaultValue: 2,
          value: 7,
          label: 'Alpha',
        ),
        SelectValue(
          key: 'm',
          options: [StringValue('one'), StringValue('two')],
          defaultIndex: 0,
          selectedIndex: 1,
          label: 'Mode',
        ),
      ]);
      final cv = ControlView(
        initial,
        digits: 4,
        onChanged: (k, v, {required recordUndo}) =>
            events.add((k, v, recordUndo)),
      );
      web.document.body!.append(cv.root);
      try {
        // Clicking slider reset passes null so dynamic overrides clear cleanly
        final resetBtn =
            cv.root.querySelector('.nb-ctrl-slider-row .nb-ctrl-reset')!
                as web.HTMLButtonElement;
        resetBtn.click();
        check(events.single).equals(('a', null, true));

        // Focused <select> still syncs its selected value on external Undo update
        final selEl =
            cv.root.querySelector('.nb-ctrl-select')! as web.HTMLSelectElement
              ..focus();
        check(selEl.value).equals('1');
        cv.tryUpdateInPlace(
          const ControlGroupValue([
            SliderValue(
              key: 'a',
              min: 0,
              max: 10,
              step: 1,
              defaultValue: 2,
              value: 2,
              label: 'Alpha',
            ),
            SelectValue(
              key: 'm',
              options: [StringValue('one'), StringValue('two')],
              defaultIndex: 0,
              selectedIndex: 0,
              label: 'Mode',
            ),
          ]),
          digits: 4,
        );
        check(selEl.value).equals('0');
      } finally {
        cv.dispose();
        cv.root.remove();
      }
    });

    test('LeftSidebar Settings renders Presentation mode toggle and Structure shows muted flag glyphs', () {
      final client = EngineClient()
        ..document.frontmatter = const NotebookFrontmatter(
          title: 'Initial Title',
          description: 'Initial summary',
          author: 'Ada',
        );
      client.document.insertMathCell(
        'setup := 1',
        hideCode: true,
        hideOutput: true,
        pinned: true,
      );
      bool? toggledPresentation;
      bool? toggledWide;
      ({String? title, String? description, String? author})? updatedMeta;
      final sidebar = LeftSidebar(
        client: client,
        getActiveFileId: () => null,
        getFocusedUid: () => null,
        onNewFile: () {},
        onOpenFile: (_) {},
        onRenameFile: (_, _) {},
        onDeleteFile: (_) {},
        onImportFile: (_, _) {},
        onExportMarkdown: () {},
        onCopyShareUrl: () {},
        onSelectCell: (_) {},
        onDeleteCell: (_) {},
        onInsertMathCell: () {},
        onInsertTextCell: () {},
        onTerminalAction: () {},
        getPresentationMode: () => false,
        onTogglePresentationMode: (v) => toggledPresentation = v,
        onToggleWideLayout: (v) => toggledWide = v,
        onUpdateMetadata: ({title, description, author}) => updatedMeta = (
          title: title,
          description: description,
          author: author,
        ),
      );
      web.document.body!.append(sidebar.root);
      try {
        sidebar.setTab(LeftSidebarTab.structure);
        final flagGlyphs = sidebar.root.querySelectorAll('.nb-structure-flag');
        check(flagGlyphs.length).equals(3);

        sidebar.setTab(LeftSidebarTab.settings);

        final headings = sidebar.root.querySelectorAll('.nb-pane-heading');
        final headingTexts = [
          for (var i = 0; i < headings.length; i++)
            headings.item(i)?.textContent,
        ];
        check(headingTexts).deepEquals(['Notebook', 'Evaluation', 'Session']);
        check(sidebar.root.textContent ?? '').contains('Presentation mode');
        check((sidebar.root.textContent ?? '').contains('App view')).isFalse;
        check((sidebar.root.textContent ?? '').contains('Approximate mode'))
            .isFalse;
        check(
          (sidebar.root.textContent ?? '').contains('Implicit multiplication'),
        ).isFalse;

        final metaInputs = sidebar.root.querySelectorAll('.nb-setting-input');
        check(metaInputs.length).equals(2);
        final titleEl = metaInputs.item(0)! as web.HTMLInputElement;
        final authorEl = metaInputs.item(1)! as web.HTMLInputElement;
        final descEl =
            sidebar.root.querySelector('.nb-setting-textarea')!
                as web.HTMLTextAreaElement;
        check(descEl.rows).equals(3);
        check(titleEl.value).equals('Initial Title');
        check(descEl.value).equals('Initial summary');
        check(authorEl.value).equals('Ada');

        titleEl
          ..value = 'Renamed'
          ..dispatchEvent(web.Event('change'));
        check(updatedMeta)
            .equals((title: 'Renamed', description: null, author: null));

        descEl
          ..value = 'Updated desc'
          ..dispatchEvent(web.Event('change'));
        check(updatedMeta)
            .equals((title: null, description: 'Updated desc', author: null));

        authorEl
          ..value = 'Grace'
          ..dispatchEvent(web.Event('change'));
        check(updatedMeta)
            .equals((title: null, description: null, author: 'Grace'));

        final inputs = sidebar.root.querySelectorAll('.toggle-input');
        check(inputs.length).isGreaterOrEqual(2);
        (inputs.item(0)! as web.HTMLInputElement).click();
        check(toggledPresentation).equals(true);
        (inputs.item(1)! as web.HTMLInputElement).click();
        check(toggledWide).equals(true);

        final buttons = sidebar.root.querySelectorAll('button');
        web.HTMLButtonElement? clearBtn;
        for (var i = 0; i < buttons.length; i++) {
          final b = buttons.item(i)! as web.HTMLButtonElement;
          check(b.textContent == 'Edit Markdown source').isFalse;
          if (b.textContent == 'Clear session variables') clearBtn = b;
        }
        check(clearBtn).isNotNull();
        check(clearBtn!.disabled).isTrue;
        check(
          (sidebar.root.textContent ?? '').contains(
            'No active variables or assumptions.',
          ),
        ).isFalse;
        check(sidebar.root.querySelector('.nb-session-list')).isNull;

        client.environment.variables['x'] = ExprValue(IntegerNumber.of(42));
        sidebar.render();
        final buttonsAfter = sidebar.root.querySelectorAll('button');
        web.HTMLButtonElement? clearBtnAfter;
        for (var i = 0; i < buttonsAfter.length; i++) {
          final b = buttonsAfter.item(i)! as web.HTMLButtonElement;
          if (b.textContent == 'Clear session variables') clearBtnAfter = b;
        }
        check(clearBtnAfter).isNotNull();
        check(clearBtnAfter!.disabled).isFalse;
        check(sidebar.root.querySelector('.nb-session-list')?.textContent)
            .isNotNull()
            .contains('x := 42');
      } finally {
        sidebar.root.remove();
      }
    });

    test('MathCellView omits flag pills, renders toggle strip, hidden stub, bracket dblclick, and error visibility', () {
      final cell = MathCell(
        uid: 'm-flags',
        source: 'setup := 123\nb := 456',
        id: 1,
        value: ExprValue(IntegerNumber.of(123)),
        hideCode: true,
        hideOutput: true,
        pinned: true,
      );
      var focusCount = 0;
      final flagUpdates =
          <({bool? hideCode, bool? hideOutput, bool? pinned})>[];
      final view = MathCellView(
        cell: cell,
        environment: Environment(),
        registry: registry,
        isFocused: false,
        onFocus: ({int? caretOffset}) => focusCount++,
        onRun: (_, {required advance, required approximate}) {},
        onControlChanged: (_, _, {required recordUndo}) {},
        onInsertFollowUp: (_) {},
        onMoveUp: () {},
        onMoveDown: () {},
        onDuplicate: () {},
        onConvertToText: () {},
        onDelete: () {},
        onBlurExit: () {},
        onUpdateFlags: ({hideCode, hideOutput, pinned}) => flagUpdates.add((
          hideCode: hideCode,
          hideOutput: hideOutput,
          pinned: pinned,
        )),
      );
      web.document.body!.append(view.root);
      try {
        // Decoupled controls (no .nb-cell-row wrapper on MathCellView) and no resting flag pills
        check(view.root.querySelector('.nb-cell-row')).isNull;
        check(view.root.querySelectorAll('.nb-cell-flag-pill').length)
            .equals(0);

        // Live classes applied directly
        check(view.root.classList.contains('nb-hide-code')).isTrue;
        check(view.root.classList.contains('nb-hide-output')).isTrue;
        check(view.root.classList.contains('nb-cell-pinned')).isTrue;
        check(view.root.classList.contains('nb-has-error')).isFalse;

        // Real source still present in DOM for Find & Replace
        final restText =
            view.root.querySelector('.nb-math-code-rest')?.textContent ?? '';
        check(restText).contains('setup');
        check(restText).contains('123');

        // Slim clickable stub shows first line + line count and focuses on click
        final stub =
            view.root.querySelector('.nb-hidden-stub')! as web.HTMLElement;
        check(stub.textContent ?? '').contains('setup := 123 (2 lines)');
        stub.click();
        check(focusCount).equals(1);

        // Clicking r[id] badge also focuses hide-code cell
        final badge =
            view.root.querySelector('.nb-margin-id')! as web.HTMLElement;
        badge.click();
        check(focusCount).equals(2);

        // Double-clicking .nb-cell-bracket toggles hideCode
        final bracket =
            view.root.querySelector('.nb-cell-bracket')! as web.HTMLElement;
        bracket.dispatchEvent(web.MouseEvent('dblclick'));
        check(flagUpdates.last)
            .equals((hideCode: false, hideOutput: null, pinned: null));

        // Overflow menu renders compact affirmative toggle strip with aria-pressed
        final moreBtn =
            view.root.querySelector('.nb-cell-more-btn')!
                as web.HTMLButtonElement;
        moreBtn.click();
        final toggles = view.root.querySelectorAll('.nb-cell-toggle-btn');
        check(toggles.length).equals(3);
        for (var i = 0; i < 3; i++) {
          final btn = toggles.item(i)! as web.HTMLButtonElement;
          check(btn.getAttribute('aria-pressed')).equals('true');
        }
        (toggles.item(1)! as web.HTMLButtonElement).click();
        check(
          (toggles.item(1)! as web.HTMLButtonElement).getAttribute(
            'aria-pressed',
          ),
        ).equals('false');
        check(flagUpdates.last)
            .equals((hideCode: null, hideOutput: false, pinned: null));

        // ErrorValue sets nb-has-error so errors remain visible even when hideOutput is true
        final errCell = MathCell(
          uid: cell.uid,
          source: cell.source,
          id: cell.id,
          value: const ErrorValue('Boom'),
          hideCode: true,
          hideOutput: true,
          pinned: true,
        );
        view.update(errCell, Environment());
        check(view.root.classList.contains('nb-has-error')).isTrue;
        check(view.root.querySelector('.nb-output-error')?.textContent)
            .equals('Boom');
      } finally {
        view.dispose();
        view.root.remove();
      }
    });

    test('MathCellView preserves unsaved editor text when flags update and syncs on external source change', () {
      final cell = MathCell(
        uid: 'm-edit-flags',
        source: 'a := 1',
        id: 1,
        value: ExprValue(IntegerNumber.one),
      );
      final view = MathCellView(
        cell: cell,
        environment: Environment(),
        registry: registry,
        isFocused: true,
        onFocus: ({int? caretOffset}) {},
        onRun: (_, {required advance, required approximate}) {},
        onControlChanged: (_, _, {required recordUndo}) {},
        onInsertFollowUp: (_) {},
        onMoveUp: () {},
        onMoveDown: () {},
        onDuplicate: () {},
        onConvertToText: () {},
        onDelete: () {},
        onBlurExit: () {},
      );
      web.document.body!.append(view.root);
      try {
        final textarea =
            view.root.querySelector('textarea')! as web.HTMLTextAreaElement;
        textarea
          ..value = 'a := 2'
          ..dispatchEvent(web.Event('input'));
        check(view.currentSource).equals('a := 2');

        // Flag-only update from worker must NOT clobber unsaved editor text
        view.update(
          MathCell(
            uid: cell.uid,
            source: 'a := 1',
            id: cell.id,
            value: cell.value,
            pinned: true,
            hideOutput: true,
          ),
          Environment(),
        );
        check(view.currentSource).equals('a := 2');
        check(view.root.classList.contains('nb-cell-pinned')).isTrue;
        check(view.root.classList.contains('nb-hide-output')).isTrue;

        // Genuine persisted source change (e.g. Undo/Replace) DOES sync editor
        view.update(
          MathCell(
            uid: cell.uid,
            source: 'a := 99',
            id: cell.id,
            value: ExprValue(IntegerNumber.of(99)),
            pinned: true,
          ),
          Environment(),
        );
        check(view.currentSource).equals('a := 99');
      } finally {
        view.dispose();
        view.root.remove();
      }
    });

    test('MathCellView resizes PlotView when hideOutput toggles off or cell gains focus', () {
      final plotVal = PlotValue(
        is3d: false,
        variable: 'x',
        layers: [CurvePlotLayer(expr: Expr.parse('sin(x)'), variable: 'x')],
        minX: -3.0,
        maxX: 3.0,
      );
      final cell = MathCell(
        uid: 'm-hide-out-plot',
        source: 'plot(sin(x), x: -3..3)',
        id: 1,
        value: plotVal,
        hideOutput: true,
      );
      final view = buildMathView(cell, Environment());
      view.root.style.width = '500px';
      web.document.body!.append(view.root);
      try {
        // Simulate CSS hiding output while unfocused
        final output =
            view.root.querySelector('.nb-math-output')! as web.HTMLElement;
        output.style.display = 'none';
        view.resizeRenderables();
        final canvas =
            view.root.querySelector('canvas')! as web.HTMLCanvasElement;
        check(canvas.width).isLessOrEqual(1);

        // Reveal output and focus cell -> PlotView resizes to container width
        output.style.display = 'block';
        view.setFocused(true);
        check(canvas.width).isGreaterThan(100);

        // Collapse again, hide output, then toggle hideOutput OFF while unfocused
        view.setFocused(false);
        output.style.display = 'none';
        view.resizeRenderables();
        check(canvas.width).isLessOrEqual(1);
        output.style.display = 'block';
        view.update(
          MathCell(
            uid: cell.uid,
            source: cell.source,
            id: cell.id,
            value: plotVal,
            hideOutput: false,
          ),
          Environment(),
        );
        check(canvas.width).isGreaterThan(100);
      } finally {
        view.dispose();
        view.root.remove();
      }
    });

    test('LeftSidebar Structure tab is read-only in Presentation mode', () {
      final client = EngineClient()
        ..document.frontmatter = const NotebookFrontmatter(
          mode: NotebookMode.presentation,
        );
      client.document.insertMarkdownCell('# Intro');
      client.document.insertMathCell('x := 1', hideCode: true, pinned: true);
      final sidebar = LeftSidebar(
        client: client,
        getActiveFileId: () => null,
        getFocusedUid: () => null,
        onNewFile: () {},
        onOpenFile: (_) {},
        onRenameFile: (_, _) {},
        onDeleteFile: (_) {},
        onImportFile: (_, _) {},
        onExportMarkdown: () {},
        onCopyShareUrl: () {},
        onSelectCell: (_) {},
        onDeleteCell: (_) {},
        onInsertMathCell: () {},
        onInsertTextCell: () {},
        onTerminalAction: () {},
        getPresentationMode: () => true,
      );
      web.document.body!.append(sidebar.root);
      try {
        sidebar.setTab(LeftSidebarTab.structure);
        check(sidebar.root.querySelector('.nb-structure-actions')).isNull;
        check(sidebar.root.querySelectorAll('.nb-row-actions').length)
            .equals(0);
        check(sidebar.root.querySelectorAll('.nb-structure-heading').length)
            .equals(1);
        check(sidebar.root.querySelectorAll('.nb-structure-flag').length)
            .equals(2);
      } finally {
        sidebar.root.remove();
      }
    });

    test('ControlView omits inline text input previews and shows errors on hover only', () {
      final cv = ControlView(
        ControlGroupValue([
          InputValue(
            key: 'n',
            defaultSource: '0',
            source: '0',
            evaluated: ExprValue(IntegerNumber.zero),
            label: 'Point',
          ),
          const InputValue(
            key: 'empty',
            defaultSource: '',
            source: '',
            evaluated: StringValue(''),
            label: 'Constraint',
          ),
          InputValue(
            key: 'sym',
            defaultSource: 'pi / 2',
            source: 'pi / 2',
            evaluated: ExprValue(Constant.pi / IntegerNumber.two),
            label: 'Angle',
          ),
          const InputValue(
            key: 'bad',
            defaultSource: 'x',
            source: 'sin(',
            evaluated: ErrorValue('Unexpected end of input'),
            label: 'Formula',
          ),
        ]),
        digits: 6,
        onChanged: (_, _, {required recordUndo}) {},
      );
      web.document.body!.append(cv.root);
      try {
        check(cv.root.querySelectorAll('.nb-ctrl-preview').length).equals(0);
        check(cv.root.querySelectorAll('.nb-ctrl-error').length).equals(0);
        check(web.document.querySelector('.nb-ctrl-error-tip')).isNull;

        final inputs = cv.root.querySelectorAll('.nb-ctrl-input');
        check(inputs.length).equals(4);
        final badInput = inputs.item(3)! as web.HTMLInputElement;
        check(badInput.classList.contains('has-error')).isTrue;
        check(badInput.getAttribute('aria-invalid')).equals('true');

        // Hover reveals the floating error tooltip.
        badInput.dispatchEvent(web.MouseEvent('mouseenter'));
        final tip = web.document.querySelector('.nb-ctrl-error-tip');
        check(tip).isNotNull();
        check(tip!.getAttribute('role')).equals('tooltip');
        check(tip.textContent).equals('Unexpected end of input');

        // Updating to a new error while hovered updates the visible tooltip.
        cv.tryUpdateInPlace(
          ControlGroupValue([
            InputValue(
              key: 'n',
              defaultSource: '0',
              source: '0',
              evaluated: ExprValue(IntegerNumber.zero),
              label: 'Point',
            ),
            const InputValue(
              key: 'empty',
              defaultSource: '',
              source: '',
              evaluated: StringValue(''),
              label: 'Constraint',
            ),
            InputValue(
              key: 'sym',
              defaultSource: 'pi / 2',
              source: 'pi / 2',
              evaluated: ExprValue(Constant.pi / IntegerNumber.two),
              label: 'Angle',
            ),
            const InputValue(
              key: 'bad',
              defaultSource: 'x',
              source: '1 /',
              evaluated: ErrorValue('Expected expression'),
              label: 'Formula',
            ),
          ]),
          digits: 6,
        );
        check(web.document.querySelector('.nb-ctrl-error-tip')?.textContent)
            .equals('Expected expression');

        // Mouse leave removes the tooltip.
        badInput.dispatchEvent(web.MouseEvent('mouseleave'));
        check(web.document.querySelector('.nb-ctrl-error-tip')).isNull;

        // Re-hover then clear error removes error state and tooltip.
        badInput.dispatchEvent(web.MouseEvent('mouseenter'));
        check(web.document.querySelector('.nb-ctrl-error-tip')).isNotNull();
        cv.tryUpdateInPlace(
          ControlGroupValue([
            InputValue(
              key: 'n',
              defaultSource: '0',
              source: '0',
              evaluated: ExprValue(IntegerNumber.zero),
              label: 'Point',
            ),
            const InputValue(
              key: 'empty',
              defaultSource: '',
              source: '',
              evaluated: StringValue(''),
              label: 'Constraint',
            ),
            InputValue(
              key: 'sym',
              defaultSource: 'pi / 2',
              source: 'pi / 2',
              evaluated: ExprValue(Constant.pi / IntegerNumber.two),
              label: 'Angle',
            ),
            const InputValue(
              key: 'bad',
              defaultSource: 'x',
              source: 'x',
              evaluated: ExprValue(Variable('x')),
              label: 'Formula',
            ),
          ]),
          digits: 6,
        );
        check(badInput.classList.contains('has-error')).isFalse;
        check(badInput.getAttribute('aria-invalid')).isNull;
        check(web.document.querySelector('.nb-ctrl-error-tip')).isNull;

        // Re-introduce error, hover, and confirm dispose removes tooltip.
        cv.tryUpdateInPlace(
          ControlGroupValue([
            InputValue(
              key: 'n',
              defaultSource: '0',
              source: '0',
              evaluated: ExprValue(IntegerNumber.zero),
              label: 'Point',
            ),
            const InputValue(
              key: 'empty',
              defaultSource: '',
              source: '',
              evaluated: StringValue(''),
              label: 'Constraint',
            ),
            InputValue(
              key: 'sym',
              defaultSource: 'pi / 2',
              source: 'pi / 2',
              evaluated: ExprValue(Constant.pi / IntegerNumber.two),
              label: 'Angle',
            ),
            const InputValue(
              key: 'bad',
              defaultSource: 'x',
              source: '(',
              evaluated: ErrorValue('Unclosed paren'),
              label: 'Formula',
            ),
          ]),
          digits: 6,
        );
        badInput.dispatchEvent(web.MouseEvent('mouseenter'));
        check(web.document.querySelector('.nb-ctrl-error-tip')).isNotNull();
      } finally {
        cv.dispose();
        cv.root.remove();
      }
      check(web.document.querySelector('.nb-ctrl-error-tip')).isNull;
    });

    test('NotebookView stacks multiple pinned cells and marks only the bottom-most stuck cell', () async {
      final client = EngineClient();
      await client.importMarkdown('''
```math hide-code pin
a := slider(0..5, initial: 1)
```

```math hide-code pin
b := slider(0..5, initial: 2)
```

${List.filled(18, 'Filler paragraph for scrolling test.\n').join('\n')}
''');
      final styleEl = web.document.createElement('style')
        ..textContent = '''
          .nb-pin-test-scroller { height: 220px; overflow-y: auto; position: relative; }
          .nb-pin-test-scroller .nb-cell-pinned:not(.focused) { position: sticky; top: var(--nb-pin-top, 0px); z-index: var(--nb-pin-z, 20); }
        ''';
      final scroller = createDiv(
        className: 'main-content nb-main nb-pin-test-scroller',
      );
      final view = NotebookView(client);
      scroller.append(view.root);
      web.document.head!.append(styleEl);
      web.document.body!.append(scroller);
      try {
        view.syncPinnedLayout();
        final pinnedCells = view.root.querySelectorAll('.nb-cell-pinned');
        check(pinnedCells.length).equals(2);
        final c1 = pinnedCells.item(0)! as web.HTMLElement;
        final c2 = pinnedCells.item(1)! as web.HTMLElement;
        final h1 = c1.getBoundingClientRect().height;
        final h2 = c2.getBoundingClientRect().height;
        check(h1).isGreaterThan(0);
        check(h2).isGreaterThan(0);

        check(c1.style.getPropertyValue('--nb-pin-top')).equals('0.0px');
        check(c2.style.getPropertyValue('--nb-pin-top'))
            .equals('${h1.toStringAsFixed(1)}px');
        final z1 = int.parse(c1.style.getPropertyValue('--nb-pin-z'));
        final z2 = int.parse(c2.style.getPropertyValue('--nb-pin-z'));
        check(z1).isGreaterThan(z2);
        check(scroller.style.getPropertyValue('--nb-pinned-stack-height'))
            .equals('${(h1 + h2).toStringAsFixed(1)}px');

        // At scrollTop == 0, neither pinned cell is stuck.
        check(c1.classList.contains('nb-pinned-stuck')).isFalse;
        check(c2.classList.contains('nb-pinned-stuck')).isFalse;
        check(c1.classList.contains('nb-pinned-stuck-tail')).isFalse;
        check(c2.classList.contains('nb-pinned-stuck-tail')).isFalse;

        // Scroll past both cells: both stuck, only the bottom-most gets tail.
        scroller.scrollTop = 260;
        scroller.dispatchEvent(web.Event('scroll'));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        view.syncPinnedLayout();
        check(c1.classList.contains('nb-pinned-stuck')).isTrue;
        check(c2.classList.contains('nb-pinned-stuck')).isTrue;
        check(c1.classList.contains('nb-pinned-stuck-tail')).isFalse;
        check(c2.classList.contains('nb-pinned-stuck-tail')).isTrue;

        // Focusing Cell 1 unsticks it and promotes Cell 2 to top 0.0px.
        view.focusCell(client.document.cells.first.uid);
        check(c1.style.getPropertyValue('--nb-pin-top')).equals('');
        check(c2.style.getPropertyValue('--nb-pin-top')).equals('0.0px');
      } finally {
        scroller.remove();
        styleEl.remove();
      }
    });

    test(
      'interacting with stuck pinned controls does not scroll the viewport',
      () async {
        final client = EngineClient();
        await client.importMarkdown('''
```math hide-code pin
mode := select(['short', 'tall'], initial: 0, label: 'Mode');
label := input('alpha', label: 'Label')
```

${List.filled(14, 'Upper filler paragraph for scrolling test.\n').join('\n')}

## Lower Section

${List.filled(14, 'Lower filler paragraph for scrolling test.\n').join('\n')}
''');
        final styleEl = web.document.createElement('style')
          ..textContent = '''
          .nb-pin-guard-scroller { height: 260px; overflow-y: auto; overflow-anchor: none; position: relative; }
          .nb-pin-guard-scroller .nb-cell-pinned:not(.focused) { position: sticky; top: var(--nb-pin-top, 0px); z-index: var(--nb-pin-z, 20); overflow-anchor: none; background: #fff; }
          .nb-pin-guard-scroller .nb-cell:not(.nb-cell-pinned),
          .nb-pin-guard-scroller .nb-md-prose :is(h1, h2, h3, h4, h5, h6) {
            scroll-margin-top: calc(var(--nb-pinned-stack-height, 0px) + 12px);
          }
        ''';
        final scroller = createDiv(
          className: 'main-content nb-main nb-pin-guard-scroller',
        );
        final view = NotebookView(client);
        scroller.append(view.root);
        web.document.head!.append(styleEl);
        web.document.body!.append(scroller);
        try {
          view.syncPinnedLayout();
          scroller.scrollTop = 320;
          scroller.dispatchEvent(web.Event('scroll'));
          await Future<void>.delayed(const Duration(milliseconds: 60));
          view.syncPinnedLayout();

          final pinnedCell = view.root.querySelector('.nb-cell-pinned')!;
          check(pinnedCell.classList.contains('nb-pinned-stuck')).isTrue;

          final selectEl =
              pinnedCell.querySelector('select')! as web.HTMLSelectElement;
          final inputEl =
              pinnedCell.querySelector('input[type="text"]')!
                  as web.HTMLInputElement;

          final beforeSelect = scroller.scrollTop;
          selectEl
            ..dispatchEvent(
              web.PointerEvent(
                'pointerdown',
                web.PointerEventInit(bubbles: true),
              ),
            )
            ..focus();
          await Future<void>.delayed(const Duration(milliseconds: 60));
          check((scroller.scrollTop - beforeSelect).abs()).isLessOrEqual(1.0);

          final beforeInput = scroller.scrollTop;
          inputEl
            ..dispatchEvent(
              web.PointerEvent(
                'pointerdown',
                web.PointerEventInit(bubbles: true),
              ),
            )
            ..focus();
          await Future<void>.delayed(const Duration(milliseconds: 60));
          check((scroller.scrollTop - beforeInput).abs()).isLessOrEqual(1.0);
        } finally {
          scroller.remove();
          styleEl.remove();
        }
      },
    );

    test('updating a pinned control preserves visible section position and patches interpolations in-place', () async {
      final client = EngineClient();
      await client.importMarkdown('''
```math hide-code pin
mode := select(['short', 'tall'], initial: 0, label: 'Mode')
```

## Dynamic Top

Value: {{if(mode == 'tall', [[1, 2], [3, 4], [5, 6], [7, 8], [9, 10], [11, 12], [13, 14], [15, 16]], 1)}}

${List.filled(6, 'Upper filler paragraph for anchor test.\n').join('\n')}

## Target Section

${List.filled(20, 'Lower filler paragraph for anchor test.\n').join('\n')}
''');
      final styleEl = web.document.createElement('style')
        ..textContent = '''
          .nb-pin-anchor-scroller { height: 280px; overflow-y: auto; overflow-anchor: none; position: relative; }
          .nb-pin-anchor-scroller .nb-cell-pinned:not(.focused) { position: sticky; top: var(--nb-pin-top, 0px); z-index: var(--nb-pin-z, 20); overflow-anchor: none; background: #fff; }
          .nb-pin-anchor-scroller .nb-cell:not(.nb-cell-pinned),
          .nb-pin-anchor-scroller .nb-md-prose :is(h1, h2, h3, h4, h5, h6) {
            scroll-margin-top: calc(var(--nb-pinned-stack-height, 0px) + 12px);
          }
          .nb-pin-anchor-scroller math mtable { display: inline-table; }
          .nb-pin-anchor-scroller math mtr { display: table-row; }
          .nb-pin-anchor-scroller math mtd { display: table-cell; height: 28px; }
        ''';
      final scroller = createDiv(
        className: 'main-content nb-main nb-pin-anchor-scroller',
      );
      final view = NotebookView(client);
      scroller.append(view.root);
      web.document.head!.append(styleEl);
      web.document.body!.append(scroller);
      try {
        view.syncPinnedLayout();
        final pinnedUid = client.document.cells.whereType<MathCell>().first.uid;

        // At scrollTop == 0, toggling the control keeps scrollTop at 0.
        await client.updateControl(pinnedUid, 'mode', 1, recordUndo: true);
        view.render();
        check(scroller.scrollTop).equals(0);
        await client.updateControl(pinnedUid, 'mode', 0, recordUndo: true);
        view.render();
        check(scroller.scrollTop).equals(0);

        final headingBefore =
            view.root.querySelector('#target-section')! as web.HTMLElement;
        final pinnedCell =
            view.root.querySelector('.nb-cell-pinned')! as web.HTMLElement;
        // Scroll so #target-section sits just below the stuck pinned bar.
        final targetRect = headingBefore.getBoundingClientRect();
        final scrollerRect = scroller.getBoundingClientRect();
        scroller.scrollTop =
            scroller.scrollTop +
            (targetRect.top - scrollerRect.top) -
            (pinnedCell.getBoundingClientRect().height + 16);
        scroller.dispatchEvent(web.Event('scroll'));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        view.syncPinnedLayout();

        double pinnedBottom() => pinnedCell.getBoundingClientRect().bottom;
        final offsetBefore =
            headingBefore.getBoundingClientRect().top - pinnedBottom();

        // Grow section above: heading node stays connected & visually anchored.
        await client.updateControl(pinnedUid, 'mode', 1, recordUndo: true);
        view.render();
        final headingAfterGrow =
            view.root.querySelector('#target-section')! as web.HTMLElement;
        check(headingBefore.isConnected).isTrue;
        check(headingAfterGrow == headingBefore).isTrue;
        final offsetAfterGrow =
            headingAfterGrow.getBoundingClientRect().top - pinnedBottom();
        check((offsetAfterGrow - offsetBefore).abs()).isLessOrEqual(2.0);

        // Shrink section above: heading node stays connected & visually anchored.
        await client.updateControl(pinnedUid, 'mode', 0, recordUndo: true);
        view.render();
        final headingAfterShrink =
            view.root.querySelector('#target-section')! as web.HTMLElement;
        check(headingBefore.isConnected).isTrue;
        check(headingAfterShrink == headingBefore).isTrue;
        final offsetAfterShrink =
            headingAfterShrink.getBoundingClientRect().top - pinnedBottom();
        check((offsetAfterShrink - offsetBefore).abs()).isLessOrEqual(2.0);
      } finally {
        scroller.remove();
        styleEl.remove();
      }
    });

    test(
      'navigateToAnchor still clears the pinned stack via scroll-margin-top',
      () async {
        final client = EngineClient();
        await client.importMarkdown('''
```math hide-code pin
mode := select(['a', 'b'], initial: 0, label: 'Mode')
```

${List.filled(14, 'Upper filler paragraph for anchor clearance test.\n').join('\n')}

## Target Section

${List.filled(18, 'Lower filler paragraph for anchor clearance test.\n').join('\n')}
''');
        final styleEl = web.document.createElement('style')
          ..textContent = '''
          .nb-pin-nav-scroller { height: 260px; overflow-y: auto; overflow-anchor: none; position: relative; }
          .nb-pin-nav-scroller .nb-cell-pinned:not(.focused) { position: sticky; top: var(--nb-pin-top, 0px); z-index: var(--nb-pin-z, 20); overflow-anchor: none; background: #fff; }
          .nb-pin-nav-scroller .nb-cell:not(.nb-cell-pinned),
          .nb-pin-nav-scroller .nb-md-prose :is(h1, h2, h3, h4, h5, h6) {
            scroll-margin-top: calc(var(--nb-pinned-stack-height, 0px) + 12px);
          }
        ''';
        final scroller = createDiv(
          className: 'main-content nb-main nb-pin-nav-scroller',
        );
        final view = NotebookView(client);
        scroller.append(view.root);
        web.document.head!.append(styleEl);
        web.document.body!.append(scroller);
        try {
          view.syncPinnedLayout();
          final navigated = view.navigateToAnchor('target-section');
          check(navigated).isTrue;
          await Future<void>.delayed(const Duration(milliseconds: 60));
          view.syncPinnedLayout();

          final pinnedCell =
              view.root.querySelector('.nb-cell-pinned')! as web.HTMLElement;
          final heading =
              view.root.querySelector('#target-section')! as web.HTMLElement;
          check(
            heading.getBoundingClientRect().top,
          ).isGreaterOrEqual(pinnedCell.getBoundingClientRect().bottom - 1.0);
        } finally {
          scroller.remove();
          styleEl.remove();
        }
      },
    );

    test('CommandPalette exposes all cell and view commands and preserves focus on mousedown', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      final paletteBtn =
          mount('button', 'nb-palette-btn') as web.HTMLButtonElement;
      mount('button', 'nb-undo');
      mount('button', 'nb-redo');
      mount('button', 'nb-help-btn');
      mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      final main = mount('div', 'nabla-mount');

      try {
        final app = NablaApp();
        await app.ready;

        // Open Command Palette and assert all expected commands are listed.
        paletteBtn.click();
        final backdrop = web.document.querySelector('.modal-backdrop')!;
        final allText = backdrop.textContent ?? '';
        for (final expected in [
          'New Math Cell',
          'New Text Cell',
          'Evaluate Current Cell',
          'Approximate Current Cell',
          'Copy Cell Result',
          'Copy Cell LaTeX',
          'Hide / Show Code (Current Cell)',
          'Hide / Show Output (Current Cell)',
          'Pin / Unpin to Top (Current Cell)',
          'Move Cell Up',
          'Move Cell Down',
          'Duplicate Current Cell',
          'Convert Cell Type (Math / Text)',
          'Delete Current Cell',
          'Toggle Wide / Editorial Layout',
        ]) {
          check(
            allText.contains(expected),
            because: 'Missing palette command: $expected',
          ).isTrue;
        }
        // Close palette via Escape.
        web.document.dispatchEvent(
          web.KeyboardEvent('keydown', web.KeyboardEventInit(key: 'Escape')),
        );

        // Insert a math cell, focus it, verify menu omits Insert math/text below.
        final emptyAdd = main.querySelector('.btn-primary') as web.HTMLElement?;
        emptyAdd?.click();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        final mathCell = main.querySelector('.nb-cell-math')!;
        (mathCell.querySelector('.nb-cell-more-btn')! as web.HTMLButtonElement)
            .click();
        final mathMenuText =
            mathCell.querySelector('.nb-cell-menu')?.textContent ?? '';
        check(mathMenuText.contains('Insert math below')).isFalse;
        check(mathMenuText.contains('Insert text below')).isFalse;
        (mathCell.querySelector('.nb-cell-more-btn')! as web.HTMLButtonElement)
            .click();

        // Dispatch mousedown + click on "Hide / Show Output (Current Cell)" in
        // the palette while the math cell is focused: focus must be preserved
        // so the flag toggles on the focused cell.
        paletteBtn.click();
        final items = backdrop.querySelectorAll('.nb-palette-item');
        web.HTMLButtonElement? hideOutBtn;
        for (var i = 0; i < items.length; i++) {
          final btn = items.item(i)! as web.HTMLButtonElement;
          if ((btn.textContent ?? '').contains(
            'Hide / Show Output (Current Cell)',
          )) {
            hideOutBtn = btn;
            break;
          }
        }
        check(hideOutBtn).isNotNull();
        hideOutBtn!
          ..dispatchEvent(
            web.MouseEvent('mousedown', web.MouseEventInit(bubbles: true)),
          )
          ..click();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        check(
          main
              .querySelector('.nb-cell-math')!
              .classList
              .contains('nb-hide-output'),
        ).isTrue;
      } finally {
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });

    test('opening a presentation-mode notebook closes both sidebars without overwriting preference', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      NablaPersistence.setRightSidebarOpen(true);
      await NablaPersistence.flush();

      final presDoc = NotebookDocument()
        ..frontmatter = const NotebookFrontmatter(
          title: 'Slide Deck',
          mode: NotebookMode.presentation,
        )
        ..insertMarkdownCell('# Slide 1');
      final entry = NablaPersistence.createFile(
        name: 'Slide Deck',
        snapshot: presDoc.toJson(),
      );
      await NablaPersistence.flush();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      mount('button', 'nb-palette-btn');
      mount('button', 'nb-undo');
      mount('button', 'nb-redo');
      mount('button', 'nb-help-btn');
      final left = mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      mount('div', 'nabla-mount');

      web.document.body!.classList
        ..remove('sidebar-collapsed')
        ..add('nb-right-open');

      try {
        final app = NablaApp();
        await app.ready;

        // Initial open of a presentation-mode file closes both sidebars.
        check(web.document.body!.classList.contains('sidebar-collapsed'))
            .isTrue;
        check(web.document.body!.classList.contains('nb-right-open')).isFalse;
        check(NablaPersistence.rightSidebarOpen()).isTrue;

        // Simulate user opening both sidebars and re-opening the file from Files.
        web.document.body!.classList
          ..remove('sidebar-collapsed')
          ..add('nb-right-open');
        final fileRow = left.querySelector('.nb-file-row')! as web.HTMLElement;
        check(fileRow.textContent ?? '').contains(entry.name);
        fileRow.click();
        await Future<void>.delayed(const Duration(milliseconds: 30));

        check(web.document.body!.classList.contains('sidebar-collapsed'))
            .isTrue;
        check(web.document.body!.classList.contains('nb-right-open')).isFalse;
        check(NablaPersistence.rightSidebarOpen()).isTrue;
      } finally {
        web.document.body!.classList
          ..remove('sidebar-collapsed')
          ..remove('nb-right-open')
          ..remove('nb-presentation-mode')
          ..remove('nb-wide-layout');
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });

    test('empty home renders presentations on top and examples below', () {
      final view = NotebookView(EngineClient())
        ..setExamples(const [
          NotebookExample(
            id: 'distributions',
            category: 'Probability & Statistics',
            title: 'Probability Distributions Explorer',
            description: 'Explore 30 distributions.',
            file: 'notebooks/distributions.md',
            presentation: true,
          ),
          NotebookExample(
            id: 'expressions',
            category: 'Symbolic Algebra & Calculus',
            title: 'Symbolic Expression Inspector',
            description: 'Inspect symbolic expressions.',
            file: 'notebooks/expressions.md',
            presentation: true,
          ),
          NotebookExample(
            id: 'riemann-zeta',
            category: 'Number Theory',
            title: 'The Riemann Zeta Function',
            description: 'Basel values and analytic continuation.',
            file: 'notebooks/riemann-zeta.md',
          ),
        ]);

      final sections = view.root.querySelectorAll('.nb-empty-examples');
      check(sections.length).equals(2);
      final firstSection = sections.item(0)! as web.Element;
      final secondSection = sections.item(1)! as web.Element;
      check(
        firstSection.querySelector('.nb-empty-examples-heading')?.textContent,
      ).equals('Interactive Presentations');
      final presentationCards = firstSection.querySelectorAll(
        '.nb-empty-presentation-card',
      );
      check(presentationCards.length).equals(2);
      final firstPresentation = presentationCards.item(0)! as web.Element;
      final secondPresentation = presentationCards.item(1)! as web.Element;
      check(firstPresentation.tagName).equals('A');
      check(firstPresentation.getAttribute('href'))
          .equals('?open=notebooks/distributions.md');
      check(secondPresentation.tagName).equals('A');
      check(secondPresentation.getAttribute('href'))
          .equals('?open=notebooks/expressions.md');
      check(
        secondSection.querySelector('.nb-empty-examples-heading')?.textContent,
      ).equals('Example Notebooks');
      final exampleCards = secondSection.querySelectorAll(
        '.nb-empty-example-card',
      );
      check(exampleCards.length).equals(1);
      final firstExample = exampleCards.item(0)! as web.Element;
      check(firstExample.tagName).equals('A');
      check(firstExample.getAttribute('href'))
          .equals('?open=notebooks/riemann-zeta.md');
      check(
        secondSection.querySelectorAll('.nb-empty-presentation-card').length,
      ).equals(0);

      final footer = view.root.querySelector('footer.nb-empty-footer');
      check(footer).isNotNull();
      check(footer!.textContent ?? '').contains('Dart Data');
      check(footer.textContent ?? '').contains('Lukas Renggli');
      check(footer.textContent ?? '').contains('MIT License');
      final parentLinks = footer.querySelectorAll('a[href="../"]');
      check(parentLinks.length).isGreaterOrEqual(1);

      final installBtn =
          footer.querySelector('.nb-empty-install-btn')!
              as web.HTMLButtonElement;
      check(installBtn.textContent).equals('Install Nabla');
      check(installBtn.hasAttribute('hidden')).isTrue;
      view.setCanInstall(true);
      check(installBtn.hasAttribute('hidden')).isFalse;
      view.setCanInstall(false);
      check(installBtn.hasAttribute('hidden')).isTrue;
    });

    test('empty home cards load in-place on plain click and allow native new-tab clicks', () {
      final loaded = <NotebookExample>[];
      final view = NotebookView(EngineClient(), onLoadExample: loaded.add)
        ..setExamples(const [
          NotebookExample(
            id: 'distributions',
            category: 'Probability & Statistics',
            title: 'Probability Distributions Explorer',
            description: 'Explore 30 distributions.',
            file: 'notebooks/distributions.md',
            presentation: true,
          ),
          NotebookExample(
            id: 'riemann-zeta',
            category: 'Number Theory',
            title: 'The Riemann Zeta Function',
            description: 'Basel values and analytic continuation.',
            file: 'notebooks/riemann-zeta.md',
          ),
        ]);

      var defaultPreventedByCard = false;
      view.root.addEventListener(
        'click',
        ((web.Event event) {
          defaultPreventedByCard = event.defaultPrevented;
          event.preventDefault();
        }).toJS,
      );

      final cards = view.root.querySelectorAll('a.nb-empty-example-card');
      check(cards.length).equals(2);
      final presentationCard = cards.item(0)! as web.HTMLAnchorElement;
      final exampleCard = cards.item(1)! as web.HTMLAnchorElement;

      // Plain left-click intercepts navigation and invokes onLoadExample.
      presentationCard.dispatchEvent(
        web.MouseEvent(
          'click',
          web.MouseEventInit(bubbles: true, cancelable: true),
        ),
      );
      check(defaultPreventedByCard).isTrue;
      check(loaded.map((e) => e.id).toList()).deepEquals(['distributions']);

      exampleCard.dispatchEvent(
        web.MouseEvent(
          'click',
          web.MouseEventInit(bubbles: true, cancelable: true),
        ),
      );
      check(defaultPreventedByCard).isTrue;
      check(loaded.map((e) => e.id).toList())
          .deepEquals(['distributions', 'riemann-zeta']);

      // Modified and middle clicks must pass through to browser link handling.
      final passthroughEvents = [
        web.MouseEventInit(bubbles: true, cancelable: true, ctrlKey: true),
        web.MouseEventInit(bubbles: true, cancelable: true, metaKey: true),
        web.MouseEventInit(bubbles: true, cancelable: true, shiftKey: true),
        web.MouseEventInit(bubbles: true, cancelable: true, altKey: true),
        web.MouseEventInit(bubbles: true, cancelable: true, button: 1),
      ];
      for (final card in [presentationCard, exampleCard]) {
        for (final init in passthroughEvents) {
          loaded.clear();
          defaultPreventedByCard = true;
          card.dispatchEvent(web.MouseEvent('click', init));
          check(defaultPreventedByCard).isFalse;
          check(loaded).isEmpty;
        }
      }

      // Pre-prevented click events are ignored.
      view.root.addEventListener(
        'click',
        ((web.Event event) => event.preventDefault()).toJS,
        true.toJS,
      );
      loaded.clear();
      exampleCard.dispatchEvent(
        web.MouseEvent(
          'click',
          web.MouseEventInit(bubbles: true, cancelable: true),
        ),
      );
      check(loaded).isEmpty;
    });

    test('NablaApp reveals footer install button on beforeinstallprompt and triggers prompt', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      NablaPersistence.createFile(name: 'Untitled Notebook');
      await NablaPersistence.flush();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      mount('button', 'nb-palette-btn');
      mount('button', 'nb-undo');
      mount('button', 'nb-redo');
      mount('button', 'nb-help-btn');
      mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      final main = mount('div', 'nabla-mount');

      try {
        final app = NablaApp();
        await app.ready;

        final footerInstallBtn =
            main.querySelector('.nb-empty-install-btn')!
                as web.HTMLButtonElement;
        check(footerInstallBtn.hasAttribute('hidden')).isTrue;

        var prompted = false;
        final fakeEvent = web.Event(
          'beforeinstallprompt',
          web.EventInit(cancelable: true),
        );
        fakeEvent['prompt'] = (() {
          prompted = true;
        }).toJS;
        fakeEvent['userChoice'] = Future<JSObject>.value(
          {'outcome': 'accepted'}.jsify()! as JSObject,
        ).toJS;

        web.window.dispatchEvent(fakeEvent);
        check(fakeEvent.defaultPrevented).isTrue;
        check(footerInstallBtn.hasAttribute('hidden')).isFalse;

        footerInstallBtn.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        check(prompted).isTrue;
        check(footerInstallBtn.hasAttribute('hidden')).isTrue;
        final toast = web.document.getElementById('global-copy-toast');
        check(toast?.textContent).equals('Nabla installed');

        // A follow-up appinstalled event for the same install must not re-toast.
        toast?.textContent = 'sentinel';
        web.window.dispatchEvent(web.Event('appinstalled'));
        check(toast?.textContent).equals('sentinel');

        // Dispatch another prompt and verify appinstalled hides the control
        // and notifies once (e.g. browser omnibox install).
        final secondEvent = web.Event(
          'beforeinstallprompt',
          web.EventInit(cancelable: true),
        );
        web.window.dispatchEvent(secondEvent);
        check(footerInstallBtn.hasAttribute('hidden')).isFalse;
        web.window.dispatchEvent(web.Event('appinstalled'));
        check(footerInstallBtn.hasAttribute('hidden')).isTrue;
        check(toast?.textContent).equals('Nabla installed');

        // A failing prompt() promise is caught cleanly and shows fallback help.
        final failingEvent = web.Event(
          'beforeinstallprompt',
          web.EventInit(cancelable: true),
        );
        failingEvent['prompt'] = (() => Future<JSAny?>.error(
          StateError('prompt rejected'),
        ).toJS).toJS;
        web.window.dispatchEvent(failingEvent);
        check(footerInstallBtn.hasAttribute('hidden')).isFalse;
        footerInstallBtn.click();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        check(footerInstallBtn.hasAttribute('hidden')).isTrue;
        check(toast?.textContent)
            .equals('Use your browser menu to install this app');
      } finally {
        globalContext['__nablaInstallPrompt'] = null;
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });

    test(
      'NablaApp adopts pre-captured __nablaInstallPrompt on startup',
      () async {
        await NablaPersistence.init();
        await NablaPersistence.clearAll();
        NablaPersistence.createFile(name: 'Untitled Notebook');
        await NablaPersistence.flush();

        final mounted = <web.Element>[];
        web.Element mount(String tag, String id) {
          final el = web.document.createElement(tag)..id = id;
          web.document.body!.append(el);
          mounted.add(el);
          return el;
        }

        mount('span', 'nb-busy');
        mount('button', 'nb-palette-btn');
        mount('button', 'nb-undo');
        mount('button', 'nb-redo');
        mount('button', 'nb-help-btn');
        mount('aside', 'nb-left-sidebar');
        mount('aside', 'nb-right-sidebar');
        final main = mount('div', 'nabla-mount');

        var prompted = false;
        final preCaptured = web.Event(
          'beforeinstallprompt',
          web.EventInit(cancelable: true),
        );
        preCaptured['prompt'] = (() {
          prompted = true;
        }).toJS;
        preCaptured['userChoice'] = Future<JSObject>.value(
          {'outcome': 'dismissed'}.jsify()! as JSObject,
        ).toJS;
        globalContext['__nablaInstallPrompt'] = preCaptured;

        try {
          final app = NablaApp();
          await app.ready;

          final footerInstallBtn =
              main.querySelector('.nb-empty-install-btn')!
                  as web.HTMLButtonElement;
          check(footerInstallBtn.hasAttribute('hidden')).isFalse;

          footerInstallBtn.click();
          await Future<void>.delayed(const Duration(milliseconds: 20));
          check(prompted).isTrue;
          check(footerInstallBtn.hasAttribute('hidden')).isTrue;
        } finally {
          globalContext['__nablaInstallPrompt'] = null;
          for (final el in mounted) {
            el.remove();
          }
          web.document.querySelector('.modal-backdrop')?.remove();
          web.document.querySelector('.nb-find-bar')?.remove();
          await NablaPersistence.clearAll();
        }
      },
    );

    test('initialLoading suppresses empty home until loading finishes or cells mount', () async {
      final client = EngineClient();
      final view = NotebookView(client, initialLoading: true);
      check(view.root.querySelector('.nb-loading-state')).isNotNull();
      check(view.root.querySelector('.nb-empty-state')).isNull;

      // Receiving examples while still loading must not flash the empty home.
      view.setExamples(const [
        NotebookExample(
          id: 'distributions',
          category: 'Probability & Statistics',
          title: 'Probability Distributions Explorer',
          description: 'Explore 30 distributions.',
          file: 'notebooks/distributions.md',
          presentation: true,
        ),
      ]);
      check(view.root.querySelector('.nb-loading-state')).isNotNull();
      check(view.root.querySelector('.nb-empty-state')).isNull;

      // Clearing loading on an empty document reveals the empty home.
      view.setLoading(false);
      check(view.root.querySelector('.nb-loading-state')).isNull;
      check(view.root.querySelector('.nb-empty-state')).isNotNull();
      check(view.root.querySelectorAll('.nb-empty-presentation-card').length)
          .equals(1);

      // When cells arrive during loading, they render directly without empty state.
      view.setLoading(true);
      await client.insertMarkdown('# Loaded');
      view.render();
      check(view.root.querySelector('.nb-empty-state')).isNull;
      check(view.root.querySelector('.nb-loading-state')).isNull;
      check(view.root.querySelector('.nb-cell-md')).isNotNull();
    });

    test('NablaApp shows loading state instead of empty home while opening an existing notebook', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      final doc = NotebookDocument()..insertMarkdownCell('# Direct Content');
      NablaPersistence.createFile(
        name: 'Direct Content',
        snapshot: doc.toJson(),
      );
      await NablaPersistence.flush();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      mount('button', 'nb-palette-btn');
      mount('button', 'nb-undo');
      mount('button', 'nb-redo');
      mount('button', 'nb-help-btn');
      mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      final main = mount('div', 'nabla-mount');

      try {
        final app = NablaApp();
        // Synchronously right after construction (before IndexedDB finishes),
        // the loading state is mounted and the empty home must NOT appear.
        check(main.querySelector('.nb-loading-state')).isNotNull();
        check(main.querySelector('.nb-empty-state')).isNull;

        await app.ready;
        check(main.querySelector('.nb-loading-state')).isNull;
        check(main.querySelector('.nb-empty-state')).isNull;
        check(main.querySelector('.nb-cell-md')).isNotNull();
      } finally {
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });

    test(
      'NablaApp shows loading state while reloading an existing empty notebook',
      () async {
        await NablaPersistence.init();
        await NablaPersistence.clearAll();
        NablaPersistence.createFile(name: 'Untitled Notebook');
        await NablaPersistence.flush();

        final mounted = <web.Element>[];
        web.Element mount(String tag, String id) {
          final el = web.document.createElement(tag)..id = id;
          web.document.body!.append(el);
          mounted.add(el);
          return el;
        }

        mount('span', 'nb-busy');
        mount('button', 'nb-palette-btn');
        mount('button', 'nb-undo');
        mount('button', 'nb-redo');
        mount('button', 'nb-help-btn');
        mount('aside', 'nb-left-sidebar');
        mount('aside', 'nb-right-sidebar');
        final main = mount('div', 'nabla-mount');

        try {
          final app = NablaApp();
          check(main.querySelector('.nb-loading-state')).isNotNull();
          check(main.querySelector('.nb-empty-state')).isNull;

          await app.ready;
          check(main.querySelector('.nb-loading-state')).isNull;
          check(main.querySelector('.nb-empty-state')).isNotNull();
        } finally {
          for (final el in mounted) {
            el.remove();
          }
          web.document.querySelector('.modal-backdrop')?.remove();
          web.document.querySelector('.nb-find-bar')?.remove();
          await NablaPersistence.clearAll();
        }
      },
    );

    test('loading spinner DOM node is preserved across renders and adopted in-place', () async {
      final client = EngineClient();
      final view = NotebookView(client, initialLoading: true);
      final firstLoader = view.root.querySelector('.nb-loading-state');
      check(firstLoader).isNotNull();
      view.render();
      check(
        view.root.querySelector('.nb-loading-state')!.isSameNode(firstLoader),
      ).isTrue;

      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      await NablaPersistence.flush();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      mount('button', 'nb-palette-btn');
      mount('button', 'nb-undo');
      mount('button', 'nb-redo');
      mount('button', 'nb-help-btn');
      mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      final main = mount('div', 'nabla-mount');
      final preDoc = web.document.createElement('div')
        ..className = 'nb-document';
      final preLoader = web.document.createElement('div')
        ..className = 'nb-loading-state';
      preLoader.append(
        web.document.createElement('span')..className = 'nb-loading-spinner',
      );
      preDoc.append(preLoader);
      main.append(preDoc);

      try {
        final app = NablaApp();
        check(main.querySelector('.nb-document')!.isSameNode(preDoc)).isTrue;
        check(main.querySelector('.nb-loading-state')!.isSameNode(preLoader))
            .isTrue;

        await app.ready;
        check(main.querySelector('.nb-loading-state')).isNull;
        check(main.querySelector('.nb-empty-state')).isNotNull();
      } finally {
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });

    test('title changes stay synchronized between Files, Settings, and Undo/Redo', () async {
      await NablaPersistence.init();
      await NablaPersistence.clearAll();
      final firstDoc = NotebookDocument()
        ..frontmatter = const NotebookFrontmatter(title: 'First Notebook');
      final first = NablaPersistence.createFile(snapshot: firstDoc.toJson());
      final secondDoc = NotebookDocument()
        ..frontmatter = const NotebookFrontmatter(title: 'Second Notebook');
      final second = NablaPersistence.createFile(snapshot: secondDoc.toJson());
      NablaPersistence.setActiveFileId(first.id);
      await NablaPersistence.flush();

      final mounted = <web.Element>[];
      web.Element mount(String tag, String id) {
        final el = web.document.createElement(tag)..id = id;
        web.document.body!.append(el);
        mounted.add(el);
        return el;
      }

      mount('span', 'nb-busy');
      mount('button', 'nb-palette-btn');
      final undoBtn = mount('button', 'nb-undo') as web.HTMLButtonElement;
      final redoBtn = mount('button', 'nb-redo') as web.HTMLButtonElement;
      mount('button', 'nb-help-btn');
      final left = mount('aside', 'nb-left-sidebar');
      mount('aside', 'nb-right-sidebar');
      mount('div', 'nabla-mount');

      final originalTitle = web.document.title;
      try {
        final app = NablaApp();
        await app.ready;

        void openLeftTab(int idx) {
          (left.querySelectorAll('[role="tab"]').item(idx)!
                  as web.HTMLButtonElement)
              .click();
        }

        List<String?> fileNames() {
          final nodes = left.querySelectorAll('.nb-file-name');
          return [
            for (var i = 0; i < nodes.length; i++) nodes.item(i)?.textContent,
          ];
        }

        Future<void> flushTurns() async {
          await Future<void>.delayed(Duration.zero);
          await Future<void>.delayed(Duration.zero);
        }

        web.HTMLInputElement settingsTitleInput() =>
            left.querySelector('input[id^="nb-meta-title-"]')!
                as web.HTMLInputElement;

        // 1. Rename active file in Files tab -> Settings input & document.title update.
        openLeftTab(0);
        final rows = left.querySelectorAll('.nb-file-row');
        final activeRow = left.querySelector('.nb-file-row.active')!;
        (activeRow.querySelector('button[aria-label="Rename notebook"]')!
                as web.HTMLButtonElement)
            .click();
        final renameInput =
            left.querySelector('.nb-rename-input')! as web.HTMLInputElement;
        renameInput.value = 'Renamed From Files';
        renameInput.dispatchEvent(
          web.KeyboardEvent('keydown', web.KeyboardEventInit(key: 'Enter')),
        );
        renameInput.dispatchEvent(web.FocusEvent('blur'));
        await flushTurns();

        check(fileNames()).contains('Renamed From Files');
        check(web.document.title).equals('Renamed From Files');
        openLeftTab(2);
        check(settingsTitleInput().value).equals('Renamed From Files');

        // 2. Rename in Settings tab -> Files tab & document.title update.
        final titleInput = settingsTitleInput();
        titleInput.value = 'Renamed From Settings';
        titleInput.dispatchEvent(web.Event('change'));
        await flushTurns();

        check(web.document.title).equals('Renamed From Settings');
        openLeftTab(0);
        check(fileNames()).contains('Renamed From Settings');

        // 3. Undo / Redo keeps Files and Settings synchronized.
        undoBtn.click();
        await flushTurns();
        check(fileNames()).contains('Renamed From Files');
        openLeftTab(2);
        check(settingsTitleInput().value).equals('Renamed From Files');

        redoBtn.click();
        await flushTurns();
        check(settingsTitleInput().value).equals('Renamed From Settings');
        openLeftTab(0);
        check(fileNames()).contains('Renamed From Settings');

        // 4. Clearing title in Settings falls back to default name in Files.
        openLeftTab(2);
        final clearInput = settingsTitleInput();
        clearInput.value = '   ';
        clearInput.dispatchEvent(web.Event('change'));
        await flushTurns();

        openLeftTab(0);
        check(fileNames()).contains(NablaPersistence.defaultNotebookName);
        check(web.document.title).equals(NablaPersistence.defaultNotebookName);

        // 5. Renaming an inactive file updates its snapshot so opening it shows
        // the new title in Settings.
        check(rows.length).equals(2);
        final inactiveRow = left.querySelector('.nb-file-row:not(.active)')!;
        (inactiveRow.querySelector('button[aria-label="Rename notebook"]')!
                as web.HTMLButtonElement)
            .click();
        final inactiveInput =
            left.querySelector('.nb-rename-input')! as web.HTMLInputElement;
        inactiveInput.value = 'Inactive Renamed';
        inactiveInput.dispatchEvent(
          web.KeyboardEvent('keydown', web.KeyboardEventInit(key: 'Enter')),
        );
        await flushTurns();

        check(NablaPersistence.findFile(second.id)?.name)
            .equals('Inactive Renamed');
        (left.querySelector('.nb-file-row:not(.active)')! as web.HTMLDivElement)
            .click();
        await flushTurns();

        openLeftTab(2);
        check(settingsTitleInput().value).equals('Inactive Renamed');
        check(web.document.title).equals('Inactive Renamed');
      } finally {
        web.document.title = originalTitle;
        for (final el in mounted) {
          el.remove();
        }
        web.document.querySelector('.modal-backdrop')?.remove();
        web.document.querySelector('.nb-find-bar')?.remove();
        await NablaPersistence.clearAll();
      }
    });
  });

  group('Analytics tracking', () {
    late JSAny? originalGtag;
    late List<
      ({String command, String eventName, Map<Object?, Object?> params})
    >
    events;

    setUp(() {
      originalGtag = globalContext['gtag'];
      events = [];
      globalContext['gtag'] =
          ((JSString command, JSString eventName, JSAny? params) {
            events.add((
              command: command.toDart,
              eventName: eventName.toDart,
              params: params.dartify() as Map<Object?, Object?>,
            ));
          }).toJS;
    });

    tearDown(() {
      globalContext['gtag'] = originalGtag;
    });

    test(
      'sidebars emit no events on construction and track user tab clicks',
      () {
        final client = EngineClient();
        final left = LeftSidebar(
          client: client,
          getActiveFileId: () => null,
          getFocusedUid: () => null,
          onNewFile: () {},
          onOpenFile: (_) {},
          onRenameFile: (_, _) {},
          onDeleteFile: (_) {},
          onImportFile: (_, _) {},
          onExportMarkdown: () {},
          onCopyShareUrl: () {},
          onSelectCell: (_) {},
          onDeleteCell: (_) {},
          onInsertMathCell: () {},
          onInsertTextCell: () {},
          onTerminalAction: () {},
        );
        final right = RightSidebar(
          registry: registry,
          environment: Environment(),
          onInsertMathExample: (_) {},
          onInsertTextExample: (_) {},
          onMobileExampleInserted: () {},
        );
        check(events).isEmpty;

        (left.root.querySelectorAll('[role="tab"]').item(1)!
                as web.HTMLButtonElement)
            .click();
        (right.root.querySelectorAll('[role="tab"]').item(2)!
                as web.HTMLButtonElement)
            .click();

        check(events.map((e) => e.params)).deepEquals([
          {
            'content_type': 'button',
            'content_id': 'left_tab_structure',
            'content_group': 'view',
          },
          {
            'content_type': 'button',
            'content_id': 'right_tab_text',
            'content_group': 'reference',
          },
        ]);
      },
    );

    test('CommandPalette tracks filter clicks and action runs', () {
      final palette = CommandPalette(
        registry: registry,
        actions: [
          PaletteAction(
            id: 'test_palette_action',
            label: 'Test Action',
            description: 'Verifies analytics',
            category: 'Test',
            onRun: () {},
          ),
        ],
        onInsert: (_) {},
      );
      web.document.body!.append(palette.backdrop);
      try {
        palette.open();
        check(events).isEmpty;

        (palette.backdrop
                    .querySelectorAll('.nb-palette-filters button')
                    .item(1)!
                as web.HTMLButtonElement)
            .click();
        (palette.backdrop.querySelector('.nb-palette-item')!
                as web.HTMLButtonElement)
            .click();

        check(events.map((e) => e.params)).deepEquals([
          {
            'content_type': 'button',
            'content_id': 'palette_filter_actions',
            'content_group': 'palette',
          },
          {
            'content_type': 'menu',
            'content_id': 'test_palette_action',
            'content_group': 'palette',
          },
        ]);
      } finally {
        palette.backdrop.remove();
      }
    });

    test('ActionChips tracks chip clicks with command id', () {
      final row = ActionChips.build(
        'r[1]',
        ExprValue(Expr.parse('x^2 - 1')),
        registry,
        (_) {},
      );
      final chip =
          row.querySelector('button.nb-chip')! as web.HTMLButtonElement;
      chip.dispatchEvent(web.MouseEvent('mousedown'));
      check(events).length.equals(1);
      check(events.single.params['content_type']).equals('button');
      check(events.single.params['content_group']).equals('chips');
      check(events.single.params['content_id'] as String).startsWith('chip_');
    });

    test('ControlView slider ignores input and tracks change and reset', () {
      final view = ControlView(
        const SliderValue(
          key: 'a',
          min: 0,
          max: 10,
          step: 1,
          defaultValue: 2,
          value: 5,
        ),
        digits: 6,
        onChanged: (_, _, {required recordUndo}) {},
      );
      try {
        final range =
            view.root.querySelector('input[type="range"]')!
                as web.HTMLInputElement;
        range.value = '7';
        range.dispatchEvent(web.Event('input'));
        check(events).isEmpty;

        range.dispatchEvent(web.Event('change'));
        (view.root.querySelector('.nb-ctrl-reset')! as web.HTMLButtonElement)
            .click();

        check(events.map((e) => e.params)).deepEquals([
          {
            'content_type': 'slider',
            'content_id': 'control_slider',
            'content_group': 'controls',
          },
          {
            'content_type': 'button',
            'content_id': 'reset_control',
            'content_group': 'controls',
          },
        ]);
      } finally {
        view.dispose();
      }
    });

    test('FindBar tracks navigation and replace button clicks', () {
      final cell = MathCell(uid: 'c1', id: 1, source: 'alpha alpha');
      final bar = FindBar(
        getCells: () => [cell],
        onHighlightMatches: ({
          required query,
          required matchedUids,
          required activeUid,
        }) {},
        onReplaceCell: (_, _) async {},
      );
      bar.open();
      (bar.root.querySelector('.nb-find-input')! as web.HTMLInputElement)
        ..value = 'alpha'
        ..dispatchEvent(web.Event('input'));
      (bar.root.querySelector('button[aria-label="Next match"]')!
              as web.HTMLButtonElement)
          .click();
      final buttons = bar.root.querySelectorAll('.nb-tool-btn');
      (buttons.item(0)! as web.HTMLButtonElement).click();

      check(events.map((e) => e.params)).deepEquals([
        {
          'content_type': 'button',
          'content_id': 'find_next',
          'content_group': 'edit',
        },
        {
          'content_type': 'button',
          'content_id': 'replace_current',
          'content_group': 'edit',
        },
      ]);
    });

    test('GraphWidget tracks legend toggles and context menu commands', () {
      final widget = GraphWidget.view2d(
        const Scene2D(
          datasets: [
            Function2DDataset(
              id: 'f1',
              label: 'x',
              xs: [0.0, 1.0],
              ys: [0.0, 1.0],
              color: '#3b82f6',
            ),
          ],
        ),
        height: 240,
      );
      web.document.body!.append(widget.element);
      try {
        (widget.element.querySelector('.graph-legend-item')!
                as web.HTMLButtonElement)
            .click();
        final menuItems = widget.element.querySelectorAll(
          '.graph-context-menu .dropdown-menu-item',
        );
        (menuItems.item(0)! as web.HTMLButtonElement).click();
        (menuItems.item(2)! as web.HTMLButtonElement).click();

        check(events.map((e) => e.params)).deepEquals([
          {
            'content_type': 'button',
            'content_id': 'toggle_legend_series',
            'content_group': 'plot',
          },
          {
            'content_type': 'menu',
            'content_id': 'zoom_in',
            'content_group': 'plot',
          },
          {
            'content_type': 'menu',
            'content_id': 'reset_view',
            'content_group': 'plot',
          },
        ]);
      } finally {
        widget.dispose();
        widget.element.remove();
      }
    });

    test(
      'hides empty StringValue output in MathCellView and toggles cleanly',
      () {
        final env = Environment();
        final cell = MathCell(
          uid: 'm-empty-str',
          id: 1,
          source: "if(false, 1, '')",
          hideCode: true,
          value: const StringValue(''),
        );
        final view = buildMathView(cell, env);
        web.document.body!.append(view.root);
        try {
          check(view.root.classList.contains('nb-no-output')).isTrue;
          final outSlot =
              view.root.querySelector('.nb-math-output')! as web.HTMLElement;
          check(outSlot.style.display).equals('none');

          cell.value = const StringValue('visible');
          view.update(cell, env);
          check(view.root.classList.contains('nb-no-output')).isFalse;
          check(outSlot.style.display).equals('block');

          cell.value = const StringValue('');
          view.update(cell, env);
          check(view.root.classList.contains('nb-no-output')).isTrue;
          check(outSlot.style.display).equals('none');
        } finally {
          view.dispose();
          view.root.remove();
        }
      },
    );

    test('single-click on a resting math cell places the caret at the clicked offset', () async {
      final client = EngineClient();
      await client.evaluateCell('sin(x^2 + 1)');
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        view.render();
        final pre =
            view.root.querySelector('.nb-math-code-rest')!
                as web.HTMLPreElement;
        // Target the middle of the rendered expression ('x^2' token).
        final spans = pre.querySelectorAll('span');
        check(spans.length).isGreaterThan(0);
        web.Element target = pre;
        for (var i = 0; i < spans.length; i++) {
          final el = spans.item(i)! as web.Element;
          if ((el.textContent ?? '').contains('x')) {
            target = el;
            break;
          }
        }
        final rect = target.getBoundingClientRect();
        final cx = rect.left + rect.width * 0.5;
        final cy = rect.top + rect.height * 0.5;
        pre.dispatchEvent(
          web.MouseEvent(
            'mousedown',
            web.MouseEventInit(
              bubbles: true,
              cancelable: true,
              button: 0,
              clientX: cx.round(),
              clientY: cy.round(),
            ),
          ),
        );
        final textarea = view.root.querySelector(
          '.nb-cell-math textarea',
        ) as web.HTMLTextAreaElement?;
        check(textarea).isNotNull();
        check(web.document.activeElement).equals(textarea);
        check(textarea!.selectionStart).equals(textarea.selectionEnd);
        check(textarea.selectionStart).isGreaterThan(0);
        check(textarea.selectionStart).isLessThan(textarea.value.length);
      } finally {
        view.root.remove();
      }
    });

    test(
      'blurring an edited math cell evaluates and exits edit mode',
      () async {
        final client = EngineClient();
        final uid = (await client.evaluateCell('2 + 3'))!;
        final view = NotebookView(client);
        web.document.body!.append(view.root);
        try {
          view
            ..render()
            ..focusCell(uid);
          final cellEl = view.root.querySelector('[data-uid="$uid"]')!;
          final textarea =
              cellEl.querySelector('textarea')! as web.HTMLTextAreaElement;
          textarea
            ..value = '10 + 5'
            ..dispatchEvent(web.Event('input'))
            ..blur();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          check(view.focusedUid).isNull;
          check(cellEl.classList.contains('focused')).isFalse;
          check(cellEl.querySelector('textarea')).isNull;
          check(cellEl.querySelector('.nb-math-code-rest')?.textContent)
              .equals('10 + 5');
          check((client.document.cellByUid(uid)! as MathCell).value?.toString())
              .equals('15');
        } finally {
          view.root.remove();
        }
      },
    );

    test('blurring an unedited math cell exits edit mode cleanly', () async {
      final client = EngineClient();
      final uid = (await client.evaluateCell('2 + 3'))!;
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        view
          ..render()
          ..focusCell(uid);
        final cellEl = view.root.querySelector('[data-uid="$uid"]')!;
        final textarea =
            cellEl.querySelector('textarea')! as web.HTMLTextAreaElement;
        textarea.blur();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        check(view.focusedUid).isNull;
        check(cellEl.classList.contains('focused')).isFalse;
        check(cellEl.querySelector('textarea')).isNull;
        check((client.document.cellByUid(uid)! as MathCell).value?.toString())
            .equals('5');
      } finally {
        view.root.remove();
      }
    });

    test(
      'blurring an edited markdown cell commits and exits edit mode',
      () async {
        final client = EngineClient();
        final uid = await client.insertMarkdown('Initial text');
        final view = NotebookView(client);
        web.document.body!.append(view.root);
        try {
          view
            ..render()
            ..focusCell(uid);
          final cellEl = view.root.querySelector('[data-uid="$uid"]')!;
          final textarea =
              cellEl.querySelector('textarea')! as web.HTMLTextAreaElement;
          textarea
            ..value = '# Updated Heading'
            ..dispatchEvent(web.Event('input'))
            ..blur();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          check(view.focusedUid).isNull;
          check(cellEl.classList.contains('focused')).isFalse;
          check(cellEl.querySelector('textarea')).isNull;
          check(cellEl.querySelector('.nb-md-prose')?.textContent)
              .equals('Updated Heading');
        } finally {
          view.root.remove();
        }
      },
    );
  });

  group('Renderer3D translucent blending', () {
    test('preserves linear Porter-Duff alpha so translucent 3D planes stay visible in light mode', () {
      final host = web.HTMLDivElement()
        ..style.width = '240px'
        ..style.height = '240px'
        ..style.position = 'relative';
      web.document.body!.append(host);
      final plane = buildClippedPlaneMesh3D(
        id: 'p1',
        label: 'Plane z = 0',
        a: 0,
        b: 0,
        c: 1,
        d: 0,
        bounds: const Bounds3D(
          xMin: -2,
          xMax: 2,
          yMin: -2,
          yMax: 2,
          zMin: -2,
          zMax: 2,
        ),
        color: '#3b82f6',
        opacity: 0.30,
        wireframe: true,
      );
      final renderer = Renderer3D(host, theme: GraphTheme.light);
      try {
        renderer.setScene(
          Scene3D(
            datasets: [plane],
            xAxis: const AxisConfig(label: 'x', min: -2, max: 2),
            yAxis: const AxisConfig(label: 'y', min: -2, max: 2),
            zAxis: const AxisConfig(label: 'z', min: -2, max: 2),
            equalAspect: true,
          ),
        );
        renderer.render();
        final gl = renderer.gl;
        if (gl == null) return;

        final w = renderer.glCanvas.width;
        final h = renderer.glCanvas.height;
        final pixels = Uint8List(w * h * 4);
        gl.readPixels(
          0,
          0,
          w,
          h,
          web.WebGLRenderingContext.RGBA,
          web.WebGLRenderingContext.UNSIGNED_BYTE,
          pixels.toJS,
        );

        // Sample the center pixel (plane passes through origin (0, 0, 0)).
        final idx = ((h ~/ 2) * w + (w ~/ 2)) * 4;
        final rPm = pixels[idx];
        final gPm = pixels[idx + 1];
        final bPm = pixels[idx + 2];
        final aFb = pixels[idx + 3];

        // With blendFuncSeparate(SRC_ALPHA, 1-SRC_ALPHA, ONE, 1-SRC_ALPHA),
        // framebuffer alpha matches ~0.30 * 255 (~76), NOT 0.30^2 * 255 (~23).
        check(aFb).isGreaterOrEqual(60);
        check(aFb).isLessOrEqual(95);

        // Premultiplied compositing over white light-mode background:
        // screen = rgb_pm + (1 - a) * 255 must be visibly darker than white.
        final screenR = (rPm + ((255 - aFb) * 255) / 255).clamp(0, 255);
        final screenG = (gPm + ((255 - aFb) * 255) / 255).clamp(0, 255);
        final screenB = (bPm + ((255 - aFb) * 255) / 255).clamp(0, 255);
        check(screenR).isLessThan(225);
        check(screenG).isLessThan(235);
        check(screenB).isGreaterThan(screenR);

        // Switching themes updates wireframe rendering cleanly.
        renderer.setTheme(GraphTheme.dark);
        renderer.setTheme(GraphTheme.light);
      } finally {
        renderer.dispose();
        host.remove();
      }
    });
  });
}

final class _FakeTimer implements Timer {
  new(this.duration, this._callback);

  final Duration duration;
  final void Function() _callback;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => _active ? 0 : 1;

  @override
  void cancel() {
    _active = false;
  }

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }
}
