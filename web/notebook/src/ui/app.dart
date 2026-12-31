import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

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
  web.HTMLButtonElement? _modeToggleBtn;
  late final web.HTMLButtonElement _undoBtn;
  late final web.HTMLButtonElement _redoBtn;
  late final web.HTMLButtonElement _helpBtn;

  String? _activeFileId;
  String? _ephemeralTitle;
  bool _appMode = false;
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
    );

    _findBar = FindBar(
      getCells: () => _client.document.cells,
      onHighlightMatches: _notebookView.highlightSearchMatches,
      onReplaceCell: (cell, nextSource) => switch (cell) {
        MathCell() => _client.evalCell(nextSource, uid: cell.uid),
        MarkdownCell() => _client.updateMarkdown(cell.uid, nextSource),
      },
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
      onDeleteCell: (uid) => _client.deleteCell(uid),
      onInsertMathCell: () async {
        final uid = await _client.evalCell('');
        _notebookView.focusCell(uid);
      },
      onInsertTextCell: () async {
        final uid = await _client.insertMarkdown('');
        _notebookView.focusCell(uid);
      },
      onTerminalAction: () {
        if (isMobileViewport()) setSidebarCollapsed(true);
      },
    );

    _rightSidebar = RightSidebar(
      registry: _client.registry,
      env: _client.env,
      onInsertMathExample: (code) async {
        final uid = await _client.evalCell(code);
        _notebookView.focusCell(uid);
      },
      onInsertTextExample: (md) async {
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
        final uid = await _client.evalCell(snippet);
        _notebookView.focusCell(uid);
      },
    );

    _wireHeader();

    web.document.getElementById('nb-left-sidebar')?.append(_leftSidebar.root);
    web.document.getElementById('nb-right-sidebar')?.append(_rightSidebar.root);
    web.document.getElementById('notebook-mount')?.append(_notebookView.root);
    web.document.body?.append(_palette.backdrop);
    web.document.body?.append(_findBar.root);

    final examples = await _loadExamples();
    _notebookView.setExamples(examples);
    unawaited(_loadHelpCatalog());

    // Load persisted notebook, shared Markdown URL, or bootstrap initial file
    await NotebookPersistence.init();
    _initSidebars();
    final initial = NotebookPersistence.loadInitial();
    final openPath = NotebookPersistence.parseOpenNotebookPath(
      web.window.location.search,
    );
    var loadedFromOpenPath = false;
    if (initial.sharedMarkdown != null && initial.entry != null) {
      _activeFileId = initial.entry!.id;
      _notebookView.scrollToTop();
      await _client.importMarkdown(initial.sharedMarkdown!);
      _applyDocumentFrontmatter();
      final base = web.window.location.href.split('#').first;
      web.window.history.replaceState(null, '', base);
      loadedFromOpenPath = true;
    } else if (openPath != null) {
      final md = await _fetchRelativeMarkdown(openPath);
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
      } else if (examples.isNotEmpty) {
        final firstMd = await _fetchExampleMarkdown(examples.first);
        if (firstMd != null) {
          final entry = NotebookPersistence.createFile(
            name: examples.first.title,
          );
          _activeFileId = entry.id;
          _notebookView.scrollToTop();
          await _client.importMarkdown(firstMd);
          _applyDocumentFrontmatter();
        } else {
          final entry = NotebookPersistence.createFile(
            name: 'Untitled Notebook',
          );
          _activeFileId = entry.id;
        }
      } else {
        final entry = NotebookPersistence.createFile(name: 'Untitled Notebook');
        _activeFileId = entry.id;
      }
    }

    NotebookShortcuts.attach(
      onOpenPalette: _palette.open,
      onFind: _findBar.open,
      onUndo: () => _client.undo(),
      onRedo: () => _client.redo(),
      onNewMathCell: () async {
        final uid = await _client.evalCell('');
        _notebookView.focusCell(uid);
      },
      onNewTextCell: () async {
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
      final response = await web.window.fetch('examples.json'.toJS).toDart;
      if (!response.ok) return const [];
      final raw = (await response.text().toDart).toDart;
      return NotebookExample.parseJson(raw);
    } on Object {
      return const [];
    }
  }

  Future<String?> _fetchExampleMarkdown(NotebookExample ex) =>
      _fetchRelativeMarkdown(ex.file);

  Future<String?> _fetchRelativeMarkdown(String path) async {
    try {
      final response = await web.window.fetch(path.toJS).toDart;
      if (!response.ok) return null;
      return (await response.text().toDart).toDart;
    } on Object {
      return null;
    }
  }

  Future<void> _loadHelpCatalog() async {
    Future<String?> fetchText(String path) async {
      try {
        final response = await web.window.fetch(path.toJS).toDart;
        if (!response.ok) return null;
        return (await response.text().toDart).toDart;
      } on Object {
        return null;
      }
    }

    try {
      final rawIndex = await fetchText('help/index.json');
      if (rawIndex == null) return;
      final index = HelpIndex.parseJson(rawIndex);

      final catFutures = [
        for (final cat in index.categories)
          fetchText(cat.file).then(
            (raw) => raw == null
                ? const <HelpEntryDoc>[]
                : HelpEntryDoc.parseListJson(raw, category: cat.id),
          ),
      ];
      final guideFuture = fetchText(index.guideFile)
          .then((raw) => raw == null ? null : GuideDoc.parseJson(raw));
      final textFuture = fetchText(index.textFile)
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
    await _client.importMarkdown(md);
    _applyDocumentFrontmatter();
    _notebookView.scrollToTop();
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

  List<PaletteAction> _buildPaletteActions() => [
    PaletteAction(
      id: 'new-math',
      label: 'New Math Cell',
      description: 'Append an interactive symbolic computation cell.',
      category: 'Cells',
      shortcut: '⇧⌥M',
      onRun: () async {
        final uid = await _client.evalCell('');
        _notebookView.focusCell(uid);
      },
    ),
    PaletteAction(
      id: 'new-text',
      label: 'New Text Cell',
      description: 'Append a Markdown & MathML prose cell.',
      category: 'Cells',
      shortcut: '⇧⌥T',
      onRun: () async {
        final uid = await _client.insertMarkdown('');
        _notebookView.focusCell(uid);
      },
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
      id: 'toggle-app-mode',
      label: 'Toggle App View / Edit Notebook',
      description:
          'Switch between clean interactive App View and Notebook Editor.',
      category: 'View',
      onRun: () => _setAppMode(!_appMode),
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

  void _setAppMode(bool appMode) {
    _appMode = appMode;
    if (appMode) {
      _notebookView.focusCell(null);
    }
    web.document.body?.classList.toggle('nb-app-mode', appMode);
    _modeToggleBtn
      ?..textContent = appMode ? 'Edit Notebook' : 'App View'
      ..classList.toggle('active', appMode)
      ..setAttribute('aria-pressed', appMode ? 'true' : 'false');
    Timer(const Duration(milliseconds: 60), () {
      web.window.dispatchEvent(web.Event('resize'));
    });
  }

  void _applyDocumentFrontmatter() {
    final doc = _client.document;
    final fm = doc.frontmatter;
    _setAppMode(fm.mode == NotebookMode.app);
    web.document.body?.classList.toggle(
      'nb-wide-layout',
      fm.width == NotebookWidth.wide,
    );
    switch (fm.sidebar) {
      case NotebookSidebarMode.closed:
        setSidebarCollapsed(true, persist: false);
      case NotebookSidebarMode.catalog:
        if (doc.catalog.isNotEmpty) {
          _leftSidebar.setTab(LeftSidebarTab.catalog);
          if (!isMobileViewport()) setSidebarCollapsed(false, persist: false);
        }
      case NotebookSidebarMode.files:
        _leftSidebar.setTab(LeftSidebarTab.files);
        if (!isMobileViewport()) setSidebarCollapsed(false, persist: false);
      case NotebookSidebarMode.structure:
        _leftSidebar.setTab(LeftSidebarTab.structure);
        if (!isMobileViewport()) setSidebarCollapsed(false, persist: false);
      case NotebookSidebarMode.settings:
        _leftSidebar.setTab(LeftSidebarTab.settings);
        if (!isMobileViewport()) setSidebarCollapsed(false, persist: false);
      case null:
        break;
    }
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
    _modeToggleBtn =
        (web.document.getElementById('nb-mode-toggle')
              as web.HTMLButtonElement?)
          ?..onclick = ((web.MouseEvent _) => _setAppMode(!_appMode)).toJS;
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
    if (isMobileViewport()) {
      setSidebarCollapsed(true, persist: false);
      _setRightOpen(false, persist: false);
      return;
    }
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

  void _onStateUpdated({bool liveControl = false}) {
    _undoBtn.disabled = !_client.canUndo;
    _redoBtn.disabled = !_client.canRedo;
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
}
