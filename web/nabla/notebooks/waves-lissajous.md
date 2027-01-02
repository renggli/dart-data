---
title: Harmonic Waves, Beats & Lissajous Figures
description: Interactive wave quadrature, acoustic beat envelopes, Lissajous phase ellipses, rational-ratio Lissajous knots, and 2D standing membrane waves.
---

# Harmonic Waves, Beats & Lissajous Figures

Superposing simple harmonic oscillations $A \sin(\omega t + \phi)$ produces quadrature phase pairs, acoustic beats, closed Lissajous knots, and 2D standing membrane waves.

## Interactive Harmonic Wave & Quadrature

Adjust amplitude $a$, angular frequency $\omega$, and phase shift $b$ above the live symbolic derivative readout and quadrature plot showing the wave alongside its 90°-shifted cosine partner:

```math
a := slider(0.2..2, initial: 1, step: 0.1, label: 'Amplitude a');
w := slider(1..8, initial: 2, step: 0.5, label: 'Frequency ω');
b := input(pi / 4, label: 'Phase shift b')
```

Wave $f(x)$ = {{a * sin(w * x + b)}}, instantaneous slope $\frac{df}{dx}$ = {{derivative(a * sin(w * x + b), x)}}.

```math
plot(
  [
    curve(a * sin(w * x + b), label: 'a·sin(ωx + b)', color: '#3b82f6'),
    curve(a * cos(w * x + b), label: 'a·cos(ωx + b)', dashed: true, color: '#10b981')
  ],
  x: -pi..pi,
  y: -2.2..2.2,
  title: 'Harmonic Wave & 90° Quadrature Partner',
  height: 380
)
```

## Acoustic Beat Interference

Adding two unit-amplitude waves at nearby frequencies $f_1$ and $f_2$ obeys the exact trigonometric product-to-sum identity:

$$
\sin(f_1 x) + \sin(f_2 x) = 2 \cos\left(\frac{f_2 - f_1}{2} x\right) \sin\left(\frac{f_1 + f_2}{2} x\right)
$$

Tune $f_1$ and $f_2$ to see how the slow beat envelope stretches longer as the two frequencies converge:

```math
f1 := slider(6..14, initial: 10, step: 0.5, label: 'Frequency f₁');
f2 := slider(6..14, initial: 11, step: 0.5, label: 'Frequency f₂')
```

```math
plot(
  [
    curve(sin(f1 * x) + sin(f2 * x), label: 'Beat wave', color: '#3b82f6'),
    curve(2 * cos((f2 - f1) * x / 2), label: '+Envelope', dashed: true, color: '#94a3b8'),
    curve(-2 * cos((f2 - f1) * x / 2), label: '−Envelope', dashed: true, color: '#94a3b8')
  ],
  x: 0..4*pi,
  y: -2.2..2.2,
  title: 'Acoustic Beat Modulation & Envelope',
  height: 400
)
```

## Lissajous Phase Ellipses

When two perpendicular oscillators share the same frequency with relative phase shift $\phi$, the trajectory `(rₓ·cos(t), cos(t + φ))` traces an ellipse. Adjust horizontal amplitude $r_x$ and sweep $\phi$ from $0$ through $\pi / 2$ to $\pi$ to watch the degenerate diagonal line open into a tilted ellipse, reach a circle (when $r_x = 1$), and collapse onto the opposite diagonal:

```math
rx := slider(0.4..2, initial: 1, step: 0.1, label: 'Horizontal amplitude rₓ');
phi := slider(0..pi, initial: 0.785, step: 0.05, label: 'Phase shift φ')
```

```math
plot(parametric([rx * cos(t), cos(t + phi)], t, range: 0..2*pi), title: 'Lissajous Phase Ellipse', height: 460)
```

## Rational-Ratio Lissajous Knots

When the horizontal and vertical frequencies stand in an integer ratio `p : q`, the curve closes into an intricate Lissajous knot with $p$ horizontal lobes and $q$ vertical lobes. Vary $p$, $q$, and phase $\delta$:

```math
p := slider(1..7, initial: 3, step: 1, label: 'x-frequency p');
q := slider(1..7, initial: 4, step: 1, label: 'y-frequency q');
delta := slider(0..pi/2, initial: 0.5, step: 0.05, label: 'Phase offset δ')
```

```math
plot(parametric([sin(p * t + delta), sin(q * t)], t, range: 0..2*pi), title: 'Harmonic Lissajous Knot (p : q)', height: 500)
```

Setting $\delta = 0$ folds ratios with common factors (like `3 : 6` or `2 : 4`) back on themselves into open arcs, while shifting $\delta$ inflates them into full braided loops.

## 2D Standing Membrane Modes

Extending harmonic waves to two spatial dimensions on a clamped rectangular drumhead `[0, π] × [0, π]` produces standing eigenmodes $\sin(m x) \sin(n y)$ partitioned by $m - 1$ vertical and $n - 1$ horizontal nodal lines:

```math
m := slider(1..5, initial: 2, step: 1, label: 'x-mode m');
n := slider(1..5, initial: 3, step: 1, label: 'y-mode n')
```

```math
plot3D(
  [
    surface(sin(m * x) * sin(n * y), [x, y], colormap: 'coolwarm', label: 'Membrane mode'),
    plane(z = 0, opacity: 0.28, color: '#94a3b8', label: 'Nodal plane z = 0')
  ],
  x: 0..pi,
  y: 0..pi,
  z: -1.1..1.1,
  title: '2D Clamped Rectangular Membrane Mode (m, n)',
  height: 440
)
```
