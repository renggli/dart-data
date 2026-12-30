# Interactive Wave & Formula Explorer

Adjust any slider or formula input below — dependent formulas, prose interpolations, and graphs update directly underneath.

## Harmonic Wave & Quadrature

```math
a := slider(-2..2, default: 1, step: 0.1, label: 'amplitude a');
w := slider(1..8, default: 2, step: 0.5, label: 'frequency w');
b := input(pi / 4, label: 'phase shift b');
```

Wave $f(x)$ = {{a * sin(w * x + b)}}, derivative = {{diff(a * sin(w * x + b), x)}}.

```math
plot([a * sin(w * x + b), a * cos(w * x + b)], x, x: -pi..pi, title: 'Harmonic Wave & Quadrature')
```

## Lissajous Phase Ellipse

```math
phi := slider(0..pi, default: 0.785, step: 0.05, label: 'phase shift φ')
```

```math
parametric(a * cos(w * t), cos(w * t + phi), t, t: 0..2*pi, title: 'Lissajous Phase Ellipse')
```
