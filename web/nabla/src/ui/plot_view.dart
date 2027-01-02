import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../../shared/graph/ui/graph_widget.dart';
import '../../../shared/utils.dart';
import '../model/plot_svg.dart';
import '../model/value.dart';
import 'ui_helpers.dart';

/// Interactive plot view inside a notebook cell powered by [GraphWidget].
final class PlotView {
  /// Creates a vertically resizable plot view for [plot].
  new(this.plot, {double? initialHeight, this.onHeightChanged}) {
    root = createDiv(className: 'nb-plot');

    _syncTitle(plot.title);

    final defaultH = (plot.height ?? (plot.is3d ? 340.0 : 300.0)).clamp(
      minHeight,
      maxHeight,
    );
    final startH = (initialHeight ?? defaultH).clamp(minHeight, maxHeight);
    final scene3d = buildPlotScene3D(plot);
    if (scene3d != null) {
      _widget = GraphWidget.view3d(scene3d, height: startH);
    } else {
      final scene2d = buildPlotScene2D(plot);
      _widget = GraphWidget.view2d(scene2d, height: startH);
    }
    root
      ..append(_widget.element)
      ..append(_buildResizeHandle(defaultH));
  }

  static const double minHeight = 160.0;
  static const double maxHeight = 900.0;

  /// Backing plot specification.
  PlotValue plot;

  /// Invoked when the user finishes resizing the plot vertically.
  final void Function(double height)? onHeightChanged;

  /// Root DOM element mounted inside the cell output.
  late final web.HTMLDivElement root;

  web.HTMLDivElement? _titleEl;
  late final GraphWidget _widget;

  /// Current rendered height of the embedded graph widget in CSS pixels.
  double get height => _widget.height;

  void _syncTitle(String? title) {
    if (title != null && title.isNotEmpty) {
      final el = _titleEl;
      if (el != null) {
        el.textContent = title;
      } else {
        final created = createDiv(className: 'nb-plot-title', text: title);
        _titleEl = created;
        if (root.firstChild != null) {
          root.insertBefore(created, root.firstChild);
        } else {
          root.append(created);
        }
      }
    } else if (_titleEl != null) {
      _titleEl!.remove();
      _titleEl = null;
    }
  }

  /// Updates the mounted graph widget in-place when [nextPlot] shares the same
  /// dimension (2D or 3D), returning `false` if a full rebuild is needed.
  bool update(PlotValue nextPlot) {
    if (nextPlot.is3d != plot.is3d) {
      return false;
    }
    if (nextPlot == plot) return true;
    final prevPlot = plot;
    final prevHeight = plot.height;
    plot = nextPlot;
    if (nextPlot.title != prevPlot.title) {
      _syncTitle(nextPlot.title);
    }
    if (nextPlot.height != prevHeight && nextPlot.height != null) {
      _widget.setHeight(nextPlot.height!.clamp(minHeight, maxHeight));
    }
    final scene3d = buildPlotScene3D(nextPlot);
    if (scene3d != null) {
      _widget.setScene3D(scene3d, preserveView: true);
    } else {
      final scene2d = buildPlotScene2D(nextPlot);
      final sameDomain =
          nextPlot.minX == prevPlot.minX &&
          nextPlot.maxX == prevPlot.maxX &&
          nextPlot.minY == prevPlot.minY &&
          nextPlot.maxY == prevPlot.maxY &&
          nextPlot.autoX == prevPlot.autoX &&
          nextPlot.autoY == prevPlot.autoY &&
          nextPlot.logX == prevPlot.logX &&
          nextPlot.logY == prevPlot.logY;
      _widget.setScene2D(
        scene2d,
        preserveView: sameDomain && _widget.isViewModified,
      );
    }
    return true;
  }

  /// Notifies the underlying graph widget of a container resize and re-renders.
  void resize() => _widget.resize();

  /// Disposes the underlying graph widget.
  void dispose() => _widget.dispose();

  web.HTMLDivElement _buildResizeHandle(double defaultHeight) {
    final handle = createDiv(className: 'nb-plot-resize-handle')
      ..title = 'Drag to resize plot height (double-click to reset)';
    handle.append(createSpan(className: 'nb-plot-resize-pill'));

    var dragging = false;
    var startY = 0.0;
    var startH = _widget.height;

    handle.onpointerdown = ((web.PointerEvent e) {
      e.preventDefault();
      dragging = true;
      startY = e.clientYDouble;
      startH = _widget.height;
      handle.setPointerCapture(e.pointerId);
      handle.classList.add('dragging');
      web.document.body?.classList.add('nb-resizing-plot');
    }).toJS;

    handle.onpointermove = ((web.PointerEvent e) {
      if (!dragging) return;
      final dy = e.clientYDouble - startY;
      final nextH = (startH + dy).clamp(minHeight, maxHeight);
      _widget.setHeight(nextH);
    }).toJS;

    void endDrag(web.PointerEvent e) {
      if (!dragging) return;
      dragging = false;
      handle.classList.remove('dragging');
      web.document.body?.classList.remove('nb-resizing-plot');
      if (handle.hasPointerCapture(e.pointerId)) {
        handle.releasePointerCapture(e.pointerId);
      }
      onHeightChanged?.call(_widget.height);
    }

    handle.onpointerup = endDrag.toJS;
    handle.onpointercancel = endDrag.toJS;
    handle.ondblclick = ((web.MouseEvent _) {
      _widget.setHeight(defaultHeight);
      onHeightChanged?.call(defaultHeight);
    }).toJS;

    return handle;
  }
}
