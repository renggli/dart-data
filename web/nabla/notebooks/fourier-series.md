---
title: Fourier Series & the Gibbs Phenomenon
description: Harmonic orthogonality, progressive square-wave partial sums and Gibbs overshoot, interactive square/sawtooth/triangle convergence, and Parseval's identity.
---

# Fourier Series & the Gibbs Phenomenon

Joseph Fourier showed that virtually any $2 \pi$-periodic waveform — even one with sharp jump discontinuities — decomposes into an infinite superposition of pure sine and cosine harmonics:

$$
S_N(x) = \sum_{k=1}^{N} (a_k \cos(k x) + b_k \sin(k x))
$$

How smoothly a periodic function behaves directly dictates how fast its harmonic amplitudes decay and whether partial sums overshoot at corners and jumps.

## Exact Harmonic Orthogonality

Fourier coefficients isolate cleanly because distinct sine and cosine modes are mutually orthogonal over a full period `[0, 2π]`, while every squared harmonic normalizes to $\pi$:

```math
integrate(sin(2 * x) * sin(3 * x), x, 0..2*pi)
```

```math
integrate(sin(3 * x) * cos(3 * x), x, 0..2*pi)
```

```math
integrate(sin(3 * x)^2, x, 0..2*pi)
```

## Square-Wave Partial Sums & Gibbs Overshoot

An odd square wave jumping between $-1$ and $+1$ contains only odd sine harmonics with slow $1 / (2 k - 1)$ amplitude decay:

$$
S_N(x) = \sum_{k=1}^{N} \frac{4}{\pi} \frac{\sin((2 k - 1) x)}{2 k - 1}
$$

Sweep the number of odd harmonics $N$ below to watch the flat plateaus lock onto ±1 while sharp **Gibbs horns** squeeze toward $x = 0$ and $x$ = ±$\pi$ — yet never shrink below a permanent ≈ `9%` overshoot:

```math
N := slider(1..15, initial: 5, step: 1, label: 'Odd harmonics N')
```

```math
plot(
  [
    layer(sum((4 / pi) * sin((2 * k - 1) * x) / (2 * k - 1), k, 1..N), label: 'Partial sum Sₙ(x)', color: '#3b82f6'),
    horizontalLine(1, label: '+1 plateau', color: '#94a3b8'),
    horizontalLine(-1, label: '−1 plateau', color: '#94a3b8')
  ],
  x,
  x: -pi..pi,
  y: -1.35..1.35,
  title: 'Square-Wave Partial Sum Sₙ(x) & Gibbs Overshoot',
  height: 420
)
```

## Smoothness vs. Convergence: Square, Sawtooth & Triangle Waves

Compare how discontinuity governs harmonic convergence by sweeping the harmonic count $M$ across three periodic waveforms:
- **Square wave** ($1 / (2 k - 1)$ decay): jumps at $0$ and ±$\pi$ produce visible Gibbs ringing
- **Sawtooth wave** ($1 / k$ alternating decay): jump at ±$\pi$ produces asymmetric ringing
- **Triangle wave** ($1 / (2 k - 1)^2$ alternating decay): continuous everywhere, hugging the piecewise-linear roof with zero overshoot

```math
M := slider(1..9, initial: 5, step: 1, label: 'Harmonics M')
```

```math
plot(
  [
    layer(sum((4 / pi) * sin((2 * k - 1) * x) / (2 * k - 1), k, 1..M), label: 'Square', color: '#3b82f6'),
    layer(sum((2 / pi) * (-1)^(k + 1) * sin(k * x) / k, k, 1..M), label: 'Sawtooth', color: '#f59e0b'),
    layer(sum((8 / pi^2) * (-1)^(k - 1) * sin((2 * k - 1) * x) / (2 * k - 1)^2, k, 1..M), label: 'Triangle', color: '#10b981')
  ],
  x,
  x: -pi..pi,
  y: -1.35..1.35,
  title: 'M-Harmonic Square, Sawtooth & Triangle Synthesis',
  height: 420
)
```

## Parseval's Theorem & Energy Conservation

By **Parseval's identity**, the average squared energy of a periodic wave in the time domain equals the sum of squared amplitudes across all frequency harmonics. For the unit square wave ($abs(f(x)) = 1$ everywhere), total mean-square energy is $1$, which forces the sum of odd inverse squares to satisfy:

```math
oddSum := sum(1 / (2 * k + 1)^2, k, 0..infinity)
```

```math
parsevalEnergy := simplify((8 / pi^2) * oddSum)
```

Multiplying the odd harmonic series {{oddSum}} by $\frac{8}{\pi^2}$ yields {{parsevalEnergy}}, confirming exact energy conservation between time and frequency domains.
