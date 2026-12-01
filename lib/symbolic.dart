/// Symbolic mathematics, computer algebra, exact calculus, and equation solving.
///
/// Operates on immutable multivariate [Expr] AST trees, distinct from the
/// typed univariate polynomial ring `K[x]` in `package:data/polynomial.dart`
/// (for example, top-level [chebyshevT] returns an exact symbolic [Expr],
/// whereas `Polynomial.chebyshevT` returns a typed numeric polynomial).
///
/// ## Core Capabilities
///
/// - **Canonical Unified AST & Exact Numbers**: Built from immutable [Variable],
///   [Constant] (`Constant.pi`, `Constant.e`, `Constant.infinity`), and
///   arbitrary-precision exact [Number] nodes ([IntegerNumber],
///   [FractionNumber], [RealNumber], [ComplexNumber]) combined via n-ary
///   [Add], [Mul], [Pow], relational expressions, piecewise expressions, and
///   canonical [Fn] function calls parsed cleanly via [Expr.parse] and
///   [ExprSyntax].
/// - **Domain Assumptions & Simplification**: [Assumptions] and [VariableBounds]
///   govern branch cuts, radical simplification, trigonometric/hyperbolic
///   rewriting, polynomial [ExpandExtension.expand], [FactorExtension.factor],
///   and partial-fraction decomposition ([RationalFunctionExtension.apart]).
/// - **Analytical Calculus**: Arbitrary-order [DifferentiationExtension.derivative],
///   Hermite/Risch/heuristic [IntegrationExtension.integrate] (returning
///   unevaluated [Integral] or `RootSum` nodes when no closed form exists),
///   Gruntz/L'Hôpital [LimitExtension.limit], Taylor/Puiseux [SeriesExtension.series]
///   and [PuiseuxSeriesExtension.toPuiseuxSeries], and closed-form
///   [SummationExtension.sum] / `product`.
/// - **Multivariable & Symbolic Linear Algebra**: [MultivariableExtension]
///   computes `gradient`, `hessian`, and [MultivariableIterableExtension.jacobian]
///   over `Vector<Expr>` and `Matrix<Expr>` using [ExprField] / [ExprDataType];
///   [SymbolicMatrixExtension] provides exact Bareiss determinants, adjugates,
///   and symbolic eigenvalues.
/// - **Equations, Systems & Differential Equations**: Exact and Gröbner-basis
///   [SolverExtension.solve], [SystemSolverExtension.solve], and
///   first/second-order [OdeExtension.solveOde].
/// - **Typesetting & Bytecode VM Compilation**: Publication-quality
///   [LatexExtension.toLatex] and [MathMlExtension.toMathMl] rendering, plus
///   fast compiled real and complex evaluators via [CompilerExtension.toFunction1D]
///   and [BytecodeEvaluator].
///
/// ## Example
///
/// ```dart
/// import 'package:data/symbolic.dart';
///
/// void main() {
///   const x = Variable('x');
///   final f = (x.pow(3) + Fn.sin(x)).derivative('x').simplify();
///   print(f.toLatex()); // \cos(x) + 3 {x}^{2}
///   final fn = f.toFunction1D('x');
///   print(fn(0.0)); // 1.0
/// }
/// ```
library;

import 'src/symbolic/algebra/expand.dart' show ExpandExtension;
import 'src/symbolic/algebra/factor.dart' show FactorExtension;
import 'src/symbolic/algebra/orthogonal.dart' show chebyshevT;
import 'src/symbolic/algebra/rational.dart' show RationalFunctionExtension;
import 'src/symbolic/assumptions.dart' show Assumptions, VariableBounds;
import 'src/symbolic/ast.dart';
import 'src/symbolic/calculus/differentiation.dart'
    show DifferentiationExtension;
import 'src/symbolic/calculus/integration/integration.dart'
    show IntegrationExtension;
import 'src/symbolic/calculus/limit.dart' show LimitExtension;
import 'src/symbolic/calculus/multivariable.dart'
    show MultivariableExtension, MultivariableIterableExtension;
import 'src/symbolic/calculus/puiseux_series.dart' show PuiseuxSeriesExtension;
import 'src/symbolic/calculus/series.dart' show SeriesExtension;
import 'src/symbolic/calculus/summation.dart' show SummationExtension;
import 'src/symbolic/compiler.dart' show CompilerExtension;
import 'src/symbolic/compiler/evaluator.dart' show BytecodeEvaluator;
import 'src/symbolic/functions/fn.dart' show Fn;
import 'src/symbolic/linear/matrix.dart' show SymbolicMatrixExtension;
import 'src/symbolic/parser.dart' show ExprSyntax;
import 'src/symbolic/solver/ode.dart' show OdeExtension;
import 'src/symbolic/solver/system.dart' show SystemSolverExtension;
import 'src/symbolic/solver/univariate.dart' show SolverExtension;
import 'src/symbolic/textualization/latex.dart' show LatexExtension;
import 'src/symbolic/textualization/mathml.dart' show MathMlExtension;
import 'src/symbolic/type/expr_data_type.dart' show ExprDataType, ExprField;

export 'src/symbolic/algebra/approximate.dart' show ApproximationExtension;
export 'src/symbolic/algebra/expand.dart' show ExpandExtension;
export 'src/symbolic/algebra/factor.dart' show FactorExtension;
export 'src/symbolic/algebra/orthogonal.dart'
    show chebyshevT, chebyshevU, hermiteH, hermiteHe, laguerreL, legendreP;
export 'src/symbolic/algebra/rational.dart'
    show PolynomialDivisionResult, RationalFunctionExtension;
export 'src/symbolic/algebra/simplify.dart' show SimplifierExtension;
export 'src/symbolic/algebra/trig.dart'
    show RewriteTarget, TrigRewriteExtension;
export 'src/symbolic/assumptions.dart' show Assumptions, VariableBounds;
export 'src/symbolic/ast.dart'
    hide
        kFlagHasBinder,
        kFlagHasComplex,
        kFlagHasOrder,
        kFlagHasReal,
        kFlagHasRelational,
        kFlagHasSpecial,
        kFlagHasVariable,
        kFlagSimplified,
        kStructuralFlagsMask;
export 'src/symbolic/calculus/differentiation.dart'
    show DifferentiationExtension;
export 'src/symbolic/calculus/integration/integration.dart'
    show IntegrationBound, IntegrationExtension;
export 'src/symbolic/calculus/limit.dart' show LimitExtension;
export 'src/symbolic/calculus/multivariable.dart'
    show MultivariableExtension, MultivariableIterableExtension;
export 'src/symbolic/calculus/puiseux_series.dart'
    show PuiseuxSeries, PuiseuxSeriesExtension;
export 'src/symbolic/calculus/series.dart' show PowerSeries, SeriesExtension;
export 'src/symbolic/calculus/summation.dart' show SummationExtension;
export 'src/symbolic/compiler.dart'
    show CompilerExtension, CompilerIterableExtension;
export 'src/symbolic/compiler/evaluator.dart' show BytecodeEvaluator;
export 'src/symbolic/functions/fn.dart' show Fn;
export 'src/symbolic/linear/matrix.dart'
    show SymbolicEigenpair, SymbolicMatrixExtension, SymbolicVectorExtension;
export 'src/symbolic/parser.dart' show ExprFunctionInfo, ExprSyntax;
export 'src/symbolic/solver/ode.dart' show OdeExtension;
export 'src/symbolic/solver/polynomial_system.dart' show PolynomialSystemMethod;
export 'src/symbolic/solver/system.dart' show SystemSolverExtension;
export 'src/symbolic/solver/univariate.dart' show SolverExtension;
export 'src/symbolic/textualization/latex.dart' show LatexExtension;
export 'src/symbolic/textualization/mathml.dart'
    show MathMlExtension, PowerSeriesMathMlExtension;
export 'src/symbolic/textualization/string.dart' show TextExtension;
export 'src/symbolic/type/expr_data_type.dart'
    show ExprDataType, ExprEquality, ExprField, exprDataType;
