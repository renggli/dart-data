# Root Finding & Nonlinear Systems

Most transcendental equations — from fixed-point equations like $cos(x) = x$ to Kepler's law of planetary motion — cannot be inverted in elementary closed form. Numerical bracketed solvers (`nsolve`) and multivariate Newton–Raphson (`nsolvesystem`) converge rapidly to machine precision once geometry narrows down the root.

## 1. Fixed Points & the Dottie Number

Where does the cosine curve intersect the diagonal line $y = x$? Plotting $cos(x)$ alongside $x$ reveals a unique intersection near `x ≈ 0.74` — known as the **Dottie number**, the global attracting fixed point of repeatedly pressing the cosine key on any calculator:

```math
plot([cos(x), x], x, x: -0.5..1.5, title: 'Fixed-Point Intersection cos(x) = x', height: 360)
```

```math
dottie := nsolve(cos(x) = x, x, range: 0..1)
```

```math
approx(cos(dottie) - dottie)
```

Brent's method pins down the Dottie number to {{dottie}}, with residual $cos(x) - x$ ≈ {{approx(cos(dottie) - dottie)}}.

## 2. Kepler's Equation of Orbital Mechanics

To predict where a planet sits along an elliptical orbit of eccentricity `e ∈ [0, 1)` at mean anomaly $M$, astronomers must invert **Kepler's equation** for the eccentric anomaly $E$:

$$
E - e \sin(E) = M
$$

Sweep eccentricity $e$ and mean anomaly $M$ directly above the graphical intersection and live numerical root:

```math
ecc := slider(0..0.95, default: 0.5, step: 0.05, label: 'eccentricity e');
M := slider(0.2..2.8, default: 1, step: 0.2, label: 'mean anomaly M');
```

```math
plot([E - ecc * sin(E), M], E, x: 0..pi, y: 0..3.2, title: 'Solving Kepler’s Equation E − e·sin(E) = M', height: 360)
```

```math
Esol := nsolve(E - ecc * sin(E) = M, E, range: 0..pi)
```

For eccentricity $e$ = {{ecc}} and mean anomaly $M$ = {{M}}, the eccentric anomaly is $E$ = {{Esol}}. Notice that when $e = 0$ (a circular orbit), $E = M$ identically; as $e$ nears $1$ (a highly stretched comet orbit), the curve flattens near $E = 0$ and the root shifts dramatically!

## 3. Numerical vs. Symbolic Derivatives

Newton's method linearizes a root problem using the local tangent slope $\frac{df}{dx}$. Compare high-order numerical differentiation (`nderivative`) against exact symbolic differentiation (`diff`) on $h(x) = exp(sin(x))$ at $x = 0$:

```math
numSlope := nderivative(exp(sin(x)), x, 0)
```

```math
exactSlope := subs(diff(exp(sin(x)), x), x = 0)
```

The numerical stencil returns {{numSlope}}, matching the exact derivative {{exactSlope}}.

## 4. Intersecting Nonlinear Curves in 2D

Locate the intersection of the circle $x^2 + y^2 = 5$ and the rectangular hyperbola $x * y = 2$ by plotting both first-quadrant branches together and solving the coupled system via multivariate Newton–Raphson (`nsolvesystem`):

```math
plot([sqrt(5 - x^2), 2 / x], x, x: 0.5..2.2, y: 0..3.2, title: 'Circle x² + y² = 5 Intersecting Hyperbola x·y = 2', height: 380)
```

```math
pt1 := nsolvesystem([x^2 + y^2 - 5, x * y - 2], [x, y], [2, 1])
```

```math
pt2 := nsolvesystem([x^2 + y^2 - 5, x * y - 2], [x, y], [1, 2])
```

Starting near `(2, 1)` converges to {{pt1}}, while starting near `(1, 2)` converges to the symmetric intersection {{pt2}}.
