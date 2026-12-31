# Fourier Synthesis & Wave Interference

Approximate a $2 * pi$-periodic odd square wave via odd harmonics:

$$
S_N(x) = \sum_{k=1}^{N} \frac{4}{\pi} \frac{\sin((2 k - 1) x)}{2 k - 1}
$$

```math
sq3(x) := (4 / pi) * (sin(x) + sin(3*x)/3 + sin(5*x)/5)
```

```math
sq5(x) := sq3(x) + (4 / pi) * (sin(7*x)/7 + sin(9*x)/9)
```

Plot the progressive Fourier partial sums over `-pi..pi` to observe the characteristic Gibbs overshoot near discontinuities:

```math
plot([4/pi * sin(x), sq3(x), sq5(x)], x, x: -pi..pi, title: 'Fourier Square-Wave Partial Sums')
```

Verify exact Fourier harmonic orthogonality $\int_0^{2 \pi} \sin(2 x) \sin(3 x) \, dx = 0$ over `0..2*pi`:

```math
integrate(sin(2 * x) * sin(3 * x), x, 0..2*pi)
```

```math
integrate(sin(3 * x)^2, x, 0..2*pi)
```

## Interactive Beat Interference

Tune nearby wave frequencies $f_1$ and $f_2$ to see amplitude modulation beats within `±2 * cos((f2 - f1) * x / 2)`:

```math
f1 := slider(6..14, default: 10, step: 0.5, label: 'frequency f₁');
f2 := slider(6..14, default: 11, step: 0.5, label: 'frequency f₂');
```

```math
plot([sin(f1 * x) + sin(f2 * x), 2 * cos((f2 - f1) * x / 2), -2 * cos((f2 - f1) * x / 2)], x, x: 0..4*pi, title: 'Acoustic Beat Modulation')
```

## 2D Standing Drumhead Mode

Select integer eigenmode numbers `(m, n)` to visualize a clamped rectangular membrane in 3D:

```math
m := slider(1..5, default: 2, step: 1, label: 'mode m');
n := slider(1..5, default: 3, step: 1, label: 'mode n');
```

```math
plot3d(sin(m * x) * sin(n * y), x, y, x: 0..pi, y: 0..pi, title: '2D Standing Membrane Mode (m, n)')
```

## Discrete Fourier Transform (FFT & IFFT)

When a continuous wave is sampled at `N = 8` equally spaced points over a period, the Fast Fourier Transform (`fft`) converts time-domain samples into complex frequency bins. A pure oscillation completing `2` cycles across `8` samples concentrates all of its energy into bins `2` and `6` (its conjugate pair), and `ifft` recovers the original signal exactly:

```math
grid := linspace(0..1, 8)
```

```math
signal := [1, 0, -1, 0, 1, 0, -1, 0]
```

```math
spec := fft(signal)
```

```math
spec[2]
```

```math
ifft(spec)
```

The dominant positive-frequency component sits at bin `2` with value {{spec[2]}}, matching `N / 2 = 4` times the unit cosine amplitude.

## Digital Filtering & Power Spectral Density

Combine a slow `±1` wave with a `±0.5` high-frequency Nyquist ripple across `16` samples, design a 2nd-order low-pass Butterworth IIR filter (`butterworth`) and a 9-tap windowed-sinc FIR filter (`fir`), apply zero-phase and causal `filter` passes to strip the ripple, and inspect both spectral peaks via Welch power spectral density (`psd`):

```math
noisy := [1.5, 0.5, 1.5, 0.5, 1.5, 0.5, 1.5, 0.5, -0.5, -1.5, -0.5, -1.5, -0.5, -1.5, -0.5, -1.5]
```

```math
bw := butterworth(2, 0.25)
```

```math
h := fir(9, 0.3, window: 'hamming')
```

```math
filter(bw, noisy, zeroPhase: true)
```

```math
filter(h, noisy)
```

```math
psd(noisy, sampleRate: 16, segmentLength: 8)
```
