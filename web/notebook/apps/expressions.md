---
title: Symbolic Expression Inspector
mode: app
width: wide
sidebar: catalog
catalog:
  # 1. Algebra & Rational Functions (9)
  - title: Factored Cubic Polynomial
    group: Algebra & Rational Functions
    formula: "(x - 1) * (x - 2) * (x + 2)"
    description: "Expands to x³ − x² − 4x + 4, factors cleanly, exact roots {-2, 1, 2}"
    controls: { f: "(x - 1) * (x - 2) * (x + 2)", dom: unknown, rel: "", x0: "0", a: "-2", b: "2", xmin: -3, xmax: 3 }
  - title: Sophie Germain Quartic
    group: Algebra & Rational Functions
    formula: "x^4 + 4"
    description: "Factors over ℚ into (x² − 2x + 2)(x² + 2x + 2) with complex roots ±1 ± i"
    controls: { f: "x^4 + 4", dom: unknown, rel: "", x0: "1", a: "-1", b: "1", xmin: -2.5, xmax: 2.5 }
  - title: Chebyshev Equiripple T₅(x)
    group: Algebra & Rational Functions
    formula: "chebyshevT(5, x)"
    description: "16x⁵ − 20x³ + 5x equiripple oscillation on [−1, 1] with 5 exact roots"
    controls: { f: "chebyshevT(5, x)", dom: unknown, rel: "", x0: "1/2", a: "-1", b: "1", xmin: -1.5, xmax: 1.5 }
  - title: Binomial Coefficient (x choose 3)
    group: Algebra & Rational Functions
    formula: "binomial(x, 3)"
    description: "Cubic polynomial with roots {0, 1, 2}, antidifference binomial(x, 4)"
    controls: { f: "binomial(x, 3)", dom: unknown, rel: "", x0: "1", a: "0", b: "3", xmin: -0.5, xmax: 3.5 }
  - title: Floating-Point Rationalization
    group: Algebra & Rational Functions
    formula: "1.875 * x^2 + 0.125 * x - 0.33333333"
    description: "Converts floating-point coefficients to exact fractions 15/8 x² + 1/8 x − 1/3"
    controls: { f: "1.875 * x^2 + 0.125 * x - 0.33333333", dom: unknown, rel: "", x0: "1", a: "0", b: "1", xmin: -2, xmax: 2 }
  - title: Nested Radical Denesting
    group: Algebra & Rational Functions
    formula: "sqrt(3 + 2*sqrt(2)) * x + sqrt(5 - 2*sqrt(6))"
    description: "Denests √(3 + 2√2) → 1 + √2 and √(5 − 2√6) → √3 − √2"
    controls: { f: "sqrt(3 + 2*sqrt(2)) * x + sqrt(5 - 2*sqrt(6))", dom: unknown, rel: "", x0: "1", a: "0", b: "1", xmin: -3, xmax: 3 }
  - title: Rational GCD Cancellation
    group: Algebra & Rational Functions
    formula: "(x^3 - 1) / (x^2 - 1)"
    description: "Cancels (x − 1) to (x² + x + 1)/(x + 1), removable limit 3/2 at x = 1"
    controls: { f: "(x^3 - 1) / (x^2 - 1)", dom: unknown, rel: "", x0: "1", a: "0", b: "2", xmin: -4, xmax: 4 }
  - title: Common Denominator Combination
    group: Algebra & Rational Functions
    formula: "1 / (x - 1) + 1 / (x + 1) - 2*x / (x^2 + 1)"
    description: "Combines fractions via together() into 4x / ((x − 1)(x + 1)(x² + 1))"
    controls: { f: "1 / (x - 1) + 1 / (x + 1) - 2*x / (x^2 + 1)", dom: unknown, rel: "", x0: "2", a: "2", b: "3", xmin: -3, xmax: 3 }
  - title: Partial Fraction Decomposition
    group: Algebra & Rational Functions
    formula: "(3*x + 5) / (x^3 - x)"
    description: "Decomposes via apart() into −5/x + 4/(x − 1) + 1/(x + 1)"
    controls: { f: "(3*x + 5) / (x^3 - x)", dom: unknown, rel: "", x0: "2", a: "2", b: "3", xmin: -3, xmax: 3 }

  # 2. Domains, Parity & Constraints (3)
  - title: Domain-Aware Radical √(x²)
    group: Domains, Parity & Constraints
    formula: "sqrt(x^2) + abs(x)"
    description: "Simplifies to 2|x| on ℝ, 2x on ℝ⁺/ℝ≥0, and −2x on ℝ⁻/ℝ≤0"
    controls: { f: "sqrt(x^2) + abs(x)", dom: real, rel: "", x0: "2", a: "-2", b: "2", xmin: -4, xmax: 4 }
  - title: Relational Bounds √((x − 2)²)
    group: Domains, Parity & Constraints
    formula: "abs(x - 2) + sqrt((x - 2)^2)"
    description: "Relational constraint x > 2 simplifies |x − 2| + √((x − 2)²) to 2x − 4"
    controls: { f: "abs(x - 2) + sqrt((x - 2)^2)", dom: real, rel: "x > 2", x0: "3", a: "0", b: "4", xmin: -1, xmax: 5 }
  - title: Parity-Aware Alternating Sum
    group: Domains, Parity & Constraints
    formula: "(-1)^x + cos(pi * x) + sin(pi * x)"
    description: "Evaluates to −2 on Odd, +2 on Even, and 2(−1)ˣ on Integer"
    controls: { f: "(-1)^x + cos(pi * x) + sin(pi * x)", dom: odd, rel: "", x0: "1", a: "0", b: "2", xmin: -3, xmax: 3 }

  # 3. Trigonometric, Hyperbolic & Complex (9)
  - title: De Moivre Multiple-Angle Trig
    group: Trigonometric, Hyperbolic & Complex
    formula: "sin(3*x) + cos(2*x)"
    description: "Expands multiple-angle trig into sin(x), cos(x) polynomials"
    controls: { f: "sin(3*x) + cos(2*x)", dom: unknown, rel: "", x0: "0", a: "0", b: "pi", xmin: -3.5, xmax: 3.5 }
  - title: Double-Angle Trig Quotient
    group: Trigonometric, Hyperbolic & Complex
    formula: "2 * sin(x) * cos(x) / (cos(x)^2 - sin(x)^2)"
    description: "Contracts 2·sin(x)·cos(x) and simplifies trig quotient"
    controls: { f: "2 * sin(x) * cos(x) / (cos(x)^2 - sin(x)^2)", dom: unknown, rel: "", x0: "0", a: "0", b: "1/2", xmin: -1.5, xmax: 1.5 }
  - title: Trig Power Integration
    group: Trigonometric, Hyperbolic & Complex
    formula: "sin(x)^4 * cos(x)^2"
    description: "Closed-form power reduction integral; ∫₀^π = π/16"
    controls: { f: "sin(x)^4 * cos(x)^2", dom: unknown, rel: "", x0: "pi / 4", a: "0", b: "pi", xmin: -3.5, xmax: 3.5 }
  - title: Quadratic Trig Equation
    group: Trigonometric, Hyperbolic & Complex
    formula: "2 * sin(x)^2 + 3 * sin(x) * cos(x) + cos(x)^2 - 1"
    description: "Simplifies via Pythagorean identity and solves exact periodic roots"
    controls: { f: "2 * sin(x)^2 + 3 * sin(x) * cos(x) + cos(x)^2 - 1", dom: unknown, rel: "", x0: "0", a: "0", b: "pi / 2", xmin: -3.5, xmax: 3.5 }
  - title: Two-Argument Arctangent Sawtooth
    group: Trigonometric, Hyperbolic & Complex
    formula: "atan2(sin(x), cos(x))"
    description: "Wraps angles into (−π, π] with unit slope df/dx = 1 and jumps at ±π"
    controls: { f: "atan2(sin(x), cos(x))", dom: unknown, rel: "", x0: "pi / 4", a: "0", b: "2", xmin: -7, xmax: 7 }
  - title: Exp-Inverse Hyperbolic Identity
    group: Trigonometric, Hyperbolic & Complex
    formula: "exp(2 * atanh(x))"
    description: "Simplifies canonically to (1 + x)/(1 − x) with pole at x = 1"
    controls: { f: "exp(2 * atanh(x))", dom: unknown, rel: "", x0: "0", a: "-1/2", b: "1/2", xmin: -1, xmax: 1 }
  - title: Damped Harmonic Oscillator
    group: Trigonometric, Hyperbolic & Complex
    formula: "exp(-x / 4) * cos(2 * x)"
    description: "Underdamped decay with Laplace integral ∫₀^∞ = 4/65"
    controls: { f: "exp(-x / 4) * cos(2 * x)", dom: unknown, rel: "", x0: "pi / 4", a: "0", b: "2 * pi", xmin: -1, xmax: 12 }
  - title: "Euler's Complex Exponential"
    group: Trigonometric, Hyperbolic & Complex
    formula: "exp(i * x)"
    description: "Decomposes e^(ix) into cos(x) + i·sin(x) and plots Re & Im waves"
    controls: { f: "exp(i * x)", dom: real, rel: "", x0: "pi / 2", a: "0", b: "pi", xmin: -6.5, xmax: 6.5 }
  - title: Complex Cubic & Polar/Rect Forms
    group: Trigonometric, Hyperbolic & Complex
    formula: "(x + i)^3"
    description: "Expands to (x³ − 3x) + i(3x² − 1) with rectangular & polar forms"
    controls: { f: "(x + i)^3", dom: real, rel: "", x0: "1", a: "-1", b: "1", xmin: -2.5, xmax: 2.5 }

  # 4. Limits, Piecewise & Discrete (6)
  - title: Cardinal Sine (Removable 0/0)
    group: Limits, Piecewise & Discrete
    formula: "sin(x) / x"
    description: "Removable 0/0 limit 1 at x = 0, antiderivative Si(x), limit 0 at ±∞"
    controls: { f: "sin(x) / x", dom: unknown, rel: "", x0: "0", a: "0", b: "pi", xmin: -10, xmax: 10 }
  - title: Radical Conjugate Limit
    group: Limits, Piecewise & Discrete
    formula: "(sqrt(x + 4) - 2) / x"
    description: "Indeterminate 0/0 radical quotient resolving to exact limit 1/4"
    controls: { f: "(sqrt(x + 4) - 2) / x", dom: unknown, rel: "", x0: "0", a: "0", b: "5", xmin: -3.5, xmax: 6 }
  - title: "3rd-Order L'Hôpital Quotient"
    group: Limits, Piecewise & Discrete
    formula: "(exp(x) - 1 - x - x^2 / 2) / x^3"
    description: "Higher-order 0/0 quotient resolving to exact limit 1/6 at x = 0"
    controls: { f: "(exp(x) - 1 - x - x^2 / 2) / x^3", dom: unknown, rel: "", x0: "0", a: "1", b: "2", xmin: -3, xmax: 3 }
  - title: Euler Compound Limit (1 + 1/x)ˣ
    group: Limits, Piecewise & Discrete
    formula: "(1 + 1/x)^x"
    description: "Indeterminate 1^∞ form converging symbolically to e as x → ±∞"
    controls: { f: "(1 + 1/x)^x", dom: unknown, rel: "", x0: "2", a: "1", b: "5", xmin: 0.5, xmax: 15 }
  - title: Piecewise Jump & Directional Limits
    group: Limits, Piecewise & Discrete
    formula: "piecewise(x < 0, -x^2 - 1, x + 1)"
    description: "Jump discontinuity at 0: left limit −1, right limit +1, ∫₋₂² = −2/3"
    controls: { f: "piecewise(x < 0, -x^2 - 1, x + 1)", dom: unknown, rel: "", x0: "0", a: "-2", b: "2", xmin: -3, xmax: 3 }
  - title: Fractional-Part Floor Sawtooth
    group: Limits, Piecewise & Discrete
    formula: "x - floor(x)"
    description: "Sawtooth with integer jumps, unit slope df/dx = 1, ∫₀³ = 3/2"
    controls: { f: "x - floor(x)", dom: unknown, rel: "", x0: "1", a: "0", b: "3", xmin: -2, xmax: 4 }

  # 5. Symbolic & Improper Integration (11)
  - title: Witch of Agnesi (Cauchy Kernel)
    group: Symbolic & Improper Integration
    formula: "1 / (1 + x^2)"
    description: "Antiderivative atan(x), ∫₋₁¹ = π/2, improper ∫₋∞^∞ = π"
    controls: { f: "1 / (1 + x^2)", dom: unknown, rel: "", x0: "1", a: "-1", b: "1", xmin: -4, xmax: 4 }
  - title: Depressed Cubic Rational Integral
    group: Symbolic & Improper Integration
    formula: "1 / (x^3 - 2)"
    description: "Exact cube-root radical antiderivative with log & atan terms"
    controls: { f: "1 / (x^3 - 2)", dom: unknown, rel: "", x0: "0", a: "-1", b: "1", xmin: -2, xmax: 3 }
  - title: Logarithmic Integration by Parts
    group: Symbolic & Improper Integration
    formula: "x^2 * ln(x)"
    description: "Antiderivative x³ ln(x)/3 − x³/9; ∫₁^e = (1 + 2e³)/9"
    controls: { f: "x^2 * ln(x)", dom: unknown, rel: "", x0: "1", a: "1", b: "e", xmin: 0.5, xmax: 3 }
  - title: Cyclic Integration by Parts
    group: Symbolic & Improper Integration
    formula: "exp(-x) * sin(2*x)"
    description: "Cyclic IBP antiderivative and exact Laplace integral ∫₀^∞ = 2/5"
    controls: { f: "exp(-x) * sin(2*x)", dom: unknown, rel: "", x0: "1", a: "0", b: "infinity", xmin: -0.5, xmax: 8 }
  - title: Semicircle Trig Substitution
    group: Symbolic & Improper Integration
    formula: "sqrt(4 - x^2)"
    description: "Trig substitution antiderivative; exact semicircle area 2π on [−2, 2]"
    controls: { f: "sqrt(4 - x^2)", dom: unknown, rel: "", x0: "0", a: "-2", b: "2", xmin: -2, xmax: 2 }
  - title: Weierstrass Trig Substitution
    group: Symbolic & Improper Integration
    formula: "1 / (2 + cos(x))"
    description: "Half-angle Weierstrass integral; ∫₀^π = π/√3"
    controls: { f: "1 / (2 + cos(x))", dom: unknown, rel: "", x0: "0", a: "0", b: "pi", xmin: -6.5, xmax: 6.5 }
  - title: Cube-Root Binomial Integral
    group: Symbolic & Improper Integration
    formula: "1 / (1 + cbrt(x))"
    description: "Binomial substitution antiderivative with Puiseux series at 0"
    controls: { f: "1 / (1 + cbrt(x))", dom: unknown, rel: "", x0: "1", a: "0", b: "1", xmin: 0, xmax: 8 }
  - title: "King's Symmetry Definite Integral"
    group: Symbolic & Improper Integration
    formula: "sqrt(sin(x)) / (sqrt(sin(x)) + sqrt(cos(x)))"
    description: "Reflection symmetry on [0, π/2] yielding exact integral π/4"
    controls: { f: "sqrt(sin(x)) / (sqrt(sin(x)) + sqrt(cos(x)))", dom: unknown, rel: "", x0: "pi / 4", a: "0", b: "pi / 2", xmin: 0, xmax: 1.5 }
  - title: Logarithmic Polylog Integral
    group: Symbolic & Improper Integration
    formula: "ln(x) / (x + 1)"
    description: "Integrates via dilogarithm Li₂ to ln(x)·ln(1 + x) + polylog(2, −x)"
    controls: { f: "ln(x) / (x + 1)", dom: unknown, rel: "", x0: "1", a: "1", b: "2", xmin: 0.5, xmax: 5 }
  - title: Gaussian Bell Curve & Error Integral
    group: Symbolic & Improper Integration
    formula: "exp(-x^2)"
    description: "Antiderivative (√π/2)·erf(x); ∫₋∞^∞ = √π and ∫₀^∞ = √π/2"
    controls: { f: "exp(-x^2)", dom: unknown, rel: "", x0: "1", a: "-infinity", b: "infinity", xmin: -3.5, xmax: 3.5 }
  - title: Integral Binder & Leibniz FTC
    group: Symbolic & Improper Integration
    formula: "integrate(exp(-t^2), t, 0..x)"
    description: "Definite Gaussian integral differentiated via FTC to e^(−x²)"
    controls: { f: "integrate(exp(-t^2), t, 0..x)", dom: unknown, rel: "", x0: "1", a: "0", b: "1", xmin: -3, xmax: 3 }

  # 6. Series, Summations & Products (6)
  - title: Laurent Series with Double Pole
    group: Series, Summations & Products
    formula: "cos(x) / x^2"
    description: "Laurent expansion around 0 with pole x⁻² − 1/2 + x²/24 + O(x⁴)"
    controls: { f: "cos(x) / x^2", dom: unknown, rel: "", x0: "0", a: "1", b: "3", xmin: -4, xmax: 4 }
  - title: Puiseux Fractional Branch Series
    group: Series, Summations & Products
    formula: "root(x, 3) * exp(-x)"
    description: "Puiseux series x^(1/3) − x^(4/3) + x^(7/3)/2 + …; ∫₀^∞ = Γ(4/3)"
    controls: { f: "root(x, 3) * exp(-x)", dom: unknown, rel: "", x0: "0", a: "0", b: "infinity", xmin: -1.5, xmax: 4 }
  - title: Telescoping Rational Series
    group: Series, Summations & Products
    formula: "1 / (x * (x + 1))"
    description: "Antidifference −1/x, finite sum 1 − 1/(n + 1), ∫₁^∞ = ln(2)"
    controls: { f: "1 / (x * (x + 1))", dom: unknown, rel: "", x0: "1", a: "1", b: "infinity", xmin: 0.5, xmax: 6 }
  - title: Arithmetico-Geometric Series
    group: Series, Summations & Products
    formula: "x / 2^x"
    description: "Closed-form sum 2 − (n + 2)/2ⁿ and improper integral 1/ln²(2)"
    controls: { f: "x / 2^x", dom: unknown, rel: "", x0: "1", a: "0", b: "infinity", xmin: -1, xmax: 6 }
  - title: Gosper Factorial Summation
    group: Series, Summations & Products
    formula: "x * factorial(x)"
    description: "Gosper antidifference x! and closed-form sum (n + 1)! − 1"
    controls: { f: "x * factorial(x)", dom: unknown, rel: "", x0: "2", a: "1", b: "3", xmin: 0, xmax: 4 }
  - title: Telescoping Rational Product
    group: Series, Summations & Products
    formula: "(x + 1) / x"
    description: "Closed-form telescoping product ∏ (x + 1)/x = n + 1"
    controls: { f: "(x + 1) / x", dom: unknown, rel: "", x0: "1", a: "1", b: "e", xmin: 0.5, xmax: 6 }

  # 7. Equations & Lambert W (4)
  - title: Lambert W Equation (x·eˣ = 2)
    group: Equations & Lambert W
    formula: "x * exp(x) - 2"
    description: "Exact transcendental root W₀(2) and global minimum at x = −1"
    controls: { f: "x * exp(x) - 2", dom: unknown, rel: "", x0: "1", a: "0", b: "1", xmin: -2.5, xmax: 2 }
  - title: Self-Exponentiation Tower (xˣ = 2)
    group: Equations & Lambert W
    formula: "x^x - 2"
    description: "Root exp(W₀(ln 2)) via Lambert W and minimum at x = e⁻¹"
    controls: { f: "x^x - 2", dom: unknown, rel: "", x0: "1", a: "1", b: "2", xmin: 0.5, xmax: 2.5 }
  - title: Lambert W Principal Branch
    group: Equations & Lambert W
    formula: "lambertW(x)"
    description: "Closed-form derivative, antiderivative, ∫₀^e = e − 1, Maclaurin series"
    controls: { f: "lambertW(x)", dom: unknown, rel: "", x0: "1", a: "0", b: "e", xmin: -0.5, xmax: 4 }
  - title: Lambert W Lower Branch W₋₁(x)
    group: Equations & Lambert W
    formula: "lambertW(x, -1)"
    description: "Secondary real branch on [−1/e, 0) with W₋₁(−1/e) = −1"
    controls: { f: "lambertW(x, -1)", dom: unknown, rel: "", x0: "-1 / e", a: "-0.3", b: "-0.1", xmin: -0.5, xmax: 0 }

  # 8. Multivariable 3D Surfaces (5)
  - title: Harmonic Monkey Saddle
    group: Multivariable 3D Surfaces
    formula: "x^3 - 3*x*y^2"
    description: "Harmonic potential Δf = 0, Hessian det −36(x² + y²), saddle at (0, 0)"
    controls: { f: "x^3 - 3*x*y^2", dom: unknown, rel: "", x0: "1", a: "-1", b: "1", xmin: -2.5, xmax: 2.5 }
  - title: Rosenbrock Banana Valley
    group: Multivariable 3D Surfaces
    formula: "(1 - x)^2 + 10 * (y - x^2)^2"
    description: "Non-convex optimization valley with exact minimum at (1, 1)"
    controls: { f: "(1 - x)^2 + 10 * (y - x^2)^2", dom: unknown, rel: "", x0: "1", a: "0", b: "1", xmin: -2, xmax: 2 }
  - title: Egg-Carton Periodic Surface
    group: Multivariable 3D Surfaces
    formula: "sin(x) * cos(y)"
    description: "Helmholtz eigenfunction Δf = −2f with alternating peaks and saddles"
    controls: { f: "sin(x) * cos(y)", dom: unknown, rel: "", x0: "0", a: "0", b: "pi", xmin: -4, xmax: 4 }
  - title: Bivariate 2D Gaussian Bell
    group: Multivariable 3D Surfaces
    formula: "exp(-(x^2 + y^2))"
    description: "Radially symmetric 2D Gaussian with exact gradient and Hessian"
    controls: { f: "exp(-(x^2 + y^2))", dom: unknown, rel: "", x0: "0", a: "-1", b: "1", xmin: -2.5, xmax: 2.5 }
  - title: Radial Sinc Ripple Surface
    group: Multivariable 3D Surfaces
    formula: "sin(sqrt(x^2 + y^2)) / sqrt(x^2 + y^2)"
    description: "3D radial wave sin(r)/r with shared √(x² + y²) subexpression"
    controls: { f: "sin(sqrt(x^2 + y^2)) / sqrt(x^2 + y^2)", dom: unknown, rel: "", x0: "1", a: "-2", b: "2", xmin: -10, xmax: 10 }

  # 9. Gamma, Zeta & Special Integrals (11)
  - title: Euler Gamma Function Γ(x)
    group: Gamma, Zeta & Special Integrals
    formula: "gamma(x)"
    description: "Exact Γ(1/2) = √π, derivative Γ(x)ψ(x), Taylor series at 1/2"
    controls: { f: "gamma(x)", dom: unknown, rel: "", x0: "1/2", a: "1", b: "3", xmin: -3.5, xmax: 5 }
  - title: Log-Gamma Function ln Γ(x)
    group: Gamma, Zeta & Special Integrals
    formula: "logGamma(x)"
    description: "Evaluates to 0 at x = 1 with derivative ψ(x) and polygamma series"
    controls: { f: "logGamma(x)", dom: unknown, rel: "", x0: "1", a: "1", b: "3", xmin: 0.5, xmax: 6 }
  - title: Digamma Function ψ(x)
    group: Gamma, Zeta & Special Integrals
    formula: "digamma(x)"
    description: "Logarithmic derivative of Γ(x) with derivative polygamma(1, x)"
    controls: { f: "digamma(x)", dom: unknown, rel: "", x0: "1", a: "1", b: "3", xmin: 0.5, xmax: 5 }
  - title: Upper Incomplete Gamma Γ(2, x)
    group: Gamma, Zeta & Special Integrals
    formula: "upperGamma(2, x)"
    description: "Derivative −x·e⁻ˣ and Maclaurin series 1 − x²/2 + x³/3"
    controls: { f: "upperGamma(2, x)", dom: unknown, rel: "", x0: "0", a: "0", b: "2", xmin: 0, xmax: 6 }
  - title: Euler Beta Function B(x, 3)
    group: Gamma, Zeta & Special Integrals
    formula: "beta(x, 3)"
    description: "Reduces to 2/(x(x + 1)(x + 2)), partial fractions, ∫₁^∞ = −ln(3/4)"
    controls: { f: "beta(x, 3)", dom: unknown, rel: "", x0: "1", a: "1", b: "infinity", xmin: 0.5, xmax: 5 }
  - title: Riemann Zeta Function ζ(x)
    group: Gamma, Zeta & Special Integrals
    formula: "zeta(x)"
    description: "Exact ζ(2) = π²/6 and ζ(0) = −1/2 with local Taylor expansions"
    controls: { f: "zeta(x)", dom: unknown, rel: "", x0: "2", a: "2", b: "4", xmin: 0.5, xmax: 6 }
  - title: Gauss Error Function erf(x)
    group: Gamma, Zeta & Special Integrals
    formula: "erf(x)"
    description: "Gaussian derivative 2e^(−x²)/√π, limits ±1 at ±∞, odd Maclaurin series"
    controls: { f: "erf(x)", dom: unknown, rel: "", x0: "0", a: "0", b: "1", xmin: -3, xmax: 3 }
  - title: Fresnel Sine Integral S(x)
    group: Gamma, Zeta & Special Integrals
    formula: "fresnelS(x)"
    description: "Derivative sin(πx²/2), antiderivative x·S(x) + cos(πx²/2)/π"
    controls: { f: "fresnelS(x)", dom: unknown, rel: "", x0: "0", a: "0", b: "2", xmin: -4, xmax: 4 }
  - title: Sine Integral Si(x)
    group: Gamma, Zeta & Special Integrals
    formula: "Si(x)"
    description: "Derivative sin(x)/x, antiderivative x·Si(x) + cos(x), series x − x³/18"
    controls: { f: "Si(x)", dom: unknown, rel: "", x0: "0", a: "0", b: "pi", xmin: -12, xmax: 12 }
  - title: Exponential Integral Ei(x)
    group: Gamma, Zeta & Special Integrals
    formula: "Ei(x)"
    description: "Derivative eˣ/x, antiderivative x·Ei(x) − eˣ, Taylor series at 1"
    controls: { f: "Ei(x)", dom: unknown, rel: "", x0: "1", a: "1", b: "2", xmin: -3, xmax: 3 }
  - title: Logarithmic Integral li(x)
    group: Gamma, Zeta & Special Integrals
    formula: "li(x)"
    description: "Prime-counting integral with derivative 1/ln(x) and series at 2"
    controls: { f: "li(x)", dom: unknown, rel: "", x0: "2", a: "2", b: "4", xmin: 0.5, xmax: 6 }

  # 10. Waves, Elliptic & Hypergeometric (8)
  - title: "Hermite Oscillator Mode H₄(x)·e^(-x²/2)"
    group: Waves, Elliptic & Hypergeometric
    formula: "hermiteH(4, x) * exp(-x^2 / 2)"
    description: "Quantum oscillator mode with ∫₋∞^∞ = 12√(2π) and 4 symmetric roots"
    controls: { f: "hermiteH(4, x) * exp(-x^2 / 2)", dom: unknown, rel: "", x0: "0", a: "-infinity", b: "infinity", xmin: -4, xmax: 4 }
  - title: Bessel Cylindrical Wave J₀(x)
    group: Waves, Elliptic & Hypergeometric
    formula: "besselJ(0, x)"
    description: "Derivative −J₁(x) and alternating even Maclaurin series 1 − x²/4 + …"
    controls: { f: "besselJ(0, x)", dom: unknown, rel: "", x0: "2", a: "0", b: "5", xmin: 0, xmax: 15 }
  - title: Dilogarithm Li₂(x)
    group: Waves, Elliptic & Hypergeometric
    formula: "polylog(2, x)"
    description: "Derivative −ln(1 − x)/x and Maclaurin series x + x²/4 + x³/9 + …"
    controls: { f: "polylog(2, x)", dom: unknown, rel: "", x0: "0", a: "0", b: "1/2", xmin: -4, xmax: 1 }
  - title: "Gauss Hypergeometric ₂F₁(1/2, 1/2; 1; x)"
    group: Waves, Elliptic & Hypergeometric
    formula: "hypergeometric([1/2, 1/2], [1], x)"
    description: "Parameter-shifted derivative (1/4)·₂F₁(3/2, 3/2; 2; x) and Maclaurin series"
    controls: { f: "hypergeometric([1/2, 1/2], [1], x)", dom: unknown, rel: "", x0: "0", a: "0", b: "1/2", xmin: -2, xmax: 1 }
  - title: Appell Hypergeometric F₁
    group: Waves, Elliptic & Hypergeometric
    formula: "appellF1(1/2, 1/2, 1/2, 3/2, x, x/2)"
    description: "Two-variable Appell F₁ with F₁(…, 0, 0) = 1 and closed-form derivative"
    controls: { f: "appellF1(1/2, 1/2, 1/2, 3/2, x, x/2)", dom: unknown, rel: "", x0: "0", a: "0", b: "1/2", xmin: -1, xmax: 1 }
  - title: Complete Elliptic Integral K(k)
    group: Waves, Elliptic & Hypergeometric
    formula: "ellipticK(x)"
    description: "K(0) = π/2, analytical derivative via E(k) and K(k), Maclaurin series"
    controls: { f: "ellipticK(x)", dom: unknown, rel: "", x0: "0", a: "0", b: "1/2", xmin: -1, xmax: 1 }
  - title: Incomplete Elliptic Integral F(φ, k)
    group: Waves, Elliptic & Hypergeometric
    formula: "ellipticF(x, 1/2)"
    description: "Derivative 1/√(1 − sin²(x)/4) and odd Taylor expansion"
    controls: { f: "ellipticF(x, 1/2)", dom: unknown, rel: "", x0: "0", a: "0", b: "pi / 2", xmin: -3.5, xmax: 3.5 }
  - title: Incomplete Elliptic Integral Π(n, φ, k)
    group: Waves, Elliptic & Hypergeometric
    formula: "ellipticPi(1/2, x, 1/2)"
    description: "Third-kind elliptic integral with exact derivative and Maclaurin series"
    controls: { f: "ellipticPi(1/2, x, 1/2)", dom: unknown, rel: "", x0: "0", a: "0", b: "pi / 2", xmin: -3.5, xmax: 3.5 }
---

# Symbolic Expression Inspector

Interactive symbolic algebra, calculus, integral transform, series, equation, and bytecode inspector. Pick any of the **72 curated presets** from the **Catalog** sidebar or edit $f(x)$ (or a 2D surface $f(x, y)$) directly in the pinned formula bar. Click any computed pill to copy it.

```math hide pin
f := input((x - 1) * (x - 2) * (x + 2), label: 'f(x) or f(x, y)', simplify: false);
dom := select(
  ['unknown', 'complex', 'real', 'positive', 'nonNegative', 'negative', 'nonPositive', 'nonZero', 'integer', 'even', 'odd'],
  labels: ['Unknown', 'Complex (ℂ)', 'Real (ℝ)', 'Positive (ℝ⁺)', 'Non-Negative (ℝ≥0)', 'Negative (ℝ⁻)', 'Non-Positive (ℝ≤0)', 'Non-Zero (≠0)', 'Integer (ℤ)', 'Even (2ℤ)', 'Odd (2ℤ+1)'],
  default: 0,
  label: 'Domain for x'
)
```

```math hide
rel := input('', label: 'Constraint (e.g. x > 2)');
x0 := input(0, label: 'Point x₀');
a := input(-2, label: 'Lower bound a');
b := input(2, label: 'Upper bound b');
order := slider(1..8, default: 4, step: 1, label: 'Series order n');
xmin := slider(-15..5, default: -3, step: 0.5, label: 'Plot min x');
xmax := slider(-5..15, default: 3, step: 0.5, label: 'Plot max x')
```

```math silent
assume(x, dom);
assume(rel)
```

```math silent
vars := freevars(f);
isMulti := length(vars) >= 2;
loX := min(xmin, xmax - 0.5);
hiX := max(loX + 0.5, xmax);

fSimp := try(simplify(f), '—');
fExpand := try(expand(f), '—');
fFactor := try(factor(f), '—');
fApprox := try(approx(f), '—');
fRat := try(exact(f), '—');

fApart := try(apart(f, x), '—');
fTogether := try(together(f), '—');
fCancel := try(cancel(f), '—');
fCollect := try(collect(expand(f), x), '—');
fNumer := try(numer(f), '—');
fDenom := try(denom(f), '—');

fTrigExp := try(trigexpand(f), '—');
fTrigSimp := try(trigsimplify(f), '—');
fExpForm := try(rewrite(f, 'exp'), '—');
fTrigForm := try(rewrite(f, 'trig'), '—');
fRect := try(torect(f), '—');
fPolar := try(topolar(f), '—');

df := try(diff(f, x), '—');
d2f := try(diff(f, x, order: 2), '—');
d3f := try(diff(f, x, order: 3), '—');
valAtX0 := try(subs(f, x = x0), '—');
slopeAtX0 := try(subs(df, x = x0), '—');
tangent := try(valAtX0 + slopeAtX0 * (x - x0), '—');

antideriv := try(integrate(f, x), '—');
defInt := try(integrate(f, x, a..b), '—');
numInt := if(isMulti, '—', try(nintegrate(f, x, a..b), '—'));
impHalf := if(isMulti, '—', try(integrate(f, x, 0..infinity), '—'));
impFull := if(isMulti, '—', try(integrate(f, x, -infinity..infinity), '—'));

fLaplace := if(isMulti, '—', try(laplace(f, x, s), '—'));
fInvLaplace := if(isMulti, '—', try(ilaplace(f, x, t), '—'));
fFourier := if(isMulti, '—', try(fourier(f, x, omega), '—'));
fInvFourier := if(isMulti, '—', try(ifourier(f, x, t), '—'));

fSeries := if(isMulti, '—', try(series(f, x, at: x0, order: order), '—'));
tPoly := if(isMulti, '—', try(taylor(f, x, at: x0, order: order), '—'));

fSum := if(isMulti, '—', try(sum(f, x, 1..n), '—'));
fAntidiff := if(isMulti, '—', try(antidiff(f, x), '—'));
fProd := if(isMulti, '—', try(product(f, x, 1..n), '—'));

limX0 := if(isMulti, '—', try(limit(f, x, x0), '—'));
limLeft := if(isMulti, '—', try(limit(f, x, x0, direction: 'left'), '—'));
limRight := if(isMulti, '—', try(limit(f, x, x0, direction: 'right'), '—'));
limPosInf := if(isMulti, '—', try(limit(f, x, infinity), '—'));
limNegInf := if(isMulti, '—', try(limit(f, x, -infinity), '—'));

rootsEq := if(isMulti, '—', try(solve(f = 0, x), '—'));
posIneq := if(isMulti, '—', try(solve(f > 0, x), '—'));
critPts := if(isMulti, '—', try(solve(df = 0, x), '—'));
inflPts := if(isMulti, '—', try(solve(d2f = 0, x), '—'));
localMins := if(isMulti, [], try(extrema(f, x, range: loX..hiX, kind: 'min'), []));
localMaxs := if(isMulti, [], try(extrema(f, x, range: loX..hiX, kind: 'max'), []));

mvGrad := if(isMulti, try(gradient(f, vars), '—'), '—');
mvLap := if(isMulti, try(laplacian(f, vars), '—'), '—');
mvHess := if(isMulti, try(hessian(f, vars), '—'), '—');
mvDetH := if(isMulti, try(det(mvHess), '—'), '—');
mvStat := if(isMulti, try(solvesystem([diff(f, x) = 0, diff(f, y) = 0], [x, y]), '—'), '—');

outFormat := format(f);
outLatex := latex(f);
outMathMl := mathml(f);
outBytecode := try(bytecode(f), '—')
```

```math hide
if(
  isMulti,
  plot3d(f, x, y, x: loX..hiX, y: loX..hiX, title: '3D Surface z = f(x, y)', height: 430),
  plot(
    [
      layer(f, label: 'f(x)', color: '#3b82f6'),
      try(layer(df, label: 'df/dx', color: '#10b981'), markers([], label: 'df/dx', visible: false)),
      try(layer(d2f, label: 'd²f/dx²', color: '#f59e0b', visible: false), markers([], label: 'd²f/dx²', visible: false)),
      try(layer(d3f, label: 'd³f/dx³', color: '#ec4899', visible: false), markers([], label: 'd³f/dx³', visible: false)),
      try(layer(tPoly, label: 'Taylor', dashed: true, color: '#8b5cf6', visible: false), markers([], label: 'Taylor', visible: false)),
      try(layer(antideriv, label: '∫ f(x) dx', color: '#06b6d4', visible: false), markers([], label: '∫ f(x) dx', visible: false)),
      try(layer(tangent, label: 'Tangent at x₀', dashed: true, color: '#64748b', visible: false), markers([], label: 'Tangent', visible: false)),
      try(markers(rootsEq, label: 'Roots', color: '#2563eb'), markers([], label: 'Roots', visible: false)),
      markers(localMins, label: 'Local Min', color: '#10b981'),
      markers(localMaxs, label: 'Local Max', color: '#ef4444'),
      vline(x0, label: 'x₀', color: '#94a3b8')
    ],
    x,
    x: loX..hiX,
    title: 'Interactive Plot (Click Legend Items to Toggle Derivatives, Integral, Taylor & Tangent)',
    height: 430
  )
)
```

:::grid 2

:::card 1. Simplification & Normal Forms

| Form | Result |
| --- | --- |
| Simplified | {{fSimp}} |
| Expanded | {{fExpand}} |
| Factored | {{fFactor}} |
| Approximated | {{fApprox}} |
| Rationalized | {{fRat}} |

:::

:::card 2. Rational & Polynomial Algebra

| Operation | Result |
| --- | --- |
| Partial Fractions | {{fApart}} |
| Together | {{fTogether}} |
| Canceled (GCD) | {{fCancel}} |
| Collected in $x$ | {{fCollect}} |
| Numerator | {{fNumer}} |
| Denominator | {{fDenom}} |

:::

:::card 3. Trigonometric & Complex Forms

| Operation | Result |
| --- | --- |
| Trig Expanded | {{fTrigExp}} |
| Trig Simplified | {{fTrigSimp}} |
| Exponential Form | {{fExpForm}} |
| Trigonometric Form | {{fTrigForm}} |
| Rectangular Form | {{fRect}} |
| Polar Form | {{fPolar}} |

:::

:::card 4. Differentiation

| Operator | Result |
| --- | --- |
| $\frac{df}{dx}$ | {{df}} |
| $\frac{d^2 f}{dx^2}$ | {{d2f}} |
| $\frac{d^3 f}{dx^3}$ | {{d3f}} |
| Slope at $x_0$ | {{slopeAtX0}} |
| Tangent at $x_0$ | {{tangent}} |

:::

:::card 5. Integration & Improper Integrals

| Integral | Result |
| --- | --- |
| Indefinite $\int f(x) \, dx$ | {{antideriv}} |
| Definite $\int_a^b f(x) \, dx$ | {{defInt}} |
| Numerical $\int_a^b f(x) \, dx$ | {{numInt}} |
| Half-Line $\int_0^\infty f(x) \, dx$ | {{impHalf}} |
| Full-Line $\int_{-\infty}^\infty f(x) \, dx$ | {{impFull}} |

:::

:::card 6. Integral Transforms

| Transform | Result |
| --- | --- |
| Laplace $\mathcal{L}\{f\}(s)$ | {{fLaplace}} |
| Inverse Laplace $\mathcal{L}^{-1}\{f\}(t)$ | {{fInvLaplace}} |
| Fourier $\mathcal{F}\{f\}(\omega)$ | {{fFourier}} |
| Inverse Fourier $\mathcal{F}^{-1}\{f\}(t)$ | {{fInvFourier}} |

:::

:::card 7. Power, Laurent & Puiseux Series

| Expansion (at $x_0$, order $n$ = {{order}}) | Result |
| --- | --- |
| Formal Series | {{fSeries}} |
| Truncated Polynomial | {{tPoly}} |

:::

:::card 8. Sums & Products

| Discrete Operator | Result |
| --- | --- |
| Summation $\sum_{x=1}^n f(x)$ | {{fSum}} |
| Antidifference $\Delta^{-1} f(x)$ | {{fAntidiff}} |
| Product $\prod_{x=1}^n f(x)$ | {{fProd}} |

:::

:::card 9. Evaluation & Limits

| Quantity | Result |
| --- | --- |
| $f(x_0)$ | {{valAtX0}} |
| $\lim_{x \to x_0} f(x)$ | {{limX0}} |
| $\lim_{x \to x_0^-} f(x)$ | {{limLeft}} |
| $\lim_{x \to x_0^+} f(x)$ | {{limRight}} |
| $\lim_{x \to +\infty} f(x)$ | {{limPosInf}} |
| $\lim_{x \to -\infty} f(x)$ | {{limNegInf}} |

:::

:::card 10. Equations, Roots & Extrema

| Condition | Result |
| --- | --- |
| Roots $f(x) = 0$ | {{rootsEq}} |
| Positive $f(x) > 0$ | {{posIneq}} |
| Critical $\frac{df}{dx} = 0$ | {{critPts}} |
| Inflection $\frac{d^2 f}{dx^2} = 0$ | {{inflPts}} |
| Local Minima on $[x_{\min}, x_{\max}]$ | {{localMins}} |
| Local Maxima on $[x_{\min}, x_{\max}]$ | {{localMaxs}} |

:::

:::card 11. Multivariable Calculus

| Operator | Result |
| --- | --- |
| Free Variables | {{vars}} |
| Gradient $\nabla f$ | {{mvGrad}} |
| Laplacian $\Delta f$ | {{mvLap}} |
| Hessian $H$ | {{mvHess}} |
| Hessian Det $\det(H)$ | {{mvDetH}} |
| Stationary $\nabla f = 0$ | {{mvStat}} |

:::

:::card 12. Outputs & Bytecode VM

| Representation | Value |
| --- | --- |
| Canonical String | {{outFormat}} |
| LaTeX Source | {{outLatex}} |

:::details Raw MathML & Bytecode VM Disassembly

```math hide
outMathMl
```

```math hide
outBytecode
```

:::

:::

:::
