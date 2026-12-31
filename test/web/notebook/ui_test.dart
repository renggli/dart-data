@TestOn('browser')
library;

import 'package:checks/checks.dart';
import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';
import 'package:web/web.dart' as web;

import '../../../web/notebook/src/engine/commands.dart';
import '../../../web/notebook/src/model/environment.dart';
import '../../../web/notebook/src/model/help_docs.dart';
import '../../../web/notebook/src/model/notebook.dart';
import '../../../web/notebook/src/model/value.dart';
import '../../../web/notebook/src/ui/app.dart';
import '../../../web/notebook/src/ui/control_view.dart';
import '../../../web/notebook/src/ui/find_bar.dart';
import '../../../web/notebook/src/ui/help.dart';
import '../../../web/notebook/src/ui/left_sidebar.dart';
import '../../../web/notebook/src/ui/markdown_cell_view.dart';
import '../../../web/notebook/src/ui/math_cell_view.dart';
import '../../../web/notebook/src/ui/notebook_view.dart';
import '../../../web/notebook/src/ui/palette.dart';
import '../../../web/notebook/src/ui/persistence.dart';
import '../../../web/notebook/src/ui/plot_view.dart';
import '../../../web/notebook/src/ui/shortcuts.dart';
import '../../../web/notebook/src/ui/ui_helpers.dart';
import '../../../web/notebook/src/worker/engine_client.dart';

void main() {
  final registry = CommandRegistry();

  MathCellView buildMathView(MathCell cell, Environment env) => MathCellView(
    cell: cell,
    env: env,
    registry: registry,
    isFocused: false,
    onFocus: () {},
    onRun: (_, {required advance, required approx}) {},
    onControlChanged: (_, _, {required recordUndo}) {},
    onInsertFollowUp: (_) {},
    onInsertMathBelow: () {},
    onInsertTextBelow: () {},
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

    test('renders PlotView for function2d, scatter2d, and histogram2d', () {
      final plots = [
        PlotValue(
          expressions: [Expr.parse('sin(x)')],
          variable: 'x',
          minX: -3.14,
          maxX: 3.14,
          showGrid: false,
        ),
        const PlotValue(
          expressions: [],
          variable: 'x',
          minX: 1,
          maxX: 3,
          minY: 2,
          maxY: 6,
          plotKind: PlotKind.scatter2d,
          xs: [1, 2, 3],
          ys: [2, 4, 6],
        ),
        const PlotValue(
          expressions: [],
          variable: 'x',
          minX: 1,
          maxX: 5,
          plotKind: PlotKind.histogram2d,
          xs: [1, 2, 2, 3, 4, 5],
          bins: 4,
        ),
        const PlotValue(
          expressions: [],
          variable: 'x',
          minX: 1,
          maxX: 100,
          minY: 1,
          maxY: 10000,
          plotKind: PlotKind.scatter2d,
          xs: [1, 10, 100],
          ys: [1, 100, 10000],
          logX: true,
          logY: true,
        ),
      ];

      for (final p in plots) {
        final pv = PlotView(p);
        web.document.body?.append(pv.root);
        check(pv.root.querySelector('.graph-root')).isNotNull();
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
        onInsertMathBelow: () {},
        onInsertTextBelow: () {},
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
        onInsertMathBelow: () {},
        onInsertTextBelow: () {},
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
        await client.evalCell('2 + 3');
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

  group('NotebookPersistence', () {
    test('creates, saves, renames, reloads from IndexedDB, deletes, and builds compact share URLs', () async {
      await NotebookPersistence.init();
      await NotebookPersistence.clearAll();
      final entry = NotebookPersistence.createFile(name: 'Demo');
      final doc = NotebookDocument()..insertMathCell('2 + 3');
      NotebookPersistence.saveFile(entry.id, doc);

      NotebookPersistence.renameFile(entry.id, 'Renamed');
      check(NotebookPersistence.findFile(entry.id)?.name).equals('Renamed');

      final shareUrl = NotebookPersistence.buildShareUrl(doc);
      check(shareUrl).contains('#nb=');
      check(Uri.decodeComponent(shareUrl.split('#nb=').last))
          .equals('```math\n2 + 3\n```');

      await NotebookPersistence.flush();
      await NotebookPersistence.init();
      final reloaded = NotebookPersistence.findFile(entry.id);
      check(reloaded).isNotNull();
      check(reloaded!.name).equals('Renamed');
      check(reloaded.cellCount).equals(1);
      check(NotebookPersistence.activeFileId()).equals(entry.id);

      NotebookPersistence.deleteFile(entry.id);
      await NotebookPersistence.flush();
      check(NotebookPersistence.findFile(entry.id)).isNull;
      await NotebookPersistence.clearAll();
    });

    test('parseOpenNotebookPath allows only safe relative .md paths', () {
      check(
        NotebookPersistence.parseOpenNotebookPath(
          '?open=apps/distributions.md',
        ),
      ).equals('apps/distributions.md');
      check(
        NotebookPersistence.parseOpenNotebookPath(
          'open=apps/expressions.md&foo=1',
        ),
      ).equals('apps/expressions.md');
      check(
        NotebookPersistence.parseOpenNotebookPath('?open=standalone_demo-1.md'),
      ).equals('standalone_demo-1.md');

      for (final bad in [
        '',
        '?',
        '?other=apps/distributions.md',
        '?open=',
        '?open=../secret.md',
        '?open=apps/../secret.md',
        '?open=/abs/path.md',
        '?open=https://evil.example/a.md',
        r'?open=apps\distributions.md',
        '?open=apps/distributions.txt',
        '?open=apps/distributions.md%3Fx=1',
        '?open=apps/dir%20name.md',
      ]) {
        check(
          NotebookPersistence.parseOpenNotebookPath(bad),
          because: 'Expected null for $bad',
        ).isNull;
      }
    });

    test('extractNotebookTitle ignores fenced blocks and falls back', () {
      check(
        NotebookPersistence.extractNotebookTitle(
          '```math\n# comment\n```\n\n# Real Title\n\nBody',
          fallback: 'Fallback',
        ),
      ).equals('Real Title');
      check(
        NotebookPersistence.extractNotebookTitle(
          '## Only H2\n\nBody',
          fallback: 'Fallback',
        ),
      ).equals('Fallback');
      check(
        NotebookPersistence.extractNotebookTitle(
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
          bar.refreshMatches(navigate: true);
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
      final uid1 = await client.evalCell('1 + 1');
      final uid2 = await client.evalCell('2 + 2');
      final uid3 = await client.evalCell('3 + 3');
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

  group('NotebookPersistence UI metadata', () {
    test('persists rightSidebarOpen preference in IndexedDB', () async {
      await NotebookPersistence.init();
      await NotebookPersistence.clearAll();
      check(NotebookPersistence.rightSidebarOpen()).isFalse;

      NotebookPersistence.setRightSidebarOpen(true);
      await NotebookPersistence.flush();

      await NotebookPersistence.init();
      check(NotebookPersistence.rightSidebarOpen()).isTrue;

      NotebookPersistence.setRightSidebarOpen(false);
      await NotebookPersistence.flush();
      await NotebookPersistence.init();
      check(NotebookPersistence.rightSidebarOpen()).isFalse;
      await NotebookPersistence.clearAll();
    });
  });

  group('NotebookApp', () {
    test(
      'initializes without late-initialization errors and mounts UI',
      () async {
        await NotebookPersistence.init();
        await NotebookPersistence.clearAll();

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
        final main = mount('div', 'notebook-mount');

        try {
          final app = NotebookApp();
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
          await NotebookPersistence.clearAll();
        }
      },
    );

    test('orders reference tabs Guide, Math, Text and renders icons on empty-state buttons', () {
      final sidebar = RightSidebar(
        registry: registry,
        env: Environment(),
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
        final mathUid = await client.evalCell('1 + 1');
        view.render();
        await client.evalCell('2 + 3', uid: mathUid);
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

    test('CommandPalette opens, filters by category and query, runs action, and closes', () {
      var ranAction = false;
      String? insertedSnippet;
      final palette = CommandPalette(
        registry: registry,
        env: Environment(),
        actions: [
          PaletteAction(
            id: 'custom',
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
          check(tabs.length).equals(4);
          for (var i = 0; i < tabs.length; i++) {
            final tab = tabs.item(i)! as web.HTMLButtonElement;
            final panelId = tab.getAttribute('aria-controls');
            check(panelId).isNotNull().isNotEmpty;
            final panel = sidebar.root.querySelector('#$panelId');
            check(panel).isNotNull();
            check(panel!.getAttribute('aria-labelledby')).equals(tab.id);
          }

          // Catalog tab becomes visible when catalog items exist
          client.document.catalog.add(
            const NotebookCatalogItem(
              title: 'Sine Wave',
              group: 'Trig',
              formula: 'sin(x)',
              controls: {'x': 1},
            ),
          );
          sidebar
            ..render()
            ..setTab(LeftSidebarTab.catalog);
          check(sidebar.activeTab).equals(LeftSidebarTab.catalog);
          check(sidebar.root.querySelector('.nb-catalog-title')?.textContent)
              .equals('Sine Wave');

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
          final settingsTab = tabs.item(3)! as web.HTMLButtonElement;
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
        env: Environment(),
        onInsertMathExample: (ex) => insertedMath = ex,
        onInsertTextExample: (ex) => insertedText = ex,
        onMobileExampleInserted: () {},
      );
      web.document.body!.append(sidebar.root);
      try {
        final tabs = sidebar.root.querySelectorAll('[role="tab"]');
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
      );

      final sidebar = RightSidebar(
        registry: registry,
        env: Environment(),
        catalog: catalog,
        onInsertMathExample: (ex) => insertedMath = ex,
        onInsertTextExample: (_) {},
        onMobileExampleInserted: () {},
      );
      web.document.body!.append(sidebar.root);
      try {
        // Guide pane hosts Notebook syntax, grouped shortcuts, and capabilities.
        final guidePane = sidebar.root.querySelector('.nb-guide-pane')!;
        final syntaxCard = guidePane.querySelector('.nb-help-syntax-card');
        check(syntaxCard).isNotNull();
        check(syntaxCard!.querySelector('.nb-guide-card-title')?.textContent)
            .equals('Notebook syntax');
        check(syntaxCard.textContent ?? '').contains('a := expr');
        check(guidePane.querySelectorAll('.nb-shortcut-group').length)
            .equals(3);
        check(guidePane.querySelectorAll('.nb-guide-cap-item').length)
            .isGreaterThan(0);

        // Math pane no longer renders Notebook Syntax.
        sidebar.setTab(RightSidebarTab.math);
        check(sidebar.root.querySelectorAll('.nb-help-syntax-card').length)
            .equals(1); // Only the one inside the hidden Guide pane.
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

  group('NotebookShortcuts', () {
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

      NotebookShortcuts.attach(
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

  group('Dynamic ControlView and Catalog sidebar', () {
    test('reconciles dynamic slider bounds, segmented/grouped select, and button in place', () {
      String? lastKey;
      Object? lastVal;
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
          ButtonValue(
            key: 'seed',
            defaultValue: 1,
            value: 1,
            step: 1,
            label: 'Resample',
          ),
        ]),
        digits: 6,
        onChanged: (k, v, {required recordUndo}) {
          lastKey = k;
          lastVal = v;
        },
      );

      final rangeBefore =
          view.root.querySelector('input[type="range"]')!
              as web.HTMLInputElement;
      check(rangeBefore.min).equals('0');
      check(rangeBefore.max).equals('10');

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
          ButtonValue(
            key: 'seed',
            defaultValue: 1,
            value: 2,
            step: 1,
            label: 'Resample',
          ),
        ]),
        digits: 6,
      );
      check(updated).isTrue;
      final rangeAfter =
          view.root.querySelector('input[type="range"]')!
              as web.HTMLInputElement;
      check(identical(rangeBefore, rangeAfter)).isTrue;
      check(rangeAfter.min).equals('-5');
      check(rangeAfter.max).equals('5');
      check(view.root.querySelector('.nb-ctrl-label')!.textContent)
          .equals('mu');

      // Button click increments counter by step
      final btn =
          view.root.querySelector('.nb-ctrl-action-btn')!
              as web.HTMLButtonElement;
      btn.click();
      check(lastKey).equals('seed');
      check(lastVal).equals(3);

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
    });

    test('NotebookView mounts layout directives, switches tabs in-place, pins cells, and protects prose in App View', () async {
      final client = EngineClient();
      await client.importMarkdown('''
---
title: Layout Test
mode: app
width: wide
---

```math hide pin
a := slider(0..5, default: 2)
```

:::tabs

:::tab First
:::grid 2
:::card Alpha
Value is {{a}}.
:::
:::card Beta
:::details More
```math
a^2
```
:::
:::
:::
:::

:::tab Second
Second tab body.
:::

:::
''');
      final view = NotebookView(client);
      web.document.body!.append(view.root);
      try {
        check(
          NotebookPersistence.extractNotebookTitle(
            '---\ntitle: Frontmatter Title\n---\n# Heading',
            fallback: 'Fallback',
          ),
        ).equals('Frontmatter Title');

        // Pinned math cell gets nb-cell-pinned class
        final pinned = view.root.querySelector('.nb-cell-pinned');
        check(pinned).isNotNull();

        // Layout directives render grid, cards, details, and tabs
        check(view.root.querySelectorAll('.nb-layout-grid').length).equals(1);
        check(view.root.querySelectorAll('.nb-layout-card').length).equals(2);
        check(view.root.querySelectorAll('.nb-layout-details').length)
            .equals(1);
        final tabBtns = view.root.querySelectorAll('.nb-layout-tab-btn');
        final tabPanels = view.root.querySelectorAll('.nb-layout-tab-panel');
        check(tabBtns.length).equals(2);
        check(tabPanels.length).equals(2);
        check(
          (tabPanels.item(0)! as web.HTMLElement).classList.contains(
            'nb-layout-tab-hidden',
          ),
        ).isFalse;
        check(
          (tabPanels.item(1)! as web.HTMLElement).classList.contains(
            'nb-layout-tab-hidden',
          ),
        ).isTrue;

        // Clicking second tab reveals second panel and hides first
        (tabBtns.item(1)! as web.HTMLButtonElement).click();
        check(
          (tabPanels.item(0)! as web.HTMLElement).classList.contains(
            'nb-layout-tab-hidden',
          ),
        ).isTrue;
        check(
          (tabPanels.item(1)! as web.HTMLElement).classList.contains(
            'nb-layout-tab-hidden',
          ),
        ).isFalse;

        // Updating a control preserves layout DOM & active tab in-place
        final tabsElBefore = view.root.querySelector('.nb-layout-tabs');
        await client.updateControls([
          (uid: client.document.cells.first.uid, key: 'a', value: 4),
        ]);
        view.render();
        check(
          identical(tabsElBefore, view.root.querySelector('.nb-layout-tabs')),
        ).isTrue;
        check(
          (tabPanels.item(1)! as web.HTMLElement).classList.contains(
            'nb-layout-tab-hidden',
          ),
        ).isFalse;

        // In App View, clicking Markdown prose does NOT open raw editor
        web.document.body!.classList.add('nb-app-mode');
        try {
          final prose =
              view.root.querySelector('.nb-md-prose')! as web.HTMLElement;
          prose.click();
          check(view.focusedUid).isNull;
        } finally {
          web.document.body!.classList.remove('nb-app-mode');
        }
      } finally {
        view.root.remove();
      }
    });

    test(
      'PlotView updates dynamic title in-place without rebuilding widget',
      () {
        final p1 = PlotValue(
          expressions: [Expr.parse('sin(x)')],
          variable: 'x',
          minX: -3.0,
          maxX: 3.0,
          title: 'Initial Title',
        );
        final pv = PlotView(p1);
        web.document.body!.append(pv.root);
        try {
          final canvasBefore = pv.root.querySelector('canvas');
          final p2 = PlotValue(
            expressions: [Expr.parse('cos(x)')],
            variable: 'x',
            minX: -3.0,
            maxX: 3.0,
            title: 'Updated Title',
          );
          check(pv.update(p2)).isTrue;
          check(pv.root.querySelector('.nb-plot-title')?.textContent)
              .equals('Updated Title');
          check(identical(canvasBefore, pv.root.querySelector('canvas')))
              .isTrue;

          // Removing title deletes the header without rebuilding
          final p3 = PlotValue(
            expressions: [Expr.parse('cos(x)')],
            variable: 'x',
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

    test('extractNotebookTitle ignores indented catalog titles and ControlView resets slider to null', () {
      check(
        NotebookPersistence.extractNotebookTitle(
          '---\ncatalog:\n  - group: Continuous\n    title: Normal\n---\n\n# Real Heading\n',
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
  });
}
