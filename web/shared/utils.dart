import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Mobile viewport width threshold in CSS pixels aligned with `shared/style.css`.
const int mobileBreakpoint = 767;

/// Checks whether an [element] is currently hidden.
bool isHidden(web.HTMLElement element) => element.hasAttribute('hidden');

/// Sets or removes the `hidden` attribute on an [element].
void setHidden(web.HTMLElement element, bool hidden) {
  if (hidden) {
    element.setAttribute('hidden', '');
  } else {
    element.removeAttribute('hidden');
  }
}

/// Copies [text] to the system clipboard and optionally shows a confirmation
/// toast (using [label] if provided, otherwise a truncated preview of [text]).
void copyToClipboard(String text, {bool notify = true, String? label}) {
  web.window.navigator.clipboard.writeText(text);
  if (notify) {
    final display = label ?? text;
    final preview = display.length > 36
        ? '${display.substring(0, 36)}…'
        : display;
    showToast('✓ Copied: $preview');
  }
}

/// Shows a non-intrusive floating status toast.
void showToast(String message) {
  var toast = _copyToast;
  if (toast == null) {
    toast = web.document.createElement('div') as web.HTMLDivElement;
    toast.id = 'global-copy-toast';
    toast.className = 'copy-toast';
    web.document.body?.appendChild(toast);
    _copyToast = toast;
  }

  toast.textContent = message;
  toast.classList.add('show');

  _copyToastTimer?.cancel();
  _copyToastTimer = Timer(const Duration(milliseconds: 1600), () {
    toast?.classList.remove('show');
  });
}

/// Whether the current viewport width is at or below [mobileBreakpoint].
bool isMobileViewport() => web.window.innerWidth <= mobileBreakpoint;

/// Whether the left application sidebar is currently collapsed.
bool isSidebarCollapsed() =>
    web.document.body?.classList.contains('sidebar-collapsed') ?? true;

/// Programmatically sets the left application sidebar's collapsed state,
/// persisting to `localStorage` on desktop and notifying listeners.
void setSidebarCollapsed(bool collapsed, {bool persist = true}) {
  final body = web.document.body;
  if (body == null) return;
  body.classList.toggle('sidebar-collapsed', collapsed);
  if (persist && !isMobileViewport()) {
    web.window.localStorage.setItem(
      'data_sidebar_collapsed',
      collapsed ? 'true' : 'false',
    );
  }
  web.window.dispatchEvent(web.CustomEvent('sidebar-change'));
}

/// Triggers a browser file download with [filename], [content], and [mimeType].
void downloadFile(String filename, String content, String mimeType) {
  final blob = web.Blob(
    [content.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final a = (web.document.createElement('a') as web.HTMLAnchorElement)
    ..href = url
    ..download = filename;
  a.click();
  web.URL.revokeObjectURL(url);
}

/// Subscribes to shared `[data-sidebar-toggle]` / `sidebar-change` events and
/// invokes [onToggled] immediately and after the CSS transition settles.
void setupSidebarToggle({void Function(bool collapsed)? onToggled}) {
  void fire() {
    final collapsed = isSidebarCollapsed();
    onToggled?.call(collapsed);
    Future<void>.delayed(const Duration(milliseconds: 280), () {
      onToggled?.call(collapsed);
    });
  }

  web.window.addEventListener('sidebar-change', ((web.Event _) => fire()).toJS);
}

/// Safe floating-point viewport coordinates for [web.MouseEvent] and
/// [web.PointerEvent], avoiding `package:web`'s `int` getter cast failures
/// on fractional browser coordinates.
extension MouseEventCoordinates on web.MouseEvent {
  @JS('clientX')
  external num get _rawClientX;

  @JS('clientY')
  external num get _rawClientY;

  /// Floating-point viewport X coordinate.
  double get clientXDouble => _rawClientX.toDouble();

  /// Floating-point viewport Y coordinate.
  double get clientYDouble => _rawClientY.toDouble();
}

/// Floating copy notification toast reference.
web.HTMLDivElement? _copyToast;
Timer? _copyToastTimer;
