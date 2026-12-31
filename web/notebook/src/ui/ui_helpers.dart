import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../engine/commands.dart';

/// Creates an [web.HTMLDivElement], optionally setting [className] and [text].
web.HTMLDivElement createDiv({String? className, String? text}) {
  final el = web.document.createElement('div') as web.HTMLDivElement;
  if (className != null) el.className = className;
  if (text != null) el.textContent = text;
  return el;
}

/// Creates an [web.HTMLSpanElement], optionally setting [className] and [text].
web.HTMLSpanElement createSpan({String? className, String? text}) {
  final el = web.document.createElement('span') as web.HTMLSpanElement;
  if (className != null) el.className = className;
  if (text != null) el.textContent = text;
  return el;
}

/// Creates an [web.HTMLButtonElement] with `type = 'button'` by default,
/// optionally setting [className], [text], and [title].
web.HTMLButtonElement createButton({
  String? className,
  String? text,
  String? title,
  String type = 'button',
}) {
  final el = (web.document.createElement('button') as web.HTMLButtonElement)
    ..type = type;
  if (className != null) el.className = className;
  if (text != null) el.textContent = text;
  if (title != null) el.title = title;
  return el;
}

/// Creates an [web.HTMLInputElement] with the given [type], optionally setting
/// [className].
web.HTMLInputElement createInput({required String type, String? className}) {
  final el = (web.document.createElement('input') as web.HTMLInputElement)
    ..type = type;
  if (className != null) el.className = className;
  return el;
}

/// Creates an [web.HTMLElement] with [tag], optionally setting [className] and
/// [text].
web.HTMLElement createElement(String tag, {String? className, String? text}) {
  final el = web.document.createElement(tag) as web.HTMLElement;
  if (className != null) el.className = className;
  if (text != null) el.textContent = text;
  return el;
}

/// Builds the draggable Mathematica-style right-edge bracket for a notebook
/// cell, wiring drag-start and drag-end state on [cellRoot].
web.HTMLDivElement buildCellBracket(String cellUid, web.HTMLElement cellRoot) {
  final bracket = createDiv(className: 'nb-cell-bracket')
    ..draggable = true
    ..title = 'Drag to reorder cell';
  bracket.ondragstart = ((web.DragEvent e) {
    e.dataTransfer?.setData('text/plain', cellUid);
    cellRoot.classList.add('dragging');
  }).toJS;
  bracket.ondragend = ((web.DragEvent _) {
    cellRoot.classList.remove('dragging');
  }).toJS;
  return bracket;
}

/// Builds a segmented sidebar tab button with [iconSvg] and [label],
/// registering it in [buttons] and invoking [onSelect] on click.
web.HTMLButtonElement buildSidebarTabButton<T>({
  required T tab,
  required bool isSelected,
  required String label,
  required String iconSvg,
  required Map<T, web.HTMLButtonElement> buttons,
  required void Function(T tab) onSelect,
}) {
  final btn =
      createButton(
          className: isSelected ? 'segmented-btn active' : 'segmented-btn',
        )
        ..setAttribute('role', 'tab')
        ..setAttribute('aria-selected', isSelected ? 'true' : 'false')
        ..innerHTML =
            '<span class="nb-tab-icon">$iconSvg</span><span>$label</span>'.toJS;
  btn.onclick = ((web.MouseEvent _) => onSelect(tab)).toJS;
  buttons[tab] = btn;
  return btn;
}

/// Updates `active`/`aria-selected` state across [buttons] and toggles
/// `display: flex`/`none` across [panes] for [activeTab].
void activateSidebarTab<T>(
  T activeTab,
  Map<T, web.HTMLButtonElement> buttons,
  Map<T, web.HTMLElement> panes,
) {
  for (final entry in buttons.entries) {
    final isSel = entry.key == activeTab;
    entry.value
      ..classList.toggle('active', isSel)
      ..setAttribute('aria-selected', isSel ? 'true' : 'false');
  }
  for (final entry in panes.entries) {
    entry.value.style.display = entry.key == activeTab ? 'flex' : 'none';
  }
}

/// Filters [commands] by lowercased [query] (matching name, doc, or category
/// label) and groups matching commands by [CommandCategory].
Map<CommandCategory, List<Command>> groupFilteredCommands(
  Iterable<Command> commands,
  String query,
) {
  final grouped = <CommandCategory, List<Command>>{};
  for (final cmd in commands) {
    if (query.isNotEmpty &&
        !cmd.name.toLowerCase().contains(query) &&
        !cmd.doc.toLowerCase().contains(query) &&
        !cmd.category.label.toLowerCase().contains(query)) {
      continue;
    }
    grouped.putIfAbsent(cmd.category, () => []).add(cmd);
  }
  return grouped;
}
