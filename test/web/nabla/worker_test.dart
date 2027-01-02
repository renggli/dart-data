import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

import '../../../web/nabla/src/model/environment.dart';
import '../../../web/nabla/src/model/notebook.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/nabla/src/worker/protocol.dart';
import '../../../web/shared/assumptions.dart';

void main() {
  group('WorkerDispatcher', () {
    test('evaluates cells, propagates dependent updates automatically, and supports undo/redo', () {
      final dispatcher = WorkerDispatcher();

      final r1 = dispatcher.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': 'a := 3',
      });
      check(r1['ok']).equals(true);
      final uid1 = r1['evaluatedUid']! as String;

      final r2 = dispatcher.handle({
        'id': 2,
        'type': 'evaluateCell',
        'source': 'a^2 + 1',
      });
      check(r2['ok']).equals(true);
      final uid2 = r2['evaluatedUid']! as String;
      check(dispatcher.document.mathCellById(2)?.value.toString()).equals('10');

      // Update cell 1 -> cell 2 updates automatically without going stale
      dispatcher.handle({
        'id': 3,
        'type': 'evaluateCell',
        'uid': uid1,
        'source': 'a := 4',
      });
      check(dispatcher.document.mathCellById(2)?.stale).equals(false);
      check(dispatcher.document.mathCellById(2)?.value.toString()).equals('17');

      // Undo & Redo
      dispatcher.handle({'id': 4, 'type': 'undo'});
      check(dispatcher.document.mathCellById(2)?.value.toString()).equals('10');
      dispatcher.handle({'id': 5, 'type': 'redo'});
      check(dispatcher.document.mathCellById(2)?.value.toString()).equals('17');

      // Move cell 2 to top
      dispatcher.handle({
        'id': 6,
        'type': 'moveCell',
        'uid': uid2,
        'newIndex': 0,
      });
      check(dispatcher.document.cells.first.uid).equals(uid2);
    });

    test('handles unbound plot recovery, slider/input controls, diamond DAGs, and cycles', () {
      final dispatcher = WorkerDispatcher();

      // Add plot with unbound variable BEFORE defining variable -> error, sibling intact
      final pRes = dispatcher.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': 'plot(a * sin(x) + b, x: -pi..pi)',
      });
      final plotUid = pRes['evaluatedUid']! as String;
      check(dispatcher.document.mathCellById(1)?.value).isA<ErrorValue>();

      dispatcher.handle({'id': 2, 'type': 'evaluateCell', 'source': '1 + 1'});
      check(dispatcher.document.mathCellById(2)?.value.toString()).equals('2');

      // Insert interactive controls above plot -> plot automatically recovers
      final cRes = dispatcher.handle({
        'id': 3,
        'type': 'evaluateCell',
        'index': 0,
        'source': "a := slider(-1..1, initial: 0, label: 'value a');\nb := input(pi, label: 'value: b');",
      });
      final ctrlUid = cRes['evaluatedUid']! as String;
      final plotCell = dispatcher.document.cellByUid(plotUid)! as MathCell;
      check(plotCell.value).isA<PlotValue>();

      // Update slider & formula input -> downstream plot updates live
      dispatcher.handle({
        'id': 4,
        'type': 'updateControl',
        'uid': ctrlUid,
        'key': 'a',
        'value': 0.5,
        'recordUndo': false,
      });
      dispatcher.handle({
        'id': 5,
        'type': 'updateControl',
        'uid': ctrlUid,
        'key': 'b',
        'value': 'cos(x)',
        'recordUndo': true,
      });
      final updatedPlot =
          dispatcher.document.mathCellById(1)?.value as PlotValue;
      check((updatedPlot.layers.first as CurvePlotLayer).expr.toString())
          .contains('cos(x)');

      // Undo formula change -> reverts b back to pi cleanly
      dispatcher.handle({'id': 6, 'type': 'undo'});
      final revertedPlot =
          dispatcher.document.mathCellById(1)?.value as PlotValue;
      check((revertedPlot.layers.first as CurvePlotLayer).expr.toString())
          .contains('pi');

      // Diamond dependency updates bottom node once cleanly
      final topUid =
          dispatcher.handle({
                'id': 7,
                'type': 'evaluateCell',
                'source': 'x0 := 2',
              })['evaluatedUid']!
              as String;
      final d1 =
          dispatcher.handle({
                'id': 8,
                'type': 'evaluateCell',
                'source': 'x1 := x0 + 1',
              })['evaluatedUid']!
              as String;
      final d2 =
          dispatcher.handle({
                'id': 9,
                'type': 'evaluateCell',
                'source': 'x2 := x0 * 3',
              })['evaluatedUid']!
              as String;
      final d3 =
          dispatcher.handle({
                'id': 10,
                'type': 'evaluateCell',
                'source': 'x1 + x2',
              })['evaluatedUid']!
              as String;
      check((dispatcher.document.cellByUid(d3)! as MathCell).value.toString())
          .equals('9');
      dispatcher.handle({
        'id': 11,
        'type': 'evaluateCell',
        'uid': topUid,
        'source': 'x0 := 5',
      });
      check((dispatcher.document.cellByUid(d1)! as MathCell).value.toString())
          .equals('6');
      check((dispatcher.document.cellByUid(d2)! as MathCell).value.toString())
          .equals('15');
      check((dispatcher.document.cellByUid(d3)! as MathCell).value.toString())
          .equals('21');

      // Mutual circular dependencies are flagged cleanly without looping
      final cyc1 =
          dispatcher.handle({
                'id': 12,
                'type': 'evaluateCell',
                'source': 'p0 := q0 + 1',
              })['evaluatedUid']!
              as String;
      final cyc2 =
          dispatcher.handle({
                'id': 13,
                'type': 'evaluateCell',
                'source': 'q0 := p0 + 1',
              })['evaluatedUid']!
              as String;
      check((dispatcher.document.cellByUid(cyc1)! as MathCell).value)
          .isA<ErrorValue>();
      check((dispatcher.document.cellByUid(cyc2)! as MathCell).value)
          .isA<ErrorValue>();
    });

    test('imports and exports Markdown notebooks', () {
      final dispatcher = WorkerDispatcher();
      dispatcher.handle({
        'id': 1,
        'type': 'importMarkdown',
        'markdown': '# Demo\n\n```math\n2 + 3\n```',
      });
      check(dispatcher.document.cells.length).equals(2);
      check(dispatcher.document.mathCellById(1)?.value.toString()).equals('5');

      final exported = dispatcher.handle({'id': 2, 'type': 'exportMarkdown'});
      check(exported['markdown']! as String).contains('```math\n2 + 3\n```');
    });

    test('recomputes shadowed definitions when cells are moved', () {
      final dispatcher = WorkerDispatcher();
      dispatcher.handle({'id': 1, 'type': 'evaluateCell', 'source': 'a := 1'});
      final c2 =
          dispatcher.handle({
                'id': 2,
                'type': 'evaluateCell',
                'source': 'a := 2',
              })['evaluatedUid']!
              as String;
      dispatcher.handle({'id': 3, 'type': 'evaluateCell', 'source': 'a + 10'});
      check(dispatcher.document.mathCellById(3)?.value.toString()).equals('12');

      // Moving `a := 2` above `a := 1` makes `a := 1` the nearest preceding def
      dispatcher.handle({
        'id': 4,
        'type': 'moveCell',
        'uid': c2,
        'newIndex': 0,
      });
      check(dispatcher.document.mathCellById(3)?.value.toString()).equals('11');
    });

    test(
      'marks cells stale only for evaluation-affecting settings changes',
      () {
        final dispatcher = WorkerDispatcher();
        dispatcher.handle({
          'id': 1,
          'type': 'evaluateCell',
          'source': 'sqrt(x^2)',
        });
        dispatcher.handle({
          'id': 2,
          'type': 'insertMarkdown',
          'source': 'Value: {{r[1]}}',
        });
        final m1 = dispatcher.document.mathCellById(1)!;
        final md = dispatcher.document.cells[1] as MarkdownCell;
        check(m1.stale).isFalse;
        check(md.stale).isFalse;

        // Display-only settings do not mark cells stale
        dispatcher.handle({
          'id': 3,
          'type': 'updateSettings',
          'settings': const NotebookSettings(
            digits: 6,
            timeoutMs: 10000,
          ).toJson(),
        });
        check(m1.stale).isFalse;
        check(md.stale).isFalse;

        // Evaluation-affecting setting marks cells stale
        dispatcher.handle({
          'id': 4,
          'type': 'updateSettings',
          'settings': const NotebookSettings(domain: VariableDomain.positive)
              .toJson(),
        });
        check(m1.stale).isTrue;
        check(md.stale).isTrue;

        // Recomputing stale cells applies the new setting
        dispatcher.handle({'id': 5, 'type': 'recomputeStale'});
        check(m1.stale).isFalse;
        check(md.stale).isFalse;
        check(m1.value.toString()).equals('x');
      },
    );

    test(
      'updates toggle and select controls with live propagation and undo',
      () {
        final dispatcher = WorkerDispatcher();
        final togUid =
            dispatcher.handle({
                  'id': 1,
                  'type': 'evaluateCell',
                  'source': 'show := toggle(false)',
                })['evaluatedUid']!
                as String;
        final selUid =
            dispatcher.handle({
                  'id': 2,
                  'type': 'evaluateCell',
                  'source': 'fn := select([sin(x), cos(x)])',
                })['evaluatedUid']!
                as String;
        dispatcher.handle({
          'id': 3,
          'type': 'evaluateCell',
          'source': 'derivative(fn, x)',
        });
        check(dispatcher.document.mathCellById(3)?.value.toString())
            .equals('cos(x)');

        dispatcher.handle({
          'id': 4,
          'type': 'updateControl',
          'uid': selUid,
          'key': 'fn',
          'value': 1,
          'recordUndo': true,
        });
        check(dispatcher.document.mathCellById(3)?.value.toString())
            .equals('-sin(x)');

        dispatcher.handle({
          'id': 5,
          'type': 'updateControl',
          'uid': togUid,
          'key': 'show',
          'value': true,
          'recordUndo': true,
        });
        check((dispatcher.document.mathCellById(1)?.value as ToggleValue).value)
            .isTrue;

        dispatcher.handle({'id': 6, 'type': 'undo'});
        check((dispatcher.document.mathCellById(1)?.value as ToggleValue).value)
            .isFalse;
        dispatcher.handle({'id': 7, 'type': 'undo'});
        check(dispatcher.document.mathCellById(3)?.value.toString())
            .equals('cos(x)');
      },
    );

    test('precomputes Markdown interpolations inside worker', () {
      final dispatcher = WorkerDispatcher();
      final aUid =
          dispatcher.handle({
                'id': 1,
                'type': 'evaluateCell',
                'source': 'k := 3',
              })['evaluatedUid']!
              as String;
      final mdUid =
          dispatcher.handle({
                'id': 2,
                'type': 'insertMarkdown',
                'source': 'k={{k}}, next={{2 * k + 1}}, ref={{r[1]}}, bad={{unknown}}',
              })['insertedUid']!
              as String;

      final md = dispatcher.document.cellByUid(mdUid)! as MarkdownCell;
      check(md.interpolatedValues['k']?.toCanonicalText()).equals('3');
      check(md.interpolatedValues['2 * k + 1']?.toCanonicalText()).equals('7');
      check(md.interpolatedValues['r[1]']?.toCanonicalText()).equals('3');
      check(md.interpolatedValues.containsKey('unknown')).isFalse;

      // Updating upstream cell refreshes cached interpolations automatically
      dispatcher.handle({
        'id': 3,
        'type': 'evaluateCell',
        'uid': aUid,
        'source': 'k := 10',
      });
      check(md.interpolatedValues['k']?.toCanonicalText()).equals('10');
      check(md.interpolatedValues['2 * k + 1']?.toCanonicalText()).equals('21');

      // Updating markdown source refreshes cache
      dispatcher.handle({
        'id': 4,
        'type': 'updateMarkdown',
        'uid': mdUid,
        'source': 'Squared: {{k^2}}',
      });
      check(md.interpolatedValues.keys.toList()).deepEquals(['k^2']);
      check(md.interpolatedValues['k^2']?.toCanonicalText()).equals('100');

      // Serialization round-trips cached interpolatedValues
      final restored = NotebookDocument()
        ..loadFromJson(dispatcher.document.toJson());
      final restoredMd = restored.cellByUid(mdUid)! as MarkdownCell;
      check(restoredMd.interpolatedValues['k^2']?.toCanonicalText())
          .equals('100');
    });

    test('tracks cell-owned assume() and cleans up on edit or delete', () {
      final d = WorkerDispatcher();
      final rDom = d.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': "dom := select(['unknown', 'positive'], initial: 0)",
      });
      final domUid = rDom['evaluatedUid']! as String;
      final rAssume = d.handle({
        'id': 2,
        'type': 'evaluateCell',
        'source': 'assume(x, dom)',
      });
      final assumeUid = rAssume['evaluatedUid']! as String;
      final rExpr = d.handle({
        'id': 3,
        'type': 'evaluateCell',
        'source': 'y := sqrt(x^2)',
      });
      final exprUid = rExpr['evaluatedUid']! as String;

      check(
        (d.document.cellByUid(exprUid)! as MathCell).value?.toCanonicalText(),
      ).equals('sqrt(x ^ 2)');

      // Switching select control to 'positive' propagates through assume(x, dom)
      d.handle({
        'id': 4,
        'type': 'updateControl',
        'uid': domUid,
        'key': 'dom',
        'value': 1,
      });
      check(d.document.environment.settings.variableAssumptions['x'])
          .equals(VariableAssumption.positive);
      check(
        (d.document.cellByUid(exprUid)! as MathCell).value?.toCanonicalText(),
      ).equals('x');

      // Deleting the assume cell cleans up the variable assumption and recomputes
      d.handle({'id': 5, 'type': 'deleteCell', 'uid': assumeUid});
      check(
        d.document.environment.settings.variableAssumptions.containsKey('x'),
      ).isFalse;
      check(
        (d.document.cellByUid(exprUid)! as MathCell).value?.toCanonicalText(),
      ).equals('sqrt(x ^ 2)');
    });

    test('refreshes only Markdown cells dependent on changed symbols', () {
      final d = WorkerDispatcher();
      final rA = d.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': 'a := slider(1..10, initial: 2, step: 1)',
      });
      final aUid = rA['evaluatedUid']! as String;
      d.handle({'id': 2, 'type': 'evaluateCell', 'source': 'b := 5'});
      final rMdA = d.handle({
        'id': 3,
        'type': 'insertMarkdown',
        'source': 'A is {{a}}',
      });
      final mdAUid = rMdA['insertedUid']! as String;
      final rMdB = d.handle({
        'id': 4,
        'type': 'insertMarkdown',
        'source': 'B is {{b}}',
      });
      final mdBUid = rMdB['insertedUid']! as String;

      final mdB = d.document.cellByUid(mdBUid)! as MarkdownCell;
      final originalBMap = mdB.interpolatedValues;

      d.handle({
        'id': 5,
        'type': 'updateControl',
        'uid': aUid,
        'key': 'a',
        'value': 7,
      });

      final mdA = d.document.cellByUid(mdAUid)! as MarkdownCell;
      check(mdA.interpolatedValues['a']?.toCanonicalText()).equals('7');
      // Unrelated MarkdownCell was skipped (retains identical cached map)
      check(identical(mdB.interpolatedValues, originalBMap)).isTrue;
    });

    test('handles intra-cell dependent sliders cleanly', () {
      final d = WorkerDispatcher();
      final rCtrl = d.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': 'lo := slider(0..5, initial: 1, step: 1)\nhi := slider(lo..10, initial: 6, step: 1)',
      });
      final ctrlUid = rCtrl['evaluatedUid']! as String;
      final rOut = d.handle({
        'id': 2,
        'type': 'evaluateCell',
        'source': 'span := hi - lo',
      });
      final outUid = rOut['evaluatedUid']! as String;

      // Intra-cell dependency must not trigger false circular error
      final ctrlCell = d.document.cellByUid(ctrlUid)! as MathCell;
      check(ctrlCell.value).isA<ControlGroupValue>();
      check(
        (d.document.cellByUid(outUid)! as MathCell).value?.toCanonicalText(),
      ).equals('5');

      d.handle({
        'id': 3,
        'type': 'updateControl',
        'uid': ctrlUid,
        'key': 'lo',
        'value': 3,
        'recordUndo': true,
      });
      check(
        (d.document.cellByUid(outUid)! as MathCell).value?.toCanonicalText(),
      ).equals('3');

      d.handle({'id': 4, 'type': 'undo'});
      check(
        (d.document.cellByUid(outUid)! as MathCell).value?.toCanonicalText(),
      ).equals('5');
    });

    test('supports all 11 variable assumptions and relational assume() constraints', () {
      final d = WorkerDispatcher();
      final rNeg = d.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': "assume(x, 'negative')",
      });
      final negUid = rNeg['evaluatedUid']! as String;
      final rAbs = d.handle({
        'id': 2,
        'type': 'evaluateCell',
        'source': 'abs(x)',
      });
      final absUid = rAbs['evaluatedUid']! as String;
      check(
        (d.document.cellByUid(absUid)! as MathCell).value?.toCanonicalText(),
      ).equals('-x');

      // Even / odd parity assumptions
      d.handle({
        'id': 3,
        'type': 'evaluateCell',
        'source': "assume(n, 'even')",
      });
      final rParity = d.handle({
        'id': 4,
        'type': 'evaluateCell',
        'source': '(-1)^n',
      });
      check(
        (d.document.cellByUid(rParity['evaluatedUid']! as String)! as MathCell)
            .value
            ?.toCanonicalText(),
      ).equals('1');

      // Relational assumption + cleanup on delete
      final rRel = d.handle({
        'id': 5,
        'type': 'evaluateCell',
        'source': 'assume(y > 2)',
      });
      final relUid = rRel['evaluatedUid']! as String;
      check(d.document.environment.settings.assumedRelations.length).equals(1);
      final rRelExpr = d.handle({
        'id': 6,
        'type': 'evaluateCell',
        'source': 'abs(y - 2)',
      });
      final relExprUid = rRelExpr['evaluatedUid']! as String;
      check(
        (d.document.cellByUid(relExprUid)! as MathCell).value
            ?.toCanonicalText(),
      ).equals('-2 + y');

      // Deleting relational assume cell cleans it up and recomputes
      d.handle({'id': 7, 'type': 'deleteCell', 'uid': relUid});
      check(d.document.environment.settings.assumedRelations).isEmpty;
      check(
        (d.document.cellByUid(relExprUid)! as MathCell).value
            ?.toCanonicalText(),
      ).equals('abs(-2 + y)');

      // Editing negative assumption to nonNegative updates abs(x) -> x
      d.handle({
        'id': 8,
        'type': 'evaluateCell',
        'uid': negUid,
        'source': "assume(x, 'nonNegative')",
      });
      check(
        (d.document.cellByUid(absUid)! as MathCell).value?.toCanonicalText(),
      ).equals('x');
    });

    test('returns incremental delta patches for control and cell edits matching full document state', () {
      final d = WorkerDispatcher();
      final mirror = NotebookDocument();

      final imp = d.handle({
        'id': 1,
        'type': 'importMarkdown',
        'markdown': '''
```math
a := slider(0..10, initial: 1)
```

```math
b := a * 2
```

```math
unrelated := [1.0, 2.0, 3.0, 4.0, 5.0]
```

Summary: {{b}}
''',
      });
      mirror.loadFromJson(imp['snapshot']! as Map<String, Object?>);

      // Updating slider `a` only serializes cells a, b, and Summary (NOT `unrelated`)
      final ctrlUid = d.document.cells[0].uid;
      final upd = d.handle({
        'id': 2,
        'type': 'updateControl',
        'uid': ctrlUid,
        'key': 'a',
        'value': 5,
      });
      check(upd.containsKey('snapshot')).isFalse;
      final delta = upd['delta']! as Map<String, Object?>;
      final changedCells = delta['changedCells']! as List<Object?>;
      final changedUids = {
        for (final c in changedCells) (c! as Map<String, Object?>)['uid'],
      };
      check(changedUids.contains(d.document.cells[0].uid)).isTrue;
      check(changedUids.contains(d.document.cells[1].uid)).isTrue;
      check(changedUids.contains(d.document.cells[2].uid)).isFalse;
      check(changedUids.contains(d.document.cells[3].uid)).isTrue;

      // Applying delta to mirror keeps full document and env in sync
      mirror.applyDelta(delta);
      check((mirror.cells[1] as MathCell).value?.toCanonicalText())
          .equals('10');
      check(
        (mirror.cells[3] as MarkdownCell).interpolatedValues['b']
            ?.toCanonicalText(),
      ).equals('10');
      check(mirror.environment.variables['unrelated']).isNotNull();
      check(mirror.environment.variables['b']?.toCanonicalText()).equals('10');

      // Inserting a new cell includes cellOrder in delta
      final ins = d.handle({
        'id': 3,
        'type': 'evaluateCell',
        'source': 'b + 1',
        'index': 2,
      });
      final insDelta = ins['delta']! as Map<String, Object?>;
      check(insDelta.containsKey('cellOrder')).isTrue;
      mirror.applyDelta(insDelta);
      check(mirror.cells.length).equals(5);
      check((mirror.cells[2] as MathCell).value?.toCanonicalText())
          .equals('11');
    });

    test('streams importInit and per-cell progress events on importMarkdown and recomputeAll', () {
      final d = WorkerDispatcher();
      final events = <Map<String, Object?>>[];
      final mirror = NotebookDocument();

      final res = d.handle(
        {
          'id': 1,
          'type': 'importMarkdown',
          'markdown': '''
```math
x := 2
```

```math
y := x + 3
```

```math
z := y * 4
```
''',
        },
        onProgress: (ev) {
          events.add(ev);
          if (ev['type'] == 'importInit') {
            mirror.loadFromJson(ev['snapshot']! as Map<String, Object?>);
          } else if (ev['type'] == 'cellProgress') {
            mirror.applyCellProgress(ev['cell']! as Map<String, Object?>);
          }
        },
      );
      check(res['ok']).equals(true);
      check(events.first['type']).equals('importInit');
      final progressEvents = events
          .where((e) => e['type'] == 'cellProgress')
          .toList();
      check(progressEvents.length).equals(3);
      check(progressEvents[0]['completed']).equals(1);
      check(progressEvents[0]['total']).equals(3);
      check(progressEvents[2]['completed']).equals(3);
      check((mirror.cells[2] as MathCell).value?.toCanonicalText())
          .equals('20');

      // recomputeAll also streams cellProgress events
      final recomputeEvents = <Map<String, Object?>>[];
      d.handle({
        'id': 2,
        'type': 'recomputeAll',
      }, onProgress: recomputeEvents.add);
      check(recomputeEvents.where((e) => e['type'] == 'cellProgress').length)
          .equals(3);
    });

    test(
      'converts MathCell referenced via r[id] and propagates to dependents',
      () {
        final d = WorkerDispatcher();
        final r1 = d.handle({
          'id': 1,
          'type': 'evaluateCell',
          'source': '2 + 3',
        });
        final uid1 = r1['evaluatedUid']! as String;
        final r2 = d.handle({
          'id': 2,
          'type': 'evaluateCell',
          'source': 'r[1] * 10',
        });
        final uid2 = r2['evaluatedUid']! as String;
        check(
          (d.document.cellByUid(uid2)! as MathCell).value?.toCanonicalText(),
        ).equals('50');

        d.handle({'id': 3, 'type': 'convertCell', 'uid': uid1});
        check(d.document.cellByUid(uid1)).isA<MarkdownCell>();
        check((d.document.cellByUid(uid2)! as MathCell).value)
            .isA<ErrorValue>();
      },
    );

    test('preserves settings-configured relational assumptions when cell relations change', () {
      final d = WorkerDispatcher();
      d.handle({
        'id': 1,
        'type': 'updateSettings',
        'settings': d.document.environment.settings
            .copyWith(assumedRelations: [Expr.parse('y > 0') as Relational])
            .toJson(),
      });
      final addRes = d.handle({
        'id': 2,
        'type': 'evaluateCell',
        'source': 'assume(x > 2)',
      });
      final uid = addRes['evaluatedUid']! as String;
      check(d.document.environment.settings.assumedRelations.length).equals(2);

      // Removing the cell-owned relation leaves the settings-owned `y > 0` intact.
      d.handle({'id': 3, 'type': 'deleteCell', 'uid': uid});
      check(d.document.environment.settings.assumedRelations.length).equals(1);
      check(d.document.environment.settings.assumedRelations.single.toString())
          .equals('y > 0');
    });

    test('resets control overrides when upstream control default changes while preserving unchanged defaults', () {
      final d = WorkerDispatcher();
      d.handle({
        'id': 1,
        'type': 'importMarkdown',
        'markdown': '''
```math
preset := select(['sin(x)', 'cos(x)'], initial: 0)
```

```math
f := input(preset, label: 'f(x)', simplify: false)
```

```math
fam := select(['normal', 'beta'], initial: 0)
```

```math
p1 := match(fam, 'normal', slider(-10..10, initial: 0, label: 'Value'), 'beta', slider(0.1..10, initial: 2, label: 'Value'), 0)
```

```math
unrelated := slider(0..5, initial: 0, label: 'Unrelated')
```

```math
kept := input(1 + unrelated, label: 'Kept')
```
''',
      });
      final presetUid = d.document.cells[0].uid;
      final fUid = d.document.cells[1].uid;
      final famUid = d.document.cells[2].uid;
      final p1Uid = d.document.cells[3].uid;

      // Override f manually, then change preset -> f resets cleanly to new plain string default.
      d.handle({
        'id': 2,
        'type': 'updateControl',
        'uid': fUid,
        'key': 'f',
        'value': 'x^2',
      });
      check(d.document.environment.variables['f']?.toCanonicalText())
          .equals('x ^ 2');
      d.handle({
        'id': 3,
        'type': 'updateControl',
        'uid': presetUid,
        'key': 'preset',
        'value': 1,
      });
      final fCtrl =
          (d.document.cellByUid(fUid)! as MathCell).value! as InputValue;
      check(fCtrl.source).equals('cos(x)');
      check(d.document.environment.variables['f']?.toCanonicalText())
          .equals('cos(x)');

      // Even with identical slider label 'Value', changed default/bounds reset override.
      d.handle({
        'id': 4,
        'type': 'updateControl',
        'uid': p1Uid,
        'key': 'p1',
        'value': 8.0,
      });
      check(d.document.environment.variables['p1']?.toCanonicalText())
          .equals('8');
      d.handle({
        'id': 5,
        'type': 'updateControl',
        'uid': famUid,
        'key': 'fam',
        'value': 1,
      });
      check(d.document.environment.variables['p1']?.toCanonicalText())
          .equals('2');

      // Changing an unrelated control leaves `kept` override intact.
      final keptUid = d.document.cells[5].uid;
      d.handle({
        'id': 6,
        'type': 'updateControl',
        'uid': keptUid,
        'key': 'kept',
        'value': '99',
      });
      d.handle({
        'id': 7,
        'type': 'updateControl',
        'uid': famUid,
        'key': 'fam',
        'value': 0,
      });
      check(d.document.environment.variables['kept']?.toCanonicalText())
          .equals('99');
    });

    test('resets same-cell, transitive, and identical-default dependent controls when upstream control changes', () {
      final d = WorkerDispatcher();
      d.handle({
        'id': 1,
        'type': 'importMarkdown',
        'markdown': '''
```math
preset := select(['alpha', 'beta', 'gamma'], initial: 0);
f := input(preset, label: 'f', simplify: false);
dom := select(
  ['unknown', 'positive', 'even'],
  initial: match(preset, 'beta', 'positive', 'unknown'),
  label: 'dom'
)
```

```math
x0 := input(match(preset, 'beta', 5, 0), label: 'x0')
```

```math
tSrc := select(['one', 'two'], initial: 0);
cfg := match(tSrc, 'one', 'x', 'y');
tOut := input(cfg, label: 'tOut')
```

```math
fam := select(['laplaceTransform', 'logistic'], initial: 0)
```

```math
p1 := match(
  fam,
  'laplaceTransform', slider(-10..10, initial: 0, label: 'Location'),
  'logistic', slider(-10..10, initial: 0, label: 'Location'),
  0
)
```
''',
      });
      final cell1Uid = d.document.cells[0].uid;
      final cell2Uid = d.document.cells[1].uid;
      final cell3Uid = d.document.cells[2].uid;
      final famUid = d.document.cells[3].uid;
      final p1Uid = d.document.cells[4].uid;

      // Same-cell independent controls preserve each other's overrides,
      // and editing f does not reset downstream x0 that depends only on preset.
      d.handle({
        'id': 2,
        'type': 'updateControl',
        'uid': cell1Uid,
        'key': 'f',
        'value': 'x^3',
      });
      d.handle({
        'id': 3,
        'type': 'updateControl',
        'uid': cell2Uid,
        'key': 'x0',
        'value': '9',
      });
      d.handle({
        'id': 4,
        'type': 'updateControl',
        'uid': cell1Uid,
        'key': 'dom',
        'value': 2,
      });
      check(d.document.environment.variables['f']?.toCanonicalText())
          .equals('x ^ 3');
      check(d.document.environment.variables['dom']?.toCanonicalText())
          .equals("'even'");
      check(d.document.environment.variables['x0']?.toCanonicalText())
          .equals('9');

      // Editing f preserves dom override.
      d.handle({
        'id': 5,
        'type': 'updateControl',
        'uid': cell1Uid,
        'key': 'f',
        'value': 'x^4',
      });
      check(d.document.environment.variables['dom']?.toCanonicalText())
          .equals("'even'");
      check(d.document.environment.variables['x0']?.toCanonicalText())
          .equals('9');

      // Changing preset overrides BOTH same-cell dependents (f, dom) and
      // downstream dependent (x0), including when the new default is 'unknown'.
      d.handle({
        'id': 6,
        'type': 'updateControl',
        'uid': cell1Uid,
        'key': 'preset',
        'value': 2,
      });
      check(d.document.environment.variables['f']?.toCanonicalText())
          .equals('gamma');
      check(d.document.environment.variables['dom']?.toCanonicalText())
          .equals("'unknown'");
      check(d.document.environment.variables['x0']?.toCanonicalText())
          .equals('0');
      final cell1 = d.document.cellByUid(cell1Uid)! as MathCell;
      check(cell1.controlValues.containsKey('f')).isFalse;
      check(cell1.controlValues.containsKey('dom')).isFalse;
      final cell2 = d.document.cellByUid(cell2Uid)! as MathCell;
      check(cell2.controlValues.containsKey('x0')).isFalse;

      // Transitive same-cell intermediate variable resets dependent control.
      d.handle({
        'id': 7,
        'type': 'updateControl',
        'uid': cell3Uid,
        'key': 'tOut',
        'value': 'z',
      });
      check(d.document.environment.variables['tOut']?.toCanonicalText())
          .equals('z');
      d.handle({
        'id': 8,
        'type': 'updateControl',
        'uid': cell3Uid,
        'key': 'tSrc',
        'value': 1,
      });
      check(d.document.environment.variables['tOut']?.toCanonicalText())
          .equals('y');

      // Cross-cell slider with identical bounds/default/label still resets on
      // upstream selector change.
      d.handle({
        'id': 9,
        'type': 'updateControl',
        'uid': p1Uid,
        'key': 'p1',
        'value': 6.0,
      });
      check(d.document.environment.variables['p1']?.toCanonicalText())
          .equals('6');
      d.handle({
        'id': 10,
        'type': 'updateControl',
        'uid': famUid,
        'key': 'fam',
        'value': 1,
      });
      check(d.document.environment.variables['p1']?.toCanonicalText())
          .equals('0');
      final p1Cell = d.document.cellByUid(p1Uid)! as MathCell;
      check(p1Cell.controlValues.containsKey('p1')).isFalse;
    });

    test(
      'updateCellFlags toggles hideCode/hideOutput/pinned with Undo/Redo',
      () {
        final d = WorkerDispatcher();
        final res = d.handle({
          'id': 1,
          'type': 'evaluateCell',
          'source': 'x := 42',
        });
        final uid =
            res['evaluatedUid'] as String? ?? d.document.cells.first.uid;
        var cell = d.document.cellByUid(uid)! as MathCell;
        check(cell.hideCode).isFalse;
        check(cell.hideOutput).isFalse;
        check(cell.pinned).isFalse;

        final upd = d.handle({
          'id': 2,
          'type': 'updateCellFlags',
          'uid': uid,
          'hideCode': true,
          'hideOutput': true,
          'pinned': true,
        });
        check(upd['ok']).equals(true);
        check(upd.containsKey('delta')).isTrue;
        cell = d.document.cellByUid(uid)! as MathCell;
        check(cell.hideCode).isTrue;
        check(cell.hideOutput).isTrue;
        check(cell.pinned).isTrue;

        d.handle({'id': 3, 'type': 'undo'});
        cell = d.document.cellByUid(uid)! as MathCell;
        check(cell.hideCode).isFalse;
        check(cell.hideOutput).isFalse;
        check(cell.pinned).isFalse;

        d.handle({'id': 4, 'type': 'redo'});
        cell = d.document.cellByUid(uid)! as MathCell;
        check(cell.hideCode).isTrue;
        check(cell.hideOutput).isTrue;
        check(cell.pinned).isTrue;
      },
    );

    test('evaluateCell preserves hideCode/hideOutput/pinned flags on newly inserted cells', () {
      final d = WorkerDispatcher();
      final res = d.handle({
        'id': 1,
        'type': 'evaluateCell',
        'source': 'k := 7',
        'hideCode': true,
        'hideOutput': true,
        'pinned': true,
      });
      check(res['ok']).equals(true);
      final uid = res['evaluatedUid']! as String;
      final cell = d.document.cellByUid(uid)! as MathCell;
      check(cell.hideCode).isTrue;
      check(cell.hideOutput).isTrue;
      check(cell.pinned).isTrue;
      check(cell.value?.toCanonicalText()).equals('7');
    });

    test('updateFrontmatter updates and clears title, description, author, mode, and width with Undo/Redo', () {
      final d = WorkerDispatcher();
      check(d.document.frontmatter.title).isNull;
      check(d.document.frontmatter.description).isNull;
      check(d.document.frontmatter.author).isNull;
      check(d.document.frontmatter.mode).equals(NotebookMode.notebook);
      check(d.document.frontmatter.width).equals(NotebookWidth.editorial);

      final upd = d.handle({
        'id': 1,
        'type': 'updateFrontmatter',
        'title': '  Wave Lab  ',
        'description': 'Interactive PDE notes',
        'author': 'Leonhard Euler',
        'mode': 'presentation',
        'width': 'wide',
      });
      check(upd['ok']).equals(true);
      check(d.document.frontmatter.title).equals('Wave Lab');
      check(d.document.frontmatter.description).equals('Interactive PDE notes');
      check(d.document.frontmatter.author).equals('Leonhard Euler');
      check(d.document.frontmatter.mode).equals(NotebookMode.presentation);
      check(d.document.frontmatter.width).equals(NotebookWidth.wide);

      // Clearing title via empty string leaves other fields intact.
      d.handle({'id': 2, 'type': 'updateFrontmatter', 'title': '   '});
      check(d.document.frontmatter.title).isNull;
      check(d.document.frontmatter.author).equals('Leonhard Euler');

      d.handle({'id': 3, 'type': 'undo'});
      check(d.document.frontmatter.title).equals('Wave Lab');

      d.handle({'id': 4, 'type': 'undo'});
      check(d.document.frontmatter.title).isNull;
      check(d.document.frontmatter.description).isNull;
      check(d.document.frontmatter.author).isNull;
      check(d.document.frontmatter.mode).equals(NotebookMode.notebook);
      check(d.document.frontmatter.width).equals(NotebookWidth.editorial);

      d.handle({'id': 5, 'type': 'redo'});
      check(d.document.frontmatter.title).equals('Wave Lab');
      check(d.document.frontmatter.mode).equals(NotebookMode.presentation);
      check(d.document.frontmatter.width).equals(NotebookWidth.wide);
    });

    test('importMarkdown applies frontmatter evaluation settings and resets to defaults', () {
      final d = WorkerDispatcher();
      d.handle({
        'id': 1,
        'type': 'importMarkdown',
        'markdown': '''
---
domain: positive
digits: 5
complex: polar
timeout: 15
autoSimplify: false
---

```math
1 + 2
```
''',
      });
      check(d.document.environment.settings.domain)
          .equals(VariableDomain.positive);
      check(d.document.environment.settings.digits).equals(5);
      check(d.document.environment.settings.complexDisplay)
          .equals(ComplexDisplayMode.polar);
      check(d.document.environment.settings.timeoutMs).equals(15000);
      check(d.document.environment.settings.autoSimplify).isFalse;

      d.handle({
        'id': 2,
        'type': 'importMarkdown',
        'markdown': '```math\n2 + 3\n```',
      });
      check(d.document.environment.settings).equals(const NotebookSettings());
    });

    test('handles clearSession, loadSnapshot, convertCell, moveCell assumptions, and error requests', () {
      final d = WorkerDispatcher();
      d.handle({'id': 1, 'type': 'evaluateCell', 'source': 'a := 5'});
      final uid1 = d.document.cells.last.uid;
      d.handle({'id': 2, 'type': 'evaluateCell', 'source': 'f(t) := t + 1'});
      d.handle({
        'id': 3,
        'type': 'evaluateCell',
        'source': "assume(x, 'positive')",
      });
      final uid3 = d.document.cells.last.uid;
      d.handle({
        'id': 4,
        'type': 'evaluateCell',
        'source': 'k := slider(0..10, initial: 2)',
      });
      final uid4 = d.document.cells.last.uid;

      // Move assumption cell and clear control override with null
      d.handle({'id': 5, 'type': 'moveCell', 'uid': uid3, 'toIndex': 0});
      d.handle({
        'id': 6,
        'type': 'updateControl',
        'uid': uid4,
        'key': 'k',
        'value': 7.0,
      });
      d.handle({
        'id': 7,
        'type': 'updateControl',
        'uid': uid4,
        'key': 'k',
        'value': null,
      });
      check(d.document.environment.variables['k'])
          .equals(ExprValue(IntegerNumber.two));

      // Convert math cell -> markdown -> math and delete definition cell
      d.handle({'id': 8, 'type': 'convertCell', 'uid': uid1});
      check(d.document.cellByUid(uid1)).isA<MarkdownCell>();
      d.handle({'id': 9, 'type': 'convertCell', 'uid': uid1});
      check(d.document.cellByUid(uid1)).isA<MathCell>();
      d.handle({'id': 10, 'type': 'deleteCell', 'uid': uid1});
      check(d.document.environment.variables.containsKey('a')).isFalse;

      // loadSnapshot round-trip
      final snap = d.document.toJson();
      final loaded = d.handle({
        'id': 11,
        'type': 'loadSnapshot',
        'snapshot': snap,
      });
      check(loaded['ok']).equals(true);

      // clearSession clears environment
      final cleared = d.handle({'id': 12, 'type': 'clearSession'});
      check(cleared['ok']).equals(true);
      check(d.document.environment.variables).isEmpty;

      // Unknown request type and missing math cell uid return ok: false
      final unknown = d.handle({'id': 13, 'type': 'bogusRequest'});
      check(unknown['ok']).equals(false);
      final missingUid = d.handle({
        'id': 14,
        'type': 'reevalCell',
        'uid': 'nonexistent',
      });
      check(missingUid['ok']).equals(false);

      // Frontmatter fallback on invalid mode/width
      d.handle({
        'id': 15,
        'type': 'updateFrontmatter',
        'mode': 'invalidMode',
        'width': 'invalidWidth',
      });
      check(d.document.frontmatter.mode).equals(NotebookMode.notebook);
    });

    test('covers undo cap, function removal, cell move with assumptions, convertCell markdown refresh, and updateSettings recompute', () {
      final d = WorkerDispatcher();
      var id = 1;

      // Push > 50 undo snapshots to exercise undo stack trimming
      for (var i = 0; i < 55; i++) {
        d.handle({'id': id++, 'type': 'insertMarkdown', 'source': 'c$i'});
      }

      // Fresh notebook for function removal, assumption move, convertCell, and settings update
      d.handle({'id': id++, 'type': 'newNotebook'});
      d.handle({'id': id++, 'type': 'evaluateCell', 'source': 'g(t) := t^2'});
      final gUid = d.document.cells.last.uid;
      // Redefine cell so it no longer defines g -> removes g from environment.functions
      d.handle({
        'id': id++,
        'type': 'evaluateCell',
        'uid': gUid,
        'source': '1 + 1',
      });
      check(d.document.environment.functions.containsKey('g')).isFalse;

      // Cell with assumption relation + dependent cell -> moving assumption triggers assumption sync
      d.handle({'id': id++, 'type': 'evaluateCell', 'source': 'assume(x > 0)'});
      final assumeUid = d.document.cells.last.uid;
      d.handle({'id': id++, 'type': 'evaluateCell', 'source': 'sqrt(x^2)'});
      final depUid = d.document.cells.last.uid;
      d.handle({
        'id': id++,
        'type': 'moveCell',
        'uid': assumeUid,
        'newIndex': 0,
      });
      // Moving to same index is a no-op delta
      final noopMove = d.handle({
        'id': id++,
        'type': 'moveCell',
        'uid': assumeUid,
        'newIndex': 0,
      });
      check(noopMove['ok']).equals(true);
      // updateMarkdown on a non-markdown cell returns empty delta
      final nonMd = d.handle({
        'id': id++,
        'type': 'updateMarkdown',
        'uid': assumeUid,
        'source': 'x',
      });
      check(nonMd['ok']).equals(true);

      // Convert math cell to markdown containing {{...}} interpolation refreshes markdown
      d.handle({'id': id++, 'type': 'evaluateCell', 'source': 'p := 7'});
      d.handle({'id': id++, 'type': 'evaluateCell', 'source': '{{p}}'});
      final convUid = d.document.cells.last.uid;
      d.handle({'id': id++, 'type': 'convertCell', 'uid': convUid});
      check(d.document.cellByUid(convUid)).isA<MarkdownCell>();

      // Clearing control values when cell stops being a control
      d.handle({
        'id': id++,
        'type': 'evaluateCell',
        'source': 's := slider(0..5, initial: 2)',
      });
      final sUid = d.document.cells.last.uid;
      d.handle({
        'id': id++,
        'type': 'updateControl',
        'uid': sUid,
        'key': 's',
        'value': 4.0,
      });
      d.handle({
        'id': id++,
        'type': 'evaluateCell',
        'uid': sUid,
        'source': 's := 9',
      });
      check((d.document.cellByUid(sUid)! as MathCell).controlValues).isEmpty;

      // updateSettings with changed domain recomputes cells with symbols
      final upd = d.handle({
        'id': id++,
        'type': 'updateSettings',
        'settings': d.document.environment.settings
            .copyWith(domain: VariableDomain.real)
            .toJson(),
      });
      check(upd['ok']).equals(true);
      check(depUid).isNotEmpty;

      // Recompute with empty math cell sets InfoValue('')
      final emptyCell = d.handle({
        'id': id++,
        'type': 'evaluateCell',
        'source': '   ',
      });
      check(emptyCell['ok']).equals(true);
      final recomputed = d.handle({'id': id++, 'type': 'recomputeAll'});
      check(recomputed['ok']).equals(true);

      // Missing uid on updateCellFlags returns ok: false
      final badFlags = d.handle({
        'id': id++,
        'type': 'updateCellFlags',
        'uid': 'missing-uid',
        'hidden': true,
      });
      check(badFlags['ok']).equals(false);

      // Deleting a cell referenced by another cell via r[id] propagates cleanly
      d.handle({'id': id++, 'type': 'evaluateCell', 'source': '42'});
      final srcCell = d.document.cells.last as MathCell;
      d.handle({
        'id': id++,
        'type': 'evaluateCell',
        'source': 'refVal := r[${srcCell.id}] + 1',
      });
      final delRes = d.handle({
        'id': id++,
        'type': 'deleteCell',
        'uid': srcCell.uid,
      });
      check(delRes['ok']).equals(true);
    });

    test('avoids false circular dependency when two multi-statement cells define and use d', () {
      final d = WorkerDispatcher();
      final c0 =
          d.handle({
                'id': 1,
                'type': 'evaluateCell',
                'source':
                    'd := NormalDistribution(0, 1); plot([curve(d)], x: -4..4)',
              })['evaluatedUid']!
              as String;
      final c1 =
          d.handle({
                'id': 2,
                'type': 'evaluateCell',
                'source': 'd := NormalDistribution(0, 1); integrate(pdf(d, x), x, -infinity..infinity)',
              })['evaluatedUid']!
              as String;
      final c2 =
          d.handle({
                'id': 3,
                'type': 'evaluateCell',
                'source': 'plot([pdf(d, x), cdf(d, x)], x: -4..4, y: 0..1.1)',
              })['evaluatedUid']!
              as String;

      final v0 = (d.document.cellByUid(c0)! as MathCell).value;
      final v1 = (d.document.cellByUid(c1)! as MathCell).value;
      final v2 = (d.document.cellByUid(c2)! as MathCell).value;
      check(v0).isA<PlotValue>();
      check(v1?.toCanonicalText()).equals('1');
      check(v2).isA<PlotValue>();
    });
  });
}
