# Harmonic Waves, Beats & Lissajous Figures

Superposing simple harmonic oscillations $A * sin(omega * t + phi)$ produces an extraordinary range of acoustic and geometric phenomena — from quadrature phase pairs and slow acoustic beats to closed Lissajous knots and 2D standing membrane waves.

## 1. Interactive Harmonic Wave & Quadrature

Adjust amplitude $a$, angular frequency $omega$, and phase shift $b$ directly above the symbolic derivative readout and quadrature plot showing the wave alongside its 90°-shifted cosine partner:

```math
a := slider(0.2..2, default: 1, step: 0.1, label: 'amplitude a');
w := slider(1..8, default: 2, step: 0.5, label: 'frequency ω');
b := input(pi / 4, label: 'phase shift b');
```

Wave $f(x)$ = {{a * sin(w * x + b)}}, instantaneous slope $\frac{df}{dx}$ = {{diff(a * sin(w * x + b), x)}}.

```math
plot([a * sin(w * x + b), a * cos(w * x + b)], x, x: -pi..pi, y: -2.2..2.2, title: 'Harmonic Wave & 90° Quadrature Partner', height: 380)
```

## 2. Acoustic Beat Interference

Adding two unit-amplitude waves at nearby frequencies $f_1$ and $f_2$ obeys the exact trigonometric product-to-sum identity:

$$
\sin(f_1 x) + \sin(f_2 x) = 2 \cos\left(\frac{f_2 - f_1}{2} x\right) \sin\left(\frac{f_1 + f_2}{2} x\right)
$$

Tune $f_1$ and $f_2$ directly above the waveform to see how the slow beat envelope `±2 cos((f₂ - f₁)x / 2)` stretches longer as the two frequencies converge:

```math
f1 := slider(6..14, default: 10, step: 0.5, label: 'frequency f₁');
f2 := slider(6..14, default: 11, step: 0.5, label: 'frequency f₂');
```

```math
plot([sin(f1 * x) + sin(f2 * x), 2 * cos((f2 - f1) * x / 2), -2 * cos((f2 - f1) * x / 2)], x, x: 0..4*pi, y: -2.2..2.2, title: 'Acoustic Beat Modulation & Envelope', height: 400)
```

## 3. Lissajous Phase Ellipses

When two perpendicular oscillators share the same frequency with relative phase shift $phi$, the resulting trajectory `(rₓ·cos(t), cos(t + φ))` traces an ellipse. Adjust horizontal amplitude $r_x$ and sweep $phi$ from $0$ through $pi / 2$ to $pi$ directly above the plot to watch the degenerate diagonal line open into a tilted ellipse, reach a circle (when $r_x = 1$), and collapse onto the opposite diagonal:

```math
rx := slider(0.4..2, default: 1, step: 0.1, label: 'x-amplitude rₓ');
phi := slider(0..pi, default: 0.785, step: 0.05, label: 'phase shift φ');
```

```math
parametric(rx * cos(t), cos(t + phi), t, t: 0..2*pi, title: 'Lissajous Phase Ellipse', height: 460)
```

## 4. Rational-Ratio Lissajous Knots

When the horizontal and vertical frequencies stand in an integer ratio `p : q`, the curve closes into an intricate Lissajous knot with $p$ horizontal lobes and $q$ vertical lobes. Vary $p$, $q$, and phase $delta$ directly above the knot:

```math
p := slider(1..7, default: 3, step: 1, label: 'x-frequency p');
q := slider(1..7, default: 4, step: 1, label: 'y-frequency q');
delta := slider(0..pi/2, default: 0.5, step: 0.05, label: 'phase offset δ');
```

```math
parametric(sin(p * t + delta), sin(q * t), t, t: 0..2*pi, title: 'Harmonic Lissajous Knot (p : q)', height: 500)
```

Notice that setting $delta = 0$ folds certain ratios (like `3 : 6` or `2 : 4`) back on themselves into open arcs, while shifting $delta$ inflates them into full braided loops.

## 5. 2D Standing Membrane Modes

Extending harmonic waves to two spatial dimensions on a clamped rectangular drumhead `[0, π] × [0, π]` produces standing eigenmodes $sin(m * x) * sin(n * y)$ partitioned by $m - 1$ vertical and $n - 1$ horizontal nodal lines:

```math
m := slider(1..5, default: 2, step: 1, label: 'x-mode m');
n := slider(1..5, default: 3, step: 1, label: 'y-mode n');
```

```math
plot3d(sin(m * x) * sin(n * y), x, y, x: 0..pi, y: 0..pi, title: '2D Clamped Rectangular Membrane Mode (m, n)', height: 420)
```
