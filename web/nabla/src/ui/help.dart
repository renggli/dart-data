import 'dart:async';
import 'dart:js_interop';

import 'package:data/symbolic.dart';
import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../../../shared/html.dart';
import '../engine/commands.dart';
import '../model/environment.dart';
import '../model/help_docs.dart';
import 'highlighter.dart';
import 'icons.dart';
import 'ui_helpers.dart';

/// Active tab of [RightSidebar].
enum RightSidebarTab { guide, math, text }

/// Docked right reference sidebar with three tabs (`Guide` overview & keyboard
/// shortcuts, `Math` searchable reference with category chips and expandable
/// `<details>`/`<summary>` cards, and `Text` Markdown/Links/MathML guide).
///
/// Rich documentation is loaded externally from `help/*.json` into a
/// [HelpCatalog] so detailed parameter specs and examples do not bloat the
/// compiled application bundle. Before external docs arrive (or offline), the
/// sidebar falls back gracefully to lightweight metadata from [CommandRegistry]
/// and [ExprSyntax.standardFunctions].
final class RightSidebar {
  new({
    required this.registry,
    required this.environment,
    required this.onInsertMathExample,
    required this.onInsertTextExample,
    required this.onMobileExampleInserted,
    HelpCatalog? catalog,
  }) {
    _catalog = catalog;
    _buildDom();
  }

  final CommandRegistry registry;
  final Environment environment;
  final FutureOr<void> Function(String code) onInsertMathExample;
  final FutureOr<void> Function(String markdown) onInsertTextExample;
  final void Function() onMobileExampleInserted;

  late final web.HTMLDivElement root;
  late final web.HTMLDivElement _guidePane;
  late final web.HTMLDivElement _textPane;
  late final web.HTMLDivElement _mathPane;
  late final web.HTMLInputElement _mathSearch;
  late final web.HTMLDivElement _categoryBar;
  late final web.HTMLDivElement _mathSections;

  final Map<RightSidebarTab, web.HTMLButtonElement> _tabButtons = {};
  final int _instanceId = ++_nextInstanceId;
  RightSidebarTab _activeTab = RightSidebarTab.guide;
  HelpCatalog? _catalog;
  String? _selectedCategory;

  static int _nextInstanceId = 0;

  /// Updates the loaded external [HelpCatalog] and re-renders all reference
  /// tabs in place.
  void setCatalog(HelpCatalog catalog) {
    _catalog = catalog;
    if (_selectedCategory != null &&
        !catalog.categories.any((c) => c.id == _selectedCategory)) {
      _selectedCategory = null;
    }
    _renderGuidePane();
    _renderTextPane();
    _renderCategoryChips();
    _renderMathSections(_mathSearch.value);
  }

  /// Switches the right-hand reference sidebar to [tab].
  void setTab(RightSidebarTab tab) {
    _activeTab = tab;
    activateSidebarTab(tab, _tabButtons, {
      RightSidebarTab.guide: _guidePane,
      RightSidebarTab.math: _mathPane,
      RightSidebarTab.text: _textPane,
    });
  }

  /// Opens the `Math` tab, filters/reveals the reference card for [name],
  /// expands its `<details>` disclosure, and scrolls it into view.
  void focusEntry(String name) {
    setTab(RightSidebarTab.math);
    _selectedCategory = null;
    _mathSearch.value = '';
    _updateCategoryChipStates();
    _renderMathSections('');

    final cards = _mathSections.querySelectorAll('details.nb-help-card');
    for (var i = 0; i < cards.length; i++) {
      final node = cards.item(i);
      if (node == null || !node.isA<web.HTMLDetailsElement>()) continue;
      final card = node as web.HTMLDetailsElement;
      if (card.getAttribute('data-help-name') == name) {
        card.open = true;
        card.scrollIntoView();
        flashElement(card);
        return;
      }
    }
  }

  void _buildDom() {
    root = createDiv(className: 'nb-sidebar-shell');

    final header = buildSidebarTabsBar(
      tabs: const [
        (tab: RightSidebarTab.guide, label: 'Guide', iconSvg: NablaIcons.help),
        (tab: RightSidebarTab.math, label: 'Math', iconSvg: NablaIcons.math),
        (tab: RightSidebarTab.text, label: 'Text', iconSvg: NablaIcons.text),
      ],
      activeTab: _activeTab,
      buttons: _tabButtons,
      onSelect: (tab) {
        trackAction(
          ActionType.button,
          'right_tab_${tab.name}',
          group: 'reference',
        );
        setTab(tab);
      },
      tabId: _tabId,
      panelId: _panelId,
    );

    _guidePane = createSidebarTabPanel(
      id: _panelId(RightSidebarTab.guide),
      labelledBy: _tabId(RightSidebarTab.guide),
      className: 'nb-sidebar-pane nb-ref-pane nb-guide-pane',
    );
    _mathPane = _buildMathPane();
    _textPane = createSidebarTabPanel(
      id: _panelId(RightSidebarTab.text),
      labelledBy: _tabId(RightSidebarTab.text),
      className: 'nb-sidebar-pane nb-ref-pane',
    );

    _renderGuidePane();
    _renderTextPane();

    root
      ..append(header)
      ..append(_guidePane)
      ..append(_mathPane)
      ..append(_textPane);

    setTab(RightSidebarTab.guide);
  }

  String _tabId(RightSidebarTab tab) => 'nb-right-tab-${tab.name}-$_instanceId';

  String _panelId(RightSidebarTab tab) =>
      'nb-right-panel-${tab.name}-$_instanceId';

  // ---------------------------------------------------------------------------
  // Guide Tab
  // ---------------------------------------------------------------------------

  void _renderGuidePane() {
    _guidePane.replaceChildren(<JSAny>[].toJS);
    final guide = _catalog?.guide;

    final intro = createDiv(className: 'nb-guide-intro')
      ..innerHTML = _formatInlineCode(
        guide?.intro ?? 'Nabla is an interactive, reactive mathematics notebook powered by `package:data`. Everything runs locally in your browser — combine live symbolic computation, probability distributions, interactive plots, and linked Markdown prose in one document.',
      ).toJS;
    _guidePane.append(intro);

    final cards = createDiv(className: 'nb-guide-cards');

    // 1. Capabilities (immediately follows intro text, collapsed by default)
    final capabilities =
        guide?.capabilities ??
        const [
          (
            title: 'Symbolic algebra & calculus',
            description: 'Simplify, factor, differentiate, integrate, expand power/Puiseux series, compute limits and Laplace/Fourier transforms, and solve algebraic equations, inequalities, and ODEs.',
          ),
          (
            title: 'Probability distributions',
            description: 'Construct all 30 continuous, discrete, and multivariate distributions (`NormalDistribution`, `BinomialDistribution`, `MultivariateNormalDistribution`, ...) and compose `pdf`/`cdf` directly with `derivative`, `integrate`, `limit`, `plot`, `sample`, and `fit`.',
          ),
          (
            title: 'Reactive cells & controls',
            description: 'Bind variables with `:=`, index vectors/tables via `v[0]` or `df[\'col\']`, reference outputs via `r[1]`, and add `slider(...)`, `input(...)`, `toggle(...)`, or `select(...)` controls.',
          ),
          (
            title: 'Interactive & multi-layer plots',
            description: 'Compose multi-layer 2D (`plot`) and 3D (`plot3D`) scenes with `curve`/`surface`, `parametric`/`parametric3D`, `polar`/`polar3D`, `scatter`/`scatter3D`, `line`/`line3D`, `histogram`/`histogram3D`, `vectorField`/`vectorField3D`, `scalarField`, `complex`/`complex3D`, `ode`/`ode3D`, `vertical`/`horizontal`, `rectangle`/`box`, `circle`/`sphere`, and `plane`.',
          ),
          (
            title: 'Linear algebra, stats & DataFrames',
            description: 'Run `svd`/`qr`/`lu`/`cholesky`/`expm`, `fft`/`ifft`/`welchPsd`, `mean`/`standardDeviation`/`correlation`/`tTest`/`linearRegression`, and import CSV/TSV files into DataFrame tables with `describe`, `sortBy`, and `groupBy`.',
          ),
          (
            title: 'Markdown, links & live math',
            description: 'Mix formatted prose with internal section/cell links (`[Section](#heading)`, `[r[1]](#r1)`), external links, inline `\$...\$` and display `\$\$...\$\$` math, and live `{{r[1]}}` or `{{expr}}` interpolations.',
          ),
          (
            title: 'Local files, sharing & export',
            description: 'Notebooks auto-save locally in IndexedDB, share via compact `#nb=` Markdown URLs, and export to `.md`, `.json`, standalone `.html` (with inline SVG plots), or compilable `.tex`.',
          ),
        ];
    final capBody = createDiv(className: 'nb-guide-cap-list');
    for (final cap in capabilities) {
      capBody.append(
        createDiv(className: 'nb-guide-cap-item')
          ..innerHTML =
              '<div class="nb-help-item-title">${escapeHtml(cap.title)}</div>'
                      '<div class="nb-help-doc">${_formatInlineCode(cap.description)}</div>'
                  .toJS,
      );
    }
    cards.append(
      _buildGuideCard(
        title: 'Capabilities',
        subtitle: 'Algebra, calculus, distributions, plots, stats, DataFrames, export',
        body: capBody,
      ),
    );

    // 2. Notebook syntax (collapsed by default)
    final syntaxItems =
        guide?.syntax ??
        const [
          (
            code: 'a := expr',
            description: 'Bind a variable (use `=` for symbolic equations, `==` / `!=` for value equality).',
          ),
          (
            code: 'and, or, not',
            description: 'Short-circuiting boolean operators (`if`, `match`, `try` evaluate branches lazily).',
          ),
          (
            code: 'f(x, [a = 1], {k = 2}) := ...',
            description: 'Define a function with optional or named parameters.',
          ),
          (
            code: 'start..end',
            description: 'Range value (e.g. `0..pi`, `x: -2..2`).',
          ),
          (
            code: '[1, 2, 3], v[0]',
            description:
                'Vector literal and 0-based indexing (`v[-1]` from end).',
          ),
          (
            code: '[[a, b], [c, d]], M[r, c]',
            description: 'Row-major matrix literal and indexing.',
          ),
          (
            code: "df['col']",
            description: 'Extract a DataFrame table column by name.',
          ),
          (
            code: 'r[1], r[-1]',
            description: 'Reference cell 1 or previous cell output.',
          ),
          (
            code: 'pi, e, i, infinity',
            description: 'Built-in constants (also `π`, `∞`, `true`, `false`).',
          ),
          (
            code: '// comment',
            description: 'Single-line comment (`;` separates statements).',
          ),
        ];
    final syntaxBody = createDiv(className: 'nb-syntax-list');
    for (final entry in syntaxItems) {
      syntaxBody.append(
        createDiv(className: 'nb-syntax-row')
          ..innerHTML =
              '<code>${escapeHtml(entry.code)}</code>'
                      '<span class="nb-syntax-desc">${_formatInlineCode(entry.description)}</span>'
                  .toJS,
      );
    }
    cards.append(
      _buildGuideCard(
        title: 'Notebook syntax',
        subtitle: 'Assignments, operators, functions, ranges, indexing, cell refs, constants',
        body: syntaxBody,
        extraClass: 'nb-help-syntax-card',
      ),
    );

    // 3. Keyboard shortcuts (collapsed by default, grouped)
    final shortcutGroups =
        guide?.shortcutGroups ??
        const [
          (
            title: 'Evaluate',
            items: [
              (
                keys: ['Shift', 'Enter'],
                description: 'Evaluate active cell & advance',
              ),
              (
                keys: ['Cmd/Ctrl', 'Enter'],
                description: 'Evaluate active cell in place',
              ),
              (keys: ['Alt', 'Enter'], description: 'Evaluate numerically'),
            ],
          ),
          (
            title: 'Cells & navigation',
            items: [
              (keys: ['Alt', '↑ / ↓'], description: 'Previous / next cell'),
              (
                keys: ['Alt', 'Shift', '↑ / ↓'],
                description: 'Move active cell up / down',
              ),
              (
                keys: ['Alt', 'Shift', 'M'],
                description: 'Insert new math cell',
              ),
              (
                keys: ['Alt', 'Shift', 'T'],
                description: 'Insert new text cell',
              ),
            ],
          ),
          (
            title: 'Workspace',
            items: [
              (
                keys: ['Cmd/Ctrl', 'Shift', 'P'],
                description: 'Open command palette',
              ),
              (keys: ['Cmd/Ctrl', 'F'], description: 'Find & replace in cells'),
              (keys: ['Alt', 'Shift', 'N'], description: 'New empty notebook'),
              (keys: ['Cmd/Ctrl', 'Z'], description: 'Undo last edit'),
              (keys: ['Cmd/Ctrl', 'Shift', 'Z'], description: 'Redo edit'),
            ],
          ),
        ];
    final shortcutsBody = createDiv(className: 'nb-guide-groups');
    for (final group in shortcutGroups) {
      final groupEl = createDiv(className: 'nb-shortcut-group')
        ..append(createDiv(className: 'nb-help-subhead', text: group.title));
      final scList = createDiv(className: 'nb-shortcut-list');
      for (final sc in group.items) {
        final keyHtml = [
          for (final k in sc.keys) '<kbd class="nb-kbd">${escapeHtml(k)}</kbd>',
        ].join('<span class="nb-shortcut-plus">+</span>');
        scList.append(
          createDiv(className: 'nb-shortcut-row')
            ..innerHTML =
                '<span>${escapeHtml(sc.description)}</span>'
                        '<span class="nb-shortcut-keys">$keyHtml</span>'
                    .toJS,
        );
      }
      groupEl.append(scList);
      shortcutsBody.append(groupEl);
    }
    cards.append(
      _buildGuideCard(
        title: 'Keyboard shortcuts',
        subtitle: 'Evaluation, cells, navigation, and workspace actions',
        body: shortcutsBody,
      ),
    );

    // 4. Try it (collapsed by default when starters exist)
    final starters = guide?.starters;
    if (starters != null && starters.isNotEmpty) {
      final exRow = createDiv(className: 'nb-help-examples');
      for (final starter in starters) {
        final wrap = createDiv(className: 'nb-help-starter')
          ..append(
            createDiv(className: 'nb-help-item-title', text: starter.title),
          )
          ..append(
            createDiv(className: 'nb-help-doc')
              ..innerHTML = _formatInlineCode(starter.description).toJS,
          );
        final previewHtml = [
          for (final cell in starter.cells)
            if (cell.isMarkdown)
              SyntaxHighlighter.highlightMarkdownHtml(cell.source)
            else
              SyntaxHighlighter.highlightMathHtml(
                cell.source,
                registry: registry,
                environment: environment,
              ),
        ].join('\n');
        final btn =
            createButton(
                className: 'nb-help-ex-btn',
                title: 'Insert and run example',
              )
              ..innerHTML = '<code>$previewHtml</code>'.toJS
              ..onclick = ((web.MouseEvent _) {
                trackAction(
                  ActionType.button,
                  'insert_guide_starter',
                  group: 'reference',
                );
                unawaited(() async {
                  for (final cell in starter.cells) {
                    if (cell.isMarkdown) {
                      await onInsertTextExample(cell.source);
                    } else {
                      await onInsertMathExample(cell.source);
                    }
                  }
                  onMobileExampleInserted();
                }());
              }).toJS;
        wrap.append(btn);
        exRow.append(wrap);
      }
      cards.append(
        _buildGuideCard(
          title: 'Try it',
          subtitle: 'Click any recipe to insert and run it in your notebook',
          body: exRow,
        ),
      );
    }

    _guidePane.append(cards);
  }

  web.HTMLDetailsElement _buildGuideCard({
    required String title,
    required String subtitle,
    required web.HTMLElement body,
    bool open = false,
    String? extraClass,
  }) {
    final cls = extraClass == null
        ? 'nb-help-card nb-guide-card'
        : 'nb-help-card nb-guide-card $extraClass';
    final details =
        (web.document.createElement('details') as web.HTMLDetailsElement)
          ..className = cls;
    if (open) details.open = true;
    final summary = (web.document.createElement('summary') as web.HTMLElement)
      ..className = 'nb-help-card-summary'
      ..innerHTML =
          '<span class="nb-help-card-header">'
                  '<span class="nb-guide-card-title">${escapeHtml(title)}</span>'
                  '<span class="nb-help-card-summary-doc">${escapeHtml(subtitle)}</span>'
                  '</span>'
              .toJS;
    final bodyWrap = createDiv(className: 'nb-help-card-body')..append(body);
    details
      ..append(summary)
      ..append(bodyWrap);
    return details;
  }

  // ---------------------------------------------------------------------------
  // Text Tab
  // ---------------------------------------------------------------------------

  void _renderTextPane() {
    _textPane.replaceChildren(<JSAny>[].toJS);
    final sections =
        _catalog?.textGuide?.sections ??
        const [
          TextGuideSectionDoc(
            title: 'Links & live math',
            items: [
              TextGuideItemDoc(
                title: 'Internal & external links',
                syntax: '[Section](#heading) · [Cell 1](#r1) · [Web](https://example.com)',
                description: 'Jump smoothly to headings or math cells inside the notebook, or open external URLs in a new tab.',
                snippet:
                    'See [Overview](#overview) or [Dart](https://dart.dev).',
              ),
              TextGuideItemDoc(
                title: 'Inline math & live interpolation',
                syntax: r'$sin(x)^2 + cos(x)^2 = 1$ · {{r[1]}}',
                description: 'Render inline MathML and embed live evaluated expressions.',
                snippet: r'By Pythagoras, $sin(x)^2 + cos(x)^2 = 1$, and cell 1 is {{r[1]}}.',
              ),
            ],
          ),
        ];

    for (final sec in sections) {
      final secEl = _buildSection(sec.title);
      for (final item in sec.items) {
        final row = createDiv(className: 'nb-help-item')
          ..innerHTML =
              '<div class="nb-help-item-title">${escapeHtml(item.title)}</div>'
                      '<div class="nb-help-doc">${_formatInlineCode(item.description)}</div>'
                  .toJS;
        final btn =
            createButton(className: 'nb-help-ex-btn', title: 'Insert example')
              ..innerHTML = '<code>${escapeHtml(item.syntax)}</code>'.toJS
              ..onclick = ((web.MouseEvent _) {
                trackAction(
                  ActionType.button,
                  'insert_text_example',
                  group: 'reference',
                );
                onInsertTextExample(item.snippet);
                onMobileExampleInserted();
              }).toJS;
        row.append(btn);
        secEl.append(row);
      }
      _textPane.append(secEl);
    }
  }

  // ---------------------------------------------------------------------------
  // Math Reference Tab (Search + Category Chips + <details>/<summary> Cards)
  // ---------------------------------------------------------------------------

  web.HTMLDivElement _buildMathPane() {
    final pane = createSidebarTabPanel(
      id: _panelId(RightSidebarTab.math),
      labelledBy: _tabId(RightSidebarTab.math),
      className: 'nb-sidebar-pane nb-ref-pane',
    );

    _mathSearch = createInput(type: 'search', className: 'nb-ref-search')
      ..setAttribute('aria-label', 'Filter commands and functions')
      ..placeholder = 'Filter functions, parameters, or topics...';
    _mathSearch.oninput = ((web.Event _) {
      _renderMathSections(_mathSearch.value);
    }).toJS;

    _categoryBar = createDiv(className: 'nb-ref-chips')
      ..setAttribute('role', 'group')
      ..setAttribute('aria-label', 'Filter by category');

    _mathSections = createDiv(className: 'nb-ref-sections');

    pane
      ..append(_mathSearch)
      ..append(_categoryBar)
      ..append(_mathSections);

    _renderCategoryChips();
    _renderMathSections('');
    return pane;
  }

  void _renderCategoryChips() {
    _categoryBar.replaceChildren(<JSAny>[].toJS);

    final categories = _catalog != null
        ? [for (final c in _catalog!.categories) (id: c.id, label: c.label)]
        : [
            for (final c in CommandCategory.values)
              (id: c.name, label: c.label),
            (id: _fallbackFunctionsCategoryId, label: 'Functions'),
          ];

    web.HTMLButtonElement makeChip(String? id, String label) {
      final isActive = _selectedCategory == id;
      final btn =
          createButton(
              className: isActive ? 'nb-ref-chip active' : 'nb-ref-chip',
              text: label,
            )
            ..setAttribute('data-cat-id', id ?? '')
            ..setAttribute('aria-pressed', isActive ? 'true' : 'false');
      btn.onclick = ((web.MouseEvent _) {
        trackAction(
          ActionType.button,
          'filter_category_${id == null ? 'all' : toAnalyticsId(id)}',
          group: 'reference',
        );
        _selectedCategory = id;
        _updateCategoryChipStates();
        _renderMathSections(_mathSearch.value);
      }).toJS;
      return btn;
    }

    _categoryBar.append(makeChip(null, 'All'));
    for (final cat in categories) {
      _categoryBar.append(makeChip(cat.id, cat.label));
    }
  }

  void _updateCategoryChipStates() {
    final targetId = _selectedCategory ?? '';
    final chips = _categoryBar.querySelectorAll('.nb-ref-chip');
    for (var i = 0; i < chips.length; i++) {
      final node = chips.item(i);
      if (node == null || !node.isA<web.HTMLElement>()) continue;
      final btn = node as web.HTMLElement;
      final isActive = (btn.getAttribute('data-cat-id') ?? '') == targetId;
      btn
        ..classList.toggle('active', isActive)
        ..setAttribute('aria-pressed', isActive ? 'true' : 'false');
    }
  }

  void _renderMathSections(String query) {
    final q = query.trim().toLowerCase();
    _mathSections.replaceChildren(<JSAny>[].toJS);

    final catalog = _catalog;
    if (catalog != null) {
      _renderCatalogEntries(catalog, q);
      return;
    }
    _renderFallbackEntries(q);
  }

  void _renderCatalogEntries(HelpCatalog catalog, String query) {
    final matching = catalog.search(query, categoryId: _selectedCategory);
    if (matching.isEmpty) {
      _mathSections.append(
        createDiv(
          className: 'nb-outline-empty',
          text: 'No matching commands or functions.',
        ),
      );
      return;
    }

    final byCat = <String, List<HelpEntryDoc>>{};
    for (final entry in matching) {
      byCat.putIfAbsent(entry.category, () => []).add(entry);
    }

    final autoExpandSingle = query.isNotEmpty && matching.length <= 3;

    for (final cat in catalog.categories) {
      final list = byCat[cat.id];
      if (list == null || list.isEmpty) continue;
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      final sec = _buildSection(cat.label);
      for (final entry in list) {
        sec.append(_buildRichEntryCard(entry, open: autoExpandSingle));
      }
      _mathSections.append(sec);
    }
  }

  web.HTMLDetailsElement _buildRichEntryCard(
    HelpEntryDoc entry, {
    bool open = false,
  }) {
    final details =
        (web.document.createElement('details') as web.HTMLDetailsElement)
          ..className = 'nb-help-card'
          ..setAttribute('data-help-name', entry.name);
    if (open) details.open = true;

    final fullSig = entry.formatSignature();
    final paramsPart = fullSig.startsWith(entry.name)
        ? fullSig.substring(entry.name.length)
        : '';

    final summary = (web.document.createElement('summary') as web.HTMLElement)
      ..className = 'nb-help-card-summary'
      ..innerHTML =
          '<span class="nb-help-card-header">'
                  '<span class="nb-help-sig">'
                  '<span class="nb-help-fn-name">${escapeHtml(entry.name)}</span>'
                  '<span class="nb-help-fn-params">${escapeHtml(paramsPart)}</span>'
                  '</span>'
                  '<span class="nb-help-card-summary-doc">${escapeHtml(entry.summary)}</span>'
                  '</span>'
              .toJS;

    final body = createDiv(className: 'nb-help-card-body');

    body.append(
      createDiv(className: 'nb-help-doc')
        ..innerHTML = _formatInlineCode(entry.description).toJS,
    );

    if (entry.parameters.isNotEmpty) {
      final paramsWrap = createDiv(className: 'nb-help-subblock')
        ..append(createDiv(className: 'nb-help-subhead', text: 'Parameters'));
      final dl = createElement('dl', className: 'nb-help-params');
      for (final p in entry.parameters) {
        final dt = createElement('dt', className: 'nb-help-param-term');
        final paramLabel = p.kind == 'variadic'
            ? '...${p.name}'
            : (p.kind == 'named' ? '${p.name}:' : p.name);
        final metaParts = <String>[
          p.type,
          if (p.kind == 'named') 'named',
          if (!p.required && p.kind != 'variadic') 'optional',
          if (p.defaultValue != null) 'default ${p.defaultValue!}',
        ];
        final metaHtml = metaParts.isEmpty
            ? ''
            : ' <span class="nb-help-param-meta">${escapeHtml(metaParts.join(' · '))}</span>';
        dt.innerHTML =
            '<code class="nb-help-param-name">${escapeHtml(paramLabel)}</code>$metaHtml'
                .toJS;

        final dd = createElement('dd', className: 'nb-help-param-desc');
        final descBuf = StringBuffer(_formatInlineCode(p.description));
        if (p.enumValues.isNotEmpty) {
          final opts = p.enumValues
              .map((v) => "<code>'${escapeHtml(v)}'</code>")
              .join(', ');
          descBuf.write(
            ' <span class="nb-help-param-values">Options: $opts</span>',
          );
        }
        dd.innerHTML = descBuf.toString().toJS;

        dl
          ..append(dt)
          ..append(dd);
      }
      paramsWrap.append(dl);
      body.append(paramsWrap);
    }

    if (entry.returns.isNotEmpty) {
      final retWrap = createDiv(className: 'nb-help-subblock nb-help-returns')
        ..append(createDiv(className: 'nb-help-subhead', text: 'Returns'))
        ..append(
          createDiv(className: 'nb-help-doc')
            ..innerHTML = _formatInlineCode(entry.returns).toJS,
        );
      body.append(retWrap);
    }

    if (entry.examples.isNotEmpty) {
      final exWrap = createDiv(className: 'nb-help-subblock')
        ..append(createDiv(className: 'nb-help-subhead', text: 'Examples'));
      final exList = createDiv(className: 'nb-help-examples');
      for (final ex in entry.examples) {
        final exItem = createDiv(className: 'nb-help-ex-item');
        final exBtn =
            createButton(
                className: 'nb-help-ex-btn',
                title: 'Insert and run example',
              )
              ..innerHTML =
                  '<code>${SyntaxHighlighter.highlightMathHtml(ex.code, registry: registry, environment: environment)}</code>'
                      .toJS;
        exBtn.onclick = ((web.MouseEvent _) {
          trackAction(
            ActionType.button,
            'insert_math_example',
            group: 'reference',
          );
          onInsertMathExample(ex.code);
          onMobileExampleInserted();
        }).toJS;
        exItem.append(exBtn);
        if (ex.explanation.isNotEmpty) {
          exItem.append(
            createDiv(className: 'nb-help-ex-caption')
              ..innerHTML = _formatInlineCode(ex.explanation).toJS,
          );
        }
        exList.append(exItem);
      }
      exWrap.append(exList);
      body.append(exWrap);
    }

    if (entry.related.isNotEmpty) {
      final relWrap = createDiv(className: 'nb-help-subblock')
        ..append(createDiv(className: 'nb-help-subhead', text: 'Related'));
      final relRow = createDiv(className: 'nb-help-related');
      for (final rel in entry.related) {
        final chip = createButton(
          className: 'nb-help-related-chip',
          text: rel,
          title: 'Jump to $rel',
        );
        chip.onclick = ((web.MouseEvent _) {
          trackAction(
            ActionType.button,
            'jump_related_entry',
            group: 'reference',
          );
          focusEntry(rel);
        }).toJS;
        relRow.append(chip);
      }
      relWrap.append(relRow);
      body.append(relWrap);
    }

    details
      ..append(summary)
      ..append(body);
    return details;
  }

  void _renderFallbackEntries(String q) {
    final grouped = groupFilteredCommands(registry.all, q);
    final commandNames = registry.allNames;
    final matchingFns = <ExprFunctionInfo>[];
    if (_selectedCategory == null ||
        _selectedCategory == _fallbackFunctionsCategoryId) {
      for (final fn in ExprSyntax.standardFunctions) {
        if (commandNames.contains(fn.name)) continue;
        if (q.isEmpty ||
            fn.name.toLowerCase().contains(q) ||
            fn.doc.toLowerCase().contains(q) ||
            fn.category.toLowerCase().contains(q)) {
          matchingFns.add(fn);
        }
      }
      matchingFns.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    }

    var totalMatches = matchingFns.length;
    for (final entry in grouped.entries) {
      if (_selectedCategory != null && entry.key.name != _selectedCategory) {
        continue;
      }
      totalMatches += entry.value.length;
    }
    final autoExpandSingle = q.isNotEmpty && totalMatches <= 3;

    for (final entry in grouped.entries) {
      if (_selectedCategory != null && entry.key.name != _selectedCategory) {
        continue;
      }
      entry.value.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      final sec = _buildSection(entry.key.label);
      for (final cmd in entry.value) {
        final fallbackDoc = HelpEntryDoc(
          name: cmd.name,
          category: cmd.category.name,
          summary: cmd.doc,
          description: cmd.doc,
          returns: '',
          parameters: [
            for (final p in cmd.signature.positional)
              HelpParamDoc(
                name: p.name,
                kind: 'positional',
                required: p.isRequired,
                type: p.type.name,
                defaultValue: p.defaultValue?.toString(),
                description: p.doc.isEmpty ? 'Positional argument.' : p.doc,
                enumValues: p.enumValues ?? const [],
              ),
            if (cmd.signature.variadic)
              HelpParamDoc(
                name: 'args',
                kind: 'variadic',
                required: false,
                type: cmd.signature.variadicType.name,
                description: 'Additional arguments.',
              ),
            for (final n in cmd.signature.named)
              HelpParamDoc(
                name: n.name,
                kind: 'named',
                required: n.isRequired,
                type: n.type.name,
                defaultValue: n.defaultValue?.toString(),
                description: n.doc.isEmpty ? 'Named option.' : n.doc,
                enumValues: n.enumValues ?? const [],
              ),
          ],
          examples: [
            for (final ex in cmd.examples)
              HelpExampleDoc(code: ex, explanation: ''),
          ],
          related: const [],
        );
        sec.append(_buildRichEntryCard(fallbackDoc, open: autoExpandSingle));
      }
      _mathSections.append(sec);
    }

    if (matchingFns.isNotEmpty) {
      final sec = _buildSection('Functions');
      for (final fn in matchingFns) {
        final fallbackDoc = HelpEntryDoc(
          name: fn.name,
          category: _fallbackFunctionsCategoryId,
          summary: fn.doc,
          description: fn.doc,
          returns: '',
          parameters: [
            for (final raw in fn.params)
              if (raw == '...')
                const HelpParamDoc(
                  name: 'rest',
                  kind: 'variadic',
                  required: false,
                  type: 'expr',
                  description: 'Additional arguments.',
                )
              else if (raw.startsWith('[') && raw.endsWith(']'))
                HelpParamDoc(
                  name: raw.substring(1, raw.length - 1),
                  kind: 'positional',
                  required: false,
                  type: 'expr',
                  description: 'Optional argument.',
                )
              else
                HelpParamDoc(
                  name: raw,
                  kind: 'positional',
                  required: true,
                  type: 'expr',
                  description: 'Positional argument.',
                ),
          ],
          examples: const [],
          related: const [],
        );
        sec.append(_buildRichEntryCard(fallbackDoc, open: autoExpandSingle));
      }
      _mathSections.append(sec);
    }

    if (_mathSections.children.length == 0) {
      _mathSections.append(
        createDiv(
          className: 'nb-outline-empty',
          text: 'No matching commands or functions.',
        ),
      );
    }
  }

  web.HTMLElement _buildSection(String title) =>
      createElement('section', className: 'nb-help-section')
        ..append(createElement('h4', text: title));

  static const String _fallbackFunctionsCategoryId = 'functions';

  /// Escapes HTML while converting inline backtick spans `` `code` `` into
  /// `<code>` elements.
  static String _formatInlineCode(String raw) {
    final escaped = escapeHtml(raw);
    return escaped.replaceAllMapped(
      RegExp(r'`([^`]+)`'),
      (m) => '<code>${m.group(1)!}</code>',
    );
  }
}
