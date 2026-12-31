# Fourier Series & the Gibbs Phenomenon

Joseph Fourier showed that virtually any $2 * pi$-periodic waveform — even one with sharp jump discontinuities — decomposes into an infinite superposition of pure sine and cosine harmonics:

$$
S_N(x) = \sum_{k=1}^{N} (a_k \cos(k x) + b_k \sin(k x))
$$

How smoothly a periodic function behaves directly dictates how fast its harmonic amplitudes decay and whether partial sums overshoot at corners and jumps.

## 1. Exact Harmonic Orthogonality

Fourier coefficients isolate cleanly because distinct sine and cosine modes are mutually orthogonal over a full period `[0, 2π]`:

```math
orthoCross := integrate(sin(2 * x) * sin(3 * x), x, 0..2*pi)
```

```math
orthoSelf := integrate(sin(3 * x)^2, x, 0..2*pi)
```

```math
orthoSinCos := integrate(sin(3 * x) * cos(3 * x), x, 0..2*pi)
```

Here $\int_0^{2 \pi} \sin(2 x) \sin(3 x) \, dx$ = {{orthoCross}}, $\int_0^{2 \pi} \sin(3 x) \cos(3 x) \, dx$ = {{orthoSinCos}}, and every squared harmonic normalizes to $\int_0^{2 \pi} \sin(3 x)^2 \, dx$ = {{orthoSelf}}.

## 2. Square-Wave Partial Sums & Gibbs Overshoot

An odd square wave jumping between $-1$ and $+1$ contains only odd sine harmonics with slow $1 / (2 k - 1)$ amplitude decay:

$$
S_N(x) = \sum_{k=1}^{N} \frac{4}{\pi} \frac{\sin((2 k - 1) x)}{2 k - 1}
$$

Sweep the number of odd harmonics $N$ directly above the graph to watch the flat plateaus lock onto `±1` while sharp **Gibbs horns** squeeze toward $x = 0$ and `x = ±π` — yet never shrink below a permanent ≈ `9%` overshoot:

```math
N := slider(1..15, default: 5, step: 1, label: 'odd harmonics N')
```

```math
plot(sum((4 / pi) * sin((2 * k - 1) * x) / (2 * k - 1), k, 1..N), x, x: -pi..pi, y: -1.35..1.35, title: 'Square-Wave Partial Sum Sₙ(x) & Gibbs Overshoot', height: 420)
```

## 3. Smoothness vs. Convergence: Square, Sawtooth & Triangle Waves

Compare how discontinuity governs harmonic convergence by sweeping the harmonic count $M$ directly above three overlaid periodic waveforms:
- **Square wave** ($1 / (2 k - 1)$ decay): jumps at $0$ and `±π` produce visible Gibbs ringing
- **Sawtooth wave** ($1 / k$ alternating decay): jump at `±π` produces asymmetric ringing
- **Triangle wave** ($1 / (2 k - 1)^2$ alternating decay): continuous everywhere, hugging the piecewise-linear roof with zero overshoot

```math
M := slider(1..9, default: 5, step: 1, label: 'harmonics M')
```

```math
plot([
  sum((4 / pi) * sin((2 * k - 1) * x) / (2 * k - 1), k, 1..M),
  sum((2 / pi) * (-1)^(k + 1) * sin(k * x) / k, k, 1..M),
  sum((8 / pi^2) * (-1)^(k - 1) * sin((2 * k - 1) * x) / (2 * k - 1)^2, k, 1..M)
], x, x: -pi..pi, y: -1.35..1.35, title: 'M-Harmonic Square, Sawtooth & Triangle Synthesis', height: 420)
```

## 4. Parseval's Theorem & Energy Conservation

By **Parseval's identity**, the average squared energy of a periodic wave in the time domain equals the sum of squared amplitudes across all frequency harmonics. For the unit square wave ($abs(f(x)) = 1$ everywhere), total mean-square energy is $1$, which forces the sum of odd inverse squares to satisfy:

```math
oddSum := sum(1 / (2 * k + 1)^2, k, 0..infinity)
```

```math
parsevalEnergy := simplify((8 / pi^2) * oddSum)
```

The infinite odd harmonic series sums to {{oddSum}}, so multiplying by $8 / pi^2$ gives {{parsevalEnergy}} — confirming exact conservation of energy between time and frequency domains.
