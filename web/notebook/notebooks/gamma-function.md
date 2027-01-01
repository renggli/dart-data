# The Gamma Function & Factorial Continuation

Leonhard Euler extended the discrete factorial $n!$ to all real and complex numbers (except non-positive integers) through the improper integral:

$$
gamma(z) = \int_0^{\infty} t^{z - 1} e^{-t} \, dt
$$

Integration by parts yields the defining recurrence $gamma(z + 1) = z * gamma(z)$, so $gamma(n + 1) = n!$ for every non-negative integer $n$.

## 1. Exact Integer & Half-Integer Values

While integer arguments recover factorials, half-integer arguments connect directly to $sqrt(pi)$ via the Gaussian integral $gamma(1/2) = sqrt(pi)$:

```math
g5 := gamma(5)
```

```math
gHalf := gamma(1/2)
```

```math
gThreeHalf := gamma(3/2)
```

```math
gFiveHalf := gamma(5/2)
```

```math
gThird := approx(gamma(1/3))
```

Exact evaluations give $gamma(5) = 4!$ = {{g5}}, $gamma(1/2)$ = {{gHalf}}, $gamma(3/2)$ = {{gThreeHalf}}, and $gamma(5/2)$ = {{gFiveHalf}}, while $gamma(1/3)$ ≈ {{gThird}}.

## 2. Euler's Reflection Formula & the Beta Function

Two gamma values symmetrically placed around $1/2$ satisfy Euler's reflection identity $gamma(z) * gamma(1 - z) = pi / sin(pi * z)$. Meanwhile, Euler's Beta function links gamma ratios directly to the integral $\int_0^1 t^{a - 1} (1 - t)^{b - 1} \, dt$:

$$
beta(a, b) = \frac{gamma(a) \cdot gamma(b)}{gamma(a + b)}
$$

Sweep positive integers $a$ and $b$ below to verify the exact identity live:

```math
a := slider(1..6, default: 3, step: 1, label: 'parameter a');
b := slider(1..6, default: 4, step: 1, label: 'parameter b');
```

```math
beta(a, b)
```

```math
gamma(a) * gamma(b) / gamma(a + b)
```

For $a$ = {{a}} and $b$ = {{b}}, both expressions evaluate identically to {{beta(a, b)}}.

## 3. Stirling's Asymptotic Approximation

Because $x!$ grows super-exponentially, comparing $ln(gamma(x + 1))$ against Stirling's formula $x * ln(x) - x + 1/2 * ln(2 * pi * x)$ makes the asymptotic match transparent:

```math
plot([ln(gamma(x + 1)), x * ln(x) - x + 1/2 * ln(2 * pi * x)], x, x: 1..12, title: 'Log-Factorial ln Γ(x + 1) vs. Stirling Approximation', height: 380)
```

Plotting the absolute error on a semi-log vertical axis (`yscale: 'log'`) reveals how rapidly Stirling's approximation converges as $x$ grows:

```math
plot(abs(ln(gamma(x + 1)) - (x * ln(x) - x + 1/2 * ln(2 * pi * x))), x, x: 1..12, yscale: 'log', title: 'Stirling Log-Error |ln Γ(x + 1) − S(x)| (Semi-Log)', height: 360)
```

## 4. Complex Plane: Simple Poles & Zero-Free Continuation

Across the complex plane, $gamma(z)$ has simple poles at every non-positive integer `z = 0, -1, -2, -3, ...` (visible as bright white flares in domain coloring, where hue shows phase angle and brightness shows magnitude) and **never vanishes anywhere** — so not a single black phase vortex appears in the entire plane:

```math
plotcomplex(gamma(z), z, re: -4.5..4.5, im: -4..4, title: 'Complex Domain Coloring of Γ(z)', height: 550)
```

## 5. 3D Analytic Modulus Landscape

In 3D, the modulus landscape $abs(gamma(z))$ rises into a wall of sharp peaks along the negative real integers while decaying smoothly into the imaginary directions:

```math
plotcomplex3d(gamma(z), z, re: -3.5..3.5, im: -3..3, title: 'Analytic Landscape |Γ(z)|', height: 420)
```
