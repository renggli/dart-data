# Discrete Fourier Transform & Digital Filtering

Real-world sensors record signals at discrete sampling instants `x₀, x₁, ..., x_{N-1}`. The **Fast Fourier Transform** (`fft`) maps a time-domain sample vector into complex frequency bins, enabling spectral power estimation (`psd`) and digital low-pass filtering with IIR (`butterworth`) and windowed-sinc FIR (`fir`) filters.

## 1. Discrete Spectrum & Exact FFT Inversion

Sample a pure cosine wave completing exactly $2$ cycles across $N = 8$ equally spaced points. Its entire spectral energy concentrates into bin $2$ and its complex-conjugate mirror at bin $N - 2 = 6$, and `ifft` recovers the original samples identically:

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

The positive-frequency peak at bin `2` equals {{spec[2]}}, matching $N / 2 = 4$ times the unit cosine amplitude.

## 2. Separating Signal from High-Frequency Ripple

Construct a 16-sample composite waveform combining a slow `±1` square-like carrier with a `±0.5` Nyquist alternating ripple, inspect the raw time-domain samples, and locate both spectral components via Welch's Power Spectral Density (`psd`):

```math
idx := linspace(0..15, 16)
```

```math
noisy := [1.5, 0.5, 1.5, 0.5, 1.5, 0.5, 1.5, 0.5, -0.5, -1.5, -0.5, -1.5, -0.5, -1.5, -0.5, -1.5]
```

```math
scatter(idx, noisy, title: 'Raw 16-Sample Signal with Nyquist Ripple', height: 360)
```

```math
psd(noisy, sampleRate: 16, segmentLength: 8)
```

## 3. Interactive Butterworth IIR Low-Pass Filtering

A **Butterworth** IIR filter achieves a maximally flat passband below its normalized cutoff frequency $f_c$ in `(0, 0.5)`. Applying `filter(..., zeroPhase: true)` runs the filter forward and backward to cancel phase delay completely. Sweep the cutoff frequency $f_c$ and order directly above the filter coefficients and denoised waveform:

```math
fc := slider(0.1..0.45, default: 0.25, step: 0.05, label: 'cutoff frequency fc');
ord := slider(1..4, default: 2, step: 1, label: 'Butterworth order');
```

```math
bw := butterworth(ord, fc)
```

```math
cleanBw := filter(bw, noisy, zeroPhase: true)
```

```math
scatter(idx, cleanBw, title: 'Zero-Phase Butterworth Filtered Signal', height: 360)
```

Lower $f_c$ aggressively removes the high-frequency ripple while smoothing the step transition; raising $f_c$ near $0.45$ lets the ripple bleed back through.

## 4. Windowed-Sinc FIR Filter Design

Unlike recursive IIR filters, a symmetric **Finite Impulse Response** (`fir`) filter is unconditionally stable and guarantees exact linear phase (constant group delay). Switch window shapes (`hamming`, `hann`, `blackman`) directly above the 9-tap impulse response and filtered output:

```math
win := select(['hamming', 'hann', 'blackman'], default: 0, label: 'FIR window')
```

```math
h := fir(9, 0.3, window: win)
```

```math
cleanFir := filter(h, noisy)
```

```math
scatter(idx, cleanFir, title: 'Causal 9-Tap Windowed-Sinc FIR Filtered Signal', height: 360)
```

Notice the slight rightward shift compared to the zero-phase Butterworth output — that exact `(9 - 1) / 2 = 4`-sample delay is the linear-phase group delay of a causal 9-tap symmetric FIR kernel.
