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
///   [SummationExtension.sum] / `product`, and
///   [LaplaceTransformExtension.laplaceTransform] /
///   [LaplaceTransformExtension.inverseLaplaceTransform], and
///   [FourierTransformExtension.fourierTransform] /
///   [FourierTransformExtension.inverseFourierTransform].
/// - **Multivariable & Symbolic Linear Algebra**: [MultivariableExtension]
///   computes `gradient`, `hessian`, and [MultivariableIterableExtension.jacobian]
///   over `Vector<Expr>` and `Matrix<Expr>` using [ExprField] / [ExprDataType];
///   [SymbolicMatrixExtension] provides exact Bareiss determinants, adjugates,
///   and symbolic eigenvalues.
/// - **Equations, Systems & Differential Equations**: Exact and Gröbner-basis
///   [SolverExtension.solve], [SystemSolverExtension.solve],
///   [InequalitySolverExtension.solveInequality], [OdeExtension.solveOde], and
///   coupled linear ODE systems ([OdeSystemMatrixExtension],
///   [OdeSystemIterableExtension]).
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
///
/// @docImport 'src/symbolic/algebra/expand.dart' show ExpandExtension;
/// @docImport 'src/symbolic/algebra/factor.dart' show FactorExtension;
/// @docImport 'src/symbolic/algebra/orthogonal.dart' show chebyshevT;
/// @docImport 'src/symbolic/algebra/rational.dart' show RationalFunctionExtension;
/// @docImport 'src/symbolic/assumptions.dart' show Assumptions, VariableBounds;
/// @docImport 'src/symbolic/ast.dart';
/// @docImport 'src/symbolic/calculus/differentiation.dart' show DifferentiationExtension;
/// @docImport 'src/symbolic/calculus/fourier.dart' show FourierTransformExtension;
/// @docImport 'src/symbolic/calculus/integration/integration.dart' show IntegrationExtension;
/// @docImport 'src/symbolic/calculus/laplace.dart' show LaplaceTransformExtension;
/// @docImport 'src/symbolic/calculus/limit.dart' show LimitExtension;
/// @docImport 'src/symbolic/calculus/multivariable.dart' show MultivariableExtension, MultivariableIterableExtension;
/// @docImport 'src/symbolic/calculus/puiseux_series.dart' show PuiseuxSeriesExtension;
/// @docImport 'src/symbolic/calculus/series.dart' show SeriesExtension;
/// @docImport 'src/symbolic/calculus/summation.dart' show SummationExtension;
/// @docImport 'src/symbolic/compiler.dart' show CompilerExtension;
/// @docImport 'src/symbolic/compiler/evaluator.dart' show BytecodeEvaluator;
/// @docImport 'src/symbolic/functions/fn.dart' show Fn;
/// @docImport 'src/symbolic/linear/matrix.dart' show SymbolicMatrixExtension;
/// @docImport 'src/symbolic/parser.dart' show ExprSyntax;
/// @docImport 'src/symbolic/solver/inequality.dart' show InequalitySolverExtension;
/// @docImport 'src/symbolic/solver/ode.dart' show OdeExtension;
/// @docImport 'src/symbolic/solver/ode_system.dart' show OdeSystemIterableExtension, OdeSystemMatrixExtension;
/// @docImport 'src/symbolic/solver/system.dart' show SystemSolverExtension;
/// @docImport 'src/symbolic/solver/univariate.dart' show SolverExtension;
/// @docImport 'src/symbolic/textualization/latex.dart' show LatexExtension;
/// @docImport 'src/symbolic/textualization/mathml.dart' show MathMlExtension;
/// @docImport 'src/symbolic/type/expr_data_type.dart' show ExprDataType, ExprField;
library;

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
        BinaryFunctionSpec,
        ComplexBinaryEval,
        ComplexTernaryEval,
        ComplexUnaryEval,
        ComplexVariadicEval,
        FunctionDerivativeRule,
        FunctionLatexFormatter,
        FunctionMathMlFormatter,
        FunctionSpecInternalExtension,
        FunctionTextFormatter,
        OptionalBinaryFunctionSpec,
        RealBinaryEval,
        RealTernaryEval,
        RealUnaryEval,
        RealVariadicEval,
        RichChildFormatter,
        SymbolicFunctionSpec,
        TernaryFunctionSpec,
        TextChildFormatter,
        UnaryFunctionSpec,
        VariadicFunctionSpec,
        compareStructural,
        kFlagHasBinder,
        kFlagHasComplex,
        kFlagHasOrder,
        kFlagHasReal,
        kFlagHasRelational,
        kFlagHasSpecial,
        kFlagHasVariable,
        kFlagSimplified,
        kStructuralFlagsMask,
        realScalarValue;
export 'src/symbolic/calculus/differentiation.dart'
    show DifferentiationExtension;
export 'src/symbolic/calculus/fourier.dart' show FourierTransformExtension;
export 'src/symbolic/calculus/integration/integration.dart'
    show IntegrationBound, IntegrationExtension;
export 'src/symbolic/calculus/laplace.dart' show LaplaceTransformExtension;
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
export 'src/symbolic/solver/inequality.dart' show InequalitySolverExtension;
export 'src/symbolic/solver/ode.dart' show OdeExtension;
export 'src/symbolic/solver/ode_system.dart'
    show OdeSystemIterableExtension, OdeSystemMatrixExtension;
export 'src/symbolic/solver/polynomial_system.dart' show PolynomialSystemMethod;
export 'src/symbolic/solver/system.dart' show SystemSolverExtension;
export 'src/symbolic/solver/univariate.dart' show SolverExtension;
export 'src/symbolic/textualization/latex.dart' show LatexExtension;
export 'src/symbolic/textualization/mathml.dart'
    show MathMlExtension, PowerSeriesMathMlExtension;
export 'src/symbolic/textualization/string.dart' show TextExtension;
export 'src/symbolic/type/expr_data_type.dart'
    show ExprDataType, ExprEquality, ExprField, exprDataType;
