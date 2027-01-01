import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../model/notebook.dart';

/// Metadata and serialized snapshot of a locally stored notebook.
final class StoredNotebookEntry {
  new({required this.id, required this.updatedAtMs, required this.snapshot});

  factory fromJson(Map<String, Object?> json) => StoredNotebookEntry(
    id: json['id']! as String,
    updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    snapshot: Map<String, Object?>.of(
      (json['snapshot']! as Map).cast<String, Object?>(),
    ),
  );

  final String id;
  int updatedAtMs;
  Map<String, Object?> snapshot;

  /// Notebook title backed directly by `snapshot['frontmatter']['title']`,
  /// falling back to [NablaPersistence.defaultNotebookName].
  String get name =>
      _readSnapshotTitle(snapshot) ?? NablaPersistence.defaultNotebookName;

  set name(String? value) => _writeSnapshotTitle(snapshot, value);

  /// Number of cells stored in [snapshot].
  int get cellCount => (snapshot['cells'] as List<Object?>?)?.length ?? 0;

  /// Serializes this entry into a JSON-compatible map.
  Map<String, Object?> toJson() => {
    'id': id,
    'updatedAtMs': updatedAtMs,
    'snapshot': snapshot,
  };
}

/// Multi-document IndexedDB notebook store and URL-hash sharing helpers.
///
/// Hydrates an in-memory cache via [init] so synchronous UI reads stay fast
/// while mutations persist asynchronously to IndexedDB.
abstract final class NablaPersistence {
  /// Default display name for notebooks without an explicit frontmatter title.
  static const String defaultNotebookName = 'Untitled Notebook';

  static const String _dbName = 'nabla_db';
  static const int _dbVersion = 1;
  static const String _filesStore = 'files';
  static const String _metaStore = 'meta';
  static const String _activeKey = 'active';
  static const String _rightOpenKey = 'right_open';
  static const String _hashPrefix = '#nb=';

  static final List<StoredNotebookEntry> _files = [];
  static String? _activeId;
  static bool _rightSidebarOpen = false;
  static web.IDBDatabase? _db;
  static Future<void> _pendingWrite = Future<void>.value();

  /// Opens IndexedDB and hydrates the in-memory notebook cache.
  static Future<void> init() async {
    await _pendingWrite;
    _db?.close();
    _db = null;
    _files.clear();
    _activeId = null;
    _rightSidebarOpen = false;

    try {
      final db = await _openDatabase();
      _db = db;
      final tx = db.transaction(
        [_filesStore.toJS, _metaStore.toJS].toJS,
        'readonly',
      );
      final rawFiles = await _awaitRequest(
        tx.objectStore(_filesStore).getAll(),
      );
      if (rawFiles != null) {
        final list = (rawFiles as JSArray<JSAny?>).toDart;
        for (final item in list) {
          if (item == null) continue;
          final rawJson = (item as JSString).toDart;
          final map = (jsonDecode(rawJson) as Map).cast<String, Object?>();
          _files.add(StoredNotebookEntry.fromJson(map));
        }
        _files.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      }
      final rawActive = await _awaitRequest(
        tx.objectStore(_metaStore).get(_activeKey.toJS),
      );
      if (rawActive != null) {
        _activeId = (rawActive as JSString).toDart;
      }
      final rawRightOpen = await _awaitRequest(
        tx.objectStore(_metaStore).get(_rightOpenKey.toJS),
      );
      if (rawRightOpen != null) {
        _rightSidebarOpen = (rawRightOpen as JSString).toDart == 'true';
      }
    } on Object {
      // If IndexedDB cannot be opened in this environment, keep working in memory.
    }
  }

  /// Waits for all queued IndexedDB write transactions to finish.
  static Future<void> flush() => _pendingWrite;

  /// Clears all persisted notebooks from memory and IndexedDB.
  static Future<void> clearAll() async {
    _files.clear();
    _activeId = null;
    _rightSidebarOpen = false;
    _enqueueWrite((tx) {
      tx.objectStore(_filesStore).clear();
      tx.objectStore(_metaStore).clear();
    });
    await _pendingWrite;
  }

  /// Whether the right-hand reference sidebar was last left open.
  static bool rightSidebarOpen() => _rightSidebarOpen;

  /// Persists the open/collapsed state of the right-hand sidebar.
  static void setRightSidebarOpen(bool open) {
    _rightSidebarOpen = open;
    _enqueueWrite((tx) {
      tx
          .objectStore(_metaStore)
          .put((open ? 'true' : 'false').toJS, _rightOpenKey.toJS);
    });
  }

  /// Returns a snapshot copy of all locally saved notebooks.
  static List<StoredNotebookEntry> listFiles() =>
      List<StoredNotebookEntry>.of(_files);

  /// Returns the identifier of the currently active notebook, if any.
  static String? activeFileId() => _activeId;

  /// Sets and persists the active notebook identifier.
  static void setActiveFileId(String id) {
    _activeId = id;
    _enqueueWrite((tx) {
      tx.objectStore(_metaStore).put(id.toJS, _activeKey.toJS);
    });
  }

  /// Creates and persists a new local notebook entry with a unique [name].
  static StoredNotebookEntry createFile({
    String? name,
    Map<String, Object?>? snapshot,
  }) {
    final id = _nextId();
    final snap = snapshot != null
        ? Map<String, Object?>.of(snapshot)
        : NotebookDocument().toJson();
    final existingTitle = _readSnapshotTitle(snap);
    final requested = existingTitle ?? name?.trim();
    if (requested != null && requested.isNotEmpty) {
      final unique = _dedupeName(requested, _files);
      if (unique != defaultNotebookName || existingTitle != null) {
        _writeSnapshotTitle(snap, unique);
      }
    }
    final entry = StoredNotebookEntry(
      id: id,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      snapshot: snap,
    );
    _files.insert(0, entry);
    _persistFile(entry, setActive: true);
    return entry;
  }

  /// Saves the serialized state of [doc] under [id], creating it if missing.
  static void saveFile(String id, NotebookDocument doc) {
    final idx = _files.indexWhere((f) => f.id == id);
    final snap = doc.toJson();
    final now = DateTime.now().millisecondsSinceEpoch;
    final StoredNotebookEntry entry;
    if (idx >= 0) {
      entry = _files[idx]
        ..updatedAtMs = now
        ..snapshot = snap;
    } else {
      entry = StoredNotebookEntry(id: id, updatedAtMs: now, snapshot: snap);
      _files.insert(0, entry);
    }
    _persistFile(entry, setActive: true);
  }

  /// Looks up a locally stored notebook entry by [id], or returns `null`.
  static StoredNotebookEntry? findFile(String id) {
    for (final f in _files) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// Renames the locally stored notebook identified by [id] to [newName] by
  /// updating or clearing `snapshot['frontmatter']['title']`.
  static void renameFile(String id, String? newName) {
    final entry = findFile(id);
    if (entry == null) return;
    entry.name = newName;
    _persistFile(entry, setActive: false);
  }

  /// Deletes the locally stored notebook identified by [id] and returns the
  /// next active notebook entry (creating a blank one if none remain).
  static StoredNotebookEntry deleteFile(String id) {
    _files.removeWhere((f) => f.id == id);
    StoredNotebookEntry? created;
    if (_files.isEmpty) {
      final fallback = StoredNotebookEntry(
        id: _nextId(),
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        snapshot: NotebookDocument().toJson(),
      );
      _files.add(fallback);
      created = fallback;
    }
    final next = _files.firstWhere(
      (f) => f.id == _activeId,
      orElse: () => _files.first,
    );
    _activeId = next.id;
    final encodedFallback = created != null
        ? jsonEncode(created.toJson()).toJS
        : null;
    final fallbackId = created?.id;
    final nextId = next.id;
    _enqueueWrite((tx) {
      final store = tx.objectStore(_filesStore);
      store.delete(id.toJS);
      if (encodedFallback != null && fallbackId != null) {
        store.put(encodedFallback, fallbackId.toJS);
      }
      tx.objectStore(_metaStore).put(nextId.toJS, _activeKey.toJS);
    });
    return next;
  }

  /// Resolves a compact Markdown share URL (`#nb=...`) if present, or restores
  /// the active file from local storage. Returns a `null` entry when starting
  /// completely fresh.
  static ({StoredNotebookEntry? entry, String? sharedMarkdown}) loadInitial() {
    final hash = web.window.location.hash;
    if (hash.startsWith(_hashPrefix)) {
      try {
        final encoded = hash.substring(_hashPrefix.length);
        final markdown = Uri.decodeComponent(encoded);
        final entry = createFile(name: 'Shared Notebook');
        return (entry: entry, sharedMarkdown: markdown);
      } on Object {
        // Fall through to local files
      }
    }
    if (_files.isEmpty) {
      return (entry: null, sharedMarkdown: null);
    }
    final active = _files.firstWhere(
      (f) => f.id == _activeId,
      orElse: () => _files.first,
    );
    setActiveFileId(active.id);
    return (entry: active, sharedMarkdown: null);
  }

  static final RegExp _safeOpenPathRe = RegExp(
    r'^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*\.md$',
  );
  static final RegExp _fenceRe = RegExp(r'^```');
  static final RegExp _h1Re = RegExp(r'^#\s+(.+)$');

  /// Parses and validates a same-origin relative `.md` path from a URL query
  /// string (`?open=notebooks/distributions.md`).
  ///
  /// Returns `null` when missing, empty, or containing disallowed characters,
  /// schemes, leading slashes, or traversal segments (`..`).
  static String? parseOpenNotebookPath(String search) {
    final query = search.startsWith('?') ? search.substring(1) : search;
    if (query.isEmpty) return null;
    final Map<String, String> params;
    try {
      params = Uri.splitQueryString(query);
    } on FormatException {
      return null;
    }
    final raw = params['open']?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (!_safeOpenPathRe.hasMatch(raw)) return null;
    return raw;
  }

  /// Extracts the notebook title from frontmatter `title:` when present,
  /// otherwise from the first top-level `# Heading` outside fenced code
  /// blocks.
  static String extractNotebookTitle(
    String markdown, {
    required String fallback,
  }) {
    final doc = NotebookDocument()..loadFromMarkdown(markdown);
    if (doc.frontmatter.title case final title? when title.isNotEmpty) {
      return title;
    }
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    var start = 0;
    if (lines.isNotEmpty && lines[0].trim() == '---') {
      for (var j = 1; j < lines.length; j++) {
        if (lines[j].trim() == '---') {
          start = j + 1;
          break;
        }
      }
    }
    var inFence = false;
    for (var i = start; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (_fenceRe.hasMatch(trimmed)) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      final match = _h1Re.firstMatch(trimmed);
      if (match != null) {
        final title = match.group(1)!.trim();
        if (title.isNotEmpty) return title;
      }
    }
    return fallback;
  }

  /// Encodes [doc] as a `#nb=` Markdown URL hash for browser sharing.
  static String buildShareUrl(NotebookDocument doc) {
    final encoded = Uri.encodeComponent(doc.toMarkdown());
    final base = web.window.location.href.split('#').first.split('?').first;
    return '$base$_hashPrefix$encoded';
  }

  static void _persistFile(
    StoredNotebookEntry entry, {
    required bool setActive,
  }) {
    if (setActive) _activeId = entry.id;
    final idJs = entry.id.toJS;
    final encoded = jsonEncode(entry.toJson()).toJS;
    _enqueueWrite((tx) {
      tx.objectStore(_filesStore).put(encoded, idJs);
      if (setActive) {
        tx.objectStore(_metaStore).put(idJs, _activeKey.toJS);
      }
    });
  }

  static Future<web.IDBDatabase> _openDatabase() async {
    final req = web.window.indexedDB.open(_dbName, _dbVersion);
    req.onupgradeneeded = ((web.IDBVersionChangeEvent _) {
      final db = req.result! as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_filesStore)) {
        db.createObjectStore(_filesStore);
      }
      if (!db.objectStoreNames.contains(_metaStore)) {
        db.createObjectStore(_metaStore);
      }
    }).toJS;
    return (await _awaitRequest(req, errorMessage: 'Failed to open IndexedDB'))!
        as web.IDBDatabase;
  }

  static Future<JSAny?> _awaitRequest(
    web.IDBRequest req, {
    String errorMessage = 'IndexedDB request failed',
  }) {
    final completer = Completer<JSAny?>();
    req.onsuccess = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(req.result);
      }
    }).toJS;
    req.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError(req.error?.message ?? errorMessage));
      }
    }).toJS;
    return completer.future;
  }

  static void _enqueueWrite(void Function(web.IDBTransaction tx) action) {
    _pendingWrite = _pendingWrite.then((_) async {
      final db = _db;
      if (db == null) return;
      final completer = Completer<void>();
      final done = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;
      try {
        final tx = db.transaction(
          [_filesStore.toJS, _metaStore.toJS].toJS,
          'readwrite',
        );
        tx
          ..oncomplete = done
          ..onerror = done
          ..onabort = done;
        action(tx);
      } on Object {
        if (!completer.isCompleted) completer.complete();
      }
      await completer.future;
    });
  }

  static String _nextId() {
    final base = 'nb-${DateTime.now().microsecondsSinceEpoch}';
    final ids = {for (final f in _files) f.id};
    if (!ids.contains(base)) return base;
    var suffix = 2;
    while (ids.contains('$base-$suffix')) {
      suffix++;
    }
    return '$base-$suffix';
  }

  static String _dedupeName(String base, List<StoredNotebookEntry> existing) {
    final names = {for (final e in existing) e.name};
    if (!names.contains(base)) return base;
    var n = 2;
    while (names.contains('$base ($n)')) {
      n++;
    }
    return '$base ($n)';
  }
}

String? _readSnapshotTitle(Map<String, Object?> snapshot) {
  final fm = snapshot['frontmatter'];
  if (fm is! Map) return null;
  final raw = fm['title'];
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

void _writeSnapshotTitle(Map<String, Object?> snapshot, String? title) {
  final trimmed = title?.trim();
  final existing = snapshot['frontmatter'];
  final nextFm = existing is Map
      ? Map<String, Object?>.of(existing.cast<String, Object?>())
      : <String, Object?>{};
  if (trimmed == null || trimmed.isEmpty) {
    nextFm.remove('title');
  } else {
    nextFm['title'] = trimmed;
  }
  if (nextFm.isEmpty) {
    snapshot.remove('frontmatter');
  } else {
    snapshot['frontmatter'] = nextFm;
  }
}
