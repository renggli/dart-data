# Taylor Polynomials & Asymptotic Limits

Smooth functions behave locally like polynomials whose coefficients match their derivatives at a single expansion point $x_0$:

$$
T_N(x) = \sum_{k=0}^{N} \frac{c_k}{k!} (x - x_0)^k
$$

where $c_k$ is the $k$-th derivative evaluated at $x_0$. Taylor approximations turn transcendental curves into explicit polynomials, quantify local truncation error, and decode indeterminate limits by exposing the leading nonzero term.

## 1. Interactive Maclaurin Polynomial Explorer

Enter any smooth expression $f(x)$ and sweep the polynomial degree $N$ directly above both the symbolic polynomial (`taylor(..., order: N + 1)` retains terms through $x^N$) and the overlaid graph comparing $f(x)$, the quadratic approximation $T_2(x)$, and $T_N(x)$:

```math
f := input(cos(x), label: 'function f(x)');
deg := slider(4..10, default: 6, step: 2, label: 'polynomial degree N');
```

```math
poly := taylor(f, x, order: deg + 1)
```

```math
plot([f, taylor(f, x, order: 3), poly], x, x: -3.2..3.2, y: -2..2, title: 'Maclaurin Approximations: f(x), T₂(x) & Tₙ(x)', height: 400)
```

At degree $N$ = {{deg}}, the Maclaurin polynomial is {{poly}}.

## 2. Truncation Error on a Semi-Log Scale

Near $x = 0$, the remainder of a degree-$N$ Taylor polynomial shrinks like `O(|x|^(N + 1))`. Viewing the absolute error $abs(cos(x) - T_N(x))$ on a semi-log vertical axis (`yscale: 'log'`) against the quadratic baseline $abs(cos(x) - T_2(x))$ makes the order-by-order collapse visible across decades:

```math
errDeg := slider(4..10, default: 6, step: 2, label: 'comparison degree N')
```

```math
plot([abs(cos(x) - taylor(cos(x), x, order: 3)), abs(cos(x) - taylor(cos(x), x, order: errDeg + 1))], x, x: 0.3..2.5, yscale: 'log', title: 'Taylor Error |cos(x) − T₂(x)| vs. |cos(x) − Tₙ(x)| (Semi-Log)', height: 360)
```

## 3. Radius of Convergence & Complex Poles

Even when a real function is infinitely smooth everywhere on the real line, its Taylor series can still diverge past a finite radius of convergence. Consider the Witch of Agnesi $g(x) = \frac{1}{1 + x^2}$: although $g(x)$ has no real singularities, its complex poles at `z = ±i` sit at distance $1$ from the origin, restricting convergence strictly to $abs(x) < 1$. Raise degree $m$ below and watch the polynomial cling tightly inside `(-1, 1)` while exploding violently outside:

```math
m := slider(2..14, default: 8, step: 2, label: 'polynomial degree m')
```

```math
plot([1 / (1 + x^2), taylor(1 / (1 + x^2), x, order: m + 1)], x, x: -1.4..1.4, y: -0.5..2, title: 'Radius of Convergence of 1 / (1 + x²) at |x| = 1', height: 380)
```

## 4. Series Multiplication & Indeterminate Limits

Symbolic `series` expands products of transcendental functions directly with explicit big-O truncation terms, immediately explaining indeterminate `0/0` limits:

```math
prodSeries := series(exp(x) * sin(x), x, order: 5)
```

```math
lim1 := limit((exp(x) - 1 - x) / x^2, x, 0)
```

```math
lim2 := limit((sin(x) - x) / x^3, x, 0)
```

Because $exp(x)$ begins $1 + x + x^2 / 2$ and $sin(x)$ begins $x - x^3 / 6$, the indeterminate ratios collapse directly to $\lim_{x \to 0} \frac{e^x - 1 - x}{x^2}$ = {{lim1}} and $\lim_{x \to 0} \frac{\sin(x) - x}{x^3}$ = {{lim2}}.
