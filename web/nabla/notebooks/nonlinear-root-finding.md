---
title: Root Finding & Nonlinear Systems
description: The Dottie fixed point, interactive Kepler orbital equation solver, numerical vs. symbolic derivatives, and multivariate Newton-Raphson curve intersections.
---

# Root Finding & Nonlinear Systems

Most transcendental equations (like $\cos(x) = x$ or Kepler's equation) have no elementary closed-form solution. Numerical bracketed solvers (`numericSolve`) and multivariate Newton–Raphson (`numericSolveSystem`) converge to machine precision once a bracket or initial guess is close to the root.

## Fixed Points & the Dottie Number

Where does the cosine curve intersect the diagonal line $y = x$? Plotting $\cos(x)$ alongside $x$ reveals a unique intersection near `x ≈ 0.74`: the **Dottie number**, the global attracting fixed point of repeatedly applying cosine.

```math
dottie := numericSolve(cos(x) = x, x, range: 0..1)
```

```math
plot(
  [
    curve(cos(x), label: 'cos(x)', color: '#3b82f6'),
    curve(x, label: 'y = x', dashed: true, color: '#94a3b8'),
    scatter([[dottie, dottie]], label: 'Dottie fixed point', color: '#ef4444')
  ],
  x: -0.5..1.5,
  title: 'Fixed-Point Intersection cos(x) = x',
  height: 360
)
```

Brent's method pins down the Dottie number to {{dottie}}, with residual $\cos(x) - x$ ≈ {{approximate(cos(dottie) - dottie)}}.

## Kepler's Equation of Orbital Mechanics

To predict where a planet sits along an elliptical orbit of eccentricity `e ∈ [0, 1)` at mean anomaly $M$, astronomers invert **Kepler's equation** for the eccentric anomaly $E$:

$$
E - e \sin(E) = M
$$

Sweep eccentricity $e$ and mean anomaly $M$ below to track the graphical intersection and live numerical root:

```math
ecc := slider(0..0.95, initial: 0.5, step: 0.05, label: 'Eccentricity e');
M := slider(0.2..2.8, initial: 1, step: 0.2, label: 'Mean anomaly M')
```

```math
Esol := numericSolve(E - ecc * sin(E) = M, E, range: 0..pi)
```

```math
plot(
  [
    curve(E - ecc * sin(E), label: 'E − e·sin(E)', color: '#3b82f6'),
    horizontal(M, label: 'Mean anomaly M', color: '#94a3b8'),
    vertical(Esol, label: 'Eccentric anomaly E', color: '#10b981'),
    scatter([[Esol, M]], label: 'Solution', color: '#ef4444')
  ],
  x: 0..pi,
  y: 0..3.2,
  title: 'Solving Kepler’s Equation E − e·sin(E) = M',
  height: 360
)
```

For eccentricity $e$ = {{ecc}} and mean anomaly $M$ = {{M}}, the eccentric anomaly is $E$ = {{Esol}}. When $e = 0$ (a circular orbit), $E = M$ identically; as $e$ nears $1$ (a stretched comet orbit), the curve flattens near $E = 0$ and the root shifts sharply.

## Numerical vs. Symbolic Derivatives

Newton's method linearizes a root problem using the local tangent slope $\frac{df}{dx}$. Compare high-order numerical differentiation (`numericDerivative`) against exact symbolic differentiation (`derivative`) on $h(x) = e^{\sin(x)}$ at $x = 0$:

```math
numericDerivative(exp(sin(x)), x, 0)
```

```math
substitute(derivative(exp(sin(x)), x), x = 0)
```

## Intersecting Nonlinear Curves in 2D

Locate the first-quadrant intersections of the circle $x^2 + y^2 = 5$ and the rectangular hyperbola $x y = 2$ via multivariate Newton–Raphson (`numericSolveSystem`), then plot the full circle, both hyperbolic branches, and all four symmetric intersections:

```math
pt1 := numericSolveSystem([x^2 + y^2 - 5, x * y - 2], [x, y], [2, 1]);
pt2 := numericSolveSystem([x^2 + y^2 - 5, x * y - 2], [x, y], [1, 2])
```

```math
plot(
  [
    circle(sqrt(5), center: [0, 0], label: 'x² + y² = 5', color: '#3b82f6'),
    curve(2 / x, x, label: 'x·y = 2', color: '#10b981'),
    scatter([pt1, pt2, [-pt1[0], -pt1[1]], [-pt2[0], -pt2[1]]], label: 'Intersections', color: '#ef4444', size: 6)
  ],
  x: -3..3,
  y: -3..3,
  equalAspect: true,
  title: 'Circle x² + y² = 5 Intersecting Hyperbola x·y = 2',
  height: 440
)
```

Starting near `(2, 1)` converges to {{pt1}}, starting near `(1, 2)` converges to {{pt2}}, and central symmetry gives the opposite pair in the third quadrant.
