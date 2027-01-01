import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../../../shared/utils.dart';
import '../model/examples.dart';
import '../model/export.dart';
import '../model/help_docs.dart';
import '../model/notebook.dart';
import '../worker/engine_client.dart';
import 'find_bar.dart';
import 'help.dart';
import 'icons.dart';
import 'left_sidebar.dart';
import 'notebook_view.dart';
import 'palette.dart';
import 'persistence.dart';
import 'shortcuts.dart';

/// Top-level coordinator for the Nabla web application.
final class NablaApp {
  new() {
    _client = EngineClient(
      onBusyStateChanged: _onBusyChanged,
      onProgressChanged: _onProgressChanged,
      onStateUpdated: _onStateUpdated,
    );
    ready = _init();
  }

  /// Completes once initial views, storage hydration, and shortcuts are wired.
  late final Future<void> ready;

  late final EngineClient _client;
  late final NotebookView _notebookView;
  late final CommandPalette _palette;
  late final FindBar _findBar;
  late final LeftSidebar _leftSidebar;
  late final RightSidebar _rightSidebar;

  late final web.HTMLSpanElement _busyBadge;
  late final web.HTMLButtonElement _undoBtn;
  late final web.HTMLButtonElement _redoBtn;
  late final web.HTMLButtonElement _helpBtn;
  web.HTMLButtonElement? _installBtn;
  _BeforeInstallPromptEvent? _installPrompt;
  bool _installNotified = false;

  String? _activeFileId;
  String? _ephemeralTitle;
  bool _presentationMode = false;
  bool _suppressAutoSave = false;
  Timer? _saveDebounceTimer;
  int _progressCompleted = 0;
  int _progressTotal = 0;

  bool get _isRightOpen =>
      web.document.body?.classList.contains('nb-right-open') ?? false;

  Future<void> _init() async {
    final mountEl = web.document.getElementById('nabla-mount');
    final preRenderedRoot = mountEl?.querySelector(':scope > .nb-document');
    final adoptedRoot =
        preRenderedRoot != null && preRenderedRoot.isA<web.HTMLDivElement>()
        ? preRenderedRoot as web.HTMLDivElement
        : null;
    _notebookView = NotebookView(
      _client,
      onFocusChanged: () => _leftSidebar.render(),
      onLoadExample: _loadExampleIntoCurrentOrNew,
      onInstallApp: _installApp,
      initialLoading: true,
      existingRoot: adoptedRoot,
    );

    _findBar = FindBar(
      getCells: () => _client.document.cells,
      onHighlightMatches: _notebookView.highlightSearchMatches,
      onReplaceCell: (cell, nextSource) => switch (cell) {
        MathCell() => _client.evaluateCell(nextSource, uid: cell.uid),
        MarkdownCell() => _client.updateMarkdown(cell.uid, nextSource),
      },
      isReadOnly: () => _presentationMode,
    );

    _leftSidebar = LeftSidebar(
      client: _client,
      getActiveFileId: () => _activeFileId,
      getFocusedUid: () => _notebookView.focusedUid,
      onNewFile: _createNewNotebook,
      onOpenFile: (fileId) async {
        final entry = NablaPersistence.findFile(fileId);
        if (entry == null) return;
        _ephemeralTitle = null;
        _activeFileId = entry.id;
        NablaPersistence.setActiveFileId(entry.id);
        _clearOpenQueryParam();
        _notebookView.focusCell(null);
        await _loadSnapshot(entry.snapshot);
      },
      onRenameFile: (fileId, name) {
        NablaPersistence.renameFile(fileId, name);
        if (fileId == _activeFileId) {
          unawaited(_updateMetadata(title: name));
        }
        _leftSidebar.render();
      },
      onDeleteFile: (fileId) async {
        final next = NablaPersistence.deleteFile(fileId);
        if (fileId == _activeFileId) {
          _activeFileId = next.id;
          _notebookView.focusCell(null);
          await _loadSnapshot(next.snapshot);
        } else {
          _leftSidebar.render();
        }
      },
      onImportFile: (filename, content) async {
        final lower = filename.toLowerCase();
        final baseName = filename.replaceFirst(RegExp(r'\.[^.]+$'), '');
        if (lower.endsWith('.csv') || lower.endsWith('.tsv')) {
          final rawVar = baseName
              .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')
              .replaceFirst(RegExp(r'^[0-9]+'), '');
          final varName = rawVar.isEmpty ? 'data' : rawVar;
          final escaped = content
              .replaceAll(r'\', r'\\')
              .replaceAll("'", r"\'")
              .replaceAll('\r\n', r'\n')
              .replaceAll('\n', r'\n');
          final sepArg = lower.endsWith('.tsv') ? r", separator: '\t'" : '';
          final uid = await _client.evaluateCell(
            "$varName := fromCsv('$escaped'$sepArg)",
          );
          _notebookView.focusCell(uid);
          return;
        }
        final entry = NablaPersistence.createFile(
          name: baseName.isEmpty ? 'Imported Notebook' : baseName,
        );
        _activeFileId = entry.id;
        _notebookView
          ..focusCell(null)
          ..scrollToTop();
        if (lower.endsWith('.json')) {
          try {
            final snap = (jsonDecode(content) as Map).cast<String, Object?>();
            await _client.loadSnapshot(snap);
            if (_client.document.frontmatter.title == null &&
                baseName.isNotEmpty) {
              await _client.updateFrontmatter(title: baseName);
            }
            _applyDocumentFrontmatter();
            _notebookView.scrollToTop();
            return;
          } on Object {
            // Fall through to markdown import
          }
        }
        await _client.importMarkdown(content);
        if (_client.document.frontmatter.title == null && baseName.isNotEmpty) {
          await _client.updateFrontmatter(title: baseName);
        }
        _applyDocumentFrontmatter();
        _notebookView.scrollToTop();
      },
      onExportMarkdown: _exportMarkdown,
      onCopyShareUrl: _copyShareUrl,
      onSelectCell: (uid) => _notebookView.scrollToAndFocusCell(uid),
      onDeleteCell: (uid) {
        if (_presentationMode) return;
        unawaited(_client.deleteCell(uid));
      },
      onInsertMathCell: () => _insertNewCell(isMath: true),
      onInsertTextCell: () => _insertNewCell(isMath: false),
      onTerminalAction: () {
        if (isMobileViewport()) setSidebarCollapsed(true);
      },
      getPresentationMode: () => _presentationMode,
      onTogglePresentationMode: (v) => unawaited(_setPresentationMode(v)),
      onToggleWideLayout: (wide) => unawaited(_setWideLayout(wide)),
      onUpdateMetadata: ({title, description, author}) => unawaited(
        _updateMetadata(title: title, description: description, author: author),
      ),
    );

    _rightSidebar = RightSidebar(
      registry: _client.registry,
      environment: _client.environment,
      onInsertMathExample: (code) =>
          _runEditable(() => _insertCell(isMath: true, source: code)),
      onInsertTextExample: (md) =>
          _runEditable(() => _insertCell(isMath: false, source: md)),
      onMobileExampleInserted: () {
        if (isMobileViewport()) _setRightOpen(false);
      },
    );

    _palette = CommandPalette(
      registry: _client.registry,
      actions: _buildPaletteActions(),
      onInsert: (snippet) =>
          _runEditable(() => _insertCell(isMath: true, source: snippet)),
    );

    _wireHeader();
    _initInstallPrompt();

    web.document.getElementById('nb-left-sidebar')?.append(_leftSidebar.root);
    web.document.getElementById('nb-right-sidebar')?.append(_rightSidebar.root);
    if (adoptedRoot == null) {
      mountEl?.replaceChildren(_notebookView.root);
    }
    web.document.body?.append(_palette.backdrop);
    web.document.body?.append(_findBar.root);

    final openPath = NablaPersistence.parseOpenNotebookPath(
      web.window.location.search,
    );
    final openMdFuture = openPath != null ? _fetchText(openPath) : null;
    final examplesFuture = _loadExamples();
    unawaited(examplesFuture.then(_notebookView.setExamples));
    unawaited(_loadHelpCatalog());

    var loadedFromOpenPath = false;
    try {
      // Load persisted notebook, shared Markdown URL, or bootstrap initial file
      await NablaPersistence.init();
      final initial = NablaPersistence.loadInitial();
      if (initial.sharedMarkdown != null && initial.entry != null) {
        trackAction(ActionType.action, 'restore_shared_url', group: 'file');
        _activeFileId = initial.entry!.id;
        _applyFrontmatterPreview(initial.sharedMarkdown!);
        _notebookView.scrollToTop();
        await _client.importMarkdown(initial.sharedMarkdown!);
        if (_client.document.frontmatter.title == null) {
          await _client.updateFrontmatter(title: 'Shared Notebook');
        }
        _applyDocumentFrontmatter();
        final base = web.window.location.href.split('#').first;
        web.window.history.replaceState(null, '', base);
        loadedFromOpenPath = true;
      } else if (openPath != null) {
        final md = await openMdFuture;
        if (md != null) {
          final stem = openPath
              .split('/')
              .last
              .replaceFirst(RegExp(r'\.md$'), '');
          final fallbackTitle = stem.isEmpty
              ? 'Notebook'
              : '${stem[0].toUpperCase()}${stem.substring(1)}';
          final title = NablaPersistence.extractNotebookTitle(
            md,
            fallback: fallbackTitle,
          );
          // Ephemeral session: do not pollute localStorage files or strip URL/hash.
          _activeFileId = null;
          _ephemeralTitle = title;
          _applyFrontmatterPreview(md);
          _notebookView.scrollToTop();
          await _client.importMarkdown(md);
          _applyDocumentFrontmatter();
          loadedFromOpenPath = true;
        } else {
          showToast('Could not load notebook');
        }
      }
      if (!loadedFromOpenPath) {
        if (initial.entry != null) {
          _activeFileId = initial.entry!.id;
          await _loadSnapshot(initial.entry!.snapshot);
        } else {
          final entry = NablaPersistence.createFile(name: 'Untitled Notebook');
          _activeFileId = entry.id;
        }
      }
      if (_client.document.cells.isEmpty) {
        final examples = await examplesFuture;
        _notebookView.setExamples(examples);
      }
    } finally {
      _notebookView.setLoading(false);
    }
    _initSidebars();

    NablaShortcuts.attach(
      onOpenPalette: () {
        trackAction(ActionType.shortcut, 'open_palette', group: 'view');
        _palette.open();
      },
      onFind: () {
        trackAction(ActionType.shortcut, 'open_find', group: 'edit');
        _findBar.open();
      },
      onUndo: () {
        if (_client.canUndo) {
          trackAction(ActionType.shortcut, 'undo', group: 'edit');
        }
        _client.undo();
      },
      onRedo: () {
        if (_client.canRedo) {
          trackAction(ActionType.shortcut, 'redo', group: 'edit');
        }
        _client.redo();
      },
      onNewMathCell: () {
        if (!_presentationMode) {
          trackAction(ActionType.shortcut, 'new_math_cell', group: 'cell');
        }
        _insertNewCell(isMath: true);
      },
      onNewTextCell: () {
        if (!_presentationMode) {
          trackAction(ActionType.shortcut, 'new_text_cell', group: 'cell');
        }
        _insertNewCell(isMath: false);
      },
      onNewNotebook: () {
        trackAction(ActionType.shortcut, 'new_notebook', group: 'file');
        _createNewNotebook();
      },
      onPrevCell: () {
        if (!_presentationMode) {
          trackAction(ActionType.shortcut, 'focus_prev_cell', group: 'cell');
        }
        _notebookView.focusAdjacentCell(-1);
      },
      onNextCell: () {
        if (!_presentationMode) {
          trackAction(ActionType.shortcut, 'focus_next_cell', group: 'cell');
        }
        _notebookView.focusAdjacentCell(1);
      },
      onMoveCellUp: () {
        if (!_presentationMode) {
          trackAction(ActionType.shortcut, 'move_cell_up', group: 'cell');
        }
        unawaited(_notebookView.moveFocusedCell(-1));
      },
      onMoveCellDown: () {
        if (!_presentationMode) {
          trackAction(ActionType.shortcut, 'move_cell_down', group: 'cell');
        }
        unawaited(_notebookView.moveFocusedCell(1));
      },
    );

    _notebookView
      ..render()
      ..scrollToTop();
    final initialHash = web.window.location.hash;
    if (loadedFromOpenPath &&
        initialHash.length > 1 &&
        !initialHash.startsWith('#nb=')) {
      _notebookView.navigateToAnchor(initialHash);
    }
    _leftSidebar.render();
  }

  void _clearOpenQueryParam() {
    if (NablaPersistence.parseOpenNotebookPath(web.window.location.search) ==
        null) {
      return;
    }
    final cleanUrl = web.window.location.href.split('#').first.split('?').first;
    web.window.history.replaceState(null, '', cleanUrl);
  }

  Future<List<NotebookExample>> _loadExamples() async {
    final raw = await _fetchText('notebooks/index.json');
    if (raw == null) return const [];
    try {
      return NotebookExample.parseJson(raw);
    } on Object {
      return const [];
    }
  }

  Future<String?> _fetchText(String path) async {
    try {
      final response = await web.window.fetch(path.toJS).toDart;
      if (!response.ok) return null;
      return (await response.text().toDart).toDart;
    } on Object {
      return null;
    }
  }

  Future<void> _loadHelpCatalog() async {
    try {
      final rawIndex = await _fetchText('help/index.json');
      if (rawIndex == null) return;
      final index = HelpIndex.parseJson(rawIndex);

      final catFutures = [
        for (final cat in index.categories)
          _fetchText(cat.file).then(
            (raw) => raw == null
                ? const <HelpEntryDoc>[]
                : HelpEntryDoc.parseListJson(raw, category: cat.id),
          ),
      ];
      final guideFuture = _fetchText(index.guideFile)
          .then((raw) => raw == null ? null : GuideDoc.parseJson(raw));
      final textFuture = _fetchText(index.textFile)
          .then((raw) => raw == null ? null : TextGuideDoc.parseJson(raw));

      final catLists = await Future.wait(catFutures);
      final guide = await guideFuture;
      final textGuide = await textFuture;
      final entries = [for (final list in catLists) ...list];
      if (entries.isEmpty) return;

      _rightSidebar.setCatalog(
        HelpCatalog(
          categories: index.categories,
          entries: entries,
          guide: guide,
          textGuide: textGuide,
        ),
      );
    } on Object {
      // Keep built-in fallback reference when offline or served without help/.
    }
  }

  Future<void> _createNewNotebook() async {
    _ephemeralTitle = null;
    _clearOpenQueryParam();
    final entry = NablaPersistence.createFile(name: 'Untitled Notebook');
    _activeFileId = entry.id;
    _notebookView.focusCell(null);
    await _loadSnapshot(entry.snapshot);
  }

  Future<void> _loadExampleIntoCurrentOrNew(NotebookExample ex) async {
    final slug = toAnalyticsId(
      ex.file.split('/').last.replaceFirst(RegExp(r'\.md$'), ''),
    );
    trackAction(ActionType.button, 'example_$slug', group: 'examples');
    _notebookView.setLoading(true);
    try {
      final md = await _fetchText(ex.file);
      if (md == null) {
        showToast('Could not load example notebook');
        return;
      }
      _ephemeralTitle = null;
      _clearOpenQueryParam();
      if (_activeFileId == null) {
        final entry = NablaPersistence.createFile(name: ex.title);
        _activeFileId = entry.id;
      }
      _notebookView
        ..focusCell(null)
        ..scrollToTop();
      _applyFrontmatterPreview(md);
      await _client.importMarkdown(md);
      if (_client.document.frontmatter.title == null) {
        await _client.updateFrontmatter(title: ex.title);
      }
      _applyDocumentFrontmatter();
      _notebookView.scrollToTop();
    } finally {
      _notebookView.setLoading(false);
    }
  }

  Future<void> _exportMarkdown() async {
    final md = await _client.exportMarkdown();
    final name = _downloadBaseName();
    downloadFile('$name.md', md, 'text/markdown');
  }

  void _exportJson() {
    final json = jsonEncode(_client.document.toJson());
    final name = _downloadBaseName();
    downloadFile('$name.json', json, 'application/json');
  }

  void _exportHtml() {
    final html = NotebookExporter.toHtml(
      _client.document,
      title: _activeFileName(),
      registry: _client.registry,
    );
    downloadFile('${_downloadBaseName()}.html', html, 'text/html');
  }

  void _exportLatex() {
    final tex = NotebookExporter.toLatex(
      _client.document,
      title: _activeFileName(),
    );
    downloadFile('${_downloadBaseName()}.tex', tex, 'application/x-tex');
  }

  String _activeFileName() {
    if (_activeFileId != null) {
      final entry = NablaPersistence.findFile(_activeFileId!);
      if (entry != null && entry.name.trim().isNotEmpty) return entry.name;
    }
    if (_ephemeralTitle != null && _ephemeralTitle!.trim().isNotEmpty) {
      return _ephemeralTitle!;
    }
    return 'Notebook';
  }

  void _copyShareUrl() {
    final url = NablaPersistence.buildShareUrl(_client.document);
    final tooLong = url.length > 8000;
    copyToClipboard(url, notify: !tooLong, label: 'Share link');
    if (tooLong) {
      showToast(
        'Share link copied (${url.length} chars — may exceed URL limits)',
      );
    }
  }

  Future<void> _insertCell({required bool isMath, String source = ''}) async {
    final uid = isMath
        ? await _client.evaluateCell(source)
        : await _client.insertMarkdown(source);
    _notebookView.focusCell(uid);
  }

  Future<void> _insertNewCell({required bool isMath}) async {
    if (_presentationMode) return;
    await _insertCell(isMath: isMath);
  }

  Future<void> _runEditable(Future<void> Function() action) async {
    if (_presentationMode) {
      showToast('Switch to Notebook mode to edit cells');
      return;
    }
    await action();
  }

  Future<void> _runFocusedEditable(
    Future<bool> Function() action, {
    String emptyMessage = 'Focus a cell first',
  }) => _runEditable(() async {
    if (!await action()) {
      showToast(emptyMessage);
    }
  });

  List<PaletteAction> _buildPaletteActions() => [
    PaletteAction(
      id: 'new_math_cell',
      label: 'New Math Cell',
      description: 'Insert a math cell below the focused cell (or at the end).',
      category: 'Cells',
      shortcut: '⇧⌥M',
      onRun: () => _runEditable(
        () => _notebookView.insertCellBelowFocused(isMath: true),
      ),
    ),
    PaletteAction(
      id: 'new_text_cell',
      label: 'New Text Cell',
      description: 'Insert a text cell below the focused cell (or at the end).',
      category: 'Cells',
      shortcut: '⇧⌥T',
      onRun: () => _runEditable(
        () => _notebookView.insertCellBelowFocused(isMath: false),
      ),
    ),
    PaletteAction(
      id: 'evaluate_cell',
      label: 'Evaluate Current Cell',
      description: 'Run the focused math cell or render the focused text cell.',
      category: 'Cells',
      shortcut: '⇧↵',
      onRun: () => _runFocusedEditable(_notebookView.evaluateFocusedCell),
    ),
    PaletteAction(
      id: 'approximate_cell',
      label: 'Approximate Current Cell',
      description: 'Numerically evaluate the focused math cell.',
      category: 'Cells',
      shortcut: '⌥↵',
      onRun: () => _runFocusedEditable(
        () => _notebookView.evaluateFocusedCell(approximate: true),
        emptyMessage: 'Focus a math cell first',
      ),
    ),
    PaletteAction(
      id: 'copy_result',
      label: 'Copy Cell Result',
      description: 'Copy the canonical result of the focused math cell.',
      category: 'Cells',
      onRun: () {
        if (_notebookView.copyFocusedResult(latex: false) == null) {
          showToast('No copyable result on focused cell');
        }
      },
    ),
    PaletteAction(
      id: 'copy_latex',
      label: 'Copy Cell LaTeX',
      description: 'Copy the LaTeX output of the focused math cell.',
      category: 'Cells',
      onRun: () {
        if (_notebookView.copyFocusedResult(latex: true) == null) {
          showToast('No copyable result on focused cell');
        }
      },
    ),
    PaletteAction(
      id: 'toggle_hide_code',
      label: 'Hide / Show Code (Current Cell)',
      description: 'Collapse or show input code on the focused math cell.',
      category: 'Cells',
      onRun: () => unawaited(_toggleFocusedCellFlag(hideCode: true)),
    ),
    PaletteAction(
      id: 'toggle_hide_output',
      label: 'Hide / Show Output (Current Cell)',
      description: 'Hide or show evaluated output on the focused math cell.',
      category: 'Cells',
      onRun: () => unawaited(_toggleFocusedCellFlag(hideOutput: true)),
    ),
    PaletteAction(
      id: 'toggle_pin_cell',
      label: 'Pin / Unpin to Top (Current Cell)',
      description: 'Pin or unpin the focused math cell while scrolling.',
      category: 'Cells',
      onRun: () => unawaited(_toggleFocusedCellFlag(pinned: true)),
    ),
    PaletteAction(
      id: 'move_cell_up',
      label: 'Move Cell Up',
      description: 'Move the focused cell one position upward.',
      category: 'Cells',
      shortcut: '⇧⌥↑',
      onRun: () => _runFocusedEditable(() async {
        if (_notebookView.focusedUid == null) return false;
        await _notebookView.moveFocusedCell(-1);
        return true;
      }),
    ),
    PaletteAction(
      id: 'move_cell_down',
      label: 'Move Cell Down',
      description: 'Move the focused cell one position downward.',
      category: 'Cells',
      shortcut: '⇧⌥↓',
      onRun: () => _runFocusedEditable(() async {
        if (_notebookView.focusedUid == null) return false;
        await _notebookView.moveFocusedCell(1);
        return true;
      }),
    ),
    PaletteAction(
      id: 'duplicate_cell',
      label: 'Duplicate Current Cell',
      description: 'Create a copy of the focused cell below it.',
      category: 'Cells',
      onRun: () => _runFocusedEditable(_notebookView.duplicateFocusedCell),
    ),
    PaletteAction(
      id: 'convert_cell_type',
      label: 'Convert Cell Type (Math / Text)',
      description: 'Switch the focused cell between Math and Text.',
      category: 'Cells',
      onRun: () => _runFocusedEditable(_notebookView.convertFocusedCell),
    ),
    PaletteAction(
      id: 'delete_cell',
      label: 'Delete Current Cell',
      description: 'Remove the focused cell from the notebook.',
      category: 'Cells',
      onRun: () => _runFocusedEditable(_notebookView.deleteFocusedCell),
    ),
    PaletteAction(
      id: 'new_notebook',
      label: 'New Empty Notebook',
      description: 'Create a blank notebook with example gallery.',
      category: 'Files',
      shortcut: '⇧⌥N',
      onRun: _createNewNotebook,
    ),
    PaletteAction(
      id: 'open_find',
      label: 'Find & Replace',
      description: 'Search and replace text across all cells.',
      category: 'Edit',
      shortcut: '⌘F',
      onRun: () => _findBar.open(),
    ),
    PaletteAction(
      id: 'undo',
      label: 'Undo',
      description: 'Undo the previous notebook edit or evaluation.',
      category: 'Edit',
      shortcut: '⌘Z',
      onRun: () => _client.undo(),
    ),
    PaletteAction(
      id: 'redo',
      label: 'Redo',
      description: 'Redo a previously undone notebook edit.',
      category: 'Edit',
      shortcut: '⇧⌘Z',
      onRun: () => _client.redo(),
    ),
    PaletteAction(
      id: 'recompute_all',
      label: 'Recompute All Cells',
      description:
          'Re-evaluate every math and interpolated text cell from top.',
      category: 'Execution',
      onRun: () => _client.recomputeAll(),
    ),
    PaletteAction(
      id: 'recompute_stale',
      label: 'Recompute Stale Cells',
      description: 'Update dependent cells marked out of date.',
      category: 'Execution',
      onRun: () => _client.recomputeStale(),
    ),
    PaletteAction(
      id: 'clear_session',
      label: 'Clear Session Variables',
      description: 'Reset bound variables, functions, and assumptions.',
      category: 'Session',
      onRun: () => _client.clearSession(),
    ),
    PaletteAction(
      id: 'export_markdown',
      label: 'Export Notebook (.md)',
      description: 'Download the active notebook as portable Markdown.',
      category: 'Files',
      onRun: _exportMarkdown,
    ),
    PaletteAction(
      id: 'export_json',
      label: 'Export Snapshot (.json)',
      description: 'Download the active notebook with evaluated outputs.',
      category: 'Files',
      onRun: _exportJson,
    ),
    PaletteAction(
      id: 'export_html',
      label: 'Export HTML (.html)',
      description: 'Download a standalone printable HTML document.',
      category: 'Files',
      onRun: _exportHtml,
    ),
    PaletteAction(
      id: 'export_latex',
      label: 'Export LaTeX (.tex)',
      description: 'Download a compilable LaTeX article document.',
      category: 'Files',
      onRun: _exportLatex,
    ),
    PaletteAction(
      id: 'copy_share_url',
      label: 'Copy Shareable Link',
      description: 'Copy a URL encoding the current notebook.',
      category: 'Files',
      onRun: _copyShareUrl,
    ),
    PaletteAction(
      id: 'show_files_tab',
      label: 'Show Files Tab',
      description: 'Open local notebook files in the left sidebar.',
      category: 'View',
      onRun: () {
        setSidebarCollapsed(false);
        _leftSidebar.setTab(LeftSidebarTab.files);
      },
    ),
    PaletteAction(
      id: 'show_structure_tab',
      label: 'Show Structure Tab',
      description: 'Inspect document cells and jump to entries.',
      category: 'View',
      onRun: () {
        setSidebarCollapsed(false);
        _leftSidebar.setTab(LeftSidebarTab.structure);
      },
    ),
    PaletteAction(
      id: 'show_settings_tab',
      label: 'Show Settings Tab',
      description: 'Adjust domain, precision, and display preferences.',
      category: 'View',
      onRun: () {
        setSidebarCollapsed(false);
        _leftSidebar.setTab(LeftSidebarTab.settings);
      },
    ),
    PaletteAction(
      id: 'open_guide',
      label: 'Open Nabla Guide',
      description: 'Overview, capabilities, and keyboard shortcuts.',
      category: 'Reference',
      onRun: () {
        _setRightOpen(true);
        _rightSidebar.setTab(RightSidebarTab.guide);
      },
    ),
    PaletteAction(
      id: 'open_math_reference',
      label: 'Open Math Reference',
      description: 'Browse symbolic syntax, commands, and functions.',
      category: 'Reference',
      onRun: () {
        _setRightOpen(true);
        _rightSidebar.setTab(RightSidebarTab.math);
      },
    ),
    PaletteAction(
      id: 'open_text_guide',
      label: 'Open Text & Markdown Guide',
      description: 'Browse Markdown syntax and live {{...}} interpolation.',
      category: 'Reference',
      onRun: () {
        _setRightOpen(true);
        _rightSidebar.setTab(RightSidebarTab.text);
      },
    ),
    PaletteAction(
      id: 'toggle_presentation_mode',
      label: 'Toggle Presentation / Notebook Mode',
      description:
          'Switch between read-only Presentation Mode and Notebook Editor.',
      category: 'View',
      onRun: () => unawaited(_setPresentationMode(!_presentationMode)),
    ),
    PaletteAction(
      id: 'toggle_wide_layout',
      label: 'Toggle Wide / Editorial Layout',
      description: 'Switch the document width between editorial and wide.',
      category: 'View',
      onRun: () => unawaited(
        _setWideLayout(
          _client.document.frontmatter.width != NotebookWidth.wide,
        ),
      ),
    ),
    PaletteAction(
      id: 'toggle_reference_sidebar',
      label: 'Toggle Reference Sidebar',
      description: 'Show or hide the right Math & Text sidebar.',
      category: 'View',
      onRun: () => _setRightOpen(!_isRightOpen),
    ),
    PaletteAction(
      id: 'toggle_theme',
      label: 'Toggle Light / Dark Theme',
      description: 'Switch the color theme across the workspace.',
      category: 'View',
      onRun: () {
        (web.document.querySelector('[data-theme-toggle]') as web.HTMLElement?)
            ?.click();
      },
    ),
  ];

  Future<void> _loadSnapshot(Map<String, Object?> snapshot) async {
    _notebookView.scrollToTop();
    _suppressAutoSave = true;
    try {
      await _client.loadSnapshot(snapshot);
    } finally {
      _suppressAutoSave = false;
    }
    if (_activeFileId != null) {
      NablaPersistence.saveFile(_activeFileId!, _client.document);
    }
    _applyDocumentFrontmatter();
    _notebookView.scrollToTop();
    _leftSidebar.render();
  }

  Future<void> _toggleFocusedCellFlag({
    bool hideCode = false,
    bool hideOutput = false,
    bool pinned = false,
  }) => _runEditable(() async {
    final uid = _notebookView.focusedUid;
    final cell = uid == null ? null : _client.document.cellByUid(uid);
    if (cell is! MathCell) {
      showToast('Focus a math cell first');
      return;
    }
    if (hideCode && !cell.hideCode) {
      _notebookView.focusCell(null);
    }
    await _client.updateCellFlags(
      cell.uid,
      hideCode: hideCode ? !cell.hideCode : null,
      hideOutput: hideOutput ? !cell.hideOutput : null,
      pinned: pinned ? !cell.pinned : null,
    );
  });

  Future<void> _setPresentationMode(bool presentationMode) async {
    _presentationMode = presentationMode;
    if (presentationMode) {
      _notebookView.focusCell(null);
    }
    web.document.body?.classList.toggle(
      'nb-presentation-mode',
      presentationMode,
    );
    _findBar.syncMode();
    await _client.updateFrontmatter(
      mode: presentationMode
          ? NotebookMode.presentation
          : NotebookMode.notebook,
    );
    _refreshLayoutAfterModeChange();
  }

  Future<void> _setWideLayout(bool wide) async {
    web.document.body?.classList.toggle('nb-wide-layout', wide);
    await _client.updateFrontmatter(
      width: wide ? NotebookWidth.wide : NotebookWidth.editorial,
    );
    _refreshLayoutAfterModeChange();
  }

  void _refreshLayoutAfterModeChange() {
    _leftSidebar.render();
    Timer(const Duration(milliseconds: 60), () {
      web.window.dispatchEvent(web.Event('resize'));
    });
  }

  Future<void> _updateMetadata({
    String? title,
    String? description,
    String? author,
  }) async {
    if (title != null && _activeFileId != null) {
      NablaPersistence.renameFile(_activeFileId!, title);
    }
    await _client.updateFrontmatter(
      title: title,
      description: description,
      author: author,
    );
    _syncDocumentTitle();
    _leftSidebar.render();
  }

  void _syncDocumentTitle([String? titleOverride]) {
    final title = titleOverride ?? _client.document.frontmatter.title;
    if (title != null) {
      web.document.title = title;
    } else if (_activeFileId != null || _ephemeralTitle != null) {
      web.document.title = _activeFileName();
    }
  }

  void _applyFrontmatterLayout(
    NotebookFrontmatter fm, {
    bool closeSidebarsOnPresentation = false,
  }) {
    final isPresentation = fm.mode == NotebookMode.presentation;
    _presentationMode = isPresentation;
    if (isPresentation) {
      _notebookView.focusCell(null);
    }
    web.document.body?.classList
      ?..toggle('nb-presentation-mode', isPresentation)
      ..toggle('nb-wide-layout', fm.width == NotebookWidth.wide);
    _findBar.syncMode();
    if (closeSidebarsOnPresentation && isPresentation) {
      setSidebarCollapsed(true, persist: false);
      _setRightOpen(false, persist: false);
    }
    _syncDocumentTitle(fm.title);
    _refreshLayoutAfterModeChange();
  }

  void _applyFrontmatterPreview(String markdown) {
    final preview = NotebookDocument()..loadFromMarkdown(markdown);
    _applyFrontmatterLayout(preview.frontmatter);
    _initSidebars();
  }

  void _applyDocumentFrontmatter() => _applyFrontmatterLayout(
    _client.document.frontmatter,
    closeSidebarsOnPresentation: true,
  );

  String _downloadBaseName() {
    final name = _activeFileName();
    final safe = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (safe.isNotEmpty) return safe;
    return 'notebook';
  }

  void _wireHeader() {
    _busyBadge = web.document.getElementById('nb-busy')! as web.HTMLSpanElement
      ..title = 'Click to cancel computation'
      ..setAttribute('role', 'button')
      ..onclick = ((web.MouseEvent _) {
        if (!_client.isBusy) return;
        trackAction(ActionType.button, 'cancel_evaluation', group: 'execution');
        _client.cancel();
        showToast('Evaluation cancelled');
      }).toJS;
    web.document.getElementById('nb-palette-btn')
      ?..innerHTML = NablaIcons.commandPalette.toJS
      ..addEventListener(
        'click',
        ((web.Event _) {
          trackAction(ActionType.button, 'open_palette', group: 'view');
          _palette.open();
        }).toJS,
      );
    _undoBtn = web.document.getElementById('nb-undo')! as web.HTMLButtonElement
      ..innerHTML = NablaIcons.undo.toJS
      ..onclick = ((web.MouseEvent _) {
        if (_client.canUndo) {
          trackAction(ActionType.button, 'undo', group: 'edit');
        }
        _client.undo();
      }).toJS;
    _redoBtn = web.document.getElementById('nb-redo')! as web.HTMLButtonElement
      ..innerHTML = NablaIcons.redo.toJS
      ..onclick = ((web.MouseEvent _) {
        if (_client.canRedo) {
          trackAction(ActionType.button, 'redo', group: 'edit');
        }
        _client.redo();
      }).toJS;
    _helpBtn =
        web.document.getElementById('nb-help-btn')! as web.HTMLButtonElement
          ..innerHTML = NablaIcons.help.toJS
          ..onclick = ((web.MouseEvent _) {
            final nextOpen = !_isRightOpen;
            trackAction(
              ActionType.button,
              nextOpen ? 'open_reference' : 'close_reference',
              group: 'view',
            );
            _setRightOpen(nextOpen);
          }).toJS;
    final installEl = web.document.getElementById('nb-install-btn');
    if (installEl != null && installEl.isA<web.HTMLButtonElement>()) {
      final btn = installEl as web.HTMLButtonElement
        ..innerHTML = NablaIcons.install.toJS
        ..onclick = ((web.MouseEvent _) {
          trackAction(ActionType.button, 'install_app', group: 'app');
          unawaited(_installApp());
        }).toJS;
      setHidden(btn, true);
      _installBtn = btn;
    }

    setupSidebarToggle(
      onToggled: (collapsed) {
        if (!collapsed && isMobileViewport() && _isRightOpen) {
          _setRightOpen(false, persist: false);
        }
        web.window.dispatchEvent(web.Event('resize'));
      },
    );
  }

  void _initSidebars() {
    if (isMobileViewport() || _presentationMode) {
      setSidebarCollapsed(true, persist: false);
      _setRightOpen(false, persist: false);
      return;
    }
    final savedCollapsed =
        web.window.localStorage.getItem('data_sidebar_collapsed') == 'true';
    setSidebarCollapsed(savedCollapsed, persist: false);
    _setRightOpen(NablaPersistence.rightSidebarOpen(), persist: false);
  }

  void _setRightOpen(bool open, {bool persist = true}) {
    final body = web.document.body;
    if (body == null) return;
    if (open && isMobileViewport() && !isSidebarCollapsed()) {
      setSidebarCollapsed(true, persist: false);
    }
    body.classList.toggle('nb-right-open', open);
    _helpBtn
      ..classList.toggle('active', open)
      ..setAttribute('aria-expanded', open ? 'true' : 'false');
    if (persist && !isMobileViewport()) {
      NablaPersistence.setRightSidebarOpen(open);
    }
    Timer(const Duration(milliseconds: 280), () {
      web.window.dispatchEvent(web.Event('resize'));
    });
  }

  void _onProgressChanged(int completed, int total) {
    _progressCompleted = completed;
    _progressTotal = total;
    _busyBadge.style.display = 'inline-flex';
    _busyBadge.textContent = 'Evaluating $completed/$total · Cancel';
  }

  void _onBusyChanged(bool isBusy, int elapsedMs) {
    if (!isBusy) {
      _progressCompleted = 0;
      _progressTotal = 0;
      _busyBadge.style.display = 'none';
      return;
    }
    _busyBadge.style.display = 'inline-flex';
    final secs = (elapsedMs / 1000).toStringAsFixed(1);
    _busyBadge.textContent = _progressTotal > 0
        ? 'Evaluating $_progressCompleted/$_progressTotal (${secs}s) · Cancel'
        : 'Computing (${secs}s) · Cancel';
  }

  void _syncPresentationFromFrontmatter() {
    final fm = _client.document.frontmatter;
    final nextPresentation = fm.mode == NotebookMode.presentation;
    final nextWide = fm.width == NotebookWidth.wide;
    final body = web.document.body;
    final prevWide = body?.classList.contains('nb-wide-layout') ?? false;
    var layoutChanged = false;

    if (_presentationMode != nextPresentation ||
        (body?.classList.contains('nb-presentation-mode') ?? false) !=
            nextPresentation) {
      _presentationMode = nextPresentation;
      if (nextPresentation) {
        _notebookView.focusCell(null);
      }
      body?.classList.toggle('nb-presentation-mode', nextPresentation);
      _findBar.syncMode();
      layoutChanged = true;
    }
    if (prevWide != nextWide) {
      body?.classList.toggle('nb-wide-layout', nextWide);
      layoutChanged = true;
    }
    _syncDocumentTitle();
    if (layoutChanged) {
      Timer(const Duration(milliseconds: 60), () {
        web.window.dispatchEvent(web.Event('resize'));
      });
    }
  }

  void _onStateUpdated({bool liveControl = false}) {
    _undoBtn.disabled = !_client.canUndo;
    _redoBtn.disabled = !_client.canRedo;
    if (!liveControl) {
      _syncPresentationFromFrontmatter();
    }
    if (!_suppressAutoSave && _activeFileId != null) {
      final fileId = _activeFileId!;
      _saveDebounceTimer?.cancel();
      if (liveControl) {
        _saveDebounceTimer = Timer(const Duration(milliseconds: 400), () {
          if (_activeFileId == fileId) {
            NablaPersistence.saveFile(fileId, _client.document);
          }
        });
      } else {
        NablaPersistence.saveFile(fileId, _client.document);
      }
    }
    _notebookView.render();
    if (!liveControl) {
      _leftSidebar.render();
    }
  }

  bool _isStandaloneDisplayMode() =>
      web.window.matchMedia('(display-mode: standalone)').matches ||
      (web.window.navigator as JSObject)['standalone'] == true.toJS;

  void _notifyInstalledOnce() {
    if (_installNotified) return;
    _installNotified = true;
    showToast('Nabla installed');
  }

  void _initInstallPrompt() {
    if (_isStandaloneDisplayMode()) {
      _installPrompt = null;
      _capturedInstallPrompt = null;
      _syncInstallAvailability();
      return;
    }
    final captured = _capturedInstallPrompt;
    if (captured != null) {
      _installPrompt = captured;
      _installNotified = false;
      _syncInstallAvailability();
    }
    web.window.addEventListener(
      'beforeinstallprompt',
      ((web.Event event) {
        if (!_notebookView.root.isConnected &&
            !(_installBtn?.isConnected ?? false)) {
          return;
        }
        event.preventDefault();
        if (_isStandaloneDisplayMode()) return;
        final promptEvent = event as _BeforeInstallPromptEvent;
        _installPrompt = promptEvent;
        _capturedInstallPrompt = promptEvent;
        _installNotified = false;
        _syncInstallAvailability();
      }).toJS,
    );
    web.window.addEventListener(
      'appinstalled',
      ((web.Event _) {
        if (!_notebookView.root.isConnected &&
            !(_installBtn?.isConnected ?? false)) {
          return;
        }
        _installPrompt = null;
        _capturedInstallPrompt = null;
        _syncInstallAvailability();
        _notifyInstalledOnce();
      }).toJS,
    );
  }

  void _syncInstallAvailability() {
    final canInstall = _installPrompt != null && !_isStandaloneDisplayMode();
    final btn = _installBtn;
    if (btn != null) {
      setHidden(btn, !canInstall);
    }
    _notebookView.setCanInstall(canInstall);
  }

  Future<void> _installApp() async {
    final promptEvent = _installPrompt;
    if (promptEvent == null) {
      showToast('Use your browser menu to install this app');
      return;
    }
    _installPrompt = null;
    _capturedInstallPrompt = null;
    _syncInstallAvailability();
    try {
      if (promptEvent.has('prompt')) {
        final result = promptEvent.prompt();
        if (result != null && result.isA<JSPromise>()) {
          await (result as JSPromise).toDart;
        }
      }
      if (promptEvent.has('userChoice')) {
        final choicePromise = promptEvent.userChoice;
        if (choicePromise != null && choicePromise.isA<JSPromise>()) {
          final choice = await choicePromise.toDart;
          if (choice.outcome == 'accepted') {
            _notifyInstalledOnce();
          }
        }
      }
    } on Object {
      showToast('Use your browser menu to install this app');
    }
  }
}

extension type _BeforeInstallPromptEvent._(JSObject _) implements web.Event {
  external JSAny? prompt();
  external JSPromise<_InstallChoiceOutcome>? get userChoice;
}

extension type _InstallChoiceOutcome._(JSObject _) implements JSObject {
  external String get outcome;
}

@JS('__nablaInstallPrompt')
external _BeforeInstallPromptEvent? get _capturedInstallPrompt;

@JS('__nablaInstallPrompt')
external set _capturedInstallPrompt(_BeforeInstallPromptEvent? value);
