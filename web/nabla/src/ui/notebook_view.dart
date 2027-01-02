import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../../../shared/html.dart';
import '../../../shared/utils.dart';
import '../language/markdown.dart';
import '../model/examples.dart';
import '../model/notebook.dart';
import '../model/value.dart';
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
  new(
    this.client, {
    this.onFocusChanged,
    this.onLoadExample,
    this.onInstallApp,
    bool initialLoading = false,
    web.HTMLDivElement? existingRoot,
  }) : _loading = initialLoading {
    if (existingRoot != null) {
      root = existingRoot;
      if (_loading &&
          client.document.cells.isEmpty &&
          root.querySelector('.nb-loading-state') != null) {
        _mountedSignature = '__loading__';
      }
    } else {
      root = createDiv(className: 'nb-document');
    }
    _attachOutsideClickBlur();
    _attachPinnedScrollGuard();
    _pinnedResizeJs = ((web.Event _) => syncPinnedLayout()).toJS;
    web.window.addEventListener('resize', _pinnedResizeJs);
    render();
  }

  final EngineClient client;
  final void Function()? onFocusChanged;
  final void Function(NotebookExample example)? onLoadExample;
  final Future<void> Function()? onInstallApp;
  late final web.HTMLDivElement root;

  bool _loading;
  bool _canInstall = false;
  List<NotebookExample> _examples = const [];
  String? _focusedUid;
  String? _mountedSignature;
  web.HTMLSpanElement? _staleBannerMsg;
  final Map<String, MathCellView> _mathViews = {};
  final Map<String, MarkdownCellView> _mdViews = {};
  final Map<String, double> _plotHeights = {};
  String _searchQuery = '';
  String _emptyFilterQuery = '';
  Set<String> _searchMatchedUids = const {};
  String? _searchActiveUid;
  web.HTMLElement? _pinnedScroller;
  JSFunction? _pinnedScrollJs;
  JSFunction? _pinnedCancelGuardJs;
  JSFunction? _pinnedResizeJs;
  web.ResizeObserver? _pinnedResizeObserver;
  final Set<web.HTMLDivElement> _observedPinnedEls = {};
  List<({web.HTMLDivElement el, double top})> _activePinned = const [];
  bool _stuckSyncScheduled = false;
  double? _pinnedGuardScrollTop;
  int _pinnedGuardToken = 0;
  bool _pointerDown = false;
  String? _pendingBlurUid;

  /// UID of the currently focused cell, or `null` when no cell is focused.
  String? get focusedUid => _focusedUid;

  bool get _isPresentationMode =>
      web.document.body?.classList.contains('nb-presentation-mode') ?? false;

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

  /// Filters the curated notebook cards displayed on the empty home page.
  ///
  /// Matches case-insensitively across title, category, description, and id
  /// using space-separated terms where every term must match. Returns the
  /// matched count and total available notebook count.
  ({int matched, int total}) filterEmptyNotebooks(String query) {
    _emptyFilterQuery = query;
    return _applyEmptyNotebookFilter();
  }

  /// Toggles the initial/transition loading state shown instead of the empty
  /// home view while a notebook is being hydrated or fetched.
  void setLoading(bool loading) {
    if (_loading == loading) return;
    _loading = loading;
    if (client.document.cells.isEmpty) {
      render();
    }
  }

  /// Whether any curated example notebooks are loaded for the empty home page.
  bool get hasExamples => _examples.isNotEmpty;

  /// Updates the curated notebooks displayed on the empty-notebook view.
  void setExamples(List<NotebookExample> examples) {
    _examples = examples;
    if (client.document.cells.isEmpty && !_loading) {
      render();
    }
  }

  /// Controls whether the direct app-install button is shown on the start page.
  void setCanInstall(bool canInstall) {
    if (_canInstall == canInstall) return;
    _canInstall = canInstall;
    final installBtn = root.querySelector('.nb-empty-install-btn');
    if (installBtn != null && installBtn.isA<web.HTMLElement>()) {
      setHidden(installBtn as web.HTMLElement, !canInstall);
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

  /// Scrolls to [uid] and focuses it for editing (scroll-only in Presentation
  /// mode).
  void scrollToAndFocusCell(String uid) {
    if (!_isPresentationMode) {
      focusCell(uid);
    }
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

    target.scrollIntoView();
    flashElement(target.closest('.nb-cell') ?? target);
    return true;
  }

  /// Moves focus to the adjacent cell by [delta] (`-1` previous, `+1` next),
  /// scrolling it into view. No-op in Presentation mode.
  void focusAdjacentCell(int delta) {
    if (_isPresentationMode) return;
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

  /// Evaluates the currently focused cell, returning `false` when no compatible
  /// cell is focused.
  Future<bool> evaluateFocusedCell({bool approximate = false}) async {
    final uid = _focusedUid;
    if (uid == null) return false;
    final mathView = _mathViews[uid];
    if (mathView != null) {
      await client.evaluateCell(
        mathView.currentSource,
        uid: uid,
        forceApproximate: approximate,
      );
      focusCell(uid);
      return true;
    }
    final mdView = _mdViews[uid];
    if (mdView != null && !approximate) {
      await client.updateMarkdown(uid, mdView.currentSource);
      focusCell(null);
      return true;
    }
    return false;
  }

  /// Inserts a new math or text cell immediately below the focused cell, or
  /// appends it to the end when no cell is focused.
  Future<void> insertCellBelowFocused({required bool isMath}) async {
    final uid = _focusedUid;
    if (uid != null) {
      await _insertBelow(uid, isMath: isMath);
      return;
    }
    final nextUid = isMath
        ? await client.evaluateCell('')
        : await client.insertMarkdown('');
    focusCell(nextUid);
  }

  /// Duplicates the currently focused cell, returning `false` if none is
  /// focused.
  Future<bool> duplicateFocusedCell() async {
    final uid = _focusedUid;
    if (uid == null) return false;
    final cell = client.document.cellByUid(uid);
    if (cell == null) return false;
    await _duplicateCell(uid, isMath: cell is MathCell);
    return true;
  }

  /// Converts the currently focused cell between Math and Text, returning
  /// `false` if none is focused.
  Future<bool> convertFocusedCell() async {
    final uid = _focusedUid;
    if (uid == null) return false;
    await _convertCell(uid);
    return true;
  }

  /// Deletes the currently focused cell, returning `false` if none is focused.
  Future<bool> deleteFocusedCell() async {
    final uid = _focusedUid;
    if (uid == null) return false;
    await _deleteCell(uid);
    return true;
  }

  /// Copies the canonical result or LaTeX output of the focused math cell,
  /// returning the copied text or `null` when unavailable.
  String? copyFocusedResult({required bool latex}) {
    final uid = _focusedUid;
    if (uid == null) return null;
    final cell = client.document.cellByUid(uid);
    if (cell is! MathCell) return null;
    final value = cell.value;
    if (value == null ||
        value is PlotValue ||
        value is ErrorValue ||
        (value is InfoValue && value.message.isEmpty) ||
        (value is StringValue && value.value.isEmpty)) {
      return null;
    }
    final text = latex ? value.toLatex() : value.toCanonicalText();
    copyToClipboard(text);
    return text;
  }

  /// Reorders the currently focused cell up (`delta = -1`) or down
  /// (`delta = +1`), preserving focus on the moved cell. No-op in Presentation
  /// mode.
  Future<void> moveFocusedCell(int delta) async {
    if (_isPresentationMode) return;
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
  /// recreating WebGL plots. Any unsaved Markdown or Math draft on the
  /// previously focused cell is committed automatically.
  void focusCell(String? uid, {bool moveToEnd = true, int? caretOffset}) {
    if (uid != null && _isPresentationMode) return;
    _pendingBlurUid = null;
    final prevUid = _focusedUid;
    if (prevUid == uid) {
      if (uid != null) {
        _mathViews[uid]?.focusEditor(
          moveToEnd: moveToEnd,
          caretOffset: caretOffset,
        );
        _mdViews[uid]?.focusEditor(moveToEnd: moveToEnd);
      }
      return;
    }

    // Commit unsaved Markdown and Math edits cleanly when leaving a cell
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
      final prevMath = _mathViews[prevUid];
      if (prevMath != null && prevMath.isFocused) {
        final draft = prevMath.currentSource;
        final changed = draft != prevMath.cell.source;
        prevMath.setFocused(false);
        if (changed) {
          unawaited(client.evaluateCell(draft, uid: prevUid));
        }
      }
    }

    _focusedUid = uid;

    if (uid != null) {
      final nextMath = _mathViews[uid];
      final nextMd = _mdViews[uid];
      if (nextMath != null) {
        nextMath.setFocused(
          true,
          focusInput: true,
          moveToEnd: moveToEnd,
          caretOffset: caretOffset,
        );
      } else if (nextMd != null) {
        nextMd.setEditing(true, focusInput: true, moveToEnd: moveToEnd);
      } else {
        // Cell not yet mounted in DOM; fall back to full sync.
        render(focusEditorUid: uid, moveToEnd: moveToEnd);
        onFocusChanged?.call();
        return;
      }
    }

    syncPinnedLayout();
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

    final staleCount = doc.cells.where((c) => c.stale).length;

    final nextSignature = doc.cells.isEmpty
        ? (_loading ? '__loading__' : '')
        : '${staleCount > 0 ? 'S' : ''}|'
              '${doc.cells.map((c) => '${c is MathCell ? 'M' : 'T'}:${c.uid}').join(',')}';

    if (doc.cells.isEmpty && _loading && _mountedSignature == '__loading__') {
      return;
    }

    // Update mounted views in-place when structure hasn't changed so live
    // slider drags, formula inputs, and WebGL plots never lose DOM state.
    if (doc.cells.isNotEmpty && nextSignature == _mountedSignature) {
      final scroller = root.closest('.nb-main') as web.HTMLElement?;
      final scrollAnchor =
          focusEditorUid == null && scroller != null && scroller.scrollTop > 0.5
          ? _captureScrollAnchor(scroller)
          : null;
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
              ?..update(
                cell,
                doc.environment,
                plotHeight: _plotHeights[cell.uid],
              )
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
      syncPinnedLayout();
      if (scroller != null && scrollAnchor != null) {
        _restoreScrollAnchor(scroller, scrollAnchor);
      }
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
        trackAction(ActionType.button, 'recompute_stale', group: 'execution');
        client.recomputeStale();
      }).toJS;
      banner
        ..append(msg)
        ..append(btn);
      root.append(banner);
    }

    if (doc.cells.isEmpty) {
      root.append(_loading ? _buildLoadingState() : _buildEmptyState());
      if (!_loading && _emptyFilterQuery.trim().isNotEmpty) {
        _applyEmptyNotebookFilter();
      }
      syncPinnedLayout();
      return;
    }

    root.append(_buildInsertDivider(0));

    final newlyMountedMath = <MathCellView>[];
    for (var i = 0; i < doc.cells.length; i++) {
      _mountSingleCell(
        parent: root,
        doc: doc,
        cell: doc.cells[i],
        newlyMountedMath: newlyMountedMath,
      );
      if (i + 1 < doc.cells.length) {
        root.append(_buildInsertDivider(i + 1));
      }
    }

    // Stable, always-visible footer actions to append a new cell
    root.append(_buildBottomAddBar(doc.cells.length));

    for (final mv in newlyMountedMath) {
      mv.resizeRenderables();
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
    syncPinnedLayout();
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
            onMoveUp: () => _moveCellBy(cell.uid, -1),
            onMoveDown: () => _moveCellBy(cell.uid, 1),
            onDuplicate: () => _duplicateCell(cell.uid, isMath: false),
            onConvertToMath: () => _convertCell(cell.uid),
            onDelete: () => _deleteCell(cell.uid),
            onEditorBlur: (e) => _handleEditorBlur(cell.uid, e),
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
            environment: doc.environment,
            registry: client.registry,
            isFocused: isActive,
            initialPlotHeight: _plotHeights[cell.uid],
            onPlotHeightChanged: (h) => _plotHeights[cell.uid] = h,
            onFocus: ({int? caretOffset}) =>
                focusCell(cell.uid, caretOffset: caretOffset),
            onRun:
                (
                  src, {
                  required bool advance,
                  required bool approximate,
                }) async {
                  await client.evaluateCell(
                    src,
                    uid: cell.uid,
                    forceApproximate: approximate,
                  );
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
            onMoveUp: () => _moveCellBy(cell.uid, -1),
            onMoveDown: () => _moveCellBy(cell.uid, 1),
            onDuplicate: () => _duplicateCell(cell.uid, isMath: true),
            onConvertToText: () => _convertCell(cell.uid),
            onDelete: () => _deleteCell(cell.uid),
            onBlurExit: () => focusCell(null),
            onEditorBlur: (e) => _handleEditorBlur(cell.uid, e),
            onUpdateFlags: ({hideCode, hideOutput, pinned}) => unawaited(
              client.updateCellFlags(
                cell.uid,
                hideCode: hideCode,
                hideOutput: hideOutput,
                pinned: pinned,
              ),
            ),
          );
          _mathViews[cell.uid] = mathView;
          newlyMountedMath.add(mathView);
        } else {
          mathView.update(
            cell,
            doc.environment,
            plotHeight: _plotHeights[cell.uid],
          );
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
      final nextUid = await client.evaluateCell('');
      focusCell(nextUid);
    }
  }

  Future<void> _insertBelow(
    String uid, {
    required bool isMath,
    String source = '',
    bool hideCode = false,
    bool hideOutput = false,
    bool pinned = false,
  }) async {
    final idx = client.document.indexOfUid(uid);
    final insertAt = idx >= 0 ? idx + 1 : client.document.cells.length;
    final nextUid = isMath
        ? await client.evaluateCell(
            source,
            index: insertAt,
            hideCode: hideCode,
            hideOutput: hideOutput,
            pinned: pinned,
          )
        : await client.insertMarkdown(source, index: insertAt);
    focusCell(nextUid);
  }

  Future<void> _duplicateCell(String uid, {required bool isMath}) async {
    final idx = client.document.indexOfUid(uid);
    if (idx < 0) return;
    final existing = client.document.cells[idx];
    if (isMath && existing is MathCell) {
      await _insertBelow(
        uid,
        isMath: true,
        source: existing.source,
        hideCode: existing.hideCode,
        hideOutput: existing.hideOutput,
        pinned: existing.pinned,
      );
    } else {
      await _insertBelow(uid, isMath: isMath, source: existing.source);
    }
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
      if (_isPresentationMode) return;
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
        trackAction(ActionType.action, 'reorder_cell', group: 'cell');
        unawaited(client.moveCell(fromUid, dest));
      }
    }).toJS;
  }

  static bool _keepsCellFocus(web.Element? el) =>
      el != null &&
      el.closest('.nb-palette, .modal-backdrop, .nb-find-bar') != null;

  void _handleEditorBlur(String uid, web.FocusEvent e) {
    if (_focusedUid != uid) return;
    final rel = e.relatedTarget;
    if (rel != null &&
        rel.isA<web.Element>() &&
        _keepsCellFocus(rel as web.Element)) {
      return;
    }
    if (_pointerDown) {
      // Defer collapsing until pointer release so layout shifts cannot steal
      // the pending click target.
      _pendingBlurUid = uid;
      return;
    }
    focusCell(null);
  }

  void _finishPointerBlur() {
    _pointerDown = false;
    final pending = _pendingBlurUid;
    if (pending == null) return;
    _pendingBlurUid = null;
    Timer.run(() {
      if (_focusedUid != pending) return;
      final active = web.document.activeElement;
      if (active != null &&
          active.isA<web.Element>() &&
          (_keepsCellFocus(active) || active.closest('.nb-editor') != null)) {
        return;
      }
      focusCell(null);
    });
  }

  void _attachOutsideClickBlur() {
    web.document.addEventListener(
      'mousedown',
      ((web.MouseEvent _) {
        _pointerDown = true;
      }).toJS,
      true.toJS,
    );
    web.window.addEventListener(
      'mouseup',
      ((web.MouseEvent _) => _finishPointerBlur()).toJS,
      true.toJS,
    );
    web.window.addEventListener(
      'pointercancel',
      ((web.Event _) => _finishPointerBlur()).toJS,
      true.toJS,
    );
    web.window.addEventListener(
      'blur',
      ((web.Event _) {
        _pointerDown = false;
      }).toJS,
    );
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
            el.closest('.nb-palette') != null ||
            el.closest('.modal-backdrop') != null ||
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
      trackAction(ActionType.button, 'insert_math_cell', group: 'cell');
      final uid = await client.evaluateCell('', index: index);
      focusCell(uid);
    }).toJS;

    final sep = createSpan(className: 'nb-insert-sep', text: '·');

    final addText = createButton(className: 'nb-insert-btn', text: '+ Text');
    addText.onclick = ((web.MouseEvent _) async {
      trackAction(ActionType.button, 'insert_text_cell', group: 'cell');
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

  web.HTMLDivElement _buildLoadingState() {
    final box = createDiv(className: 'nb-loading-state')
      ..setAttribute('role', 'status')
      ..setAttribute('aria-live', 'polite');
    final spinner = createSpan(className: 'nb-loading-spinner')
      ..setAttribute('aria-hidden', 'true');
    final label = createSpan(text: 'Loading notebook…');
    box
      ..append(spinner)
      ..append(label);
    return box;
  }

  web.HTMLDivElement _buildEmptyState() {
    final box = createDiv(className: 'nb-empty-state');

    final heading = createElement('h2', text: 'Nabla');
    final sub = createElement(
      'p',
      text: 'Combine Markdown prose, live symbolic computation, interactive controls, and 2D/3D visualization.',
    );

    final row = createDiv(className: 'nb-empty-actions');

    final startMath = createButton(className: 'btn btn-primary')
      ..innerHTML =
          '<span class="nb-tool-icon">${NablaIcons.math}</span><span>New Math Cell</span>'
              .toJS;
    startMath.onclick = ((web.MouseEvent _) async {
      trackAction(ActionType.button, 'new_math_cell', group: 'cell');
      final uid = await client.evaluateCell('');
      focusCell(uid);
    }).toJS;

    final startText = createButton(className: 'btn btn-secondary')
      ..innerHTML =
          '<span class="nb-tool-icon">${NablaIcons.text}</span><span>New Text Cell</span>'
              .toJS;
    startText.onclick = ((web.MouseEvent _) async {
      trackAction(ActionType.button, 'new_text_cell', group: 'cell');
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

    final presentations = [
      for (final ex in _examples)
        if (ex.presentation) ex,
    ];
    final examples = [
      for (final ex in _examples)
        if (!ex.presentation) ex,
    ];

    if (presentations.isNotEmpty) {
      box.append(
        _buildNotebookGallerySection(
          heading: 'Interactive Presentations',
          items: presentations,
          isPresentation: true,
        ),
      );
    }

    if (examples.isNotEmpty) {
      box.append(
        _buildNotebookGallerySection(
          heading: 'Example Notebooks',
          items: examples,
          isPresentation: false,
        ),
      );
    }

    final noMatches = createElement(
      'p',
      className: 'nb-empty-no-matches',
      text: 'No matching notebooks.',
    );
    setHidden(noMatches, true);
    box
      ..append(noMatches)
      ..append(_buildEmptyFooter());
    return box;
  }

  web.HTMLElement _buildEmptyFooter() {
    final footer = createElement('footer', className: 'nb-empty-footer');

    final attribution = createElement('p', className: 'nb-empty-footer-copy')
      ..innerHTML =
          'Built with <a href="../">Dart Data</a> · '
                  'Copyright © <a href="https://www.lukas-renggli.ch" target="_blank" rel="noopener">Lukas Renggli</a> &amp; contributors · '
                  '<a href="https://github.com/renggli/dart-data/blob/main/LICENSE" target="_blank" rel="noopener">MIT License</a>'
              .toJS;

    final links = createDiv(className: 'nb-empty-footer-links');
    final installBtn = createButton(
      className: 'nb-empty-install-btn',
      text: 'Install Nabla',
    );
    setHidden(installBtn, !_canInstall);
    installBtn.onclick = ((web.MouseEvent _) {
      trackAction(ActionType.button, 'install_app', group: 'app');
      unawaited(onInstallApp?.call());
    }).toJS;

    final homeLink = createElement('a', text: 'Library Overview')
      ..setAttribute('href', '../');
    final sourceLink = createElement('a', text: 'GitHub')
      ..setAttribute('href', 'https://github.com/renggli/dart-data')
      ..setAttribute('target', '_blank')
      ..setAttribute('rel', 'noopener');

    links
      ..append(installBtn)
      ..append(homeLink)
      ..append(sourceLink);

    footer
      ..append(attribution)
      ..append(links);
    return footer;
  }

  web.HTMLElement _buildNotebookGallerySection({
    required String heading,
    required List<NotebookExample> items,
    required bool isPresentation,
  }) {
    final section = createElement(
      'section',
      className: isPresentation
          ? 'nb-empty-examples nb-empty-presentations'
          : 'nb-empty-examples',
    );
    section.append(
      createDiv(className: 'nb-empty-examples-heading', text: heading),
    );

    final grid = createDiv(className: 'nb-empty-examples-grid');
    for (final ex in items) {
      final card =
          createElement(
              'a',
              className: isPresentation
                  ? 'nb-empty-example-card nb-empty-presentation-card'
                  : 'nb-empty-example-card',
            ) as web.HTMLAnchorElement
            ..setAttribute('href', ex.openUrl)
            ..setAttribute('data-example-id', ex.id);
      final metaHtml = isPresentation
          ? '<span class="nb-empty-example-meta">'
                '<span class="nb-empty-example-cat">${escapeHtml(ex.category)}</span>'
                '<span class="nb-empty-presentation-badge">Presentation</span>'
                '</span>'
          : '<span class="nb-empty-example-cat">${escapeHtml(ex.category)}</span>';
      card.innerHTML =
          '$metaHtml'
                  '<span class="nb-empty-example-title">${escapeHtml(ex.title)}</span>'
                  '<span class="nb-empty-example-desc">${escapeHtml(ex.description)}</span>'
              .toJS;
      card.onclick = ((web.MouseEvent event) {
        if (event.defaultPrevented ||
            event.button != 0 ||
            event.ctrlKey ||
            event.metaKey ||
            event.shiftKey ||
            event.altKey) {
          return;
        }
        final onLoad = onLoadExample;
        if (onLoad == null) return;
        event.preventDefault();
        onLoad(ex);
      }).toJS;
      grid.append(card);
    }
    section.append(grid);
    return section;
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

  void _unwrapFindMarks(web.Element container) {
    final marks = container.querySelectorAll('mark.nb-find-mark');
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
  }

  ({int matched, int total}) _applyEmptyNotebookFilter() {
    final total = _examples.length;
    final emptyState = root.querySelector('.nb-empty-state');
    final trimmed = _emptyFilterQuery.trim().toLowerCase();
    final terms = trimmed.isEmpty
        ? const <String>[]
        : trimmed.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final byId = {for (final ex in _examples) ex.id: ex};

    bool matchesExample(NotebookExample ex) {
      if (terms.isEmpty) return true;
      final haystack = '${ex.title} ${ex.category} ${ex.description} ${ex.id}'
          .toLowerCase();
      return terms.every(haystack.contains);
    }

    if (emptyState == null) {
      final matched = terms.isEmpty
          ? total
          : _examples.where(matchesExample).length;
      return (matched: matched, total: total);
    }

    _unwrapFindMarks(emptyState);
    var matched = 0;
    final sections = emptyState.querySelectorAll('.nb-empty-examples');
    for (var s = 0; s < sections.length; s++) {
      final section = sections.item(s);
      if (section == null || !section.isA<web.HTMLElement>()) continue;
      final sectionEl = section as web.HTMLElement;
      final cards = sectionEl.querySelectorAll('.nb-empty-example-card');
      var sectionVisible = 0;
      for (var i = 0; i < cards.length; i++) {
        final node = cards.item(i);
        if (node == null || !node.isA<web.HTMLElement>()) continue;
        final card = node as web.HTMLElement;
        final id = card.getAttribute('data-example-id');
        final ex = id == null ? null : byId[id];
        final isMatch = ex != null
            ? matchesExample(ex)
            : terms.every((card.textContent ?? '').toLowerCase().contains);
        setHidden(card, !isMatch);
        if (isMatch) {
          sectionVisible++;
          matched++;
          if (terms.isNotEmpty) {
            for (final sel in const [
              '.nb-empty-example-cat',
              '.nb-empty-example-title',
              '.nb-empty-example-desc',
            ]) {
              final target = card.querySelector(sel);
              if (target != null) {
                _highlightTextTerms(target, terms, isActive: false);
              }
            }
          }
        }
      }
      setHidden(sectionEl, sectionVisible == 0);
    }

    final noMatches = emptyState.querySelector('.nb-empty-no-matches');
    if (noMatches != null && noMatches.isA<web.HTMLElement>()) {
      setHidden(
        noMatches as web.HTMLElement,
        terms.isEmpty || matched > 0 || total == 0,
      );
    }
    return (matched: matched, total: total);
  }

  void _applySearchHighlights({required bool scrollToActive}) {
    // Unwrap any previously injected highlight marks cleanly.
    _unwrapFindMarks(root);

    final query = _searchQuery;
    void applyToCell(String uid, web.Element cellEl, String containerSelector) {
      final isMatch = _searchMatchedUids.contains(uid);
      final isActive = uid == _searchActiveUid;
      cellEl.classList.toggle('nb-find-match', isMatch);
      cellEl.classList.toggle('nb-find-active', isActive);
      if (query.isNotEmpty && isMatch) {
        final container = cellEl.querySelector(containerSelector);
        if (container != null) {
          _highlightTextTerms(container, [
            query.toLowerCase(),
          ], isActive: isActive);
        }
      }
    }

    for (final entry in _mathViews.entries) {
      final view = entry.value;
      final wasMatch = view.root.classList.contains('nb-find-match');
      applyToCell(entry.key, view.root, '.nb-math-code-rest');
      final isNowMatch = view.root.classList.contains('nb-find-match');
      if (wasMatch != isNowMatch && view.cell.hideCode && !view.isFocused) {
        view.resizeRenderables();
      }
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

  void _highlightTextTerms(
    web.Element container,
    List<String> lowerTerms, {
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
    final rawRanges = <({int start, int end})>[];
    for (final term in lowerTerms) {
      if (term.isEmpty) continue;
      var searchFrom = 0;
      while (searchFrom <= fullLower.length - term.length) {
        final idx = fullLower.indexOf(term, searchFrom);
        if (idx < 0) break;
        rawRanges.add((start: idx, end: idx + term.length));
        searchFrom = idx + term.length;
      }
    }
    if (rawRanges.isEmpty) return;
    rawRanges.sort((a, b) => a.start.compareTo(b.start));
    final ranges = <({int start, int end})>[];
    for (final r in rawRanges) {
      if (ranges.isNotEmpty && r.start <= ranges.last.end) {
        final prev = ranges.removeLast();
        ranges.add((
          start: prev.start,
          end: r.end > prev.end ? r.end : prev.end,
        ));
      } else {
        ranges.add(r);
      }
    }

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

  /// Recomputes sticky stacking offsets (`--nb-pin-top`, `--nb-pin-z`),
  /// `--nb-pinned-stack-height`, and stuck-state classes across all pinned
  /// math cells in document order.
  void syncPinnedLayout() {
    final scroller = root.closest('.nb-main') as web.HTMLElement?;
    if (scroller != _pinnedScroller) {
      if (_pinnedScrollJs != null) {
        if (_pinnedScroller != null) {
          _pinnedScroller!.removeEventListener('scroll', _pinnedScrollJs);
        } else {
          web.window.removeEventListener('scroll', _pinnedScrollJs);
        }
      }
      if (_pinnedCancelGuardJs != null && _pinnedScroller != null) {
        _pinnedScroller!.removeEventListener('wheel', _pinnedCancelGuardJs);
        _pinnedScroller!.removeEventListener('touchmove', _pinnedCancelGuardJs);
      }
      _pinnedScroller = scroller;
      _pinnedScrollJs ??= ((web.Event _) => _scheduleStuckSync()).toJS;
      final target = scroller ?? web.window as web.EventTarget;
      target.addEventListener('scroll', _pinnedScrollJs);
      if (scroller != null) {
        _pinnedCancelGuardJs ??= ((web.Event _) {
          _pinnedGuardScrollTop = null;
        }).toJS;
        final passiveOpts = web.AddEventListenerOptions(passive: true);
        scroller
          ..addEventListener('wheel', _pinnedCancelGuardJs, passiveOpts)
          ..addEventListener('touchmove', _pinnedCancelGuardJs, passiveOpts);
      }
    }

    final mobile = isMobileViewport();
    final participating = <web.HTMLDivElement>[];
    final participatingSet = <web.HTMLDivElement>{};

    for (final cell in client.document.cells) {
      if (cell is! MathCell) continue;
      final view = _mathViews[cell.uid];
      if (view == null) continue;
      final el = view.root;
      final h = el.getBoundingClientRect().height;
      final measured = h > 0 ? h : el.offsetHeight.toDouble();
      final isParticipating =
          cell.pinned && cell.uid != _focusedUid && !mobile && measured > 0;
      if (isParticipating) {
        participating.add(el);
        participatingSet.add(el);
      } else {
        el.style
          ..removeProperty('--nb-pin-top')
          ..removeProperty('--nb-pin-z');
        el.classList
          ..remove('nb-pinned-stuck')
          ..remove('nb-pinned-stuck-tail');
      }
    }

    if (participating.isNotEmpty) {
      _pinnedResizeObserver ??= web.ResizeObserver(
        ((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver _) {
          syncPinnedLayout();
        }).toJS,
      );
    }
    if (_pinnedResizeObserver != null) {
      for (final prev in _observedPinnedEls.toList()) {
        if (!participatingSet.contains(prev)) {
          _pinnedResizeObserver!.unobserve(prev);
          _observedPinnedEls.remove(prev);
        }
      }
      for (final el in participating) {
        if (_observedPinnedEls.add(el)) {
          _pinnedResizeObserver!.observe(el);
        }
      }
    }

    var offset = 0.0;
    final nextActive = <({web.HTMLDivElement el, double top})>[];
    for (var i = 0; i < participating.length; i++) {
      final el = participating[i];
      final h = el.getBoundingClientRect().height;
      final measured = h > 0 ? h : el.offsetHeight.toDouble();
      el.style
        ..setProperty('--nb-pin-top', '${offset.toStringAsFixed(1)}px')
        ..setProperty('--nb-pin-z', '${20 + (participating.length - i)}');
      nextActive.add((el: el, top: offset));
      offset += measured;
    }
    _activePinned = nextActive;

    if (scroller != null) {
      if (offset > 0) {
        scroller.style.setProperty(
          '--nb-pinned-stack-height',
          '${offset.toStringAsFixed(1)}px',
        );
      } else {
        scroller.style.removeProperty('--nb-pinned-stack-height');
      }
    }

    _syncPinnedStuckState();
  }

  void _scheduleStuckSync() {
    if (_stuckSyncScheduled) return;
    _stuckSyncScheduled = true;
    web.window.requestAnimationFrame(
      ((num _) {
        _stuckSyncScheduled = false;
        _syncPinnedStuckState();
      }).toJS,
    );
  }

  void _syncPinnedStuckState() {
    if (_activePinned.isEmpty || isMobileViewport()) return;
    final scroller = _pinnedScroller;
    final containerTop = scroller != null
        ? scroller.getBoundingClientRect().top
        : 0.0;
    final padTop = scroller != null
        ? (double.tryParse(
                web.window
                    .getComputedStyle(scroller)
                    .paddingTop
                    .replaceFirst('px', ''),
              ) ??
              0.0)
        : 0.0;
    final scrollTop = scroller != null
        ? scroller.scrollTop
        : web.window.scrollY;

    if (scrollTop <= 0.5) {
      for (final item in _activePinned) {
        item.el.classList
          ..remove('nb-pinned-stuck')
          ..remove('nb-pinned-stuck-tail');
      }
      return;
    }

    var lastStuckIdx = -1;
    for (var i = 0; i < _activePinned.length; i++) {
      final item = _activePinned[i];
      final isStuck =
          item.el.getBoundingClientRect().top <=
          containerTop + padTop + item.top + 1.5;
      item.el.classList.toggle('nb-pinned-stuck', isStuck);
      if (isStuck) lastStuckIdx = i;
    }
    for (var i = 0; i < _activePinned.length; i++) {
      _activePinned[i].el.classList.toggle(
        'nb-pinned-stuck-tail',
        i == lastStuckIdx,
      );
    }
  }

  void _attachPinnedScrollGuard() {
    root.addEventListener(
      'pointerdown',
      ((web.Event e) {
        final target = e.target;
        if (target == null || !target.isA<web.Element>()) return;
        if ((target as web.Element).closest(
              '.nb-cell-pinned.nb-pinned-stuck',
            ) ==
            null) {
          return;
        }
        final scroller = root.closest('.nb-main') as web.HTMLElement?;
        if (scroller == null || scroller.scrollTop <= 0.5) return;
        _pinnedGuardScrollTop = scroller.scrollTop;
        final token = ++_pinnedGuardToken;
        unawaited(Future.microtask(() => _restorePinnedGuard(scroller, token)));
        web.window.requestAnimationFrame(
          ((num _) {
            _restorePinnedGuard(scroller, token);
            if (_pinnedGuardToken == token) {
              _pinnedGuardScrollTop = null;
            }
          }).toJS,
        );
      }).toJS,
      true.toJS,
    );
    root.addEventListener(
      'focusin',
      ((web.Event e) {
        if (_pinnedGuardScrollTop == null) return;
        final target = e.target;
        if (target == null || !target.isA<web.Element>()) return;
        if ((target as web.Element).closest(
              '.nb-cell-pinned.nb-pinned-stuck',
            ) ==
            null) {
          return;
        }
        final scroller = root.closest('.nb-main') as web.HTMLElement?;
        if (scroller == null) return;
        _restorePinnedGuard(scroller, _pinnedGuardToken);
      }).toJS,
      true.toJS,
    );
  }

  void _restorePinnedGuard(web.HTMLElement scroller, int token) {
    final saved = _pinnedGuardScrollTop;
    if (_pinnedGuardToken != token || saved == null) return;
    if ((scroller.scrollTop - saved).abs() > 0.5) {
      scroller.scrollTop = saved;
      _syncPinnedStuckState();
    }
  }

  double _pinnedBottomViewportY(web.HTMLElement scroller) {
    final scrollerTop = scroller.getBoundingClientRect().top;
    var maxStuckRelBottom = 0.0;
    for (final item in _activePinned) {
      if (!item.el.classList.contains('nb-pinned-stuck')) continue;
      final relBottom = item.el.getBoundingClientRect().bottom - scrollerTop;
      if (relBottom > maxStuckRelBottom) {
        maxStuckRelBottom = relBottom;
      }
    }
    return scrollerTop + maxStuckRelBottom;
  }

  _ScrollAnchor? _captureScrollAnchor(web.HTMLElement scroller) {
    final anchorLine = _pinnedBottomViewportY(scroller);
    final children = root.children;
    for (var i = 0; i < children.length; i++) {
      final cellEl = children.item(i);
      if (cellEl == null) continue;
      if (!cellEl.classList.contains('nb-cell') ||
          cellEl.classList.contains('nb-cell-pinned')) {
        continue;
      }
      final cellRect = cellEl.getBoundingClientRect();
      if (cellRect.height <= 0 || cellRect.bottom <= anchorLine + 1) {
        continue;
      }
      var chosen = cellEl;
      if (cellEl.classList.contains('nb-cell-md')) {
        final prose = cellEl.querySelector('.nb-md-prose');
        if (prose != null) {
          final found = _findFirstVisibleBlock(prose, anchorLine);
          if (found != null) chosen = found;
        }
      }
      return _ScrollAnchor(
        element: chosen,
        fallbackId: chosen.id,
        fallbackCellUid: cellEl.getAttribute('data-uid'),
        offsetFromAnchorLine: chosen.getBoundingClientRect().top - anchorLine,
      );
    }
    return null;
  }

  web.Element? _findFirstVisibleBlock(web.Element prose, double anchorLine) {
    final blocks = prose.children;
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks.item(i);
      if (block == null) continue;
      final rect = block.getBoundingClientRect();
      if (rect.height <= 0 || rect.bottom <= anchorLine + 1) continue;
      if (block.tagName.toUpperCase() == 'TABLE') {
        final rows = block.querySelectorAll('thead tr, tbody tr');
        for (var r = 0; r < rows.length; r++) {
          final rowNode = rows.item(r);
          if (rowNode == null || !rowNode.isA<web.Element>()) continue;
          final row = rowNode as web.Element;
          final rowRect = row.getBoundingClientRect();
          if (rowRect.height > 0 && rowRect.bottom > anchorLine + 1) {
            return row;
          }
        }
      }
      return block;
    }
    return null;
  }

  void _restoreScrollAnchor(web.HTMLElement scroller, _ScrollAnchor anchor) {
    web.Element? target;
    if (anchor.element.isConnected) {
      target = anchor.element;
    } else if (anchor.fallbackId.isNotEmpty) {
      target = _findDescendantById(anchor.fallbackId);
    }
    if (target == null && anchor.fallbackCellUid != null) {
      target = root.querySelector('[data-uid="${anchor.fallbackCellUid}"]');
    }
    if (target == null) return;

    final newAnchorLine = _pinnedBottomViewportY(scroller);
    final delta =
        (target.getBoundingClientRect().top - newAnchorLine) -
        anchor.offsetFromAnchorLine;
    if (delta.abs() > 0.5) {
      scroller.scrollTop = scroller.scrollTop + delta;
      if (_pinnedGuardScrollTop != null) {
        _pinnedGuardScrollTop = scroller.scrollTop;
      }
      _syncPinnedStuckState();
    }
  }

  web.Element? _findDescendantById(String id) {
    final candidates = root.querySelectorAll('[id]');
    for (var i = 0; i < candidates.length; i++) {
      final node = candidates.item(i);
      if (node != null &&
          node.isA<web.Element>() &&
          (node as web.Element).id == id) {
        return node;
      }
    }
    return null;
  }
}

final class _ScrollAnchor {
  const new({
    required this.element,
    required this.fallbackId,
    required this.fallbackCellUid,
    required this.offsetFromAnchorLine,
  });

  final web.Element element;
  final String fallbackId;
  final String? fallbackCellUid;
  final double offsetFromAnchorLine;
}
