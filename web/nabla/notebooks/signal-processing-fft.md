---
title: Discrete Fourier Transform & Digital Filtering
description: Discrete FFT/IFFT round-trips, Welch power spectral density, interactive zero-phase Butterworth IIR filtering, and windowed-sinc FIR filter design.
---

# Discrete Fourier Transform & Digital Filtering

Real-world sensors record signals at discrete sampling instants `x₀, x₁, ..., x_{N-1}`. The **Fast Fourier Transform** (`fft`) maps a time-domain sample vector into complex frequency bins, enabling spectral power estimation (`welchPsd`) and digital low-pass filtering with IIR (`designButterworth`) and windowed-sinc FIR (`designFir`) filters.

## Discrete Spectrum & Exact FFT Inversion

Sample a pure cosine wave completing exactly $2$ cycles across $N = 8$ equally spaced points. Its entire spectral energy concentrates into bin $2$ and its complex-conjugate mirror at bin $N - 2 = 6$, and `ifft` recovers the original samples identically:

```math
signal := [1, 0, -1, 0, 1, 0, -1, 0]
```

```math
spec := fft(signal)
```

```math
ifft(spec)
```

The positive-frequency peak at bin `2` equals {{spec[2]}}, matching $N / 2 = 4$ times the unit cosine amplitude.

## Separating Signal from High-Frequency Ripple

Construct a 16-sample composite waveform combining a slow `±1` square-like carrier with a `±0.5` Nyquist alternating ripple, inspect the raw time-domain samples, and locate both spectral components via Welch's Power Spectral Density (`welchPsd`):

```math
idx := linearSpaced(0..15, 16);
noisy := [1.5, 0.5, 1.5, 0.5, 1.5, 0.5, 1.5, 0.5, -0.5, -1.5, -0.5, -1.5, -0.5, -1.5, -0.5, -1.5]
```

```math
plot(
  [
    line(idx, noisy, color: '#94a3b8', label: 'Waveform'),
    scatter(idx, noisy, color: '#3b82f6', size: 5, label: 'Samples')
  ],
  x: 0..15,
  title: 'Raw 16-Sample Signal with Nyquist Ripple',
  height: 360
)
```

```math
welchPsd(noisy, sampleRate: 16, segmentLength: 8)
```

## Interactive Butterworth IIR Low-Pass Filtering

A **Butterworth** IIR filter achieves a maximally flat passband below its normalized cutoff frequency $f_c$ in `(0, 0.5)`. Applying `filterSignal(..., zeroPhase: true)` runs the filter forward and backward to cancel phase delay completely. Sweep the cutoff frequency and order below:

```math
fc := slider(0.1..0.45, initial: 0.25, step: 0.05, label: 'Cutoff frequency');
ord := slider(1..4, initial: 2, step: 1, label: 'Butterworth order')
```

```math
bw := designButterworth(ord, fc);
cleanBw := filterSignal(bw, noisy, zeroPhase: true)
```

```math
plot(
  [
    line(idx, noisy, dashed: true, color: '#94a3b8', label: 'Raw signal'),
    line(idx, cleanBw, color: '#3b82f6', width: 2.5, label: 'Butterworth (zero-phase)'),
    scatter(idx, cleanBw, color: '#3b82f6', size: 4.5, label: 'Filtered samples')
  ],
  x: 0..15,
  title: 'Zero-Phase Butterworth Low-Pass Filtering',
  height: 360
)
```

Lower cutoff frequencies aggressively suppress the Nyquist ripple while smoothing the step transition; raising $f_c$ near $0.45$ lets the ripple bleed back through.

## Windowed-Sinc FIR Filter Design

Unlike recursive IIR filters, a symmetric **Finite Impulse Response** (`designFir`) filter is unconditionally stable and guarantees exact linear phase (constant group delay). Switch window shapes below to inspect the 9-tap impulse response and causal filtered output:

```math
win := select(['hamming', 'hann', 'blackman'], labels: ['Hamming', 'Hann', 'Blackman'], style: 'segmented', initial: 0, label: 'FIR window')
```

```math
h := designFir(9, 0.3, window: win);
cleanFir := filterSignal(h, noisy)
```

```math
plot(
  [
    line(idx, noisy, dashed: true, color: '#94a3b8', label: 'Raw signal'),
    line(idx, cleanFir, color: '#10b981', width: 2.5, label: '9-tap FIR'),
    scatter(idx, cleanFir, color: '#10b981', size: 4.5, label: 'Filtered samples')
  ],
  x: 0..15,
  title: 'Causal 9-Tap Windowed-Sinc FIR Filtering',
  height: 360
)
```

Notice the rightward shift compared to the zero-phase Butterworth output. That exact `(9 - 1) / 2 = 4`-sample delay is the linear-phase group delay of a causal 9-tap symmetric FIR kernel.
