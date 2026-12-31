---
name: data-symbolic
description: Exact Computer Algebra System in package:data/symbolic.dart covering canonical n-ary ASTs, Number tower vs RealNumber rules, Assumptions, analytical calculus, ODE/system solving, and bytecode compilation.
---

# Symbolic Computation & CAS (`package:data/symbolic.dart`)

Import `package:data/symbolic.dart` for exact multivariate symbolic `Expr` trees (distinct from univariate numeric `Polynomial<T>` in `package:data/polynomial.dart`).

## Canonical AST Construction & Numeric Tower

- **Parsing (Primary)**: Construct symbolic expressions from text with `Expr.parse('x^3 + sin(x)')` (`ExprSyntax.standard`, zero built-in aliases unless `aliases` are passed). Parsing is the preferred and cleanest way to build non-trivial formulas.
- **Programmatic AST Nodes**: For dynamic AST assembly, use atomic nodes (`Variable('x')`, `Constant.pi`, `Constant.e`, `Constant.infinity`, `Constant.undefined`), the unified `Number` tower (`IntegerNumber.of`, `FractionNumber.of`, `ComplexNumber(real, imag)`, `ComplexNumber.i`, `RealNumber`), n-ary operators (`Add.of([...])`, `Mul.of([...])`, `Pow.of(base, exp)` or Dart `+`, `-`, `*`, `/`, `.pow(...)` — there are **no** `Sub`, `Div`, `Neg`, or `Exp` AST classes), and canonical `Fn.*` factories (`Fn.sin(x)`, `Fn.ln(x)`, `Fn.sqrt(x)`, `Fn.gamma(x)`, `Fn.lambertW(x)`), never untyped string calls.
- **Exact vs Floating-Point Semantics**: Keep coefficients exact (`IntegerNumber`, `FractionNumber`) for algebraic simplification, factoring, and integration. `RealNumber` inputs always stay numeric and never auto-infer into rationals or radicals (use explicit `.rationalize()` when conversion is desired).

## Simplification, Calculus & Solvers

- **Assumptions**: Pass `assumptions: Assumptions(domains: {'x': VariableDomain.positive})` and `VariableBounds` to `.simplify()`, `.simplifyTrig()`, `.integrate()`, `.limit()`, and `.solve()`.
- **Algebra**: `.simplify()`, `.expand()`, `.factor()`, `.apart('x')`, `.together()`, `.cancel()`, `.expandTrig()`, `.simplifyTrig()`.
- **Calculus & Transforms**: `.derivative('x', order: 1)`, `.integrate('x', from: ..., to: ...)` (returns an unevaluated `Integral` AST node rather than throwing when non-elementary), `.limit('x', 0)`, `.series('x', order: 5)`, `.toPuiseuxSeries('x')`, `.sum('k', ...)`, `.product('k', ...)`, `.laplaceTransform('t', 's')`, `.inverseLaplaceTransform('s', 't')`, `.fourierTransform('t', 'w')`, and `.inverseFourierTransform('w', 't')`.
- **Multivariable & Matrices**: `.gradient(['x', 'y'])`, `.hessian(...)`, `exprs.jacobian(...)` returning `Vector<Expr>` and `Matrix<Expr>`, plus `ExprField` / `ExprDataType`.
- **Solvers**: `.solve('x')` (returns expressions or `RootSum`), `solveInequality(rel, 'x')`, `[eq1, eq2].solve(['x', 'y'])` (Gröbner basis / nonlinear systems), `.solveOde('y', 'x')`, and coupled linear ODE systems `a.expm('t')` / `a.solveOdeSystem(independent: 't')`.
- **Typesetting & Compilation**: `.toLatex()`, `.toMathMl()`, and fast bytecode VM compilation via `.toFunction1D('x')`, `.toComplexFunction1D('z')`, and `.toVectorFunction(['x', 'y'])`.

```dart
import 'package:data/symbolic.dart';

void main() {
  final df = Expr.parse('x^3 + sin(x)').derivative('x').simplify();
  final fn = df.toFunction1D('x');
  final roots = Expr.parse('x^2 - 4').solve('x');
  assert(fn(0.0) == 1.0 && roots.length == 2);
}
```
