import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../webgl_utils.dart';
import '../model/axis.dart';
import '../model/dataset.dart';
import '../model/dataset_2d.dart';
import '../model/style.dart';
import '../sampling/sampler_2d.dart';
import 'renderer_base.dart';

/// Interactive 2D graph renderer using a WebGL2 raster underlay and Canvas2D HUD.
final class Renderer2D extends GraphRenderer {
  /// Creates a 2D renderer mounted inside the container element.
  new(super.container, {super.theme = GraphTheme.dark, this.onProbeChanged}) {
    _staticHudCanvas = web.HTMLCanvasElement();
    _staticHud =
        _staticHudCanvas.getContext('2d') as web.CanvasRenderingContext2D?;
    _initGl();
    _attachEvents();
    resize();
  }

  /// Callback invoked when the pointer probe moves or leaves the plot area.
  final void Function(Probe2D? probe)? onProbeChanged;

  late final web.HTMLCanvasElement _staticHudCanvas;
  web.CanvasRenderingContext2D? _staticHud;
  bool _staticHudDirty = true;

  Timer? _refineTimer;
  int _refineGeneration = 0;

  Scene2D _scene = const Scene2D(datasets: <Dataset2D>[]);
  Bounds2D _viewBounds = const Bounds2D(xMin: -5, xMax: 5, yMin: -5, yMax: 5);
  Bounds2D _defaultBounds = const Bounds2D(
    xMin: -5,
    xMax: 5,
    yMin: -5,
    yMax: 5,
  );
  bool _userModifiedView = false;

  /// Whether the user has manually panned or zoomed away from default bounds.
  bool get isViewModified => _userModifiedView;
  Probe2D? _probe;

  bool _dragging = false;
  double _dragStartX = 0.0;
  double _dragStartY = 0.0;
  Bounds2D? _dragStartBounds;

  web.WebGLProgram? _texProgram;
  web.WebGLBuffer? _quadBuffer;
  final Map<String, web.WebGLTexture> _textures = <String, web.WebGLTexture>{};

  /// Currently active scene (reflecting any viewport resampling).
  Scene2D get scene => _scene;

  bool get _hasResamplableField =>
      _scene.datasets.any((d) => d is Field2DDataset && d.resampler != null);

  bool get _hasResamplableRaster => _scene.datasets.any(
    (d) => d is Field2DDataset && d.showRaster && d.resampler != null,
  );

  @override
  void onStyleOrVisibilityChanged() {
    _staticHudDirty = true;
  }

  /// Updates the active 2D scene and resets viewport bounds.
  void setScene(Scene2D scene, {bool preserveView = false}) {
    _cancelRefinement();
    _scene = scene;
    _staticHudDirty = true;
    final computed =
        scene.computeBounds() ??
        const Bounds2D(xMin: -5, xMax: 5, yMin: -5, yMax: 5);
    _defaultBounds = _padBounds(computed);
    if (!preserveView) {
      _userModifiedView = false;
      _viewBounds = _applyEqualAspect(_defaultBounds);
    }
    if (width > 1 && height > 1) {
      if (_hasResamplableRaster) {
        _scheduleProgressiveRefinement();
        return;
      }
      if (_hasResamplableField ||
          _viewBounds.xMin < computed.xMin ||
          _viewBounds.xMax > computed.xMax ||
          preserveView) {
        _resampleForViewport(resampleFields: _hasResamplableField);
      }
    }
    _syncTextures();
    render();
  }

  /// Resets pan/zoom back to the scene's initial bounds.
  @override
  void resetView() {
    _cancelRefinement();
    _userModifiedView = false;
    _viewBounds = _applyEqualAspect(_defaultBounds);
    _staticHudDirty = true;
    if (_hasResamplableRaster) {
      _scheduleProgressiveRefinement();
      return;
    }
    _resampleForViewport(resampleFields: _hasResamplableField);
    render();
  }

  /// Zooms the current viewport around its center by [factor] (`< 1` zooms in).
  @override
  void zoomBy(double factor) {
    _cancelRefinement();
    _zoomAround(factor, 0.5, 0.5);
  }

  /// Synchronizes canvas pixel dimensions to the container's CSS layout box.
  @override
  void resize() {
    final sizeChanged = syncCanvasSize();
    if (_staticHudCanvas.width != hudCanvas.width ||
        _staticHudCanvas.height != hudCanvas.height) {
      _staticHudCanvas.width = hudCanvas.width;
      _staticHudCanvas.height = hudCanvas.height;
      _staticHudDirty = true;
    }
    if (sizeChanged) {
      _staticHudDirty = true;
      if (width > 1 && height > 1 && _hasResamplableField) {
        if (_scene.equalAspect) {
          _viewBounds = _applyEqualAspect(_defaultBounds);
        }
        if (_hasResamplableRaster) {
          _scheduleProgressiveRefinement();
          return;
        }
        _resampleForViewport(resampleFields: true);
      }
    }
    render();
  }

  /// Renders the 2D scene. When [probeOnly] is `true` and the static HUD cache
  /// is clean, skips WebGL and curve/grid redraws and only blits the cached
  /// HUD plus hover crosshair.
  @override
  void render({bool probeOnly = false}) {
    final plot = _plotRect();
    if (!probeOnly || _staticHudDirty) {
      _renderGl(plot);
      _renderStaticHud(plot);
      _staticHudDirty = false;
    }
    _compositeHudAndCrosshair(plot);
  }

  /// Releases DOM listeners, timers, and WebGL resources.
  @override
  void dispose() {
    _cancelRefinement();

    final glCtx = gl;
    if (glCtx != null) {
      for (final tex in _textures.values) {
        glCtx.deleteTexture(tex);
      }
      _textures.clear();
      if (_quadBuffer != null) glCtx.deleteBuffer(_quadBuffer);
      if (_texProgram != null) glCtx.deleteProgram(_texProgram);
    }
    super.dispose();
  }

  void _zoomAround(double factor, double fx, double fy) {
    final (uMin, uMax) = _axisRange(
      _viewBounds.xMin,
      _viewBounds.xMax,
      _scene.xAxis.scale,
    );
    final (vMin, vMax) = _axisRange(
      _viewBounds.yMin,
      _viewBounds.yMax,
      _scene.yAxis.scale,
    );
    final anchorU = uMin + fx * (uMax - uMin);
    final anchorV = vMax - fy * (vMax - vMin);
    final newUSpan = (uMax - uMin) * factor;
    final newVSpan = (vMax - vMin) * factor;

    var y2Min = _viewBounds.y2Min;
    var y2Max = _viewBounds.y2Max;
    if (y2Min != null && y2Max != null) {
      final y2Scale = _scene.y2Axis?.scale ?? AxisScale.linear;
      final (v2Min, v2Max) = _axisRange(y2Min, y2Max, y2Scale);
      final anchorV2 = v2Max - fy * (v2Max - v2Min);
      final newV2Span = (v2Max - v2Min) * factor;
      y2Min = _fromAxis(anchorV2 - (1.0 - fy) * newV2Span, y2Scale);
      y2Max = _fromAxis(anchorV2 + fy * newV2Span, y2Scale);
    }

    _userModifiedView = true;
    _viewBounds = Bounds2D(
      xMin: _fromAxis(anchorU - fx * newUSpan, _scene.xAxis.scale),
      xMax: _fromAxis(anchorU + (1.0 - fx) * newUSpan, _scene.xAxis.scale),
      yMin: _fromAxis(anchorV - (1.0 - fy) * newVSpan, _scene.yAxis.scale),
      yMax: _fromAxis(anchorV + fy * newVSpan, _scene.yAxis.scale),
      y2Min: y2Min,
      y2Max: y2Max,
    );
    _staticHudDirty = true;
    if (_hasResamplableRaster) {
      _scheduleProgressiveRefinement();
      return;
    }
    _resampleForViewport(resampleFields: _hasResamplableField);
    render();
  }

  void _cancelRefinement() {
    _refineTimer?.cancel();
    _refineTimer = null;
    _refineGeneration++;
  }

  /// Renders a fast 1/4-resolution raster preview immediately, then refines
  /// progressively to 1/2 and full canvas resolution while idle.
  void _scheduleProgressiveRefinement() {
    _cancelRefinement();
    final gen = _refineGeneration;
    _resampleForViewport(resampleFields: true, fieldScale: 0.25);
    _staticHudDirty = true;
    render();

    _refineTimer = Timer(const Duration(milliseconds: 50), () {
      if (_refineGeneration != gen || _dragging) return;
      _resampleForViewport(resampleFields: true, fieldScale: 0.5);
      _staticHudDirty = true;
      render();

      _refineTimer = Timer(const Duration(milliseconds: 110), () {
        if (_refineGeneration != gen || _dragging) return;
        _resampleForViewport(resampleFields: true, fieldScale: 1.0);
        _staticHudDirty = true;
        render();
      });
    });
  }

  void _resampleForViewport({
    bool resampleFields = true,
    double fieldScale = 1.0,
  }) {
    if (_scene.datasets.isEmpty || !_viewBounds.isValid) return;
    var changed = false;
    var texturesDirty = false;
    final updated = <Dataset2D>[];
    final plot = _plotRect();
    final targetCols = (plot.width * dpr * fieldScale).round().clamp(48, 1280);
    final targetRows = (plot.height * dpr * fieldScale).round().clamp(48, 960);

    for (final ds in _scene.datasets) {
      if (ds is Function2DDataset && ds.evaluator != null) {
        final resampled = sampleFunction2D(
          id: ds.id,
          label: ds.label,
          fn: ds.evaluator!,
          xMin: _viewBounds.xMin,
          xMax: _viewBounds.xMax,
          color: ds.color,
          width: ds.width,
          opacity: ds.opacity,
          visible: ds.visible,
          dashed: ds.dashed,
          mode: ds.mode,
          yAxis: ds.yAxis,
          fill: ds.fill,
          stroke: ds.stroke,
        );
        updated.add(resampled);
        changed = true;
      } else if (resampleFields &&
          ds is Field2DDataset &&
          ds.resampler != null) {
        final resampled = ds.resampler!(
          _viewBounds,
          cols: targetCols,
          rows: targetRows,
        );
        updated.add(resampled);
        changed = true;
        if (resampled.showRaster) texturesDirty = true;
      } else {
        updated.add(ds);
      }
    }

    if (changed) {
      _scene = Scene2D(
        datasets: updated,
        xAxis: _scene.xAxis,
        yAxis: _scene.yAxis,
        y2Axis: _scene.y2Axis,
        initialBounds: _scene.initialBounds,
        equalAspect: _scene.equalAspect,
        showGrid: _scene.showGrid,
        references: _scene.references,
        bands: _scene.bands,
      );
      if (texturesDirty) _syncTextures();
      _staticHudDirty = true;
    }
  }

  bool _isVisible(Dataset2D ds) => isDatasetVisible(ds.id, ds.visible);

  _PlotRect _plotRect() {
    final hasY2 =
        _scene.y2Axis != null ||
        _scene.datasets.any((d) => _isVisible(d) && d.yAxis == YAxisSide.right);
    const left = 54.0;
    final right = hasY2 ? 54.0 : 18.0;
    const top = 16.0;
    final bottom = _scene.xAxis.label.isNotEmpty ? 42.0 : 30.0;
    final w = math.max(10.0, width - left - right);
    final h = math.max(10.0, height - top - bottom);
    return _PlotRect(left: left, top: top, width: w, height: h);
  }

  void _initGl() {
    final gl = this.gl;
    if (gl == null) return;
    const vertSrc = '''#version 300 es
in vec2 aPos;
in vec2 aUv;
out vec2 vUv;
void main() {
  vUv = aUv;
  gl_Position = vec4(aPos, 0.0, 1.0);
}''';
    const fragSrc = '''#version 300 es
precision mediump float;
uniform sampler2D uTex;
uniform float uAlpha;
in vec2 vUv;
out vec4 outColor;
void main() {
  vec4 tex = texture(uTex, vUv);
  outColor = vec4(tex.rgb, tex.a * uAlpha);
}''';
    _texProgram = compileProgram(gl, vertSrc, fragSrc);
    _quadBuffer = gl.createBuffer();
  }

  void _syncTextures() {
    final gl = this.gl;
    if (gl == null) return;
    final activeIds = <String>{};
    for (final ds in _scene.datasets) {
      if (ds is Field2DDataset && ds.showRaster && ds.rgbaPixels != null) {
        activeIds.add(ds.id);
        final pixels = ds.rgbaPixels!;
        final tex = _textures[ds.id] ?? gl.createTexture();
        if (tex == null) continue;
        gl.bindTexture(web.WebGLRenderingContext.TEXTURE_2D, tex);
        gl.texParameteri(
          web.WebGLRenderingContext.TEXTURE_2D,
          web.WebGLRenderingContext.TEXTURE_MIN_FILTER,
          web.WebGLRenderingContext.LINEAR,
        );
        gl.texParameteri(
          web.WebGLRenderingContext.TEXTURE_2D,
          web.WebGLRenderingContext.TEXTURE_MAG_FILTER,
          web.WebGLRenderingContext.LINEAR,
        );
        gl.texParameteri(
          web.WebGLRenderingContext.TEXTURE_2D,
          web.WebGLRenderingContext.TEXTURE_WRAP_S,
          web.WebGLRenderingContext.CLAMP_TO_EDGE,
        );
        gl.texParameteri(
          web.WebGLRenderingContext.TEXTURE_2D,
          web.WebGLRenderingContext.TEXTURE_WRAP_T,
          web.WebGLRenderingContext.CLAMP_TO_EDGE,
        );
        gl.texImage2D(
          web.WebGLRenderingContext.TEXTURE_2D,
          0,
          web.WebGLRenderingContext.RGBA,
          ds.cols.toJS,
          ds.rows.toJS,
          0.toJS,
          web.WebGLRenderingContext.RGBA,
          web.WebGLRenderingContext.UNSIGNED_BYTE,
          pixels.toJS,
        );
        _textures[ds.id] = tex;
      }
    }
    final stale = _textures.keys.where((k) => !activeIds.contains(k)).toList();
    for (final k in stale) {
      final tex = _textures.remove(k);
      if (tex != null) gl.deleteTexture(tex);
    }
  }

  void _renderGl(_PlotRect plot) {
    final gl = this.gl;
    final prog = _texProgram;
    final buf = _quadBuffer;
    if (gl == null || prog == null || buf == null) return;

    gl.viewport(0, 0, glCanvas.width, glCanvas.height);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(web.WebGLRenderingContext.COLOR_BUFFER_BIT);

    gl.enable(web.WebGLRenderingContext.SCISSOR_TEST);
    final sx = (plot.left * dpr).round();
    final sy = ((height - plot.top - plot.height) * dpr).round();
    final sw = (plot.width * dpr).round();
    final sh = (plot.height * dpr).round();
    gl.scissor(sx, sy, math.max(1, sw), math.max(1, sh));

    gl.enable(web.WebGLRenderingContext.BLEND);
    gl.blendFuncSeparate(
      web.WebGLRenderingContext.SRC_ALPHA,
      web.WebGLRenderingContext.ONE_MINUS_SRC_ALPHA,
      web.WebGLRenderingContext.ONE,
      web.WebGLRenderingContext.ONE_MINUS_SRC_ALPHA,
    );
    gl.useProgram(prog);

    final aPos = gl.getAttribLocation(prog, 'aPos');
    final aUv = gl.getAttribLocation(prog, 'aUv');
    final uTex = gl.getUniformLocation(prog, 'uTex');
    final uAlpha = gl.getUniformLocation(prog, 'uAlpha');

    for (final ds in _scene.datasets) {
      if (!_isVisible(ds) || ds is! Field2DDataset || !ds.showRaster) continue;
      final tex = _textures[ds.id];
      if (tex == null) continue;

      final x0 = _dataToNdcX(ds.domain.xMin, plot);
      final x1 = _dataToNdcX(ds.domain.xMax, plot);
      final y0 = _dataToNdcY(ds.domain.yMin, plot, ds.yAxis);
      final y1 = _dataToNdcY(ds.domain.yMax, plot, ds.yAxis);

      final verts = Float32List.fromList(<double>[
        x0,
        y0,
        0.0,
        0.0,
        x1,
        y0,
        1.0,
        0.0,
        x0,
        y1,
        0.0,
        1.0,
        x1,
        y1,
        1.0,
        1.0,
      ]);

      gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, buf);
      gl.bufferData(
        web.WebGLRenderingContext.ARRAY_BUFFER,
        verts.toJS,
        web.WebGLRenderingContext.DYNAMIC_DRAW,
      );
      if (aPos >= 0) {
        gl.enableVertexAttribArray(aPos);
        gl.vertexAttribPointer(
          aPos,
          2,
          web.WebGLRenderingContext.FLOAT,
          false,
          16,
          0,
        );
      }
      if (aUv >= 0) {
        gl.enableVertexAttribArray(aUv);
        gl.vertexAttribPointer(
          aUv,
          2,
          web.WebGLRenderingContext.FLOAT,
          false,
          16,
          8,
        );
      }
      gl.activeTexture(web.WebGLRenderingContext.TEXTURE0);
      gl.bindTexture(web.WebGLRenderingContext.TEXTURE_2D, tex);
      gl.uniform1i(uTex, 0);
      gl.uniform1f(uAlpha, ds.opacity.clamp(0.0, 1.0));
      gl.drawArrays(web.WebGLRenderingContext.TRIANGLE_STRIP, 0, 4);
    }

    gl.disable(web.WebGLRenderingContext.SCISSOR_TEST);
  }

  void _renderStaticHud(_PlotRect plot) {
    final ctx = _staticHud;
    if (ctx == null) return;

    beginHudFrame(ctx, _staticHudCanvas);

    // Clip plot area for curves, fields, and references, expanding vertically
    // by half the maximum stroke width so lines at yMin/yMax are not clipped.
    var maxLineWidth = 2.0;
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds)) continue;
      final w = switch (ds) {
        Function2DDataset() => ds.width,
        Parametric2DDataset() => ds.width,
        Shape2DDataset() => ds.width,
        Points2DDataset() => ds.radius,
        Field2DDataset() => 1.5,
      };
      if (w > maxLineWidth) maxLineWidth = w;
    }
    final clipPadY = maxLineWidth * 0.5 + 0.5;
    ctx.save();
    ctx.beginPath();
    ctx.rect(
      plot.left,
      plot.top - clipPadY,
      plot.width,
      plot.height + clipPadY * 2.0,
    );
    ctx.clip();

    // Draw grid and zero axes.
    final xTicks = computeNiceTicks(
      _viewBounds.xMin,
      _viewBounds.xMax,
      6,
      isInteger: _scene.xAxis.isInteger,
      scale: _scene.xAxis.scale,
    );
    final yTicks = computeNiceTicks(
      _viewBounds.yMin,
      _viewBounds.yMax,
      5,
      isInteger: _scene.yAxis.isInteger,
      scale: _scene.yAxis.scale,
    );

    if (_scene.showGrid) {
      ctx.strokeStyle = theme.gridColor.toJS;
      ctx.lineWidth = 1.0;
      ctx.beginPath();
      for (final x in xTicks) {
        final px = _dataToPxX(x, plot);
        if (!px.isFinite) continue;
        ctx.moveTo(px, plot.top);
        ctx.lineTo(px, plot.top + plot.height);
      }
      for (final y in yTicks) {
        final py = _dataToPxY(y, plot, YAxisSide.left);
        if (!py.isFinite) continue;
        ctx.moveTo(plot.left, py);
        ctx.lineTo(plot.left + plot.width, py);
      }
      ctx.stroke();
    }

    ctx.strokeStyle = theme.axisColor.toJS;
    ctx.lineWidth = 1.25;
    ctx.beginPath();
    if (_scene.xAxis.scale == AxisScale.linear &&
        _viewBounds.xMin < 0 &&
        _viewBounds.xMax > 0) {
      final px = _dataToPxX(0, plot);
      ctx.moveTo(px, plot.top);
      ctx.lineTo(px, plot.top + plot.height);
    }
    if (_scene.yAxis.scale == AxisScale.linear &&
        _viewBounds.yMin < 0 &&
        _viewBounds.yMax > 0) {
      final py = _dataToPxY(0, plot, YAxisSide.left);
      ctx.moveTo(plot.left, py);
      ctx.lineTo(plot.left + plot.width, py);
    }
    ctx.stroke();

    // Draw scene-level shaded reference bands behind datasets.
    for (final band in _scene.bands) {
      _drawReferenceBand(ctx, band, plot);
    }

    // Fallback 2D raster rendering if WebGL2 was unavailable.
    if (gl == null) {
      for (final ds in _scene.datasets) {
        if (_isVisible(ds) && ds is Field2DDataset && ds.showRaster) {
          _drawFallbackRaster(ctx, ds, plot);
        }
      }
    }

    // Draw vector fields, shapes, curves, parametric paths, and point clouds.
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds)) continue;
      switch (ds) {
        case Field2DDataset():
          if (ds.showVectors) _drawVectorField(ctx, ds, plot);
        case Shape2DDataset():
          _drawShapeDataset(ctx, ds, plot);
        case Function2DDataset():
          _drawFunctionDataset(ctx, ds, plot);
        case Parametric2DDataset():
          _drawParametricDataset(ctx, ds, plot);
        case Points2DDataset():
          _drawPointsDataset(ctx, ds, plot);
      }
    }

    // Draw scene-level reference lines independently of dataset visibility.
    final placedVerticalLabels = <({double x, double y, double w})>[];
    for (final ref in _scene.references) {
      _drawReferenceLine(
        ctx,
        ref,
        plot,
        ref.yAxis,
        placedVerticalLabels: placedVerticalLabels,
      );
    }

    ctx.restore(); // end clip

    // Ticks & axis labels.
    ctx.fillStyle = theme.mutedTextColor.toJS;
    ctx.font = '11px system-ui, -apple-system, sans-serif';
    final xTickPrec = _tickPrecision(xTicks);
    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    for (final x in xTicks) {
      final px = _dataToPxX(x, plot);
      if (!px.isFinite) continue;
      final prec = _scene.xAxis.scale == AxisScale.log10
          ? _logTickPrecision(x)
          : xTickPrec;
      ctx.fillText(
        formatGraphNumber(x, precision: prec),
        px,
        plot.top + plot.height + 5,
      );
    }

    final yTickPrec = _tickPrecision(yTicks);
    ctx.textAlign = 'right';
    ctx.textBaseline = 'middle';
    for (final y in yTicks) {
      final py = _dataToPxY(y, plot, YAxisSide.left);
      if (!py.isFinite) continue;
      final prec = _scene.yAxis.scale == AxisScale.log10
          ? _logTickPrecision(y)
          : yTickPrec;
      ctx.fillText(formatGraphNumber(y, precision: prec), plot.left - 6, py);
    }

    if (_viewBounds.y2Min != null && _viewBounds.y2Max != null) {
      final y2Scale = _scene.y2Axis?.scale ?? AxisScale.linear;
      final y2Ticks = computeNiceTicks(
        _viewBounds.y2Min!,
        _viewBounds.y2Max!,
        5,
        isInteger: _scene.y2Axis?.isInteger ?? false,
        scale: y2Scale,
      );
      final y2TickPrec = _tickPrecision(y2Ticks);
      ctx.textAlign = 'left';
      for (final y2 in y2Ticks) {
        final py = _dataToPxY(y2, plot, YAxisSide.right);
        if (!py.isFinite) continue;
        final prec = y2Scale == AxisScale.log10
            ? _logTickPrecision(y2)
            : y2TickPrec;
        ctx.fillText(
          formatGraphNumber(y2, precision: prec),
          plot.left + plot.width + 6,
          py,
        );
      }
    }

    if (_scene.xAxis.label.isNotEmpty) {
      ctx.fillStyle = theme.textColor.toJS;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'bottom';
      ctx.fillText(
        _scene.xAxis.label,
        plot.left + plot.width * 0.5,
        height - 4,
      );
    }

    if (_scene.yAxis.label.isNotEmpty) {
      ctx.save();
      ctx.fillStyle = theme.textColor.toJS;
      ctx.translate(14, plot.top + plot.height * 0.5);
      ctx.rotate(-math.pi * 0.5);
      ctx.textAlign = 'center';
      ctx.textBaseline = 'top';
      ctx.fillText(_scene.yAxis.label, 0, 0);
      ctx.restore();
    }

    if (_scene.y2Axis != null && _scene.y2Axis!.label.isNotEmpty) {
      ctx.save();
      ctx.fillStyle = theme.textColor.toJS;
      ctx.translate(width - 14, plot.top + plot.height * 0.5);
      ctx.rotate(math.pi * 0.5);
      ctx.textAlign = 'center';
      ctx.textBaseline = 'top';
      ctx.fillText(_scene.y2Axis!.label, 0, 0);
      ctx.restore();
    }

    ctx.restore();
  }

  void _compositeHudAndCrosshair(_PlotRect plot) {
    final ctx = hud;
    if (ctx == null) return;

    ctx.save();
    ctx.setTransform(1.0.toJS, 0, 0, 1.0, 0, 0);
    ctx.clearRect(
      0,
      0,
      hudCanvas.width.toDouble(),
      hudCanvas.height.toDouble(),
    );
    ctx.drawImage(_staticHudCanvas, 0, 0);

    final probe = _probe;
    if (probe != null) {
      ctx.scale(dpr, dpr);
      ctx.beginPath();
      ctx.rect(plot.left, plot.top, plot.width, plot.height);
      ctx.clip();
      final px = _dataToPxX(probe.x, plot);
      final py = _dataToPxY(probe.y, plot, YAxisSide.left);
      ctx.strokeStyle = theme.mutedTextColor.toJS;
      ctx.lineWidth = 1.0;
      ctx.setLineDash([4.0.toJS, 4.0.toJS].toJS);
      ctx.beginPath();
      ctx.moveTo(px, plot.top);
      ctx.lineTo(px, plot.top + plot.height);
      ctx.moveTo(plot.left, py);
      ctx.lineTo(plot.left + plot.width, py);
      ctx.stroke();
    }
    ctx.restore();
  }

  void _drawFallbackRaster(
    web.CanvasRenderingContext2D ctx,
    Field2DDataset ds,
    _PlotRect plot,
  ) {
    final pixels = ds.rgbaPixels;
    if (pixels == null) return;
    final cellW =
        (ds.domain.xSpan / ds.cols) * (plot.width / _viewBounds.xSpan);
    final cellH =
        (ds.domain.ySpan / ds.rows) * (plot.height / _viewBounds.ySpan);
    for (var row = 0; row < ds.rows; row++) {
      final y = ds.domain.yMin + (row / ds.rows) * ds.domain.ySpan;
      final py = _dataToPxY(y, plot, ds.yAxis);
      for (var col = 0; col < ds.cols; col++) {
        final x = ds.domain.xMin + (col / ds.cols) * ds.domain.xSpan;
        final px = _dataToPxX(x, plot);
        final base = (row * ds.cols + col) * 4;
        final a = (pixels[base + 3] / 255.0) * ds.opacity.clamp(0.0, 1.0);
        if (a <= 0) continue;
        ctx.fillStyle =
            'rgba(${pixels[base]}, ${pixels[base + 1]}, ${pixels[base + 2]}, $a)'
                .toJS;
        ctx.fillRect(px, py - cellH, cellW + 0.5, cellH + 0.5);
      }
    }
  }

  void _drawVectorField(
    web.CanvasRenderingContext2D ctx,
    Field2DDataset ds,
    _PlotRect plot,
  ) {
    if (ds.samples.isEmpty) return;
    var maxMag = 0.0;
    for (final s in ds.samples) {
      if (s.scalar.isFinite && s.scalar > maxMag) maxMag = s.scalar;
    }
    if (maxMag <= 0) maxMag = 1.0;

    final cellPx = math.min(
      plot.width / math.max(2, ds.cols),
      plot.height / math.max(2, ds.rows),
    );
    final maxArrowLen = math.max(8.0, cellPx * 0.78) * ds.scale.clamp(0.1, 5.0);
    final scaleX = plot.width / _viewBounds.xSpan;
    final scaleY = plot.height / _viewBounds.ySpan;

    ctx.save();
    ctx.globalAlpha = ds.opacity.clamp(0.0, 1.0);
    ctx.lineWidth = 1.4;
    for (final s in ds.samples) {
      if (!s.u.isFinite ||
          !s.v.isFinite ||
          !s.scalar.isFinite ||
          s.scalar == 0) {
        continue;
      }
      final t = (s.scalar / maxMag).clamp(0.0, 1.0);
      final color = ds.color ?? ds.colormap.sampleCss(t);
      final px = _dataToPxX(s.x, plot);
      final py = _dataToPxY(s.y, plot, ds.yAxis);
      final len = maxArrowLen * (0.25 + 0.75 * t);
      final angle = math.atan2(-s.v * scaleY, s.u * scaleX);
      final dx = math.cos(angle) * len;
      final dy = math.sin(angle) * len;
      final sx = px - 0.5 * dx;
      final sy = py - 0.5 * dy;
      final tx = px + 0.5 * dx;
      final ty = py + 0.5 * dy;

      ctx.strokeStyle = color.toJS;
      ctx.fillStyle = color.toJS;
      ctx.beginPath();
      ctx.moveTo(sx, sy);
      ctx.lineTo(tx, ty);
      ctx.stroke();

      const head = 4.5;
      ctx.beginPath();
      ctx.moveTo(tx, ty);
      ctx.lineTo(
        tx - head * math.cos(angle - 0.5),
        ty - head * math.sin(angle - 0.5),
      );
      ctx.lineTo(
        tx - head * math.cos(angle + 0.5),
        ty - head * math.sin(angle + 0.5),
      );
      ctx.closePath();
      ctx.fill();
    }
    ctx.restore();
  }

  void _drawFunctionDataset(
    web.CanvasRenderingContext2D ctx,
    Function2DDataset ds,
    _PlotRect plot,
  ) {
    final n = math.min(ds.xs.length, ds.ys.length);
    if (n == 0) return;

    if (ds.fill != null && ds.mode == CurveRenderMode.continuous) {
      final fill = ds.fill!;
      final rawBasePy = _dataToPxY(fill.baseline, plot, ds.yAxis);
      final basePy = rawBasePy.isFinite ? rawBasePy : plot.top + plot.height;
      ctx.save();
      ctx.globalAlpha = fill.opacity;
      ctx.fillStyle = fill.color.toJS;
      var inSeg = false;
      var firstPx = 0.0;
      var lastPx = 0.0;
      for (var i = 0; i < n; i++) {
        final x = ds.xs[i];
        final y = ds.ys[i];
        final px = x.isFinite ? _dataToPxX(x, plot) : double.nan;
        final py = y.isFinite ? _dataToPxY(y, plot, ds.yAxis) : double.nan;
        if (!px.isFinite || !py.isFinite) {
          if (inSeg) {
            ctx.lineTo(lastPx, basePy);
            ctx.lineTo(firstPx, basePy);
            ctx.closePath();
            ctx.fill();
            inSeg = false;
          }
          continue;
        }
        if (!inSeg) {
          ctx.beginPath();
          ctx.moveTo(px, py);
          firstPx = px;
          inSeg = true;
        } else {
          ctx.lineTo(px, py);
        }
        lastPx = px;
      }
      if (inSeg) {
        ctx.lineTo(lastPx, basePy);
        ctx.lineTo(firstPx, basePy);
        ctx.closePath();
        ctx.fill();
      }
      ctx.restore();
    }

    ctx.save();
    ctx.globalAlpha = ds.opacity.clamp(0.0, 1.0);
    ctx.strokeStyle = ds.color.toJS;
    ctx.fillStyle = ds.color.toJS;
    ctx.lineWidth = ds.width;
    if (ds.dashed) {
      ctx.setLineDash([6.0.toJS, 4.0.toJS].toJS);
    }

    switch (ds.mode) {
      case CurveRenderMode.continuous:
        var drawing = false;
        ctx.beginPath();
        for (var i = 0; i < n; i++) {
          final x = ds.xs[i];
          final y = ds.ys[i];
          final px = _dataToPxX(x, plot);
          final py = _dataToPxY(y, plot, ds.yAxis);
          if (!px.isFinite || !py.isFinite) {
            drawing = false;
            continue;
          }
          if (!drawing) {
            ctx.moveTo(px, py);
            drawing = true;
          } else {
            ctx.lineTo(px, py);
          }
        }
        ctx.stroke();
      case CurveRenderMode.step:
        ctx.beginPath();
        var started = false;
        var prevPy = 0.0;
        for (var i = 0; i < n; i++) {
          final x = ds.xs[i];
          final y = ds.ys[i];
          final px = _dataToPxX(x, plot);
          final py = _dataToPxY(y, plot, ds.yAxis);
          if (!px.isFinite || !py.isFinite) {
            started = false;
            continue;
          }
          if (!started) {
            ctx.moveTo(px, py);
            started = true;
          } else {
            ctx.lineTo(px, prevPy);
            ctx.lineTo(px, py);
          }
          prevPy = py;
        }
        ctx.stroke();
      case CurveRenderMode.stem:
        final zeroPy = _dataToPxY(0, plot, ds.yAxis);
        final basePy = zeroPy.isFinite ? zeroPy : plot.top + plot.height;
        for (var i = 0; i < n; i++) {
          final px = _dataToPxX(ds.xs[i], plot);
          final py = _dataToPxY(ds.ys[i], plot, ds.yAxis);
          if (!px.isFinite || !py.isFinite) continue;
          ctx.beginPath();
          ctx.moveTo(px, basePy);
          ctx.lineTo(px, py);
          ctx.stroke();
          ctx.beginPath();
          ctx.arc(px, py, math.max(2.5, ds.width + 1.0), 0, math.pi * 2);
          ctx.fill();
        }
      case CurveRenderMode.histogram:
        final zeroPy = _dataToPxY(0, plot, ds.yAxis);
        final basePy = zeroPy.isFinite ? zeroPy : plot.top + plot.height;
        final barAlpha =
            (ds.fill?.opacity ?? 0.75) * ds.opacity.clamp(0.0, 1.0);
        for (var i = 0; i < n; i++) {
          final px = _dataToPxX(ds.xs[i], plot);
          final py = _dataToPxY(ds.ys[i], plot, ds.yAxis);
          if (!px.isFinite || !py.isFinite) continue;
          final nextPx = i + 1 < n
              ? _dataToPxX(ds.xs[i + 1], plot)
              : px + (i > 0 ? px - _dataToPxX(ds.xs[i - 1], plot) : 10.0);
          final barW = math.max(2.0, (nextPx - px).abs() * 0.85);
          final left = px - barW * 0.5;
          final top = math.min(py, basePy);
          final barH = (basePy - py).abs();
          ctx.globalAlpha = barAlpha;
          ctx.fillRect(left, top, barW, barH);
          if (ds.stroke != null) {
            ctx.globalAlpha = ds.opacity.clamp(0.0, 1.0);
            ctx.strokeStyle = ds.stroke!.toJS;
            ctx.lineWidth = 1.2;
            ctx.strokeRect(left, top, barW, barH);
          }
        }
    }
    ctx.restore();
  }

  void _drawShapeDataset(
    web.CanvasRenderingContext2D ctx,
    Shape2DDataset ds,
    _PlotRect plot,
  ) {
    final n = math.min(ds.xs.length, ds.ys.length);
    if (n < 2) return;
    ctx.save();
    ctx.beginPath();
    var started = false;
    for (var i = 0; i < n; i++) {
      final px = _dataToPxX(ds.xs[i], plot);
      final py = _dataToPxY(ds.ys[i], plot, ds.yAxis);
      if (!px.isFinite || !py.isFinite) continue;
      if (!started) {
        ctx.moveTo(px, py);
        started = true;
      } else {
        ctx.lineTo(px, py);
      }
    }
    if (!started) {
      ctx.restore();
      return;
    }
    ctx.closePath();
    if (ds.fill) {
      ctx.save();
      ctx.globalAlpha = ds.fillOpacity.clamp(0.0, 1.0);
      ctx.fillStyle = ds.color.toJS;
      ctx.fill();
      ctx.restore();
    }
    if (ds.width > 0) {
      ctx.globalAlpha = ds.opacity.clamp(0.0, 1.0);
      ctx.strokeStyle = (ds.stroke ?? ds.color).toJS;
      ctx.lineWidth = ds.width;
      if (ds.dashed) {
        ctx.setLineDash([6.0.toJS, 4.0.toJS].toJS);
      }
      ctx.stroke();
    }
    ctx.restore();
  }

  void _drawPointsDataset(
    web.CanvasRenderingContext2D ctx,
    Points2DDataset ds,
    _PlotRect plot,
  ) {
    final n = math.min(ds.xs.length, ds.ys.length);
    if (n == 0) return;
    final valueRange = finiteValueRange(ds.colorValues);
    for (var i = 0; i < n; i++) {
      final x = ds.xs[i];
      final y = ds.ys[i];
      if (!x.isFinite || !y.isFinite) continue;
      final px = _dataToPxX(x, plot);
      final py = _dataToPxY(y, plot, ds.yAxis);
      if (!px.isFinite || !py.isFinite) continue;
      final r = ds.radiusAt(i);
      final fillColor = ds.colorAt(i, valueRange: valueRange);
      final alpha = ds.opacityAt(i);

      ctx.save();
      ctx.globalAlpha = alpha;
      ctx.fillStyle = fillColor.toJS;
      ctx.strokeStyle = (ds.stroke ?? fillColor).toJS;
      ctx.lineWidth = ds.shape == PointShape.cross
          ? math.max(1.8, r * 0.4)
          : 1.25;

      switch (ds.shape) {
        case PointShape.circle:
          ctx.beginPath();
          ctx.arc(px, py, r, 0, math.pi * 2);
          ctx.fill();
          if (ds.stroke != null) ctx.stroke();
        case PointShape.square:
          ctx.fillRect(px - r, py - r, r * 2, r * 2);
          if (ds.stroke != null) ctx.strokeRect(px - r, py - r, r * 2, r * 2);
        case PointShape.diamond:
          ctx.beginPath();
          ctx.moveTo(px, py - r * 1.2);
          ctx.lineTo(px + r * 1.2, py);
          ctx.lineTo(px, py + r * 1.2);
          ctx.lineTo(px - r * 1.2, py);
          ctx.closePath();
          ctx.fill();
          if (ds.stroke != null) ctx.stroke();
        case PointShape.triangle:
          ctx.beginPath();
          ctx.moveTo(px, py - r * 1.2);
          ctx.lineTo(px + r * 1.15, py + r * 0.9);
          ctx.lineTo(px - r * 1.15, py + r * 0.9);
          ctx.closePath();
          ctx.fill();
          if (ds.stroke != null) ctx.stroke();
        case PointShape.cross:
          ctx.strokeStyle = fillColor.toJS;
          ctx.beginPath();
          ctx.moveTo(px - r, py - r);
          ctx.lineTo(px + r, py + r);
          ctx.moveTo(px + r, py - r);
          ctx.lineTo(px - r, py + r);
          ctx.stroke();
      }
      ctx.restore();

      final label = ds.labels != null && i < ds.labels!.length
          ? ds.labels![i]
          : null;
      if (label != null && label.isNotEmpty) {
        final tx = px + r + 4;
        final ty = py - 2;
        ctx.save();
        ctx.font = '11px system-ui, -apple-system, sans-serif';
        ctx.textAlign = 'left';
        ctx.textBaseline = 'bottom';
        ctx.strokeStyle = theme.background.toJS;
        ctx.lineWidth = 3.0;
        ctx.strokeText(label, tx, ty);
        ctx.fillStyle = theme.textColor.toJS;
        ctx.fillText(label, tx, ty);
        ctx.restore();
      }
    }
  }

  void _drawReferenceBand(
    web.CanvasRenderingContext2D ctx,
    ReferenceBand band,
    _PlotRect plot,
  ) {
    if (!band.min.isFinite || !band.max.isFinite) return;
    ctx.save();
    if (band.isVertical) {
      var p0 = _dataToPxX(band.min, plot);
      var p1 = _dataToPxX(band.max, plot);
      if (!p0.isFinite && !p1.isFinite) {
        ctx.restore();
        return;
      }
      if (!p0.isFinite) p0 = plot.left;
      if (!p1.isFinite) p1 = plot.left;
      final left = math.min(p0, p1);
      final w = (p1 - p0).abs();
      ctx.globalAlpha = band.opacity.clamp(0.0, 1.0);
      ctx.fillStyle = band.color.toJS;
      ctx.fillRect(left, plot.top, w, plot.height);
      if (band.width > 0) {
        ctx.globalAlpha = math.min(1.0, band.opacity + 0.35);
        ctx.strokeStyle = band.color.toJS;
        ctx.lineWidth = band.width;
        if (band.dashed) ctx.setLineDash([5.0.toJS, 4.0.toJS].toJS);
        ctx.beginPath();
        ctx.moveTo(left, plot.top);
        ctx.lineTo(left, plot.top + plot.height);
        ctx.moveTo(left + w, plot.top);
        ctx.lineTo(left + w, plot.top + plot.height);
        ctx.stroke();
      }
      if (band.label != null && band.label!.isNotEmpty) {
        ctx.setLineDash(<JSNumber>[].toJS);
        ctx.globalAlpha = 1.0;
        ctx.font = '600 11px system-ui, -apple-system, sans-serif';
        ctx.fillStyle = band.color.toJS;
        ctx.textAlign = 'center';
        ctx.textBaseline = 'top';
        ctx.fillText(band.label!, left + w * 0.5, plot.top + 6);
      }
    } else {
      var p0 = _dataToPxY(band.min, plot, band.yAxis);
      var p1 = _dataToPxY(band.max, plot, band.yAxis);
      if (!p0.isFinite && !p1.isFinite) {
        ctx.restore();
        return;
      }
      if (!p0.isFinite) p0 = plot.top + plot.height;
      if (!p1.isFinite) p1 = plot.top + plot.height;
      final top = math.min(p0, p1);
      final h = (p1 - p0).abs();
      ctx.globalAlpha = band.opacity.clamp(0.0, 1.0);
      ctx.fillStyle = band.color.toJS;
      ctx.fillRect(plot.left, top, plot.width, h);
      if (band.width > 0) {
        ctx.globalAlpha = math.min(1.0, band.opacity + 0.35);
        ctx.strokeStyle = band.color.toJS;
        ctx.lineWidth = band.width;
        if (band.dashed) ctx.setLineDash([5.0.toJS, 4.0.toJS].toJS);
        ctx.beginPath();
        ctx.moveTo(plot.left, top);
        ctx.lineTo(plot.left + plot.width, top);
        ctx.moveTo(plot.left, top + h);
        ctx.lineTo(plot.left + plot.width, top + h);
        ctx.stroke();
      }
      if (band.label != null && band.label!.isNotEmpty) {
        ctx.setLineDash(<JSNumber>[].toJS);
        ctx.globalAlpha = 1.0;
        ctx.font = '600 11px system-ui, -apple-system, sans-serif';
        ctx.fillStyle = band.color.toJS;
        ctx.textAlign = 'left';
        ctx.textBaseline = 'middle';
        ctx.fillText(band.label!, plot.left + 6, top + h * 0.5);
      }
    }
    ctx.restore();
  }

  void _drawParametricDataset(
    web.CanvasRenderingContext2D ctx,
    Parametric2DDataset ds,
    _PlotRect plot,
  ) {
    final n = math.min(ds.xs.length, ds.ys.length);
    if (n == 0) return;
    ctx.save();
    ctx.globalAlpha = ds.opacity.clamp(0.0, 1.0);
    ctx.strokeStyle = ds.color.toJS;
    ctx.lineWidth = ds.width;
    if (ds.dashed) {
      ctx.setLineDash([6.0.toJS, 4.0.toJS].toJS);
    }
    ctx.beginPath();
    var drawing = false;
    for (var i = 0; i < n; i++) {
      final x = ds.xs[i];
      final y = ds.ys[i];
      if (!x.isFinite || !y.isFinite) {
        drawing = false;
        continue;
      }
      final px = _dataToPxX(x, plot);
      final py = _dataToPxY(y, plot, ds.yAxis);
      if (!px.isFinite || !py.isFinite) {
        drawing = false;
        continue;
      }
      if (!drawing) {
        ctx.moveTo(px, py);
        drawing = true;
      } else {
        ctx.lineTo(px, py);
      }
    }
    ctx.stroke();
    ctx.restore();
  }

  void _drawReferenceLine(
    web.CanvasRenderingContext2D ctx,
    ReferenceLine ref,
    _PlotRect plot,
    YAxisSide yAxis, {
    List<({double x, double y, double w})>? placedVerticalLabels,
  }) {
    if (!ref.value.isFinite) return;
    ctx.save();
    ctx.globalAlpha = ref.opacity.clamp(0.0, 1.0);
    ctx.strokeStyle = ref.color.toJS;
    ctx.lineWidth = ref.width;
    if (ref.dashed) {
      ctx.setLineDash([5.0.toJS, 4.0.toJS].toJS);
    }
    ctx.beginPath();
    if (ref.isVertical) {
      final px = _dataToPxX(ref.value, plot);
      if (!px.isFinite) {
        ctx.restore();
        return;
      }
      ctx.moveTo(px, plot.top);
      ctx.lineTo(px, plot.top + plot.height);
      ctx.stroke();

      final label = ref.label;
      if (label != null &&
          label.isNotEmpty &&
          px >= plot.left - 2 &&
          px <= plot.left + plot.width + 2) {
        ctx.setLineDash(<JSNumber>[].toJS);
        ctx.font = '600 11px system-ui, -apple-system, sans-serif';
        final textW = ctx.measureText(label).width;
        const padX = 5.0;
        const boxH = 16.0;
        final boxW = textW + padX * 2;
        var lx = px + 4;
        if (lx + boxW > plot.left + plot.width - 2) {
          lx = px - boxW - 4;
        }
        var ly = plot.top + 6;
        if (placedVerticalLabels != null) {
          for (final prev in placedVerticalLabels) {
            final overlapX = lx < prev.x + prev.w + 4 && lx + boxW + 4 > prev.x;
            final overlapY = (ly - prev.y).abs() < boxH + 3;
            if (overlapX && overlapY) {
              ly = prev.y + boxH + 4;
            }
          }
          placedVerticalLabels.add((x: lx, y: ly, w: boxW));
        }

        ctx.fillStyle = theme.surface.toJS;
        ctx.globalAlpha = 0.88;
        ctx.beginPath();
        ctx.roundRect(lx, ly, boxW, boxH, 4.0.toJS);
        ctx.fill();

        ctx.globalAlpha = 1.0;
        ctx.fillStyle = ref.color.toJS;
        ctx.textAlign = 'left';
        ctx.textBaseline = 'middle';
        ctx.fillText(label, lx + padX, ly + boxH * 0.5);
      }
    } else {
      final py = _dataToPxY(ref.value, plot, yAxis);
      if (!py.isFinite) {
        ctx.restore();
        return;
      }
      ctx.moveTo(plot.left, py);
      ctx.lineTo(plot.left + plot.width, py);
      ctx.stroke();

      final label = ref.label;
      if (label != null &&
          label.isNotEmpty &&
          py >= plot.top - 2 &&
          py <= plot.top + plot.height + 2) {
        ctx.setLineDash(<JSNumber>[].toJS);
        ctx.font = '600 11px system-ui, -apple-system, sans-serif';
        ctx.fillStyle = ref.color.toJS;
        ctx.textAlign = 'left';
        ctx.textBaseline = 'bottom';
        ctx.fillText(label, plot.left + 6, py - 3);
      }
    }
    ctx.restore();
  }

  double _dataToPxX(double x, _PlotRect plot) {
    final scale = _scene.xAxis.scale;
    final u = _toAxis(x, scale);
    if (!u.isFinite) return double.nan;
    final (uMin, uMax) = _axisRange(_viewBounds.xMin, _viewBounds.xMax, scale);
    return plot.left + ((u - uMin) / (uMax - uMin)) * plot.width;
  }

  double _dataToPxY(double y, _PlotRect plot, YAxisSide side) {
    final scale = side == YAxisSide.right
        ? (_scene.y2Axis?.scale ?? AxisScale.linear)
        : _scene.yAxis.scale;
    final v = _toAxis(y, scale);
    if (!v.isFinite) return double.nan;
    final rawMin = side == YAxisSide.right
        ? (_viewBounds.y2Min ?? _viewBounds.yMin)
        : _viewBounds.yMin;
    final rawMax = side == YAxisSide.right
        ? (_viewBounds.y2Max ?? _viewBounds.yMax)
        : _viewBounds.yMax;
    final (vMin, vMax) = _axisRange(rawMin, rawMax, scale);
    return plot.top + plot.height - ((v - vMin) / (vMax - vMin)) * plot.height;
  }

  double _dataToNdcX(double x, _PlotRect plot) {
    final px = _dataToPxX(x, plot);
    return (px / width) * 2.0 - 1.0;
  }

  double _dataToNdcY(double y, _PlotRect plot, YAxisSide side) {
    final py = _dataToPxY(y, plot, side);
    return 1.0 - (py / height) * 2.0;
  }

  Bounds2D _padBounds(Bounds2D b) {
    if (_scene.initialBounds != null && _scene.initialBounds!.isValid) {
      return b;
    }
    double padMin(double minV, double maxV, AxisScale scale) {
      if (scale == AxisScale.log10) {
        final safeMax = maxV > 0 ? maxV : 10.0;
        final safeMin = minV > 0 ? minV : math.max(1e-6, safeMax * 1e-6);
        return safeMin * 0.9;
      }
      return minV - (maxV - minV) * 0.05;
    }

    double padMax(double minV, double maxV, AxisScale scale) {
      if (scale == AxisScale.log10) {
        final safeMax = maxV > 0 ? maxV : 10.0;
        return safeMax * 1.1;
      }
      return maxV + (maxV - minV) * 0.05;
    }

    final xMin = _scene.xAxis.min ?? padMin(b.xMin, b.xMax, _scene.xAxis.scale);
    final xMax = _scene.xAxis.max ?? padMax(b.xMin, b.xMax, _scene.xAxis.scale);
    final yMin = _scene.yAxis.min ?? padMin(b.yMin, b.yMax, _scene.yAxis.scale);
    final yMax = _scene.yAxis.max ?? padMax(b.yMin, b.yMax, _scene.yAxis.scale);
    var y2Min = b.y2Min;
    var y2Max = b.y2Max;
    if (y2Min != null && y2Max != null) {
      final y2Scale = _scene.y2Axis?.scale ?? AxisScale.linear;
      if (_scene.y2Axis?.min == null) y2Min = padMin(y2Min, y2Max, y2Scale);
      if (_scene.y2Axis?.max == null) y2Max = padMax(b.y2Min!, y2Max, y2Scale);
    }
    return Bounds2D(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
      y2Min: y2Min,
      y2Max: y2Max,
    );
  }

  Bounds2D _applyEqualAspect(Bounds2D b) {
    if (!_scene.equalAspect ||
        _scene.xAxis.scale != AxisScale.linear ||
        _scene.yAxis.scale != AxisScale.linear) {
      return b;
    }
    final plot = _plotRect();
    if (plot.width <= 0 || plot.height <= 0) return b;
    final aspect = plot.width / plot.height;
    final dataAspect = b.xSpan / b.ySpan;
    if (dataAspect < aspect) {
      final targetSpan = b.ySpan * aspect;
      final cx = 0.5 * (b.xMin + b.xMax);
      return b.copyWith(
        xMin: cx - 0.5 * targetSpan,
        xMax: cx + 0.5 * targetSpan,
      );
    } else {
      final targetSpan = b.xSpan / aspect;
      final cy = 0.5 * (b.yMin + b.yMax);
      return b.copyWith(
        yMin: cy - 0.5 * targetSpan,
        yMax: cy + 0.5 * targetSpan,
      );
    }
  }

  void _attachEvents() {
    attachHudInteraction(
      onPointerDown: (web.PointerEvent e) {
        _dragging = true;
        _dragStartX = e.offsetX;
        _dragStartY = e.offsetY;
        _dragStartBounds = _viewBounds;
        hudCanvas.setPointerCapture(e.pointerId);
      },
      onPointerMove: (web.PointerEvent e) {
        final plot = _plotRect();
        if (_dragging && _dragStartBounds != null) {
          final start = _dragStartBounds!;
          final (suMin, suMax) = _axisRange(
            start.xMin,
            start.xMax,
            _scene.xAxis.scale,
          );
          final (svMin, svMax) = _axisRange(
            start.yMin,
            start.yMax,
            _scene.yAxis.scale,
          );
          final du = (e.offsetX - _dragStartX) / plot.width * (suMax - suMin);
          final dv = (e.offsetY - _dragStartY) / plot.height * (svMax - svMin);
          var y2Min = start.y2Min;
          var y2Max = start.y2Max;
          if (y2Min != null && y2Max != null) {
            final y2Scale = _scene.y2Axis?.scale ?? AxisScale.linear;
            final (sv2Min, sv2Max) = _axisRange(y2Min, y2Max, y2Scale);
            final dv2 =
                (e.offsetY - _dragStartY) / plot.height * (sv2Max - sv2Min);
            y2Min = _fromAxis(sv2Min + dv2, y2Scale);
            y2Max = _fromAxis(sv2Max + dv2, y2Scale);
          }
          _cancelRefinement();
          _userModifiedView = true;
          _viewBounds = Bounds2D(
            xMin: _fromAxis(suMin - du, _scene.xAxis.scale),
            xMax: _fromAxis(suMax - du, _scene.xAxis.scale),
            yMin: _fromAxis(svMin + dv, _scene.yAxis.scale),
            yMax: _fromAxis(svMax + dv, _scene.yAxis.scale),
            y2Min: y2Min,
            y2Max: y2Max,
          );
          _resampleForViewport(
            resampleFields: _hasResamplableField,
            fieldScale: 0.22,
          );
          _staticHudDirty = true;
          render();
          return;
        }

        if (e.offsetX < plot.left ||
            e.offsetX > plot.left + plot.width ||
            e.offsetY < plot.top ||
            e.offsetY > plot.top + plot.height) {
          if (_probe != null) {
            _probe = null;
            onProbeChanged?.call(null);
            render(probeOnly: true);
          }
          return;
        }

        final (uMin, uMax) = _axisRange(
          _viewBounds.xMin,
          _viewBounds.xMax,
          _scene.xAxis.scale,
        );
        final (vMin, vMax) = _axisRange(
          _viewBounds.yMin,
          _viewBounds.yMax,
          _scene.yAxis.scale,
        );
        final x = _fromAxis(
          uMin + ((e.offsetX - plot.left) / plot.width) * (uMax - uMin),
          _scene.xAxis.scale,
        );
        final y = _fromAxis(
          vMax - ((e.offsetY - plot.top) / plot.height) * (vMax - vMin),
          _scene.yAxis.scale,
        );
        double? y2;
        if (_viewBounds.y2Min != null && _viewBounds.y2Max != null) {
          final y2Scale = _scene.y2Axis?.scale ?? AxisScale.linear;
          final (v2Min, v2Max) = _axisRange(
            _viewBounds.y2Min!,
            _viewBounds.y2Max!,
            y2Scale,
          );
          y2 = _fromAxis(
            v2Max - ((e.offsetY - plot.top) / plot.height) * (v2Max - v2Min),
            y2Scale,
          );
        }
        _probe = Probe2D(x: x, y: y, y2: y2);
        onProbeChanged?.call(_probe);
        render(probeOnly: true);
      },
      onPointerUp: (web.PointerEvent e) {
        final wasDragging = _dragging;
        _dragging = false;
        _dragStartBounds = null;
        if (hudCanvas.hasPointerCapture(e.pointerId)) {
          hudCanvas.releasePointerCapture(e.pointerId);
        }
        if (wasDragging && _hasResamplableRaster) {
          _scheduleProgressiveRefinement();
        } else if (wasDragging && _hasResamplableField) {
          _resampleForViewport(resampleFields: true);
          render();
        }
      },
      onPointerLeave: (web.Event _) {
        if (!_dragging && _probe != null) {
          _probe = null;
          onProbeChanged?.call(null);
          render(probeOnly: true);
        }
      },
      onWheel: (web.WheelEvent e) {
        e.preventDefault();
        final plot = _plotRect();
        final factor = e.deltaY > 0 ? 1.12 : 1.0 / 1.12;
        final fx = ((e.offsetX - plot.left) / plot.width).clamp(0.0, 1.0);
        final fy = ((e.offsetY - plot.top) / plot.height).clamp(0.0, 1.0);
        _zoomAround(factor, fx, fy);
      },
    );
  }
}

class _PlotRect {
  const new({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;
}

double _toAxis(double value, AxisScale scale) => switch (scale) {
  AxisScale.linear => value,
  AxisScale.log10 => value > 0 ? math.log(value) / math.ln10 : double.nan,
};

double _fromAxis(double axisValue, AxisScale scale) => switch (scale) {
  AxisScale.linear => axisValue,
  AxisScale.log10 => math.pow(10.0, axisValue).toDouble(),
};

(double, double) _axisRange(double minVal, double maxVal, AxisScale scale) {
  if (scale == AxisScale.linear) return (minVal, maxVal);
  final safeMax = maxVal > 0 ? maxVal : 10.0;
  final safeMin = minVal > 0 ? minVal : math.max(1e-6, safeMax * 1e-6);
  final lo = math.log(safeMin) / math.ln10;
  final hi = math.log(safeMax) / math.ln10;
  return hi > lo ? (lo, hi) : (lo - 0.5, lo + 0.5);
}

int _logTickPrecision(double value) {
  if (value <= 0 || !value.isFinite) return 0;
  if (value >= 1.0) return 0;
  return (-(math.log(value) / math.ln10).floor()).clamp(0, 6);
}

int _tickPrecision(List<double> ticks) {
  if (ticks.length < 2) return 0;
  final step = (ticks[1] - ticks[0]).abs();
  if (step <= 0 || !step.isFinite) return 0;
  if (step >= 1.0 && (step - step.roundToDouble()).abs() < 1e-9) return 0;
  return (-(math.log(step) / math.ln10).floor()).clamp(0, 6);
}
