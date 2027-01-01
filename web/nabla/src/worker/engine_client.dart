import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../engine/commands.dart';
import '../model/environment.dart';
import '../model/notebook.dart';
import 'protocol.dart';

@JS(r'$dartLoader')
external JSAny? get _dartLoader;

/// Browser-side client managing the notebook computation Web Worker with
/// timeout cancellation, worker respawn, and local fallback execution.
final class EngineClient {
  new({
    this.workerScriptUrl = 'worker.dart.js',
    this.onBusyStateChanged,
    this.onProgressChanged,
    this.onStateUpdated,
  }) {
    _spawnWorker();
  }

  final String workerScriptUrl;
  final void Function(bool isBusy, int elapsedMs)? onBusyStateChanged;
  final void Function(int completed, int total)? onProgressChanged;
  final void Function({bool liveControl})? onStateUpdated;

  final WorkerDispatcher _local = WorkerDispatcher();
  final CommandRegistry registry = CommandRegistry();

  /// Active notebook document mirrored from worker responses.
  NotebookDocument get document => _local.document;

  /// Active session environment (variables, functions, and settings).
  Environment get environment => _local.document.environment;

  web.Worker? _worker;
  bool _workerAvailable = false;
  int _nextRequestId = 1;
  final Map<int, Completer<Map<String, Object?>>> _pending = {};

  bool _controlInFlight = false;
  final Map<
    (String, String),
    ({
      String uid,
      String key,
      Object? value,
      bool recordUndo,
      Completer<void> done,
    })
  >
  _pendingControls = {};

  Timer? _busyTicker;
  Timer? _timeoutTimer;
  Stopwatch? _busyStopwatch;
  bool _isBusy = false;
  bool _canUndo = false;
  bool _canRedo = false;

  /// Whether a worker request is currently in flight.
  bool get isBusy => _isBusy;

  /// Whether an undo step is currently available.
  bool get canUndo => _canUndo;

  /// Whether a redo step is currently available.
  bool get canRedo => _canRedo;

  void _spawnWorker() {
    _workerAvailable = false;
    if (_dartLoader != null) {
      _worker = null;
      return;
    }
    try {
      final w = web.Worker(workerScriptUrl.toJS);
      final handshakeId = _nextRequestId++;
      w.onmessage = ((web.MessageEvent event) {
        final raw = (event.data as JSString).toDart;
        final res = (jsonDecode(raw) as Map).cast<String, Object?>();
        final id = (res['id'] as num?)?.toInt();
        if (id == handshakeId && res['ok'] == true) {
          _workerAvailable = true;
          _pushSnapshotToWorker(w);
          return;
        }
        final eventType = res['type'] as String?;
        if (eventType == 'importInit') {
          _resetTimeout();
          final snapshot = res['snapshot'] as Map<String, Object?>?;
          if (snapshot != null) {
            document.loadFromJson(snapshot);
            onStateUpdated?.call(liveControl: false);
          }
          return;
        }
        if (eventType == 'cellProgress') {
          _resetTimeout();
          final cellJson = res['cell'] as Map<String, Object?>?;
          if (cellJson != null) {
            document.applyCellProgress(cellJson);
          }
          final completed = (res['completed'] as num?)?.toInt() ?? 0;
          final total = (res['total'] as num?)?.toInt() ?? 0;
          if (total > 0) {
            onProgressChanged?.call(completed, total);
          }
          onStateUpdated?.call(liveControl: true);
          return;
        }
        final completer = id == null ? null : _pending.remove(id);
        if (completer != null) {
          if (_pending.isEmpty) {
            _stopBusy();
          }
          completer.complete(res);
        }
      }).toJS;

      w.onerror = ((web.Event _) {
        _workerAvailable = false;
        _worker = null;
        _failPending('Worker encountered an unexpected error');
      }).toJS;

      _worker = w;
      w.postMessage(
        jsonEncode({'id': handshakeId, 'type': 'getSnapshot'}).toJS,
      );
    } on Object {
      _worker = null;
      _workerAvailable = false;
    }
  }

  void _pushSnapshotToWorker(web.Worker w) {
    final id = _nextRequestId++;
    w.postMessage(
      jsonEncode({
        'id': id,
        'type': 'loadSnapshot',
        'snapshot': document.toJson(),
      }).toJS,
    );
  }

  void _resetTimeout() {
    final timeoutMs = environment.settings.timeoutMs;
    _timeoutTimer?.cancel();
    if (timeoutMs > 0) {
      _timeoutTimer = Timer(Duration(milliseconds: timeoutMs), cancel);
    }
  }

  void _startBusy(int timeoutMs, {bool silent = false}) {
    _isBusy = true;
    _busyStopwatch = Stopwatch()..start();
    if (!silent) {
      onBusyStateChanged?.call(true, 0);
    }
    _busyTicker?.cancel();
    _busyTicker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final elapsed = _busyStopwatch?.elapsedMilliseconds ?? 0;
      if (!silent || elapsed >= 250) {
        onBusyStateChanged?.call(true, elapsed);
      }
    });
    _timeoutTimer?.cancel();
    if (timeoutMs > 0) {
      _timeoutTimer = Timer(Duration(milliseconds: timeoutMs), cancel);
    }
  }

  void _stopBusy() {
    _isBusy = false;
    _busyTicker?.cancel();
    _busyTicker = null;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    _busyStopwatch?.stop();
    onBusyStateChanged?.call(false, 0);
  }

  void _clearPendingControls() {
    if (_pendingControls.isEmpty) return;
    final items = _pendingControls.values.toList();
    _pendingControls.clear();
    for (final item in items) {
      if (!item.done.isCompleted) item.done.complete();
    }
  }

  void _failPending(String message) {
    _clearPendingControls();
    _stopBusy();
    final entries = _pending.values.toList();
    _pending.clear();
    for (final c in entries) {
      c.complete({'ok': false, 'error': message});
    }
  }

  /// Terminates the running worker and respawns a fresh one with the last
  /// valid document snapshot.
  void cancel() {
    _worker?.terminate();
    _worker = null;
    _workerAvailable = false;
    _failPending('Evaluation cancelled or timed out');
    _spawnWorker();
  }

  Future<Map<String, Object?>> _request(
    String type, [
    Map<String, Object?> params = const {},
    bool liveControl = false,
  ]) async {
    final req = {'id': _nextRequestId++, 'type': type, ...params};

    if (!_workerAvailable || _worker == null) {
      final res = _local.handle(req);
      _applyResponse(res, liveControl: liveControl, fromLocal: true);
      return res;
    }

    final completer = Completer<Map<String, Object?>>();
    _pending[req['id']! as int] = completer;
    _startBusy(environment.settings.timeoutMs, silent: liveControl);
    _worker!.postMessage(jsonEncode(req).toJS);

    final res = await completer.future;
    _applyResponse(res, liveControl: liveControl);
    return res;
  }

  void _applyResponse(
    Map<String, Object?> res, {
    bool liveControl = false,
    bool fromLocal = false,
  }) {
    if (res['ok'] != true) return;
    if (!fromLocal) {
      final snapshot = res['snapshot'] as Map<String, Object?>?;
      final delta = res['delta'] as Map<String, Object?>?;
      if (snapshot != null) {
        document.loadFromJson(snapshot);
      } else if (delta != null) {
        document.applyDelta(delta);
      }
    }
    _canUndo = res['canUndo'] as bool? ?? _canUndo;
    _canRedo = res['canRedo'] as bool? ?? _canRedo;
    onStateUpdated?.call(liveControl: liveControl);
  }

  /// Evaluates [source] in an existing math cell ([uid]) or inserts a new math
  /// cell at [index], returning the evaluated cell's UID.
  Future<String?> evaluateCell(
    String source, {
    String? uid,
    int? index,
    bool forceApproximate = false,
    bool hideCode = false,
    bool hideOutput = false,
    bool pinned = false,
  }) async {
    final res = await _request('evaluateCell', {
      'source': source,
      'uid': ?uid,
      'index': ?index,
      'forceApproximate': forceApproximate,
      if (hideCode) 'hideCode': true,
      if (hideOutput) 'hideOutput': true,
      if (pinned) 'pinned': true,
    });
    return res['evaluatedUid'] as String?;
  }

  /// Updates the live value of control [key] in cell [uid], coalescing rapid
  /// slider drags while a worker update is already in flight.
  Future<void> updateControl(
    String uid,
    String key,
    Object? value, {
    bool recordUndo = false,
  }) {
    if (_controlInFlight) {
      final compositeKey = (uid, key);
      final prev = _pendingControls.remove(compositeKey);
      final mergedUndo = recordUndo || (prev?.recordUndo ?? false);
      if (prev != null && !prev.done.isCompleted) {
        prev.done.complete();
      }
      final done = Completer<void>();
      _pendingControls[compositeKey] = (
        uid: uid,
        key: key,
        value: value,
        recordUndo: mergedUndo,
        done: done,
      );
      return done.future;
    }
    return _dispatchControl(uid, key, value, recordUndo: recordUndo);
  }

  Future<void> _dispatchControl(
    String uid,
    String key,
    Object? value, {
    required bool recordUndo,
  }) async {
    _controlInFlight = true;
    try {
      await _request('updateControl', {
        'uid': uid,
        'key': key,
        'value': value,
        'recordUndo': recordUndo,
      }, !recordUndo);
    } finally {
      _controlInFlight = false;
      if (_pendingControls.isNotEmpty) {
        final nextKey = _pendingControls.keys.first;
        final next = _pendingControls.remove(nextKey)!;
        unawaited(
          _dispatchControl(
            next.uid,
            next.key,
            next.value,
            recordUndo: next.recordUndo,
          ).whenComplete(() {
            if (!next.done.isCompleted) next.done.complete();
          }),
        );
      }
    }
  }

  /// Inserts a new Markdown text cell containing [source] at [index].
  Future<String?> insertMarkdown(String source, {int? index}) async {
    final res = await _request('insertMarkdown', {
      'source': source,
      'index': ?index,
    });
    return res['insertedUid'] as String?;
  }

  /// Replaces the Markdown [source] of cell [uid] and refreshes interpolations.
  Future<void> updateMarkdown(String uid, String source) =>
      _request('updateMarkdown', {'uid': uid, 'source': source});

  /// Moves cell [uid] to [newIndex] and recomputes affected dependents.
  Future<void> moveCell(String uid, int newIndex) =>
      _request('moveCell', {'uid': uid, 'newIndex': newIndex});

  /// Deletes cell [uid] and cleans up orphaned variable or function bindings.
  Future<void> deleteCell(String uid) => _request('deleteCell', {'uid': uid});

  /// Converts cell [uid] between math and Markdown, returning the new UID.
  Future<String?> convertCell(String uid) async {
    final res = await _request('convertCell', {'uid': uid});
    return res['convertedUid'] as String?;
  }

  /// Recomputes all cells currently marked stale.
  Future<void> recomputeStale() => _request('recomputeStale');

  /// Resets the session environment and recomputes every cell from top to bottom.
  Future<void> recomputeAll() => _request('recomputeAll');

  /// Parses [markdown] into cells and evaluates the imported notebook.
  Future<void> importMarkdown(String markdown) {
    _clearPendingControls();
    return _request('importMarkdown', {'markdown': markdown});
  }

  /// Exports the active notebook as a Markdown document string.
  Future<String> exportMarkdown() async {
    final res = await _request('exportMarkdown');
    return res['markdown'] as String? ?? document.toMarkdown();
  }

  /// Replaces the active document with a previously serialized [snapshot].
  Future<void> loadSnapshot(Map<String, Object?> snapshot) {
    _clearPendingControls();
    return _request('loadSnapshot', {'snapshot': snapshot});
  }

  /// Restores the previous notebook snapshot from the undo stack.
  Future<void> undo() {
    _clearPendingControls();
    return _request('undo');
  }

  /// Reapplies the next notebook snapshot from the redo stack.
  Future<void> redo() {
    _clearPendingControls();
    return _request('redo');
  }

  /// Updates visibility or pinning flags on math cell [uid].
  Future<void> updateCellFlags(
    String uid, {
    bool? hideCode,
    bool? hideOutput,
    bool? pinned,
  }) => _request('updateCellFlags', {
    'uid': uid,
    'hideCode': ?hideCode,
    'hideOutput': ?hideOutput,
    'pinned': ?pinned,
  });

  /// Updates notebook frontmatter metadata and presentation layout options.
  Future<void> updateFrontmatter({
    String? title,
    String? description,
    String? author,
    NotebookMode? mode,
    NotebookWidth? width,
  }) => _request('updateFrontmatter', {
    'title': ?title,
    'description': ?description,
    'author': ?author,
    if (mode != null) 'mode': mode.name,
    if (width != null) 'width': width.name,
  });

  /// Applies updated evaluation and display [settings] and recomputes cells.
  Future<void> updateSettings(NotebookSettings settings) =>
      _request('updateSettings', {'settings': settings.toJson()});

  /// Clears all bound variables, functions, assumptions, and result tombstones.
  Future<void> clearSession() {
    _clearPendingControls();
    return _request('clearSession');
  }
}
