import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../webgl_utils.dart';
import '../model/axis.dart';
import '../model/dataset.dart';
import '../model/dataset_3d.dart';
import '../model/style.dart';
import 'renderer_base.dart';

/// Interactive 3D graph renderer using depth-buffered WebGL2 and a Canvas2D HUD.
final class Renderer3D extends GraphRenderer {
  /// Creates a 3D renderer mounted inside the container element.
  new(super.container, {super.theme = GraphTheme.dark, this.onProbeChanged}) {
    _initGl();
    _attachEvents();
    resize();
  }

  /// Callback invoked when the 3D pointer probe updates or clears.
  final void Function(Probe3D? probe)? onProbeChanged;

  Scene3D _scene = const Scene3D(datasets: <Dataset3D>[]);
  Bounds3D _bounds = const Bounds3D(
    xMin: -1,
    xMax: 1,
    yMin: -1,
    yMax: 1,
    zMin: -1,
    zMax: 1,
  );

  double _yaw = -0.68;
  double _pitch = 0.48;
  double _distance = 3.2;

  bool _dragging = false;
  double _dragStartX = 0.0;
  double _dragStartY = 0.0;
  double _dragStartYaw = 0.0;
  double _dragStartPitch = 0.0;
  Probe3D? _probe;

  web.WebGLProgram? _meshProgram;
  web.WebGLProgram? _lineProgram;
  web.WebGLProgram? _pointProgram;
  final Map<String, _SurfaceMeshBuffers> _surfaceMeshes =
      <String, _SurfaceMeshBuffers>{};
  _TranslucentPool? _translucentPool;
  final Map<String, _LineBuffers> _lineBuffers = <String, _LineBuffers>{};
  final Map<String, _LineBuffers> _wireframeBuffers = <String, _LineBuffers>{};
  final Map<String, _PointBuffers> _pointBuffers = <String, _PointBuffers>{};

  /// Updates the active 3D scene and rebuilds GPU geometry buffers.
  void setScene(Scene3D scene, {bool preserveView = false}) {
    _scene = scene;
    _bounds =
        scene.computeBounds() ??
        const Bounds3D(xMin: -1, xMax: 1, yMin: -1, yMax: 1, zMin: -1, zMax: 1);
    if (!preserveView) {
      _yaw = -0.68;
      _pitch = 0.48;
      _distance = 3.2;
    }
    _rebuildBuffers();
    render();
  }

  /// Resets orbit angles and zoom distance to default.
  @override
  void resetView() {
    _yaw = -0.68;
    _pitch = 0.48;
    _distance = 3.2;
    render();
  }

  /// Zooms the camera distance by [factor] (`< 1` zooms in).
  @override
  void zoomBy(double factor) {
    _distance = (_distance * factor).clamp(1.4, 12.0);
    render();
  }

  /// Synchronizes canvas backing sizes to the container CSS layout box.
  @override
  void resize() {
    syncCanvasSize();
    render();
  }

  /// Renders the 3D WebGL2 scene and Canvas2D axes/labels HUD.
  @override
  void render() {
    final mvp = _computeMvpMatrix();
    _renderGl(mvp);
    _renderHud(mvp);
  }

  /// Releases DOM listeners and WebGL resources.
  @override
  void dispose() {
    _clearGpuBuffers();
    final glCtx = gl;
    if (glCtx != null) {
      if (_meshProgram != null) glCtx.deleteProgram(_meshProgram);
      if (_lineProgram != null) glCtx.deleteProgram(_lineProgram);
      if (_pointProgram != null) glCtx.deleteProgram(_pointProgram);
    }
    super.dispose();
  }

  bool _isVisible(Dataset3D ds) => isDatasetVisible(ds.id, ds.visible);

  void _initGl() {
    final gl = this.gl;
    if (gl == null) return;

    const meshVert = '''#version 300 es
uniform mat4 uMvp;
in vec3 aPos;
in vec3 aNormal;
in vec3 aColor;
in float aAlpha;
out vec3 vNormal;
out vec3 vColor;
out float vAlpha;
void main() {
  vNormal = aNormal;
  vColor = aColor;
  vAlpha = aAlpha;
  gl_Position = uMvp * vec4(aPos, 1.0);
}''';

    const meshFrag = '''#version 300 es
precision mediump float;
uniform float uAlpha;
in vec3 vNormal;
in vec3 vColor;
in float vAlpha;
out vec4 outColor;
void main() {
  vec3 n = normalize(vNormal);
  vec3 lightDir = normalize(vec3(0.45, 0.55, 0.85));
  float diff = abs(dot(n, lightDir));
  float shade = 0.35 + 0.65 * diff;
  outColor = vec4(vColor * shade, uAlpha * vAlpha);
}''';

    const lineVert = '''#version 300 es
uniform mat4 uMvp;
in vec3 aPos;
in vec3 aColor;
out vec3 vColor;
void main() {
  vColor = aColor;
  gl_Position = uMvp * vec4(aPos, 1.0);
}''';

    const lineFrag = '''#version 300 es
precision mediump float;
uniform float uAlpha;
uniform int uUseOverrideColor;
uniform vec3 uOverrideColor;
in vec3 vColor;
out vec4 outColor;
void main() {
  vec3 c = uUseOverrideColor == 1 ? uOverrideColor : vColor;
  outColor = vec4(c, uAlpha);
}''';

    const pointVert = '''#version 300 es
uniform mat4 uMvp;
uniform float uDpr;
in vec3 aPos;
in vec4 aColor;
in float aSize;
out vec4 vColor;
void main() {
  vColor = aColor;
  gl_PointSize = max(1.0, aSize * 2.0 * uDpr);
  gl_Position = uMvp * vec4(aPos, 1.0);
}''';

    const pointFrag = '''#version 300 es
precision mediump float;
uniform int uShape;
uniform int uHasStroke;
uniform vec3 uStrokeColor;
in vec4 vColor;
out vec4 outColor;
void main() {
  vec2 p = gl_PointCoord - vec2(0.5);
  float dist = 0.0;
  bool inside = true;
  bool edge = false;
  if (uShape == 0) {
    dist = length(p);
    inside = dist <= 0.5;
    edge = dist > 0.38;
  } else if (uShape == 1) {
    float m = max(abs(p.x), abs(p.y));
    inside = m <= 0.48;
    edge = m > 0.36;
  } else if (uShape == 2) {
    float d = abs(p.x) + abs(p.y);
    inside = d <= 0.5;
    edge = d > 0.38;
  } else if (uShape == 3) {
    float y = 0.5 - gl_PointCoord.y;
    float halfW = (0.5 - y) * 0.56;
    inside = y >= -0.45 && y <= 0.48 && abs(p.x) <= halfW;
    edge = (y < -0.34 || abs(p.x) > halfW - 0.1);
  } else {
    float d1 = abs(p.x - p.y);
    float d2 = abs(p.x + p.y);
    inside = (d1 <= 0.14 || d2 <= 0.14) && max(abs(p.x), abs(p.y)) <= 0.45;
  }
  if (!inside) discard;
  if (uHasStroke == 1 && edge && uShape != 4) {
    outColor = vec4(uStrokeColor, vColor.a);
  } else {
    outColor = vColor;
  }
}''';

    _meshProgram = compileProgram(gl, meshVert, meshFrag);
    _lineProgram = compileProgram(gl, lineVert, lineFrag);
    _pointProgram = compileProgram(gl, pointVert, pointFrag);
  }

  void _clearGpuBuffers() {
    final gl = this.gl;
    if (gl == null) return;
    for (final m in _surfaceMeshes.values) {
      gl.deleteBuffer(m.vbo);
      gl.deleteBuffer(m.ibo);
    }
    _surfaceMeshes.clear();
    final pool = _translucentPool;
    if (pool != null) {
      gl.deleteBuffer(pool.vbo);
      gl.deleteBuffer(pool.ibo);
      _translucentPool = null;
    }
    for (final l in _lineBuffers.values) {
      gl.deleteBuffer(l.vbo);
    }
    _lineBuffers.clear();
    for (final w in _wireframeBuffers.values) {
      gl.deleteBuffer(w.vbo);
    }
    _wireframeBuffers.clear();
    for (final p in _pointBuffers.values) {
      gl.deleteBuffer(p.vbo);
    }
    _pointBuffers.clear();
  }

  void _rebuildBuffers() {
    final gl = this.gl;
    if (gl == null) return;
    _clearGpuBuffers();

    final translucentBuilder = _TranslucentPoolBuilder();
    for (final ds in _scene.datasets) {
      switch (ds) {
        case Surface3DDataset():
          _buildSurfaceBuffers(gl, ds, translucentBuilder);
        case Mesh3DDataset():
          _buildMeshBuffers(gl, ds, translucentBuilder);
        case VectorField3DDataset():
          _buildVectorFieldBuffers(gl, ds);
        case Curve3DDataset():
          _buildCurveBuffers(gl, ds);
        case Points3DDataset():
          _buildPointBuffers(gl, ds);
      }
    }
    _translucentPool = translucentBuilder.upload(gl);
  }

  void _buildSurfaceBuffers(
    web.WebGL2RenderingContext gl,
    Surface3DDataset ds,
    _TranslucentPoolBuilder translucentBuilder,
  ) {
    final nx = ds.nx;
    final ny = ds.ny;
    if (nx < 2 || ny < 2) return;

    final fixedRgb = ds.solidColor != null
        ? parseColorToRgb(ds.solidColor)
        : null;
    // 9 floats per vertex: px, py, pz, nx, ny, nz, r, g, b
    final verts = Float32List(nx * ny * 9);
    for (var j = 0; j < ny; j++) {
      final y = _normY(ds.ys[j]);
      for (var i = 0; i < nx; i++) {
        final x = _normX(ds.xs[i]);
        final rawZ = ds.zs[j * nx + i];
        final z = rawZ.isFinite ? _normZ(rawZ) : 0.0;
        final double r;
        final double g;
        final double b;
        if (fixedRgb != null) {
          r = fixedRgb.r;
          g = fixedRgb.g;
          b = fixedRgb.b;
        } else {
          final t = rawZ.isFinite
              ? ((rawZ - _bounds.zMin) / _bounds.zSpan).clamp(0.0, 1.0)
              : 0.0;
          final c = ds.colormap.sampleRgba(t);
          r = c.r / 255.0;
          g = c.g / 255.0;
          b = c.b / 255.0;
        }

        // Central difference normal in normalized coordinates.
        final iPrev = math.max(0, i - 1);
        final iNext = math.min(nx - 1, i + 1);
        final jPrev = math.max(0, j - 1);
        final jNext = math.min(ny - 1, j + 1);
        final zx0 = ds.zs[j * nx + iPrev];
        final zx1 = ds.zs[j * nx + iNext];
        final zy0 = ds.zs[jPrev * nx + i];
        final zy1 = ds.zs[jNext * nx + i];
        final dx = _normX(ds.xs[iNext]) - _normX(ds.xs[iPrev]);
        final dy = _normY(ds.ys[jNext]) - _normY(ds.ys[jPrev]);
        final dzdx = (zx0.isFinite && zx1.isFinite && dx != 0)
            ? (_normZ(zx1) - _normZ(zx0)) / dx
            : 0.0;
        final dzdy = (zy0.isFinite && zy1.isFinite && dy != 0)
            ? (_normZ(zy1) - _normZ(zy0)) / dy
            : 0.0;
        final nLen = math.sqrt(dzdx * dzdx + dzdy * dzdy + 1.0);

        final base = (j * nx + i) * 9;
        verts[base] = x;
        verts[base + 1] = y;
        verts[base + 2] = z;
        verts[base + 3] = -dzdx / nLen;
        verts[base + 4] = -dzdy / nLen;
        verts[base + 5] = 1.0 / nLen;
        verts[base + 6] = r;
        verts[base + 7] = g;
        verts[base + 8] = b;
      }
    }

    final indices = <int>[];
    for (var j = 0; j < ny - 1; j++) {
      for (var i = 0; i < nx - 1; i++) {
        final a = j * nx + i;
        final b = a + 1;
        final c = (j + 1) * nx + i;
        final d = c + 1;
        if (ds.zs[a].isFinite &&
            ds.zs[b].isFinite &&
            ds.zs[c].isFinite &&
            ds.zs[d].isFinite) {
          indices.addAll(<int>[a, b, d, a, d, c]);
        }
      }
    }

    final alpha = ds.opacity.clamp(0.0, 1.0);
    if (alpha >= 0.99) {
      final vbo = gl.createBuffer();
      final ibo = gl.createBuffer();
      if (vbo == null || ibo == null) {
        if (vbo != null) gl.deleteBuffer(vbo);
        if (ibo != null) gl.deleteBuffer(ibo);
        return;
      }
      gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
      gl.bufferData(
        web.WebGLRenderingContext.ARRAY_BUFFER,
        verts.toJS,
        web.WebGLRenderingContext.STATIC_DRAW,
      );
      final idxArray = Uint32List.fromList(indices);
      gl.bindBuffer(web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER, ibo);
      gl.bufferData(
        web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER,
        idxArray.toJS,
        web.WebGLRenderingContext.STATIC_DRAW,
      );

      _surfaceMeshes[ds.id] = _SurfaceMeshBuffers(
        vbo: vbo,
        ibo: ibo,
        indexCount: idxArray.length,
      );
    } else if (alpha > 0.0) {
      translucentBuilder.appendMesh(
        id: ds.id,
        defaultVisible: ds.visible,
        verts9: verts,
        indices: indices,
        alpha: alpha,
      );
    }

    if (ds.wireframe) {
      final wf = <double>[];
      const stride = 2;
      for (var j = 0; j < ny; j += stride) {
        for (var i = 0; i < nx - 1; i++) {
          final z0 = ds.zs[j * nx + i];
          final z1 = ds.zs[j * nx + i + 1];
          if (z0.isFinite && z1.isFinite) {
            wf.addAll([
              _normX(ds.xs[i]),
              _normY(ds.ys[j]),
              _normZ(z0),
              0.15,
              0.15,
              0.18,
              _normX(ds.xs[i + 1]),
              _normY(ds.ys[j]),
              _normZ(z1),
              0.15,
              0.15,
              0.18,
            ]);
          }
        }
      }
      for (var i = 0; i < nx; i += stride) {
        for (var j = 0; j < ny - 1; j++) {
          final z0 = ds.zs[j * nx + i];
          final z1 = ds.zs[(j + 1) * nx + i];
          if (z0.isFinite && z1.isFinite) {
            wf.addAll([
              _normX(ds.xs[i]),
              _normY(ds.ys[j]),
              _normZ(z0),
              0.15,
              0.15,
              0.18,
              _normX(ds.xs[i]),
              _normY(ds.ys[j + 1]),
              _normZ(z1),
              0.15,
              0.15,
              0.18,
            ]);
          }
        }
      }
      _uploadWireframe(gl, ds.id, wf, useThemeColor: true);
    }
  }

  void _buildMeshBuffers(
    web.WebGL2RenderingContext gl,
    Mesh3DDataset ds,
    _TranslucentPoolBuilder translucentBuilder,
  ) {
    final vertexCount = ds.positions.length ~/ 3;
    if (vertexCount == 0 || ds.indices.isEmpty) return;

    final verts = Float32List(vertexCount * 9);
    final equal = _scene.equalAspect;
    final sx = _bounds.xSpan;
    final sy = _bounds.ySpan;
    final sz = _bounds.zSpan;

    for (var i = 0; i < vertexCount; i++) {
      final pBase = i * 3;
      final px = ds.positions[pBase];
      final py = ds.positions[pBase + 1];
      final pz = ds.positions[pBase + 2];
      var nx = ds.normals[pBase];
      var ny = ds.normals[pBase + 1];
      var nz = ds.normals[pBase + 2];
      if (!equal) {
        // Inverse-transpose normal transform for non-uniform bounding-box scaling.
        nx *= sx;
        ny *= sy;
        nz *= sz;
      }
      final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nLen > 1e-9 && nLen.isFinite) {
        nx /= nLen;
        ny /= nLen;
        nz /= nLen;
      } else {
        nx = 0;
        ny = 0;
        nz = 1;
      }

      final base = i * 9;
      verts[base] = px.isFinite ? _normX(px) : 0.0;
      verts[base + 1] = py.isFinite ? _normY(py) : 0.0;
      verts[base + 2] = pz.isFinite ? _normZ(pz) : 0.0;
      verts[base + 3] = nx;
      verts[base + 4] = ny;
      verts[base + 5] = nz;
      verts[base + 6] = ds.colors[pBase];
      verts[base + 7] = ds.colors[pBase + 1];
      verts[base + 8] = ds.colors[pBase + 2];
    }

    final alpha = ds.opacity.clamp(0.0, 1.0);
    if (alpha >= 0.99) {
      final vbo = gl.createBuffer();
      final ibo = gl.createBuffer();
      if (vbo == null || ibo == null) {
        if (vbo != null) gl.deleteBuffer(vbo);
        if (ibo != null) gl.deleteBuffer(ibo);
        return;
      }
      gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
      gl.bufferData(
        web.WebGLRenderingContext.ARRAY_BUFFER,
        verts.toJS,
        web.WebGLRenderingContext.STATIC_DRAW,
      );
      gl.bindBuffer(web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER, ibo);
      gl.bufferData(
        web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER,
        ds.indices.toJS,
        web.WebGLRenderingContext.STATIC_DRAW,
      );
      _surfaceMeshes[ds.id] = _SurfaceMeshBuffers(
        vbo: vbo,
        ibo: ibo,
        indexCount: ds.indices.length,
      );
    } else if (alpha > 0.0) {
      translucentBuilder.appendMesh(
        id: ds.id,
        defaultVisible: ds.visible,
        verts9: verts,
        indices: ds.indices,
        alpha: alpha,
      );
    }

    final wire = ds.wireframePositions;
    if (wire != null && wire.length >= 6) {
      final wc = parseColorToRgb(
        ds.wireframeColor,
        fallback: (r: 0.15, g: 0.15, b: 0.2),
      );
      final wf = <double>[];
      for (var i = 0; i + 2 < wire.length; i += 3) {
        wf.addAll([
          _normX(wire[i]),
          _normY(wire[i + 1]),
          _normZ(wire[i + 2]),
          wc.r,
          wc.g,
          wc.b,
        ]);
      }
      _uploadWireframe(gl, ds.id, wf, useThemeColor: ds.wireframeColor == null);
    }
  }

  void _uploadWireframe(
    web.WebGL2RenderingContext gl,
    String id,
    List<double> floats, {
    bool useThemeColor = false,
  }) {
    if (floats.isEmpty) return;
    final vbo = gl.createBuffer();
    if (vbo == null) return;
    gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
    gl.bufferData(
      web.WebGLRenderingContext.ARRAY_BUFFER,
      Float32List.fromList(floats).toJS,
      web.WebGLRenderingContext.STATIC_DRAW,
    );
    _wireframeBuffers[id] = _LineBuffers(
      vbo: vbo,
      vertexCount: floats.length ~/ 6,
      useThemeColor: useThemeColor,
    );
  }

  void _buildCurveBuffers(web.WebGL2RenderingContext gl, Curve3DDataset ds) {
    final n = math.min(ds.xs.length, math.min(ds.ys.length, ds.zs.length));
    if (n < 2) return;
    final rgb = parseColorToRgb(ds.color);
    final floats = <double>[];
    var arcLen = 0.0;
    const dashPeriod = 0.14;
    const dashDuty = 0.58;
    for (var i = 0; i < n - 1; i++) {
      final x0 = ds.xs[i];
      final y0 = ds.ys[i];
      final z0 = ds.zs[i];
      final x1 = ds.xs[i + 1];
      final y1 = ds.ys[i + 1];
      final z1 = ds.zs[i + 1];
      if (!x0.isFinite ||
          !y0.isFinite ||
          !z0.isFinite ||
          !x1.isFinite ||
          !y1.isFinite ||
          !z1.isFinite) {
        arcLen = 0.0;
        continue;
      }
      final nx0 = _normX(x0);
      final ny0 = _normY(y0);
      final nz0 = _normZ(z0);
      final nx1 = _normX(x1);
      final ny1 = _normY(y1);
      final nz1 = _normZ(z1);
      if (!ds.dashed) {
        floats.addAll([
          nx0,
          ny0,
          nz0,
          rgb.r,
          rgb.g,
          rgb.b,
          nx1,
          ny1,
          nz1,
          rgb.r,
          rgb.g,
          rgb.b,
        ]);
      } else {
        final dx = nx1 - nx0;
        final dy = ny1 - ny0;
        final dz = nz1 - nz0;
        final segLen = math.sqrt(dx * dx + dy * dy + dz * dz);
        if (segLen <= 1e-9) continue;
        // Split long segments into dash/gap sub-segments in normalized space.
        var pos = 0.0;
        while (pos < segLen) {
          final phase = (arcLen + pos) % dashPeriod;
          final onDash = phase < dashPeriod * dashDuty;
          final toBoundary = onDash
              ? (dashPeriod * dashDuty - phase)
              : (dashPeriod - phase);
          final step = math.min(segLen - pos, math.max(1e-6, toBoundary));
          if (onDash) {
            final t0 = pos / segLen;
            final t1 = (pos + step) / segLen;
            floats.addAll([
              nx0 + dx * t0,
              ny0 + dy * t0,
              nz0 + dz * t0,
              rgb.r,
              rgb.g,
              rgb.b,
              nx0 + dx * t1,
              ny0 + dy * t1,
              nz0 + dz * t1,
              rgb.r,
              rgb.g,
              rgb.b,
            ]);
          }
          pos += step;
        }
        arcLen += segLen;
      }
    }
    if (floats.isEmpty) return;
    final vbo = gl.createBuffer();
    if (vbo == null) return;
    gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
    gl.bufferData(
      web.WebGLRenderingContext.ARRAY_BUFFER,
      Float32List.fromList(floats).toJS,
      web.WebGLRenderingContext.STATIC_DRAW,
    );
    _lineBuffers[ds.id] = _LineBuffers(
      vbo: vbo,
      vertexCount: floats.length ~/ 6,
    );
  }

  void _buildPointBuffers(web.WebGL2RenderingContext gl, Points3DDataset ds) {
    final n = math.min(ds.xs.length, math.min(ds.ys.length, ds.zs.length));
    if (n == 0) return;
    final valueRange = finiteValueRange(ds.colorValues);
    // 8 floats per vertex: px, py, pz, r, g, b, a, size
    final floats = <double>[];
    var hasTranslucent = false;
    for (var i = 0; i < n; i++) {
      final x = ds.xs[i];
      final y = ds.ys[i];
      final z = ds.zs[i];
      if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
      final rgb = parseColorToRgb(ds.colorAt(i, valueRange: valueRange));
      final a = ds.opacityAt(i);
      if (a < 0.99) hasTranslucent = true;
      final r = ds.radiusAt(i);
      floats.addAll([
        _normX(x),
        _normY(y),
        _normZ(z),
        rgb.r,
        rgb.g,
        rgb.b,
        a,
        r,
      ]);
    }
    if (floats.isEmpty) return;
    final vbo = gl.createBuffer();
    if (vbo == null) return;
    gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
    gl.bufferData(
      web.WebGLRenderingContext.ARRAY_BUFFER,
      Float32List.fromList(floats).toJS,
      web.WebGLRenderingContext.STATIC_DRAW,
    );
    _pointBuffers[ds.id] = _PointBuffers(
      vbo: vbo,
      vertexCount: floats.length ~/ 8,
      hasTranslucent: hasTranslucent,
    );
  }

  void _buildVectorFieldBuffers(
    web.WebGL2RenderingContext gl,
    VectorField3DDataset ds,
  ) {
    if (ds.samples.isEmpty) return;
    var maxMag = 0.0;
    for (final s in ds.samples) {
      final m = s.magnitude;
      if (m.isFinite && m > maxMag) maxMag = m;
    }
    if (maxMag <= 0) maxMag = 1.0;

    final fixedRgb = ds.color != null ? parseColorToRgb(ds.color) : null;
    final floats = <double>[];
    final arrowScale = 0.28 * ds.scale;
    for (final s in ds.samples) {
      final mag = s.magnitude;
      if (!mag.isFinite || mag == 0) continue;
      final t = (mag / maxMag).clamp(0.0, 1.0);
      final double r;
      final double g;
      final double b;
      if (fixedRgb != null) {
        r = fixedRgb.r;
        g = fixedRgb.g;
        b = fixedRgb.b;
      } else {
        final c = ds.colormap.sampleRgba(t);
        r = c.r / 255.0;
        g = c.g / 255.0;
        b = c.b / 255.0;
      }

      final px = _normX(s.x);
      final py = _normY(s.y);
      final pz = _normZ(s.z);
      final len = arrowScale * (0.3 + 0.7 * t);
      final double dx;
      final double dy;
      final double dz;
      if (_scene.equalAspect) {
        dx = s.vx;
        dy = s.vy;
        dz = s.vz;
      } else {
        dx = s.vx / _bounds.xSpan;
        dy = s.vy / _bounds.ySpan;
        dz = s.vz / _bounds.zSpan;
      }
      final dLen = math.sqrt(dx * dx + dy * dy + dz * dz);
      if (!dLen.isFinite || dLen <= 1e-12) continue;
      final ux = dx / dLen;
      final uy = dy / dLen;
      final uz = dz / dLen;
      final tx = px + ux * len;
      final ty = py + uy * len;
      final tz = pz + uz * len;

      floats.addAll(<double>[px, py, pz, r, g, b, tx, ty, tz, r, g, b]);

      // Small perpendicular arrowhead ticks.
      final perpX = uy.abs() < 0.9 ? -uz : 0.0;
      final perpY = uy.abs() < 0.9 ? 0.0 : -uz;
      final perpZ = uy.abs() < 0.9 ? ux : uy;
      final pLen = math.sqrt(perpX * perpX + perpY * perpY + perpZ * perpZ);
      if (pLen > 1e-6) {
        final hx = (perpX / pLen) * len * 0.22;
        final hy = (perpY / pLen) * len * 0.22;
        final hz = (perpZ / pLen) * len * 0.22;
        final bx = tx - ux * len * 0.28;
        final by = ty - uy * len * 0.28;
        final bz = tz - uz * len * 0.28;
        floats.addAll(<double>[
          tx,
          ty,
          tz,
          r,
          g,
          b,
          bx + hx,
          by + hy,
          bz + hz,
          r,
          g,
          b,
          tx,
          ty,
          tz,
          r,
          g,
          b,
          bx - hx,
          by - hy,
          bz - hz,
          r,
          g,
          b,
        ]);
      }
    }

    if (floats.isEmpty) return;
    final vbo = gl.createBuffer();
    if (vbo == null) return;
    gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
    gl.bufferData(
      web.WebGLRenderingContext.ARRAY_BUFFER,
      Float32List.fromList(floats).toJS,
      web.WebGLRenderingContext.STATIC_DRAW,
    );
    _lineBuffers[ds.id] = _LineBuffers(
      vbo: vbo,
      vertexCount: floats.length ~/ 6,
    );
  }

  void _bindFloatAttrib(
    web.WebGL2RenderingContext gl,
    int location,
    int stride,
    int offset,
  ) {
    if (location < 0) return;
    gl.enableVertexAttribArray(location);
    gl.vertexAttribPointer(
      location,
      3,
      web.WebGLRenderingContext.FLOAT,
      false,
      stride,
      offset,
    );
  }

  void _renderGl(Float32List mvp) {
    final gl = this.gl;
    if (gl == null) return;

    gl.viewport(0, 0, glCanvas.width, glCanvas.height);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(
      web.WebGLRenderingContext.COLOR_BUFFER_BIT |
          web.WebGLRenderingContext.DEPTH_BUFFER_BIT,
    );
    gl.enable(web.WebGLRenderingContext.DEPTH_TEST);
    gl.depthFunc(web.WebGLRenderingContext.LEQUAL);
    gl.depthMask(true);
    gl.disable(web.WebGLRenderingContext.BLEND);

    double meshOpacity(Dataset3D ds) => switch (ds) {
      Surface3DDataset() => ds.opacity.clamp(0.0, 1.0),
      Mesh3DDataset() => ds.opacity.clamp(0.0, 1.0),
      _ => 1.0,
    };

    void drawMesh(Dataset3D ds, double alpha) {
      final meshProg = _meshProgram;
      if (meshProg == null) return;
      final mesh = _surfaceMeshes[ds.id];
      if (mesh == null || mesh.indexCount == 0) return;
      gl.useProgram(meshProg);
      gl.uniformMatrix4fv(
        gl.getUniformLocation(meshProg, 'uMvp'),
        false,
        mvp.toJS,
      );
      gl.uniform1f(gl.getUniformLocation(meshProg, 'uAlpha'), alpha);
      final aPos = gl.getAttribLocation(meshProg, 'aPos');
      final aNormal = gl.getAttribLocation(meshProg, 'aNormal');
      final aColor = gl.getAttribLocation(meshProg, 'aColor');
      final aAlpha = gl.getAttribLocation(meshProg, 'aAlpha');
      gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, mesh.vbo);
      _bindFloatAttrib(gl, aPos, 36, 0);
      _bindFloatAttrib(gl, aNormal, 36, 12);
      _bindFloatAttrib(gl, aColor, 36, 24);
      if (aAlpha >= 0) {
        gl.disableVertexAttribArray(aAlpha);
        gl.vertexAttrib1f(aAlpha, 1.0);
      }
      final hasWireframe = _wireframeBuffers.containsKey(ds.id);
      if (hasWireframe) {
        gl.enable(web.WebGLRenderingContext.POLYGON_OFFSET_FILL);
        gl.polygonOffset(1.0, 1.0);
      }
      gl.bindBuffer(web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER, mesh.ibo);
      gl.drawElements(
        web.WebGLRenderingContext.TRIANGLES,
        mesh.indexCount,
        web.WebGLRenderingContext.UNSIGNED_INT,
        0,
      );
      if (hasWireframe) {
        gl.disable(web.WebGLRenderingContext.POLYGON_OFFSET_FILL);
      }
      if (aPos >= 0) gl.disableVertexAttribArray(aPos);
      if (aNormal >= 0) gl.disableVertexAttribArray(aNormal);
      if (aColor >= 0) gl.disableVertexAttribArray(aColor);
    }

    void drawLines(_LineBuffers buf, double alpha) {
      final lineProg = _lineProgram;
      if (lineProg == null || buf.vertexCount == 0) return;
      gl.useProgram(lineProg);
      gl.uniformMatrix4fv(
        gl.getUniformLocation(lineProg, 'uMvp'),
        false,
        mvp.toJS,
      );
      gl.uniform1f(gl.getUniformLocation(lineProg, 'uAlpha'), alpha);
      gl.uniform1i(
        gl.getUniformLocation(lineProg, 'uUseOverrideColor'),
        buf.useThemeColor ? 1 : 0,
      );
      if (buf.useThemeColor) {
        final rgb = parseColorToRgb(
          theme.textColor,
          fallback: (r: 0.5, g: 0.5, b: 0.55),
        );
        gl.uniform3f(
          gl.getUniformLocation(lineProg, 'uOverrideColor'),
          rgb.r,
          rgb.g,
          rgb.b,
        );
      }
      final aPos = gl.getAttribLocation(lineProg, 'aPos');
      final aColor = gl.getAttribLocation(lineProg, 'aColor');
      gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, buf.vbo);
      _bindFloatAttrib(gl, aPos, 24, 0);
      _bindFloatAttrib(gl, aColor, 24, 12);
      gl.drawArrays(web.WebGLRenderingContext.LINES, 0, buf.vertexCount);
      if (aPos >= 0) gl.disableVertexAttribArray(aPos);
      if (aColor >= 0) gl.disableVertexAttribArray(aColor);
    }

    void drawPoints(Points3DDataset ds) {
      final pointProg = _pointProgram;
      if (pointProg == null) return;
      final buf = _pointBuffers[ds.id];
      if (buf == null || buf.vertexCount == 0) return;
      gl.useProgram(pointProg);
      gl.uniformMatrix4fv(
        gl.getUniformLocation(pointProg, 'uMvp'),
        false,
        mvp.toJS,
      );
      gl.uniform1f(gl.getUniformLocation(pointProg, 'uDpr'), dpr);
      gl.uniform1i(gl.getUniformLocation(pointProg, 'uShape'), ds.shape.index);
      final hasStroke = ds.stroke != null;
      gl.uniform1i(
        gl.getUniformLocation(pointProg, 'uHasStroke'),
        hasStroke ? 1 : 0,
      );
      final sRgb = parseColorToRgb(ds.stroke, fallback: (r: 0, g: 0, b: 0));
      gl.uniform3f(
        gl.getUniformLocation(pointProg, 'uStrokeColor'),
        sRgb.r,
        sRgb.g,
        sRgb.b,
      );
      gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, buf.vbo);
      final aPos = gl.getAttribLocation(pointProg, 'aPos');
      final aColor = gl.getAttribLocation(pointProg, 'aColor');
      final aSize = gl.getAttribLocation(pointProg, 'aSize');
      _bindFloatAttrib(gl, aPos, 32, 0);
      if (aColor >= 0) {
        gl.enableVertexAttribArray(aColor);
        gl.vertexAttribPointer(
          aColor,
          4,
          web.WebGLRenderingContext.FLOAT,
          false,
          32,
          12,
        );
      }
      if (aSize >= 0) {
        gl.enableVertexAttribArray(aSize);
        gl.vertexAttribPointer(
          aSize,
          1,
          web.WebGLRenderingContext.FLOAT,
          false,
          32,
          28,
        );
      }
      gl.drawArrays(web.WebGLRenderingContext.POINTS, 0, buf.vertexCount);
      if (aPos >= 0) gl.disableVertexAttribArray(aPos);
      if (aColor >= 0) gl.disableVertexAttribArray(aColor);
      if (aSize >= 0) gl.disableVertexAttribArray(aSize);
    }

    double lineOpacity(Dataset3D ds) => switch (ds) {
      VectorField3DDataset() => ds.opacity.clamp(0.0, 1.0),
      Curve3DDataset() => ds.opacity.clamp(0.0, 1.0),
      _ => 1.0,
    };

    // Pass 1: Opaque meshes, opaque lines/curves/vector fields, and opaque points.
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds)) continue;
      if (ds is Surface3DDataset || ds is Mesh3DDataset) {
        final alpha = meshOpacity(ds);
        if (alpha >= 0.99) drawMesh(ds, 1.0);
      }
    }
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds)) continue;
      final buf = _lineBuffers[ds.id];
      if (buf != null && buf.vertexCount > 0) {
        final alpha = lineOpacity(ds);
        if (alpha >= 0.99) drawLines(buf, 1.0);
      }
    }
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds) || ds is! Points3DDataset) continue;
      final buf = _pointBuffers[ds.id];
      if (buf != null && !buf.hasTranslucent) {
        drawPoints(ds);
      }
    }

    // Pass 2: Back-to-front sorted translucent meshes, wireframes, translucent lines/curves, and translucent points.
    gl.enable(web.WebGLRenderingContext.BLEND);
    gl.blendFuncSeparate(
      web.WebGLRenderingContext.SRC_ALPHA,
      web.WebGLRenderingContext.ONE_MINUS_SRC_ALPHA,
      web.WebGLRenderingContext.ONE,
      web.WebGLRenderingContext.ONE_MINUS_SRC_ALPHA,
    );
    gl.depthMask(false);

    final cosP = math.cos(_pitch);
    _drawTranslucentPool(
      gl,
      mvp,
      -cosP * math.cos(_yaw),
      -cosP * math.sin(_yaw),
      -math.sin(_pitch),
    );
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds)) continue;
      final wf = _wireframeBuffers[ds.id];
      if (wf != null && wf.vertexCount > 0) {
        drawLines(wf, 0.55);
      }
      final buf = _lineBuffers[ds.id];
      if (buf != null && buf.vertexCount > 0) {
        final alpha = lineOpacity(ds);
        if (alpha < 0.99 && alpha > 0.0) drawLines(buf, alpha);
      }
    }
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds) || ds is! Points3DDataset) continue;
      final buf = _pointBuffers[ds.id];
      if (buf != null && buf.hasTranslucent) {
        drawPoints(ds);
      }
    }

    gl.depthMask(true);
    gl.disable(web.WebGLRenderingContext.BLEND);
  }

  void _drawTranslucentPool(
    web.WebGL2RenderingContext gl,
    Float32List mvp,
    double fwdX,
    double fwdY,
    double fwdZ,
  ) {
    final pool = _translucentPool;
    final meshProg = _meshProgram;
    if (pool == null || meshProg == null) return;

    var visChanged = false;
    for (var i = 0; i < pool.dsIds.length; i++) {
      final vis = isDatasetVisible(pool.dsIds[i], pool.dsDefaultVisible[i]);
      if (vis != pool.lastVisible[i]) {
        pool.lastVisible[i] = vis;
        visChanged = true;
      }
    }

    final dirChanged =
        !pool.hasSorted ||
        (fwdX - pool.lastFwdX).abs() > 1e-6 ||
        (fwdY - pool.lastFwdY).abs() > 1e-6 ||
        (fwdZ - pool.lastFwdZ).abs() > 1e-6;

    if (visChanged || dirChanged) {
      pool.activeIndexCount = sortTrianglesBackToFront(
        triIndices: pool.triIndices,
        triCentroids: pool.triCentroids,
        triDsIdx: pool.triDsIdx,
        dsVisible: pool.lastVisible,
        fwdX: fwdX,
        fwdY: fwdY,
        fwdZ: fwdZ,
        scratchDepths: pool.scratchDepths,
        scratchOrder: pool.scratchOrder,
        outIndices: pool.sortedIndices,
      );
      pool
        ..lastFwdX = fwdX
        ..lastFwdY = fwdY
        ..lastFwdZ = fwdZ
        ..hasSorted = true;
      if (pool.activeIndexCount > 0) {
        gl.bindBuffer(web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER, pool.ibo);
        gl.bufferData(
          web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER,
          Uint32List.sublistView(
            pool.sortedIndices,
            0,
            pool.activeIndexCount,
          ).toJS,
          web.WebGLRenderingContext.DYNAMIC_DRAW,
        );
      }
    }

    if (pool.activeIndexCount == 0) return;

    gl.useProgram(meshProg);
    gl.uniformMatrix4fv(
      gl.getUniformLocation(meshProg, 'uMvp'),
      false,
      mvp.toJS,
    );
    gl.uniform1f(gl.getUniformLocation(meshProg, 'uAlpha'), 1.0);
    final aPos = gl.getAttribLocation(meshProg, 'aPos');
    final aNormal = gl.getAttribLocation(meshProg, 'aNormal');
    final aColor = gl.getAttribLocation(meshProg, 'aColor');
    final aAlpha = gl.getAttribLocation(meshProg, 'aAlpha');
    gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, pool.vbo);
    _bindFloatAttrib(gl, aPos, 40, 0);
    _bindFloatAttrib(gl, aNormal, 40, 12);
    _bindFloatAttrib(gl, aColor, 40, 24);
    if (aAlpha >= 0) {
      gl.enableVertexAttribArray(aAlpha);
      gl.vertexAttribPointer(
        aAlpha,
        1,
        web.WebGLRenderingContext.FLOAT,
        false,
        40,
        36,
      );
    }
    gl.bindBuffer(web.WebGLRenderingContext.ELEMENT_ARRAY_BUFFER, pool.ibo);
    gl.drawElements(
      web.WebGLRenderingContext.TRIANGLES,
      pool.activeIndexCount,
      web.WebGLRenderingContext.UNSIGNED_INT,
      0,
    );
    if (aPos >= 0) gl.disableVertexAttribArray(aPos);
    if (aNormal >= 0) gl.disableVertexAttribArray(aNormal);
    if (aColor >= 0) gl.disableVertexAttribArray(aColor);
    if (aAlpha >= 0) gl.disableVertexAttribArray(aAlpha);
  }

  void _renderHud(Float32List mvp) {
    final ctx = hud;
    if (ctx == null) return;

    beginHudFrame(ctx, hudCanvas);

    // Bounding box wireframe in normalized data coordinates.
    final bx0 = _normX(_bounds.xMin);
    final bx1 = _normX(_bounds.xMax);
    final by0 = _normY(_bounds.yMin);
    final by1 = _normY(_bounds.yMax);
    final bz0 = _normZ(_bounds.zMin);
    final bz1 = _normZ(_bounds.zMax);
    final corners = <({double x, double y, double z})>[
      (x: bx0, y: by0, z: bz0),
      (x: bx1, y: by0, z: bz0),
      (x: bx1, y: by1, z: bz0),
      (x: bx0, y: by1, z: bz0),
      (x: bx0, y: by0, z: bz1),
      (x: bx1, y: by0, z: bz1),
      (x: bx1, y: by1, z: bz1),
      (x: bx0, y: by1, z: bz1),
    ];
    const edges = <({int from, int to})>[
      (from: 0, to: 1),
      (from: 1, to: 2),
      (from: 2, to: 3),
      (from: 3, to: 0),
      (from: 4, to: 5),
      (from: 5, to: 6),
      (from: 6, to: 7),
      (from: 7, to: 4),
      (from: 0, to: 4),
      (from: 1, to: 5),
      (from: 2, to: 6),
      (from: 3, to: 7),
    ];

    final projected = corners
        .map((c) => _project(c.x, c.y, c.z, mvp))
        .toList(growable: false);

    ctx.strokeStyle = theme.gridColor.toJS;
    ctx.lineWidth = 1.0;
    for (final e in edges) {
      final p0 = projected[e.from];
      final p1 = projected[e.to];
      if (p0 == null || p1 == null) continue;
      ctx.beginPath();
      ctx.moveTo(p0.x, p0.y);
      ctx.lineTo(p1.x, p1.y);
      ctx.stroke();
    }

    // Floor gridlines on z = bz0 plane.
    const gridSteps = 5;
    for (var i = 1; i < gridSteps; i++) {
      final f = i / gridSteps;
      final gx = bx0 + (bx1 - bx0) * f;
      final gy = by0 + (by1 - by0) * f;
      final x0 = _project(gx, by0, bz0, mvp);
      final x1 = _project(gx, by1, bz0, mvp);
      if (x0 != null && x1 != null) {
        ctx.beginPath();
        ctx.moveTo(x0.x, x0.y);
        ctx.lineTo(x1.x, x1.y);
        ctx.stroke();
      }
      final y0 = _project(bx0, gy, bz0, mvp);
      final y1 = _project(bx1, gy, bz0, mvp);
      if (y0 != null && y1 != null) {
        ctx.beginPath();
        ctx.moveTo(y0.x, y0.y);
        ctx.lineTo(y1.x, y1.y);
        ctx.stroke();
      }
    }

    // Highlighted primary X, Y, Z axes along bottom/side edges.
    _drawHudAxis(
      ctx,
      mvp,
      (bx0, by0, bz0),
      (bx1, by0, bz0),
      '${_scene.xAxis.label}: ${formatGraphNumber(_bounds.xMin)} .. ${formatGraphNumber(_bounds.xMax)}',
    );
    _drawHudAxis(
      ctx,
      mvp,
      (bx0, by0, bz0),
      (bx0, by1, bz0),
      '${_scene.yAxis.label}: ${formatGraphNumber(_bounds.yMin)} .. ${formatGraphNumber(_bounds.yMax)}',
    );
    _drawHudAxis(
      ctx,
      mvp,
      (bx0, by0, bz0),
      (bx0, by0, bz1),
      '${_scene.zAxis.label}: ${formatGraphNumber(_bounds.zMin)} .. ${formatGraphNumber(_bounds.zMax)}',
    );

    // Draw optional 3D point text annotations on the HUD (dots render in WebGL2).
    for (final ds in _scene.datasets) {
      if (!_isVisible(ds) || ds is! Points3DDataset || ds.labels == null) {
        continue;
      }
      final labels = ds.labels!;
      final n = math.min(
        labels.length,
        math.min(ds.xs.length, math.min(ds.ys.length, ds.zs.length)),
      );
      ctx.font = '11px system-ui, -apple-system, sans-serif';
      ctx.textAlign = 'left';
      ctx.textBaseline = 'bottom';
      for (var i = 0; i < n; i++) {
        final label = labels[i];
        if (label == null || label.isEmpty) continue;
        final x = ds.xs[i];
        final y = ds.ys[i];
        final z = ds.zs[i];
        if (!x.isFinite || !y.isFinite || !z.isFinite) continue;
        final p = _project(_normX(x), _normY(y), _normZ(z), mvp);
        if (p == null) continue;
        final tx = p.x + ds.radiusAt(i) + 4;
        final ty = p.y - 2;
        ctx.strokeStyle = theme.background.toJS;
        ctx.lineWidth = 3.0;
        ctx.strokeText(label, tx, ty);
        ctx.fillStyle = theme.textColor.toJS;
        ctx.fillText(label, tx, ty);
      }
    }

    if (_probe != null) {
      final p = _project(
        _normX(_probe!.x),
        _normY(_probe!.y),
        _normZ(_probe!.z),
        mvp,
      );
      if (p != null) {
        ctx.fillStyle = theme.textColor.toJS;
        ctx.beginPath();
        ctx.arc(p.x, p.y, 4.0, 0, math.pi * 2);
        ctx.fill();
      }
    }

    ctx.restore();
  }

  void _drawHudAxis(
    web.CanvasRenderingContext2D ctx,
    Float32List mvp,
    (double, double, double) start,
    (double, double, double) end,
    String label,
  ) {
    final (sx, sy, sz) = start;
    final (ex, ey, ez) = end;
    final p0 = _project(sx, sy, sz, mvp);
    final p1 = _project(ex, ey, ez, mvp);
    if (p0 == null || p1 == null) return;
    ctx.strokeStyle = theme.axisColor.toJS;
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(p0.x, p0.y);
    ctx.lineTo(p1.x, p1.y);
    ctx.stroke();

    final mx = 0.5 * (p0.x + p1.x);
    final my = 0.5 * (p0.y + p1.y);
    ctx.fillStyle = theme.mutedTextColor.toJS;
    ctx.font = '11px system-ui, -apple-system, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(label, mx, my + 12);
  }

  Float32List _computeMvpMatrix() {
    final aspect = width / math.max(1, height);
    final proj = _perspective(0.75, aspect, 0.1, 50.0);

    final cosP = math.cos(_pitch);
    final sinP = math.sin(_pitch);
    final cosY = math.cos(_yaw);
    final sinY = math.sin(_yaw);

    final eyeX = _distance * cosP * cosY;
    final eyeY = _distance * cosP * sinY;
    final eyeZ = _distance * sinP;

    final view = _lookAt(eyeX, eyeY, eyeZ, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0);
    return _mulMat4(proj, view);
  }

  ({double x, double y})? _project(
    double nx,
    double ny,
    double nz,
    Float32List mvp,
  ) {
    final cx = mvp[0] * nx + mvp[4] * ny + mvp[8] * nz + mvp[12];
    final cy = mvp[1] * nx + mvp[5] * ny + mvp[9] * nz + mvp[13];
    final cw = mvp[3] * nx + mvp[7] * ny + mvp[11] * nz + mvp[15];
    if (cw <= 1e-4) return null;
    final ndcX = cx / cw;
    final ndcY = cy / cw;
    return (x: (ndcX * 0.5 + 0.5) * width, y: (0.5 - ndcY * 0.5) * height);
  }

  double _normX(double x) {
    if (_scene.equalAspect) {
      final maxSpan = math.max(
        _bounds.xSpan,
        math.max(_bounds.ySpan, _bounds.zSpan),
      );
      final mid = 0.5 * (_bounds.xMin + _bounds.xMax);
      return ((x - mid) / maxSpan) * 2.0;
    }
    return ((x - _bounds.xMin) / _bounds.xSpan) * 2.0 - 1.0;
  }

  double _normY(double y) {
    if (_scene.equalAspect) {
      final maxSpan = math.max(
        _bounds.xSpan,
        math.max(_bounds.ySpan, _bounds.zSpan),
      );
      final mid = 0.5 * (_bounds.yMin + _bounds.yMax);
      return ((y - mid) / maxSpan) * 2.0;
    }
    return ((y - _bounds.yMin) / _bounds.ySpan) * 2.0 - 1.0;
  }

  double _normZ(double z) {
    if (_scene.equalAspect) {
      final maxSpan = math.max(
        _bounds.xSpan,
        math.max(_bounds.ySpan, _bounds.zSpan),
      );
      final mid = 0.5 * (_bounds.zMin + _bounds.zMax);
      return ((z - mid) / maxSpan) * 2.0;
    }
    return ((z - _bounds.zMin) / _bounds.zSpan) * 2.0 - 1.0;
  }

  void _updateHoverProbe(double offsetX, double offsetY) {
    final mvp = _computeMvpMatrix();
    Probe3D? best;
    var bestD2 = 400.0; // 20px threshold

    void consider(double x, double y, double z) {
      if (!x.isFinite || !y.isFinite || !z.isFinite) return;
      final p = _project(_normX(x), _normY(y), _normZ(z), mvp);
      if (p == null) return;
      final dx = p.x - offsetX;
      final dy = p.y - offsetY;
      final d2 = dx * dx + dy * dy;
      if (d2 < bestD2) {
        bestD2 = d2;
        best = Probe3D(x: x, y: y, z: z);
      }
    }

    for (final ds in _scene.datasets) {
      if (!_isVisible(ds)) continue;
      switch (ds) {
        case Surface3DDataset():
          final stepI = math.max(1, ds.nx ~/ 16);
          final stepJ = math.max(1, ds.ny ~/ 16);
          for (var j = 0; j < ds.ny; j += stepJ) {
            for (var i = 0; i < ds.nx; i += stepI) {
              consider(ds.xs[i], ds.ys[j], ds.zs[j * ds.nx + i]);
            }
          }
        case Mesh3DDataset():
          final vCount = ds.positions.length ~/ 3;
          final step = math.max(1, vCount ~/ 256);
          for (var i = 0; i < vCount; i += step) {
            final b = i * 3;
            consider(ds.positions[b], ds.positions[b + 1], ds.positions[b + 2]);
          }
        case Curve3DDataset():
          final n = math.min(
            ds.xs.length,
            math.min(ds.ys.length, ds.zs.length),
          );
          final step = math.max(1, n ~/ 200);
          for (var i = 0; i < n; i += step) {
            consider(ds.xs[i], ds.ys[i], ds.zs[i]);
          }
        case Points3DDataset():
          final n = math.min(
            ds.xs.length,
            math.min(ds.ys.length, ds.zs.length),
          );
          for (var i = 0; i < n; i++) {
            consider(ds.xs[i], ds.ys[i], ds.zs[i]);
          }
        case VectorField3DDataset():
          for (final s in ds.samples) {
            consider(s.x, s.y, s.z);
          }
      }
    }

    if (best != null || _probe != null) {
      _probe = best;
      onProbeChanged?.call(best);
      render();
    }
  }

  void _attachEvents() {
    attachHudInteraction(
      onPointerDown: (web.PointerEvent e) {
        _dragging = true;
        _dragStartX = e.offsetX;
        _dragStartY = e.offsetY;
        _dragStartYaw = _yaw;
        _dragStartPitch = _pitch;
        hudCanvas.setPointerCapture(e.pointerId);
      },
      onPointerMove: (web.PointerEvent e) {
        if (_dragging) {
          _yaw = _dragStartYaw - (e.offsetX - _dragStartX) * 0.01;
          _pitch = (_dragStartPitch + (e.offsetY - _dragStartY) * 0.01).clamp(
            -1.45,
            1.45,
          );
          render();
          return;
        }
        _updateHoverProbe(e.offsetX, e.offsetY);
      },
      onPointerUp: (web.PointerEvent e) {
        _dragging = false;
        if (hudCanvas.hasPointerCapture(e.pointerId)) {
          hudCanvas.releasePointerCapture(e.pointerId);
        }
      },
      onPointerLeave: (web.Event _) {
        if (!_dragging && _probe != null) {
          _probe = null;
          onProbeChanged?.call(null);
          render();
        }
      },
      onWheel: (web.WheelEvent e) {
        e.preventDefault();
        final factor = e.deltaY > 0 ? 1.1 : 1.0 / 1.1;
        zoomBy(factor);
      },
    );
  }
}

class _SurfaceMeshBuffers {
  const new({required this.vbo, required this.ibo, required this.indexCount});

  final web.WebGLBuffer vbo;
  final web.WebGLBuffer ibo;
  final int indexCount;
}

class _TranslucentPool {
  new({
    required this.vbo,
    required this.ibo,
    required this.dsIds,
    required this.dsDefaultVisible,
    required this.triDsIdx,
    required this.triIndices,
    required this.triCentroids,
  }) : lastVisible = List<bool>.of(dsDefaultVisible),
       scratchDepths = Float32List(triDsIdx.length),
       scratchOrder = List<int>.filled(0, 0, growable: true),
       sortedIndices = Uint32List(triIndices.length);

  final web.WebGLBuffer vbo;
  final web.WebGLBuffer ibo;
  final List<String> dsIds;
  final List<bool> dsDefaultVisible;
  final List<bool> lastVisible;
  final Uint16List triDsIdx;
  final Uint32List triIndices;
  final Float32List triCentroids;
  final Float32List scratchDepths;
  final List<int> scratchOrder;
  final Uint32List sortedIndices;
  int activeIndexCount = 0;
  double lastFwdX = 0.0;
  double lastFwdY = 0.0;
  double lastFwdZ = 0.0;
  bool hasSorted = false;
}

class _TranslucentPoolBuilder {
  static const double _maxEdgeSq = 0.35 * 0.35;
  static const int _maxSubdivDepth = 3;

  final List<String> _dsIds = <String>[];
  final List<bool> _dsDefaultVisible = <bool>[];
  final List<double> _verts = <double>[];
  final List<int> _triIndices = <int>[];
  final List<double> _triCentroids = <double>[];
  final List<int> _triDsIdx = <int>[];

  void appendMesh({
    required String id,
    required bool defaultVisible,
    required Float32List verts9,
    required List<int> indices,
    required double alpha,
  }) {
    if (indices.length < 3 || verts9.length < 9) return;
    final dsIdx = _dsIds.length;
    _dsIds.add(id);
    _dsDefaultVisible.add(defaultVisible);

    final vertexCount = verts9.length ~/ 9;
    final remap = Int32List(vertexCount)..fillRange(0, vertexCount, -1);

    int mapVertex(int srcIdx) {
      final existing = remap[srcIdx];
      if (existing >= 0) return existing;
      final outIdx = _verts.length ~/ 10;
      remap[srcIdx] = outIdx;
      final b = srcIdx * 9;
      _verts.addAll(<double>[
        verts9[b],
        verts9[b + 1],
        verts9[b + 2],
        verts9[b + 3],
        verts9[b + 4],
        verts9[b + 5],
        verts9[b + 6],
        verts9[b + 7],
        verts9[b + 8],
        alpha,
      ]);
      return outIdx;
    }

    int addInterpolated(int a, int b) {
      final ba = a * 10;
      final bb = b * 10;
      var nx = 0.5 * (_verts[ba + 3] + _verts[bb + 3]);
      var ny = 0.5 * (_verts[ba + 4] + _verts[bb + 4]);
      var nz = 0.5 * (_verts[ba + 5] + _verts[bb + 5]);
      final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nLen > 1e-9 && nLen.isFinite) {
        nx /= nLen;
        ny /= nLen;
        nz /= nLen;
      } else {
        nx = 0;
        ny = 0;
        nz = 1;
      }
      final outIdx = _verts.length ~/ 10;
      _verts.addAll(<double>[
        0.5 * (_verts[ba] + _verts[bb]),
        0.5 * (_verts[ba + 1] + _verts[bb + 1]),
        0.5 * (_verts[ba + 2] + _verts[bb + 2]),
        nx,
        ny,
        nz,
        0.5 * (_verts[ba + 6] + _verts[bb + 6]),
        0.5 * (_verts[ba + 7] + _verts[bb + 7]),
        0.5 * (_verts[ba + 8] + _verts[bb + 8]),
        alpha,
      ]);
      return outIdx;
    }

    double edgeSq(int a, int b) {
      final ba = a * 10;
      final bb = b * 10;
      final dx = _verts[ba] - _verts[bb];
      final dy = _verts[ba + 1] - _verts[bb + 1];
      final dz = _verts[ba + 2] - _verts[bb + 2];
      return dx * dx + dy * dy + dz * dz;
    }

    void emitTri(int i0, int i1, int i2, int depth) {
      if (depth < _maxSubdivDepth) {
        final maxE2 = math.max(
          edgeSq(i0, i1),
          math.max(edgeSq(i1, i2), edgeSq(i2, i0)),
        );
        if (maxE2 > _maxEdgeSq) {
          final m01 = addInterpolated(i0, i1);
          final m12 = addInterpolated(i1, i2);
          final m20 = addInterpolated(i2, i0);
          emitTri(i0, m01, m20, depth + 1);
          emitTri(m01, i1, m12, depth + 1);
          emitTri(m20, m12, i2, depth + 1);
          emitTri(m01, m12, m20, depth + 1);
          return;
        }
      }
      final b0 = i0 * 10;
      final b1 = i1 * 10;
      final b2 = i2 * 10;
      _triIndices
        ..add(i0)
        ..add(i1)
        ..add(i2);
      _triCentroids
        ..add((_verts[b0] + _verts[b1] + _verts[b2]) / 3.0)
        ..add((_verts[b0 + 1] + _verts[b1 + 1] + _verts[b2 + 1]) / 3.0)
        ..add((_verts[b0 + 2] + _verts[b1 + 2] + _verts[b2 + 2]) / 3.0);
      _triDsIdx.add(dsIdx);
    }

    for (var i = 0; i + 2 < indices.length; i += 3) {
      emitTri(
        mapVertex(indices[i]),
        mapVertex(indices[i + 1]),
        mapVertex(indices[i + 2]),
        0,
      );
    }
  }

  _TranslucentPool? upload(web.WebGL2RenderingContext gl) {
    if (_triDsIdx.isEmpty) return null;
    final vbo = gl.createBuffer();
    final ibo = gl.createBuffer();
    if (vbo == null || ibo == null) {
      if (vbo != null) gl.deleteBuffer(vbo);
      if (ibo != null) gl.deleteBuffer(ibo);
      return null;
    }
    gl.bindBuffer(web.WebGLRenderingContext.ARRAY_BUFFER, vbo);
    gl.bufferData(
      web.WebGLRenderingContext.ARRAY_BUFFER,
      Float32List.fromList(_verts).toJS,
      web.WebGLRenderingContext.STATIC_DRAW,
    );
    return _TranslucentPool(
      vbo: vbo,
      ibo: ibo,
      dsIds: _dsIds,
      dsDefaultVisible: _dsDefaultVisible,
      triDsIdx: Uint16List.fromList(_triDsIdx),
      triIndices: Uint32List.fromList(_triIndices),
      triCentroids: Float32List.fromList(_triCentroids),
    );
  }
}

class _LineBuffers {
  const new({
    required this.vbo,
    required this.vertexCount,
    this.useThemeColor = false,
  });

  final web.WebGLBuffer vbo;
  final int vertexCount;
  final bool useThemeColor;
}

class _PointBuffers {
  const new({
    required this.vbo,
    required this.vertexCount,
    required this.hasTranslucent,
  });

  final web.WebGLBuffer vbo;
  final int vertexCount;
  final bool hasTranslucent;
}

Float32List _perspective(double fovY, double aspect, double near, double far) {
  final f = 1.0 / math.tan(fovY * 0.5);
  final nf = 1.0 / (near - far);
  return Float32List.fromList(<double>[
    f / aspect,
    0,
    0,
    0,
    0,
    f,
    0,
    0,
    0,
    0,
    (far + near) * nf,
    -1,
    0,
    0,
    2 * far * near * nf,
    0,
  ]);
}

Float32List _lookAt(
  double ex,
  double ey,
  double ez,
  double cx,
  double cy,
  double cz,
  double ux,
  double uy,
  double uz,
) {
  var zx = ex - cx;
  var zy = ey - cy;
  var zz = ez - cz;
  final zLen = math.sqrt(zx * zx + zy * zy + zz * zz);
  if (zLen > 0) {
    zx /= zLen;
    zy /= zLen;
    zz /= zLen;
  }

  var xx = uy * zz - uz * zy;
  var xy = uz * zx - ux * zz;
  var xz = ux * zy - uy * zx;
  final xLen = math.sqrt(xx * xx + xy * xy + xz * xz);
  if (xLen > 0) {
    xx /= xLen;
    xy /= xLen;
    xz /= xLen;
  }

  final yx = zy * xz - zz * xy;
  final yy = zz * xx - zx * xz;
  final yz = zx * xy - zy * xx;

  return Float32List.fromList(<double>[
    xx,
    yx,
    zx,
    0,
    xy,
    yy,
    zy,
    0,
    xz,
    yz,
    zz,
    0,
    -(xx * ex + xy * ey + xz * ez),
    -(yx * ex + yy * ey + yz * ez),
    -(zx * ex + zy * ey + zz * ez),
    1,
  ]);
}

Float32List _mulMat4(Float32List a, Float32List b) {
  final out = Float32List(16);
  for (var col = 0; col < 4; col++) {
    for (var row = 0; row < 4; row++) {
      out[col * 4 + row] =
          a[row] * b[col * 4] +
          a[4 + row] * b[col * 4 + 1] +
          a[8 + row] * b[col * 4 + 2] +
          a[12 + row] * b[col * 4 + 3];
    }
  }
  return out;
}
