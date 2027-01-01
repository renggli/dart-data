import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../model/value.dart';
import 'icons.dart';
import 'ui_helpers.dart';

/// Interactive control panel rendering one or more [ControlValue] controls
/// inside a notebook cell output.
///
/// Supports per-entry [tryUpdateInPlace] reconciliation so live control
/// interactions and dynamic slider bounds preserve pointer capture and focus
/// across reactive updates.
final class ControlView {
  /// Builds interactive control widgets for [initialValue] (`ControlValue` or
  /// `ControlGroupValue`).
  new(
    NablaValue initialValue, {
    required this.digits,
    required this.onChanged,
  }) {
    root = createDiv(className: 'nb-ctrl-group')
      ..onmousedown = ((web.MouseEvent e) => e.stopPropagation()).toJS
      ..onclick = ((web.MouseEvent e) => e.stopPropagation()).toJS;
    _mountAll(initialValue);
  }

  /// Display precision for numeric slider readouts.
  int digits;

  /// Invoked when the user adjusts or commits a control value (`null` resets).
  final void Function(String key, Object? value, {required bool recordUndo})
  onChanged;

  /// Root container mounted into the cell output slot.
  late final web.HTMLDivElement root;

  final List<_ControlEntry> _entries = [];

  /// Disposes any pending input debounce timers.
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    _entries.clear();
  }

  /// Reconciles existing DOM controls per-entry by key and compatible kind,
  /// updating slider bounds/labels and select options in-place without
  /// destroying active inputs. Returns `false` only when [nextValue] is not a
  /// control or control group.
  bool tryUpdateInPlace(NablaValue nextValue, {required int digits}) {
    this.digits = digits;
    final list = _extractControls(nextValue);
    if (list == null) return false;

    final byKey = <String, _ControlEntry>{for (final e in _entries) e.key: e};
    final nextEntries = <_ControlEntry>[];
    final reusedKeys = <String>{};

    for (final ctrl in list) {
      final existing = byKey[ctrl.key];
      if (existing != null &&
          !reusedKeys.contains(ctrl.key) &&
          existing.canUpdateFrom(ctrl)) {
        existing.updateFrom(ctrl, digits: digits);
        nextEntries.add(existing);
        reusedKeys.add(ctrl.key);
      } else {
        nextEntries.add(_createEntry(ctrl));
      }
    }

    for (final old in _entries) {
      if (!reusedKeys.contains(old.key)) {
        old.dispose();
        old.row.remove();
      }
    }

    // Reorder / insert children minimally so existing nodes keep focus/capture.
    for (var i = 0; i < nextEntries.length; i++) {
      final desired = nextEntries[i].row;
      final currentAtI = i < root.children.length
          ? root.children.item(i)
          : null;
      if (currentAtI != desired) {
        if (currentAtI != null) {
          root.insertBefore(desired, currentAtI);
        } else {
          root.append(desired);
        }
      }
    }

    _entries
      ..clear()
      ..addAll(nextEntries);
    _syncGroupClass();
    return true;
  }

  void _mountAll(NablaValue value) {
    final list = _extractControls(value) ?? const <ControlValue>[];
    for (final ctrl in list) {
      final entry = _createEntry(ctrl);
      _entries.add(entry);
      root.append(entry.row);
    }
    _syncGroupClass();
  }

  void _syncGroupClass() {
    root.classList.toggle('nb-ctrl-group-multi', _entries.length >= 2);
  }

  _ControlEntry _createEntry(ControlValue ctrl) => switch (ctrl) {
    SliderValue() => _SliderEntry(ctrl, digits: digits, onChanged: onChanged),
    InputValue() => _InputEntry(ctrl, onChanged: onChanged),
    ToggleValue() => _ToggleEntry(ctrl, onChanged: onChanged),
    SelectValue() => _SelectEntry(ctrl, onChanged: onChanged),
  };

  static List<ControlValue>? _extractControls(NablaValue val) => switch (val) {
    ControlValue() => [val],
    ControlGroupValue(:final controls) => controls,
    _ => null,
  };
}

sealed class _ControlEntry {
  String get key;
  web.HTMLDivElement get row;
  bool canUpdateFrom(ControlValue next);
  void updateFrom(ControlValue next, {required int digits});
  void dispose();
}

final class _SliderEntry implements _ControlEntry {
  new(SliderValue initial, {required int digits, required this.onChanged})
    : _current = initial {
    row = createDiv(className: 'nb-ctrl-row nb-ctrl-slider-row');

    final header = createDiv(className: 'nb-ctrl-header');

    _labelEl = createSpan(
      className: 'nb-ctrl-label',
      text: initial.label ?? initial.symbol ?? initial.key,
    );

    final readoutWrap = createDiv(className: 'nb-ctrl-readout-wrap');

    _numberInput =
        createInput(
            type: 'number',
            className: 'custom-number-input nb-ctrl-num',
          )
          ..min = '${initial.min}'
          ..max = '${initial.max}'
          ..step = '${initial.step}'
          ..value = formatRealDigits(initial.value, digits)
          ..setAttribute('aria-label', '${_labelEl.textContent} numeric value');

    _resetBtn = _buildResetButton(
      title: 'Reset to default (${initial.defaultValue})',
      ariaLabel: 'Reset slider',
    );

    readoutWrap
      ..append(_numberInput)
      ..append(_resetBtn);

    header
      ..append(_labelEl)
      ..append(readoutWrap);

    final sliderWrap = createDiv(className: 'nb-ctrl-slider-wrap');

    _minEl = createSpan(
      className: 'nb-ctrl-bound',
      text: PlotValue.formatBound(initial.min),
    );

    _rangeInput =
        createInput(type: 'range', className: 'custom-slider nb-ctrl-slider')
          ..min = '${initial.min}'
          ..max = '${initial.max}'
          ..step = '${initial.step}'
          ..value = '${initial.value}'
          ..setAttribute('aria-label', _labelEl.textContent ?? 'Slider');

    _maxEl = createSpan(
      className: 'nb-ctrl-bound',
      text: PlotValue.formatBound(initial.max),
    );

    sliderWrap
      ..append(_minEl)
      ..append(_rangeInput)
      ..append(_maxEl);

    row
      ..append(header)
      ..append(sliderWrap);

    _syncResetVisibility();

    _rangeInput.onpointerdown = ((web.PointerEvent _) {
      _isDragging = true;
    }).toJS;
    _rangeInput.onpointerup = ((web.PointerEvent _) {
      _isDragging = false;
    }).toJS;
    _rangeInput.onpointercancel = ((web.PointerEvent _) {
      _isDragging = false;
    }).toJS;

    _rangeInput.oninput = ((web.Event _) {
      final parsed = double.tryParse(_rangeInput.value);
      if (parsed == null || !parsed.isFinite) return;
      _numberInput.value = formatRealDigits(parsed, _lastDigits);
      _scheduleLiveUpdate(parsed);
    }).toJS;

    _rangeInput.onchange = ((web.Event _) {
      _isDragging = false;
      final parsed = double.tryParse(_rangeInput.value);
      if (parsed == null || !parsed.isFinite) return;
      _rafPending = false;
      _queuedValue = null;
      trackAction(ActionType.slider, 'control_slider', group: 'controls');
      onChanged(_current.key, parsed, recordUndo: true);
    }).toJS;

    _numberInput.onchange = ((web.Event _) {
      final parsed = double.tryParse(_numberInput.value);
      if (parsed == null || !parsed.isFinite) {
        _numberInput.value = formatRealDigits(_current.value, _lastDigits);
        return;
      }
      final clamped = parsed.clamp(_current.min, _current.max);
      _rangeInput.value = '$clamped';
      trackAction(
        ActionType.action,
        'control_slider_number',
        group: 'controls',
      );
      onChanged(_current.key, clamped, recordUndo: true);
    }).toJS;

    _resetBtn.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      _isDragging = false;
      _rafPending = false;
      _queuedValue = null;
      _rangeInput.value = '${_current.defaultValue}';
      _numberInput.value = formatRealDigits(_current.defaultValue, _lastDigits);
      trackAction(ActionType.button, 'reset_control', group: 'controls');
      onChanged(_current.key, null, recordUndo: true);
    }).toJS;

    _lastDigits = digits;
  }

  final void Function(String key, Object? value, {required bool recordUndo})
  onChanged;
  SliderValue _current;
  int _lastDigits = 10;
  bool _isDragging = false;
  bool _rafPending = false;
  double? _queuedValue;

  @override
  String get key => _current.key;

  @override
  late final web.HTMLDivElement row;
  late final web.HTMLSpanElement _labelEl;
  late final web.HTMLSpanElement _minEl;
  late final web.HTMLSpanElement _maxEl;
  late final web.HTMLInputElement _rangeInput;
  late final web.HTMLInputElement _numberInput;
  late final web.HTMLButtonElement _resetBtn;

  void _scheduleLiveUpdate(double val) {
    _queuedValue = val;
    if (_rafPending) return;
    _rafPending = true;
    web.window.requestAnimationFrame(
      ((num _) {
        _rafPending = false;
        final next = _queuedValue;
        if (next != null) {
          onChanged(_current.key, next, recordUndo: false);
        }
      }).toJS,
    );
  }

  void _syncResetVisibility() {
    final tol = 1e-9 * math.max(1.0, (_current.max - _current.min).abs());
    final atDefault = (_current.value - _current.defaultValue).abs() <= tol;
    _resetBtn.disabled = atDefault;
  }

  @override
  bool canUpdateFrom(ControlValue next) =>
      next is SliderValue && next.key == _current.key;

  @override
  void updateFrom(ControlValue next, {required int digits}) {
    final s = next as SliderValue;
    final boundsChanged =
        s.min != _current.min ||
        s.max != _current.max ||
        s.step != _current.step;
    _current = s;
    _lastDigits = digits;
    final labelText = s.label ?? s.symbol ?? s.key;
    _labelEl.textContent = labelText;
    _rangeInput.setAttribute('aria-label', labelText);
    _numberInput.setAttribute('aria-label', '$labelText numeric value');
    _resetBtn.title = 'Reset to default (${s.defaultValue})';

    if (boundsChanged) {
      _minEl.textContent = PlotValue.formatBound(s.min);
      _maxEl.textContent = PlotValue.formatBound(s.max);
      _rangeInput
        ..min = '${s.min}'
        ..max = '${s.max}'
        ..step = '${s.step}';
      _numberInput
        ..min = '${s.min}'
        ..max = '${s.max}'
        ..step = '${s.step}';
    }
    if (boundsChanged || !_isDragging) {
      _rangeInput.value = '${s.value}';
    }
    if (boundsChanged || web.document.activeElement != _numberInput) {
      _numberInput.value = formatRealDigits(s.value, digits);
    }
    _syncResetVisibility();
  }

  @override
  void dispose() {
    _queuedValue = null;
  }
}

final class _InputEntry implements _ControlEntry {
  new(InputValue initial, {required this.onChanged}) : _current = initial {
    row = createDiv(className: 'nb-ctrl-row');

    final header = _buildControlHeader(
      label: initial.label ?? initial.symbol ?? initial.key,
      resetTitle: 'Reset to default (${initial.defaultSource})',
      resetAriaLabel: 'Reset formula input',
    );
    _labelEl = header.labelEl;
    _resetBtn = header.resetBtn;

    _textInput =
        createInput(type: 'text', className: 'custom-text-input nb-ctrl-input')
          ..value = initial.source
          ..setAttribute('spellcheck', 'false')
          ..setAttribute('autocomplete', 'off')
          ..setAttribute('aria-label', _labelEl.textContent ?? 'Formula input');

    row
      ..append(header.element)
      ..append(_textInput);

    _syncError();
    _syncResetVisibility();

    _textInput.onmouseenter = ((web.MouseEvent _) => _showErrorTip()).toJS;
    _textInput.onmouseleave = ((web.MouseEvent _) => _hideErrorTip()).toJS;

    _textInput.oninput = ((web.Event _) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 140), () {
        onChanged(_current.key, _textInput.value, recordUndo: false);
      });
    }).toJS;

    _textInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        _debounceTimer?.cancel();
        trackAction(ActionType.action, 'control_input', group: 'controls');
        onChanged(_current.key, _textInput.value, recordUndo: true);
      } else if (e.key == 'Escape') {
        e.preventDefault();
        _textInput.blur();
      }
    }).toJS;

    _textInput.onblur = ((web.FocusEvent _) {
      _debounceTimer?.cancel();
      if (_textInput.value != _current.source) {
        trackAction(ActionType.action, 'control_input', group: 'controls');
        onChanged(_current.key, _textInput.value, recordUndo: true);
      }
    }).toJS;

    _resetBtn.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      _debounceTimer?.cancel();
      _textInput.value = _current.defaultSource;
      trackAction(ActionType.button, 'reset_control', group: 'controls');
      onChanged(_current.key, null, recordUndo: true);
    }).toJS;
  }

  final void Function(String key, Object? value, {required bool recordUndo})
  onChanged;
  InputValue _current;
  Timer? _debounceTimer;
  String? _errorMessage;
  web.HTMLDivElement? _errorTip;

  @override
  String get key => _current.key;

  @override
  late final web.HTMLDivElement row;
  late final web.HTMLSpanElement _labelEl;
  late final web.HTMLInputElement _textInput;
  late final web.HTMLButtonElement _resetBtn;

  void _syncError() {
    final val = _current.evaluated;
    if (val is ErrorValue) {
      _errorMessage = val.message;
      _textInput
        ..classList.add('has-error')
        ..setAttribute('aria-invalid', 'true');
      final tip = _errorTip;
      if (tip != null) {
        tip.textContent = val.message;
        _positionErrorTip(tip);
      }
      return;
    }
    _errorMessage = null;
    _textInput
      ..classList.remove('has-error')
      ..removeAttribute('aria-invalid');
    _hideErrorTip();
  }

  void _showErrorTip() {
    final message = _errorMessage;
    if (message == null) return;
    var tip = _errorTip;
    if (tip == null) {
      tip = createDiv(className: 'nb-ctrl-error-tip', text: message)
        ..setAttribute('role', 'tooltip');
      web.document.body?.append(tip);
      _errorTip = tip;
    } else {
      tip.textContent = message;
    }
    _positionErrorTip(tip);
  }

  void _positionErrorTip(web.HTMLDivElement tip) {
    final rect = _textInput.getBoundingClientRect();
    final tipRect = tip.getBoundingClientRect();
    final maxLeft = math.max(
      12.0,
      web.window.innerWidth - tipRect.width - 12.0,
    );
    final left = rect.left.clamp(12.0, maxLeft);
    final belowTop = rect.bottom + 6.0;
    final top = belowTop + tipRect.height > web.window.innerHeight - 12.0
        ? math.max(12.0, rect.top - tipRect.height - 6.0)
        : belowTop;
    tip.style
      ..left = '${left}px'
      ..top = '${top}px';
  }

  void _hideErrorTip() {
    _errorTip?.remove();
    _errorTip = null;
  }

  void _syncResetVisibility() {
    _resetBtn.disabled = _current.source == _current.defaultSource;
  }

  @override
  bool canUpdateFrom(ControlValue next) =>
      next is InputValue && next.key == _current.key;

  @override
  void updateFrom(ControlValue next, {required int digits}) {
    final inp = next as InputValue;
    _current = inp;
    _labelEl.textContent = inp.label ?? inp.symbol ?? inp.key;
    _resetBtn.title = 'Reset to default (${inp.defaultSource})';
    if (web.document.activeElement != _textInput) {
      _textInput.value = inp.source;
    }
    _syncError();
    _syncResetVisibility();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _hideErrorTip();
  }
}

final class _ToggleEntry implements _ControlEntry {
  new(ToggleValue initial, {required this.onChanged}) : _current = initial {
    row = createDiv(className: 'nb-ctrl-row nb-ctrl-toggle-row');

    final labelWrap = createElement('label', className: 'nb-ctrl-toggle-label');

    _labelEl = createSpan(
      className: 'nb-ctrl-label',
      text: initial.label ?? initial.symbol ?? initial.key,
    );

    final toggle = buildToggleSwitch(
      checked: initial.value,
      ariaLabel: _labelEl.textContent ?? 'Toggle',
    );
    _checkbox = toggle.input;

    labelWrap
      ..append(_labelEl)
      ..append(toggle.root);

    _resetBtn = _buildResetButton(
      title: 'Reset to default (${initial.defaultValue})',
      ariaLabel: 'Reset toggle',
    );

    row
      ..append(labelWrap)
      ..append(_resetBtn);

    _syncResetVisibility();

    _checkbox.onchange = ((web.Event _) {
      trackAction(ActionType.button, 'control_toggle', group: 'controls');
      onChanged(_current.key, _checkbox.checked, recordUndo: true);
    }).toJS;

    _resetBtn.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      _checkbox.checked = _current.defaultValue;
      trackAction(ActionType.button, 'reset_control', group: 'controls');
      onChanged(_current.key, _current.defaultValue, recordUndo: true);
    }).toJS;
  }

  final void Function(String key, Object? value, {required bool recordUndo})
  onChanged;
  ToggleValue _current;

  @override
  String get key => _current.key;

  @override
  late final web.HTMLDivElement row;
  late final web.HTMLSpanElement _labelEl;
  late final web.HTMLInputElement _checkbox;
  late final web.HTMLButtonElement _resetBtn;

  void _syncResetVisibility() =>
      _resetBtn.disabled = _current.value == _current.defaultValue;

  @override
  bool canUpdateFrom(ControlValue next) =>
      next is ToggleValue && next.key == _current.key;

  @override
  void updateFrom(ControlValue next, {required int digits}) {
    final t = next as ToggleValue;
    _current = t;
    _labelEl.textContent = t.label ?? t.symbol ?? t.key;
    _checkbox.checked = t.value;
    _resetBtn.title = 'Reset to default (${t.defaultValue})';
    _syncResetVisibility();
  }

  @override
  void dispose() {}
}

final class _SelectEntry implements _ControlEntry {
  new(SelectValue initial, {required this.onChanged}) : _current = initial {
    row = createDiv(className: 'nb-ctrl-row nb-ctrl-select-row');

    final header = _buildControlHeader(
      label: initial.label ?? initial.symbol ?? initial.key,
      resetTitle: 'Reset to default',
      resetAriaLabel: 'Reset selection',
    );
    _labelEl = header.labelEl;
    _resetBtn = header.resetBtn;

    row.append(header.element);

    if (initial.style == 'segmented') {
      _segmented = createDiv(className: 'nb-ctrl-segmented')
        ..setAttribute('role', 'radiogroup')
        ..setAttribute('aria-label', _labelEl.textContent ?? 'Select');
      _populateSegmented(initial);
      row.append(_segmented!);
    } else {
      _select = (web.document.createElement('select') as web.HTMLSelectElement)
        ..className = 'custom-select nb-ctrl-select'
        ..setAttribute('aria-label', _labelEl.textContent ?? 'Select');
      _populateSelect(initial);
      _select!.onchange = ((web.Event _) {
        final idx = int.tryParse(_select!.value) ?? 0;
        trackAction(ActionType.select, 'control_select', group: 'controls');
        onChanged(_current.key, idx, recordUndo: true);
      }).toJS;
      row.append(_select!);
    }

    _syncResetVisibility();

    _resetBtn.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      _select?.value = '${_current.defaultIndex}';
      trackAction(ActionType.button, 'reset_control', group: 'controls');
      onChanged(_current.key, _current.defaultIndex, recordUndo: true);
    }).toJS;
  }

  final void Function(String key, Object? value, {required bool recordUndo})
  onChanged;
  SelectValue _current;

  @override
  String get key => _current.key;

  @override
  late final web.HTMLDivElement row;
  late final web.HTMLSpanElement _labelEl;
  web.HTMLSelectElement? _select;
  web.HTMLDivElement? _segmented;
  late final web.HTMLButtonElement _resetBtn;

  void _populateSelect(SelectValue s) {
    final sel = _select!;
    sel.replaceChildren(<JSAny>[].toJS);
    final groups = s.groups;
    if (groups == null || groups.length != s.options.length) {
      for (var i = 0; i < s.options.length; i++) {
        sel.append(_buildOption(s, i));
      }
      return;
    }
    final groupEls = <String, web.HTMLOptGroupElement>{};
    for (var i = 0; i < s.options.length; i++) {
      final groupName = groups[i].trim();
      final opt = _buildOption(s, i);
      if (groupName.isEmpty) {
        sel.append(opt);
      } else {
        final og = groupEls.putIfAbsent(groupName, () {
          final el = (web.document.createElement(
            'optgroup',
          ) as web.HTMLOptGroupElement)..label = groupName;
          sel.append(el);
          return el;
        });
        og.append(opt);
      }
    }
  }

  web.HTMLOptionElement _buildOption(SelectValue s, int i) =>
      (web.document.createElement('option') as web.HTMLOptionElement)
        ..value = '$i'
        ..textContent = s.labelAt(i)
        ..selected = i == s.selectedIndex;

  void _populateSegmented(SelectValue s) {
    final bar = _segmented!;
    bar.replaceChildren(<JSAny>[].toJS);
    final count = s.options.length;
    for (var i = 0; i < count; i++) {
      final isSel = i == s.selectedIndex;
      final btn =
          createButton(
              className: isSel ? 'nb-ctrl-seg-btn active' : 'nb-ctrl-seg-btn',
              text: s.labelAt(i),
            )
            ..setAttribute('role', 'radio')
            ..setAttribute('aria-checked', isSel ? 'true' : 'false')
            ..tabIndex = isSel ? 0 : -1;
      final idx = i;
      btn.onclick = ((web.MouseEvent e) {
        e.stopPropagation();
        if (idx != _current.selectedIndex) {
          trackAction(
            ActionType.button,
            'control_segmented',
            group: 'controls',
          );
          onChanged(_current.key, idx, recordUndo: true);
        }
      }).toJS;
      btn.onkeydown = ((web.KeyboardEvent e) {
        if (count == 0) return;
        final nextIdx = switch (e.key) {
          'ArrowRight' || 'ArrowDown' => (idx + 1) % count,
          'ArrowLeft' || 'ArrowUp' => (idx - 1 + count) % count,
          'Home' => 0,
          'End' => count - 1,
          _ => null,
        };
        if (nextIdx == null) return;
        e.preventDefault();
        e.stopPropagation();
        final target = bar.children.item(nextIdx);
        if (target != null && target.isA<web.HTMLElement>()) {
          (target as web.HTMLElement).focus();
        }
        if (nextIdx != _current.selectedIndex) {
          trackAction(
            ActionType.shortcut,
            'control_segmented',
            group: 'controls',
          );
          onChanged(_current.key, nextIdx, recordUndo: true);
        }
      }).toJS;
      bar.append(btn);
    }
  }

  void _syncResetVisibility() =>
      _resetBtn.disabled = _current.selectedIndex == _current.defaultIndex;

  bool _sameStructure(SelectValue a, SelectValue b) {
    if (a.options.length != b.options.length) return false;
    for (var i = 0; i < a.options.length; i++) {
      if (a.labelAt(i) != b.labelAt(i)) return false;
      final ga = a.groups != null && i < a.groups!.length ? a.groups![i] : '';
      final gb = b.groups != null && i < b.groups!.length ? b.groups![i] : '';
      if (ga != gb) return false;
    }
    return true;
  }

  @override
  bool canUpdateFrom(ControlValue next) =>
      next is SelectValue &&
      next.key == _current.key &&
      next.style == _current.style;

  @override
  void updateFrom(ControlValue next, {required int digits}) {
    final s = next as SelectValue;
    final optionsChanged = !_sameStructure(_current, s);
    _current = s;
    _labelEl.textContent = s.label ?? s.symbol ?? s.key;
    if (_segmented != null) {
      if (optionsChanged) {
        _populateSegmented(s);
      } else {
        for (var i = 0; i < _segmented!.children.length; i++) {
          final el = _segmented!.children.item(i)! as web.HTMLElement;
          final active = i == s.selectedIndex;
          el
            ..classList.toggle('active', active)
            ..setAttribute('aria-checked', active ? 'true' : 'false')
            ..tabIndex = active ? 0 : -1;
        }
      }
    } else if (_select != null) {
      if (optionsChanged) {
        _populateSelect(s);
      }
      _select!.value = '${s.selectedIndex}';
    }
    _syncResetVisibility();
  }

  @override
  void dispose() {}
}

({
  web.HTMLDivElement element,
  web.HTMLSpanElement labelEl,
  web.HTMLButtonElement resetBtn,
})
_buildControlHeader({
  required String label,
  required String resetTitle,
  required String resetAriaLabel,
}) {
  final element = createDiv(className: 'nb-ctrl-header');
  final labelEl = createSpan(className: 'nb-ctrl-label', text: label);
  final resetBtn = _buildResetButton(
    title: resetTitle,
    ariaLabel: resetAriaLabel,
  );
  element
    ..append(labelEl)
    ..append(resetBtn);
  return (element: element, labelEl: labelEl, resetBtn: resetBtn);
}

web.HTMLButtonElement _buildResetButton({
  required String title,
  required String ariaLabel,
}) => createButton(className: 'icon-btn nb-ctrl-reset', title: title)
  ..setAttribute('aria-label', ariaLabel)
  ..innerHTML = NablaIcons.undo.toJS;
