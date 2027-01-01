import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/utils.dart';
import '../engine/commands.dart';
import '../model/notebook.dart';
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
    required this.onInsertMathBelow,
    required this.onInsertTextBelow,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDuplicate,
    required this.onConvertToMath,
    required this.onDelete,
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
  final void Function() onInsertMathBelow;
  final void Function() onInsertTextBelow;
  final void Function() onMoveUp;
  final void Function() onMoveDown;
  final void Function() onDuplicate;
  final void Function() onConvertToMath;
  final void Function() onDelete;
  final void Function(String anchor)? onNavigateAnchor;

  late final web.HTMLDivElement root;
  late final CellActionMenu _menu;
  late final web.HTMLDivElement _contentSlot;
  CodeEditor? _editor;
  String? _renderedSource;
  String? _renderedHtml;

  /// Latest edited source text (falling back to persisted `cell.source`).
  String get currentSource => _editor?.value ?? cell.source;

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
    final nextHtml = MarkdownRenderer.renderToHtml(
      cell.source,
      document,
      registry: registry,
      precomputed: cell.interpolatedValues,
      headingSlugCounts: MarkdownRenderer.computeHeadingSlugCountsBefore(
        document,
        cell.uid,
      ),
    );
    if (_renderedSource == cell.source && _renderedHtml == nextHtml) {
      return;
    }
    _mountProse(nextHtml);
  }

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
      _renderedHtml = null;
      final editor = CodeEditor(
        mode: CodeEditorMode.markdown,
        registry: registry,
        env: document.env,
        initialText: cell.source,
        placeholder: 'Write Markdown prose, \$inline math\$, or {{r[1]}}...',
        onRunAndAdvance: (val) => onCommit(val, advance: true),
        onRunInPlace: (val) => onCommit(val, advance: false),
        onEscape: () => onCommit(currentSource, advance: false),
      );
      _editor = editor;
      _contentSlot.append(editor.root);
    } else {
      final sourceToRender = previewSource ?? cell.source;
      final html = MarkdownRenderer.renderToHtml(
        sourceToRender,
        document,
        registry: registry,
        precomputed: previewSource == null ? cell.interpolatedValues : null,
        headingSlugCounts: MarkdownRenderer.computeHeadingSlugCountsBefore(
          document,
          cell.uid,
        ),
      );
      _mountProse(html, renderedSource: sourceToRender);
    }
  }

  void _mountProse(String html, {String? renderedSource}) {
    _renderedSource = renderedSource ?? cell.source;
    _renderedHtml = html;
    _contentSlot.innerHTML = ''.toJS;
    final prose = createDiv(className: 'nb-md-prose')..innerHTML = html.toJS;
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
            copyToClipboard(text);
            final preview = text.length > 60
                ? '${text.substring(0, 57)}...'
                : text;
            showCopyToast(preview);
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
          isEditing ? NbIcons.check : NbIcons.pencil,
          () {
            if (isEditing) {
              onCommit(currentSource, advance: false);
            } else {
              onStartEdit();
            }
          },
          shortcut: isEditing ? '⇧↵' : null,
        ),
        const CellMenuDivider(),
        CellMenuAction('Insert math below', NbIcons.math, onInsertMathBelow),
        CellMenuAction('Insert text below', NbIcons.text, onInsertTextBelow),
        const CellMenuDivider(),
        CellMenuAction('Move up', NbIcons.arrowUp, onMoveUp),
        CellMenuAction('Move down', NbIcons.arrowDown, onMoveDown),
        CellMenuAction('Duplicate cell', NbIcons.copy, onDuplicate),
        CellMenuAction('Convert to Math', NbIcons.math, onConvertToMath),
        const CellMenuDivider(),
        CellMenuAction('Delete cell', NbIcons.trash, onDelete, danger: true),
      ],
    );

    wrap
      ..append(_menu.button)
      ..append(_menu.popup);
    return wrap;
  }
}
