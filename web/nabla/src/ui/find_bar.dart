import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../../../shared/utils.dart';
import '../model/notebook.dart';
import 'icons.dart';
import 'ui_helpers.dart';

/// Floating Find & Replace overlay bar searching across notebook cell sources,
/// or filtering the notebook gallery when the active notebook is empty.
final class FindBar {
  new({
    required this.getCells,
    required this.onHighlightMatches,
    required this.onReplaceCell,
    this.isReadOnly,
    this.onFilterEmptyNotebooks,
    this.canFilterEmptyNotebooks,
  }) {
    _buildDom();
  }

  final List<NotebookCell> Function() getCells;
  final void Function({
    required String query,
    required Set<String> matchedUids,
    required String? activeUid,
  })
  onHighlightMatches;
  final Future<void> Function(NotebookCell cell, String nextSource)
  onReplaceCell;
  final bool Function()? isReadOnly;
  final ({int matched, int total}) Function(String query)?
  onFilterEmptyNotebooks;
  final bool Function()? canFilterEmptyNotebooks;

  late final web.HTMLDivElement root;
  late final web.HTMLInputElement _findInput;
  late final web.HTMLDivElement _replaceRow;
  late final web.HTMLInputElement _replaceInput;
  late final web.HTMLSpanElement _countEl;
  late final web.HTMLButtonElement _prevBtn;
  late final web.HTMLButtonElement _nextBtn;

  final List<String> _matches = [];
  int _matchIndex = -1;
  bool _isOpen = false;
  bool _wasEmptyMode = false;

  bool get _readOnly => isReadOnly?.call() ?? false;

  bool get _isEmptyNotebookMode =>
      onFilterEmptyNotebooks != null &&
      getCells().isEmpty &&
      (canFilterEmptyNotebooks?.call() ?? true);

  /// Whether the find-and-replace bar is currently visible.
  bool get isOpen => _isOpen;

  /// Unmodifiable list of cell UIDs matching the active search query.
  List<String> get matchedUids => List.unmodifiable(_matches);

  /// Updates replace-row visibility, placeholder text, and matches when
  /// switching between Notebook, Presentation, and empty home-page modes.
  void syncMode() {
    _syncUiMode();
    if (_isOpen) {
      refreshMatches();
    }
  }

  /// Opens the find bar, focuses the search input, and refreshes matches.
  void open() {
    _isOpen = true;
    _syncUiMode();
    setHidden(root, false);
    _findInput
      ..focus()
      ..select();
    refreshMatches();
  }

  /// Hides the find bar and clears active search highlights and filters.
  void close() {
    _isOpen = false;
    setHidden(root, true);
    _emitHighlight();
    onFilterEmptyNotebooks?.call('');
  }

  /// Recomputes matching cell UIDs or empty-page notebook matches for the
  /// current query.
  void refreshMatches() {
    _syncUiMode();
    if (_isEmptyNotebookMode) {
      _matches.clear();
      _matchIndex = -1;
      final rawQuery = _isOpen ? _findInput.value : '';
      final result = onFilterEmptyNotebooks!(rawQuery);
      if (rawQuery.trim().isEmpty) {
        _countEl.textContent = '';
      } else if (result.matched == 0) {
        _countEl.textContent = '0 matches';
      } else {
        _countEl.textContent = '${result.matched} / ${result.total}';
      }
      return;
    }
    final query = _findInput.value.toLowerCase();
    _matches.clear();
    if (query.isNotEmpty) {
      final readOnly = _readOnly;
      for (final cell in getCells()) {
        if (readOnly && cell is MathCell && cell.hideCode) continue;
        if (cell.source.toLowerCase().contains(query)) {
          _matches.add(cell.uid);
        }
      }
    }
    if (_matches.isEmpty) {
      _matchIndex = -1;
      _countEl.textContent = query.isEmpty ? '' : '0 matches';
      _emitHighlight();
      return;
    }
    if (_matchIndex < 0 || _matchIndex >= _matches.length) {
      _matchIndex = 0;
    }
    _countEl.textContent = '${_matchIndex + 1} / ${_matches.length}';
    _emitHighlight();
  }

  /// Advances the active match cursor by [delta] (wrapping around).
  void step(int delta) {
    if (_isEmptyNotebookMode) return;
    if (_matches.isEmpty) {
      refreshMatches();
      return;
    }
    _matchIndex = (_matchIndex + delta + _matches.length) % _matches.length;
    _countEl.textContent = '${_matchIndex + 1} / ${_matches.length}';
    _emitHighlight();
  }

  void _syncUiMode() {
    final emptyMode = _isEmptyNotebookMode;
    setHidden(_replaceRow, _readOnly || emptyMode);
    setHidden(_prevBtn, emptyMode);
    setHidden(_nextBtn, emptyMode);
    _findInput
      ..placeholder = emptyMode ? 'Filter notebooks...' : 'Find in cells...'
      ..setAttribute(
        'aria-label',
        emptyMode ? 'Filter notebooks' : 'Find in cells',
      );
    if (_wasEmptyMode && !emptyMode) {
      onFilterEmptyNotebooks?.call('');
    }
    _wasEmptyMode = emptyMode;
  }

  void _emitHighlight() {
    final activeUid = _matchIndex >= 0 && _matchIndex < _matches.length
        ? _matches[_matchIndex]
        : null;
    onHighlightMatches(
      query: _isOpen ? _findInput.value : '',
      matchedUids: _isOpen ? _matches.toSet() : const {},
      activeUid: _isOpen ? activeUid : null,
    );
  }

  /// Replaces the first case-insensitive occurrence in the active matched cell.
  Future<void> replaceCurrent() async {
    if (_readOnly || _isEmptyNotebookMode) return;
    final query = _findInput.value;
    if (query.isEmpty || _matchIndex < 0 || _matchIndex >= _matches.length) {
      return;
    }
    final targetUid = _matches[_matchIndex];
    final cell = getCells().cast<NotebookCell?>().firstWhere(
      (c) => c?.uid == targetUid,
      orElse: () => null,
    );
    if (cell == null) return;
    final next = _replaceFirstCaseInsensitive(
      cell.source,
      query,
      _replaceInput.value,
    );
    if (next != cell.source) {
      await onReplaceCell(cell, next);
    }
    refreshMatches();
  }

  /// Replaces all case-insensitive occurrences across all editable cells.
  Future<void> replaceAll() async {
    if (_readOnly || _isEmptyNotebookMode) return;
    final query = _findInput.value;
    if (query.isEmpty) return;
    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    final replacement = _replaceInput.value;
    var count = 0;
    for (final cell in List<NotebookCell>.of(getCells())) {
      if (!pattern.hasMatch(cell.source)) continue;
      final next = cell.source.replaceAllMapped(pattern, (_) => replacement);
      if (next != cell.source) {
        count++;
        await onReplaceCell(cell, next);
      }
    }
    refreshMatches();
    if (count > 0) {
      showToast('Replaced in $count cell${count == 1 ? '' : 's'}');
    }
  }

  static String _replaceFirstCaseInsensitive(
    String source,
    String query,
    String replacement,
  ) {
    final idx = source.toLowerCase().indexOf(query.toLowerCase());
    if (idx < 0) return source;
    return source.replaceRange(idx, idx + query.length, replacement);
  }

  void _buildDom() {
    root = createDiv(className: 'nb-find-bar')
      ..setAttribute('role', 'search')
      ..setAttribute('aria-label', 'Find and replace');
    setHidden(root, true);

    final findRow = createDiv(className: 'nb-find-row');

    _findInput =
        createInput(type: 'text', className: 'custom-text-input nb-find-input')
          ..placeholder = 'Find in cells...'
          ..setAttribute('aria-label', 'Find in cells')
          ..setAttribute('spellcheck', 'false');

    _countEl = createSpan(className: 'nb-find-count');

    _prevBtn =
        createButton(
            className: 'icon-btn',
            title: 'Previous match (Shift+Enter)',
          )
          ..setAttribute('aria-label', 'Previous match')
          ..innerHTML = NablaIcons.arrowUp.toJS
          ..onclick = ((web.MouseEvent _) {
            trackAction(ActionType.button, 'find_prev', group: 'edit');
            step(-1);
          }).toJS;

    _nextBtn = createButton(className: 'icon-btn', title: 'Next match (Enter)')
      ..setAttribute('aria-label', 'Next match')
      ..innerHTML = NablaIcons.arrowDown.toJS
      ..onclick = ((web.MouseEvent _) {
        trackAction(ActionType.button, 'find_next', group: 'edit');
        step(1);
      }).toJS;

    final closeBtn =
        createButton(className: 'icon-btn', text: '×', title: 'Close (Escape)')
          ..setAttribute('aria-label', 'Close find bar')
          ..onclick = ((web.MouseEvent _) => close()).toJS;

    findRow
      ..append(_findInput)
      ..append(_countEl)
      ..append(_prevBtn)
      ..append(_nextBtn)
      ..append(closeBtn);

    _replaceRow = createDiv(className: 'nb-find-row');
    setHidden(_replaceRow, _readOnly);

    _replaceInput =
        createInput(type: 'text', className: 'custom-text-input nb-find-input')
          ..placeholder = 'Replace with...'
          ..setAttribute('aria-label', 'Replace with')
          ..setAttribute('spellcheck', 'false');

    final repBtn = createButton(className: 'nb-tool-btn', text: 'Replace')
      ..onclick = ((web.MouseEvent _) {
        trackAction(ActionType.button, 'replace_current', group: 'edit');
        replaceCurrent();
      }).toJS;

    final repAllBtn = createButton(className: 'nb-tool-btn', text: 'All')
      ..onclick = ((web.MouseEvent _) {
        trackAction(ActionType.button, 'replace_all', group: 'edit');
        replaceAll();
      }).toJS;

    _replaceRow
      ..append(_replaceInput)
      ..append(repBtn)
      ..append(repAllBtn);

    root
      ..append(findRow)
      ..append(_replaceRow);

    _findInput.oninput = ((web.Event _) => refreshMatches()).toJS;
    _findInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        trackAction(
          ActionType.shortcut,
          e.shiftKey ? 'find_prev' : 'find_next',
          group: 'edit',
        );
        step(e.shiftKey ? -1 : 1);
      } else if (e.key == 'Escape') {
        e.preventDefault();
        close();
      }
    }).toJS;
    _replaceInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        trackAction(ActionType.shortcut, 'replace_current', group: 'edit');
        replaceCurrent();
      } else if (e.key == 'Escape') {
        e.preventDefault();
        close();
      }
    }).toJS;
  }
}
