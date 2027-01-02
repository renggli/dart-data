import 'dart:math' as math;

/// Default high-contrast color palette for graph curves.
const List<String> defaultGraphPalette = <String>[
  '#60a5fa',
  '#f472b6',
  '#34d399',
  '#fbbf24',
  '#a78bfa',
  '#fb7185',
  '#22d3ee',
  '#fb923c',
];

/// Point marker geometric shape supported across Canvas2D, SVG, and WebGL2.
enum PointShape {
  circle,
  square,
  diamond,
  triangle,
  cross;

  /// Parses a shape name (case-insensitive), returning [circle] when unknown.
  static PointShape parse(String? name) => switch (name?.toLowerCase()) {
    'square' => PointShape.square,
    'diamond' => PointShape.diamond,
    'triangle' => PointShape.triangle,
    'cross' => PointShape.cross,
    _ => PointShape.circle,
  };
}

/// Continuous perceptual or thematic color maps for scalar and phase fields.
enum Colormap {
  viridis,
  plasma,
  inferno,
  coolwarm,
  oklchPhase;

  /// Parses a colormap name (case-insensitive), returning [fallback] when unknown.
  static Colormap parse(String? name, {Colormap fallback = Colormap.viridis}) =>
      switch (name?.toLowerCase()) {
        'viridis' => Colormap.viridis,
        'plasma' => Colormap.plasma,
        'inferno' => Colormap.inferno,
        'coolwarm' => Colormap.coolwarm,
        'oklchphase' || 'phase' => Colormap.oklchPhase,
        _ => fallback,
      };

  /// Samples an RGBA byte tuple at normalized parameter [t] in `[0, 1]`.
  ({int r, int g, int b, int a}) sampleRgba(double t) {
    final clamped = t.isNaN ? 0.0 : t.clamp(0.0, 1.0);
    return switch (this) {
      Colormap.viridis => _sampleStops(clamped, _viridisStops),
      Colormap.plasma => _sampleStops(clamped, _plasmaStops),
      Colormap.inferno => _sampleStops(clamped, _infernoStops),
      Colormap.coolwarm => _sampleStops(clamped, _coolwarmStops),
      Colormap.oklchPhase => _samplePhase(clamped),
    };
  }

  /// Samples a CSS `rgb(r, g, b)` color string at normalized [t] in `[0, 1]`.
  String sampleCss(double t) {
    final c = sampleRgba(t);
    return 'rgb(${c.r}, ${c.g}, ${c.b})';
  }

  /// Generates [count] evenly spaced CSS color stops across `[0, 1]`.
  List<String> gradientStops([int count = 8]) {
    if (count <= 1) return <String>[sampleCss(0.5)];
    return List<String>.generate(
      count,
      (i) => sampleCss(i / (count - 1)),
      growable: false,
    );
  }
}

/// Visual legend swatch descriptor for a dataset.
sealed class LegendSwatch {
  /// Base constructor for legend swatches.
  const new();
}

/// Solid or dashed line legend swatch.
final class LineSwatch extends LegendSwatch {
  /// Creates a line swatch.
  const new({required this.color, this.dashed = false});

  /// CSS stroke color.
  final String color;

  /// Whether the line is dashed.
  final bool dashed;
}

/// Point or stem marker legend swatch.
final class MarkerSwatch extends LegendSwatch {
  /// Creates a marker swatch.
  const new({required this.color});

  /// CSS marker color.
  final String color;
}

/// Continuous colormap gradient legend swatch.
final class GradientSwatch extends LegendSwatch {
  /// Creates a gradient swatch.
  const new({required this.colormap});

  /// Colormap rendered in the swatch bar.
  final Colormap colormap;
}

/// Periodic phase-wheel swatch for complex domain coloring.
final class PhaseSwatch extends LegendSwatch {
  /// Creates a phase swatch.
  const new();
}

/// Visual theme tokens for graph rendering.
class GraphTheme {
  /// Creates a graph theme.
  const new({
    required this.background,
    required this.surface,
    required this.gridColor,
    required this.axisColor,
    required this.textColor,
    required this.mutedTextColor,
  });

  /// Default dark theme matching the web workspace.
  static const GraphTheme dark = GraphTheme(
    background: '#181a1f',
    surface: '#22252b',
    gridColor: 'rgba(148, 163, 184, 0.16)',
    axisColor: 'rgba(148, 163, 184, 0.45)',
    textColor: '#eceef2',
    mutedTextColor: '#a1a8b5',
  );

  /// Default light theme matching the web workspace.
  static const GraphTheme light = GraphTheme(
    background: '#f8f8f7',
    surface: '#ffffff',
    gridColor: 'rgba(24, 24, 27, 0.09)',
    axisColor: 'rgba(24, 24, 27, 0.32)',
    textColor: '#18181b',
    mutedTextColor: '#52525b',
  );

  /// Canvas background color.
  final String background;

  /// Elevated HUD/surface color.
  final String surface;

  /// Minor/major grid line color.
  final String gridColor;

  /// Primary axis line color.
  final String axisColor;

  /// Primary label text color.
  final String textColor;

  /// Secondary/muted text color.
  final String mutedTextColor;
}

const List<({int r, int g, int b})> _viridisStops = [
  (r: 68, g: 1, b: 84),
  (r: 59, g: 82, b: 139),
  (r: 33, g: 145, b: 140),
  (r: 94, g: 201, b: 98),
  (r: 253, g: 231, b: 37),
];

const List<({int r, int g, int b})> _plasmaStops = [
  (r: 13, g: 8, b: 135),
  (r: 126, g: 3, b: 168),
  (r: 204, g: 71, b: 120),
  (r: 248, g: 149, b: 64),
  (r: 240, g: 249, b: 33),
];

const List<({int r, int g, int b})> _infernoStops = [
  (r: 0, g: 0, b: 4),
  (r: 87, g: 16, b: 110),
  (r: 188, g: 55, b: 84),
  (r: 249, g: 142, b: 9),
  (r: 252, g: 255, b: 164),
];

const List<({int r, int g, int b})> _coolwarmStops = [
  (r: 59, g: 76, b: 192),
  (r: 141, g: 176, b: 254),
  (r: 221, g: 221, b: 221),
  (r: 244, g: 152, b: 122),
  (r: 180, g: 4, b: 38),
];

const Map<String, ({int r, int g, int b})> _namedColors = {
  'black': (r: 0, g: 0, b: 0),
  'white': (r: 255, g: 255, b: 255),
  'red': (r: 239, g: 68, b: 68),
  'green': (r: 34, g: 197, b: 94),
  'blue': (r: 59, g: 130, b: 246),
  'yellow': (r: 234, g: 179, b: 8),
  'orange': (r: 249, g: 115, b: 22),
  'purple': (r: 168, g: 85, b: 247),
  'violet': (r: 139, g: 92, b: 246),
  'cyan': (r: 6, g: 182, b: 212),
  'magenta': (r: 217, g: 70, b: 239),
  'pink': (r: 236, g: 72, b: 153),
  'gray': (r: 148, g: 163, b: 184),
  'grey': (r: 148, g: 163, b: 184),
  'teal': (r: 20, g: 184, b: 166),
  'indigo': (r: 99, g: 102, b: 241),
  'amber': (r: 245, g: 158, b: 11),
  'emerald': (r: 16, g: 185, b: 129),
  'rose': (r: 244, g: 63, b: 94),
  'slate': (r: 100, g: 116, b: 139),
};

/// Parses a CSS hex (`#rgb`, `#rrggbb`), `rgb(...)`/`rgba(...)`, or common
/// named color into normalized RGB floats in `[0, 1]`.
///
/// Falls back to [fallback] (slate-blue) if [cssColor] cannot be parsed.
({double r, double g, double b}) parseColorToRgb(
  String? cssColor, {
  ({double r, double g, double b}) fallback = (r: 0.376, g: 0.647, b: 0.980),
}) {
  if (cssColor == null) return fallback;
  final s = cssColor.trim().toLowerCase();
  if (s.isEmpty) return fallback;
  final named = _namedColors[s];
  if (named != null) {
    return (r: named.r / 255.0, g: named.g / 255.0, b: named.b / 255.0);
  }
  if (s.startsWith('#')) {
    final hex = s.substring(1);
    if (hex.length == 3) {
      final r = int.tryParse('${hex[0]}${hex[0]}', radix: 16);
      final g = int.tryParse('${hex[1]}${hex[1]}', radix: 16);
      final b = int.tryParse('${hex[2]}${hex[2]}', radix: 16);
      if (r != null && g != null && b != null) {
        return (r: r / 255.0, g: g / 255.0, b: b / 255.0);
      }
    } else if (hex.length == 6 || hex.length == 8) {
      final r = int.tryParse(hex.substring(0, 2), radix: 16);
      final g = int.tryParse(hex.substring(2, 4), radix: 16);
      final b = int.tryParse(hex.substring(4, 6), radix: 16);
      if (r != null && g != null && b != null) {
        return (r: r / 255.0, g: g / 255.0, b: b / 255.0);
      }
    }
  }
  if (s.startsWith('rgb')) {
    final open = s.indexOf('(');
    final close = s.lastIndexOf(')');
    if (open >= 0 && close > open) {
      final parts = s.substring(open + 1, close).split(',');
      if (parts.length >= 3) {
        final r = double.tryParse(parts[0].trim());
        final g = double.tryParse(parts[1].trim());
        final b = double.tryParse(parts[2].trim());
        if (r != null && g != null && b != null) {
          return (
            r: (r / 255.0).clamp(0.0, 1.0),
            g: (g / 255.0).clamp(0.0, 1.0),
            b: (b / 255.0).clamp(0.0, 1.0),
          );
        }
      }
    }
  }
  return fallback;
}

/// Computes normalized `[0, 1]` range `(min, span)` for finite entries in [values].
({double min, double span})? finiteValueRange(List<double>? values) {
  if (values == null || values.isEmpty) return null;
  var lo = double.infinity;
  var hi = double.negativeInfinity;
  for (final v in values) {
    if (!v.isFinite) continue;
    if (v < lo) lo = v;
    if (v > hi) hi = v;
  }
  if (!lo.isFinite) return null;
  return (min: lo, span: hi > lo ? hi - lo : 1.0);
}

({int r, int g, int b, int a}) _sampleStops(
  double t,
  List<({int r, int g, int b})> stops,
) {
  final scaled = t * (stops.length - 1);
  final idx = scaled.floor().clamp(0, stops.length - 2);
  final frac = scaled - idx;
  final a = stops[idx];
  final b = stops[idx + 1];
  return (
    r: (a.r + (b.r - a.r) * frac).round().clamp(0, 255),
    g: (a.g + (b.g - a.g) * frac).round().clamp(0, 255),
    b: (a.b + (b.b - a.b) * frac).round().clamp(0, 255),
    a: 255,
  );
}

({int r, int g, int b, int a}) _samplePhase(double t) {
  final angle = t * 2.0 * math.pi;
  final r = (0.5 + 0.45 * math.cos(angle)).clamp(0.0, 1.0);
  final g = (0.5 + 0.45 * math.cos(angle - 2.0 * math.pi / 3.0)).clamp(
    0.0,
    1.0,
  );
  final b = (0.5 + 0.45 * math.cos(angle + 2.0 * math.pi / 3.0)).clamp(
    0.0,
    1.0,
  );
  return (
    r: (r * 255).round(),
    g: (g * 255).round(),
    b: (b * 255).round(),
    a: 255,
  );
}
