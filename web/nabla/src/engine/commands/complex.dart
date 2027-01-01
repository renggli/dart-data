import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Complex number decomposition and polar/rectangular conversion commands.
final List<Command> complexCommands = [
  Command(
    name: 're',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Extracts the real part of a complex expression.',
    examples: ['re(3 + 4*i)', 're(exp(i*x))'],
    run: (args, ctx) =>
        ExprValue(Fn.re(args.expr('z')).simplify(assumptions: ctx.assumptions)),
  ),
  Command(
    name: 'im',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Extracts the imaginary part of a complex expression.',
    examples: ['im(3 + 4*i)'],
    run: (args, ctx) =>
        ExprValue(Fn.im(args.expr('z')).simplify(assumptions: ctx.assumptions)),
  ),
  Command(
    name: 'conj',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Computes the complex conjugate.',
    examples: ['conj(3 + 4*i)'],
    run: (args, ctx) => ExprValue(
      Fn.conj(args.expr('z')).simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'arg',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Computes the principal argument (phase angle) in (-pi, pi].',
    examples: ['arg(1 + i)'],
    run: (args, ctx) => ExprValue(
      Fn.arg(args.expr('z')).simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'abs',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Computes the absolute value or complex modulus.',
    examples: ['abs(3 + 4*i)'],
    run: (args, ctx) => ExprValue(
      Fn.abs(args.expr('z')).simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'polarCoordinates',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc:
        'Converts a complex expression into polar coordinates [radius, angle].',
    examples: ['polarCoordinates(1 + i)'],
    run: (args, ctx) {
      final z = args.expr('z');
      final r = Fn.abs(z).simplify(assumptions: ctx.assumptions);
      final theta = Fn.arg(z).simplify(assumptions: ctx.assumptions);
      return ListValue([ExprValue(r), ExprValue(theta)]);
    },
  ),
  Command(
    name: 'fromPolar',
    category: CommandCategory.complex,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('radius'),
        ParamSpec.positional('angle'),
      ],
    ),
    doc: 'Converts polar coordinates (radius, angle) to rectangular form a + b*i.',
    examples: ['fromPolar(sqrt(2), pi/4)'],
    run: (args, ctx) {
      final r = args.expr('radius');
      final theta = args.expr('angle');
      final expr = r * (Fn.cos(theta) + ComplexNumber.i * Fn.sin(theta));
      return ExprValue(expr.simplify(assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'toRectangular',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Rewrites a complex expression into rectangular form a + b*i.',
    examples: ['toRectangular(exp(i*pi/4))', 'toRectangular((1 + i)^3)'],
    preserveForm: true,
    run: (args, ctx) =>
        ExprValue(args.expr('z').toRectangular(assumptions: ctx.assumptions)),
  ),
  Command(
    name: 'toPolar',
    category: CommandCategory.complex,
    signature: _complexZSignature,
    doc: 'Rewrites a complex expression into polar exponential form r * exp(i * theta).',
    examples: ['toPolar(1 + i)', 'toPolar(3 + 4*i)'],
    preserveForm: true,
    run: (args, ctx) =>
        ExprValue(args.expr('z').toPolar(assumptions: ctx.assumptions)),
  ),
];

const _complexZSignature = FunctionSignature(
  positional: [ParamSpec.positional('z')],
);
