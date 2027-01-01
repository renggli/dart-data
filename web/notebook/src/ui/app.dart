import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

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

/// Top-level coordinator for the Symbolic Notebook web application.
final class NotebookApp {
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
    _notebookView = NotebookView(
      _client,
      onFocusChanged: () => _leftSidebar.render(),
      onLoadExample: _loadExampleIntoCurrentOrNew,
      onInstallApp: _installApp,
      initialLoading: true,
    );

    _findBar = FindBar(
      getCells: () => _client.document.cells,
      onHighlightMatches: _notebookView.highlightSearchMatches,
      onReplaceCell: (cell, nextSource) => switch (cell) {
        MathCell() => _client.evalCell(nextSource, uid: cell.uid),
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
        final entry = NotebookPersistence.findFile(fileId);
        if (entry == null) return;
        _ephemeralTitle = null;
        _activeFileId = entry.id;
        NotebookPersistence.setActiveFileId(entry.id);
        _clearOpenQueryParam();
        _notebookView.focusCell(null);
        await _loadSnapshot(entry.snapshot);
      },
      onRenameFile: (fileId, name) {
        NotebookPersistence.renameFile(fileId, name);
        _leftSidebar.render();
      },
      onDeleteFile: (fileId) async {
        final next = NotebookPersistence.deleteFile(fileId);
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
          final uid = await _client.evalCell(
            "$varName := fromcsv('$escaped'$sepArg)",
          );
          _notebookView.focusCell(uid);
          return;
        }
        final entry = NotebookPersistence.createFile(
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
            _applyDocumentFrontmatter();
            _notebookView.scrollToTop();
            return;
          } on Object {
            // Fall through to markdown import
          }
        }
        await _client.importMarkdown(content);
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
      onInsertMathCell: () async {
        if (_presentationMode) return;
        final uid = await _client.evalCell('');
        _notebookView.focusCell(uid);
      },
      onInsertTextCell: () async {
        if (_presentationMode) return;
        final uid = await _client.insertMarkdown('');
        _notebookView.focusCell(uid);
      },
      onTerminalAction: () {
        if (isMobileViewport()) setSidebarCollapsed(true);
      },
      getPresentationMode: () => _presentationMode,
      onTogglePresentationMode: (v) =>
          unawaited(_setPresentationMode(v, syncFrontmatter: true)),
      onToggleWideLayout: (wide) =>
          unawaited(_setWideLayout(wide, syncFrontmatter: true)),
      onUpdateMetadata: ({title, description, author}) => unawaited(
        _updateMetadata(title: title, description: description, author: author),
      ),
    );

    _rightSidebar = RightSidebar(
      registry: _client.registry,
      env: _client.env,
      onInsertMathExample: (code) async {
        if (_presentationMode) {
          showToast('Switch to Notebook mode to edit cells');
          return;
        }
        final uid = await _client.evalCell(code);
        _notebookView.focusCell(uid);
      },
      onInsertTextExample: (md) async {
        if (_presentationMode) {
          showToast('Switch to Notebook mode to edit cells');
          return;
        }
        final uid = await _client.insertMarkdown(md);
        _notebookView.focusCell(uid);
      },
      onMobileExampleInserted: () {
        if (isMobileViewport()) _setRightOpen(false);
      },
    );

    _palette = CommandPalette(
      registry: _client.registry,
      env: _client.env,
      actions: _buildPaletteActions(),
      onInsert: (snippet) async {
        if (_presentationMode) {
          showToast('Switch to Notebook mode to edit cells');
          return;
        }
        final uid = await _client.evalCell(snippet);
        _notebookView.focusCell(uid);
      },
    );

    _wireHeader();
    _initInstallPrompt();

    web.document.getElementById('nb-left-sidebar')?.append(_leftSidebar.root);
    web.document.getElementById('nb-right-sidebar')?.append(_rightSidebar.root);
    web.document
        .getElementById('notebook-mount')
        ?.replaceChildren(_notebookView.root);
    web.document.body?.append(_palette.backdrop);
    web.document.body?.append(_findBar.root);

    final openPath = NotebookPersistence.parseOpenNotebookPath(
      web.window.location.search,
    );
    final openMdFuture = openPath != null ? _fetchText(openPath) : null;
    final examplesFuture = _loadExamples();
    unawaited(examplesFuture.then(_notebookView.setExamples));
    unawaited(_loadHelpCatalog());

    var loadedFromOpenPath = false;
    try {
      // Load persisted notebook, shared Markdown URL, or bootstrap initial file
      await NotebookPersistence.init();
      final initial = NotebookPersistence.loadInitial();
      if (initial.sharedMarkdown != null && initial.entry != null) {
        _activeFileId = initial.entry!.id;
        _applyFrontmatterPreview(initial.sharedMarkdown!);
        _notebookView.scrollToTop();
        await _client.importMarkdown(initial.sharedMarkdown!);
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
          final title = NotebookPersistence.extractNotebookTitle(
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
          final entry = NotebookPersistence.createFile(
            name: 'Untitled Notebook',
          );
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

    NotebookShortcuts.attach(
      onOpenPalette: _palette.open,
      onFind: _findBar.open,
      onUndo: () => _client.undo(),
      onRedo: () => _client.redo(),
      onNewMathCell: () async {
        if (_presentationMode) return;
        final uid = await _client.evalCell('');
        _notebookView.focusCell(uid);
      },
      onNewTextCell: () async {
        if (_presentationMode) return;
        final uid = await _client.insertMarkdown('');
        _notebookView.focusCell(uid);
      },
      onNewNotebook: _createNewNotebook,
      onPrevCell: () => _notebookView.focusAdjacentCell(-1),
      onNextCell: () => _notebookView.focusAdjacentCell(1),
      onMoveCellUp: () => unawaited(_notebookView.moveFocusedCell(-1)),
      onMoveCellDown: () => unawaited(_notebookView.moveFocusedCell(1)),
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
    if (NotebookPersistence.parseOpenNotebookPath(web.window.location.search) ==
        null) {
      return;
    }
    final cleanUrl = web.window.location.href.split('#').first.split('?').first;
    web.window.history.replaceState(null, '', cleanUrl);
  }

  Future<List<NotebookExample>> _loadExamples() async {
    try {
      final response = await web.window
          .fetch('notebooks/index.json'.toJS)
          .toDart;
      if (!response.ok) return const [];
      final raw = (await response.text().toDart).toDart;
      return NotebookExample.parseJson(raw);
    } on Object {
      return const [];
    }
  }

  Future<String?> _fetchExampleMarkdown(NotebookExample ex) =>
      _fetchText(ex.file);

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
    final entry = NotebookPersistence.createFile(name: 'Untitled Notebook');
    _activeFileId = entry.id;
    _notebookView.focusCell(null);
    await _loadSnapshot(entry.snapshot);
  }

  Future<void> _loadExampleIntoCurrentOrNew(NotebookExample ex) async {
    _notebookView.setLoading(true);
    try {
      final md = await _fetchExampleMarkdown(ex);
      if (md == null) {
        showToast('Could not load example notebook');
        return;
      }
      _ephemeralTitle = null;
      _clearOpenQueryParam();
      if (_activeFileId != null) {
        NotebookPersistence.renameFile(_activeFileId!, ex.title);
      } else {
        final entry = NotebookPersistence.createFile(name: ex.title);
        _activeFileId = entry.id;
      }
      _notebookView
        ..focusCell(null)
        ..scrollToTop();
      _applyFrontmatterPreview(md);
      await _client.importMarkdown(md);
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
      final entry = NotebookPersistence.findFile(_activeFileId!);
      if (entry != null && entry.name.trim().isNotEmpty) return entry.name;
    }
    if (_ephemeralTitle != null && _ephemeralTitle!.trim().isNotEmpty) {
      return _ephemeralTitle!;
    }
    return 'Notebook';
  }

  void _copyShareUrl() {
    final url = NotebookPersistence.buildShareUrl(_client.document);
    copyToClipboard(url);
    if (url.length > 8000) {
      showToast(
        'Share link copied (${url.length} chars — may exceed URL limits)',
      );
    } else {
      showCopyToast('Share link');
    }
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
  }) async {
    if (_presentationMode) {
      showToast('Switch to Notebook mode to edit cells');
      return;
    }
    if (!await action()) {
      showToast(emptyMessage);
    }
  }

  List<PaletteAction> _buildPaletteActions() => [
    PaletteAction(
      id: 'new-math',
      label: 'New Math Cell',
      description: 'Insert a math cell below the focused cell (or at the end).',
      category: 'Cells',
      shortcut: '⇧⌥M',
      onRun: () => _runEditable(
        () => _notebookView.insertCellBelowFocused(isMath: true),
      ),
    ),
    PaletteAction(
      id: 'new-text',
      label: 'New Text Cell',
      description: 'Insert a text cell below the focused cell (or at the end).',
      category: 'Cells',
      shortcut: '⇧⌥T',
      onRun: () => _runEditable(
        () => _notebookView.insertCellBelowFocused(isMath: false),
      ),
    ),
    PaletteAction(
      id: 'eval-cell',
      label: 'Evaluate Current Cell',
      description: 'Run the focused math cell or render the focused text cell.',
      category: 'Cells',
      shortcut: '⇧↵',
      onRun: () => _runFocusedEditable(_notebookView.evaluateFocusedCell),
    ),
    PaletteAction(
      id: 'approx-cell',
      label: 'Approximate Current Cell',
      description: 'Numerically evaluate the focused math cell.',
      category: 'Cells',
      shortcut: '⌥↵',
      onRun: () => _runFocusedEditable(
        () => _notebookView.evaluateFocusedCell(approx: true),
        emptyMessage: 'Focus a math cell first',
      ),
    ),
    PaletteAction(
      id: 'copy-result',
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
      id: 'copy-latex',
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
      id: 'toggle-hide-code',
      label: 'Hide / Show Code (Current Cell)',
      description: 'Collapse or show input code on the focused math cell.',
      category: 'Cells',
      onRun: () => unawaited(_toggleFocusedCellFlag(hideCode: true)),
    ),
    PaletteAction(
      id: 'toggle-hide-output',
      label: 'Hide / Show Output (Current Cell)',
      description: 'Hide or show evaluated output on the focused math cell.',
      category: 'Cells',
      onRun: () => unawaited(_toggleFocusedCellFlag(hideOutput: true)),
    ),
    PaletteAction(
      id: 'toggle-pin-cell',
      label: 'Pin / Unpin to Top (Current Cell)',
      description: 'Pin or unpin the focused math cell while scrolling.',
      category: 'Cells',
      onRun: () => unawaited(_toggleFocusedCellFlag(pinned: true)),
    ),
    PaletteAction(
      id: 'move-cell-up',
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
      id: 'move-cell-down',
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
      id: 'duplicate-cell',
      label: 'Duplicate Current Cell',
      description: 'Create a copy of the focused cell below it.',
      category: 'Cells',
      onRun: () => _runFocusedEditable(_notebookView.duplicateFocusedCell),
    ),
    PaletteAction(
      id: 'convert-cell',
      label: 'Convert Cell Type (Math / Text)',
      description: 'Switch the focused cell between Math and Text.',
      category: 'Cells',
      onRun: () => _runFocusedEditable(_notebookView.convertFocusedCell),
    ),
    PaletteAction(
      id: 'delete-cell',
      label: 'Delete Current Cell',
      description: 'Remove the focused cell from the notebook.',
      category: 'Cells',
      onRun: () => _runFocusedEditable(_notebookView.deleteFocusedCell),
    ),
    PaletteAction(
      id: 'new-notebook',
      label: 'New Empty Notebook',
      description: 'Create a blank notebook with example gallery.',
      category: 'Files',
      shortcut: '⇧⌥N',
      onRun: _createNewNotebook,
    ),
    PaletteAction(
      id: 'find-replace',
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
      id: 'recompute-all',
      label: 'Recompute All Cells',
      description:
          'Re-evaluate every math and interpolated text cell from top.',
      category: 'Execution',
      onRun: () => _client.recomputeAll(),
    ),
    PaletteAction(
      id: 'recompute-stale',
      label: 'Recompute Stale Cells',
      description: 'Update dependent cells marked out of date.',
      category: 'Execution',
      onRun: () => _client.recomputeStale(),
    ),
    PaletteAction(
      id: 'clear-session',
      label: 'Clear Session Variables',
      description: 'Reset bound variables, functions, and assumptions.',
      category: 'Session',
      onRun: () => _client.clearSession(),
    ),
    PaletteAction(
      id: 'export-md',
      label: 'Export Notebook (.md)',
      description: 'Download the active notebook as portable Markdown.',
      category: 'Files',
      onRun: _exportMarkdown,
    ),
    PaletteAction(
      id: 'export-json',
      label: 'Export Snapshot (.json)',
      description: 'Download the active notebook with evaluated outputs.',
      category: 'Files',
      onRun: _exportJson,
    ),
    PaletteAction(
      id: 'export-html',
      label: 'Export HTML (.html)',
      description: 'Download a standalone printable HTML document.',
      category: 'Files',
      onRun: _exportHtml,
    ),
    PaletteAction(
      id: 'export-latex',
      label: 'Export LaTeX (.tex)',
      description: 'Download a compilable LaTeX article document.',
      category: 'Files',
      onRun: _exportLatex,
    ),
    PaletteAction(
      id: 'copy-share-link',
      label: 'Copy Shareable Link',
      description: 'Copy a URL encoding the current notebook.',
      category: 'Files',
      onRun: _copyShareUrl,
    ),
    PaletteAction(
      id: 'left-files',
      label: 'Show Files Tab',
      description: 'Open local notebook files in the left sidebar.',
      category: 'View',
      onRun: () {
        setSidebarCollapsed(false);
        _leftSidebar.setTab(LeftSidebarTab.files);
      },
    ),
    PaletteAction(
      id: 'left-structure',
      label: 'Show Structure Tab',
      description: 'Inspect document cells and jump to entries.',
      category: 'View',
      onRun: () {
        setSidebarCollapsed(false);
        _leftSidebar.setTab(LeftSidebarTab.structure);
      },
    ),
    PaletteAction(
      id: 'left-settings',
      label: 'Show Settings Tab',
      description: 'Adjust domain, precision, and display preferences.',
      category: 'View',
      onRun: () {
        setSidebarCollapsed(false);
        _leftSidebar.setTab(LeftSidebarTab.settings);
      },
    ),
    PaletteAction(
      id: 'right-guide',
      label: 'Open Notebook Guide',
      description: 'Overview, capabilities, and keyboard shortcuts.',
      category: 'Reference',
      onRun: () {
        _setRightOpen(true);
        _rightSidebar.setTab(RightSidebarTab.guide);
      },
    ),
    PaletteAction(
      id: 'right-math',
      label: 'Open Math Reference',
      description: 'Browse symbolic syntax, commands, and functions.',
      category: 'Reference',
      onRun: () {
        _setRightOpen(true);
        _rightSidebar.setTab(RightSidebarTab.math);
      },
    ),
    PaletteAction(
      id: 'right-text',
      label: 'Open Text & Markdown Guide',
      description: 'Browse Markdown syntax and live {{...}} interpolation.',
      category: 'Reference',
      onRun: () {
        _setRightOpen(true);
        _rightSidebar.setTab(RightSidebarTab.text);
      },
    ),
    PaletteAction(
      id: 'toggle-presentation-mode',
      label: 'Toggle Presentation / Notebook Mode',
      description:
          'Switch between read-only Presentation Mode and Notebook Editor.',
      category: 'View',
      onRun: () => unawaited(
        _setPresentationMode(!_presentationMode, syncFrontmatter: true),
      ),
    ),
    PaletteAction(
      id: 'toggle-wide-layout',
      label: 'Toggle Wide / Editorial Layout',
      description: 'Switch the document width between editorial and wide.',
      category: 'View',
      onRun: () => unawaited(
        _setWideLayout(
          _client.document.frontmatter.width != NotebookWidth.wide,
          syncFrontmatter: true,
        ),
      ),
    ),
    PaletteAction(
      id: 'toggle-help',
      label: 'Toggle Reference Sidebar',
      description: 'Show or hide the right Math & Text sidebar.',
      category: 'View',
      onRun: () => _setRightOpen(!_isRightOpen),
    ),
    PaletteAction(
      id: 'toggle-theme',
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
      NotebookPersistence.saveFile(_activeFileId!, _client.document);
    }
    _applyDocumentFrontmatter();
    _notebookView.scrollToTop();
    _leftSidebar.render();
  }

  Future<void> _toggleFocusedCellFlag({
    bool hideCode = false,
    bool hideOutput = false,
    bool pinned = false,
  }) async {
    if (_presentationMode) {
      showToast('Switch to Notebook mode to edit cells');
      return;
    }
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
  }

  Future<void> _setPresentationMode(
    bool presentationMode, {
    bool syncFrontmatter = false,
  }) async {
    _presentationMode = presentationMode;
    if (presentationMode) {
      _notebookView.focusCell(null);
    }
    web.document.body?.classList.toggle(
      'nb-presentation-mode',
      presentationMode,
    );
    _findBar.syncMode();
    if (syncFrontmatter) {
      await _client.updateFrontmatter(
        mode: presentationMode
            ? NotebookMode.presentation
            : NotebookMode.notebook,
      );
    }
    _refreshLayoutAfterModeChange();
  }

  Future<void> _setWideLayout(bool wide, {bool syncFrontmatter = false}) async {
    web.document.body?.classList.toggle('nb-wide-layout', wide);
    if (syncFrontmatter) {
      await _client.updateFrontmatter(
        width: wide ? NotebookWidth.wide : NotebookWidth.editorial,
      );
    }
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
    await _client.updateFrontmatter(
      title: title,
      description: description,
      author: author,
    );
    final savedTitle = _client.document.frontmatter.title;
    if (_activeFileId != null && savedTitle != null) {
      NotebookPersistence.renameFile(_activeFileId!, savedTitle);
    }
    _syncDocumentTitle();
    _leftSidebar.render();
  }

  void _syncDocumentTitle() {
    final fmTitle = _client.document.frontmatter.title;
    if (fmTitle != null) {
      web.document.title = fmTitle;
    } else if (_activeFileId != null || _ephemeralTitle != null) {
      web.document.title = _activeFileName();
    }
  }

  void _applyFrontmatterPreview(String markdown) {
    final preview = NotebookDocument()..loadFromMarkdown(markdown);
    final fm = preview.frontmatter;
    final isPresentation = fm.mode == NotebookMode.presentation;
    unawaited(_setPresentationMode(isPresentation));
    unawaited(_setWideLayout(fm.width == NotebookWidth.wide));
    if (fm.title != null) {
      web.document.title = fm.title!;
    } else if (_activeFileId != null || _ephemeralTitle != null) {
      web.document.title = _activeFileName();
    }
    _initSidebars();
  }

  void _applyDocumentFrontmatter() {
    final fm = _client.document.frontmatter;
    final isPresentation = fm.mode == NotebookMode.presentation;
    unawaited(_setPresentationMode(isPresentation));
    unawaited(_setWideLayout(fm.width == NotebookWidth.wide));
    if (isPresentation) {
      setSidebarCollapsed(true, persist: false);
      _setRightOpen(false, persist: false);
    }
    _syncDocumentTitle();
  }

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
        _client.cancel();
        showToast('Evaluation cancelled');
      }).toJS;
    web.document.getElementById('nb-palette-btn')
      ?..innerHTML = NbIcons.commandPalette.toJS
      ..addEventListener('click', ((web.Event _) => _palette.open()).toJS);
    _undoBtn = web.document.getElementById('nb-undo')! as web.HTMLButtonElement
      ..innerHTML = NbIcons.undo.toJS
      ..onclick = ((web.MouseEvent _) => _client.undo()).toJS;
    _redoBtn = web.document.getElementById('nb-redo')! as web.HTMLButtonElement
      ..innerHTML = NbIcons.redo.toJS
      ..onclick = ((web.MouseEvent _) => _client.redo()).toJS;
    _helpBtn =
        web.document.getElementById('nb-help-btn')! as web.HTMLButtonElement
          ..innerHTML = NbIcons.help.toJS
          ..onclick = ((web.MouseEvent _) => _setRightOpen(!_isRightOpen)).toJS;
    final installEl = web.document.getElementById('nb-install-btn');
    if (installEl != null && installEl.isA<web.HTMLButtonElement>()) {
      final btn = installEl as web.HTMLButtonElement
        ..innerHTML = NbIcons.install.toJS
        ..onclick = ((web.MouseEvent _) => unawaited(_installApp())).toJS;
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
    _setRightOpen(NotebookPersistence.rightSidebarOpen(), persist: false);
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
      NotebookPersistence.setRightSidebarOpen(open);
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
            NotebookPersistence.saveFile(fileId, _client.document);
          }
        });
      } else {
        NotebookPersistence.saveFile(fileId, _client.document);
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
    showToast('Notebook app installed');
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

@JS('__nbInstallPrompt')
external _BeforeInstallPromptEvent? get _capturedInstallPrompt;

@JS('__nbInstallPrompt')
external set _capturedInstallPrompt(_BeforeInstallPromptEvent? value);
