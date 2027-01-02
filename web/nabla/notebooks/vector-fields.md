---
title: Vector Fields, Divergence & Curl
description: Interactive 2D source-vortex superposition, 3D irrotational vs. swirling curl fields, interactive helical flows, and polar and spherical Jacobians.
---

# Vector Fields, Divergence & Curl

Vector fields assign a direction and magnitude to every point in space, describing fluid velocities, electric forces, or magnetic flux. Two differential invariants break a vector field into expansion and rotation: **divergence** measures local expansion out of a point (sources and sinks), and **curl** measures local rotation (vorticity).

## Interactive Source–Vortex Superposition in 2D

Blend a pure radial source `(x, y)` with a pure counterclockwise vortex `(-y, x)` through a mixing angle $\alpha$:

$$
u(x, y) = \cos(\alpha) x - \sin(\alpha) y
$$

$$
v(x, y) = \sin(\alpha) x + \cos(\alpha) y
$$

Sweep $\alpha$ below to interpolate continuously across regimes:
- $\alpha = 0$: pure **radial source** (maximum positive divergence, zero rotation)
- $\alpha = \pi / 2$: pure **incompressible vortex** (zero divergence, maximum circulation)
- $\alpha = \pi$: **radial sink** (negative divergence)

```math
alpha := slider(0..pi, initial: 0.8, step: 0.05, label: 'Mixing angle α')
```

```math
Fx := cos(alpha) * x - sin(alpha) * y;
Fy := sin(alpha) * x + cos(alpha) * y
```

Live 2D divergence `∇·F` = {{divergence([Fx, Fy], [x, y])}}.

```math
plot(vectorField([Fx, Fy], [x, y]), x: -3..3, y: -3..3, title: '2D Source–Vortex Flow Field', height: 480)
```

## Symbolic Divergence & Curl in 3D

Every gradient field $\nabla \phi$ is **irrotational** (zero curl), whereas a swirling 3D velocity field carries nonzero vorticity along its axis of rotation. Verify both identities symbolically in 3D:

```math
gradField := gradient(x^2 * y + z^3, [x, y, z])
```

```math
curl(gradField, [x, y, z])
```

```math
divergence([-y, x, 0.25 * z], [x, y, z])
```

```math
curl([-y, x, 0.25 * z], [x, y, z])
```

## Interactive 3D Helical Flow Field

Adjust the vertical stretching rate $v_z$ to switch between a compressing vortex ($v_z < 0$), a flat planar swirl ($v_z = 0$), and an upward helical tornado ($v_z > 0$):

```math
vz := slider(-1..1, initial: 0.35, step: 0.05, label: 'Vertical stretch')
```

```math
plot3D(
  [
    vectorField3D([-y, x, vz * z], [x, y, z], grid: 5, label: 'Velocity field'),
    ode3D([-y, x, vz * z], [x, y, z], t, initialValue: [1.2, 0, 0.25], range: 0..2, color: '#ef4444', width: 3, label: 'Streamline'),
    scatter3D([[1.2, 0, 0.25]], size: 5.5, color: '#10b981', labels: ['Start'], label: 'Seed point')
  ],
  x: -2..2,
  y: -2..2,
  z: -2..2,
  title: '3D Helical Swirling Vector Field & Streamline',
  height: 440
)
```

## Coordinate Transformations & Jacobian Volume Elements

Changing variables in multivariable integrals scales infinitesimal areas and volumes by the determinant of the **Jacobian matrix**. Verify both the polar area element $r$ and the spherical volume element $\rho^2 \sin(\phi)$ directly:

```math
jacPolar := simplify(determinant(jacobian([r * cos(theta), r * sin(theta)], [r, theta])))
```

```math
jacSpherical := simplify(determinant(jacobian([rho * sin(phi) * cos(theta), rho * sin(phi) * sin(theta), rho * cos(phi)], [rho, phi, theta])))
```
