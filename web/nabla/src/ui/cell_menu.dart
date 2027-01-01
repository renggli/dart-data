import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/utils.dart';
import 'icons.dart';
import 'ui_helpers.dart';

/// Shared dropdown action menu attached to a cell's `⋯` overflow button.
///
/// Uses shared `.dropdown-menu` styles, closes any sibling open cell menu,
/// dismisses cleanly on outside pointer clicks or `Escape` (returning focus to
/// the trigger button), and exposes clean item / divider builders.
final class CellActionMenu {
  new({required this.cellRoot, required this.buildItems}) {
    button =
        createButton(
            className: 'icon-btn nb-cell-more-btn',
            title: 'Cell actions',
          )
          ..setAttribute('aria-label', 'Cell actions')
          ..setAttribute('aria-haspopup', 'menu')
          ..setAttribute('aria-expanded', 'false')
          ..innerHTML = NablaIcons.moreVertical.toJS;

    popup = createDiv(className: 'dropdown-menu nb-cell-menu')
      ..setAttribute('role', 'menu');
    setHidden(popup, true);

    button.onmousedown = ((web.MouseEvent e) {
      e.preventDefault();
      e.stopPropagation();
    }).toJS;
    button.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      if (_isOpen) {
        close();
      } else {
        open();
      }
    }).toJS;
  }

  static CellActionMenu? _activeMenu;

  final web.HTMLDivElement cellRoot;
  final List<CellMenuEntry> Function() buildItems;

  late final web.HTMLButtonElement button;
  late final web.HTMLDivElement popup;

  bool _isOpen = false;
  JSFunction? _outsideJs;
  JSFunction? _keyJs;

  /// Opens the cell action menu popup and registers outside-click/Escape
  /// dismissal listeners.
  void open() {
    if (_activeMenu != null && _activeMenu != this) {
      _activeMenu!.close();
    }
    _activeMenu = this;
    _populate();
    _isOpen = true;
    setHidden(popup, false);
    button.setAttribute('aria-expanded', 'true');
    cellRoot.classList.toggle('menu-open', true);

    _outsideJs ??= ((web.Event e) {
      final target = e.target;
      if (target != null &&
          target.isA<web.Node>() &&
          (popup.contains(target as web.Node) || button.contains(target))) {
        return;
      }
      close();
    }).toJS;
    _keyJs ??= ((web.KeyboardEvent e) {
      if (_isOpen && e.key == 'Escape') {
        e.preventDefault();
        close(returnFocus: true);
      }
    }).toJS;
    web.document.addEventListener('pointerdown', _outsideJs);
    web.document.addEventListener('keydown', _keyJs);
  }

  /// Closes the popup menu, optionally returning focus to its trigger button.
  void close({bool returnFocus = false}) {
    if (!_isOpen) return;
    _isOpen = false;
    if (_activeMenu == this) _activeMenu = null;
    setHidden(popup, true);
    button.setAttribute('aria-expanded', 'false');
    cellRoot.classList.toggle('menu-open', false);
    if (_outsideJs != null) {
      web.document.removeEventListener('pointerdown', _outsideJs);
    }
    if (_keyJs != null) {
      web.document.removeEventListener('keydown', _keyJs);
    }
    if (returnFocus) button.focus();
  }

  /// Closes the menu and removes any global document listeners.
  void dispose() => close();

  void _populate() {
    popup.replaceChildren(<JSAny>[].toJS);
    for (final entry in buildItems()) {
      switch (entry) {
        case CellMenuDivider():
          popup.append(
            createDiv(className: 'dropdown-menu-divider')
              ..setAttribute('role', 'separator'),
          );
        case CellMenuToggleStrip(:final toggles):
          final strip = createDiv(className: 'nb-cell-menu-toggles')
            ..setAttribute('role', 'group')
            ..setAttribute('aria-label', 'Cell display options');
          for (final toggle in toggles) {
            var active = toggle.active;
            final btn =
                createButton(
                    className: active
                        ? 'nb-cell-toggle-btn active'
                        : 'nb-cell-toggle-btn',
                    title: toggle.title,
                  )
                  ..setAttribute('aria-pressed', active ? 'true' : 'false')
                  ..innerHTML =
                      '<span class="nb-cell-toggle-icon" aria-hidden="true">${toggle.iconSvg}</span>'
                              '<span class="nb-cell-toggle-label">${toggle.label}</span>'
                          .toJS;
            btn.onmousedown = _suppressMouseDownJs;
            btn.onclick = ((web.MouseEvent e) {
              e.stopPropagation();
              active = !active;
              btn
                ..classList.toggle('active', active)
                ..setAttribute('aria-pressed', active ? 'true' : 'false');
              toggle.onToggle(active);
            }).toJS;
            strip.append(btn);
          }
          popup.append(strip);
        case CellMenuAction(
          :final label,
          :final iconSvg,
          :final onTap,
          :final shortcut,
          :final danger,
        ):
          final btn = createButton(
            className: danger
                ? 'dropdown-menu-item danger'
                : 'dropdown-menu-item',
          )..setAttribute('role', 'menuitem');
          final kbdHtml = shortcut == null
              ? ''
              : '<span class="dropdown-menu-kbd">$shortcut</span>';
          btn.innerHTML =
              '<span class="dropdown-menu-icon">$iconSvg</span>'
                      '<span class="dropdown-menu-label">$label</span>'
                      '$kbdHtml'
                  .toJS;
          btn.onmousedown = _suppressMouseDownJs;
          btn.onclick = ((web.MouseEvent e) {
            e.stopPropagation();
            close();
            onTap();
          }).toJS;
          popup.append(btn);
      }
    }
  }

  static final JSFunction _suppressMouseDownJs = ((web.MouseEvent e) {
    e.preventDefault();
    e.stopPropagation();
  }).toJS;
}

/// Entry inside a [CellActionMenu].
sealed class CellMenuEntry {
  const new();
}

/// Action button inside a [CellActionMenu].
final class CellMenuAction extends CellMenuEntry {
  const new(
    this.label,
    this.iconSvg,
    this.onTap, {
    this.shortcut,
    this.danger = false,
  });

  final String label;
  final String iconSvg;
  final void Function() onTap;
  final String? shortcut;
  final bool danger;
}

/// Toggle button inside a [CellMenuToggleStrip].
final class CellMenuToggle {
  const new({
    required this.label,
    required this.iconSvg,
    required this.active,
    required this.onToggle,
    this.title,
  });

  final String label;
  final String iconSvg;
  final bool active;
  final void Function(bool nextValue) onToggle;
  final String? title;
}

/// Compact horizontal toggle strip inside a [CellActionMenu].
final class CellMenuToggleStrip extends CellMenuEntry {
  const new(this.toggles);

  final List<CellMenuToggle> toggles;
}

/// Horizontal separator inside a [CellActionMenu].
final class CellMenuDivider extends CellMenuEntry {
  const new();
}
