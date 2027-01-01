/// Shared Google Analytics (`gtag`) action tracking for `web/` applications.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// The UI control or interaction kind that triggered a tracked action.
enum ActionType {
  /// Desktop dropdown menu item.
  menu,

  /// Keyboard shortcut.
  shortcut,

  /// Button, toggle, preset, or inspector pill click.
  button,

  /// `<select>` dropdown change.
  select,

  /// Committed range slider change (`onChange`, not `onInput`).
  slider,

  /// Discrete canvas, drag-drop, inline-edit, or file-load action.
  action,
}

/// Converts a camelCase, PascalCase, or kebab-case [identifier] into a
/// lowercase `snake_case` analytics ID.
String toAnalyticsId(String identifier) => identifier
    .replaceAll(RegExp(r'(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])'), '_')
    .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '')
    .toLowerCase();

/// Tracks a user-initiated UI action as a Google Analytics `select_content`
/// event.
///
/// Emits `gtag('event', 'select_content', params)` with:
/// - `content_type`: [type] name — the [ActionType] control that triggered the
///   action.
/// - `content_id`: [id] — the specific action identifier.
/// - `content_group`: [group] — optional feature area or category (omitted when
///   `null`).
///
/// Use static, low-cardinality `snake_case` strings for [id] and [group]. Never
/// pass user-entered labels, file names, or error messages.
///
/// Do not call [trackAction] for:
/// - Standard `<a>` links (already tracked automatically by Google Analytics).
/// - Programmatic or startup calls (for example, initial preset auto-loads or
///   internal view resets).
/// - High-frequency continuous events (such as `mousemove`, `wheel`, panning,
///   or slider `onInput`).
///
/// Safely does nothing when `globalThis.gtag` is absent or not a function
/// (for example, in local development or when blocked by a content blocker).
///
/// ```dart
/// trackAction(ActionType.button, 'zoom_in', group: 'view');
/// trackAction(ActionType.menu, 'file_export', group: 'file');
/// ```
void trackAction(ActionType type, String id, {String? group}) {
  final gtag = globalContext['gtag'];
  if (!gtag.isA<JSFunction>()) return;

  (gtag as JSFunction).callAsFunction(
    null,
    'event'.toJS,
    'select_content'.toJS,
    {
      'content_type': type.name,
      'content_id': id,
      'content_group': ?group,
    }.jsify(),
  );
}
