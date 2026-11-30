---
name: data-symbolic
description: Exact Computer Algebra System in package:data/symbolic.dart covering canonical n-ary ASTs, Number tower vs RealNumber rules, Assumptions, analytical calculus, ODE/system solving, and bytecode compilation.
---

# Symbolic Computation & CAS (`package:data/symbolic.dart`)

Import `package:data/symbolic.dart` for exact multivariate symbolic `Expr` trees (distinct from univariate numeric `Polynomial<T>` in `package:data/polynomial.dart`).

## Canonical AST Construction & Numeric Tower

- **Atomic Nodes**: `Variable('x')`, `Constant.pi`, `Constant.e`, `Constant.infinity`, `Constant.undefined`, and unified `Number` hierarchy (`IntegerNumber.of`, `FractionNumber.of`, `ComplexNumber(real, imag)`, `ComplexNumber.i`, `RealNumber`).
- **Operators & Functions**: There are **no** `Sub`, `Div`, `Neg`, or `Exp` AST classes:
  - Build sums/products/powers with `Add.of([...])`, `Mul.of([...])`, `Pow.of(base, exp)` or Dart operators (`+`, `-`, `*`, `/`, `.pow(...)`).
  - Construct math/special calls via canonical factories on `Fn.*` (`Fn.sin(x)`, `Fn.ln(x)`, `Fn.sqrt(x)`, `Fn.gamma(x)`, `Fn.lambertW(x)`), never untyped string calls.
  - Parse text with `Expr.parse('sin(x)^2 + cos(x)^2')` (`ExprSyntax.standard`).
- **Exact vs Floating-Point Semantics**: Keep coefficients exact (`IntegerNumber`, `FractionNumber`) for algebraic simplification, factoring, and integration. `RealNumber` inputs always stay numeric and never auto-infer into rationals or radicals (use explicit `.rationalize()` when conversion is desired).

## Simplification, Calculus & Solvers

- **Assumptions**: Pass `assumptions: Assumptions(domains: {'x': VariableDomain.positive})` and `VariableBounds` to `.simplify()`, `.simplifyTrig()`, `.integrate()`, `.limit()`, and `.solve()`.
- **Algebra**: `.simplify()`, `.expand()`, `.factor()`, `.apart('x')`, `.together()`, `.cancel()`, `.expandTrig()`, `.simplifyTrig()`.
- **Calculus**: `.derivative('x', order: 1)`, `.integrate('x', from: ..., to: ...)` (returns an unevaluated `Integral` AST node rather than throwing when non-elementary), `.limit('x', 0)`, `.series('x', order: 5)`, `.toPuiseuxSeries('x')`, `.sum('k', ...)`, `.product('k', ...)`.
- **Multivariable & Matrices**: `.gradient(['x', 'y'])`, `.hessian(...)`, `exprs.jacobian(...)` returning `Vector<Expr>` and `Matrix<Expr>`, plus `ExprField` / `ExprDataType`.
- **Solvers**: `.solve('x')` (returns expressions or `RootSum`), `[eq1, eq2].solve(['x', 'y'])` (Gröbner basis / nonlinear systems), and `.solveOde('y', 'x')`.
- **Typesetting & Compilation**: `.toLatex()`, `.toMathMl()`, and fast bytecode VM compilation via `.toFunction1D('x')`, `.toComplexFunction1D('z')`, and `.toVectorFunction(['x', 'y'])`.

```dart
import 'package:data/symbolic.dart';

void main() {
  const x = Variable('x');
  final df = (x.pow(3) + Fn.sin(x)).derivative('x').simplify();
  final fn = df.toFunction1D('x');
  final roots = (x.pow(2) - IntegerNumber.of(4)).solve('x');
  assert(fn(0.0) == 1.0 && roots.length == 2);
}
```
