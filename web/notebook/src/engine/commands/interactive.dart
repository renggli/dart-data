import 'package:data/symbolic.dart';

import '../../../../shared/graph/model/axis.dart';
import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

final List<Command> interactiveCommands = [
  Command(
    name: 'slider',
    category: CommandCategory.interactive,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('range', type: ParamType.range)],
      named: [
        ParamSpec.named('default', type: ParamType.number),
        ParamSpec.named('step', type: ParamType.number),
        ParamSpec.named('label', type: ParamType.string),
      ],
    ),
    doc: 'Creates an interactive numeric slider over `min..max` whose value updates dependent cells and plots live.',
    examples: [
      "a := slider(-1..1, default: 0, label: 'value a')",
      "n := slider(1..10, default: 3, step: 1, label: 'order')",
    ],
    run: (args, _) {
      final range = args.numericRange('range');
      final minVal = range.start;
      final maxVal = range.end;
      if (!minVal.isFinite || !maxVal.isFinite || minVal >= maxVal) {
        throw const ArgumentBindingException(
          'slider requires a finite ascending range min..max with min < max',
        );
      }
      final rawDefault = args.doubleOrNull('default');
      final defaultVal = (rawDefault ?? 0.5 * (minVal + maxVal)).clamp(
        minVal,
        maxVal,
      );
      final rawStep = args.doubleOrNull('step');
      final step = rawStep != null && rawStep.isFinite && rawStep > 0
          ? rawStep
          : computeNiceStep(maxVal - minVal, 200);
      return SliderValue(
        key: '',
        min: minVal,
        max: maxVal,
        step: step,
        defaultValue: defaultVal,
        value: defaultVal,
        label: args.stringOrNull('label'),
      );
    },
  ),
  Command(
    name: 'input',
    category: CommandCategory.interactive,
    signature: const FunctionSignature(
      positional: [ParamSpec.optional('default', type: ParamType.any)],
      named: [
        ParamSpec.named('label', type: ParamType.string),
        ParamSpec.named(
          'simplify',
          type: ParamType.boolean,
          defaultValue: true,
        ),
      ],
    ),
    preserveForm: true,
    doc: 'Creates an interactive formula input box whose parsed expression or numeric value updates dependent cells live.',
    examples: [
      "b := input(pi, label: 'value: b')",
      "f := input(sin(x), label: 'formula')",
      "f := input((x - 1) * (x + 1), label: 'raw', simplify: false)",
    ],
    run: (args, ctx) {
      final rawDefault = args.raw('default');
      final shouldSimplify = args.boolVal('simplify', fallback: true);
      final CalcValue defaultEval;
      if (rawDefault == null) {
        defaultEval = ExprValue(IntegerNumber.zero);
      } else if (rawDefault is CalcValue) {
        defaultEval = switch (rawDefault) {
          ControlValue(:final unwrapped) => unwrapped,
          ControlGroupValue() => ExprValue(IntegerNumber.zero),
          _ => rawDefault,
        };
      } else {
        defaultEval = ExprValue(IntegerNumber.zero);
      }
      final evaluated =
          (shouldSimplify &&
              ctx.env.settings.autoSimplify &&
              defaultEval is ExprValue &&
              defaultEval.expr is! Relational)
          ? ExprValue(defaultEval.expr.simplify(assumptions: ctx.assumptions))
          : defaultEval;
      final defaultSrc = defaultEval.toCanonicalText();
      return InputValue(
        key: '',
        defaultSource: defaultSrc,
        source: defaultSrc,
        evaluated: evaluated,
        simplify: shouldSimplify,
        label: args.stringOrNull('label'),
      );
    },
  ),
  Command(
    name: 'toggle',
    category: CommandCategory.interactive,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional(
          'default',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
      named: [ParamSpec.named('label', type: ParamType.string)],
    ),
    doc: 'Creates an interactive boolean toggle switch whose value updates dependent cells live.',
    examples: ["show := toggle(true, label: 'show grid')"],
    run: (args, _) {
      final def = args.boolVal('default', fallback: false);
      return ToggleValue(
        key: '',
        defaultValue: def,
        value: def,
        label: args.stringOrNull('label'),
      );
    },
  ),
  Command(
    name: 'select',
    category: CommandCategory.interactive,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('options', type: ParamType.any)],
      named: [
        ParamSpec.named('default', type: ParamType.any),
        ParamSpec.named('label', type: ParamType.string),
      ],
    ),
    doc: 'Creates an interactive dropdown selector over a vector or list of options.',
    examples: [
      "fn := select([sin(x), cos(x), exp(-x^2)], label: 'function')",
      "method := select(['rk4', 'bdf2', 'radau5'], default: 2, label: 'solver')",
    ],
    run: (args, _) {
      final rawOpts = args.raw('options');
      final List<CalcValue> opts;
      if (rawOpts is VectorValue) {
        opts = [
          for (var i = 0; i < rawOpts.vector.length; i++)
            ExprValue(rawOpts.vector.getUnchecked(i)),
        ];
      } else if (rawOpts is ListValue) {
        opts = [
          for (final el in rawOpts.elements)
            if (el case ControlValue(:final unwrapped)) unwrapped else el,
        ];
      } else {
        throw const ArgumentBindingException(
          'select() expects a non-empty vector or list of options',
        );
      }
      if (opts.isEmpty) {
        throw const ArgumentBindingException(
          'select() requires at least one option',
        );
      }

      var defaultIndex = 0;
      final rawDef = args.raw('default');
      if (rawDef is ExprValue) {
        if (rawDef.expr case IntegerNumber(asInt: final idx?)) {
          defaultIndex = idx.clamp(0, opts.length - 1);
        } else {
          final match = opts.indexOf(rawDef);
          if (match >= 0) defaultIndex = match;
        }
      } else if (rawDef is CalcValue) {
        final match = opts.indexOf(rawDef);
        if (match >= 0) defaultIndex = match;
      }

      return SelectValue(
        key: '',
        options: opts,
        defaultIndex: defaultIndex,
        selectedIndex: defaultIndex,
        label: args.stringOrNull('label'),
      );
    },
  ),
];
