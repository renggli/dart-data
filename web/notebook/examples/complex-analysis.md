# Complex Singularities & Conformal Maps

Every non-constant polynomial factors completely over the complex numbers. Define $p(z) = z^4 + 4$, solve $p(z) = 0$, and verify its factored conjugate pairs:

```math
p(z) := z^4 + 4
```

```math
solve(p(z) = 0, z)
```

```math
factor(p(z))
```

## Zeros, Poles & Essential Singularities

Sweep the root order $n$ of $w(z) = (z^n - 1)/(z^2 + 1)$ to watch $n$ zeros orbit the unit circle around the simple poles at $i$ and $-i$:

```math
n := slider(2..6, default: 3, step: 1, label: 'root order n')
```

```math
plotcomplex((z^n - 1)/(z^2 + 1), z, re: -2.5..2.5, im: -2.5..2.5, title: 'Zeros and Poles of w(z)')
```

Contrast simple poles with the essential singularity of $exp(1/z)$ at $z = 0$, where every neighborhood omits at most one value:

```math
plotcomplex(exp(1/z), z, re: -1.5..1.5, im: -1.5..1.5, title: 'Essential Singularity exp(1/z)')
```

## Conformal Joukowsky Transformation & 3D Landscape

The Joukowsky airfoil map $j(z) = z + 1/z$ maps circles onto ellipses and airfoils:

```math
plotcomplex(z + 1/z, z, re: -2.5..2.5, im: -2.5..2.5, title: 'Joukowsky Conformal Map j(z) = z + 1/z')
```

Visualize $abs(1/(z^m - 1))$ as a 3D analytic modulus landscape driven by pole order $m$:

```math
m := slider(2..6, default: 3, step: 1, label: 'pole order m')
```

```math
plotcomplex3d(1/(z^m - 1), z, re: -2..2, im: -2..2, title: 'Modulus Surface |1/(z^m - 1)|')
```

## Exponential & Hyperbolic Rewrites

```math
rewrite(sin(x)^2 + cos(x)^2, 'exp')
```

```math
simplify(r[-1])
```
