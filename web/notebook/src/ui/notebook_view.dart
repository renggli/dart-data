import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/html.dart';
import '../model/examples.dart';
import '../model/notebook.dart';
import '../worker/engine_client.dart';
import 'icons.dart';
import 'markdown_cell_view.dart';
import 'math_cell_view.dart';

/// Main document-first notebook canvas rendering ordered [MarkdownCell]s and
/// [MathCell]s in a centered `820px` editorial column.
///
/// Focus changes update only the affected cells in-place so plots never
/// flicker and scroll position stays stable.
final class NotebookView {
  new(this.client, {this.onFocusChanged, this.onLoadExample}) {
    root = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-document';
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
        prevMd.setEditing(false);
        if (draft != prevMd.cell.source) {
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
              '${doc.cells.map((c) => '${c is MathCell ? 'M' : 'T'}:${c.uid}').join(',')}';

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
      final banner = (web.document.createElement('div') as web.HTMLDivElement)
        ..className = 'nb-stale-banner';
      final msg = (web.document.createElement('span') as web.HTMLSpanElement)
        ..textContent =
            '$staleCount dependent cell${staleCount == 1 ? '' : 's'} out of date';
      _staleBannerMsg = msg;
      final btn =
          (web.document.createElement('button') as web.HTMLButtonElement)
            ..type = 'button'
            ..className = 'nb-stale-btn'
            ..textContent = 'Recompute stale';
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

    for (var i = 0; i < doc.cells.length; i++) {
      final cell = doc.cells[i];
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
                  final idx = client.document.indexOfUid(cell.uid);
                  if (idx >= 0 && idx + 1 < client.document.cells.length) {
                    focusCell(client.document.cells[idx + 1].uid);
                  } else {
                    final nextUid = await client.evalCell('');
                    focusCell(nextUid);
                  }
                } else {
                  focusCell(null);
                }
              },
              onInsertMathBelow: () async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.evalCell('', index: insertAt);
                focusCell(nextUid);
              },
              onInsertTextBelow: () async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.insertMarkdown(
                  '',
                  index: insertAt,
                );
                focusCell(nextUid);
              },
              onMoveUp: () async {
                final idx = client.document.indexOfUid(cell.uid);
                if (idx > 0) await client.moveCell(cell.uid, idx - 1);
              },
              onMoveDown: () async {
                final idx = client.document.indexOfUid(cell.uid);
                if (idx >= 0 && idx + 1 < client.document.cells.length) {
                  await client.moveCell(cell.uid, idx + 1);
                }
              },
              onDuplicate: () async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.insertMarkdown(
                  cell.source,
                  index: insertAt,
                );
                focusCell(nextUid);
              },
              onConvertToMath: () async {
                final nextUid = await client.convertCell(cell.uid);
                focusCell(nextUid);
              },
              onDelete: () async {
                _focusedUid = null;
                await client.deleteCell(cell.uid);
              },
            );
            _mdViews[cell.uid] = mdView;
          } else {
            mdView.update(cell, doc);
            mdView.setEditing(isActive);
          }
          root.append(mdView.root);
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
              onRun:
                  (src, {required bool advance, required bool approx}) async {
                    await client.evalCell(
                      src,
                      uid: cell.uid,
                      forceApprox: approx,
                    );
                    if (advance) {
                      final idx = client.document.indexOfUid(cell.uid);
                      if (idx >= 0 && idx + 1 < client.document.cells.length) {
                        focusCell(client.document.cells[idx + 1].uid);
                      } else {
                        final nextUid = await client.evalCell('');
                        focusCell(nextUid);
                      }
                    } else {
                      focusCell(cell.uid);
                    }
                  },
              onControlChanged: (key, value, {required recordUndo}) => client
                  .updateControl(cell.uid, key, value, recordUndo: recordUndo),
              onInsertFollowUp: (call) async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.evalCell(call, index: insertAt);
                focusCell(nextUid);
              },
              onInsertMathBelow: () async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.evalCell('', index: insertAt);
                focusCell(nextUid);
              },
              onInsertTextBelow: () async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.insertMarkdown(
                  '',
                  index: insertAt,
                );
                focusCell(nextUid);
              },
              onMoveUp: () async {
                final idx = client.document.indexOfUid(cell.uid);
                if (idx > 0) await client.moveCell(cell.uid, idx - 1);
              },
              onMoveDown: () async {
                final idx = client.document.indexOfUid(cell.uid);
                if (idx >= 0 && idx + 1 < client.document.cells.length) {
                  await client.moveCell(cell.uid, idx + 1);
                }
              },
              onDuplicate: () async {
                final idx = client.document.indexOfUid(cell.uid);
                final insertAt = idx >= 0
                    ? idx + 1
                    : client.document.cells.length;
                final nextUid = await client.evalCell(
                  cell.source,
                  index: insertAt,
                );
                focusCell(nextUid);
              },
              onConvertToText: () async {
                final nextUid = await client.convertCell(cell.uid);
                focusCell(nextUid);
              },
              onDelete: () async {
                _focusedUid = null;
                await client.deleteCell(cell.uid);
              },
              onBlurExit: () => focusCell(null),
            );
            _mathViews[cell.uid] = mathView;
            newlyMountedMath.add(mathView);
          } else {
            mathView.update(cell, doc.env, plotHeight: _plotHeights[cell.uid]);
            mathView.setFocused(isActive);
          }
          root.append(mathView.root);
          _attachDropTarget(mathView.root, cell.uid);
      }

      if (i + 1 < doc.cells.length) {
        root.append(_buildInsertDivider(i + 1));
      }
    }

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

  web.HTMLDivElement _buildInsertDivider(int index) {
    final div = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-insert-divider';

    final actions = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-insert-actions';

    final addMath =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'nb-insert-btn'
          ..textContent = '+ Math';
    addMath.onclick = ((web.MouseEvent _) async {
      final uid = await client.evalCell('', index: index);
      focusCell(uid);
    }).toJS;

    final sep = (web.document.createElement('span') as web.HTMLSpanElement)
      ..className = 'nb-insert-sep'
      ..textContent = '·';

    final addText =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'nb-insert-btn'
          ..textContent = '+ Text';
    addText.onclick = ((web.MouseEvent _) async {
      final uid = await client.insertMarkdown('', index: index);
      focusCell(uid);
    }).toJS;

    actions
      ..append(addMath)
      ..append(sep)
      ..append(addText);
    div.append(actions);
    return div;
  }

  web.HTMLDivElement _buildBottomAddBar(int index) {
    final bar = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-bottom-add';

    final addMath =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'nb-insert-btn'
          ..textContent = '+ Math';
    addMath.onclick = ((web.MouseEvent _) async {
      final uid = await client.evalCell('', index: index);
      focusCell(uid);
    }).toJS;

    final sep = (web.document.createElement('span') as web.HTMLSpanElement)
      ..className = 'nb-insert-sep'
      ..textContent = '·';

    final addText =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'nb-insert-btn'
          ..textContent = '+ Text';
    addText.onclick = ((web.MouseEvent _) async {
      final uid = await client.insertMarkdown('', index: index);
      focusCell(uid);
    }).toJS;

    bar
      ..append(addMath)
      ..append(sep)
      ..append(addText);
    return bar;
  }

  web.HTMLDivElement _buildEmptyState() {
    final box = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-empty-state';

    final heading = (web.document.createElement('h2') as web.HTMLHeadingElement)
      ..textContent = 'Symbolic Notebook';
    final sub = (web.document.createElement('p') as web.HTMLParagraphElement)
      ..textContent =
          'Combine Markdown prose, native MathML, and live symbolic computation.';

    final row = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-empty-actions';

    final startMath =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'btn btn-primary'
          ..innerHTML =
              '<span class="nb-tool-icon">${NbIcons.math}</span><span>New Math Cell</span>'
                  .toJS;
    startMath.onclick = ((web.MouseEvent _) async {
      final uid = await client.evalCell('');
      focusCell(uid);
    }).toJS;

    final startText =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'btn btn-secondary'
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

    final examplesSection =
        (web.document.createElement('section') as web.HTMLElement)
          ..className = 'nb-empty-examples';
    examplesSection.append(
      (web.document.createElement('div') as web.HTMLDivElement)
        ..className = 'nb-empty-examples-heading'
        ..textContent = 'Example Notebooks',
    );

    final grid = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-empty-examples-grid';
    for (final ex in _examples) {
      final card =
          (web.document.createElement('button') as web.HTMLButtonElement)
            ..type = 'button'
            ..className = 'nb-empty-example-card';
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
        final mark = (web.document.createElement('mark') as web.HTMLElement)
          ..className = markClass
          ..textContent = text.substring(r.start, r.end);
        frag.append(mark);
        cursor = r.end;
      }
      if (cursor < text.length) {
        frag.append(web.document.createTextNode(text.substring(cursor)));
      }
      parent.replaceChild(frag, node);
    }
  }
}
