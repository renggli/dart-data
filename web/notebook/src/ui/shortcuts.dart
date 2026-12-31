import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Global keyboard shortcut bindings for the notebook.
final class NotebookShortcuts {
  const new _();

  static void attach({
    required void Function() onOpenPalette,
    required void Function() onFind,
    required void Function() onUndo,
    required void Function() onRedo,
    required void Function() onNewMathCell,
    required void Function() onPrevCell,
    required void Function() onNextCell,
    void Function()? onMoveCellUp,
    void Function()? onMoveCellDown,
  }) {
    web.window.onkeydown = ((web.KeyboardEvent e) {
      final mod = e.ctrlKey || e.metaKey;
      if (e.altKey && !mod && e.key == 'ArrowUp') {
        e.preventDefault();
        if (e.shiftKey) {
          onMoveCellUp?.call();
        } else {
          onPrevCell();
        }
        return;
      }
      if (e.altKey && !mod && e.key == 'ArrowDown') {
        e.preventDefault();
        if (e.shiftKey) {
          onMoveCellDown?.call();
        } else {
          onNextCell();
        }
        return;
      }
      if (mod && e.key.toLowerCase() == 'f') {
        e.preventDefault();
        onFind();
        return;
      }
      if (mod && e.key.toLowerCase() == 'k') {
        e.preventDefault();
        onOpenPalette();
        return;
      }
      if (mod && e.key.toLowerCase() == 'z') {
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
        return;
      }
      if (mod && e.key.toLowerCase() == 'm' && e.shiftKey) {
        e.preventDefault();
        onNewMathCell();
      }
    }).toJS;
  }
}
