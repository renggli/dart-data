import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
import '../engine/commands.dart';
import '../model/value.dart';
import 'ui_helpers.dart';

/// Builds contextual math action chips strictly for the currently focused
/// math cell.
abstract final class ActionChips {
  /// Builds the contextual chip bar DOM element for [inputSource] and [value].
  static web.HTMLDivElement build(
    String inputSource,
    NablaValue? value,
    CommandRegistry registry,
    void Function(String newCall) onApply,
  ) {
    final row = createDiv(className: 'nb-contextual-chips');

    if (value == null || inputSource.trim().isEmpty) {
      return row;
    }

    for (final cmd in registry.all) {
      if (cmd.chipLabel == null || cmd.appliesTo == null) continue;
      if (!cmd.appliesTo!(value)) continue;
      final call = cmd.buildChipCall?.call(inputSource.trim(), value);
      if (call == null) continue;

      final btn = createButton(
        className: 'nb-chip',
        text: cmd.chipLabel,
        title: cmd.doc,
      );
      btn.onmousedown = ((web.MouseEvent e) {
        e.preventDefault();
        trackAction(
          ActionType.button,
          'chip_${toAnalyticsId(cmd.name)}',
          group: 'chips',
        );
        onApply(call);
      }).toJS;
      row.append(btn);
    }

    return row;
  }
}
