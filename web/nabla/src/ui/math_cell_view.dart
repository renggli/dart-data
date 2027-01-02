import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../../../shared/utils.dart';
import '../engine/commands.dart';
import '../model/environment.dart';
import '../model/notebook.dart';
import '../model/value.dart';
import 'cell_menu.dart';
import 'chips.dart';
import 'code_editor.dart';
import 'control_view.dart';
import 'highlighter.dart';
import 'icons.dart';
import 'plot_view.dart';
import 'ui_helpers.dart';

/// Document-first view for a [MathCell]: clean syntax-highlighted input +
/// rendered MathML/Plot output at rest; inline [CodeEditor], minimal top-right
/// Mathematica-inspired controls & overflow menu, and contextual follow-up
/// chips strictly when focused.
///
/// Supports in-place [setFocused] toggling without destroying mounted WebGL
/// plots or causing layout jumps.
final class MathCellView {
  new({
    required this.cell,
    required this.environment,
    required this.registry,
    required this.isFocused,
    required this.onFocus,
    required this.onRun,
    required this.onControlChanged,
    required this.onInsertFollowUp,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDuplicate,
    required this.onConvertToText,
    required this.onDelete,
    required this.onBlurExit,
    this.onEditorBlur,
    this.onUpdateFlags,
    this.initialPlotHeight,
    this.onPlotHeightChanged,
  }) {
    _buildDom();
  }

  MathCell cell;
  Environment environment;
  final CommandRegistry registry;
  bool isFocused;
  double? initialPlotHeight;
  final void Function(double height)? onPlotHeightChanged;

  final void Function({int? caretOffset}) onFocus;
  final void Function(
    String source, {
    required bool advance,
    required bool approximate,
  })
  onRun;
  final void Function(String key, Object? value, {required bool recordUndo})
  onControlChanged;
  final void Function(String call) onInsertFollowUp;
  final void Function() onMoveUp;
  final void Function() onMoveDown;
  final void Function() onDuplicate;
  final void Function() onConvertToText;
  final void Function() onDelete;
  final void Function() onBlurExit;
  final void Function(web.FocusEvent event)? onEditorBlur;
  final void Function({bool? hideCode, bool? hideOutput, bool? pinned})?
  onUpdateFlags;

  late final web.HTMLDivElement root;
  late final web.HTMLSpanElement _badge;
  late final web.HTMLButtonElement _staleBtn;
  late final CellActionMenu _menu;
  late final web.HTMLDivElement _inputSlot;
  late final web.HTMLDivElement _hiddenStub;
  late final web.HTMLSpanElement _hiddenStubText;
  late final web.HTMLDivElement _outputSlot;
  late final web.HTMLDivElement _chipsSlot;

  CodeEditor? _editor;
  PlotView? _plotView;
  ControlView? _controlView;
  NablaValue? _renderedValue;
  String? _renderedSource;
  NablaValue? _renderedChipsValue;
  bool _renderedChipsFocused = false;

  /// Latest edited source text (falling back to persisted `cell.source`).
  String get currentSource => _editor?.value ?? cell.source;

  /// Focuses the embedded [CodeEditor], placing the caret at [caretOffset] when
  /// provided or at the end when [moveToEnd] is true.
  void focusEditor({bool moveToEnd = true, int? caretOffset}) {
    _editor?.focus(moveToEnd: moveToEnd, caretOffset: caretOffset);
  }

  /// Toggles focused/editing state in-place without destroying the output or
  /// any mounted WebGL [PlotView].
  void setFocused(
    bool focused, {
    bool focusInput = false,
    bool moveToEnd = true,
    int? caretOffset,
  }) {
    if (isFocused == focused) {
      if (focused && focusInput) {
        focusEditor(moveToEnd: moveToEnd, caretOffset: caretOffset);
      }
      return;
    }
    if (!focused) {
      _menu.close();
      if (_editor != null) {
        cell.source = _editor!.value;
        _syncHiddenStub();
      }
    }
    isFocused = focused;
    root.classList.toggle('focused', focused);
    _rebuildInputSlot();
    _rebuildChipsSlot();
    if (cell.hideCode || cell.hideOutput) {
      _plotView?.resize();
    }
    if (focused && focusInput) {
      focusEditor(moveToEnd: moveToEnd, caretOffset: caretOffset);
    }
  }

  /// Updates the cell data in-place, preserving mounted [PlotView] instances
  /// whenever `nextCell.value` is unchanged.
  void update(MathCell nextCell, Environment nextEnv, {double? plotHeight}) {
    final prevHideCode = cell.hideCode;
    final prevHideOutput = cell.hideOutput;
    final valueChanged = _renderedValue != nextCell.value;
    cell = nextCell;
    environment = nextEnv;
    if (plotHeight != null) initialPlotHeight = plotHeight;

    root.id = 'r${cell.id}';
    root.classList.toggle('stale', cell.stale);
    root.classList.toggle('nb-hide-code', cell.hideCode);
    root.classList.toggle('nb-hide-output', cell.hideOutput);
    root.classList.toggle('nb-cell-pinned', cell.pinned);
    root.classList.toggle('nb-has-error', cell.value is ErrorValue);
    root.classList.toggle('nb-no-output', _isOutputEmpty(cell.value));
    _staleBtn.style.display = cell.stale ? 'inline-flex' : 'none';
    _syncBadge();
    _syncHiddenStub();

    if (!isFocused) {
      if (_renderedSource != cell.source) {
        _rebuildInputSlot();
      }
    } else if (_editor != null && _renderedSource != cell.source) {
      if (_editor!.value != cell.source) {
        _editor!.value = cell.source;
      }
      _renderedSource = cell.source;
    }

    if (valueChanged) {
      final nextVal = nextCell.value;
      var updatedInPlace = false;
      if (nextVal is PlotValue && _plotView != null) {
        try {
          updatedInPlace = _plotView!.update(nextVal);
        } on Object {
          updatedInPlace = false;
        }
      } else if (nextVal != null && _controlView != null) {
        updatedInPlace = _controlView!.tryUpdateInPlace(
          nextVal,
          digits: environment.settings.digits,
        );
      }

      if (updatedInPlace) {
        _renderedValue = nextVal;
      } else {
        _rebuildOutputSlot();
        _plotView?.resize();
      }
    }
    if (isFocused != _renderedChipsFocused ||
        (isFocused && _renderedChipsValue != cell.value)) {
      _rebuildChipsSlot();
    }
    if ((prevHideCode != cell.hideCode || prevHideOutput != cell.hideOutput) &&
        !isFocused) {
      _plotView?.resize();
    }
  }

  /// Resizes any mounted plot canvas after layout or sidebar width changes.
  void resizeRenderables() {
    _plotView?.resize();
  }

  /// Disposes cell menus, interactive controls, and mounted WebGL plot views.
  void dispose() {
    _menu.dispose();
    _controlView?.dispose();
    _controlView = null;
    _plotView?.dispose();
    _plotView = null;
  }

  bool get _isPresentationMode =>
      web.document.body?.classList.contains('nb-presentation-mode') ?? false;

  static bool _isOutputEmpty(NablaValue? val) =>
      val == null ||
      (val is InfoValue && val.message.isEmpty) ||
      (val is StringValue && val.value.isEmpty);

  void _syncBadge() {
    _badge
      ..textContent = 'r[${cell.id}]'
      ..title = cell.hideCode
          ? 'Click to edit code (r[${cell.id}])'
          : 'Reference this result as r[${cell.id}] (click to edit)';
  }

  void _syncHiddenStub() {
    final trimmed = cell.source.trim();
    if (trimmed.isEmpty) {
      _hiddenStubText.textContent = 'Empty hidden cell. Click to edit.';
      return;
    }
    final lines = trimmed.split('\n');
    final first = lines.first.trim();
    _hiddenStubText.textContent = lines.length > 1
        ? '$first (${lines.length} lines)'
        : first;
  }

  void _buildDom() {
    final classes = <String>[
      'nb-cell',
      'nb-cell-math',
      if (isFocused) 'focused',
      if (cell.stale) 'stale',
      if (cell.hideCode) 'nb-hide-code',
      if (cell.hideOutput) 'nb-hide-output',
      if (cell.pinned) 'nb-cell-pinned',
      if (cell.value is ErrorValue) 'nb-has-error',
      if (_isOutputEmpty(cell.value)) 'nb-no-output',
    ];
    root = createDiv(className: classes.join(' '))
      ..id = 'r${cell.id}'
      ..setAttribute('data-uid', cell.uid);

    _badge = createSpan(className: 'nb-margin-id');
    _syncBadge();
    _badge.onclick = ((web.MouseEvent _) {
      if (_isPresentationMode) return;
      onFocus();
    }).toJS;

    _inputSlot = createDiv(className: 'nb-math-input-slot');

    _hiddenStub = createDiv(className: 'nb-hidden-stub')
      ..title = 'Hidden cell. Click to edit.';
    _hiddenStub.append(
      createSpan(className: 'nb-hidden-stub-icon')
        ..setAttribute('aria-hidden', 'true')
        ..innerHTML = NablaIcons.codeOff.toJS,
    );
    _hiddenStubText = createSpan(className: 'nb-hidden-stub-text');
    _hiddenStub
      ..append(_hiddenStubText)
      ..onclick = ((web.MouseEvent _) {
        if (_isPresentationMode) return;
        onFocus();
      }).toJS;
    _syncHiddenStub();

    final controls = _buildControls();

    _outputSlot = createDiv(className: 'nb-math-output');
    _chipsSlot = createDiv(className: 'nb-chips-slot');

    root
      ..append(_badge)
      ..append(_inputSlot)
      ..append(_hiddenStub)
      ..append(controls)
      ..append(_outputSlot)
      ..append(_chipsSlot)
      ..append(
        buildCellBracket(
          cell.uid,
          root,
          title: onUpdateFlags == null
              ? 'Drag to reorder cell'
              : 'Drag to reorder · Double-click to toggle Hide code',
          onDoubleClick: onUpdateFlags == null
              ? null
              : () {
                  if (_isPresentationMode) return;
                  if (!cell.hideCode && isFocused) {
                    onBlurExit();
                  }
                  trackAction(
                    ActionType.action,
                    'toggle_hide_code',
                    group: 'cell',
                  );
                  onUpdateFlags!(hideCode: !cell.hideCode);
                },
        ),
      );

    _rebuildInputSlot();
    _rebuildOutputSlot();
    _rebuildChipsSlot();
  }

  void _rebuildInputSlot() {
    _inputSlot.innerHTML = ''.toJS;
    _editor = null;
    _renderedSource = cell.source;

    if (isFocused) {
      final editor = CodeEditor(
        mode: CodeEditorMode.math,
        registry: registry,
        environment: environment,
        initialText: cell.source,
        placeholder: 'Enter expression, assignment (a := ...), or command...',
        onRunAndAdvance: (val) => onRun(val, advance: true, approximate: false),
        onRunInPlace: (val) => onRun(val, advance: false, approximate: false),
        onApproximate: (val) => onRun(val, advance: false, approximate: true),
        onEscape: onBlurExit,
        onBlur: onEditorBlur,
      );
      _editor = editor;
      _inputSlot.append(editor.root);
    } else {
      final inputPreview = createDiv(className: 'nb-math-input-rest');
      final pre = (web.document.createElement('pre') as web.HTMLPreElement)
        ..className = 'nb-math-code-rest'
        ..innerHTML =
            (cell.source.trim().isEmpty
                    ? '<span class="tok-comment">Empty math cell. Click to edit.</span>'
                    : SyntaxHighlighter.highlightMathHtml(
                        cell.source,
                        registry: registry,
                        environment: environment,
                      ))
                .toJS;
      inputPreview
        ..append(pre)
        ..onmousedown = ((web.MouseEvent e) {
          if (_isPresentationMode || e.button != 0) return;
          final offset = _caretOffsetFromPoint(
            pre,
            e.clientX.toDouble(),
            e.clientY.toDouble(),
            cell.source,
          );
          e.preventDefault();
          e.stopPropagation();
          onFocus(caretOffset: offset);
        }).toJS
        ..onclick = ((web.MouseEvent _) {
          if (_isPresentationMode || isFocused) return;
          onFocus(caretOffset: _caretOffsetFromSelection(pre, cell.source));
        }).toJS;
      _inputSlot.append(inputPreview);
    }
  }

  void _rebuildOutputSlot() {
    _controlView?.dispose();
    _controlView = null;
    _plotView?.dispose();
    _plotView = null;
    _outputSlot.innerHTML = ''.toJS;
    final val = cell.value;
    _renderedValue = val;

    if (val == null || _isOutputEmpty(val)) {
      _outputSlot.style.display = 'none';
      return;
    }
    _outputSlot.style.display = 'block';

    switch (val) {
      case PlotValue():
        try {
          final pv = PlotView(
            val,
            initialHeight: initialPlotHeight,
            onHeightChanged: (h) {
              initialPlotHeight = h;
              onPlotHeightChanged?.call(h);
            },
          );
          _plotView = pv;
          _outputSlot.append(pv.root);
        } on Object catch (e) {
          _outputSlot.append(
            createDiv(className: 'nb-output-error', text: '$e'),
          );
        }

      case ControlValue() || ControlGroupValue():
        final cv = ControlView(
          val,
          digits: environment.settings.digits,
          onChanged: onControlChanged,
        );
        _controlView = cv;
        _outputSlot.append(cv.root);

      case TableValue(:final dataFrame):
        final wrap = createDiv(className: 'nb-table-wrap');
        final table =
            (web.document.createElement('table') as web.HTMLTableElement)
              ..className = 'nb-table';
        final thead =
            web.document.createElement('thead') as web.HTMLTableSectionElement;
        final headRow =
            web.document.createElement('tr') as web.HTMLTableRowElement;
        for (final col in dataFrame.columns) {
          final th =
              (web.document.createElement('th') as web.HTMLTableCellElement)
                ..textContent = col.name
                ..title = '${col.name} (${col.type.name})';
          headRow.append(th);
        }
        thead.append(headRow);
        table.append(thead);

        final tbody =
            web.document.createElement('tbody') as web.HTMLTableSectionElement;
        final maxRows = dataFrame.rowCount > 50 ? 50 : dataFrame.rowCount;
        for (var r = 0; r < maxRows; r++) {
          final tr =
              web.document.createElement('tr') as web.HTMLTableRowElement;
          for (final col in dataFrame.columns) {
            final cellVal = col[r];
            final td =
                (web.document.createElement('td') as web.HTMLTableCellElement)
                  ..textContent = cellVal == null ? 'null' : '$cellVal';
            if (cellVal == null) td.classList.add('nb-table-null');
            tr.append(td);
          }
          tbody.append(tr);
        }
        table.append(tbody);
        wrap.append(table);

        wrap.append(
          createDiv(
            className: 'nb-table-meta',
            text: dataFrame.rowCount > maxRows
                ? 'Showing $maxRows of ${dataFrame.rowCount} rows × ${dataFrame.columnCount} cols'
                : '${dataFrame.rowCount} rows × ${dataFrame.columnCount} cols',
          ),
        );
        _outputSlot.append(wrap);

      case ErrorValue(:final message, :final suggestion):
        _outputSlot.append(
          createDiv(
            className: 'nb-output-error',
            text: suggestion != null ? '$message ($suggestion)' : message,
          ),
        );

      case InfoValue(:final message, :final title):
        final info = createDiv(className: 'nb-output-info');
        if (title != null && title.isNotEmpty) {
          info.append(
            createDiv(className: 'nb-output-info-title', text: title),
          );
        }
        final body = createElement(
          'pre',
          className: 'nb-output-info-body',
          text: message,
        );
        info.append(body);
        _outputSlot.append(info);

      default:
        final formatted = formatDisplayMathMl(val, display: true);
        final mathEl = createDiv(className: 'nb-output-math')
          ..innerHTML = formatted.mathMl.toJS;
        _outputSlot.append(mathEl);
        if (formatted.meta != null) {
          _outputSlot.append(
            createDiv(className: 'nb-table-meta', text: formatted.meta),
          );
        }

        final approx = val.approximateSummary(
          digits: environment.settings.digits,
          polar:
              environment.settings.complexDisplay == ComplexDisplayMode.polar,
        );
        if (approx != null) {
          final sub = createDiv(
            className: 'nb-output-approx',
            text: '≈ $approx',
          )..title = 'Click to copy approximation';
          sub.onclick = ((web.MouseEvent _) {
            trackAction(ActionType.action, 'copy_approximation', group: 'cell');
            copyToClipboard(approx);
          }).toJS;
          _outputSlot.append(sub);
        }
    }
  }

  void _rebuildChipsSlot() {
    _renderedChipsFocused = isFocused;
    _renderedChipsValue = cell.value;
    _chipsSlot.innerHTML = ''.toJS;
    if (!isFocused) {
      _chipsSlot.style.display = 'none';
      return;
    }
    final chips = ActionChips.build(
      'r[${cell.id}]',
      cell.value,
      registry,
      onInsertFollowUp,
    );
    if (chips.children.length > 0) {
      _chipsSlot.style.display = 'block';
      _chipsSlot.append(chips);
    } else {
      _chipsSlot.style.display = 'none';
    }
  }

  web.HTMLDivElement _buildControls() {
    final wrap = createDiv(className: 'nb-cell-controls');

    _staleBtn = createButton(
      className: 'nb-stale-pill',
      text: 'Stale',
      title: 'Cell output is out of date. Click to recompute.',
    )..style.display = cell.stale ? 'inline-flex' : 'none';
    _staleBtn.onmousedown = ((web.MouseEvent e) {
      e.preventDefault();
      e.stopPropagation();
      trackAction(ActionType.button, 'recompute_cell', group: 'execution');
      onRun(currentSource, advance: false, approximate: false);
    }).toJS;

    final runBtn = createButton(
      className: 'icon-btn nb-cell-run-btn',
      title: 'Evaluate (Shift+Enter)',
    )..innerHTML = NablaIcons.play.toJS;
    runBtn.onmousedown = ((web.MouseEvent e) {
      e.preventDefault();
      e.stopPropagation();
      trackAction(ActionType.button, 'evaluate_cell', group: 'execution');
      onRun(currentSource, advance: true, approximate: false);
    }).toJS;

    _menu = CellActionMenu(
      cellRoot: root,
      buildItems: () {
        final v = cell.value;
        final canCopy =
            v != null &&
            !_isOutputEmpty(v) &&
            v is! PlotValue &&
            v is! ErrorValue;
        return [
          if (onUpdateFlags != null) ...[
            CellMenuToggleStrip([
              CellMenuToggle(
                label: 'Hide code',
                iconSvg: NablaIcons.codeOff,
                active: cell.hideCode,
                title: 'Collapse code at rest (show output only)',
                onToggle: (next) {
                  trackAction(
                    ActionType.menu,
                    'toggle_hide_code',
                    group: 'cell',
                  );
                  onUpdateFlags!(hideCode: next);
                },
              ),
              CellMenuToggle(
                label: 'Hide output',
                iconSvg: NablaIcons.eyeOff,
                active: cell.hideOutput,
                title: 'Hide output at rest (errors remain visible)',
                onToggle: (next) {
                  trackAction(
                    ActionType.menu,
                    'toggle_hide_output',
                    group: 'cell',
                  );
                  onUpdateFlags!(hideOutput: next);
                },
              ),
              CellMenuToggle(
                label: 'Pin',
                iconSvg: NablaIcons.pin,
                active: cell.pinned,
                title: 'Pin to top while scrolling',
                onToggle: (next) {
                  trackAction(
                    ActionType.menu,
                    'toggle_pin_cell',
                    group: 'cell',
                  );
                  onUpdateFlags!(pinned: next);
                },
              ),
            ]),
            const CellMenuDivider(),
          ],
          CellMenuAction('Evaluate', NablaIcons.play, () {
            trackAction(ActionType.menu, 'evaluate_cell', group: 'execution');
            onRun(currentSource, advance: true, approximate: false);
          }, shortcut: '⇧↵'),
          CellMenuAction('Approximate', NablaIcons.approximate, () {
            trackAction(
              ActionType.menu,
              'approximate_cell',
              group: 'execution',
            );
            onRun(currentSource, advance: false, approximate: true);
          }, shortcut: '⌥↵'),
          if (canCopy) ...[
            const CellMenuDivider(),
            CellMenuAction('Copy result', NablaIcons.copy, () {
              trackAction(ActionType.menu, 'copy_result', group: 'cell');
              copyToClipboard(v.toCanonicalText());
            }),
            CellMenuAction('Copy LaTeX', NablaIcons.copy, () {
              trackAction(ActionType.menu, 'copy_latex', group: 'cell');
              copyToClipboard(v.toLatex());
            }),
          ],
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
          CellMenuAction('Convert to Text', NablaIcons.text, () {
            trackAction(ActionType.menu, 'convert_to_text', group: 'cell');
            onConvertToText();
          }),
          const CellMenuDivider(),
          CellMenuAction('Delete cell', NablaIcons.trash, () {
            trackAction(ActionType.menu, 'delete_cell', group: 'cell');
            onDelete();
          }, danger: true),
        ];
      },
    );

    wrap
      ..append(_staleBtn)
      ..append(runBtn)
      ..append(_menu.button)
      ..append(_menu.popup);

    return wrap;
  }
}

int? _caretOffsetFromPoint(
  web.HTMLPreElement pre,
  double clientX,
  double clientY,
  String source,
) {
  if (source.isEmpty) return 0;
  final doc = web.document as JSObject;
  web.Node? targetNode;
  int? targetOffset;
  if (doc.has('caretPositionFromPoint')) {
    final pos = doc.callMethod<JSObject?>(
      'caretPositionFromPoint'.toJS,
      clientX.toJS,
      clientY.toJS,
    );
    if (pos != null) {
      final rawNode = pos['offsetNode'];
      final rawOffset = pos['offset'];
      if (rawNode != null && rawNode.isA<web.Node>()) {
        targetNode = rawNode as web.Node;
        if (rawOffset != null && rawOffset.isA<JSNumber>()) {
          targetOffset = (rawOffset as JSNumber).toDartInt;
        }
      }
    }
  } else if (doc.has('caretRangeFromPoint')) {
    final range = doc.callMethod<JSObject?>(
      'caretRangeFromPoint'.toJS,
      clientX.toJS,
      clientY.toJS,
    );
    if (range != null) {
      final rawNode = range['startContainer'];
      final rawOffset = range['startOffset'];
      if (rawNode != null && rawNode.isA<web.Node>()) {
        targetNode = rawNode as web.Node;
        if (rawOffset != null && rawOffset.isA<JSNumber>()) {
          targetOffset = (rawOffset as JSNumber).toDartInt;
        }
      }
    }
  }
  if (targetNode == null || targetOffset == null) return null;
  final offset = _domOffsetInElement(pre, targetNode, targetOffset);
  return offset?.clamp(0, source.length);
}

int? _caretOffsetFromSelection(web.HTMLPreElement pre, String source) {
  if (source.isEmpty) return 0;
  final sel = web.window.getSelection();
  final anchorNode = sel?.anchorNode;
  if (anchorNode == null || sel == null) return null;
  final offset = _domOffsetInElement(pre, anchorNode, sel.anchorOffset);
  return offset?.clamp(0, source.length);
}

int? _domOffsetInElement(web.Node root, web.Node target, int targetOffset) {
  if (!root.contains(target)) return null;
  var total = 0;

  bool walk(web.Node node) {
    if (node == target) {
      if (node.nodeType == web.Node.TEXT_NODE) {
        total += targetOffset;
      } else {
        final children = node.childNodes;
        final limit = targetOffset.clamp(0, children.length);
        for (var i = 0; i < limit; i++) {
          total += (children.item(i)?.textContent ?? '').length;
        }
      }
      return true;
    }
    if (node.nodeType == web.Node.TEXT_NODE) {
      total += (node.textContent ?? '').length;
      return false;
    }
    final children = node.childNodes;
    for (var i = 0; i < children.length; i++) {
      final child = children.item(i);
      if (child != null && walk(child)) return true;
    }
    return false;
  }

  return walk(root) ? total : null;
}
