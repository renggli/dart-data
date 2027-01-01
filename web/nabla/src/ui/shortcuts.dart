import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Global keyboard shortcut bindings for the notebook.
abstract final class NablaShortcuts {
  /// Attaches global keyboard shortcut handlers to `window.onkeydown`.
  static void attach({
    required void Function() onOpenPalette,
    required void Function() onFind,
    required void Function() onUndo,
    required void Function() onRedo,
    required void Function() onNewMathCell,
    required void Function() onNewTextCell,
    required void Function() onNewNotebook,
    required void Function() onPrevCell,
    required void Function() onNextCell,
    void Function()? onMoveCellUp,
    void Function()? onMoveCellDown,
  }) {
    bool matchesKey(web.KeyboardEvent e, String code, String key) =>
        e.code == code || e.key.toLowerCase() == key;

    web.window.onkeydown = ((web.KeyboardEvent e) {
      final mod = e.ctrlKey || e.metaKey;
      if (e.altKey && !mod) {
        if (e.key == 'ArrowUp') {
          e.preventDefault();
          if (e.shiftKey) {
            onMoveCellUp?.call();
          } else {
            onPrevCell();
          }
          return;
        }
        if (e.key == 'ArrowDown') {
          e.preventDefault();
          if (e.shiftKey) {
            onMoveCellDown?.call();
          } else {
            onNextCell();
          }
          return;
        }
        if (e.shiftKey) {
          if (matchesKey(e, 'KeyM', 'm')) {
            e.preventDefault();
            onNewMathCell();
            return;
          }
          if (matchesKey(e, 'KeyT', 't')) {
            e.preventDefault();
            onNewTextCell();
            return;
          }
          if (matchesKey(e, 'KeyN', 'n')) {
            e.preventDefault();
            onNewNotebook();
            return;
          }
        }
        return;
      }
      if (mod && !e.altKey) {
        if (!e.shiftKey && matchesKey(e, 'KeyF', 'f')) {
          e.preventDefault();
          onFind();
          return;
        }
        if (e.shiftKey && matchesKey(e, 'KeyP', 'p')) {
          e.preventDefault();
          onOpenPalette();
          return;
        }
        if (matchesKey(e, 'KeyZ', 'z')) {
          final active = web.document.activeElement;
          if (active.isA<web.HTMLTextAreaElement>() ||
              active.isA<web.HTMLInputElement>()) {
            return;
          }
          e.preventDefault();
          if (e.shiftKey) {
            onRedo();
          } else {
            onUndo();
          }
        }
      }
    }).toJS;
  }
}
