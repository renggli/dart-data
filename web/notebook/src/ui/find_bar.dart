import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/utils.dart';
import '../model/notebook.dart';
import 'icons.dart';

/// Floating Find & Replace overlay bar searching across notebook cell sources.
final class FindBar {
  new({
    required this.getCells,
    required this.onHighlightMatches,
    required this.onReplaceCell,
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

  late final web.HTMLDivElement root;
  late final web.HTMLInputElement _findInput;
  late final web.HTMLInputElement _replaceInput;
  late final web.HTMLSpanElement _countEl;

  final List<String> _matches = [];
  int _matchIndex = -1;
  bool _isOpen = false;

  bool get isOpen => _isOpen;
  List<String> get matchedUids => List.unmodifiable(_matches);

  void open() {
    _isOpen = true;
    setHidden(root, false);
    _findInput
      ..focus()
      ..select();
    refreshMatches(navigate: true);
  }

  void close() {
    _isOpen = false;
    setHidden(root, true);
    _emitHighlight();
  }

  /// Recomputes matching cell UIDs for the current query.
  void refreshMatches({bool navigate = false}) {
    final query = _findInput.value.toLowerCase();
    _matches.clear();
    if (query.isNotEmpty) {
      for (final cell in getCells()) {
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

  void step(int delta) {
    if (_matches.isEmpty) {
      refreshMatches(navigate: true);
      return;
    }
    _matchIndex = (_matchIndex + delta + _matches.length) % _matches.length;
    _countEl.textContent = '${_matchIndex + 1} / ${_matches.length}';
    _emitHighlight();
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

  Future<void> replaceCurrent() async {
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
    refreshMatches(navigate: true);
  }

  Future<void> replaceAll() async {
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
    refreshMatches(navigate: false);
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
    root = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-find-bar'
      ..setAttribute('role', 'search')
      ..setAttribute('aria-label', 'Find and replace');
    setHidden(root, true);

    final findRow = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-find-row';

    _findInput = (web.document.createElement('input') as web.HTMLInputElement)
      ..type = 'text'
      ..className = 'custom-text-input nb-find-input'
      ..placeholder = 'Find in cells...'
      ..setAttribute('aria-label', 'Find in cells')
      ..setAttribute('spellcheck', 'false');

    _countEl = (web.document.createElement('span') as web.HTMLSpanElement)
      ..className = 'nb-find-count';

    final prevBtn =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'icon-btn'
          ..title = 'Previous match (Shift+Enter)'
          ..setAttribute('aria-label', 'Previous match')
          ..innerHTML = NbIcons.arrowUp.toJS
          ..onclick = ((web.MouseEvent _) => step(-1)).toJS;

    final nextBtn =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'icon-btn'
          ..title = 'Next match (Enter)'
          ..setAttribute('aria-label', 'Next match')
          ..innerHTML = NbIcons.arrowDown.toJS
          ..onclick = ((web.MouseEvent _) => step(1)).toJS;

    final closeBtn =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'icon-btn'
          ..title = 'Close (Escape)'
          ..setAttribute('aria-label', 'Close find bar')
          ..textContent = '×'
          ..onclick = ((web.MouseEvent _) => close()).toJS;

    findRow
      ..append(_findInput)
      ..append(_countEl)
      ..append(prevBtn)
      ..append(nextBtn)
      ..append(closeBtn);

    final replaceRow = (web.document.createElement('div') as web.HTMLDivElement)
      ..className = 'nb-find-row';

    _replaceInput =
        (web.document.createElement('input') as web.HTMLInputElement)
          ..type = 'text'
          ..className = 'custom-text-input nb-find-input'
          ..placeholder = 'Replace with...'
          ..setAttribute('aria-label', 'Replace with')
          ..setAttribute('spellcheck', 'false');

    final repBtn =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'nb-tool-btn'
          ..textContent = 'Replace'
          ..onclick = ((web.MouseEvent _) => replaceCurrent()).toJS;

    final repAllBtn =
        (web.document.createElement('button') as web.HTMLButtonElement)
          ..type = 'button'
          ..className = 'nb-tool-btn'
          ..textContent = 'All'
          ..onclick = ((web.MouseEvent _) => replaceAll()).toJS;

    replaceRow
      ..append(_replaceInput)
      ..append(repBtn)
      ..append(repAllBtn);

    root
      ..append(findRow)
      ..append(replaceRow);

    _findInput.oninput = ((web.Event _) => refreshMatches(navigate: true)).toJS;
    _findInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        step(e.shiftKey ? -1 : 1);
      } else if (e.key == 'Escape') {
        e.preventDefault();
        close();
      }
    }).toJS;
    _replaceInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        replaceCurrent();
      } else if (e.key == 'Escape') {
        e.preventDefault();
        close();
      }
    }).toJS;
  }
}
