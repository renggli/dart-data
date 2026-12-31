# The Riemann Zeta Function

For $s > 1$, the Riemann zeta function $zeta(s) = 1 + 2^(-s) + 3^(-s) + 4^(-s)$ (summed over all $n >= 1$) extends meromorphically across the complex plane with a single simple pole at $s = 1$.

## 1. The Basel Problem & Even Integers

Euler proved that all even positive integers evaluate to rational multiples of powers of $pi$, whereas odd integers such as Apery's constant $zeta(3)$ are evaluated numerically:

```math
zeta(2)
```

```math
zeta(4)
```

```math
zeta(6)
```

```math
zeta(8)
```

```math
approx(zeta(3))
```

Exact values: $zeta(2)$ = {{r[1]}}, $zeta(4)$ = {{r[2]}}, $zeta(6)$ = {{r[3]}}, $zeta(8)$ = {{r[4]}}, and numerically $zeta(3)$ ≈ {{r[5]}}.

## 2. Analytic Continuation & Trivial Zeros

Across Riemann's functional reflection equation, negative integers map cleanly to rational Bernoulli values, vanishing at all negative even integers:

```math
zeta(0)
```

```math
zeta(-1)
```

```math
zeta(-2)
```

```math
zeta(-3)
```

```math
zeta(-5)
```

Thus $zeta(0)$ = {{r[6]}}, Ramanujan's regularized sum `1 + 2 + 3 + 4 + ...` gives $zeta(-1)$ = {{r[7]}}, the first trivial zero sits at $zeta(-2)$ = {{r[8]}}, while $zeta(-3)$ = {{r[9]}} and $zeta(-5)$ = {{r[10]}}.

## 3. Infinite Series, Mellin Integral & Numerical Verification

Define the Bose-Einstein integrand $bose(x) = x / (exp(x) - 1)$ once so both Dirichlet summation and Mellin integration agree with $zeta(2)$ = {{r[1]}} and $zeta(4)$ = {{r[2]}}:

```math
bose(x) := x / (exp(x) - 1)
```

```math
sum(1 / n^2, n, 1..infinity)
```

```math
sum(1 / n^4, n, 1..infinity)
```

```math
integrate(bose(x), x, 0..infinity)
```

```math
nintegrate(bose(x), x, 0.0001..25)
```

Symbolic Mellin integration returns {{r[14]}} alongside adaptive quadrature {{r[15]}}.

## 4. Parametric Spirals Along the Critical Strip

Sweep $sigma$ across the critical strip `0..1` (defaulting to the critical line `Re(s) = 1/2`) via $zline(t) = zeta(sigma + i*t)$ to explore how the trajectory `(Re ζ(σ + it), Im ζ(σ + it))` spirals through the complex plane. Along `Re(s) = 1/2`, every loop passing through the origin marks a non-trivial zero of the Riemann hypothesis:

```math
sigma := slider(0..1, default: 0.5, step: 0.01, label: 'real part σ')
```

```math
parametric(re(zeta(sigma + i*t)), im(zeta(sigma + i*t)), t, t: 0..34, title: 'ζ(σ + it) Critical-Strip Spiral (t: 0..34)', height: 600)
```

Plotting $re(zeta(sigma + i*t))$, $im(zeta(sigma + i*t))$, and $abs(zeta(sigma + i*t))$ against $t$ pinpoints the simultaneous zero crossings at $t$ ≈ 14.135, 21.022, 25.011, and 30.425 when $sigma = 0.5$:

```math
plot([re(zeta(sigma + i*t)), im(zeta(sigma + i*t)), abs(zeta(sigma + i*t))], t, x: 0..34, title: 'Re, Im & |ζ(σ + it)| Along Re(s) = σ', height: 400)
```

## 5. Complex Plane & The Critical Strip

In domain coloring (where hue encodes phase angle $arg(\zeta(z))$, brightness encodes modulus $abs(\zeta(z))$, and contour rings mark powers of $2$), zeros appear as counterclockwise rainbow phase vortices converging on black points — such as the trivial zeros at negative even integers and the first three non-trivial zeros along `Re(z) = 1/2` — while the pole at $z = 1$ flares bright white:

```math
plotcomplex(zeta(z), z, re: -6..4, im: -26..26, title: 'Complex Domain Coloring of ζ(z)', height: 600)
```

Verify the first two non-trivial zeros numerically:

```math
zeta(0.5 + 14.1347251417*i)
```

```math
zeta(0.5 + 21.0220396388*i)
```

## 6. 3D Analytic Modulus Landscape

Finally, view the modulus landscape $abs(zeta(z))$ colored by phase angle across the pole and critical strip:

```math
plotcomplex3d(zeta(z), z, re: -3..3, im: -16..16, title: 'Analytic Landscape |ζ(z)|', height: 400)
```
