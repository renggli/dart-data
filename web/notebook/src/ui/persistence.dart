import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../model/notebook.dart';

/// Metadata and serialized snapshot of a locally stored notebook.
final class StoredNotebookEntry {
  new({
    required this.id,
    required this.name,
    required this.updatedAtMs,
    required this.snapshot,
  });

  factory fromJson(Map<String, Object?> json) => StoredNotebookEntry(
    id: json['id']! as String,
    name: json['name']! as String,
    updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    snapshot: (json['snapshot']! as Map).cast<String, Object?>(),
  );

  final String id;
  String name;
  int updatedAtMs;
  Map<String, Object?> snapshot;

  int get cellCount => (snapshot['cells'] as List<Object?>?)?.length ?? 0;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'updatedAtMs': updatedAtMs,
    'snapshot': snapshot,
  };
}

/// Multi-document IndexedDB notebook store and URL-hash sharing helpers.
///
/// Hydrates an in-memory cache via [init] so synchronous UI reads stay fast
/// while mutations persist asynchronously to IndexedDB.
final class NotebookPersistence {
  const new _();

  static const String _dbName = 'data_notebook_db';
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

  static bool rightSidebarOpen() => _rightSidebarOpen;

  static void setRightSidebarOpen(bool open) {
    _rightSidebarOpen = open;
    _enqueueWrite((tx) {
      tx
          .objectStore(_metaStore)
          .put((open ? 'true' : 'false').toJS, _rightOpenKey.toJS);
    });
  }

  static List<StoredNotebookEntry> listFiles() =>
      List<StoredNotebookEntry>.of(_files);

  static String? activeFileId() => _activeId;

  static void setActiveFileId(String id) {
    _activeId = id;
    _enqueueWrite((tx) {
      tx.objectStore(_metaStore).put(id.toJS, _activeKey.toJS);
    });
  }

  static StoredNotebookEntry createFile({
    required String name,
    Map<String, Object?>? snapshot,
  }) {
    final id = _nextId();
    final entry = StoredNotebookEntry(
      id: id,
      name: _dedupeName(name, _files),
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      snapshot: snapshot ?? NotebookDocument().toJson(),
    );
    _files.insert(0, entry);
    _activeId = id;
    final encoded = jsonEncode(entry.toJson()).toJS;
    _enqueueWrite((tx) {
      tx.objectStore(_filesStore).put(encoded, id.toJS);
      tx.objectStore(_metaStore).put(id.toJS, _activeKey.toJS);
    });
    return entry;
  }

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
      entry = StoredNotebookEntry(
        id: id,
        name: _dedupeName('Untitled Notebook', _files),
        updatedAtMs: now,
        snapshot: snap,
      );
      _files.insert(0, entry);
    }
    _activeId = id;
    final encoded = jsonEncode(entry.toJson()).toJS;
    _enqueueWrite((tx) {
      tx.objectStore(_filesStore).put(encoded, id.toJS);
      tx.objectStore(_metaStore).put(id.toJS, _activeKey.toJS);
    });
  }

  static StoredNotebookEntry? findFile(String id) {
    for (final f in _files) {
      if (f.id == id) return f;
    }
    return null;
  }

  static void renameFile(String id, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final entry = findFile(id);
    if (entry == null) return;
    entry.name = trimmed;
    final encoded = jsonEncode(entry.toJson()).toJS;
    _enqueueWrite((tx) {
      tx.objectStore(_filesStore).put(encoded, id.toJS);
    });
  }

  static StoredNotebookEntry deleteFile(String id) {
    _files.removeWhere((f) => f.id == id);
    StoredNotebookEntry? created;
    if (_files.isEmpty) {
      final fallback = StoredNotebookEntry(
        id: _nextId(),
        name: 'Untitled Notebook',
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
  static ({
    StoredNotebookEntry? entry,
    bool fromShareUrl,
    String? sharedMarkdown,
  })
  loadInitial() {
    final hash = web.window.location.hash;
    if (hash.startsWith(_hashPrefix)) {
      try {
        final encoded = hash.substring(_hashPrefix.length);
        final markdown = Uri.decodeComponent(encoded);
        final entry = createFile(name: 'Shared Notebook');
        return (entry: entry, fromShareUrl: true, sharedMarkdown: markdown);
      } on Object {
        // Fall through to local files
      }
    }
    if (_files.isEmpty) {
      return (entry: null, fromShareUrl: false, sharedMarkdown: null);
    }
    final active = _files.firstWhere(
      (f) => f.id == _activeId,
      orElse: () => _files.first,
    );
    setActiveFileId(active.id);
    return (entry: active, fromShareUrl: false, sharedMarkdown: null);
  }

  static final RegExp _safeOpenPathRe = RegExp(
    r'^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*\.md$',
  );
  static final RegExp _fenceRe = RegExp(r'^```');
  static final RegExp _h1Re = RegExp(r'^#\s+(.+)$');

  /// Parses and validates a same-origin relative `.md` path from a URL query
  /// string (`?open=apps/distributions.md`).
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

  /// Extracts the title from YAML frontmatter (`title: ...`) or the first
  /// top-level `# Heading` in [markdown], ignoring lines inside fenced code
  /// blocks.
  static String extractNotebookTitle(
    String markdown, {
    required String fallback,
  }) {
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    var start = 0;
    if (lines.isNotEmpty && lines[0].trim() == '---') {
      var endIdx = -1;
      for (var j = 1; j < lines.length; j++) {
        if (lines[j].trim() == '---') {
          endIdx = j;
          break;
        }
      }
      if (endIdx > 0) {
        for (var j = 1; j < endIdx; j++) {
          final rawLine = lines[j];
          if (rawLine.startsWith(' ') || rawLine.startsWith('\t')) continue;
          final t = rawLine.trim();
          if (t.startsWith('title:')) {
            var val = t.substring(6).trim();
            if (val.length >= 2 &&
                ((val.startsWith('"') && val.endsWith('"')) ||
                    (val.startsWith("'") && val.endsWith("'")))) {
              val = val.substring(1, val.length - 1);
            }
            if (val.isNotEmpty) return val;
          }
        }
        start = endIdx + 1;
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

  static String buildShareUrl(NotebookDocument doc) {
    final encoded = Uri.encodeComponent(doc.toMarkdown());
    final base = web.window.location.href.split('#').first.split('?').first;
    return '$base$_hashPrefix$encoded';
  }

  static Future<web.IDBDatabase> _openDatabase() {
    final completer = Completer<web.IDBDatabase>();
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
    req.onsuccess = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(req.result! as web.IDBDatabase);
      }
    }).toJS;
    req.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(req.error?.message ?? 'Failed to open IndexedDB'),
        );
      }
    }).toJS;
    return completer.future;
  }

  static Future<JSAny?> _awaitRequest(web.IDBRequest req) {
    final completer = Completer<JSAny?>();
    req.onsuccess = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(req.result);
      }
    }).toJS;
    req.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(req.error?.message ?? 'IndexedDB request failed'),
        );
      }
    }).toJS;
    return completer.future;
  }

  static void _enqueueWrite(void Function(web.IDBTransaction tx) action) {
    _pendingWrite = _pendingWrite.then((_) async {
      final db = _db;
      if (db == null) return;
      final completer = Completer<void>();
      try {
        final tx = db.transaction(
          [_filesStore.toJS, _metaStore.toJS].toJS,
          'readwrite',
        );
        tx.oncomplete = ((web.Event _) {
          if (!completer.isCompleted) completer.complete();
        }).toJS;
        tx.onerror = ((web.Event _) {
          if (!completer.isCompleted) completer.complete();
        }).toJS;
        tx.onabort = ((web.Event _) {
          if (!completer.isCompleted) completer.complete();
        }).toJS;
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
