# Vector Fields, Divergence & Curl

Vector fields assign a direction and magnitude to every point in space — describing fluid velocities, electric forces, or magnetic flux. Two differential invariants decompose any vector field into its physical building blocks: **divergence** measures local expansion out of a point (sources and sinks), while **curl** measures local rotation (vorticity).

## 1. Interactive Source–Vortex Superposition in 2D

Blend a pure radial source `(x, y)` with a pure counterclockwise vortex `(-y, x)` through a mixing angle $alpha$:

$$
u(x, y) = \cos(\alpha) x - \sin(\alpha) y
$$

$$
v(x, y) = \sin(\alpha) x + \cos(\alpha) y
$$

Sweep $alpha$ directly above the vector field and live divergence readout:
- $alpha = 0$ gives a pure **radial source** (maximum positive divergence, zero rotation)
- $alpha = pi / 2$ (≈ `1.57`) gives a pure **incompressible vortex** (zero divergence, maximum circulation)
- $alpha = pi$ (≈ `3.14`) reverses into a **radial sink** (negative divergence)

```math
alpha := slider(0..pi, default: 0.8, step: 0.05, label: 'mixing angle α')
```

Live 2D divergence `∇·F` = {{divergence([cos(alpha) * x - sin(alpha) * y, sin(alpha) * x + cos(alpha) * y], [x, y])}}.

```math
vectorfield(cos(alpha) * x - sin(alpha) * y, sin(alpha) * x + cos(alpha) * y, x, y, x: -3..3, y: -3..3, title: '2D Source–Vortex Flow Field', height: 480)
```

## 2. Symbolic Divergence & Curl in 3D

Every gradient field `∇φ` is **irrotational** (`∇ × ∇φ = 0`), whereas a swirling 3D velocity field carries nonzero vorticity along its axis of rotation. Verify both identities symbolically in 3D:

```math
gradField := gradient(x^2 * y + z^3, [x, y, z])
```

```math
curlGrad := curl(gradField, [x, y, z])
```

```math
swirlDiv := divergence([-y, x, 0.25 * z], [x, y, z])
```

```math
swirlCurl := curl([-y, x, 0.25 * z], [x, y, z])
```

The gradient field has curl {{curlGrad}} (identically zero), while the swirling flow `(-y, x, 0.25z)` has uniform divergence {{swirlDiv}} and constant vertical vorticity {{swirlCurl}}.

## 3. Interactive 3D Helical Flow Field

Adjust the vertical stretching rate $v_z$ directly above the 3D vector field to switch between a compressing vortex ($v_z < 0$), a flat planar swirl ($v_z = 0$), and an upward helical tornado ($v_z > 0$):

```math
vz := slider(-1..1, default: 0.35, step: 0.05, label: 'vertical stretch vz')
```

```math
vectorfield3d(-y, x, vz * z, x, y, z, x: -2..2, y: -2..2, z: -2..2, grid: 5, title: '3D Helical Swirling Vector Field', height: 420)
```

## 4. Coordinate Transformations & Jacobian Volume Elements

Changing variables in multivariable integrals scales infinitesimal areas and volumes by the determinant of the **Jacobian matrix**. Verify both the polar area element $r$ and the spherical volume element $rho^2 * sin(phi)$ directly:

```math
jacPolar := simplify(det(jacobian([r * cos(theta), r * sin(theta)], [r, theta])))
```

```math
jacSpherical := simplify(det(jacobian([rho * sin(phi) * cos(theta), rho * sin(phi) * sin(theta), rho * cos(phi)], [rho, phi, theta])))
```

Thus polar coordinates stretch area by {{jacPolar}}, while spherical coordinates stretch volume by {{jacSpherical}}.
