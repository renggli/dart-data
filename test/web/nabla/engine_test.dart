import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart' as stats;
import 'package:data/symbolic.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../../../web/nabla/src/engine/commands.dart';
import '../../../web/nabla/src/engine/evaluator.dart';
import '../../../web/nabla/src/model/environment.dart';
import '../../../web/nabla/src/model/plot_svg.dart';
import '../../../web/nabla/src/model/serialization.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/shared/graph/model/dataset_2d.dart';
import '../../../web/shared/graph/model/dataset_3d.dart';
import '../../../web/shared/graph/model/style.dart';

void main() {
  group('NablaEvaluator algebra & assumptions', () {
    test('evaluates simplify, expand, factor, and solve', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('simplify(x + x + 1)').value)
          .equals(ExprValue(Expr.parse('1 + 2*x')));
      check(eval.evaluate('cancel((x^2 - 1)/(x - 1))').value)
          .equals(ExprValue(Expr.parse('1 + x')));
      check(eval.evaluate('expand((x + 1)^2)').value)
          .equals(ExprValue(Expr.parse('1 + 2*x + x^2')));
      check(
        (eval.evaluate('solve(x^2 - 5*x + 6 = 0, x)').value as ListValue)
            .elements,
      ).unorderedEquals([
        ExprValue(IntegerNumber.two),
        ExprValue(IntegerNumber.of(3)),
      ]);
    });

    test('respects assume and domain: positive', () {
      final eval = NablaEvaluator();
      check(eval.evaluate("simplify(sqrt(x^2), domain: 'positive')").value)
          .equals(const ExprValue(Variable('x')));
      eval.evaluate("assume(y, 'positive')");
      check(eval.evaluate('sqrt(y^2)').value)
          .equals(const ExprValue(Variable('y')));
    });
  });

  group('NablaEvaluator calculus & named options', () {
    test('evaluates derivative, integrate, limit, series, and gradient', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('derivative(x^3, x, order: 2)').value)
          .equals(ExprValue(Expr.parse('6*x')));
      check(eval.evaluate('integrate(sin(x), x, 0..pi)').value)
          .equals(ExprValue(IntegerNumber.two));
      check(eval.evaluate("limit(1/x, x, 0, direction: 'right')").value)
          .equals(const ExprValue(Constant.infinity));
      check(eval.evaluate('series(exp(x), x, order: 3)').value)
          .isA<SeriesValue>();
      check(eval.evaluate('gradient(x^2 + y^2, [x, y])').value)
          .isA<VectorValue>();
      check(eval.evaluate('sum(k, k, 1..n)').value).isA<ExprValue>();
      check(eval.evaluate('product(k, k, 1..4)').value)
          .equals(ExprValue(IntegerNumber.of(24)));
    });

    test('resolves dynamic symbol lists from freeVariables() and bound variables', () {
      final eval = NablaEvaluator();
      eval.evaluate('f := x^3 - 3*x*y^2');
      eval.evaluate('vs := freeVariables(f)');
      check(
        eval.evaluate('gradient(f, freeVariables(f))').value.toCanonicalText(),
      ).equals('[3 * x ^ 2 - 3 * y ^ 2, -6 * x * y]');
      check(eval.evaluate('gradient(f, vs)').value.toCanonicalText())
          .equals('[3 * x ^ 2 - 3 * y ^ 2, -6 * x * y]');
      check(eval.evaluate('hessian(f, vs)').value.toCanonicalText())
          .equals('[[6 * x, -6 * y], [-6 * y, -6 * x]]');
      check(eval.evaluate('laplacian(f, vs)').value.toCanonicalText())
          .equals('0');
      check(
        eval.evaluate('integrateMultiple(x * y, vs)').value.toCanonicalText(),
      ).equals('1/4 * x ^ 2 * y ^ 2');
      check(
        eval
            .evaluate('solveSystem(gradient(x^2 + y^2, vs), vs)')
            .value
            .toCanonicalText(),
      ).equals('[[x == 0, y == 0]]');

      // Bound session variables matching freeVariables() names stay scoped as
      // free variables in direct CallNode symbol lists (e.g. freeVariables(f)).
      eval.evaluate('x := 10');
      eval.evaluate('y := 20');
      check(
        eval.evaluate('gradient(f, freeVariables(f))').value.toCanonicalText(),
      ).equals('[3 * x ^ 2 - 3 * y ^ 2, -6 * x * y]');
      check(
        eval
            .evaluate('gradient(x^3 - 3*x*y^2, freeVariables(f))')
            .value
            .toCanonicalText(),
      ).equals('[3 * x ^ 2 - 3 * y ^ 2, -6 * x * y]');
      check(
        eval
            .evaluate('hessian(x^3 - 3*x*y^2, freeVariables(f))')
            .value
            .toCanonicalText(),
      ).equals('[[6 * x, -6 * y], [-6 * y, -6 * x]]');
      check(
        eval
            .evaluate(
              'solveSystem(gradient(f, freeVariables(f)), freeVariables(f))',
            )
            .value
            .toCanonicalText(),
      ).equals('[[x == 0, y == 0]]');
      check(eval.evaluate('gradient(x^2, x)').value.toCanonicalText())
          .equals('[2 * x]');
      check(eval.evaluate("gradient(x^2, 'x')").value.toCanonicalText())
          .equals('[2 * x]');
      check(
        eval
            .evaluate("gradient(x^2 + y^2, [if(true, 'x', 'z'), 'y'])")
            .value
            .toCanonicalText(),
      ).equals('[2 * x, 2 * y]');
    });
  });

  group('NablaEvaluator plotting & numeric', () {
    test('builds 2D, parametric, 3D, complex, and ODE plots', () {
      final eval = NablaEvaluator();
      final r = eval.evaluate('rng := -2..2').value;
      check(r).isA<RangeValue>();
      check((r as RangeValue).toCanonicalText()).equals('-2..2');

      final p2dAuto =
          eval.evaluate('plot(sin(x), x: -pi..pi, grid: false)').value
              as PlotValue;
      check(p2dAuto.minY).isNull;
      check(p2dAuto.maxY).isNull;
      check(p2dAuto.showGrid).isFalse;
      final roundTripAuto = valueFromJson(valueToJson(p2dAuto)) as PlotValue;
      check(roundTripAuto.minY).isNull;
      check(roundTripAuto.maxY).isNull;
      check(roundTripAuto.showGrid).isFalse;

      final p2d = eval
          .evaluate("plot(sin(x), x: -pi..pi, y: rng, title: 'Wave')")
          .value;
      check(p2d).isA<PlotValue>();
      check((p2d as PlotValue).title).equals('Wave');
      check(p2d.is3d).isFalse;
      check(p2d.minY).equals(-2.0);
      check(p2d.maxY).equals(2.0);
      check(p2d.layers.length).equals(1);
      final roundTrip2d = valueFromJson(valueToJson(p2d)) as PlotValue;
      check(roundTrip2d).equals(p2d);

      final pParam = eval
          .evaluate('plot(parametric([cos(t), sin(t)], t, range: 0..6.28))')
          .value;
      check((pParam as PlotValue).layers.single is ParametricPlotLayer).isTrue;

      final p3d = eval
          .evaluate(
            'plot3D(surface(x^2 + y^2, [x, y], grid: 16), x: -2..2, y: -2..2, height: 420)',
          )
          .value;
      check((p3d as PlotValue).is3d).isTrue;
      check(p3d.layers.single is SurfacePlotLayer).isTrue;
      check(p3d.height).equals(420.0);
      final roundTrip3d = valueFromJson(valueToJson(p3d)) as PlotValue;
      check(roundTrip3d.is3d).isTrue;
      check(roundTrip3d.yVariable).equals('y');
      check(roundTrip3d.height).equals(420.0);

      final pC = eval
          .evaluate(
            'plot(complex(z^2, z, contours: false), x: -2..2, y: -2..2)',
          )
          .value;
      check((pC as PlotValue).layers.single is ComplexPlotLayer).isTrue;
      check(pC.minX).equals(-2.0);
      check(pC.maxX).equals(2.0);
      check((pC.layers.single as ComplexPlotLayer).contours).isFalse;
      final roundTripC = valueFromJson(valueToJson(pC)) as PlotValue;
      check((roundTripC.layers.single as ComplexPlotLayer).contours).isFalse;

      final pOde = eval
          .evaluate(
            "plot(ode(-y, y, t, initialValue: 1, range: 0..2, method: 'rk4'))",
          )
          .value;
      final odeL = (pOde as PlotValue).layers.single as OdePlotLayer;
      check(odeL.method).equals('rk4');
      check(odeL.xs.length).equals(400);
      check(odeL.ys.length).equals(400);
      check((odeL.ys.last - 0.1353352832366127).abs() < 1e-4).isTrue;
      final roundTripOde = valueFromJson(valueToJson(pOde)) as PlotValue;
      final rtOdeL = roundTripOde.layers.single as OdePlotLayer;
      check(rtOdeL.method).equals('rk4');
      check(rtOdeL.xs.length).equals(400);
      check(rtOdeL.ys.length).equals(400);

      final pOdeStiff = eval
          .evaluate(
            "plot(ode(-10*y, y, t, initialValue: 1, range: 0..2, method: 'radau5'))",
          )
          .value;
      final stiffL = (pOdeStiff as PlotValue).layers.single as OdePlotLayer;
      check(stiffL.method).equals('radau5');
      check((stiffL.ys.last - 2.061153622438558e-9).abs() < 1e-5).isTrue;

      final stepCounts = <String, int>{};
      for (final m in ['dormandPrince45', 'rk4', 'bdf2', 'radau5']) {
        final p =
            eval
                    .evaluate(
                      "plot(ode(y * (1 - y), y, t, initialValue: 0.2, range: 0..8, method: '$m', stepSize: 0.25, showSteps: true))",
                    )
                    .value
                as PlotValue;
        final ol = p.layers.single as OdePlotLayer;
        check(ol.showSteps).isTrue;
        check(ol.stepXs).isNotNull();
        check(ol.stepYs).isNotNull();
        check(ol.stepXs!.length).equals(ol.stepYs!.length);
        stepCounts[m] = ol.stepXs!.length;
      }
      check(stepCounts.values.toSet().length).equals(4);
      check(stepCounts['rk4']).equals(33);

      final badStep = eval
          .evaluate(
            'plot(ode(-y, y, t, initialValue: 1, range: 0..2, stepSize: 0))',
          )
          .value;
      check(badStep).isA<ErrorValue>();

      final pVf = eval
          .evaluate(
            'plot(vectorField([-y, x], [x, y], grid: 6), x: -3..3, y: -3..3)',
          )
          .value;
      final vfL = (pVf as PlotValue).layers.single as VectorFieldPlotLayer;
      check(vfL.grid).equals(6);

      final pHm = eval
          .evaluate(
            'plot(scalarField(x^2 + y^2, [x, y], grid: 16), x: -3..3, y: -3..3)',
          )
          .value;
      final hmL = (pHm as PlotValue).layers.single as ScalarFieldPlotLayer;
      check(hmL.grid).equals(16);

      final pVf3 = eval
          .evaluate(
            'plot3D(vectorField3D([-y, x, w], [x, y, w], grid: 3), x: -2..2, y: -1..1, z: -4..5)',
          )
          .value;
      check((pVf3 as PlotValue).is3d).isTrue;
      check(pVf3.minZ).equals(-4.0);
      check(pVf3.maxZ).equals(5.0);
      final roundTripVf3 = valueFromJson(valueToJson(pVf3)) as PlotValue;
      check(roundTripVf3).equals(pVf3);
      check(roundTripVf3.toCanonicalText()).contains('z: -4..5');
    });

    test('plots multivariate distributions via plot, plot3D, and scalarField with grid option', () {
      final eval = NablaEvaluator();
      const mvn =
          'MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]])';

      final p2d = eval.evaluate('plot($mvn)').value;
      check(p2d).isA<PlotValue>();
      check(((p2d as PlotValue).layers.single as ScalarFieldPlotLayer).grid)
          .equals(64);

      final p3d = eval.evaluate('plot3D(surface($mvn, grid: 24))').value;
      check(p3d).isA<PlotValue>();
      check(((p3d as PlotValue).layers.single as SurfacePlotLayer).grid)
          .equals(24);

      final pHm = eval.evaluate('plot(scalarField($mvn, grid: 32))').value;
      check(pHm).isA<PlotValue>();
      check(((pHm as PlotValue).layers.single as ScalarFieldPlotLayer).grid)
          .equals(32);
    });

    test('supports new unified 2D/3D layers, per-point styling functions, plane validation, and dimension guards', () {
      final eval = NablaEvaluator();

      // Per-point scatter styling: constant, list, named user function, and expression
      eval.evaluate('dotSz(x, y) := 2 + abs(x) + abs(y)');
      final styled =
          eval
                  .evaluate(
                    "plot(scatter([-1, 0, 2], [1, -1, 0], color: x^2 + y^2, colormap: 'plasma', size: dotSz, opacity: [0.5, 0.8, 1.0], shape: 'diamond', stroke: '#fff', labels: ['a', 'b', 'c']))",
                  )
                  .value
              as PlotValue;
      final sc = styled.layers.single as ScatterPlotLayer;
      check(sc.colorValues).isNotNull().deepEquals([2.0, 1.0, 4.0]);
      check(sc.sizes).isNotNull().deepEquals([4.0, 3.0, 4.0]);
      check(sc.opacities).isNotNull().deepEquals([0.5, 0.8, 1.0]);
      check(sc.shape).equals('diamond');
      check(sc.labels).isNotNull().deepEquals(['a', 'b', 'c']);
      check(valueFromJson(valueToJson(styled))).equals(styled);

      // 2D line, rectangle, circle, vertical/horizontal bands & non-numeric no-op
      final geom2d =
          eval
                  .evaluate(
                    "plot([line([[0, 0], [1, 2], [2, 1]]), rectangle(0..2, 0..2), circle(1, center: [1, 1]), vertical(0..1, label: 'band'), horizontal('—')])",
                  )
                  .value
              as PlotValue;
      final scene2d = buildPlotScene2D(geom2d);
      check(scene2d.bands.length).equals(1);
      check(scene2d.references).isEmpty;
      check(renderPlotToSvg(geom2d)).contains('<polygon ');

      // 3D composition: surface + plane + parametric3D curve + scatter3D + box + sphere + line3D + polar3D + ode3D + histogram3D + complex3D
      final p3dCombo =
          eval
                  .evaluate(
                    'plot3D([surface(x^2 + y^2, [x, y]), plane(x + y + z = 2, opacity: 0.3), parametric3D([cos(t), sin(t), 1], [t]), box(-1..1, -1..1, 0..1, wireframe: true), sphere(0.5, center: [0, 0, 1]), line3D([[0, 0, 0], [1, 1, 1]]), scatter3D([[0, 0, 0]], size: 6, labels: ["min"])], x: -2..2, y: -2..2)',
                  )
                  .value
              as PlotValue;
      check(p3dCombo.is3d).isTrue;
      check(valueFromJson(valueToJson(p3dCombo))).equals(p3dCombo);
      final s3 = buildPlotScene3D(p3dCombo, maxGrid: 12)!;
      check(s3.datasets.length).equals(7);
      check(renderPlotToSvg(p3dCombo)).contains('<svg ');

      // Plane rejects nonlinear equations and zero normals
      check(eval.evaluate('plane(x^2 + y + z = 1)').value).isA<ErrorValue>();
      check(eval.evaluate('plane([0, 0, 0])').value).isA<ErrorValue>();

      // parametric3D rejects mismatched curve/surface options
      check(
        eval.evaluate('parametric3D([cos(t), sin(t), t], [t], grid: 20)').value,
      ).isA<ErrorValue>();
      check(
        eval.evaluate('parametric3D([u, v, u+v], [u, v], dashed: true)').value,
      ).isA<ErrorValue>();

      // polar3D spherical & cylindrical
      final sph =
          eval
                  .evaluate(
                    'plot3D(polar3D(1 + 0.2*cos(3*theta), [theta, phi]))',
                  )
                  .value
              as PlotValue;
      check(buildPlotScene3D(sph, maxGrid: 12)!.datasets.single)
          .isA<Mesh3DDataset>();
      final cyl =
          eval
                  .evaluate(
                    "plot3D(polar3D(1 + 0.2*cos(z), [theta, z], coords: 'cylindrical'))",
                  )
                  .value
              as PlotValue;
      check(buildPlotScene3D(cyl, maxGrid: 12)!.datasets.single)
          .isA<Mesh3DDataset>();

      // complex3D produces true OKLCH PhaseSwatch Mesh3DDataset
      final c3d =
          eval
                  .evaluate(
                    'plot3D(complex3D(1/(z^2 + 1), z, grid: 16), x: -2..2, y: -2..2)',
                  )
                  .value
              as PlotValue;
      final cMesh =
          buildPlotScene3D(c3d, maxGrid: 16)!.datasets.single as Mesh3DDataset;
      check(cMesh.swatch).isA<PhaseSwatch>();

      // ode3D & histogram3D
      final lorenz =
          eval
                  .evaluate(
                    'plot3D(ode3D([-y, x, -0.1*z], [x, y, z], t, initialValue: [1, 0, 1], range: 0..2))',
                  )
                  .value
              as PlotValue;
      check(buildPlotScene3D(lorenz)!.datasets.single).isA<Curve3DDataset>();
      final h3d =
          eval
                  .evaluate(
                    'plot3D(histogram3D([0, 0, 1, 1, 2], [0, 1, 1, 2, 2], bins: 3))',
                  )
                  .value
              as PlotValue;
      check(buildPlotScene3D(h3d)!.datasets.single).isA<Mesh3DDataset>();

      // Dimension mismatch guards
      check(eval.evaluate('plot(sphere(1))').value).isA<ErrorValue>();
      check(eval.evaluate('plot(plane(z = 0))').value).isA<ErrorValue>();
      check(eval.evaluate('plot3D(circle(1))').value).isA<ErrorValue>();
      check(eval.evaluate('plot3D(vertical(0))').value).isA<ErrorValue>();
    });

    test('evaluates numericIntegrate, numericSolve, minimize, and numericDerivative', () {
      final eval = NablaEvaluator();
      final ni =
          eval.evaluate('numericIntegrate(x^2, x, 0..1)').value as ExprValue;
      check(((ni.expr as RealNumber).value - 1.0 / 3.0).abs() < 1e-8).isTrue;

      final ns =
          eval.evaluate('numericSolve(cos(x) = x, x, range: 0..1)').value
              as ExprValue;
      check(((ns.expr as RealNumber).value - 0.7390851332).abs() < 1e-6).isTrue;

      final nm =
          eval.evaluate('minimize((x - 2)^2 + 1, x, range: 0..5)').value
              as ListValue;
      final xmin = ((nm.elements[0] as ExprValue).expr as RealNumber).value;
      check((xmin - 2.0).abs() < 1e-5).isTrue;

      final nd =
          eval.evaluate('numericDerivative(sin(x), x, 0)').value as ExprValue;
      eval.evaluate('x := 5');
      final ndBound =
          eval.evaluate('numericDerivative(sin(x), x, 0)').value as ExprValue;
      check((ndBound.expr as RealNumber).value).isCloseTo(1.0, 1e-6);
      check(((nd.expr as RealNumber).value - 1.0).abs() < 1e-5).isTrue;
    });
  });

  group('NablaEvaluator linear, complex, numbers & user functions', () {
    test('evaluates matrix commands and vector ops', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('determinant([[1, 2], [3, 4]])').value)
          .equals(ExprValue(IntegerNumber.of(-2)));
      check(eval.evaluate('dot([1, 2, 3], [4, 5, 6])').value)
          .equals(ExprValue(IntegerNumber.of(32)));
      check(eval.evaluate('norm([3, 4])').value)
          .equals(ExprValue(IntegerNumber.of(5)));
    });

    test('formats complex expressions in polar mode when configured', () {
      final env = Environment(
        settings: const NotebookSettings(
          complexDisplay: ComplexDisplayMode.polar,
        ),
      );
      final eval = NablaEvaluator(environment: env);

      final z1 = eval.evaluate('1 + i').value as ExprValue;
      check(z1.expr.toString()).equals('sqrt(2) * exp(1/4 * i * pi)');
      final approxPolar = z1.approximateSummary(digits: 5, polar: true);
      check(approxPolar).isNotNull().contains('∠');
      check(approxPolar!).contains('rad');

      final z2 = eval.evaluate('3 + 4*i').value as ExprValue;
      check(z2.expr.toString()).equals('5 * exp(i * atan(4/3))');

      final z3 = eval.evaluate('i').value as ExprValue;
      check(z3.expr.toString()).equals('exp(1/2 * i * pi)');

      final realExpr = eval.evaluate('x^2 + 1').value as ExprValue;
      check(realExpr.expr.toString()).equals(Expr.parse('1 + x^2').toString());
    });

    test('supports 0-based postfix indexing, length, and linearSpaced', () {
      final eval = NablaEvaluator();
      eval.evaluate('v := [10, 20, 30]');
      check(eval.evaluate('v[0]').value)
          .equals(ExprValue(IntegerNumber.of(10)));
      check(eval.evaluate('v[-1]').value)
          .equals(ExprValue(IntegerNumber.of(30)));
      check(eval.evaluate('v[3]').value).isA<ErrorValue>();
      check(eval.evaluate('length(v)').value)
          .equals(ExprValue(IntegerNumber.of(3)));

      eval.evaluate('M := [[1, 2], [3, 4]]');
      check(eval.evaluate('M[1, 0]').value)
          .equals(ExprValue(IntegerNumber.of(3)));
      check(eval.evaluate('M[-1, -1]').value)
          .equals(ExprValue(IntegerNumber.of(4)));
      check(eval.evaluate('M[0]').value).isA<VectorValue>();
      check(eval.evaluate('M[0][1]').value)
          .equals(ExprValue(IntegerNumber.two));
      check(eval.evaluate('length(M)').value)
          .equals(ExprValue(IntegerNumber.two));

      check(eval.evaluate("length('abc')").value)
          .equals(ExprValue(IntegerNumber.of(3)));
      check(eval.evaluate('solve(x^2 - 1 = 0, x)[0]').value).isA<ExprValue>();

      final ls = eval.evaluate('linearSpaced(0..1, 5)').value as VectorValue;
      check(ls.vector.length).equals(5);
      check((ls.vector[0] as RealNumber).value).equals(0.0);
      check((ls.vector[4] as RealNumber).value).equals(1.0);
    });

    test(
      'evaluates numeric linear algebra decompositions and matrix functions',
      () {
        final eval = NablaEvaluator();
        final svdRes =
            eval.evaluate('svd([[1, 2], [3, 4]])').value as ListValue;
        check(svdRes.elements.length).equals(3);
        check(svdRes.elements[0]).isA<MatrixValue>();
        check(svdRes.elements[1]).isA<VectorValue>();
        check(svdRes.elements[2]).isA<MatrixValue>();

        final qrRes = eval.evaluate('qr([[1, 2], [3, 4]])').value as ListValue;
        check(qrRes.elements.length).equals(2);

        final luRes = eval.evaluate('lu([[2, 1], [4, 3]])').value as ListValue;
        check(luRes.elements.length).equals(3);

        check(eval.evaluate('cholesky([[4, 2], [2, 3]])').value)
            .isA<MatrixValue>();
        check(eval.evaluate('pseudoinverse([[1, 2], [3, 4], [5, 6]])').value)
            .isA<MatrixValue>();

        final condVal =
            eval.evaluate('conditionNumber([[1, 0], [0, 2]])').value
                as ExprValue;
        check(((condVal.expr as RealNumber).value - 2.0).abs() < 1e-10).isTrue;

        final expmVal =
            eval.evaluate('expm([[0, 0], [0, 1]])').value as MatrixValue;
        check((expmVal.matrix.getUnchecked(0, 0) as RealNumber).value)
            .equals(1.0);
        check(
          ((expmVal.matrix.getUnchecked(1, 1) as RealNumber).value -
                      2.718281828459045)
                  .abs() <
              1e-10,
        ).isTrue;

        final sqrtmVal =
            eval.evaluate('sqrtm([[4, 0], [0, 9]])').value as MatrixValue;
        check(
          ((sqrtmVal.matrix.getUnchecked(0, 0) as RealNumber).value - 2.0)
                  .abs() <
              1e-10,
        ).isTrue;
        check(
          ((sqrtmVal.matrix.getUnchecked(1, 1) as RealNumber).value - 3.0)
                  .abs() <
              1e-10,
        ).isTrue;

        final logmVal =
            eval.evaluate('logm([[1, 0], [0, e]])').value as MatrixValue;
        check(
          ((logmVal.matrix.getUnchecked(1, 1) as RealNumber).value - 1.0)
                  .abs() <
              1e-10,
        ).isTrue;
      },
    );

    test('evaluates FFT round-trip and statistics commands', () {
      final eval = NablaEvaluator();
      final inv = eval.evaluate('ifft(fft([1, 2, 3, 4]))').value as VectorValue;
      check(inv.vector.length).equals(4);
      check(((inv.vector[0] as RealNumber).value - 1.0).abs() < 1e-10).isTrue;
      check(((inv.vector[3] as RealNumber).value - 4.0).abs() < 1e-10).isTrue;

      check(
        ((eval.evaluate('mean([1, 2, 3, 4, 5])').value as ExprValue).expr
                as RealNumber)
            .value,
      ).equals(3.0);
      check(
        ((eval.evaluate('median([1, 10, 2, 4, 5])').value as ExprValue).expr
                as RealNumber)
            .value,
      ).equals(4.0);
      check(
        ((eval.evaluate('standardDeviation([2, 2, 2, 2])').value as ExprValue)
                    .expr
                as RealNumber)
            .value,
      ).equals(0.0);
      check(
        ((eval.evaluate('correlation([1, 2, 3], [2, 4, 6])').value as ExprValue)
                        .expr
                    as RealNumber)
                .value -
            1.0,
      ).isLessThan(1e-12);

      final tt =
          eval.evaluate('tTest([1, 2, 3], [4, 5, 6])').value as ListValue;
      check(tt.elements.length).equals(2);

      final beta =
          eval
                  .evaluate(
                    'linearRegression([[1], [2], [3], [4]], [3, 5, 7, 9])',
                  )
                  .value
              as VectorValue;
      check(((beta.vector[0] as RealNumber).value - 1.0).abs() < 1e-10).isTrue;
      check(((beta.vector[1] as RealNumber).value - 2.0).abs() < 1e-10).isTrue;
    });

    test('builds polar, scatter, and histogram with JSON round-trips', () {
      final eval = NablaEvaluator();
      final pp =
          eval.evaluate('plot(polar(1 + cos(t), t, range: 0..2*pi))').value
              as PlotValue;
      check(pp.layers.single is PolarPlotLayer).isTrue;

      final sc =
          eval
                  .evaluate("plot(scatter([1, 2, 3], [2, 4, 6]), title: 'Fit')")
                  .value
              as PlotValue;
      check(sc.layers.single is ScatterPlotLayer).isTrue;
      check(valueFromJson(valueToJson(sc)) as PlotValue).equals(sc);

      final hist =
          eval.evaluate('plot(histogram([1, 2, 2, 3, 4], bins: 4))').value
              as PlotValue;
      final hl = hist.layers.single as HistogramPlotLayer;
      check(hl.bins).equals(4);
      check(valueFromJson(valueToJson(hist)) as PlotValue).equals(hist);

      final logPlot =
          eval.evaluate("plot(exp(x), x: 0..5, yScale: 'log')").value
              as PlotValue;
      check(logPlot.logX).isFalse;
      check(logPlot.logY).isTrue;
      check(valueFromJson(valueToJson(logPlot)) as PlotValue).equals(logPlot);

      final logScatter =
          eval
                  .evaluate(
                    "plot(scatter([1, 10, 100], [1, 100, 10000]), xScale: 'log', yScale: 'log')",
                  )
                  .value
              as PlotValue;
      check(logScatter.logX).isTrue;
      check(logScatter.logY).isTrue;
      check(valueFromJson(valueToJson(logScatter)) as PlotValue)
          .equals(logScatter);
    });

    test('creates toggle and select controls with JSON round-trips', () {
      final eval = NablaEvaluator();
      final tog =
          eval.evaluate("flag := toggle(true, label: 'enabled')").value
              as ToggleValue;
      check(tog.value).isTrue;
      check(tog.defaultValue).isTrue;
      check(tog.label).equals('enabled');
      check(valueFromJson(valueToJson(tog)) as ToggleValue).equals(tog);

      final sel =
          eval
                  .evaluate(
                    "fn := select([sin(x), cos(x), x^2], initial: 1, label: 'curve')",
                  )
                  .value
              as SelectValue;
      check(sel.selectedIndex).equals(1);
      check(sel.defaultIndex).equals(1);
      check(sel.unwrapped.toCanonicalText()).equals('cos(x)');
      check(valueFromJson(valueToJson(sel)) as SelectValue).equals(sel);
    });

    test('supports DataFrame TableValue, CSV import, indexing, and commands', () {
      final eval = NablaEvaluator();
      final dfVal =
          eval
                  .evaluate(
                    "df := fromCsv('dept,x,y\\nEng,1,2\\nEng,3,6\\nSales,2,4')",
                  )
                  .value
              as TableValue;
      check(dfVal.dataFrame.rowCount).equals(3);
      check(dfVal.dataFrame.columnCount).equals(3);
      check(valueFromJson(valueToJson(dfVal)) as TableValue).equals(dfVal);

      check(eval.evaluate('length(df)').value)
          .equals(ExprValue(IntegerNumber.of(3)));
      check(eval.evaluate("df['x']").value).isA<VectorValue>();
      check(eval.evaluate("mean(df['x'])").value)
          .equals(const ExprValue(RealNumber(2.0)));
      check(eval.evaluate('df[0]').value).isA<ListValue>();
      check(eval.evaluate("scatter(df['x'], df['y'])").value)
          .isA<PlotLayerValue>();
      check(eval.evaluate("plot(scatter(df['x'], df['y']))").value)
          .isA<PlotValue>();

      check(eval.evaluate('describe(df)').value).isA<TableValue>();
      check(
        (eval.evaluate('head(df, 2)').value as TableValue).dataFrame.rowCount,
      ).equals(2);
      check(
        (eval.evaluate('tail(df, 1)').value as TableValue).dataFrame.rowCount,
      ).equals(1);

      final sorted =
          eval.evaluate("sortBy(df, 'x', ascending: false)").value
              as TableValue;
      check(sorted.dataFrame['x'][0]).equals(3);

      final grouped =
          eval.evaluate("groupBy(df, 'dept', aggregation: 'mean')").value
              as TableValue;
      check(grouped.dataFrame.rowCount).equals(2);

      final tbl =
          eval.evaluate("table(['a', 'b'], [[1, 2], [3, 4]])").value
              as TableValue;
      check(tbl.dataFrame.rowCount).equals(2);
    });

    test('evaluates user functions with optional and named defaults', () {
      final eval = NablaEvaluator();
      eval.evaluate('wave(x, [amp = 1], {freq = 2}) := amp * sin(freq * x)');
      check(eval.evaluate('wave(x)').value)
          .equals(ExprValue(Expr.parse('sin(2*x)')));
      check(eval.evaluate('wave(x, 3, freq: 5)').value)
          .equals(ExprValue(Expr.parse('3*sin(5*x)')));
    });

    test(
      'evaluates orthogonal polynomials and special functions via ExprSyntax',
      () {
        final eval = NablaEvaluator();
        check(eval.evaluate('chebyshevT(3, x)').value)
            .equals(ExprValue(chebyshevT(3)));
        check(eval.evaluate('logGamma(5)').value)
            .equals(ExprValue(Fn.logGamma(IntegerNumber.of(5))));
        final lgApprox =
            eval.evaluate('approximate(logGamma(5))').value as ExprValue;
        check(((lgApprox.expr as RealNumber).value - 3.1780538303479458).abs())
            .isLessThan(1e-9);
        check(eval.evaluate('cbrt(8)').value)
            .equals(ExprValue(IntegerNumber.two));
        check(eval.evaluate('appellF1(1, 2, 3, 4, x, y)').value)
            .isA<ExprValue>();
      },
    );

    test('evaluates taylor without O-term, rationalize, rewrite, polynomialDivide, and solveSystem', () {
      final eval = NablaEvaluator();
      final tay =
          eval.evaluate('taylor(exp(x), x, order: 4)').value as ExprValue;
      check(tay.expr.anyNode((n) => n is OrderTerm)).isFalse;

      check(eval.evaluate('rationalize(0.75)').value)
          .equals(ExprValue(Expr.parse('3/4')));

      final rewritten = eval.evaluate("rewrite(sin(x), 'exp')").value;
      check(rewritten).isA<ExprValue>();

      final pd =
          eval.evaluate('polynomialDivide(x^3 - 1, x - 1, x)').value
              as ListValue;
      check(pd.elements[0]).equals(ExprValue(Expr.parse('1 + x + x^2')));
      check(pd.elements[1]).equals(ExprValue(IntegerNumber.zero));

      final sys =
          eval.evaluate('solveSystem([x + y = 10, x - y = 2], [x, y])').value
              as ListValue;
      check(sys.elements.length).equals(1);
      final sol0 = sys.elements.first as ListValue;
      check(sol0.elements).unorderedEquals([
        ExprValue(Relational.equal(const Variable('x'), IntegerNumber.of(6))),
        ExprValue(Relational.equal(const Variable('y'), IntegerNumber.of(4))),
      ]);
    });

    test('evaluates rootSum, D, solveOde, indefiniteSum, integrateMultiple, minimize method, and numericSolveSystem', () {
      final eval = NablaEvaluator();
      final rsVal = eval.evaluate('rootSum(t^2 - 4, t, t^2)').value;
      check(rsVal).isA<ExprValue>();
      check((rsVal as ExprValue).expr).isA<RootSum>();
      final rsApprox =
          eval.evaluate('approximate(rootSum(t^2 - 4, t, t^2))').value
              as ExprValue;
      check(((rsApprox.expr as RealNumber).value - 8.0).abs()).isLessThan(1e-9);

      eval.evaluate('y := 42'); // Ensure solveOde scopes y properly
      final odeSol = eval
          .evaluate('solveOde(derivative(y, x) - 2*y = 0, y, x)')
          .value;
      check(odeSol).isA<ExprValue>();
      check(odeSol.toCanonicalText()).contains('exp(2 * x)');

      final ivp = eval
          .evaluate(
            'solveOde(derivative(y, x) - 2*y = 0, y, x, at: 0, initialValues: [3])',
          )
          .value;
      check(ivp).equals(ExprValue(Expr.parse('3 * exp(2 * x)')));
      check(eval.evaluate('derivative(y, x, evaluate: false)').value)
          .isA<ExprValue>();

      check(eval.evaluate('indefiniteSum(1 / (x * (x + 1)), x)').value)
          .isA<ExprValue>();

      check(
        eval.evaluate('integrateMultiple(x * y, [y, x], [0..x, 0..1])').value,
      ).equals(ExprValue(Expr.parse('1/8')));

      final nm =
          eval
                  .evaluate(
                    "minimize((x - 2)^2 + 1, x, range: 0..5, method: 'brent')",
                  )
                  .value
              as ListValue;
      final xmin = ((nm.elements[0] as ExprValue).expr as RealNumber).value;
      check((xmin - 2.0).abs() < 1e-5).isTrue;

      final nsys =
          eval
                  .evaluate(
                    'numericSolveSystem([x + y - 10, x - y - 2], [x, y], [1, 1])',
                  )
                  .value
              as VectorValue;
      final x0 = (nsys.vector[0] as RealNumber).value;
      final y0 = (nsys.vector[1] as RealNumber).value;
      check((x0 - 6.0).abs() < 1e-6).isTrue;
      check((y0 - 4.0).abs() < 1e-6).isTrue;
    });

    test('validates unbound plot variables, trailing semicolons, and interactive controls', () {
      final eval = NablaEvaluator();

      final errPlot = eval.evaluate('plot(curve(sin(u * x), x))').value;
      check(errPlot).isA<ErrorValue>();
      check(errPlot.toCanonicalText()).contains("'u'");

      final errPlot3d = eval.evaluate('plot3D(k * sin(x) * cos(y))').value;
      check(errPlot3d).isA<ErrorValue>();
      check(errPlot3d.toCanonicalText()).contains("'k'");

      final semiRes = eval.evaluate('x0 := 3;').value;
      check(semiRes).equals(ExprValue(IntegerNumber.of(3)));

      final sRes = eval.evaluate(
        "a := slider(-1..1, initial: 0, label: 'value a');",
      );
      check(sRes.assignedSymbols).unorderedEquals({'a'});
      final sVal = sRes.value as SliderValue;
      check(sVal.label).equals('value a');
      check(sVal.value).equals(0.0);
      check(eval.environment.variables['a'])
          .equals(ExprValue(IntegerNumber.zero));

      final multiRes = eval.evaluate(
        "p := slider(1..5, initial: 2, step: 1);\nq := input(pi, label: 'value: q');",
      );
      check(multiRes.assignedSymbols).unorderedEquals({'p', 'q'});
      check(multiRes.value).isA<ControlGroupValue>();
      final group = multiRes.value as ControlGroupValue;
      check(group.controls.length).equals(2);
      check(eval.environment.variables['p'])
          .equals(ExprValue(IntegerNumber.two));
      check(eval.environment.variables['q'])
          .equals(const ExprValue(Constant.pi));
    });

    test(
      'preserves integer factorization across direct calls and assignments',
      () {
        final eval = NablaEvaluator();

        final f360 = eval.evaluate('factor(360)');
        check(f360.preserveForm).isTrue;
        check(f360.value.toMathMl())
            .contains('<msup><mn>2</mn><mn>3</mn></msup>');
        check(f360.value.toLatex()).equals(r'{2}^{3} \cdot {3}^{2} \cdot 5');

        final fNeg12 = eval.evaluate('factor(-12)');
        check(fNeg12.value.toLatex()).equals(r'-{2}^{2} \cdot 3');
        check(fNeg12.value.toMathMl()).contains('&#x2212;');
        check(fNeg12.value.toMathMl())
            .contains('<msup><mn>2</mn><mn>2</mn></msup>');

        final assigned = eval.evaluate('a := factor(12)');
        check(assigned.value.toLatex()).equals(r'{2}^{2} \cdot 3');
        check(eval.environment.variables['a']!.toLatex())
            .equals(r'{2}^{2} \cdot 3');
      },
    );

    test('eigenvectors returns a flat list of eigenvector VectorValues', () {
      final eval = NablaEvaluator();
      final res = eval.evaluate('eigenvectors([[2, 1], [1, 2]])');
      check(res.value).isA<ListValue>();
      final elems = (res.value as ListValue).elements;
      check(elems.length).equals(2);
      for (final v in elems) {
        check(v).isA<VectorValue>();
      }
    });

    test('solve handles real univariate inequalities via solveInequality', () {
      final eval = NablaEvaluator();

      final bounded = eval.evaluate('solve(x^2 - 4 < 0, x)').value;
      check(bounded).isA<IntervalSetValue>();
      final bVal = bounded as IntervalSetValue;
      check(bVal.variable).equals('x');
      check(bVal.intervals.length).equals(1);
      check(bVal.toCanonicalText()).equals('-2 < x < 2');
      check(bVal.toLatex()).equals('-2 < x < 2');
      check(bVal.toMathMl()).contains('&lt;');
      check(valueFromJson(valueToJson(bVal))).equals(bVal);

      final union =
          eval.evaluate('solve(x^2 - 4 >= 0)').value as IntervalSetValue;
      check(union.intervals.length).equals(2);
      check(union.toCanonicalText()).equals('x <= -2 or x >= 2');
      check(union.toLatex()).contains(r'\lor');
      check(union.toMathMl()).contains('&#x2228;');
      check(valueFromJson(valueToJson(union))).equals(union);

      final empty =
          eval.evaluate('solve(x^2 + 1 < 0, x)').value as IntervalSetValue;
      check(empty.intervals).isEmpty;
      check(empty.toLatex()).equals(r'\emptyset');
      check(empty.toMathMl()).contains('&#x2205;');

      final allReal =
          eval.evaluate('solve(x^2 + 1 > 0, x)').value as IntervalSetValue;
      check(allReal.intervals.length).equals(1);
      check(allReal.toLatex()).equals(r'x \in \mathbb{R}');

      final point =
          eval.evaluate('solve(x^2 <= 0, x)').value as IntervalSetValue;
      check(point.toCanonicalText()).equals('x = 0');
    });

    test('laplaceTransform and inverseLaplaceTransform compute symbolic Laplace transforms', () {
      final eval = NablaEvaluator();

      check(eval.evaluate('laplaceTransform(1)').value)
          .equals(ExprValue(Expr.parse('1 / s')));
      check(eval.evaluate('laplaceTransform(exp(-3*t), t, s)').value)
          .equals(ExprValue(Expr.parse('1 / (3 + s)')));
      check(eval.evaluate('laplaceTransform(sin(a*t), t, s)').value)
          .equals(ExprValue(Expr.parse('a / (a^2 + s^2)')));

      check(eval.evaluate('inverseLaplaceTransform(1 / s)').value)
          .equals(ExprValue(IntegerNumber.one));
      check(eval.evaluate('inverseLaplaceTransform(1 / (s^2 + 1), s, t)').value)
          .equals(ExprValue(Expr.parse('sin(t)')));
      check(eval.evaluate('inverseLaplaceTransform(1 / (s + 2))').value)
          .equals(ExprValue(Expr.parse('e^(-2*t)')));
    });

    test('designButterworth, designFir, filterSignal, and welchPsd expose signal processing', () {
      final eval = NablaEvaluator();

      final bw =
          eval.evaluate('bw := designButterworth(2, 0.25)').value as ListValue;
      check(bw.elements.length).equals(2);
      check((bw.elements[0] as VectorValue).vector.length).equals(3);
      check((bw.elements[1] as VectorValue).vector.length).equals(3);

      final taps = eval.evaluate('h := designFir(9, 0.3)').value as VectorValue;
      check(taps.vector.length).equals(9);

      final filteredFir =
          eval.evaluate('filterSignal(h, [1, 0, -1, 0, 1, 0, -1, 0])').value
              as VectorValue;
      check(filteredFir.vector.length).equals(8);

      final filteredIir =
          eval
                  .evaluate(
                    'filterSignal(bw, [1, 0, -1, 0, 1, 0, -1, 0], zeroPhase: true)',
                  )
                  .value
              as VectorValue;
      check(filteredIir.vector.length).equals(8);

      final filteredExplicit =
          eval
                  .evaluate(
                    'filterSignal([0.5, 0.5], [2, 4, 6], denominator: [1])',
                  )
                  .value
              as VectorValue;
      check(exprToDouble(filteredExplicit.vector.getUnchecked(1))!)
          .isCloseTo(3.0, 1e-12);
      check(exprToDouble(filteredExplicit.vector.getUnchecked(2))!)
          .isCloseTo(5.0, 1e-12);

      final spectrum =
          eval
                  .evaluate(
                    'p := welchPsd([0, 1, 0, -1, 0, 1, 0, -1], sampleRate: 8)',
                  )
                  .value
              as TableValue;
      check(spectrum.dataFrame.columnNames).deepEquals(['frequency', 'power']);
      final freqs = eval.evaluate("p['frequency']").value as VectorValue;
      final power = eval.evaluate("p['power']").value as VectorValue;
      check(freqs.vector.length).equals(5);
      check(power.vector.length).equals(5);
      // 2 Hz tone (index 2 at sampleRate = 8, N = 8) should dominate power.
      check(exprToDouble(power.vector.getUnchecked(2))!)
          .isGreaterThan(exprToDouble(power.vector.getUnchecked(0))!);
    });

    test('all help command examples evaluate without error', () {
      final registry = CommandRegistry();
      for (final cmd in registry.all) {
        for (final ex in cmd.examples) {
          final eval = NablaEvaluator();
          final res = eval.evaluate(ex);
          check(
            res.value is ErrorValue,
            because: 'Command ${cmd.name} example "$ex" -> ${res.value}',
          ).isFalse;
        }
      }
    });

    test('notebook interactive edge cases evaluate cleanly on VM and Web', () {
      final eval = NablaEvaluator();
      // Large Fermat power from primes-modular-arithmetic.md (exceeds 53-bit JS int).
      check(eval.evaluate('mod(12^18, 19)').value.toCanonicalText())
          .equals('1');
      // Binet Fibonacci at m = 15 from combinatorics-series.md.
      check(
        eval
            .evaluate(
              'simplify(expand((((1 + sqrt(5)) / 2)^15 - ((1 - sqrt(5)) / 2)^15) / sqrt(5)))',
            )
            .value
            .toCanonicalText(),
      ).equals('610');
      // Complex gamma evaluation from gamma-function.md.
      final gammaFn = Expr.parse('gamma(z)').toComplexFunction1D('z');
      final gVal = gammaFn(const Complex(0.5, 1));
      check(gVal.a.isFinite && gVal.b.isFinite).isTrue;
      check(gVal.a.abs() + gVal.b.abs()).isGreaterThan(0.1);
      // Float-order Bessel evaluation from bessel-waves.md slider.
      final besselFn = Expr.parse('besselJ(2.0, x)').toFunction1D('x');
      check(besselFn(3.0)).isCloseTo(0.486091260585891, 1e-9);
      // Concrete finite Fourier sum driven by integer slider N.
      eval.evaluate('N := 5');
      final fourierSum = eval
          .evaluate(
            'sum((4 / pi) * sin((2 * k - 1) * x) / (2 * k - 1), k, 1..N)',
          )
          .value;
      check(fourierSum is ErrorValue).isFalse;
      check(fourierSum is ExprValue).isTrue;
      final fsFn = (fourierSum as ExprValue).expr.toFunction1D('x');
      check(fsFn(1.0)).isCloseTo(1.0, 0.15);
      // Dynamic variable plot bounds x: -L..L.
      eval.evaluate('L := 3');
      final dynPlot = eval.evaluate('plot(exp(-x^2), x: -L..L)').value;
      check(dynPlot).isA<PlotValue>();
    });
  });

  group('Probability Distributions', () {
    test(
      'constructs all 30 continuous, discrete, and multivariate distributions',
      () {
        final eval = NablaEvaluator();
        const constructors = [
          // Continuous (16)
          'NormalDistribution(0, 1)',
          'UniformDistribution(0, 1)',
          'ExponentialDistribution(2)',
          'GammaDistribution(3, 2)',
          'InverseGammaDistribution(3, 2)',
          'BetaDistribution(2, 5)',
          'ChiSquaredDistribution(5)',
          'StudentDistribution(10)',
          'FDistribution(5, 10)',
          'LogNormalDistribution(0, 1)',
          'WeibullDistribution(2, 1)',
          'CauchyDistribution(0, 1)',
          'LaplaceDistribution(0, 1)',
          'LogisticDistribution(0, 1)',
          'ParetoDistribution(3, 1)',
          'DegenerateDistribution(4)',
          // Discrete (9)
          'BernoulliDistribution(0.3)',
          'BinomialDistribution(10, 0.3)',
          'PoissonDistribution(4)',
          'GeometricDistribution(0.25)',
          'NegativeBinomialDistribution(5, 0.4)',
          'HypergeometricDistribution(50, 20, 10)',
          'DiscreteUniformDistribution(1, 6)',
          'CategoricalDistribution([0.2, 0.5, 0.3])',
          'RademacherDistribution()',
          // Multivariate (5)
          'MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]])',
          'MultivariateStudentDistribution([0, 0], [[1, 0], [0, 1]], 5)',
          'DirichletDistribution([2, 3, 5])',
          'MultinomialDistribution(10, [0.2, 0.5, 0.3])',
          'WishartDistribution([[1, 0], [0, 1]], 5)',
        ];
        check(constructors.length).equals(DistributionKind.values.length);
        for (final src in constructors) {
          final val = eval.evaluate(src).value;
          check(val, because: src).isA<DistributionValue>();
        }
      },
    );

    test('integrates distributions with diff, integrate, limit, taylor, solve, and sum', () {
      final eval = NablaEvaluator();

      // Normal PDF integrates to 1 over (-infinity, infinity)
      check(
        eval
            .evaluate(
              'integrate(pdf(NormalDistribution(0, 1), x), x, -infinity..infinity)',
            )
            .value
            .toCanonicalText(),
      ).equals('1');

      // Differentiating Normal CDF recovers Normal PDF
      final diffCdf =
          eval.evaluate('derivative(cdf(NormalDistribution(0, 1), x), x)').value
              as ExprValue;
      final normPdf =
          eval.evaluate('pdf(NormalDistribution(0, 1), x)').value as ExprValue;
      final ratio = (diffCdf.expr / normPdf.expr).simplify();
      check(exprToDouble(ratio)!).isCloseTo(1.0, 1e-12);

      // Limit of CDF at +infinity is 1, PDF is 0
      check(
        eval
            .evaluate('limit(cdf(NormalDistribution(0, 1), x), x, infinity)')
            .value
            .toCanonicalText(),
      ).equals('1');
      check(
        eval
            .evaluate('limit(pdf(NormalDistribution(0, 1), x), x, infinity)')
            .value
            .toCanonicalText(),
      ).equals('0');

      // Exponential PDF integrates to 1 and first moment equals mean
      check(
        eval
            .evaluate(
              'integrate(pdf(ExponentialDistribution(2), x), x, 0..infinity)',
            )
            .value
            .toCanonicalText(),
      ).equals('1');
      check(
        eval
            .evaluate(
              'integrate(x * pdf(ExponentialDistribution(2), x), x, 0..infinity)',
            )
            .value
            .toCanonicalText(),
      ).equals('1/2');

      // Beta(2, 3) integrates to 1 and first moment equals 2/5
      check(
        eval
            .evaluate('integrate(pdf(BetaDistribution(2, 3), x), x, 0..1)')
            .value
            .toCanonicalText(),
      ).equals('1');
      check(
        eval
            .evaluate('integrate(x * pdf(BetaDistribution(2, 3), x), x, 0..1)')
            .value
            .toCanonicalText(),
      ).equals('2/5');

      // Symbolic mode via solving d/dx pdf(NormalDistribution(mu, sigma), x) = 0
      check(
        eval
            .evaluate(
              'solve(derivative(pdf(NormalDistribution(mu, sigma), x), x) = 0, x)',
            )
            .value
            .toCanonicalText(),
      ).equals('mu');

      // Taylor expansion of standard Normal PDF
      final taylorPdf = eval
          .evaluate('taylor(pdf(NormalDistribution(0, 1), x), x, order: 4)')
          .value;
      check(taylorPdf is ExprValue).isTrue;

      // Discrete symbolic Binomial PMF sums to 1
      check(
        eval
            .evaluate(
              'expand(sum(pdf(BinomialDistribution(4, p), k), k, 0..4))',
            )
            .value
            .toCanonicalText(),
      ).equals('1');
    });

    test('computes symbolic and numeric moments, pdf, logPdf, cdf, survival, and quantile', () {
      final eval = NablaEvaluator();

      check(
        eval
            .evaluate('mean(NormalDistribution(mu, sigma))')
            .value
            .toCanonicalText(),
      ).equals('mu');
      check(
        eval
            .evaluate('variance(NormalDistribution(mu, sigma))')
            .value
            .toCanonicalText(),
      ).equals('sigma ^ 2');
      check(
        eval
            .evaluate('mean(BinomialDistribution(n, p))')
            .value
            .toCanonicalText(),
      ).equals('n * p');
      check(
        eval.evaluate('mean(CauchyDistribution(0, 1))').value.toCanonicalText(),
      ).equals('undefined');
      check(
        eval
            .evaluate('skewness(ExponentialDistribution(2))')
            .value
            .toCanonicalText(),
      ).equals('2');
      check(
        eval
            .evaluate('kurtosis(ExponentialDistribution(2))')
            .value
            .toCanonicalText(),
      ).equals('6');
      check(
        eval.evaluate('mode(GammaDistribution(3, 2))').value.toCanonicalText(),
      ).equals('4');

      // Out-of-support concrete points return 0 cleanly
      check(
        eval
            .evaluate('pdf(ExponentialDistribution(2), -1)')
            .value
            .toCanonicalText(),
      ).equals('0');
      check(
        eval.evaluate('pdf(BetaDistribution(2, 3), 2)').value.toCanonicalText(),
      ).equals('0');

      // Numeric delegation for special-function quantiles and discrete CDFs
      final q975 =
          eval.evaluate('quantile(NormalDistribution(0, 1), 0.975)').value
              as ExprValue;
      check(exprToDouble(q975.expr)!).isCloseTo(1.9599639845, 1e-6);

      final binomCdf =
          eval.evaluate('cdf(BinomialDistribution(10, 0.5), 5)').value
              as ExprValue;
      check(exprToDouble(binomCdf.expr)!).isCloseTo(0.623046875, 1e-9);

      final surv =
          eval.evaluate('survival(ExponentialDistribution(2), 1.0)').value
              as ExprValue;
      check(exprToDouble(surv.expr)!).isCloseTo(0.1353352832, 1e-6);

      // Multivariate mean, covariance, and symbolic 2D PDF
      check(
        eval
            .evaluate(
              'mean(MultivariateNormalDistribution([1, 2], [[1, 0], [0, 1]]))',
            )
            .value
            .toCanonicalText(),
      ).equals('[1, 2]');
      check(
        eval
            .evaluate(
              'covariance(MultivariateNormalDistribution([0, 0], [[2, 1], [1, 3]]))',
            )
            .value
            .toCanonicalText(),
      ).equals('[[2, 1], [1, 3]]');
      final mvnPdf =
          eval
                  .evaluate(
                    'pdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [x, y])',
                  )
                  .value
              as ExprValue;
      final fn2d = mvnPdf.expr.toVectorFunction(['x', 'y']);
      check(fn2d(Vector.fromList([0.0, 0.0]))).isCloseTo(0.15915494309, 1e-8);

      // Wishart density and mean
      check(
        eval
            .evaluate('mean(WishartDistribution([[1, 0], [0, 1]], 5))')
            .value
            .toCanonicalText(),
      ).equals('[[5, 0], [0, 5]]');
      final wPdf =
          eval
                  .evaluate(
                    'pdf(WishartDistribution([[1, 0], [0, 1]], 4), [[2, 0], [0, 2]])',
                  )
                  .value
              as ExprValue;
      check(exprToDouble(wPdf.expr)!).isGreaterThan(0);
    });

    test('supports plotting, deterministic sampling, MLE fitting, and domain validation', () {
      final eval = NablaEvaluator();

      // Direct distribution plotting (continuous, multi-curve, discrete)
      final pNorm = eval.evaluate('plot(NormalDistribution(0, 1))').value;
      check(pNorm).isA<PlotValue>();
      check((pNorm as PlotValue).layers.single is CurvePlotLayer).isTrue;

      final pMulti = eval
          .evaluate(
            'plot([NormalDistribution(0, 1), NormalDistribution(1, 2)])',
          )
          .value;
      check(pMulti).isA<PlotValue>();
      check((pMulti as PlotValue).layers.length).equals(2);

      final pBinom = eval.evaluate('plot(BinomialDistribution(10, 0.4))').value;
      check(pBinom).isA<PlotValue>();
      check((pBinom as PlotValue).is3d).isFalse;

      // Deterministic seeded sampling & fitting round-trip
      final s1 = eval
          .evaluate('sample(NormalDistribution(5, 2), 50, seed: 42)')
          .value;
      final s2 = eval
          .evaluate('sample(NormalDistribution(5, 2), 50, seed: 42)')
          .value;
      check(s1).equals(s2);
      check((s1 as VectorValue).vector.length).equals(50);

      eval.evaluate('xs := sample(NormalDistribution(5, 2), 200, seed: 99)');
      final fitted = eval.evaluate("fit('NormalDistribution', xs)").value;
      check(fitted).isA<DistributionValue>();
      final fitMean =
          eval.evaluate("mean(fit('NormalDistribution', xs))").value
              as ExprValue;
      check(exprToDouble(fitMean.expr)!).isCloseTo(5.0, 0.5);

      // Domain validation rejects invalid concrete parameters immediately
      check(eval.evaluate('NormalDistribution(0, -1)').value).isA<ErrorValue>();
      check(eval.evaluate('BetaDistribution(0, 2)').value).isA<ErrorValue>();
      check(eval.evaluate('BinomialDistribution(5, 1.5)').value)
          .isA<ErrorValue>();
      check(eval.evaluate('CategoricalDistribution([0.2, 0.2])').value)
          .isA<ErrorValue>();
      check(eval.evaluate('quantile(NormalDistribution(0, 1), 1.5)').value)
          .isA<ErrorValue>();
    });

    test('handles infinite/complex inputs, support boundaries, and exact/float parity cleanly', () {
      final eval = NablaEvaluator();

      // Infinite inputs evaluate mathematically without crashing
      check(
        eval
            .evaluate('pdf(NormalDistribution(0, 1), infinity)')
            .value
            .toCanonicalText(),
      ).equals('0');
      check(
        eval
            .evaluate('logPdf(NormalDistribution(0, 1), infinity)')
            .value
            .toCanonicalText(),
      ).equals('-infinity');
      check(
        eval
            .evaluate('cdf(NormalDistribution(0, 1), infinity)')
            .value
            .toCanonicalText(),
      ).equals('1.0');
      check(
        eval
            .evaluate('cdf(NormalDistribution(0, 1), -infinity)')
            .value
            .toCanonicalText(),
      ).equals('0.0');
      check(
        eval
            .evaluate('survival(NormalDistribution(0, 1), infinity)')
            .value
            .toCanonicalText(),
      ).equals('0.0');
      check(
        eval
            .evaluate('survival(NormalDistribution(0, 1), -infinity)')
            .value
            .toCanonicalText(),
      ).equals('1.0');

      // Complex / non-real evaluation points produce clean ErrorValue
      check(eval.evaluate('pdf(NormalDistribution(0, 1), i)').value)
          .isA<ErrorValue>();
      check(eval.evaluate('quantile(NormalDistribution(0, 1), i)').value)
          .isA<ErrorValue>();
      check(
        eval
            .evaluate(
              'pdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [infinity, 0])',
            )
            .value,
      ).isA<ErrorValue>();

      // Rademacher support excludes 0
      check(
        eval
            .evaluate('pdf(RademacherDistribution(), 0)')
            .value
            .toCanonicalText(),
      ).equals('0');
      check(
        eval
            .evaluate('logPdf(RademacherDistribution(), 0)')
            .value
            .toCanonicalText(),
      ).equals('-infinity');

      // Exact vs numeric parity for Uniform mode, Student kurtosis, Hypergeometric/Geometric edges
      check(
        eval
            .evaluate('mode(UniformDistribution(0, 1))')
            .value
            .toCanonicalText(),
      ).equals('undefined');
      check(
        eval
            .evaluate('kurtosis(StudentDistribution(3))')
            .value
            .toCanonicalText(),
      ).equals('infinity');
      check(
        eval
            .evaluate('kurtosis(StudentDistribution(4))')
            .value
            .toCanonicalText(),
      ).equals('infinity');
      check(
        eval
            .evaluate('kurtosis(StudentDistribution(2))')
            .value
            .toCanonicalText(),
      ).equals('undefined');
      check(
        eval
            .evaluate('variance(HypergeometricDistribution(1, 0, 0))')
            .value
            .toCanonicalText(),
      ).equals('0');
      check(
        eval
            .evaluate('skewness(GeometricDistribution(1))')
            .value
            .toCanonicalText(),
      ).equals('undefined');

      // Support boundary points delegate safely without 0/0 or ln(0) undefined
      check(
        eval.evaluate('pdf(FDistribution(2, 5), 0)').value.toCanonicalText(),
      ).equals('1.0');
      check(
        eval.evaluate('pdf(FDistribution(1, 5), 0)').value.toCanonicalText(),
      ).equals('infinity');
      check(
        eval
            .evaluate('pdf(InverseGammaDistribution(3, 2), 0)')
            .value
            .toCanonicalText(),
      ).equals('0.0');
      check(
        eval
            .evaluate('cdf(InverseGammaDistribution(3, 2), 0)')
            .value
            .toCanonicalText(),
      ).equals('0.0');
      check(
        eval
            .evaluate('survival(InverseGammaDistribution(3, 2), 0)')
            .value
            .toCanonicalText(),
      ).equals('1.0');
      check(
        eval
            .evaluate('pdf(LogNormalDistribution(0, 1), 0)')
            .value
            .toCanonicalText(),
      ).equals('0.0');
      check(
        eval
            .evaluate('cdf(LogNormalDistribution(0, 1), 0)')
            .value
            .toCanonicalText(),
      ).equals('0.0');
      check(
        eval
            .evaluate('pdf(GammaDistribution(1/2, 2), 0)')
            .value
            .toCanonicalText(),
      ).equals('infinity');
      check(
        eval
            .evaluate('pdf(BetaDistribution(1/2, 2), 0)')
            .value
            .toCanonicalText(),
      ).equals('infinity');

      // Quantile boundary p = 0 and p = 1 avoid tan(+-pi/2) / ln(1/0) undefined
      check(
        eval
            .evaluate('quantile(CauchyDistribution(0, 1), 0)')
            .value
            .toCanonicalText(),
      ).equals('-infinity');
      check(
        eval
            .evaluate('quantile(CauchyDistribution(0, 1), 1)')
            .value
            .toCanonicalText(),
      ).equals('infinity');
      check(
        eval
            .evaluate('quantile(LogisticDistribution(0, 1), 1)')
            .value
            .toCanonicalText(),
      ).equals('infinity');

      // Degenerate distribution plotting and symbolic CDF/survival
      final pDeg = eval.evaluate('plot(DegenerateDistribution(3))').value;
      check(pDeg).isA<PlotValue>();
      final degScene = buildPlotScene2D(pDeg as PlotValue);
      final degDs = degScene.datasets.single as Function2DDataset;
      check(degDs.xs).deepEquals([3.0]);
      check(degDs.ys).deepEquals([1.0]);
      check(
        eval
            .evaluate('cdf(DegenerateDistribution(3), x)')
            .value
            .toCanonicalText(),
      ).contains('piecewise');

      // Explicit range outside a discrete distribution's support still yields
      // valid zero-PMF stem samples and finite bounds/SVG.
      final pOut =
          eval.evaluate('plot(BinomialDistribution(10, 0.4), x: 20..30)').value
              as PlotValue;
      final scene = buildPlotScene2D(pOut);
      final outDs = scene.datasets.single as Function2DDataset;
      check(outDs.xs).isNotEmpty;
      check(outDs.ys).isNotEmpty;
      for (final y in outDs.ys) {
        check(y).equals(0.0);
      }
      check(pOut.minX).isLessOrEqual(pOut.maxX);
      check(outDs.bounds).isNotNull();
      check(renderPlotToSvg(pOut)).contains('<svg ');
    });

    test('places only the 30 distribution constructors in Distributions and operations in Statistics', () {
      final registry = CommandRegistry();
      final distCmds = registry.all
          .where((c) => c.category == CommandCategory.distributions)
          .toList();
      check(distCmds.length).equals(DistributionKind.values.length);
      for (final cmd in distCmds) {
        check(
          cmd.name.endsWith('Distribution'),
          because: 'Expected constructor name in Distributions: ${cmd.name}',
        ).isTrue;
      }

      for (final op in [
        'pdf',
        'logPdf',
        'cdf',
        'survival',
        'mode',
        'skewness',
        'kurtosis',
        'sample',
        'fit',
      ]) {
        final cmd = registry.lookup(op);
        check(cmd, because: 'Missing command $op').isNotNull();
        check(
          cmd!.category,
          because: '$op should belong to Statistics',
        ).equals(CommandCategory.stats);
      }
    });

    test('evaluates empirical sample skewness and kurtosis', () {
      final eval = NablaEvaluator();

      final skewData = [1.0, 2.0, 2.0, 3.0, 10.0];
      check(
        exprToDouble(
          (eval.evaluate('skewness([1, 2, 2, 3, 10])').value as ExprValue).expr,
        )!,
      ).isCloseTo(stats.skewness(skewData, population: false), 1e-12);
      check(
        exprToDouble(
          (eval.evaluate('skewness([1, 2, 2, 3, 10], population: true)').value
                  as ExprValue)
              .expr,
        )!,
      ).isCloseTo(stats.skewness(skewData, population: true), 1e-12);
      check(eval.evaluate('skewness([1, 2])').value)
          .equals(const ExprValue(Constant.undefined));

      final kurtData = [1.0, 2.0, 3.0, 4.0, 10.0];
      check(
        exprToDouble(
          (eval.evaluate('kurtosis([1, 2, 3, 4, 10])').value as ExprValue).expr,
        )!,
      ).isCloseTo(stats.kurtosis(kurtData, population: false), 1e-12);
      check(
        exprToDouble(
          (eval.evaluate('kurtosis([1, 2, 3, 4, 10], population: true)').value
                  as ExprValue)
              .expr,
        )!,
      ).isCloseTo(stats.kurtosis(kurtData, population: true), 1e-12);
      check(eval.evaluate('kurtosis([1, 2, 3])').value)
          .equals(const ExprValue(Constant.undefined));
    });
  });

  group('Session commands', () {
    test('help() lists commands and built-in symbolic functions without duplicates', () {
      final eval = NablaEvaluator();
      final val = eval.evaluate('help()').value;
      check(val).isA<InfoValue>();
      final info = val as InfoValue;
      check(info.title).equals('Commands & Functions');
      check(info.message).contains('Algebra:');
      check(info.message).contains('Distributions:');
      check(info.message).contains('Functions:');
      check(info.message).contains('sin');
      check(info.message).contains('besselJ');

      final allListed = [
        for (final line in info.message.split('\n'))
          ...line.split(': ').last.split(', '),
      ];
      check(allListed.toSet().length).equals(allListed.length);

      // Blank string falls back to listing all commands and functions
      check(eval.evaluate("help('')").value).equals(info);
    });

    test('help(name) prefers command documentation for overlapping command/function names', () {
      final eval = NablaEvaluator();
      for (final name in [
        'integrate',
        'derivative',
        'limit',
        'sum',
        'product',
      ]) {
        final val = eval.evaluate("help('$name')").value;
        check(val).isA<InfoValue>();
        final info = val as InfoValue;
        check(info.title).equals(name);
        check(info.message).contains('$name(');
        check(info.message).contains('Examples:');
      }

      final distVal = eval.evaluate("help('NormalDistribution')").value;
      check(distVal).isA<InfoValue>();
      final distInfo = distVal as InfoValue;
      check(distInfo.title).equals('NormalDistribution');
      check(distInfo.message).contains('NormalDistribution(');
    });

    test('help(name) resolves built-in symbolic functions', () {
      final eval = NablaEvaluator();

      final sinVal = eval.evaluate("help(' sin ')").value;
      check(sinVal).isA<InfoValue>();
      final sinInfo = sinVal as InfoValue;
      check(sinInfo.title).equals('sin');
      check(sinInfo.message).contains('sin(x)');

      final besselVal = eval.evaluate("help('besselJ')").value;
      check(besselVal).isA<InfoValue>();
      final besselInfo = besselVal as InfoValue;
      check(besselInfo.title).equals('besselJ');
      check(besselInfo.message).contains('besselJ(n, z)');

      final piecewiseVal = eval.evaluate("help('piecewise')").value;
      check(piecewiseVal).isA<InfoValue>();
      final piecewiseInfo = piecewiseVal as InfoValue;
      check(piecewiseInfo.title).equals('piecewise');
      check(piecewiseInfo.message).contains('piecewise(');
    });

    test('help(name) returns ErrorValue for unknown names', () {
      final eval = NablaEvaluator();
      final val = eval.evaluate("help('noSuchCommandOrFn')").value;
      check(val).isA<ErrorValue>();
      check((val as ErrorValue).message).contains('noSuchCommandOrFn');
    });

    test(
      'forwards variable assumptions across algebra and calculus commands',
      () {
        final eval = NablaEvaluator();
        eval.evaluate("assume(x, 'positive')");
        check(
          eval.evaluate('substitute(sqrt(y^2), y = x)').value.toCanonicalText(),
        ).equals('x');
        check(
          eval.evaluate('expand(sqrt(x^2) * (x + 1))').value.toCanonicalText(),
        ).equals('x + x ^ 2');
        check(
          eval
              .evaluate('cancel((sqrt(x^2) * x - x)/(x - 1))')
              .value
              .toCanonicalText(),
        ).equals('x');
        check(
          eval
              .evaluate('simplifyTrig(sin(x)^2 + cos(x)^2)')
              .value
              .toCanonicalText(),
        ).equals('1');
        check(eval.evaluate('sum(k, k, 1..n)').value).isA<ExprValue>();
      },
    );

    test('input(..., simplify: false) preserves unsimplified AST initially and on edit', () {
      final eval = NablaEvaluator();
      final rawRes = eval.evaluate(
        'f := input((x^2 - 1)/(x - 1), simplify: false)',
      );
      final ctrl = rawRes.value as InputValue;
      check(ctrl.simplify).isFalse;
      check(ctrl.unwrapped.toCanonicalText()).contains('x ^ 2');

      final edited = eval.evaluate(
        'f := input((x^2 - 1)/(x - 1), simplify: false)',
        controlOverrides: {'f': 'sin(x)^2 + cos(x)^2'},
      );
      final editedCtrl = edited.value as InputValue;
      check(editedCtrl.unwrapped.toCanonicalText()).contains('sin(x)');

      final simplifiedRes = eval.evaluate('g := input(sin(x)^2 + cos(x)^2)');
      final simplifiedCtrl = simplifiedRes.value as InputValue;
      check(simplifiedCtrl.simplify).isTrue;
      check(simplifiedCtrl.unwrapped.toCanonicalText()).equals('1');
    });

    test('evaluates ==, !=, and, or, not, lazy if, match, and try', () {
      final eval = NablaEvaluator();
      // = stays symbolic equation; == and != are value-level booleans
      final eq = eval.evaluate('x = 2').value as ExprValue;
      check(eq.isEquation).isTrue;
      check(eval.evaluate("'a' == 'a'").value).equals(const BoolValue(true));
      check(eval.evaluate("'a' != 'b'").value).equals(const BoolValue(true));
      check(eval.evaluate('2 == 2.0').value).equals(const BoolValue(true));
      check(eval.evaluate('x + 1 == 1 + x').value)
          .equals(const BoolValue(true));

      // Short-circuiting and/or/not
      check(eval.evaluate('false and inverse([[1, 1], [1, 1]])').value)
          .equals(const BoolValue(false));
      check(eval.evaluate('true or inverse([[1, 1], [1, 1]])').value)
          .equals(const BoolValue(true));
      check(eval.evaluate('not (1 == 2)').value).equals(const BoolValue(true));
      check(eval.evaluate('(3 > 1) and (2 <= 2)').value)
          .equals(const BoolValue(true));

      // Lazy if() never evaluates untaken branch
      check(eval.evaluate("if(2 > 1, 'yes', inverse([[1, 1], [1, 1]]))").value)
          .equals(const StringValue('yes'));
      check(eval.evaluate('if(false, inverse([[1, 1], [1, 1]]), 42)').value)
          .equals(ExprValue(IntegerNumber.of(42)));

      // Lazy match() with positional and named default
      check(
        eval
            .evaluate(
              "match('b', 'a', inverse([[1, 1], [1, 1]]), 'b', 99, 'c', inverse([[1, 1], [1, 1]]), 0)",
            )
            .value,
      ).equals(ExprValue(IntegerNumber.of(99)));
      check(eval.evaluate("match('z', 'a', 1, fallback: 'fallback')").value)
          .equals(const StringValue('fallback'));
      check(eval.evaluate("match('z', 'a', 1)").value).isA<ErrorValue>();

      // try() catches errors and returns fallback
      check(eval.evaluate("try(inverse([[1, 1], [1, 1]]), 'singular')").value)
          .equals(const StringValue('singular'));
      check(eval.evaluate('try(inverse([[1, 1], [1, 1]]))').value)
          .equals(const StringValue('—'));
      check(eval.evaluate('try(determinant([[1, 2], [3, 4]]), 0)').value)
          .equals(ExprValue(IntegerNumber.of(-2)));
    });

    test('supports labeled/grouped/segmented select and button controls', () {
      final eval = NablaEvaluator();
      final sel =
          eval
                  .evaluate(
                    "fam := select(['normal', 'beta'], initial: 'beta', labels: ['Normal', 'Beta'], groups: ['Continuous', 'Continuous'], style: 'segmented', label: 'Family')",
                  )
                  .value
              as SelectValue;
      check(sel.selectedIndex).equals(1);
      check(sel.labelAt(0)).equals('Normal');
      check(sel.groups).isNotNull().deepEquals(['Continuous', 'Continuous']);
      check(sel.style).equals('segmented');

      final selRoundTrip = valueFromJson(valueToJson(sel)) as SelectValue;
      check(selRoundTrip).equals(sel);

      // String override matches option value or label
      final selOver =
          eval
                  .evaluate(
                    "fam := select(['normal', 'beta'], labels: ['Normal', 'Beta'])",
                    controlOverrides: {'fam': 'Beta'},
                  )
                  .value
              as SelectValue;
      check(selOver.selectedIndex).equals(1);
    });

    test('evaluates fourierTransform, Puiseux series, toRectangular/toPolar, freeVariables, extrema, inspection, and multivariate stats', () {
      final eval = NablaEvaluator();

      // Fourier & inverse Fourier
      check(
        eval
            .evaluate('fourierTransform(exp(-t^2), t, w)')
            .value
            .toCanonicalText(),
      ).contains('sqrt(pi)');
      check(eval.evaluate('inverseFourierTransform(exp(-w^2 / 4), w, t)').value)
          .isA<ExprValue>();

      // Puiseux series (fractional exponent) + JSON round-trip
      final ps =
          eval.evaluate('series(sqrt(x) * exp(x), x, order: 3)').value
              as SeriesValue;
      check(ps.toCanonicalText()).contains('1/2');
      check(valueFromJson(valueToJson(ps))).equals(ps);
      final tp = eval.evaluate('taylor(sqrt(x) * exp(x), x, order: 3)').value;
      check(tp).isA<ExprValue>();

      // Complex rewriting
      check(eval.evaluate('toRectangular(exp(i*pi/4))').value).isA<ExprValue>();
      check(eval.evaluate('toPolar(1 + i)').value.toCanonicalText())
          .contains('sqrt(2)');

      // freeVariables
      final fv =
          eval.evaluate('freeVariables(z + x^2 + y + pi)').value as ListValue;
      check(fv.elements).deepEquals([
        const StringValue('x'),
        const StringValue('y'),
        const StringValue('z'),
      ]);

      // extrema (symbolic & filtered)
      final exAll = eval.evaluate('extrema(x^3 - 3*x, x)').value as ListValue;
      check(exAll.elements.length).equals(2);
      final exMin =
          eval.evaluate("extrema(x^3 - 3*x, x, kind: 'min')").value
              as ListValue;
      check(exMin.elements.length).equals(1);
      final minPair = exMin.elements.first as ListValue;
      check(minPair.elements[0]).equals(ExprValue(IntegerNumber.one));
      check(minPair.elements[1]).equals(ExprValue(IntegerNumber.of(-2)));

      // latex, mathMl, format, bytecode
      check(eval.evaluate('latex(x^2)').value)
          .equals(const StringValue('{x}^{2}'));
      check((eval.evaluate('mathMl(x^2)').value as StringValue).value)
          .contains('<msup>');
      check(eval.evaluate('format(x^2)').value)
          .equals(const StringValue('x ^ 2'));
      final bc =
          eval.evaluate('bytecode(sin(x)^2 + cos(x)^2, [x])').value
              as InfoValue;
      check(bc.title).equals('Bytecode VM');
      check(bc.message).contains('Registers:');

      // Distribution support, inverseSurvival, mahalanobis
      check(eval.evaluate('support(BetaDistribution(2, 5))').value)
          .equals(RangeValue(IntegerNumber.zero, IntegerNumber.one));
      check(eval.evaluate('support(BinomialDistribution(10, 0.4))').value)
          .equals(RangeValue(IntegerNumber.zero, IntegerNumber.of(10)));
      check(
        (eval.evaluate('support(DirichletDistribution([2, 3, 5]))').value
                as StringValue)
            .value,
      ).contains('simplex');
      final invS =
          eval
                  .evaluate('inverseSurvival(NormalDistribution(0, 1), 0.025)')
                  .value
              as ExprValue;
      check(((invS.expr as RealNumber).value - 1.95996398).abs() < 1e-4).isTrue;
      final maha =
          eval
                  .evaluate(
                    'mahalanobis(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [3, 4])',
                  )
                  .value
              as ExprValue;
      check(((maha.expr as RealNumber).value - 5.0).abs() < 1e-9).isTrue;

      // Multivariate samples in mean, standardDeviation, covariance, scatter
      eval.evaluate(
        'pts := sample(MultivariateNormalDistribution([1, -2], [[1, 0.5], [0.5, 2]]), 40, seed: 7)',
      );
      final mvMean = eval.evaluate('mean(pts)').value as VectorValue;
      check(mvMean.vector.length).equals(2);
      final mvStd =
          eval.evaluate('standardDeviation(pts)').value as VectorValue;
      check(mvStd.vector.length).equals(2);
      final mvCov = eval.evaluate('covariance(pts)').value as MatrixValue;
      check(mvCov.matrix.rowCount).equals(2);
      check(mvCov.matrix.columnCount).equals(2);
      final mvScatter = eval.evaluate('plot(scatter(pts))').value as PlotValue;
      check((mvScatter.layers.single as ScatterPlotLayer).xs.length).equals(40);
    });

    test('supports scatter and summary statistics for matrix sample lists (Wishart) and custom scatter axis labels', () {
      final eval = NablaEvaluator();
      eval.evaluate(
        'ws := sample(WishartDistribution([[1, 0.3], [0.3, 2]], 6), 30, seed: 11)',
      );
      final wScatter =
          eval
                  .evaluate(
                    "plot(scatter(ws), xLabel: 'W₁₁', yLabel: 'W₂₂', title: 'Wishart')",
                  )
                  .value
              as PlotValue;
      final wL = wScatter.layers.single as ScatterPlotLayer;
      check(wL.xs.length).equals(30);
      check(wL.ys.length).equals(30);
      check(wScatter.xLabel).equals('W₁₁');
      check(wScatter.yLabel).equals('W₂₂');
      final scene = buildPlotScene2D(wScatter);
      check(scene.xAxis.label).equals('W₁₁');
      check(scene.yAxis.label).equals('W₂₂');

      final wMean = eval.evaluate('mean(ws)').value as MatrixValue;
      check(wMean.matrix.rowCount).equals(2);
      check(wMean.matrix.columnCount).equals(2);
      final wVar = eval.evaluate('variance(ws)').value as MatrixValue;
      check(wVar.matrix.rowCount).equals(2);
      check(wVar.matrix.columnCount).equals(2);
      final wStd = eval.evaluate('standardDeviation(ws)').value as MatrixValue;
      check(wStd.matrix.rowCount).equals(2);
      check(wStd.matrix.columnCount).equals(2);

      // Exact elementwise mean/variance/stdDev on explicit 2x2 matrix list
      eval.evaluate('ms := [[[1, 2], [3, 4]], [[3, 6], [5, 8]]]');
      final mMean = eval.evaluate('mean(ms)').value as MatrixValue;
      check((mMean.matrix.getUnchecked(0, 0) as RealNumber).value)
          .isCloseTo(2.0, 1e-12);
      check((mMean.matrix.getUnchecked(0, 1) as RealNumber).value)
          .isCloseTo(4.0, 1e-12);
      check((mMean.matrix.getUnchecked(1, 0) as RealNumber).value)
          .isCloseTo(4.0, 1e-12);
      check((mMean.matrix.getUnchecked(1, 1) as RealNumber).value)
          .isCloseTo(6.0, 1e-12);

      final mVar =
          eval.evaluate('variance(ms, population: true)').value as MatrixValue;
      check((mVar.matrix.getUnchecked(0, 0) as RealNumber).value)
          .isCloseTo(1.0, 1e-12);
      check((mVar.matrix.getUnchecked(0, 1) as RealNumber).value)
          .isCloseTo(4.0, 1e-12);
      final mStd =
          eval.evaluate('standardDeviation(ms, population: true)').value
              as MatrixValue;
      check((mStd.matrix.getUnchecked(0, 1) as RealNumber).value)
          .isCloseTo(2.0, 1e-12);

      final mScatter = eval.evaluate('plot(scatter(ms))').value as PlotValue;
      final mL = mScatter.layers.single as ScatterPlotLayer;
      check(mL.xs).deepEquals([1.0, 3.0]);
      check(mL.ys).deepEquals([4.0, 8.0]);

      // Simplex and 3-category multivariate samples plot first two coordinates
      eval.evaluate(
        'dirPts := sample(DirichletDistribution([2, 3, 5]), 25, seed: 3)',
      );
      final dirScatter =
          eval
                  .evaluate("plot(scatter(dirPts), xLabel: 'x₁', yLabel: 'x₂')")
                  .value
              as PlotValue;
      check((dirScatter.layers.single as ScatterPlotLayer).xs.length)
          .equals(25);
      eval.evaluate(
        'multPts := sample(MultinomialDistribution(10, [0.3, 0.4, 0.3]), 25, seed: 3)',
      );
      final multScatter =
          eval
                  .evaluate(
                    "plot(scatter(multPts), xLabel: 'k₁', yLabel: 'k₂')",
                  )
                  .value
              as PlotValue;
      check((multScatter.layers.single as ScatterPlotLayer).xs.length)
          .equals(25);

      // Rejects invalid matrix lists in scatter and summary stats
      check(eval.evaluate('scatter([[[1]], [[2]]])').value).isA<ErrorValue>();
      check(
        eval.evaluate('scatter([[[x, 0], [0, 1]], [[1, 0], [0, 2]]])').value,
      ).isA<ErrorValue>();
      check(
        eval.evaluate('mean([[[1, 2], [3, 4]], [[1, 2, 3], [4, 5, 6]]])').value,
      ).isA<ErrorValue>();

      // Single-matrix sample variance: undefined for sample (n - 1 = 0), 0 for population
      final singleSampleVar =
          eval.evaluate('variance([[[1, 2], [3, 4]]])').value as MatrixValue;
      check(singleSampleVar.matrix.getUnchecked(0, 0))
          .equals(Constant.undefined);
      final singlePopVar =
          eval.evaluate('variance([[[1, 2], [3, 4]]], population: true)').value
              as MatrixValue;
      check((singlePopVar.matrix.getUnchecked(0, 0) as RealNumber).value)
          .equals(0.0);
    });

    test('supports empirical 2D sample scalarField plots for discrete and continuous multivariate draws', () {
      final eval = NablaEvaluator();

      eval.evaluate(
        'multPts := sample(MultinomialDistribution(10, [0.35, 0.35, 0.3]), 200, seed: 42)',
      );
      final multHm =
          eval
                  .evaluate(
                    "plot(scalarField(multPts), x: 0..10, y: 0..10, xLabel: 'k₁', yLabel: 'k₂', title: 'Empirical Frequencies')",
                  )
                  .value
              as PlotValue;
      final ml = multHm.layers.single as ScalarFieldPlotLayer;
      check(multHm.xLabel).equals('k₁');
      check(multHm.yLabel).equals('k₂');
      check(multHm.minX).equals(0.0);
      check(multHm.maxX).equals(10.0);
      check(ml.xs?.length).equals(200);
      check(ml.ys?.length).equals(200);

      final roundTripped = valueFromJson(valueToJson(multHm)) as PlotValue;
      check(roundTripped).equals(multHm);

      // Exact integer counts on explicit lattice points
      final exactHm =
          eval
                  .evaluate(
                    "plot(scalarField([[1, 2], [1, 2], [1, 2], [3, 0]]), xLabel: 'k₁', yLabel: 'k₂')",
                  )
                  .value
              as PlotValue;
      final exactScene = buildPlotScene2D(
        exactHm,
        lazyFields: false,
        fieldCols: 16,
        fieldRows: 16,
      );
      check(exactScene.xAxis.isInteger).isTrue;
      final exactSvg = renderPlotToSvg(exactHm);
      check(exactSvg).contains('<svg ');
      check(exactSvg.contains('NaN')).isFalse;

      // Continuous 2D samples and Wishart matrix samples
      eval.evaluate(
        'mvPts := sample(MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]]), 100, seed: 7)',
      );
      final mvHm =
          eval
                  .evaluate(
                    "plot(scalarField(mvPts), xLabel: 'x₁', yLabel: 'x₂')",
                  )
                  .value
              as PlotValue;
      check(renderPlotToSvg(mvHm).contains('NaN')).isFalse;

      eval.evaluate(
        'wsPts := sample(WishartDistribution([[1, 0.3], [0.3, 2]], 6), 40, seed: 5)',
      );
      final wsHm =
          eval
                  .evaluate(
                    "plot(scalarField(wsPts), xLabel: 'W₁₁', yLabel: 'W₂₂')",
                  )
                  .value
              as PlotValue;
      check(renderPlotToSvg(wsHm).contains('NaN')).isFalse;

      // Rejects invalid sample inputs
      check(eval.evaluate('scalarField([[[1]], [[2]]])').value)
          .isA<ErrorValue>();
    });

    test(
      'extrema finds periodic local extrema and respects explicit range',
      () {
        final eval = NablaEvaluator();
        final sinExtrema =
            eval.evaluate('extrema(sin(x), x, range: -6..6)').value
                as ListValue;
        // On [-6, 6], sin(x) has extrema at -3*pi/2, -pi/2, pi/2, 3*pi/2.
        check(sinExtrema.elements.length).equals(4);

        final outOfRange =
            eval.evaluate('extrema(x^3 - 300*x, x, range: -3..3)').value
                as ListValue;
        check(outOfRange.elements).isEmpty;
      },
    );

    test('preserves empty string on blank input override and parses multi-line parens', () {
      final eval = NablaEvaluator();
      final res = eval.evaluate(
        "rel := input('', label: 'Constraint')",
        controlOverrides: const {'rel': ''},
      );
      final inp = res.value as InputValue;
      check(inp.evaluated).equals(const StringValue(''));
      check(eval.environment.variables['rel']).equals(const StringValue(''));

      final multi = eval.evaluate('(\n  2 + 3\n) * 4').value;
      check(multi).equals(ExprValue(IntegerNumber.of(20)));
    });

    test('quantile and inverseSurvival handle boundaries, discrete distributions, and symbolic params', () {
      final eval = NablaEvaluator();
      // Continuous boundaries
      check(eval.evaluate('quantile(ExponentialDistribution(2), 0)').value)
          .equals(ExprValue(RealNumber.fromDouble(0.0)));
      check(
        eval.evaluate('inverseSurvival(ExponentialDistribution(2), 1)').value,
      ).equals(ExprValue(RealNumber.fromDouble(0.0)));
      check(
        eval.evaluate('inverseSurvival(ExponentialDistribution(2), 0)').value,
      ).equals(const ExprValue(Constant.infinity));

      // Discrete distribution inverse CDF & inverse survival
      final binomQ =
          eval.evaluate('quantile(BinomialDistribution(10, 0.5), 0.5)').value
              as ExprValue;
      check(binomQ.expr).equals(IntegerNumber.of(5));
      final binomInvS =
          eval
                  .evaluate(
                    'inverseSurvival(BinomialDistribution(10, 0.5), 0.5)',
                  )
                  .value
              as ExprValue;
      check(binomInvS.expr).equals(IntegerNumber.of(5));

      // Symbolic quantile & inverseSurvival
      final symQ =
          eval.evaluate('quantile(ExponentialDistribution(lambda), p)').value
              as ExprValue;
      check(symQ.expr.freeVariables).contains('lambda');
      check(symQ.expr.freeVariables).contains('p');
      final symInvS =
          eval
                  .evaluate(
                    'inverseSurvival(ExponentialDistribution(lambda), p)',
                  )
                  .value
              as ExprValue;
      check(symInvS.expr.freeVariables).contains('lambda');
      check(symInvS.expr.freeVariables).contains('p');

      // Out-of-range probability returns ErrorValue
      check(eval.evaluate('quantile(NormalDistribution(0, 1), 1.5)').value)
          .isA<ErrorValue>();
      check(
        eval.evaluate('inverseSurvival(NormalDistribution(0, 1), -0.1)').value,
      ).isA<ErrorValue>();
    });
  });

  group('Evaluator, Operators & Command Edge Cases', () {
    test(
      'evaluates approximate with significant digits and validates range',
      () {
        final eval = NablaEvaluator();
        check(eval.evaluate('approximate(pi, digits: 5)').value)
            .equals(const ExprValue(RealNumber(3.1416)));
        check(eval.evaluate('approximate(pi + e*i, digits: 4)').value).equals(
          ExprValue(
            ComplexNumber.of(const RealNumber(3.142), const RealNumber(2.718)),
          ),
        );
        check(eval.evaluate('approximate(pi, digits: 0)').value)
            .isA<ErrorValue>();
        check(eval.evaluate('approximate(pi, digits: 16)').value)
            .isA<ErrorValue>();
      },
    );

    test(
      'evaluates matrix and vector arithmetic, unary ops, and indexing errors',
      () {
        final eval = NablaEvaluator();
        // Matrix-scalar, power, inverse, matrix-vector
        check(eval.evaluate('[[1, 2], [3, 4]] * 2').value).isA<MatrixValue>();
        check(eval.evaluate('[[2, 4], [6, 8]] / 2').value).isA<MatrixValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] ^ 2').value).isA<MatrixValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] ^ 0').value).isA<MatrixValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] ^ -1').value).isA<MatrixValue>();
        check(eval.evaluate('[[1, 1], [1, 1]] ^ -1').value).isA<ErrorValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] ^ -2').value).isA<ErrorValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] + 1').value).isA<ErrorValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] / [[1, 0], [0, 1]]').value)
            .isA<ErrorValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] * [1, 2]').value)
            .isA<VectorValue>();
        check(eval.evaluate('[[1, 2], [3, 4]] * [1, 2, 3]').value)
            .isA<ErrorValue>();
        check(eval.evaluate('-[[1, 2], [3, 4]]').value).isA<MatrixValue>();

        // Vector arithmetic & unary ops
        check(eval.evaluate('[1, 2] + [3, 4]').value).isA<VectorValue>();
        check(eval.evaluate('[3, 4] - [1, 2]').value).isA<VectorValue>();
        check(eval.evaluate('[1, 2] * [3, 4]').value)
            .equals(ExprValue(IntegerNumber.of(11)));
        check(eval.evaluate('[1, 2] * 3').value).isA<VectorValue>();
        check(eval.evaluate('3 * [1, 2]').value).isA<VectorValue>();
        check(eval.evaluate('[2, 4] / 2').value).isA<VectorValue>();
        check(eval.evaluate('-[1, 2]').value).isA<VectorValue>();
        check(eval.evaluate('[1, 2] / [3, 4]').value).isA<ErrorValue>();
        check(eval.evaluate('[1, 2] + 1').value).isA<ErrorValue>();
        check(eval.evaluate("-'abc'").value).isA<ErrorValue>();
        check(eval.evaluate('√9').value).equals(ExprValue(IntegerNumber.of(3)));
        check(eval.evaluate("√'abc'").value).isA<ErrorValue>();
        check(eval.evaluate("'a' + 1").value).isA<ErrorValue>();
        check(eval.evaluate('[[1, 2], [3]]').value).isA<ErrorValue>();
        check(eval.evaluate("[['a', 1], [2, 3]]").value).isA<ListValue>();

        // Indexing edge cases
        check(eval.evaluate('[1, 2][0, 1]').value).isA<ErrorValue>();
        check(eval.evaluate("['a', 'b'][0, 1]").value).isA<ErrorValue>();
        check(eval.evaluate('[[1, 2], [3, 4]][0, 1, 2]').value)
            .isA<ErrorValue>();
        check(eval.evaluate("'hi'[0, 1]").value).isA<ErrorValue>();
        check(eval.evaluate('5[0]').value).isA<ErrorValue>();
        check(eval.evaluate("[1, 2]['a']").value).isA<ErrorValue>();
        check(eval.evaluate('[1, 2][true]').value).isA<ErrorValue>();
        check(eval.evaluate("'a'..1").value).isA<ErrorValue>();
      },
    );

    test('handles empty input, forceApproximate, relative refs, controls, assume, and special forms', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('   ').value).equals(const InfoValue(''));
      check(eval.evaluate('pi', forceApproximate: true).value)
          .equals(const ExprValue(RealNumber(3.141592653589793)));

      // Relative r[-1] reference resolving ControlGroupValue
      const ctrlGroup = ControlGroupValue([
        SliderValue(
          key: 'a',
          min: 0,
          max: 10,
          step: 1,
          defaultValue: 2,
          value: 2,
        ),
        SliderValue(
          key: 'b',
          min: 0,
          max: 10,
          step: 1,
          defaultValue: 7,
          value: 7,
        ),
      ]);
      final relRes = eval.evaluate(
        'r[-1] + 3',
        currentMathId: 2,
        lookupResult: (id) => id == 1 ? ctrlGroup : null,
      );
      check(relRes.value).equals(ExprValue(IntegerNumber.of(10)));

      // Unbound anonymous control & invalidation
      final cleared = <String>{};
      final anonCtrl = eval.evaluate(
        'slider(0..a)',
        invalidatedSymbols: const {'a'},
        clearedControlKeys: cleared,
      );
      check(anonCtrl.value).isA<ErrorValue>();
      eval.evaluate('a := 5');
      final anonOk = eval.evaluate(
        'slider(0..a)',
        invalidatedSymbols: const {'a'},
        clearedControlKeys: cleared,
      );
      check(anonOk.value).isA<SliderValue>();
      check(cleared).contains('ctrl-0');

      // assume variants and errors
      check(eval.evaluate('assume(x != 0)').value).isA<InfoValue>();
      check(eval.evaluate("assume('y > 2')").value).isA<InfoValue>();
      check(eval.evaluate('assume(0)').value).isA<InfoValue>();
      check(eval.evaluate("assume('none')").value).isA<InfoValue>();
      check(eval.evaluate('assume()').value).isA<ErrorValue>();
      check(eval.evaluate("assume(123, 'positive')").value).isA<ErrorValue>();
      check(eval.evaluate('assume(x, 123)').value).isA<ErrorValue>();
      check(eval.evaluate('assume(42)').value).isA<ErrorValue>();

      // if/match/try error paths & hypergeometric/symbolic calls
      check(eval.evaluate('if(true, 1)').value).isA<ErrorValue>();
      check(eval.evaluate('if(5, 1, 2)').value).isA<ErrorValue>();
      check(eval.evaluate('match(1, 1)').value).isA<ErrorValue>();
      check(eval.evaluate('match(1, 1, 2, bad: 3)').value).isA<ErrorValue>();
      check(eval.evaluate('match(1, 1, 2, 3, fallback: 4)').value)
          .isA<ErrorValue>();
      check(eval.evaluate('try()').value).isA<ErrorValue>();
      check(eval.evaluate('unknownFn(x, bad: 1)').value).isA<ErrorValue>();
      check(eval.evaluate("unknownFn('str')").value).isA<ErrorValue>();
      check(eval.evaluate('unknownFn(x)').value).isA<ExprValue>();
      check(eval.evaluate('hypergeometric([1, 2], [3], x)').value)
          .isA<ExprValue>();
    });

    test(
      'covers table construction, indexing, and error paths in data commands',
      () {
        final eval = NablaEvaluator();
        final t1 = eval
            .evaluate(
              "t := table(['name', 'val', 'ok'], [['a', 1/2, true], ['b', 2.5, false]])",
            )
            .value;
        check(t1).isA<TableValue>();
        check(eval.evaluate("t['name']").value).isA<ListValue>();
        check(eval.evaluate("t['missing']").value).isA<ErrorValue>();
        check(eval.evaluate('t[0, 1]').value).isA<ErrorValue>();

        check(eval.evaluate('table([x, y], [[1, 2], [3, 4]])').value)
            .isA<TableValue>();
        check(eval.evaluate("table(['a'], [[1], [2]])").value)
            .isA<TableValue>();
        check(eval.evaluate("table(['a', 'b'], [1, 2])").value)
            .isA<ErrorValue>();
        check(eval.evaluate('table([], [[1]])').value).isA<ErrorValue>();
        check(eval.evaluate('table(42, [[1]])').value).isA<ErrorValue>();
        check(eval.evaluate("table(['a', 'b'], [[1]])").value)
            .isA<ErrorValue>();
        check(eval.evaluate("table(['a'], 42)").value).isA<ErrorValue>();
        check(eval.evaluate('describe(42)').value).isA<ErrorValue>();
      },
    );

    test('covers plot, scatter, markers, and layered plot edge cases', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('plot(scatter([[1, 2], [3, 4]]))').value)
          .isA<PlotValue>();
      check(eval.evaluate('scatter([[1, 2], [3, 4]])').value)
          .isA<PlotLayerValue>();
      check(eval.evaluate('scatter(42)').value).isA<ErrorValue>();
      check(eval.evaluate('scatter([1, 2], [1])').value).isA<ErrorValue>();
      check(eval.evaluate('plot([sin(x), scatter([1, 2], [0, 1])])').value)
          .isA<PlotValue>();
      check(eval.evaluate('plot([sin(x), scatter([1, 2])])').value)
          .isA<PlotValue>();
      check(eval.evaluate('plot([sin(x), scatter([1, 2, 3])])').value)
          .isA<PlotValue>();
      check(eval.evaluate('plot([sin(x), scatter([1])])').value)
          .isA<PlotValue>();
      check(
        eval.evaluate('plot([sin(x), scatter(extrema(x^3 - 3*x, x))])').value,
      ).isA<PlotValue>();
      check(
        eval
            .evaluate(
              "plot([histogram([1, 2, 2, 3]), scatter([1, 2], [1, 2]), curve(sin(x)), ''])",
            )
            .value,
      ).isA<PlotValue>();
      check(eval.evaluate("plot3D('bad')").value).isA<ErrorValue>();
      check(
        eval
            .evaluate(
              'plot([NormalDistribution(0, 1), BinomialDistribution(5, 0.5)])',
            )
            .value,
      ).isA<PlotValue>();
      check(eval.evaluate('plot([NormalDistribution(0, 1), sin(x)])').value)
          .isA<PlotValue>();
      check(eval.evaluate("plot([NormalDistribution(0, 1), 'bad'])").value)
          .isA<ErrorValue>();
      check(eval.evaluate("plot(['bad'])").value).isA<ErrorValue>();
      check(eval.evaluate("plot('bad')").value).isA<ErrorValue>();
      check(eval.evaluate("curve('bad')").value).isA<ErrorValue>();
      check(eval.evaluate('histogram([])').value).isA<ErrorValue>();
    });

    test('covers matrix samples in stats and command helpers', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('mean([[1, 2], [3, 4]])').value).isA<VectorValue>();
      check(eval.evaluate('variance([[1, 2], [3, 4]])').value)
          .isA<VectorValue>();
      check(eval.evaluate('standardDeviation([[1, 2], [3, 4]])').value)
          .isA<VectorValue>();
      check(eval.evaluate('covariance([[1, 2], [3, 4]])').value)
          .isA<MatrixValue>();
      check(eval.evaluate('quantile([1, 2, 3], x)').value).isA<ErrorValue>();
      check(eval.evaluate("simplify(sin(n*pi), domain: 'integer')").value)
          .isA<ExprValue>();
      check(eval.evaluate('svd([[x, 1], [0, 1]])').value).isA<ErrorValue>();
      check(inferVariable(Expr.parse('t^2'))).equals('t');
      check(inferVariable(Expr.parse('z^2'))).equals('z');
      check(inferVariable(Expr.parse('b + a'))).equals('a');
    });

    test('every registered action chip predicate and call builder produces valid code', () {
      final eval = NablaEvaluator();
      final samples = <(String, NablaValue)>[
        ('x^2 - 1', ExprValue(Expr.parse('x^2 - 1'))),
        ('x^2 + y^2', ExprValue(Expr.parse('x^2 + y^2'))),
        ('[[2, 1], [1, 2]]', eval.evaluate('[[2, 1], [1, 2]]').value),
        (
          '[[1, 2, 3], [4, 5, 6]]',
          eval.evaluate('[[1, 2, 3], [4, 5, 6]]').value,
        ),
        (
          'NormalDistribution(0, 1)',
          eval.evaluate('NormalDistribution(0, 1)').value,
        ),
        (
          'MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]])',
          eval
              .evaluate(
                'MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]])',
              )
              .value,
        ),
        (
          'WishartDistribution([[1, 0], [0, 1]], 5)',
          eval.evaluate('WishartDistribution([[1, 0], [0, 1]], 5)').value,
        ),
      ];

      for (final cmd in eval.registry.all) {
        if (cmd.chipLabel == null || cmd.appliesTo == null) continue;
        for (final (src, val) in samples) {
          if (cmd.appliesTo!(val)) {
            final call = cmd.buildChipCall!(src, val);
            final res = eval.evaluate(call);
            check(
              res.value is ErrorValue,
              because: 'Chip ${cmd.name} generated "$call" -> ${res.value}',
            ).isFalse;
          }
        }
      }
    });

    test('covers interactive controls, session state, and numeric command edge cases', () {
      final eval = NablaEvaluator();
      // interactive.dart: default input(), select label/expr defaults and errors
      check(eval.evaluate('input()').value).isA<InputValue>();
      check(eval.evaluate("select(['a', 'b'], labels: 42)").value)
          .isA<ErrorValue>();
      check(eval.evaluate("select(['a', 'b'], labels: ['onlyOne'])").value)
          .isA<ErrorValue>();
      check(
        eval
            .evaluate("select(['a', 'b'], labels: ['A', 2], initial: '2')")
            .value,
      ).isA<SelectValue>();
      check(eval.evaluate('select([sin(x), cos(x)], initial: cos(x))').value)
          .isA<SelectValue>();

      // session.dart: variables() with variables, functions, domain & relational assumptions
      eval.evaluate('a := 2');
      eval.evaluate('f(t) := t^2');
      eval.evaluate("assume(x, 'positive')");
      eval.evaluate('assume(y > 0)');
      final stateInfo = eval.evaluate('variables()').value as InfoValue;
      check(stateInfo.message).contains('Variables:');
      check(stateInfo.message).contains('Functions:');
      check(stateInfo.message).contains('Assumptions:');

      // numeric.dart: guess, mismatched system, equation system, bandStop, kaiser, errors
      check(
        eval
            .evaluate(
              "numericSolve(cos(x) - x, x, guess: 0.7, method: 'newtonRaphson')",
            )
            .value,
      ).isA<ExprValue>();
      check(
        eval
            .evaluate(
              'numericSolveSystem([x + y = 3, x - y = 1], [x, y], [1, 1])',
            )
            .value,
      ).isA<VectorValue>();
      check(eval.evaluate('numericSolveSystem([x - 1], [x, y], [1])').value)
          .isA<ErrorValue>();
      check(
        eval
            .evaluate(
              "designButterworth(2, 20, highCutoff: 60, type: 'bandStop', sampleRate: 200)",
            )
            .value,
      ).isA<ListValue>();
      check(
        eval.evaluate("designFir(9, 0.25, window: 'kaiser', beta: 8)").value,
      ).isA<VectorValue>();
      check(eval.evaluate('filterSignal(42, [1, 2])').value).isA<ErrorValue>();
      check(eval.evaluate('fft(42)').value).isA<ErrorValue>();
      check(eval.evaluate('fft([1/2, x])').value).isA<ErrorValue>();
      check(eval.evaluate('fft([1/2, 1/4])').value).isA<VectorValue>();
    });

    test('approximate rounds compound symbolic and complex expressions to significant digits', () {
      final eval = NablaEvaluator();
      check(
        eval
            .evaluate('approximate(pi * x + sqrt(2), digits: 3)')
            .value
            .toCanonicalText(),
      ).equals('1.41 + 3.14 * x');
      final complexRes = eval.evaluate(
        'approximate(1/3 + i * sqrt(2), digits: 4)',
      );
      check(complexRes.value.toCanonicalText()).equals('0.3333 + 1.414 * i');
    });

    test('plots bounded and semi-bounded continuous distributions directly with support guards', () {
      final eval = NablaEvaluator();
      for (final (:distExpr, :range, :outside, :inside) in const [
        (
          distExpr: 'UniformDistribution(0, 1)',
          range: '-1..2',
          outside: [-0.5, 1.5],
          inside: 0.5,
        ),
        (
          distExpr: 'BetaDistribution(2, 5)',
          range: '-0.5..1.5',
          outside: [-0.2, 1.2],
          inside: 0.3,
        ),
        (
          distExpr: 'ExponentialDistribution(2)',
          range: '-1..3',
          outside: [-0.5],
          inside: 0.5,
        ),
        (
          distExpr: 'ParetoDistribution(3, 2)',
          range: '0..5',
          outside: [1.0],
          inside: 3.0,
        ),
      ]) {
        final plotRes = eval.evaluate('plot($distExpr, x: $range)').value;
        check(plotRes, because: distExpr).isA<PlotValue>();
        final pv = plotRes as PlotValue;
        check(
          (pv.layers.single as CurvePlotLayer).distribution,
          because: distExpr,
        ).isNotNull();
        final ds = buildPlotScene2D(pv).datasets.single as Function2DDataset;
        double sampleAt(double targetX) {
          var best = 0;
          var bestDist = (ds.xs[0] - targetX).abs();
          for (var i = 1; i < ds.xs.length; i++) {
            final d = (ds.xs[i] - targetX).abs();
            if (d < bestDist) {
              bestDist = d;
              best = i;
            }
          }
          return ds.ys[best];
        }

        for (final xOut in outside) {
          check(sampleAt(xOut), because: '$distExpr at $xOut').equals(0.0);
        }
        check(
          sampleAt(inside),
          because: '$distExpr at $inside',
        ).isGreaterThan(0);
      }
      check(eval.evaluate('support(UniformDistribution(0.5, 2.5))').value)
          .isA<RangeValue>();
      check(eval.evaluate('kurtosis(StudentDistribution(nu))').value)
          .isA<ExprValue>();
      check(
        eval
            .evaluate(
              'logPdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [x, y])',
            )
            .value,
      ).isA<ExprValue>();
      check(eval.evaluate('sample(NormalDistribution(0, 1), seed: 1)').value)
          .isA<ExprValue>();
      check(
        eval.evaluate('sample(BinomialDistribution(5, 0.5), seed: 1)').value,
      ).isA<ExprValue>();
      check(
        eval
            .evaluate('pdf(DirichletDistribution([2, 2]), [-1, 2])')
            .value
            .toCanonicalText(),
      ).equals('0.0');
    });

    test('reports clear distribution validation and error messages', () {
      final eval = NablaEvaluator();
      final invSurvErr = eval
          .evaluate(
            'inverseSurvival(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), 0.5)',
          )
          .value;
      check(invSurvErr).isA<ErrorValue>();
      check((invSurvErr as ErrorValue).message).contains('inverseSurvival()');

      final sampleErr = eval
          .evaluate('sample(NormalDistribution(0, 1), 0)')
          .value;
      check(sampleErr).isA<ErrorValue>();
      check((sampleErr as ErrorValue).message).contains('sample() count');

      for (final bad in [
        'covariance(NormalDistribution(0, 1))',
        'mahalanobis(NormalDistribution(0, 1), [0])',
        'mahalanobis(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [1, 2, 3])',
        'plot(NormalDistribution(mu, 1))',
        'plot([curve(NormalDistribution(mu, 1))])',
        'plot([curve(NormalDistribution(mu, 1), x: -3..3)])',
        'plot([curve(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]))])',
        'plot(scalarField(MultivariateNormalDistribution([mu, 0], [[1, 0], [0, 1]]), x: -3..3, y: -3..3))',
        'plot(scalarField(WishartDistribution([[1, 0, 0], [0, 1, 0], [0, 0, 1]], 5), x: -3..3, y: -3..3))',
        'surface(MultivariateNormalDistribution([mu, 0], [[1, 0], [0, 1]]))',
        'surface(WishartDistribution([[1, 0, 0], [0, 1, 0], [0, 0, 1]], 5))',
        'plot3D(MultivariateNormalDistribution([mu, 0], [[1, 0], [0, 1]]))',
        'plot3D(MultivariateNormalDistribution([0, 0, 0], [[1, 0, 0], [0, 1, 0], [0, 0, 1]]))',
        'plot3D(DirichletDistribution([1, 2]))',
        'plot3D(MultinomialDistribution(5, [0.5, 0.5]))',
        'plot3D(WishartDistribution([[1, 0, 0], [0, 1, 0], [0, 0, 1]], 5))',
        "pdf(NormalDistribution(0, 1), 'bad')",
        "logPdf(NormalDistribution(0, 1), 'bad')",
        'cdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), 0)',
        'survival(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), 0)',
        'sample(NormalDistribution(mu, 1), 5)',
        "fit('PoissonDistribution', [1.5, 2.0])",
        "fit('MultivariateNormalDistribution', [[1, x], [3, 4]])",
        "fit('MultivariateNormalDistribution', 42)",
        'pdf(WishartDistribution([[1, 0], [0, 1]], 4), [1, 2])',
        'pdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [1, 2, 3])',
        'pdf(MultivariateStudentDistribution([0, 0], [[1, 0], [0, 1]], 4), [1, 2, 3])',
        'pdf(DirichletDistribution([1, 2]), [0.5, 0.2, 0.3])',
        'quantile(GammaDistribution(a, 1), 0.5)',
        'pdf(BinomialDistribution(2.5, 0.5), 1)',
        'pdf(CategoricalDistribution([x, 1]), 0)',
        'pdf(WishartDistribution([[a, 0], [0, 1]], 4), [[1, 0], [0, 1]])',
      ]) {
        check(eval.evaluate(bad).value, because: bad).isA<ErrorValue>();
      }
      // Matrix sample fitting for MultivariateNormalDistribution
      check(
        eval
            .evaluate(
              "fit('MultivariateNormalDistribution', [[1, 2], [2, 3], [3, 5], [4, 6]])",
            )
            .value,
      ).isA<DistributionValue>();
    });

    test('covers algebra, calculus, linear, numbers, data, and evaluator edge cases', () {
      final eval = NablaEvaluator();
      // algebra: solve with domain, rewrite to sinCos
      check(
        eval
            .evaluate("solve(x^2 = 4, x, domain: 'positive')")
            .value
            .toCanonicalText(),
      ).equals('2');
      check(eval.evaluate("rewrite(tan(x), 'sinCos')").value).isA<ExprValue>();

      // calculus: integrateMultiple range mismatch, laplaceTransform variable inference
      check(eval.evaluate('integrateMultiple(x * y, [x, y], [0..1])').value)
          .isA<ErrorValue>();
      check(eval.evaluate('laplaceTransform(t^2)').value).isA<ExprValue>();

      // linear: general p-norm (p != 1, 2)
      final p3 = eval.evaluate('norm([1, 2, 3], p: 3)').value as ExprValue;
      check((p3.expr as RealNumber).value).isCloseTo(3.3019272488, 1e-6);

      // numbers: length on unsupported type
      check(eval.evaluate('length(42)').value).isA<ErrorValue>();

      // data: non-string header, VectorValue row inside ListValue, symbolic & non-primitive cell
      eval.evaluate('row1 := [1, x]');
      final tbl = eval.evaluate("table([1, 'b'], [row1, [2, true]])").value;
      check(tbl).isA<TableValue>();
      final tblInfo = eval.evaluate("table(['a'], [[variables()]])").value;
      check(tblInfo).isA<TableValue>();

      // evaluator: string indexing, symbolic equality/inequality, hypergeometric ListValue
      check(eval.evaluate("'hello'[1]").value).equals(const StringValue('e'));
      check(eval.evaluate("'hello'[-1]").value).equals(const StringValue('o'));
      check(eval.evaluate('x + x == 2 * x').value)
          .equals(const BoolValue(true));
      check(eval.evaluate('1 != 2').value).equals(const BoolValue(true));
      final neqExpr = (eval.evaluate('x + 1 != x + 2').value as ExprValue).expr;
      check(neqExpr).isA<Relational>();
      check((neqExpr as Relational).op).equals(RelationalOp.notEqual);
      check(eval.evaluate('solve(x != 2, x)').value).isA<IntervalSetValue>();
      check(eval.evaluate('if(x = x, 1, 0)').value)
          .equals(ExprValue(IntegerNumber.one));
      check(eval.evaluate('if(x != x + 1, 1, 0)').value)
          .equals(ExprValue(IntegerNumber.one));
      eval.evaluate('u := [1/2]; l := [3/2]');
      check(eval.evaluate('hypergeometric(u, l, 0)').value)
          .equals(ExprValue(IntegerNumber.one));
      // hypergeometric with ListValue arguments (e.g. from solve)
      check(
        eval
            .evaluate('hypergeometric(solve(x^2 = 1, x), solve(x = 3, x), 0)')
            .value,
      ).equals(ExprValue(IntegerNumber.one));

      // Nested controls group flattening (via multi-statement assignments),
      // empty input formula, parse error inside input, and UnsupportedError
      check(eval.evaluate('a := slider(0..1); b := slider(0..1)').value)
          .isA<ControlGroupValue>();
      // Mixing interactive controls and plot()/plot3D() in one cell must error
      // rather than silently discarding the plot output.
      final mixed2d = eval
          .evaluate('k := slider(1..5, initial: 2); plot(sin(k * x))')
          .value;
      check(mixed2d).isA<ErrorValue>();
      check((mixed2d as ErrorValue).message).contains('separate cell');
      final mixed3d = eval
          .evaluate(
            'show := toggle(true); plot3D(sin(x) * cos(y), x: -1..1, y: -1..1)',
          )
          .value;
      check(mixed3d).isA<ErrorValue>();
      check((mixed3d as ErrorValue).message).contains('separate cell');

      // Layer-owned variables, per-curve x domain, inference, and validation
      final piecewise =
          eval
                  .evaluate(
                    'plot([curve(sin(x), x, x: -pi..0), curve(cos(t), t, x: 0..pi)])',
                  )
                  .value
              as PlotValue;
      check(piecewise.minX).isCloseTo(-math.pi, 1e-6);
      check(piecewise.maxX).isCloseTo(math.pi, 1e-6);
      check((piecewise.layers[0] as CurvePlotLayer).minX)
          .isNotNull()
          .isCloseTo(-math.pi, 1e-6);
      check((piecewise.layers[0] as CurvePlotLayer).maxX)
          .isNotNull()
          .isCloseTo(0.0, 1e-6);
      check(valueFromJson(valueToJson(piecewise))).equals(piecewise);

      // parametric() infers variable across all expressions (not just exprs.first)
      final vertParam =
          eval.evaluate('plot(parametric([1, sin(t)], range: 0..pi))').value
              as PlotValue;
      check((vertParam.layers.single as ParametricPlotLayer).variables)
          .deepEquals(['t']);

      // surface(y^2) and plot3D(y^2) infer ('x', 'y') rather than ('y', 'y')
      final trough =
          eval.evaluate('plot3D(y^2, x: -1..1, y: -2..2)').value as PlotValue;
      final surf = trough.layers.single as SurfacePlotLayer;
      check(surf.xVariable).equals('x');
      check(surf.yVariable).equals('y');

      // curve() validates unbound variables immediately and rejects duplicate /
      // wrong-arity explicit variable lists across layer commands.
      check(eval.evaluate('curve(sin(unboundVar * x), x)').value)
          .isA<ErrorValue>();
      check(eval.evaluate('surface(x^2, [x, x])').value).isA<ErrorValue>();
      check(eval.evaluate('surface(x^2, [x])').value).isA<ErrorValue>();
      check(eval.evaluate('polar3D(1, [theta])').value).isA<ErrorValue>();
      check(eval.evaluate('vectorField([x, y], [x, x])').value)
          .isA<ErrorValue>();
      check(eval.evaluate('ode(y, t, t)').value).isA<ErrorValue>();
      check(eval.evaluate('ode3D([x, y, z], [x, y, z], x)').value)
          .isA<ErrorValue>();
      check(eval.evaluate('plane(z = 1, [x, y])').value).isA<ErrorValue>();

      // Distribution layers respect layer-local x/y ranges instead of falling
      // back to unrelated default domains or expanding beyond layer bounds.
      final partialDist2d =
          eval
                  .evaluate(
                    'plot(scalarField(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), x: -2..2))',
                  )
                  .value
              as PlotValue;
      check(partialDist2d.minX).isCloseTo(-2.0, 1e-9);
      check(partialDist2d.maxX).isCloseTo(2.0, 1e-9);
      check(partialDist2d.minY).isNotNull().isCloseTo(-3.5, 1e-9);
      check(partialDist2d.maxY).isNotNull().isCloseTo(3.5, 1e-9);

      final boundedDist3d =
          eval
                  .evaluate(
                    'plot3D(surface(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), x: -1..1, y: -1..1))',
                  )
                  .value
              as PlotValue;
      check(boundedDist3d.minX).isCloseTo(-1.0, 1e-9);
      check(boundedDist3d.maxX).isCloseTo(1.0, 1e-9);
      check(boundedDist3d.minY).isNotNull().isCloseTo(-1.0, 1e-9);
      check(boundedDist3d.maxY).isNotNull().isCloseTo(1.0, 1e-9);

      // Dimension-mismatch errors and PlotLayerValue text use exact commandName
      final wrongDim2d = eval
          .evaluate('plot(parametric3D([cos(t), sin(t), t], t))')
          .value;
      check(wrongDim2d).isA<ErrorValue>();
      check((wrongDim2d as ErrorValue).message).contains('parametric3D()');
      final wrongDim3d = eval.evaluate('plot3D(vertical(0))').value;
      check(wrongDim3d).isA<ErrorValue>();
      check((wrongDim3d as ErrorValue).message).contains('vertical()');
      check(eval.evaluate('scatter3D([[0, 0, 0]])').value.toCanonicalText())
          .startsWith('scatter3D(');

      // scatter/scatter3D per-point expressions work even when user variables
      // are named x, y, z; user-function callbacks bind defaults & check arity.
      final scEval = NablaEvaluator();
      scEval.evaluate('x := [1, 2, 3]; y := [4, 5, 6]; z := [7, 8, 9]');
      final sc2d =
          scEval.evaluate('scatter(x, y, color: x^2 + y^2, size: x + 2)').value
              as PlotLayerValue;
      final sl2d = sc2d.layer as ScatterPlotLayer;
      check(sl2d.colorValues).isNotNull().deepEquals([17.0, 29.0, 45.0]);
      check(sl2d.sizes).isNotNull().deepEquals([3.0, 4.0, 5.0]);

      final sc3d =
          scEval.evaluate('scatter3D(x, y, z, color: x + y + z)').value
              as PlotLayerValue;
      check((sc3d.layer as ScatterPlotLayer).colorValues)
          .isNotNull()
          .deepEquals([12.0, 15.0, 18.0]);

      scEval.evaluate('scaled(u, v, {scale = 2}) := scale * (u + v)');
      final fnStyled =
          scEval.evaluate('scatter(x, y, size: scaled)').value
              as PlotLayerValue;
      check((fnStyled.layer as ScatterPlotLayer).sizes)
          .isNotNull()
          .deepEquals([10.0, 14.0, 18.0]);

      scEval.evaluate('needsThree(u, v, w) := u + v + w');
      check(scEval.evaluate('scatter(x, y, size: needsThree)').value)
          .isA<ErrorValue>();

      // CSS-color-returning callbacks, string-list length check, non-numeric size check
      scEval.evaluate("pickColor(u, v) := if(u > 1.5, '#10b981', '#ef4444')");
      final strColored =
          scEval.evaluate('scatter(x, y, color: pickColor)').value
              as PlotLayerValue;
      check((strColored.layer as ScatterPlotLayer).colors)
          .isNotNull()
          .deepEquals(['#ef4444', '#10b981', '#10b981']);
      check((strColored.layer as ScatterPlotLayer).colorValues).isNull;
      check(scEval.evaluate("scatter(x, y, color: ['#ef4444'])").value)
          .isA<ErrorValue>();
      check(scEval.evaluate('scatter(x, y, size: pickColor)').value)
          .isA<ErrorValue>();

      // parametric3D validates colormap enum values
      check(
        eval
            .evaluate(
              "parametric3D([cos(u)*sin(v), sin(u)*sin(v), cos(v)], [u, v], colormap: 'bogus')",
            )
            .value,
      ).isA<ErrorValue>();

      // horizontal() supports secondary Y-axis and PlotValue uses commandName
      final hRight =
          eval.evaluate("horizontal(0.5, axis: 'right', label: 'Mid')").value
              as PlotLayerValue;
      check((hRight.layer as ReferencePlotLayer).yAxis).equals('right');
      check(
        eval.evaluate('plot3D(scatter3D([[0, 0, 0]]))').value.toCanonicalText(),
      ).contains('scatter3D');
      check(eval.evaluate('plot(vertical(1))').value.toCanonicalText())
          .contains('vertical');
      check(eval.evaluate("input('')").value).isA<InputValue>();
      check(eval.evaluate("input('1 +')").value).isA<InputValue>();
      check(eval.evaluate('solve(unknownSym > 0, x)').value).isA<ErrorValue>();

      // Plot commands: multi-layer with distribution, expression, layer, and invalid element
      check(
        eval
            .evaluate(
              'plot([NormalDistribution(0, 1), curve(sin(t)), cos(t), x^2])',
            )
            .value,
      ).isA<PlotValue>();
      check(eval.evaluate("plot(['not a curve'])").value).isA<ErrorValue>();
      check(eval.evaluate('scatter([1, 2], [3, 4])').value)
          .isA<PlotLayerValue>();
      check(eval.evaluate('plot(scatter([1, 2], [3, 4]))').value)
          .isA<PlotValue>();

      // Distribution commands: heavy-tailed df=1 MultivariateStudent plot3D (non-finite mean/cov fallback),
      // Pareto with small shape, unsupported fit target, non-integer discrete fit, symbolic/error branches
      check(
        eval
            .evaluate(
              'plot3D(MultivariateStudentDistribution([0, 0], [[1, 0], [0, 1]], 1))',
            )
            .value,
      ).isA<PlotValue>();
      check(eval.evaluate('plot(ParetoDistribution(1, 0.2))').value)
          .isA<PlotValue>();
      check(
        eval
            .evaluate('plot(DiscreteUniformDistribution(-2000000, 2000000))')
            .value,
      ).isA<PlotValue>();
      check(eval.evaluate('plot(StudentDistribution(0.5))').value)
          .isA<PlotValue>();
      check(eval.evaluate('sample(NormalDistribution(0, 1))').value)
          .isA<ExprValue>();
      for (final bad in const [
        "fit('BogusDistribution', [1, 2, 3])",
        "fit('BinomialDistribution', [1.5, 2.0])",
        'pdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [1, 2, 3])',
        'pdf(MultivariateStudentDistribution([0, 0], [[1, 0], [0, 1]], 4), [1, 2, 3])',
        'pdf(DirichletDistribution([1, 2]), [0.2, 0.3, 0.5])',
        'pdf(GammaDistribution(wSym, 1), x)',
        'logPdf(GammaDistribution(wSym, 1), x)',
        'pdf(PoissonDistribution(2), -1)',
        'logPdf(PoissonDistribution(2), -1)',
        'plot3D(NormalDistribution(0, 1))',
        'plot(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]))',
        'mean(DirichletDistribution([wSym, bSym]))',
        'variance(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]))',
        'skewness(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]))',
        'support(WishartDistribution([[1, 0], [0, 1]], 4))',
        'sample(WishartDistribution([[wSym, 0], [0, 1]], 4))',
        'pdf(NormalDistribution(x, 1), 0)',
        'pdf(MultivariateNormalDistribution([wSym, 0], [[1, 0], [0, 1]]), [0, 0])',
      ]) {
        final v = eval.evaluate(bad).value;
        check(
          v is ErrorValue ||
              v is ExprValue ||
              v is StringValue ||
              v is RangeValue ||
              v is PlotValue ||
              v is VectorValue,
          because: bad,
        ).isTrue;
      }
    });

    test('validates vector dot product lengths, matrix power squareness, and p-norm bounds', () {
      final eval = NablaEvaluator();
      check(eval.evaluate('[1, 2] * [3, 4, 5]').value).isA<ErrorValue>();
      check(eval.evaluate('[1, 2, 3] * [4, 5]').value).isA<ErrorValue>();
      check(eval.evaluate('[1, 2] * [3, 4]').value.toCanonicalText())
          .equals('11');
      check(eval.evaluate('[[1, 2, 3], [4, 5, 6]] ^ 0').value)
          .isA<ErrorValue>();
      check(eval.evaluate('[[1, 2, 3], [4, 5, 6]] ^ 1').value)
          .isA<ErrorValue>();
      check(eval.evaluate('norm([3, -4], p: infinity)').value.toCanonicalText())
          .equals('4');
      check(eval.evaluate('norm([-7], p: infinity)').value.toCanonicalText())
          .equals('7');
      check(eval.evaluate('norm([], p: infinity)').value.toCanonicalText())
          .equals('0');
      check(eval.evaluate('norm([3, -4], p: 0)').value).isA<ErrorValue>();
      check(eval.evaluate('norm([3, -4], p: -2)').value).isA<ErrorValue>();
      check(eval.evaluate('norm([3, -4], p: -infinity)').value)
          .isA<ErrorValue>();
    });

    test('preserves discrete distribution in stem plot canonical text', () {
      final eval = NablaEvaluator();
      final res = eval.evaluate('plot(BinomialDistribution(4, 0.5))').value;
      check(res).isA<PlotValue>();
      check((res as PlotValue).is3d).isFalse;
      check(res.toCanonicalText()).contains('BinomialDistribution(4, 0.5)');
    });

    test('tests primality across small, composite, Carmichael, and arbitrary-precision integers', () {
      final eval = NablaEvaluator();
      for (final expr in [
        '2',
        '3',
        '5',
        '97',
        '8191',
        '2147483647',
        '9007199254740881',
        '2^64 - 59',
        '10^20 + 39',
        '2^89 - 1',
      ]) {
        check(
          eval.evaluate('isPrime($expr)').value,
          because: expr,
        ).equals(const BoolValue(true));
      }
      for (final expr in [
        '-7',
        '-2',
        '0',
        '1',
        '4',
        '91',
        '561',
        '9007199254740991',
        '2^64 - 1',
        '-(2^64 - 59)',
        'factorial(20) + 1',
      ]) {
        check(
          eval.evaluate('isPrime($expr)').value,
          because: expr,
        ).equals(const BoolValue(false));
      }
      check(eval.evaluate('isPrime(3.5)').value).isA<ErrorValue>();
      check(eval.evaluate('isPrime(3/2)').value).isA<ErrorValue>();
      check(eval.evaluate('isPrime(x)').value).isA<ErrorValue>();
      check(eval.evaluate('identity(2^61)').value).isA<ErrorValue>();
    });

    test('excludes intra-cell assigned symbols and functions from referencedSymbols', () {
      final eval = NablaEvaluator();
      final distRes = eval.evaluate(
        'd := NormalDistribution(0, 1); integrate(pdf(d, x), x, -infinity..infinity)',
      );
      check(distRes.value).equals(ExprValue(IntegerNumber.one));
      check(distRes.assignedSymbols).contains('d');
      check(distRes.referencedSymbols.contains('d')).isFalse;

      final fnRes = eval.evaluate('f(t) := t^2; f(3)');
      check(fnRes.definedFunctions).contains('f');
      check(fnRes.referencedSymbols.contains('f')).isFalse;

      final readBeforeWrite = eval.evaluate('y := a; a := 5');
      check(readBeforeWrite.referencedSymbols).contains('a');

      final selfUpdate = eval.evaluate('a := a + 1');
      check(selfUpdate.referencedSymbols).contains('a');
    });
  });
}
