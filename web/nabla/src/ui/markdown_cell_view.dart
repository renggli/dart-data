import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../../../shared/utils.dart';
import '../engine/commands.dart';
import '../model/notebook.dart';
import '../model/value.dart';
import 'cell_menu.dart';
import 'code_editor.dart';
import 'icons.dart';
import 'markdown_render.dart';
import 'ui_helpers.dart';

/// Document-first view for a [MarkdownCell]: pure prose + MathML at rest,
/// revealing an inline [CodeEditor] while editing and a compact Mathematica-
/// inspired cell bracket + overflow menu (`⋯`).
///
/// Supports in-place [setEditing] toggling without rebuilding sibling cells.
final class MarkdownCellView {
  new({
    required this.cell,
    required this.document,
    required this.registry,
    required this.isEditing,
    required this.onStartEdit,
    required this.onCommit,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDuplicate,
    required this.onConvertToMath,
    required this.onDelete,
    this.onEditorBlur,
    this.onNavigateAnchor,
  }) {
    _buildDom();
  }

  MarkdownCell cell;
  NotebookDocument document;
  final CommandRegistry registry;
  bool isEditing;

  final void Function() onStartEdit;
  final void Function(String source, {required bool advance}) onCommit;
  final void Function() onMoveUp;
  final void Function() onMoveDown;
  final void Function() onDuplicate;
  final void Function() onConvertToMath;
  final void Function() onDelete;
  final void Function(web.FocusEvent event)? onEditorBlur;
  final void Function(String anchor)? onNavigateAnchor;

  late final web.HTMLDivElement root;
  late final CellActionMenu _menu;
  late final web.HTMLDivElement _contentSlot;
  CodeEditor? _editor;
  web.HTMLDivElement? _prose;
  String? _renderedSource;
  String? _renderedHtml;
  Map<String, int>? _renderedSlugCounts;
  bool _hasCodeBlocks = false;
  List<_InterpSlot> _interpSlots = const [];

  /// Latest edited source text (falling back to persisted `cell.source`).
  String get currentSource => _editor?.value ?? cell.source;

  /// Focuses the embedded Markdown [CodeEditor], optionally moving the caret to
  /// the end.
  void focusEditor({bool moveToEnd = true}) {
    _editor?.focus(moveToEnd: moveToEnd);
  }

  /// Toggles editing mode in-place.
  ///
  /// When leaving edit mode with unsaved changes, [previewSource] renders the
  /// draft immediately before asynchronous persistence updates [cell].
  void setEditing(
    bool editing, {
    bool focusInput = false,
    bool moveToEnd = true,
    String? previewSource,
  }) {
    if (isEditing == editing) {
      if (editing && focusInput) focusEditor(moveToEnd: moveToEnd);
      return;
    }
    if (!editing) _menu.close();
    isEditing = editing;
    root.classList.toggle('focused', editing);
    _rebuildContentSlot(previewSource: previewSource);
    if (editing && focusInput) {
      focusEditor(moveToEnd: moveToEnd);
    }
  }

  /// Updates cell data and re-renders prose when not actively editing and
  /// the source or interpolated output actually changed.
  void update(MarkdownCell nextCell, NotebookDocument nextDoc) {
    cell = nextCell;
    document = nextDoc;
    root.classList.toggle('stale', cell.stale);
    if (isEditing) return;
    final nextSlugCounts = MarkdownRenderer.computeHeadingSlugCountsBefore(
      document,
      cell.uid,
    );
    if (_renderedSource == cell.source &&
        _prose != null &&
        !_hasCodeBlocks &&
        _sameSlugCounts(_renderedSlugCounts, nextSlugCounts)) {
      if (_interpSlots.isEmpty) return;
      _patchInterpolations();
      return;
    }
    final nextHtml = MarkdownRenderer.renderToHtml(
      cell.source,
      document,
      registry: registry,
      precomputed: cell.interpolatedValues,
      headingSlugCounts: nextSlugCounts,
    );
    if (_renderedSource == cell.source && _renderedHtml == nextHtml) {
      _renderedSlugCounts = nextSlugCounts;
      return;
    }
    _mountProse(nextHtml, slugCounts: nextSlugCounts, usesPrecomputed: true);
  }

  /// Disposes the cell action menu and releases its event listeners.
  void dispose() => _menu.dispose();

  void _buildDom() {
    root = createDiv(
      className: isEditing
          ? 'nb-cell nb-cell-md focused'
          : (cell.stale ? 'nb-cell nb-cell-md stale' : 'nb-cell nb-cell-md'),
    )..setAttribute('data-uid', cell.uid);

    final row = createDiv(className: 'nb-cell-row');

    _contentSlot = createDiv(className: 'nb-md-slot');

    final controls = _buildControls();

    row
      ..append(_contentSlot)
      ..append(controls);

    root
      ..append(row)
      ..append(buildCellBracket(cell.uid, root));

    _rebuildContentSlot();
  }

  void _rebuildContentSlot({String? previewSource}) {
    _contentSlot.innerHTML = ''.toJS;
    _editor = null;

    if (isEditing) {
      _prose = null;
      _renderedHtml = null;
      _renderedSlugCounts = null;
      _hasCodeBlocks = false;
      _interpSlots = const [];
      final editor = CodeEditor(
        mode: CodeEditorMode.markdown,
        registry: registry,
        environment: document.environment,
        initialText: cell.source,
        placeholder: 'Write Markdown prose, \$inline math\$, or {{r[1]}}...',
        onRunAndAdvance: (val) => onCommit(val, advance: true),
        onRunInPlace: (val) => onCommit(val, advance: false),
        onEscape: () => onCommit(currentSource, advance: false),
        onBlur: onEditorBlur,
      );
      _editor = editor;
      _contentSlot.append(editor.root);
    } else {
      final sourceToRender = previewSource ?? cell.source;
      final slugCounts = MarkdownRenderer.computeHeadingSlugCountsBefore(
        document,
        cell.uid,
      );
      final html = MarkdownRenderer.renderToHtml(
        sourceToRender,
        document,
        registry: registry,
        precomputed: previewSource == null ? cell.interpolatedValues : null,
        headingSlugCounts: slugCounts,
      );
      _mountProse(
        html,
        renderedSource: sourceToRender,
        slugCounts: slugCounts,
        usesPrecomputed: previewSource == null,
      );
    }
  }

  void _mountProse(
    String html, {
    String? renderedSource,
    required Map<String, int> slugCounts,
    required bool usesPrecomputed,
  }) {
    _renderedSource = renderedSource ?? cell.source;
    _renderedHtml = html;
    _renderedSlugCounts = slugCounts;
    _contentSlot.innerHTML = ''.toJS;
    final prose = createDiv(className: 'nb-md-prose')..innerHTML = html.toJS;
    _prose = prose;
    _hasCodeBlocks = prose.querySelector('.nb-md-code') != null;
    final nodes = prose.querySelectorAll('span.nb-interp[data-nb-interp]');
    final slots = <_InterpSlot>[];
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes.item(i);
      if (node == null || !node.isA<web.HTMLSpanElement>()) continue;
      final el = node as web.HTMLSpanElement;
      final target = el.getAttribute('data-nb-interp');
      if (target == null) continue;
      slots.add(
        _InterpSlot(
          el: el,
          target: target,
          lastValue: usesPrecomputed ? cell.interpolatedValues[target] : null,
          hasValue: usesPrecomputed,
        ),
      );
    }
    _interpSlots = slots;
    prose.onclick = ((web.MouseEvent e) {
      final target = e.target;
      if (target.isA<web.Element>()) {
        final el = target as web.Element;
        final interp = el.closest('.nb-interp[data-nb-copy]');
        if (interp != null) {
          final text = interp.getAttribute('data-nb-copy');
          if (text != null) {
            e.preventDefault();
            e.stopPropagation();
            trackAction(ActionType.action, 'copy_interpolation', group: 'cell');
            copyToClipboard(text);
            return;
          }
        }
        final anchor = el.closest('a');
        if (anchor != null) {
          final internal = anchor.getAttribute('data-nb-anchor');
          if (internal != null) {
            e.preventDefault();
            e.stopPropagation();
            onNavigateAnchor?.call(internal);
          }
          return;
        }
      }
      if (web.document.body?.classList.contains('nb-presentation-mode') ??
          false) {
        return;
      }
      onStartEdit();
    }).toJS;
    _contentSlot.append(prose);
  }

  web.HTMLDivElement _buildControls() {
    final wrap = createDiv(className: 'nb-cell-controls');

    _menu = CellActionMenu(
      cellRoot: root,
      buildItems: () => [
        CellMenuAction(
          isEditing ? 'Render preview' : 'Edit text',
          isEditing ? NablaIcons.check : NablaIcons.pencil,
          () {
            if (isEditing) {
              trackAction(ActionType.menu, 'render_markdown', group: 'cell');
              onCommit(currentSource, advance: false);
            } else {
              trackAction(ActionType.menu, 'edit_markdown', group: 'cell');
              onStartEdit();
            }
          },
          shortcut: isEditing ? '⇧↵' : null,
        ),
        const CellMenuDivider(),
        CellMenuAction('Move up', NablaIcons.arrowUp, () {
          trackAction(ActionType.menu, 'move_cell_up', group: 'cell');
          onMoveUp();
        }),
        CellMenuAction('Move down', NablaIcons.arrowDown, () {
          trackAction(ActionType.menu, 'move_cell_down', group: 'cell');
          onMoveDown();
        }),
        CellMenuAction('Duplicate cell', NablaIcons.copy, () {
          trackAction(ActionType.menu, 'duplicate_cell', group: 'cell');
          onDuplicate();
        }),
        CellMenuAction('Convert to Math', NablaIcons.math, () {
          trackAction(ActionType.menu, 'convert_to_math', group: 'cell');
          onConvertToMath();
        }),
        const CellMenuDivider(),
        CellMenuAction('Delete cell', NablaIcons.trash, () {
          trackAction(ActionType.menu, 'delete_cell', group: 'cell');
          onDelete();
        }, danger: true),
      ],
    );

    wrap
      ..append(_menu.button)
      ..append(_menu.popup);
    return wrap;
  }

  void _patchInterpolations() {
    for (final slot in _interpSlots) {
      final nextVal = cell.interpolatedValues[slot.target];
      if (slot.hasValue && slot.lastValue == nextVal) continue;
      final part = MarkdownRenderer.formatInterpolation(
        slot.target,
        document,
        registry: registry,
        precomputed: cell.interpolatedValues,
      );
      slot.el.className = part.className;
      if (part.title.isEmpty) {
        slot.el.removeAttribute('title');
      } else {
        slot.el.title = part.title;
      }
      if (part.copyText == null) {
        slot.el.removeAttribute('data-nb-copy');
      } else {
        slot.el.setAttribute('data-nb-copy', part.copyText!);
      }
      slot.el.innerHTML = part.innerHtml.toJS;
      slot
        ..lastValue = nextVal
        ..hasValue = true;
    }
  }

  static bool _sameSlugCounts(Map<String, int>? a, Map<String, int> b) {
    if (a == null || a.length != b.length) return false;
    for (final entry in b.entries) {
      if (a[entry.key] != entry.value) return false;
    }
    return true;
  }
}

final class _InterpSlot {
  new({
    required this.el,
    required this.target,
    required this.lastValue,
    required this.hasValue,
  });

  final web.HTMLSpanElement el;
  final String target;
  NablaValue? lastValue;
  bool hasValue;
}
