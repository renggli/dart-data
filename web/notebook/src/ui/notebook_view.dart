import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/html.dart';
import '../../../shared/utils.dart';
import '../language/markdown.dart';
import '../model/examples.dart';
import '../model/notebook.dart';
import '../worker/engine_client.dart';
import 'icons.dart';
import 'markdown_cell_view.dart';
import 'math_cell_view.dart';
import 'ui_helpers.dart';

/// Main document-first notebook canvas rendering ordered [MarkdownCell]s and
/// [MathCell]s in a centered `820px` editorial column.
///
/// Focus changes update only the affected cells in-place so plots never
/// flicker and scroll position stays stable.
final class NotebookView {
  new(this.client, {this.onFocusChanged, this.onLoadExample}) {
    root = createDiv(className: 'nb-document');
    _attachOutsideClickBlur();
    render();
  }

  final EngineClient client;
  final void Function()? onFocusChanged;
  final void Function(NotebookExample example)? onLoadExample;
  late final web.HTMLDivElement root;

  List<NotebookExample> _examples = const [];
  String? _focusedUid;
  String? _mountedSignature;
  web.HTMLSpanElement? _staleBannerMsg;
  final Map<String, MathCellView> _mathViews = {};
  final Map<String, MarkdownCellView> _mdViews = {};
  final Map<String, double> _plotHeights = {};
  final Map<String, int> _activeTabs = {};
  final Map<String, bool> _detailsOpen = {};
  String _searchQuery = '';
  Set<String> _searchMatchedUids = const {};
  String? _searchActiveUid;

  String? get focusedUid => _focusedUid;

  /// Highlights matching cells and text occurrences for Find & Replace and
  /// scrolls [activeUid] into view without stealing keyboard focus.
  void highlightSearchMatches({
    required String query,
    required Set<String> matchedUids,
    required String? activeUid,
  }) {
    _searchQuery = query;
    _searchMatchedUids = matchedUids;
    _searchActiveUid = activeUid;
    _applySearchHighlights(scrollToActive: true);
  }

  /// Updates the curated examples displayed on the empty-notebook view.
  void setExamples(List<NotebookExample> examples) {
    _examples = examples;
    if (client.document.cells.isEmpty) {
      render();
    }
  }

  /// Scrolls the notebook viewport back to the top.
  void scrollToTop() {
    final scroller = root.closest('.nb-main') as web.HTMLElement?;
    if (scroller != null) {
      scroller.scrollTop = 0;
    } else {
      web.window.scrollTo(0.toJS, 0);
    }
  }

  /// Scrolls to [uid] and focuses it for editing.
  void scrollToAndFocusCell(String uid) {
    focusCell(uid);
    final el = _mathViews[uid]?.root ?? _mdViews[uid]?.root;
    el?.scrollIntoView();
  }

  /// Navigates to an in-document heading slug or math cell anchor (`#r1`,
  /// `#r[1]`, `#section-title`) without mutating the browser URL hash.
  ///
  /// Returns `true` if a matching element was found and scrolled into view.
  bool navigateToAnchor(String rawAnchor) {
    final normalized = MarkdownParser.normalizeAnchorTarget(rawAnchor);
    if (normalized.isEmpty) return false;
    // Commit/render any actively edited Markdown cell so its headings have
    // live DOM id attributes before searching.
    if (_focusedUid != null && (_mdViews[_focusedUid!]?.isEditing ?? false)) {
      focusCell(null);
    }
    final lower = normalized.toLowerCase();
    final slug = MarkdownParser.slugifyHeading(normalized);

    web.Element? exactMatch;
    web.Element? fallbackMatch;
    final candidates = root.querySelectorAll('[id]');
    for (var i = 0; i < candidates.length; i++) {
      final node = candidates.item(i);
      if (node == null || !node.isA<web.Element>()) continue;
      final el = node as web.Element;
      final id = el.id;
      if (id == normalized) {
        exactMatch = el;
        break;
      }
      if (fallbackMatch == null &&
          (id.toLowerCase() == lower || id.toLowerCase() == slug)) {
        fallbackMatch = el;
      }
    }

    final target = exactMatch ?? fallbackMatch;
    if (target == null) {
      showToast("Anchor '#$normalized' not found");
      return false;
    }

    // Reveal any closed <details> or inactive tab panel enclosing the target.
    var anc = target.parentElement;
    while (anc != null && anc != root) {
      if (anc.tagName.toUpperCase() == 'DETAILS') {
        (anc as web.HTMLDetailsElement).open = true;
      } else if (anc.classList.contains('nb-layout-tab-panel') &&
          anc.classList.contains('nb-layout-tab-hidden')) {
        final tabId = anc.getAttribute('data-nb-tab-btn');
        if (tabId != null) {
          (root.querySelector('[data-nb-tab-id="$tabId"]') as web.HTMLElement?)
              ?.click();
        }
      }
      anc = anc.parentElement;
    }

    target.scrollIntoView();
    final flashEl = target.closest('.nb-cell') ?? target;
    flashEl.classList.remove('nb-anchor-flash');
    // Force reflow so rapid repeated clicks re-trigger the flash animation.
    flashEl.getBoundingClientRect();
    flashEl.classList.add('nb-anchor-flash');
    Timer(const Duration(milliseconds: 1200), () {
      flashEl.classList.remove('nb-anchor-flash');
    });
    return true;
  }

  /// Moves focus to the adjacent cell by [delta] (`-1` previous, `+1` next),
  /// scrolling it into view.
  void focusAdjacentCell(int delta) {
    final cells = client.document.cells;
    if (cells.isEmpty) return;
    final currentIdx = _focusedUid == null
        ? -1
        : client.document.indexOfUid(_focusedUid!);
    final int nextIdx;
    if (currentIdx < 0) {
      nextIdx = delta >= 0 ? 0 : cells.length - 1;
    } else {
      nextIdx = (currentIdx + delta).clamp(0, cells.length - 1);
    }
    scrollToAndFocusCell(cells[nextIdx].uid);
  }

  /// Reorders the currently focused cell up (`delta = -1`) or down
  /// (`delta = +1`), preserving focus on the moved cell.
  Future<void> moveFocusedCell(int delta) async {
    final uid = _focusedUid;
    if (uid == null) return;
    final cells = client.document.cells;
    final currentIdx = client.document.indexOfUid(uid);
    if (currentIdx < 0) return;
    final dest = (currentIdx + delta).clamp(0, cells.length - 1);
    if (dest == currentIdx) return;
    await client.moveCell(uid, dest);
    scrollToAndFocusCell(uid);
  }

  /// Switches focus to [uid] in-place without rebuilding the document DOM or
  /// recreating WebGL plots. Any unsaved Markdown draft on the previously
  /// focused cell is committed automatically.
  void focusCell(String? uid, {bool moveToEnd = true}) {
    final prevUid = _focusedUid;
    if (prevUid == uid) {
      if (uid != null) {
        _mathViews[uid]?.focusEditor(moveToEnd: moveToEnd);
        _mdViews[uid]?.focusEditor(moveToEnd: moveToEnd);
      }
      return;
    }

    // Commit unsaved Markdown edits cleanly when leaving a Markdown cell
    if (prevUid != null) {
      final prevMd = _mdViews[prevUid];
      if (prevMd != null && prevMd.isEditing) {
        final draft = prevMd.currentSource;
        final changed = draft != prevMd.cell.source;
        prevMd.setEditing(false, previewSource: changed ? draft : null);
        if (changed) {
          unawaited(client.updateMarkdown(prevUid, draft));
        }
      }
      _mathViews[prevUid]?.setFocused(false);
    }

    _focusedUid = uid;

    if (uid != null) {
      final nextMath = _mathViews[uid];
      final nextMd = _mdViews[uid];
      if (nextMath != null) {
        nextMath.setFocused(true, focusInput: true, moveToEnd: moveToEnd);
      } else if (nextMd != null) {
        nextMd.setEditing(true, focusInput: true, moveToEnd: moveToEnd);
      } else {
        // Cell not yet mounted in DOM; fall back to full sync.
        render(focusEditorUid: uid, moveToEnd: moveToEnd);
        onFocusChanged?.call();
        return;
      }
    }

    onFocusChanged?.call();
  }

  /// Synchronizes the document DOM with `client.document`, preserving existing
  /// mounted cell views (and their WebGL plots) whenever possible.
  void render({String? focusEditorUid, bool moveToEnd = true}) {
    final doc = client.document;
    final byUid = {for (final c in doc.cells) c.uid: c};

    // Dispose views for cells that were removed or changed type
    for (final uid in _mathViews.keys.toList()) {
      if (byUid[uid] is! MathCell) {
        _mathViews.remove(uid)?.dispose();
        _plotHeights.remove(uid);
      }
    }
    for (final uid in _mdViews.keys.toList()) {
      if (byUid[uid] is! MarkdownCell) {
        _mdViews.remove(uid)?.dispose();
      }
    }
    if (_focusedUid != null && !byUid.containsKey(_focusedUid)) {
      _focusedUid = null;
    }

    final staleCount = doc.cells
        .where(
          (c) => (c is MathCell && c.stale) || (c is MarkdownCell && c.stale),
        )
        .length;

    final nextSignature = doc.cells.isEmpty
        ? ''
        : '${staleCount > 0 ? 'S' : ''}|'
              '${doc.cells.map((c) {
                final lp = c.layoutPath.isEmpty ? '' : '[${c.layoutPath.map((l) => '${l.id}:${l.kind}:${l.arg}').join('/')}]';
                return '${c is MathCell ? 'M' : 'T'}:${c.uid}$lp';
              }).join(',')}';

    // Update mounted views in-place when structure hasn't changed so live
    // slider drags, formula inputs, and WebGL plots never lose DOM state.
    if (doc.cells.isNotEmpty && nextSignature == _mountedSignature) {
      if (staleCount > 0 && _staleBannerMsg != null) {
        _staleBannerMsg!.textContent =
            '$staleCount dependent cell${staleCount == 1 ? '' : 's'} out of date';
      }
      for (final cell in doc.cells) {
        final isActive = cell.uid == _focusedUid;
        switch (cell) {
          case MarkdownCell():
            _mdViews[cell.uid]
              ?..update(cell, doc)
              ..setEditing(isActive);
          case MathCell():
            _mathViews[cell.uid]
              ?..update(cell, doc.env, plotHeight: _plotHeights[cell.uid])
              ..setFocused(isActive);
        }
      }
      if (focusEditorUid != null) {
        final active = web.document.activeElement;
        final inControl =
            active != null && active.closest('.nb-ctrl-group') != null;
        if (!inControl) {
          _mathViews[focusEditorUid]?.focusEditor(moveToEnd: moveToEnd);
          _mdViews[focusEditorUid]?.focusEditor(moveToEnd: moveToEnd);
        }
      }
      _applySearchHighlights(scrollToActive: false);
      return;
    }

    _mountedSignature = nextSignature;
    _staleBannerMsg = null;

    final scroller = root.closest('.nb-main') as web.HTMLElement?;
    final scrollTop = scroller?.scrollTop ?? web.window.scrollY;
    root.replaceChildren(<JSAny>[].toJS);

    if (staleCount > 0) {
      final banner = createDiv(className: 'nb-stale-banner');
      final msg = createSpan(
        text:
            '$staleCount dependent cell${staleCount == 1 ? '' : 's'} out of date',
      );
      _staleBannerMsg = msg;
      final btn = createButton(
        className: 'nb-stale-btn',
        text: 'Recompute stale',
      );
      btn.onclick = ((web.MouseEvent _) {
        client.recomputeStale();
      }).toJS;
      banner
        ..append(msg)
        ..append(btn);
      root.append(banner);
    }

    if (doc.cells.isEmpty) {
      root.append(_buildEmptyState());
      return;
    }

    root.append(_buildInsertDivider(0));

    final newlyMountedMath = <MathCellView>[];
    _mountCellRange(
      parent: root,
      doc: doc,
      start: 0,
      end: doc.cells.length,
      depth: 0,
      newlyMountedMath: newlyMountedMath,
    );

    // Stable, always-visible footer actions to append a new cell
    root.append(_buildBottomAddBar(doc.cells.length));

    for (final mv in newlyMountedMath) {
      mv.mountRenderables();
    }
    if (focusEditorUid != null) {
      _mathViews[focusEditorUid]?.focusEditor(moveToEnd: moveToEnd);
      _mdViews[focusEditorUid]?.focusEditor(moveToEnd: moveToEnd);
    } else if (scrollTop > 0) {
      if (scroller != null) {
        scroller.scrollTop = scrollTop;
      } else {
        web.window.scrollTo(0.toJS, scrollTop);
      }
    }
    _applySearchHighlights(scrollToActive: false);
  }

  void _mountCellRange({
    required web.HTMLElement parent,
    required NotebookDocument doc,
    required int start,
    required int end,
    required int depth,
    required List<MathCellView> newlyMountedMath,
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
        _mountLayoutContainer(
          parent: parent,
          doc: doc,
          container: container,
          start: i,
          end: j,
          depth: depth,
          newlyMountedMath: newlyMountedMath,
        );
        if (depth == 0 && j < end) {
          parent.append(_buildInsertDivider(j));
        }
        i = j;
        continue;
      }

      _mountSingleCell(
        parent: parent,
        doc: doc,
        cell: cell,
        newlyMountedMath: newlyMountedMath,
      );
      if (depth == 0 && i + 1 < end) {
        parent.append(_buildInsertDivider(i + 1));
      }
      i++;
    }
  }

  void _mountLayoutContainer({
    required web.HTMLElement parent,
    required NotebookDocument doc,
    required LayoutContainer container,
    required int start,
    required int end,
    required int depth,
    required List<MathCellView> newlyMountedMath,
  }) {
    switch (container.kind) {
      case 'grid':
        final cols = (int.tryParse(container.arg) ?? 2).clamp(1, 4);
        final grid = createDiv(className: 'nb-layout-grid')
          ..style.setProperty('--nb-grid-cols', '$cols');
        _mountCellRange(
          parent: grid,
          doc: doc,
          start: start,
          end: end,
          depth: depth + 1,
          newlyMountedMath: newlyMountedMath,
        );
        parent.append(grid);

      case 'card':
        final card = createElement('section', className: 'nb-layout-card');
        if (container.arg.isNotEmpty) {
          card.append(
            createElement(
              'header',
              className: 'nb-layout-card-title',
              text: container.arg,
            ),
          );
        }
        final body = createDiv(className: 'nb-layout-card-body');
        _mountCellRange(
          parent: body,
          doc: doc,
          start: start,
          end: end,
          depth: depth + 1,
          newlyMountedMath: newlyMountedMath,
        );
        card.append(body);
        parent.append(card);

      case 'details':
        final details =
            (web.document.createElement('details') as web.HTMLDetailsElement)
              ..className = 'nb-layout-details'
              ..open = _detailsOpen[container.id] ?? false;
        details.append(
          createElement(
            'summary',
            className: 'nb-layout-details-summary',
            text: container.arg.isEmpty ? 'Details' : container.arg,
          ),
        );
        final body = createDiv(className: 'nb-layout-details-body');
        final childUids = <String>[
          for (var k = start; k < end; k++) doc.cells[k].uid,
        ];
        _mountCellRange(
          parent: body,
          doc: doc,
          start: start,
          end: end,
          depth: depth + 1,
          newlyMountedMath: newlyMountedMath,
        );
        details.append(body);
        details.addEventListener(
          'toggle',
          ((web.Event _) {
            _detailsOpen[container.id] = details.open;
            if (details.open) {
              for (final uid in childUids) {
                _mathViews[uid]?.mountRenderables();
              }
              web.window.dispatchEvent(web.Event('resize'));
            }
          }).toJS,
        );
        parent.append(details);

      case 'tabs':
        final wrap = createDiv(className: 'nb-layout-tabs');
        final bar = createDiv(className: 'nb-layout-tab-bar')
          ..setAttribute('role', 'tablist');
        final panelsWrap = createDiv(className: 'nb-layout-tab-panels');

        final tabs = <({LayoutContainer tab, int start, int end})>[];
        var k = start;
        while (k < end) {
          final c = doc.cells[k];
          if (c.layoutPath.length > depth + 1 &&
              c.layoutPath[depth + 1].kind == 'tab') {
            final tabContainer = c.layoutPath[depth + 1];
            var m = k + 1;
            while (m < end &&
                doc.cells[m].layoutPath.length > depth + 1 &&
                doc.cells[m].layoutPath[depth + 1] == tabContainer) {
              m++;
            }
            tabs.add((tab: tabContainer, start: k, end: m));
            k = m;
          } else {
            k++;
          }
        }

        if (tabs.isEmpty) {
          _mountCellRange(
            parent: wrap,
            doc: doc,
            start: start,
            end: end,
            depth: depth + 1,
            newlyMountedMath: newlyMountedMath,
          );
          parent.append(wrap);
          return;
        }

        final activeIdx = (_activeTabs[container.id] ?? 0).clamp(
          0,
          tabs.length - 1,
        );
        _activeTabs[container.id] = activeIdx;

        final buttons = <web.HTMLButtonElement>[];
        final panels = <web.HTMLDivElement>[];
        final panelUids = <List<String>>[];

        void selectTab(int idx) {
          _activeTabs[container.id] = idx;
          for (var t = 0; t < tabs.length; t++) {
            final selected = t == idx;
            buttons[t]
              ..classList.toggle('active', selected)
              ..setAttribute('aria-selected', selected ? 'true' : 'false');
            panels[t].classList.toggle('nb-layout-tab-hidden', !selected);
          }
          for (final uid in panelUids[idx]) {
            _mathViews[uid]?.mountRenderables();
          }
          web.window.dispatchEvent(web.Event('resize'));
        }

        for (var t = 0; t < tabs.length; t++) {
          final spec = tabs[t];
          final label = spec.tab.arg.isEmpty ? 'Tab ${t + 1}' : spec.tab.arg;
          final tabId = '${container.id}-tab-$t';
          final btn =
              createButton(
                  className: t == activeIdx
                      ? 'nb-layout-tab-btn active'
                      : 'nb-layout-tab-btn',
                  text: label,
                )
                ..setAttribute('role', 'tab')
                ..setAttribute(
                  'aria-selected',
                  t == activeIdx ? 'true' : 'false',
                )
                ..setAttribute('data-nb-tab-id', tabId);
          final tabIndex = t;
          btn.onclick = ((web.MouseEvent _) => selectTab(tabIndex)).toJS;
          buttons.add(btn);
          bar.append(btn);

          final panel =
              createDiv(
                  className: t == activeIdx
                      ? 'nb-layout-tab-panel'
                      : 'nb-layout-tab-panel nb-layout-tab-hidden',
                )
                ..setAttribute('role', 'tabpanel')
                ..setAttribute('data-nb-tab-btn', tabId);
          final uids = <String>[
            for (var cIdx = spec.start; cIdx < spec.end; cIdx++)
              doc.cells[cIdx].uid,
          ];
          panelUids.add(uids);
          _mountCellRange(
            parent: panel,
            doc: doc,
            start: spec.start,
            end: spec.end,
            depth: depth + 2,
            newlyMountedMath: newlyMountedMath,
          );
          panels.add(panel);
          panelsWrap.append(panel);
        }

        wrap
          ..append(bar)
          ..append(panelsWrap);
        parent.append(wrap);

      default:
        final box = createDiv(className: 'nb-layout-${container.kind}');
        _mountCellRange(
          parent: box,
          doc: doc,
          start: start,
          end: end,
          depth: depth + 1,
          newlyMountedMath: newlyMountedMath,
        );
        parent.append(box);
    }
  }

  void _mountSingleCell({
    required web.HTMLElement parent,
    required NotebookDocument doc,
    required NotebookCell cell,
    required List<MathCellView> newlyMountedMath,
  }) {
    final isActive = cell.uid == _focusedUid;
    switch (cell) {
      case MarkdownCell():
        var mdView = _mdViews[cell.uid];
        if (mdView == null) {
          mdView = MarkdownCellView(
            cell: cell,
            document: doc,
            registry: client.registry,
            isEditing: isActive,
            onStartEdit: () => focusCell(cell.uid),
            onCommit: (src, {required bool advance}) async {
              await client.updateMarkdown(cell.uid, src);
              if (advance) {
                await _advanceFocusAfter(cell.uid);
              } else {
                focusCell(null);
              }
            },
            onInsertMathBelow: () => _insertBelow(cell.uid, isMath: true),
            onInsertTextBelow: () => _insertBelow(cell.uid, isMath: false),
            onMoveUp: () => _moveCellBy(cell.uid, -1),
            onMoveDown: () => _moveCellBy(cell.uid, 1),
            onDuplicate: () => _duplicateCell(cell.uid, isMath: false),
            onConvertToMath: () => _convertCell(cell.uid),
            onDelete: () => _deleteCell(cell.uid),
            onNavigateAnchor: navigateToAnchor,
          );
          _mdViews[cell.uid] = mdView;
        } else {
          mdView.update(cell, doc);
          mdView.setEditing(isActive);
        }
        parent.append(mdView.root);
        _attachDropTarget(mdView.root, cell.uid);

      case MathCell():
        var mathView = _mathViews[cell.uid];
        if (mathView == null) {
          mathView = MathCellView(
            cell: cell,
            env: doc.env,
            registry: client.registry,
            isFocused: isActive,
            initialPlotHeight: _plotHeights[cell.uid],
            onPlotHeightChanged: (h) => _plotHeights[cell.uid] = h,
            onFocus: () => focusCell(cell.uid),
            onRun: (src, {required bool advance, required bool approx}) async {
              await client.evalCell(src, uid: cell.uid, forceApprox: approx);
              if (advance) {
                await _advanceFocusAfter(cell.uid);
              } else {
                focusCell(cell.uid);
              }
            },
            onControlChanged: (key, value, {required recordUndo}) => client
                .updateControl(cell.uid, key, value, recordUndo: recordUndo),
            onInsertFollowUp: (call) =>
                _insertBelow(cell.uid, isMath: true, source: call),
            onInsertMathBelow: () => _insertBelow(cell.uid, isMath: true),
            onInsertTextBelow: () => _insertBelow(cell.uid, isMath: false),
            onMoveUp: () => _moveCellBy(cell.uid, -1),
            onMoveDown: () => _moveCellBy(cell.uid, 1),
            onDuplicate: () => _duplicateCell(cell.uid, isMath: true),
            onConvertToText: () => _convertCell(cell.uid),
            onDelete: () => _deleteCell(cell.uid),
            onBlurExit: () => focusCell(null),
          );
          _mathViews[cell.uid] = mathView;
          newlyMountedMath.add(mathView);
        } else {
          mathView.update(cell, doc.env, plotHeight: _plotHeights[cell.uid]);
          mathView.setFocused(isActive);
        }
        parent.append(mathView.root);
        _attachDropTarget(mathView.root, cell.uid);
    }
  }

  Future<void> _advanceFocusAfter(String uid) async {
    final idx = client.document.indexOfUid(uid);
    if (idx >= 0 && idx + 1 < client.document.cells.length) {
      focusCell(client.document.cells[idx + 1].uid);
    } else {
      final nextUid = await client.evalCell('');
      focusCell(nextUid);
    }
  }

  Future<void> _insertBelow(
    String uid, {
    required bool isMath,
    String source = '',
  }) async {
    final idx = client.document.indexOfUid(uid);
    final insertAt = idx >= 0 ? idx + 1 : client.document.cells.length;
    final nextUid = isMath
        ? await client.evalCell(source, index: insertAt)
        : await client.insertMarkdown(source, index: insertAt);
    focusCell(nextUid);
  }

  Future<void> _duplicateCell(String uid, {required bool isMath}) async {
    final idx = client.document.indexOfUid(uid);
    if (idx < 0) return;
    await _insertBelow(
      uid,
      isMath: isMath,
      source: client.document.cells[idx].source,
    );
  }

  Future<void> _moveCellBy(String uid, int delta) async {
    final idx = client.document.indexOfUid(uid);
    final dest = idx + delta;
    if (idx >= 0 && dest >= 0 && dest < client.document.cells.length) {
      await client.moveCell(uid, dest);
    }
  }

  Future<void> _convertCell(String uid) async {
    final nextUid = await client.convertCell(uid);
    focusCell(nextUid);
  }

  Future<void> _deleteCell(String uid) async {
    _focusedUid = null;
    await client.deleteCell(uid);
  }

  void _attachDropTarget(web.HTMLDivElement cellEl, String targetUid) {
    cellEl.ondragover = ((web.DragEvent e) {
      e.preventDefault();
      final rect = cellEl.getBoundingClientRect();
      final before = e.clientY < rect.top + rect.height * 0.5;
      cellEl.classList
        ..toggle('drag-over-top', before)
        ..toggle('drag-over-bottom', !before);
    }).toJS;
    cellEl.ondragleave = ((web.DragEvent _) {
      cellEl.classList
        ..remove('drag-over-top')
        ..remove('drag-over-bottom');
    }).toJS;
    cellEl.ondrop = ((web.DragEvent e) {
      e.preventDefault();
      final rect = cellEl.getBoundingClientRect();
      final before = e.clientY < rect.top + rect.height * 0.5;
      cellEl.classList
        ..remove('drag-over-top')
        ..remove('drag-over-bottom');
      final fromUid = e.dataTransfer?.getData('text/plain') ?? '';
      if (fromUid.isEmpty || fromUid == targetUid) return;
      final fromIdx = client.document.indexOfUid(fromUid);
      final targetIdx = client.document.indexOfUid(targetUid);
      if (fromIdx < 0 || targetIdx < 0) return;
      var dest = before ? targetIdx : targetIdx + 1;
      if (fromIdx < dest) dest--;
      if (dest != fromIdx) {
        unawaited(client.moveCell(fromUid, dest));
      }
    }).toJS;
  }

  void _attachOutsideClickBlur() {
    web.document.addEventListener(
      'mousedown',
      ((web.MouseEvent e) {
        if (_focusedUid == null) return;
        final target = e.target;
        if (target == null || !target.isA<web.Element>()) return;
        final el = target as web.Element;
        // Keep focus when clicking inside a cell, modal, drawer, header, or sidebar
        if (el.closest('.nb-cell') != null ||
            el.closest('.nb-ctrl-group') != null ||
            el.closest('.nb-find-bar') != null ||
            el.closest('.nb-modal') != null ||
            el.closest('.nb-right-sidebar') != null ||
            el.closest('.app-header') != null ||
            el.closest('.sidebar') != null ||
            el.closest('.nb-insert-divider') != null ||
            el.closest('.nb-bottom-add') != null) {
          return;
        }
        focusCell(null);
      }).toJS,
    );
  }

  void _appendAddCellButtons(web.HTMLElement target, int index) {
    final addMath = createButton(className: 'nb-insert-btn', text: '+ Math');
    addMath.onclick = ((web.MouseEvent _) async {
      final uid = await client.evalCell('', index: index);
      focusCell(uid);
    }).toJS;

    final sep = createSpan(className: 'nb-insert-sep', text: '·');

    final addText = createButton(className: 'nb-insert-btn', text: '+ Text');
    addText.onclick = ((web.MouseEvent _) async {
      final uid = await client.insertMarkdown('', index: index);
      focusCell(uid);
    }).toJS;

    target
      ..append(addMath)
      ..append(sep)
      ..append(addText);
  }

  web.HTMLDivElement _buildInsertDivider(int index) {
    final div = createDiv(className: 'nb-insert-divider');

    final actions = createDiv(className: 'nb-insert-actions');
    _appendAddCellButtons(actions, index);
    div.append(actions);
    return div;
  }

  web.HTMLDivElement _buildBottomAddBar(int index) {
    final bar = createDiv(className: 'nb-bottom-add');
    _appendAddCellButtons(bar, index);
    return bar;
  }

  web.HTMLDivElement _buildEmptyState() {
    final box = createDiv(className: 'nb-empty-state');

    final heading = createElement('h2', text: 'Symbolic Notebook');
    final sub = createElement(
      'p',
      text: 'Combine Markdown prose, native MathML, and live symbolic computation.',
    );

    final row = createDiv(className: 'nb-empty-actions');

    final startMath = createButton(className: 'btn btn-primary')
      ..innerHTML =
          '<span class="nb-tool-icon">${NbIcons.math}</span><span>New Math Cell</span>'
              .toJS;
    startMath.onclick = ((web.MouseEvent _) async {
      final uid = await client.evalCell('');
      focusCell(uid);
    }).toJS;

    final startText = createButton(className: 'btn btn-secondary')
      ..innerHTML =
          '<span class="nb-tool-icon">${NbIcons.text}</span><span>New Text Cell</span>'
              .toJS;
    startText.onclick = ((web.MouseEvent _) async {
      final uid = await client.insertMarkdown('');
      focusCell(uid);
    }).toJS;

    row
      ..append(startMath)
      ..append(startText);
    box
      ..append(heading)
      ..append(sub)
      ..append(row);

    final examplesSection = createElement(
      'section',
      className: 'nb-empty-examples',
    );
    examplesSection.append(
      createDiv(
        className: 'nb-empty-examples-heading',
        text: 'Example Notebooks',
      ),
    );

    final grid = createDiv(className: 'nb-empty-examples-grid');
    for (final ex in _examples) {
      final card = createButton(className: 'nb-empty-example-card');
      card.innerHTML =
          '<span class="nb-empty-example-cat">${escapeHtml(ex.category)}</span>'
                  '<span class="nb-empty-example-title">${escapeHtml(ex.title)}</span>'
                  '<span class="nb-empty-example-desc">${escapeHtml(ex.description)}</span>'
              .toJS;
      card.onclick = ((web.MouseEvent _) => onLoadExample?.call(ex)).toJS;
      grid.append(card);
    }
    examplesSection.append(grid);
    box.append(examplesSection);

    return box;
  }

  static const Set<String> _skipHighlightTags = {
    'MATH',
    'TEXTAREA',
    'INPUT',
    'SCRIPT',
    'STYLE',
    'SVG',
    'CANVAS',
  };

  void _applySearchHighlights({required bool scrollToActive}) {
    // Unwrap any previously injected highlight marks cleanly.
    final marks = root.querySelectorAll('mark.nb-find-mark');
    for (var i = marks.length - 1; i >= 0; i--) {
      final mark = marks.item(i);
      if (mark == null) continue;
      final parent = mark.parentNode;
      if (parent == null) continue;
      while (mark.firstChild != null) {
        parent.insertBefore(mark.firstChild!, mark);
      }
      parent.removeChild(mark);
      parent.normalize();
    }

    final query = _searchQuery;
    void applyToCell(String uid, web.Element cellEl, String containerSelector) {
      final isMatch = _searchMatchedUids.contains(uid);
      final isActive = uid == _searchActiveUid;
      cellEl.classList.toggle('nb-find-match', isMatch);
      cellEl.classList.toggle('nb-find-active', isActive);
      if (query.isNotEmpty && isMatch) {
        final container = cellEl.querySelector(containerSelector);
        if (container != null) {
          _highlightTextMatches(container, query, isActive: isActive);
        }
      }
    }

    for (final entry in _mathViews.entries) {
      applyToCell(entry.key, entry.value.root, '.nb-math-code-rest');
    }
    for (final entry in _mdViews.entries) {
      applyToCell(entry.key, entry.value.root, '.nb-md-prose');
    }

    if (scrollToActive && _searchActiveUid != null) {
      final target =
          _mathViews[_searchActiveUid!]?.root ??
          _mdViews[_searchActiveUid!]?.root;
      target?.scrollIntoView();
    }
  }

  void _highlightTextMatches(
    web.Element container,
    String query, {
    required bool isActive,
  }) {
    final textNodes = <web.Text>[];
    void collect(web.Node node) {
      if (node.nodeType == web.Node.TEXT_NODE) {
        textNodes.add(node as web.Text);
        return;
      }
      if (node.nodeType != web.Node.ELEMENT_NODE) return;
      final el = node as web.Element;
      if (_skipHighlightTags.contains(el.tagName.toUpperCase())) return;
      final children = el.childNodes;
      for (var i = 0; i < children.length; i++) {
        final child = children.item(i);
        if (child != null) collect(child);
      }
    }

    collect(container);
    if (textNodes.isEmpty) return;

    final starts = <int>[];
    final buf = StringBuffer();
    for (final node in textNodes) {
      starts.add(buf.length);
      buf.write(node.data);
    }
    final fullLower = buf.toString().toLowerCase();
    final queryLower = query.toLowerCase();
    if (queryLower.isEmpty) return;

    final ranges = <({int start, int end})>[];
    var searchFrom = 0;
    while (searchFrom <= fullLower.length - queryLower.length) {
      final idx = fullLower.indexOf(queryLower, searchFrom);
      if (idx < 0) break;
      ranges.add((start: idx, end: idx + queryLower.length));
      searchFrom = idx + queryLower.length;
    }
    if (ranges.isEmpty) return;

    final markClass = isActive
        ? 'nb-find-mark nb-find-mark-active'
        : 'nb-find-mark';
    for (var i = textNodes.length - 1; i >= 0; i--) {
      final node = textNodes[i];
      final nodeStart = starts[i];
      final text = node.data;
      final nodeEnd = nodeStart + text.length;
      final parent = node.parentNode;
      if (parent == null) continue;

      final local = <({int start, int end})>[];
      for (final r in ranges) {
        if (r.end <= nodeStart || r.start >= nodeEnd) continue;
        local.add((
          start: (r.start - nodeStart).clamp(0, text.length),
          end: (r.end - nodeStart).clamp(0, text.length),
        ));
      }
      if (local.isEmpty) continue;

      final frag = web.document.createDocumentFragment();
      var cursor = 0;
      for (final r in local) {
        if (r.start > cursor) {
          frag.append(
            web.document.createTextNode(text.substring(cursor, r.start)),
          );
        }
        frag.append(
          createElement(
            'mark',
            className: markClass,
            text: text.substring(r.start, r.end),
          ),
        );
        cursor = r.end;
      }
      if (cursor < text.length) {
        frag.append(web.document.createTextNode(text.substring(cursor)));
      }
      parent.replaceChild(frag, node);
    }
  }
}
