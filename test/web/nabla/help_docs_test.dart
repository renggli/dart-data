@TestOn('vm')
library;

import 'dart:io';

import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

import '../../../web/nabla/src/engine/commands.dart';
import '../../../web/nabla/src/engine/evaluator.dart';
import '../../../web/nabla/src/model/help_docs.dart';
import '../../../web/nabla/src/model/notebook.dart';
import '../../../web/nabla/src/model/value.dart';
import '../../../web/nabla/src/ui/markdown_render.dart';

HelpCatalog _loadCatalogFromDisk() {
  final index = HelpIndex.parseJson(
    File('web/nabla/help/index.json').readAsStringSync(),
  );
  final entries = <HelpEntryDoc>[];
  for (final cat in index.categories) {
    final file = File('web/nabla/${cat.file}');
    check(file.existsSync(), because: 'Missing help file ${cat.file}').isTrue;
    entries.addAll(
      HelpEntryDoc.parseListJson(file.readAsStringSync(), category: cat.id),
    );
  }
  final guide = GuideDoc.parseJson(
    File('web/nabla/${index.guideFile}').readAsStringSync(),
  );
  final textGuide = TextGuideDoc.parseJson(
    File('web/nabla/${index.textFile}').readAsStringSync(),
  );
  return HelpCatalog(
    categories: index.categories,
    entries: entries,
    guide: guide,
    textGuide: textGuide,
  );
}

void main() {
  group('External Help Documentation', () {
    test('help/index.json accounts for every JSON file in web/nabla/help', () {
      final index = HelpIndex.parseJson(
        File('web/nabla/help/index.json').readAsStringSync(),
      );
      final expectedFiles = <String>{
        'web/nabla/help/index.json',
        'web/nabla/${index.guideFile}',
        'web/nabla/${index.textFile}',
        for (final cat in index.categories) 'web/nabla/${cat.file}',
      };
      final actualFiles = Directory('web/nabla/help')
          .listSync()
          .whereType<File>()
          .map((f) => f.path.replaceAll(r'\', '/'))
          .where((p) => p.endsWith('.json'))
          .toSet();
      check(actualFiles).unorderedEquals(expectedFiles);
    });

    test('documents every notebook command and standard symbolic function with zero gaps or orphans', () {
      final catalog = _loadCatalogFromDisk();
      final registry = CommandRegistry();
      final commandNames = registry.allNames;
      final expectedNames = <String>{
        ...commandNames,
        for (final fn in ExprSyntax.standardFunctions)
          if (!commandNames.contains(fn.name)) fn.name,
      };

      final seenNames = <String>{};
      for (final entry in catalog.entries) {
        check(
          seenNames.add(entry.name),
          because: 'Duplicate help entry for ${entry.name}',
        ).isTrue;
      }

      final missing = expectedNames.difference(seenNames).toList()..sort();
      final extra = seenNames.difference(expectedNames).toList()..sort();
      check(missing, because: 'Undocumented functions/commands').isEmpty;
      check(extra, because: 'Stale/unknown help entries').isEmpty;
    });

    test('matches every command signature and symbolic function parameter list exactly', () {
      final catalog = _loadCatalogFromDisk();
      final registry = CommandRegistry();

      for (final cmd in registry.all) {
        final doc = catalog.lookup(cmd.name);
        check(doc, because: 'Missing doc for command ${cmd.name}').isNotNull();
        doc!;

        check(
          doc.category,
          because: '${cmd.name} category',
        ).equals(cmd.category.name);
        check(doc.summary.trim(), because: '${cmd.name} summary').isNotEmpty;
        check(
          doc.description.trim(),
          because: '${cmd.name} description',
        ).isNotEmpty;
        check(doc.returns.trim(), because: '${cmd.name} returns').isNotEmpty;

        final docPos = doc.parameters
            .where((p) => p.kind == 'positional')
            .toList();
        final docNamed = doc.parameters
            .where((p) => p.kind == 'named')
            .toList();
        final docVariadic = doc.parameters
            .where((p) => p.kind == 'variadic')
            .toList();

        check(
          docPos.length,
          because: '${cmd.name}: positional param count mismatch',
        ).equals(cmd.signature.positional.length);
        for (var i = 0; i < cmd.signature.positional.length; i++) {
          final spec = cmd.signature.positional[i];
          final p = docPos[i];
          check(p.name, because: '${cmd.name} pos[$i] name').equals(spec.name);
          check(
            p.required,
            because: '${cmd.name}.${spec.name} required',
          ).equals(spec.isRequired);
          check(
            p.type,
            because: '${cmd.name}.${spec.name} type',
          ).equals(spec.type.name);
          check(
            p.enumValues,
            because: '${cmd.name}.${spec.name} enum values',
          ).deepEquals(spec.enumValues ?? const []);
          final expectedDefault = spec.defaultValue?.toString();
          String? normDefault(String? v) =>
              v != null && v.endsWith('.0') ? v.substring(0, v.length - 2) : v;
          check(
            normDefault(p.defaultValue),
            because: '${cmd.name}.${spec.name} default value',
          ).equals(normDefault(expectedDefault));
          check(
            p.description.trim(),
            because: '${cmd.name}.${spec.name} description',
          ).isNotEmpty;
        }

        check(
          docNamed.length,
          because: '${cmd.name}: named param count mismatch',
        ).equals(cmd.signature.named.length);
        for (var i = 0; i < cmd.signature.named.length; i++) {
          final spec = cmd.signature.named[i];
          final p = docNamed[i];
          check(
            p.name,
            because: '${cmd.name} named[$i] name',
          ).equals(spec.name);
          check(
            p.required,
            because: '${cmd.name}.${spec.name} required',
          ).equals(spec.isRequired);
          check(
            p.type,
            because: '${cmd.name}.${spec.name} type',
          ).equals(spec.type.name);
          check(
            p.enumValues,
            because: '${cmd.name}.${spec.name} enum values',
          ).deepEquals(spec.enumValues ?? const []);
          final expectedDefault = spec.defaultValue?.toString();
          String? normDefault(String? v) =>
              v != null && v.endsWith('.0') ? v.substring(0, v.length - 2) : v;
          check(
            normDefault(p.defaultValue),
            because: '${cmd.name}.${spec.name} default value',
          ).equals(normDefault(expectedDefault));
          check(
            p.description.trim(),
            because: '${cmd.name}.${spec.name} description',
          ).isNotEmpty;
        }

        check(
          docVariadic.isNotEmpty,
          because: '${cmd.name}: variadic flag mismatch',
        ).equals(cmd.signature.variadic);
        for (final v in docVariadic) {
          check(
            v.description.trim(),
            because: '${cmd.name} variadic description',
          ).isNotEmpty;
        }
      }

      final commandNames = registry.allNames;
      for (final fn in ExprSyntax.standardFunctions) {
        if (commandNames.contains(fn.name)) continue;
        final doc = catalog.lookup(fn.name);
        check(doc, because: 'Missing doc for function ${fn.name}').isNotNull();
        doc!;

        check(doc.summary.trim(), because: '${fn.name} summary').isNotEmpty;
        check(
          doc.description.trim(),
          because: '${fn.name} description',
        ).isNotEmpty;
        check(doc.returns.trim(), because: '${fn.name} returns').isNotEmpty;

        check(
          doc.parameters.length,
          because: '${fn.name}: param count mismatch vs ${fn.params}',
        ).equals(fn.params.length);

        for (var i = 0; i < fn.params.length; i++) {
          final rawParam = fn.params[i];
          final p = doc.parameters[i];
          if (rawParam == '...') {
            check(
              p.kind,
              because: '${fn.name} param[$i] variadic',
            ).equals('variadic');
          } else if (rawParam.startsWith('[') && rawParam.endsWith(']')) {
            final expectedName = rawParam.substring(1, rawParam.length - 1);
            check(
              p.name,
              because: '${fn.name} optional param[$i]',
            ).equals(expectedName);
            check(
              p.required,
              because: '${fn.name}.$expectedName optional',
            ).isFalse;
          } else {
            check(p.name, because: '${fn.name} param[$i]').equals(rawParam);
            check(p.required, because: '${fn.name}.$rawParam required').isTrue;
          }
          check(
            p.description.trim(),
            because: '${fn.name}.${p.name} description',
          ).isNotEmpty;
        }
      }
    });

    test(
      'validates all related cross-links without broken or duplicate targets',
      () {
        final catalog = _loadCatalogFromDisk();
        for (final entry in catalog.entries) {
          final seen = <String>{};
          for (final rel in entry.related) {
            check(
              rel == entry.name,
              because: '${entry.name} lists itself in related',
            ).isFalse;
            check(
              seen.add(rel),
              because: '${entry.name} duplicates related link $rel',
            ).isTrue;
            check(
              catalog.lookup(rel),
              because: '${entry.name} references unknown related entry "$rel"',
            ).isNotNull();
          }
        }
      },
    );

    test('executes every documented example and guide starter without error', () {
      final catalog = _loadCatalogFromDisk();

      for (final entry in catalog.entries) {
        check(
          entry.examples,
          because: '${entry.name} must provide at least one example',
        ).isNotEmpty;
        check(
          entry.examples.any((ex) => ex.code.contains(entry.name)),
          because:
              '${entry.name} must have at least one example invoking ${entry.name}',
        ).isTrue;
        check(
          entry.formatSignature().length,
          because: '${entry.name} compact signature should not overflow UI',
        ).isLessOrEqual(190);
        for (final ex in entry.examples) {
          check(
            ex.explanation.trim(),
            because: '${entry.name} example "${ex.code}" missing explanation',
          ).isNotEmpty;
          final eval = NablaEvaluator();
          final res = eval.evaluate(ex.code);
          check(
            res.value is ErrorValue,
            because: '${entry.name} example "${ex.code}" -> ${res.value}',
          ).isFalse;
        }
      }

      final guide = catalog.guide!;
      check(guide.syntax).isNotEmpty;
      for (final item in guide.syntax) {
        check(item.code.trim()).isNotEmpty;
        check(item.description.trim()).isNotEmpty;
      }
      check(guide.shortcutGroups).isNotEmpty;
      for (final group in guide.shortcutGroups) {
        check(group.title.trim()).isNotEmpty;
        check(group.items).isNotEmpty;
        for (final item in group.items) {
          check(item.keys).isNotEmpty;
          check(item.description.trim()).isNotEmpty;
        }
      }
      check(guide.capabilities).isNotEmpty;
      check(guide.starters).isNotEmpty;
      for (final starter in guide.starters) {
        final doc = NotebookDocument();
        final eval = NablaEvaluator(environment: doc.environment);
        for (final cell in starter.cells) {
          if (cell.isMarkdown) {
            final html = MarkdownRenderer.renderToHtml(
              cell.source,
              doc,
              registry: eval.registry,
            );
            check(
              html.contains('nb-math-fallback'),
              because:
                  'Guide starter "${starter.title}" math fallback: ${cell.source}',
            ).isFalse;
            check(
              html.contains('nb-interp-missing'),
              because:
                  'Guide starter "${starter.title}" missing interpolation: ${cell.source}',
            ).isFalse;
            continue;
          }
          final mathCell = doc.insertMathCell(cell.source);
          final res = eval.evaluate(
            cell.source,
            lookupResult: doc.lookupResult,
            currentMathId: mathCell.id,
          );
          mathCell
            ..value = res.value
            ..assignedSymbols = res.assignedSymbols
            ..definedFunctions = res.definedFunctions;
          check(
            res.value is ErrorValue,
            because:
                'Guide starter "${starter.title}" "${cell.source}" -> ${res.value}',
          ).isFalse;
        }
      }

      final textGuide = catalog.textGuide!;
      check(textGuide.sections).isNotEmpty;
      for (final section in textGuide.sections) {
        for (final item in section.items) {
          check(item.description.trim()).isNotEmpty;
          final html = MarkdownRenderer.renderToHtml(
            item.snippet,
            NotebookDocument(),
          );
          check(
            html.contains('nb-math-fallback'),
            because:
                'Text guide "${item.title}" math fallback: ${item.snippet}',
          ).isFalse;
          if (section.title.toLowerCase().contains('link')) {
            check(
              html.contains('<a '),
              because:
                  'Text guide link item "${item.title}" must render an anchor: ${item.snippet}',
            ).isTrue;
          }
        }
      }
    });

    test(
      'formatSignature preserves parameter order including mid-list variadics',
      () {
        final catalog = _loadCatalogFromDisk();
        check(catalog.lookup('piecewise')!.formatSignature())
            .equals('piecewise(condition1, value1, ..., [otherwise])');
        check(catalog.lookup('clear')!.formatSignature()).equals('clear(...)');
        check(catalog.lookup('tuple')!.formatSignature())
            .equals('tuple(a, ...)');
      },
    );

    test('HelpCatalog search matches names, descriptions, parameters, and related items', () {
      final catalog = _loadCatalogFromDisk();
      check(catalog.search('integrate').any((e) => e.name == 'integrate'))
          .isTrue;
      check(
        catalog
            .search('zeroPhase', categoryId: 'numeric')
            .any((e) => e.name == 'filterSignal'),
      ).isTrue;
      check(
        catalog
            .search('Gaussian', categoryId: 'distributions')
            .any((e) => e.name == 'NormalDistribution'),
      ).isTrue;
      check(catalog.search('zzz_no_such_entry')).isEmpty;
    });

    test('validates prose formatting across all help entries, guide, and text docs', () {
      final catalog = _loadCatalogFromDisk();

      void checkProse(String text, String label, {bool allowBackticks = true}) {
        final trimmed = text.trim();
        check(trimmed, because: '$label must not be empty').isNotEmpty;
        check(
          trimmed.contains('  '),
          because: '$label must not contain double spaces: "$trimmed"',
        ).isFalse;
        final backtickCount = '`'.allMatches(trimmed).length;
        if (!allowBackticks) {
          check(
            backtickCount,
            because: '$label renders plain text and must not contain backticks',
          ).equals(0);
        } else {
          check(
            backtickCount.isEven,
            because: '$label has unbalanced backticks: "$trimmed"',
          ).isTrue;
        }
      }

      for (final entry in catalog.entries) {
        checkProse(
          entry.summary,
          '${entry.name}.summary',
          allowBackticks: false,
        );
        checkProse(entry.description, '${entry.name}.description');
        checkProse(entry.returns, '${entry.name}.returns');
        for (final p in entry.parameters) {
          checkProse(p.description, '${entry.name}.${p.name}.description');
          if (p.defaultValue != null) {
            check(
              p.defaultValue!.endsWith('.0'),
              because:
                  '${entry.name}.${p.name} default "${p.defaultValue}" should omit trailing .0',
            ).isFalse;
          }
        }
        for (final ex in entry.examples) {
          checkProse(ex.explanation, '${entry.name} example "${ex.code}"');
        }
      }

      final guide = catalog.guide!;
      checkProse(guide.intro, 'guide.intro');
      for (final cap in guide.capabilities) {
        checkProse(
          cap.title,
          'guide.capabilities.title',
          allowBackticks: false,
        );
        checkProse(cap.description, 'guide.capabilities.${cap.title}');
      }
      for (final item in guide.syntax) {
        checkProse(item.description, 'guide.syntax.${item.code}');
      }
      for (final group in guide.shortcutGroups) {
        checkProse(group.title, 'guide.shortcuts.title', allowBackticks: false);
        for (final item in group.items) {
          checkProse(
            item.description,
            'guide.shortcuts.${group.title}.${item.description}',
            allowBackticks: false,
          );
        }
      }
      for (final starter in guide.starters) {
        checkProse(
          starter.title,
          'guide.starters.title',
          allowBackticks: false,
        );
        checkProse(starter.description, 'guide.starters.${starter.title}');
      }

      final textGuide = catalog.textGuide!;
      for (final section in textGuide.sections) {
        checkProse(section.title, 'text.section.title', allowBackticks: false);
        for (final item in section.items) {
          checkProse(item.title, 'text.item.title', allowBackticks: false);
          checkProse(item.description, 'text.${item.title}.description');
        }
      }

      // Command.doc renders as plain text in signature hints, help(), and
      // offline fallback cards, so it must not contain raw backticks.
      final registry = CommandRegistry();
      for (final cmd in registry.all) {
        checkProse(cmd.doc, 'command ${cmd.name}.doc', allowBackticks: false);
        for (final p in [...cmd.signature.positional, ...cmd.signature.named]) {
          if (p.doc.isNotEmpty) {
            checkProse(
              p.doc,
              'command ${cmd.name}.${p.name}.doc',
              allowBackticks: false,
            );
          }
        }
        for (final ex in cmd.examples) {
          final res = NablaEvaluator().evaluate(ex);
          check(
            res.value is ErrorValue,
            because: 'Command ${cmd.name} example "$ex" -> ${res.value}',
          ).isFalse;
        }
      }

      // Symbolic range defaults render concisely instead of raw 2*pi floats.
      check(catalog.lookup('plotParametric')!.formatSignature())
          .contains('range: 0..2*pi');
      check(catalog.lookup('plotPolar')!.formatSignature())
          .contains('range: 0..2*pi');

      // Spot-check key help examples match their advertised behavior.
      final simplifyEx = catalog.lookup('simplify')!.examples.first.code;
      check(NablaEvaluator().evaluate(simplifyEx).value.toString())
          .equals('5 * sqrt(3)');
      final bytecodeEx = catalog.lookup('bytecode')!.examples.first.code;
      final bytecodeOut = NablaEvaluator()
          .evaluate(bytecodeEx)
          .value
          .toString();
      check(bytecodeOut.contains('Instructions: 0')).isFalse;
      check(bytecodeOut).contains('Shared (CSE): 1');
    });
  });
}
