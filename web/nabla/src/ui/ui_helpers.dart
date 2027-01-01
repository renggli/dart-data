import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/utils.dart';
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

/// Builds a shared `.toggle-switch` checkbox control and returns both its
/// wrapper element and inner checkbox input.
({web.HTMLSpanElement root, web.HTMLInputElement input}) buildToggleSwitch({
  required bool checked,
  String? ariaLabel,
}) {
  final input = createInput(type: 'checkbox', className: 'toggle-input')
    ..checked = checked;
  if (ariaLabel != null) input.setAttribute('aria-label', ariaLabel);
  final root = createSpan(className: 'toggle-switch')
    ..append(input)
    ..append(createSpan(className: 'toggle-track'));
  return (root: root, input: input);
}

/// Briefly flashes [element] with `.nb-anchor-flash` to highlight an in-page
/// jump target, re-triggering cleanly on rapid repeated clicks.
void flashElement(web.Element element) {
  _flashTimers.remove(element)?.cancel();
  element.classList.remove('nb-anchor-flash');
  element.getBoundingClientRect();
  element.classList.add('nb-anchor-flash');
  late final Timer timer;
  timer = Timer(const Duration(milliseconds: 1200), () {
    if (!identical(_flashTimers[element], timer)) return;
    _flashTimers.remove(element);
    element.classList.remove('nb-anchor-flash');
  });
  _flashTimers[element] = timer;
}

/// Builds the draggable Mathematica-style right-edge bracket for a notebook
/// cell, wiring drag-start and drag-end state on [cellRoot].
web.HTMLDivElement buildCellBracket(
  String cellUid,
  web.HTMLElement cellRoot, {
  String title = 'Drag to reorder cell',
  void Function()? onDoubleClick,
}) {
  final bracket = createDiv(className: 'nb-cell-bracket')
    ..draggable = true
    ..title = title;
  bracket.ondragstart = ((web.DragEvent e) {
    e.dataTransfer?.setData('text/plain', cellUid);
    cellRoot.classList.add('dragging');
  }).toJS;
  bracket.ondragend = ((web.DragEvent _) {
    cellRoot.classList.remove('dragging');
  }).toJS;
  if (onDoubleClick != null) {
    bracket.ondblclick = ((web.MouseEvent e) {
      e.preventDefault();
      e.stopPropagation();
      onDoubleClick();
    }).toJS;
  }
  return bracket;
}

/// Creates a sidebar `tabpanel` container wired with [id] and `aria-labelledby`.
web.HTMLDivElement createSidebarTabPanel({
  required String id,
  required String labelledBy,
  String className = 'nb-sidebar-pane',
}) => createDiv(className: className)
  ..id = id
  ..setAttribute('role', 'tabpanel')
  ..setAttribute('aria-labelledby', labelledBy);

/// Builds the segmented sidebar tab bar header for [tabs], populating [buttons]
/// and wiring click + arrow-key navigation to [onSelect].
web.HTMLDivElement buildSidebarTabsBar<T extends Enum>({
  required List<({T tab, String label, String iconSvg})> tabs,
  required T activeTab,
  required Map<T, web.HTMLButtonElement> buttons,
  required void Function(T tab) onSelect,
  required String Function(T tab) tabId,
  required String Function(T tab) panelId,
}) {
  final header = createDiv(className: 'nb-sidebar-tabs-bar');
  final tabList = createDiv(className: 'segmented-control nb-tabs-group')
    ..setAttribute('role', 'tablist');
  for (final spec in tabs) {
    tabList.append(
      _buildSidebarTabButton(
        tab: spec.tab,
        isSelected: spec.tab == activeTab,
        label: spec.label,
        iconSvg: spec.iconSvg,
        buttons: buttons,
        onSelect: onSelect,
        tabId: tabId(spec.tab),
        panelId: panelId(spec.tab),
      ),
    );
  }
  header.append(tabList);
  return header;
}

/// Updates `active`/`aria-selected`/roving `tabindex` state across [buttons]
/// and toggles `display: flex`/`none` across [panes] for [activeTab].
void activateSidebarTab<T>(
  T activeTab,
  Map<T, web.HTMLButtonElement> buttons,
  Map<T, web.HTMLElement> panes,
) {
  for (final entry in buttons.entries) {
    final isSel = entry.key == activeTab;
    entry.value
      ..classList.toggle('active', isSel)
      ..setAttribute('aria-selected', isSel ? 'true' : 'false')
      ..tabIndex = isSel ? 0 : -1;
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

web.HTMLButtonElement _buildSidebarTabButton<T>({
  required T tab,
  required bool isSelected,
  required String label,
  required String iconSvg,
  required Map<T, web.HTMLButtonElement> buttons,
  required void Function(T tab) onSelect,
  required String tabId,
  required String panelId,
}) {
  final btn =
      createButton(
          className: isSelected ? 'segmented-btn active' : 'segmented-btn',
        )
        ..id = tabId
        ..setAttribute('role', 'tab')
        ..setAttribute('aria-selected', isSelected ? 'true' : 'false')
        ..setAttribute('aria-controls', panelId)
        ..tabIndex = isSelected ? 0 : -1
        ..innerHTML =
            '<span class="nb-tab-icon" aria-hidden="true">$iconSvg</span>'
                    '<span>$label</span>'
                .toJS;
  btn.onclick = ((web.MouseEvent _) => onSelect(tab)).toJS;
  btn.onkeydown = ((web.KeyboardEvent e) {
    final entries = [
      for (final entry in buttons.entries)
        if (!isHidden(entry.value)) entry,
    ];
    if (entries.length <= 1) return;
    final currentIndex = entries.indexWhere((entry) => entry.key == tab);
    if (currentIndex < 0) return;
    final int nextIndex;
    switch (e.key) {
      case 'ArrowRight':
        nextIndex = (currentIndex + 1) % entries.length;
      case 'ArrowLeft':
        nextIndex = (currentIndex - 1 + entries.length) % entries.length;
      case 'Home':
        nextIndex = 0;
      case 'End':
        nextIndex = entries.length - 1;
      default:
        return;
    }
    e.preventDefault();
    final target = entries[nextIndex];
    onSelect(target.key);
    target.value.focus();
  }).toJS;
  buttons[tab] = btn;
  return btn;
}

final Map<web.Element, Timer> _flashTimers = {};
