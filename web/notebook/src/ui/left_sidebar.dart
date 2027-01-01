import 'dart:js_interop';

import 'package:data/symbolic.dart';
import 'package:web/web.dart' as web;

import '../../../shared/utils.dart';
import '../model/environment.dart';
import '../model/notebook.dart';
import '../model/value.dart';
import '../worker/engine_client.dart';
import 'icons.dart';
import 'persistence.dart';
import 'ui_helpers.dart';

/// Active tab of [LeftSidebar].
enum LeftSidebarTab { files, structure, settings }

/// Tabbed left sidebar providing local file management, document structure
/// navigation, and evaluation settings.
final class LeftSidebar {
  new({
    required this.client,
    required this.getActiveFileId,
    required this.getFocusedUid,
    required this.onNewFile,
    required this.onOpenFile,
    required this.onRenameFile,
    required this.onDeleteFile,
    required this.onImportFile,
    required this.onExportMarkdown,
    required this.onCopyShareUrl,
    required this.onSelectCell,
    required this.onDeleteCell,
    required this.onInsertMathCell,
    required this.onInsertTextCell,
    required this.onTerminalAction,
    this.getPresentationMode,
    this.onTogglePresentationMode,
    this.onToggleWideLayout,
    this.onUpdateMetadata,
  }) {
    _buildDom();
  }

  final EngineClient client;
  final String? Function() getActiveFileId;
  final String? Function() getFocusedUid;
  final void Function() onNewFile;
  final void Function(String fileId) onOpenFile;
  final void Function(String fileId, String name) onRenameFile;
  final void Function(String fileId) onDeleteFile;
  final void Function(String filename, String content) onImportFile;
  final void Function() onExportMarkdown;
  final void Function() onCopyShareUrl;
  final void Function(String uid) onSelectCell;
  final void Function(String uid) onDeleteCell;
  final void Function() onInsertMathCell;
  final void Function() onInsertTextCell;
  final void Function() onTerminalAction;
  final bool Function()? getPresentationMode;
  final void Function(bool presentationMode)? onTogglePresentationMode;
  final void Function(bool wide)? onToggleWideLayout;
  final void Function({String? title, String? description, String? author})?
  onUpdateMetadata;

  late final web.HTMLDivElement root;
  late final web.HTMLDivElement _filesPane;
  late final web.HTMLDivElement _structurePane;
  late final web.HTMLDivElement _settingsPane;
  late final web.HTMLInputElement _importInput;

  final Map<LeftSidebarTab, web.HTMLButtonElement> _tabButtons = {};
  final int _instanceId = ++_nextInstanceId;
  LeftSidebarTab _activeTab = LeftSidebarTab.files;
  String? _renamingFileId;

  static int _nextInstanceId = 0;

  LeftSidebarTab get activeTab => _activeTab;

  void setTab(LeftSidebarTab tab) {
    _closeDropdowns();
    _activeTab = tab;
    activateSidebarTab(tab, _tabButtons, {
      LeftSidebarTab.files: _filesPane,
      LeftSidebarTab.structure: _structurePane,
      LeftSidebarTab.settings: _settingsPane,
    });
    render();
  }

  void render() {
    switch (_activeTab) {
      case LeftSidebarTab.files:
        _renderFiles();
      case LeftSidebarTab.structure:
        _renderStructure();
      case LeftSidebarTab.settings:
        _renderSettings();
    }
  }

  void _buildDom() {
    root = createDiv(className: 'nb-sidebar-shell');

    final header = createDiv(className: 'nb-sidebar-tabs-bar');

    final tabs = createDiv(className: 'segmented-control nb-tabs-group')
      ..setAttribute('role', 'tablist');

    final filesTabBtn = _buildTabButton(
      LeftSidebarTab.files,
      'Files',
      NbIcons.files,
    );
    final structureTabBtn = _buildTabButton(
      LeftSidebarTab.structure,
      'Structure',
      NbIcons.list,
    );
    final settingsTabBtn = _buildTabButton(
      LeftSidebarTab.settings,
      'Settings',
      NbIcons.sliders,
    );

    tabs
      ..append(filesTabBtn)
      ..append(structureTabBtn)
      ..append(settingsTabBtn);

    header.append(tabs);

    _importInput = createInput(type: 'file')
      ..accept = '.md,.markdown,.json,.csv,.tsv,.txt'
      ..style.display = 'none';
    _importInput.onchange = ((web.Event _) {
      final files = _importInput.files;
      if (files == null || files.length == 0) return;
      final file = files.item(0);
      if (file == null) return;
      final reader = web.FileReader();
      reader.onload = ((web.Event _) {
        final text = (reader.result as JSString?)?.toDart ?? '';
        onImportFile(file.name, text);
        onTerminalAction();
      }).toJS;
      reader.readAsText(file);
    }).toJS;

    _filesPane = createDiv(className: 'nb-sidebar-pane')
      ..id = _panelId(LeftSidebarTab.files)
      ..setAttribute('role', 'tabpanel')
      ..setAttribute('aria-labelledby', _tabId(LeftSidebarTab.files));
    _structurePane = createDiv(className: 'nb-sidebar-pane')
      ..id = _panelId(LeftSidebarTab.structure)
      ..setAttribute('role', 'tabpanel')
      ..setAttribute('aria-labelledby', _tabId(LeftSidebarTab.structure));

    _settingsPane = createDiv(className: 'nb-sidebar-pane')
      ..id = _panelId(LeftSidebarTab.settings)
      ..setAttribute('role', 'tabpanel')
      ..setAttribute('aria-labelledby', _tabId(LeftSidebarTab.settings));

    root
      ..append(header)
      ..append(_importInput)
      ..append(_filesPane)
      ..append(_structurePane)
      ..append(_settingsPane);

    web.document.addEventListener(
      'mousedown',
      ((web.MouseEvent e) {
        final target = e.target;
        if (target == null || !target.isA<web.Element>()) {
          _closeDropdowns();
          return;
        }
        if ((target as web.Element).closest('.nb-select-wrap') == null) {
          _closeDropdowns();
        }
      }).toJS,
    );
    web.document.addEventListener(
      'keydown',
      ((web.KeyboardEvent e) {
        if (e.key == 'Escape') _closeDropdowns();
      }).toJS,
    );

    setTab(LeftSidebarTab.files);
  }

  String _tabId(LeftSidebarTab tab) => 'nb-left-tab-${tab.name}-$_instanceId';

  String _panelId(LeftSidebarTab tab) =>
      'nb-left-panel-${tab.name}-$_instanceId';

  web.HTMLButtonElement _buildTabButton(
    LeftSidebarTab tab,
    String label,
    String iconSvg,
  ) => buildSidebarTabButton(
    tab: tab,
    isSelected: tab == _activeTab,
    label: label,
    iconSvg: iconSvg,
    buttons: _tabButtons,
    onSelect: setTab,
    tabId: _tabId(tab),
    panelId: _panelId(tab),
  );

  void _renderFiles() {
    _filesPane.replaceChildren(<JSAny>[].toJS);

    final actionBar = createDiv(className: 'nb-files-actions');

    actionBar
      ..append(
        _miniActionBtn('New notebook (Alt+Shift+N)', NbIcons.plus, 'New', () {
          onNewFile();
          onTerminalAction();
        }, primary: true),
      )
      ..append(
        _miniActionBtn(
          'Import .md, .json, or .csv',
          NbIcons.upload,
          'Import',
          () {
            _importInput.value = '';
            _importInput.click();
          },
        ),
      )
      ..append(
        _miniActionBtn('Export Markdown (.md)', NbIcons.download, 'Export', () {
          onExportMarkdown();
          onTerminalAction();
        }),
      )
      ..append(
        _miniActionBtn('Copy shareable URL', NbIcons.link, 'Share', () {
          onCopyShareUrl();
          onTerminalAction();
        }),
      );

    _filesPane.append(actionBar);

    final files = NotebookPersistence.listFiles();
    final activeId = getActiveFileId();
    final filesList = createDiv(className: 'nb-pane-list');

    if (files.isEmpty) {
      filesList.append(
        createDiv(className: 'nb-outline-empty', text: 'No local files yet.'),
      );
    } else {
      for (final file in files) {
        final isActive = file.id == activeId;
        final row = createDiv(
          className: isActive
              ? 'sidebar-item nb-file-row active'
              : 'sidebar-item nb-file-row',
        );

        if (_renamingFileId == file.id) {
          final input = createInput(type: 'text', className: 'nb-rename-input')
            ..value = file.name;
          void commit() {
            final next = input.value.trim();
            _renamingFileId = null;
            if (next.isNotEmpty && next != file.name) {
              onRenameFile(file.id, next);
            } else {
              _renderFiles();
            }
          }

          input.onkeydown = ((web.KeyboardEvent e) {
            if (e.key == 'Enter') {
              e.preventDefault();
              commit();
            } else if (e.key == 'Escape') {
              e.preventDefault();
              _renamingFileId = null;
              _renderFiles();
            }
          }).toJS;
          input.onblur = ((web.FocusEvent _) => commit()).toJS;
          row.append(input);
          Future<void>.microtask(() {
            input
              ..focus()
              ..select();
          });
        } else {
          final info = createDiv(className: 'nb-file-info')
            ..append(createDiv(className: 'nb-file-name', text: file.name))
            ..append(
              createDiv(
                className: 'nb-file-meta',
                text: '${file.cellCount} cell${file.cellCount == 1 ? '' : 's'}',
              ),
            );

          final rowBtns = createDiv(className: 'nb-row-actions');

          final renameBtn =
              createButton(
                  className: 'icon-btn nb-mini-icon-btn',
                  title: 'Rename notebook',
                )
                ..setAttribute('aria-label', 'Rename notebook')
                ..innerHTML = NbIcons.pencil.toJS;
          renameBtn.onclick = ((web.MouseEvent e) {
            e.stopPropagation();
            _renamingFileId = file.id;
            _renderFiles();
          }).toJS;

          final deleteBtn =
              createButton(
                  className: 'icon-btn nb-mini-icon-btn danger',
                  title: 'Delete notebook',
                )
                ..setAttribute('aria-label', 'Delete notebook')
                ..innerHTML = NbIcons.trash.toJS;
          deleteBtn.onclick = ((web.MouseEvent e) {
            e.stopPropagation();
            onDeleteFile(file.id);
          }).toJS;

          rowBtns
            ..append(renameBtn)
            ..append(deleteBtn);

          row
            ..append(info)
            ..append(rowBtns)
            ..onclick = ((web.MouseEvent _) {
              onOpenFile(file.id);
              onTerminalAction();
            }).toJS;
        }
        filesList.append(row);
      }
    }
    _filesPane.append(filesList);
  }

  void _renderStructure() {
    _structurePane.replaceChildren(<JSAny>[].toJS);
    final isPresentation =
        getPresentationMode?.call() ??
        client.document.frontmatter.mode == NotebookMode.presentation;

    if (!isPresentation) {
      final addRow = createDiv(className: 'nb-structure-actions')
        ..append(
          _miniActionBtn(
            'Add Math cell (Alt+Shift+M)',
            NbIcons.math,
            'Math cell',
            () {
              onInsertMathCell();
              onTerminalAction();
            },
            primary: true,
          ),
        )
        ..append(
          _miniActionBtn(
            'Add Text cell (Alt+Shift+T)',
            NbIcons.text,
            'Text cell',
            () {
              onInsertTextCell();
              onTerminalAction();
            },
          ),
        );
      _structurePane.append(addRow);
    }

    final cells = client.document.cells;
    final list = createDiv(className: 'nb-pane-list');

    if (cells.isEmpty) {
      list.append(
        createDiv(
          className: 'nb-outline-empty',
          text: isPresentation
              ? 'Document is empty.'
              : 'Document is empty. Add a cell above.',
        ),
      );
      _structurePane.append(list);
      return;
    }

    final focusedUid = getFocusedUid();
    var sectionDepth = 0;

    for (final cell in cells) {
      final isFocused = cell.uid == focusedUid;
      final depthClass = sectionDepth > 0
          ? ' nb-structure-depth-$sectionDepth'
          : '';
      switch (cell) {
        case MarkdownCell(:final source, :final stale):
          final headings = _extractHeadings(source);
          if (headings.isNotEmpty) {
            for (var i = 0; i < headings.length; i++) {
              final heading = headings[i];
              sectionDepth = heading.level;
              final row =
                  createDiv(
                    className:
                        'sidebar-item nb-structure-heading nb-structure-h${heading.level}'
                        '${isFocused ? ' active' : ''}',
                  )..append(
                    createSpan(
                      className: 'nb-structure-heading-label',
                      text: heading.title,
                    ),
                  );
              if (i == 0 && !isPresentation) {
                row.append(_structureDeleteActions(cell.uid));
              }
              row.onclick = ((web.MouseEvent _) {
                onSelectCell(cell.uid);
                onTerminalAction();
              }).toJS;
              list.append(row);
            }
          } else {
            final row = createDiv(
              className:
                  'sidebar-item nb-structure-cell$depthClass'
                  '${isFocused ? ' active' : ''}',
            );
            final tag = createSpan(
              className: stale
                  ? 'badge nb-structure-badge nb-badge-stale'
                  : 'badge nb-structure-badge',
              text: 'Text',
            );
            final firstLine = source.trim().split('\n').first;
            final label = createSpan(
              className: 'nb-outline-label',
              text: firstLine.isEmpty ? 'Text cell' : firstLine,
            );
            row
              ..append(tag)
              ..append(label);
            if (!isPresentation) {
              row.append(_structureDeleteActions(cell.uid));
            }
            row.onclick = ((web.MouseEvent _) {
              onSelectCell(cell.uid);
              onTerminalAction();
            }).toJS;
            list.append(row);
          }
        case MathCell(
          :final id,
          :final source,
          :final stale,
          :final value,
          :final hideCode,
          :final hideOutput,
          :final pinned,
        ):
          final row = createDiv(
            className:
                'sidebar-item nb-structure-cell$depthClass'
                '${isFocused ? ' active' : ''}',
          );
          final tag = createSpan(
            className: 'badge nb-structure-badge',
            text: 'r[$id]',
          );
          if (value is ErrorValue) {
            tag.classList.add('nb-badge-error');
          } else if (stale) {
            tag.classList.add('nb-badge-stale');
          }
          final firstLine = source.trim().split('\n').first;
          final label = createSpan(
            className: 'nb-outline-label',
            text: firstLine.isEmpty ? 'Math cell' : firstLine,
          );
          row
            ..append(tag)
            ..append(label);
          if (hideCode || hideOutput || pinned) {
            final flags = createSpan(className: 'nb-structure-flags');
            if (hideCode) {
              flags.append(
                createSpan(className: 'nb-structure-flag')
                  ..title = 'Code hidden'
                  ..innerHTML = NbIcons.codeOff.toJS,
              );
            }
            if (hideOutput) {
              flags.append(
                createSpan(className: 'nb-structure-flag')
                  ..title = 'Output hidden'
                  ..innerHTML = NbIcons.eyeOff.toJS,
              );
            }
            if (pinned) {
              flags.append(
                createSpan(className: 'nb-structure-flag')
                  ..title = 'Pinned to top'
                  ..innerHTML = NbIcons.pin.toJS,
              );
            }
            row.append(flags);
          }
          if (!isPresentation) {
            row.append(_structureDeleteActions(cell.uid));
          }
          row.onclick = ((web.MouseEvent _) {
            onSelectCell(cell.uid);
            onTerminalAction();
          }).toJS;
          list.append(row);
      }
    }

    _structurePane.append(list);
  }

  static final RegExp _headingPattern = RegExp(r'^(#{1,3})\s+(.+?)\s*$');

  List<({int level, String title})> _extractHeadings(String source) {
    final result = <({int level, String title})>[];
    for (final rawLine in source.split('\n')) {
      final match = _headingPattern.firstMatch(rawLine.trimLeft());
      if (match != null) {
        result.add((
          level: match.group(1)!.length.clamp(1, 3),
          title: match.group(2)!,
        ));
      }
    }
    return result;
  }

  web.HTMLDivElement _structureDeleteActions(String uid) {
    final wrap = createDiv(className: 'nb-row-actions');
    final delBtn =
        createButton(
            className: 'icon-btn nb-mini-icon-btn danger',
            title: 'Delete entry',
          )
          ..setAttribute('aria-label', 'Delete entry')
          ..innerHTML = NbIcons.trash.toJS;
    delBtn.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      onDeleteCell(uid);
    }).toJS;
    wrap.append(delBtn);
    return wrap;
  }

  void _renderSettings() {
    _settingsPane.replaceChildren(<JSAny>[].toJS);
    final settings = client.env.settings;
    final frontmatter = client.document.frontmatter;

    final titleId = 'nb-meta-title-$_instanceId';
    final descId = 'nb-meta-description-$_instanceId';
    final authorId = 'nb-meta-author-$_instanceId';

    final titleInput = createInput(type: 'text', className: 'nb-setting-input')
      ..id = titleId
      ..placeholder = 'Untitled notebook'
      ..value = frontmatter.title ?? '';
    titleInput.onchange = ((web.Event _) {
      onUpdateMetadata?.call(title: titleInput.value);
    }).toJS;

    final descInput =
        (web.document.createElement('textarea') as web.HTMLTextAreaElement)
          ..id = descId
          ..className = 'nb-setting-textarea'
          ..rows = 3
          ..placeholder = 'Short summary'
          ..value = frontmatter.description ?? '';
    descInput.onchange = ((web.Event _) {
      onUpdateMetadata?.call(description: descInput.value);
    }).toJS;

    final authorInput = createInput(type: 'text', className: 'nb-setting-input')
      ..id = authorId
      ..placeholder = 'Author name'
      ..value = frontmatter.author ?? '';
    authorInput.onchange = ((web.Event _) {
      onUpdateMetadata?.call(author: authorInput.value);
    }).toJS;

    final notebookSection = createDiv(className: 'nb-settings-section')
      ..append(createDiv(className: 'nb-pane-heading', text: 'Notebook'))
      ..append(_settingField('Title', titleInput, forId: titleId))
      ..append(_settingField('Description', descInput, forId: descId))
      ..append(_settingField('Author', authorInput, forId: authorId))
      ..append(
        _toggleRow(
          'Presentation mode',
          getPresentationMode?.call() ??
              frontmatter.mode == NotebookMode.presentation,
          (v) => onTogglePresentationMode?.call(v),
        ),
      )
      ..append(
        _toggleRow(
          'Wide layout',
          frontmatter.width == NotebookWidth.wide,
          (v) => onToggleWideLayout?.call(v),
        ),
      );

    final list = createDiv(className: 'nb-settings-list');

    final domainLabelId = 'nb-setting-domain-label-$_instanceId';
    final domainBtnId = 'nb-setting-domain-$_instanceId';
    final domainValueId = 'nb-setting-domain-value-$_instanceId';
    final digitsId = 'nb-setting-digits-$_instanceId';
    final complexLabelId = 'nb-setting-complex-label-$_instanceId';
    final complexBtnId = 'nb-setting-complex-$_instanceId';
    final complexValueId = 'nb-setting-complex-value-$_instanceId';
    final timeoutId = 'nb-setting-timeout-$_instanceId';

    final domDropdown = _dropdownControl<VariableDomain>(
      ariaLabel: 'Default domain',
      triggerId: domainBtnId,
      labelledBy: '$domainLabelId $domainValueId',
      valueId: domainValueId,
      value: settings.domain,
      options: VariableDomain.values,
      labelFor: _domainLabel,
      onChanged: (chosen) {
        client.updateSettings(client.env.settings.copyWith(domain: chosen));
      },
    );

    final digitsInput =
        createInput(type: 'number', className: 'custom-number-input')
          ..id = digitsId
          ..min = '2'
          ..max = '16'
          ..value = '${settings.digits}';
    digitsInput.onchange = ((web.Event _) {
      final d = (int.tryParse(digitsInput.value) ?? 10).clamp(2, 16);
      client.updateSettings(client.env.settings.copyWith(digits: d));
    }).toJS;

    final complexDropdown = _dropdownControl<ComplexDisplayMode>(
      ariaLabel: 'Complex display',
      triggerId: complexBtnId,
      labelledBy: '$complexLabelId $complexValueId',
      valueId: complexValueId,
      value: settings.complexDisplay,
      options: ComplexDisplayMode.values,
      labelFor: _complexDisplayLabel,
      onChanged: (chosen) {
        client.updateSettings(
          client.env.settings.copyWith(complexDisplay: chosen),
        );
      },
    );

    final timeoutInput =
        createInput(type: 'number', className: 'custom-number-input')
          ..id = timeoutId
          ..min = '1'
          ..max = '60'
          ..value = '${(settings.timeoutMs / 1000).round().clamp(1, 60)}';
    timeoutInput.onchange = ((web.Event _) {
      final secs = (int.tryParse(timeoutInput.value) ?? 5).clamp(1, 60);
      client.updateSettings(
        client.env.settings.copyWith(timeoutMs: secs * 1000),
      );
    }).toJS;

    list
      ..append(
        _settingRow(
          'Default domain',
          domDropdown,
          forId: domainBtnId,
          labelId: domainLabelId,
        ),
      )
      ..append(_settingRow('Approx digits', digitsInput, forId: digitsId))
      ..append(
        _settingRow(
          'Complex display',
          complexDropdown,
          forId: complexBtnId,
          labelId: complexLabelId,
        ),
      )
      ..append(_settingRow('Timeout (s)', timeoutInput, forId: timeoutId));

    final evaluationSection = createDiv(className: 'nb-settings-section')
      ..append(createDiv(className: 'nb-pane-heading', text: 'Evaluation'))
      ..append(list)
      ..append(
        _toggleRow(
          'Auto-simplify expressions',
          settings.autoSimplify,
          (v) => client.updateSettings(
            client.env.settings.copyWith(autoSimplify: v),
          ),
        ),
      )
      ..append(
        _toggleRow(
          'Approximate mode',
          settings.approxMode,
          (v) => client.updateSettings(
            client.env.settings.copyWith(approxMode: v),
          ),
        ),
      )
      ..append(
        _toggleRow(
          'Implicit multiplication',
          settings.implicitMultiplication,
          (v) => client.updateSettings(
            client.env.settings.copyWith(implicitMultiplication: v),
          ),
        ),
      );

    final actions = createDiv(className: 'nb-settings-actions');

    final recomputeBtn =
        createButton(
            className: 'nb-tool-btn primary nb-full-btn',
            text: 'Recompute all cells',
          )
          ..onclick = ((web.MouseEvent _) {
            client.recomputeAll();
            onTerminalAction();
          }).toJS;

    final clearBtn =
        createButton(
            className: 'nb-tool-btn nb-full-btn',
            text: 'Clear session variables',
          )
          ..onclick = ((web.MouseEvent _) {
            client.clearSession();
            onTerminalAction();
          }).toJS;

    actions
      ..append(recomputeBtn)
      ..append(clearBtn);

    final sessionSection = createDiv(className: 'nb-settings-section')
      ..append(createDiv(className: 'nb-pane-heading', text: 'Session'))
      ..append(actions);

    final env = client.env;
    if (env.variables.isNotEmpty ||
        env.functions.isNotEmpty ||
        env.settings.variableAssumptions.isNotEmpty ||
        env.settings.assumedRelations.isNotEmpty) {
      final stateList = createDiv(className: 'nb-session-list');
      for (final entry in env.variables.entries) {
        final raw = entry.value.toCanonicalText();
        final summary = raw.length > 96 ? '${raw.substring(0, 93)}...' : raw;
        stateList.append(
          createDiv(
            className: 'nb-session-item',
            text: '${entry.key} := $summary',
          ),
        );
      }
      for (final fn in env.functions.values) {
        stateList.append(
          createDiv(className: 'nb-session-item', text: fn.source),
        );
      }
      for (final entry in env.settings.variableAssumptions.entries) {
        stateList.append(
          createDiv(
            className: 'nb-session-item',
            text: 'assume(${entry.key}, ${entry.value.name})',
          ),
        );
      }
      for (final rel in env.settings.assumedRelations) {
        stateList.append(
          createDiv(className: 'nb-session-item', text: 'assume($rel)'),
        );
      }
      sessionSection.append(stateList);
    } else {
      sessionSection.append(
        createDiv(
          className: 'nb-outline-empty',
          text: 'No active variables or assumptions.',
        ),
      );
    }

    _settingsPane
      ..append(notebookSection)
      ..append(evaluationSection)
      ..append(sessionSection);
  }

  String _domainLabel(VariableDomain d) => switch (d) {
    VariableDomain.unknown => 'Unknown',
    VariableDomain.complex => 'Complex',
    VariableDomain.real => 'Real',
    VariableDomain.positive => 'Positive',
    VariableDomain.integer => 'Integer',
  };

  String _complexDisplayLabel(ComplexDisplayMode m) => switch (m) {
    ComplexDisplayMode.rectangular => 'Rectangular',
    ComplexDisplayMode.polar => 'Polar',
  };

  void _closeDropdowns() {
    final openMenus = _settingsPane.querySelectorAll('.nb-select-menu');
    for (var i = 0; i < openMenus.length; i++) {
      final el = openMenus.item(i);
      if (el != null) setHidden(el as web.HTMLElement, true);
    }
    final triggers = _settingsPane.querySelectorAll('.nb-select-trigger');
    for (var i = 0; i < triggers.length; i++) {
      final el = triggers.item(i);
      if (el != null) {
        (el as web.HTMLElement).setAttribute('aria-expanded', 'false');
      }
    }
  }

  web.HTMLDivElement _dropdownControl<T>({
    required String ariaLabel,
    String? triggerId,
    String? labelledBy,
    String? valueId,
    required T value,
    required List<T> options,
    required String Function(T) labelFor,
    required void Function(T) onChanged,
  }) {
    final wrap = createDiv(className: 'nb-select-wrap');

    final valueSpan = createSpan(
      className: 'nb-select-label',
      text: labelFor(value),
    );
    if (valueId != null) valueSpan.id = valueId;

    final trigger = createButton(className: 'nb-select-trigger')
      ..setAttribute('aria-haspopup', 'listbox')
      ..setAttribute('aria-expanded', 'false')
      ..append(valueSpan)
      ..append(
        createSpan(className: 'nb-select-chevron')
          ..setAttribute('aria-hidden', 'true')
          ..innerHTML = NbIcons.chevronDown.toJS,
      );
    if (triggerId != null) trigger.id = triggerId;
    if (labelledBy != null) {
      trigger.setAttribute('aria-labelledby', labelledBy);
    } else {
      trigger.setAttribute('aria-label', ariaLabel);
    }

    final menu = createDiv(className: 'dropdown-menu nb-select-menu')
      ..setAttribute('role', 'listbox');
    setHidden(menu, true);

    for (final option in options) {
      final isSel = option == value;
      final item =
          createButton(
              className: isSel
                  ? 'dropdown-menu-item active'
                  : 'dropdown-menu-item',
            )
            ..setAttribute('role', 'option')
            ..setAttribute('aria-selected', isSel ? 'true' : 'false')
            ..append(
              createSpan(
                className: 'dropdown-menu-label',
                text: labelFor(option),
              ),
            );
      if (isSel) {
        item.append(
          createSpan(className: 'dropdown-menu-icon')
            ..innerHTML = NbIcons.check.toJS,
        );
      }
      item.onclick = ((web.MouseEvent e) {
        e.stopPropagation();
        _closeDropdowns();
        if (option != value) onChanged(option);
      }).toJS;
      menu.append(item);
    }

    trigger.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      final wasOpen = !isHidden(menu);
      _closeDropdowns();
      if (!wasOpen) {
        setHidden(menu, false);
        trigger.setAttribute('aria-expanded', 'true');
      }
    }).toJS;

    wrap
      ..append(trigger)
      ..append(menu);
    return wrap;
  }

  web.HTMLButtonElement _miniActionBtn(
    String title,
    String svg,
    String label,
    void Function() onTap, {
    bool primary = false,
  }) {
    final btn =
        createButton(
            className: primary ? 'nb-tool-btn primary' : 'nb-tool-btn',
            title: title,
          )
          ..innerHTML =
              '<span class="nb-tool-icon" aria-hidden="true">$svg</span>'
                      '<span>$label</span>'
                  .toJS;
    btn.onclick = ((web.MouseEvent _) => onTap()).toJS;
    return btn;
  }

  web.HTMLDivElement _settingField(
    String label,
    web.HTMLElement control, {
    required String forId,
  }) {
    final labelEl = createElement('label', text: label)
      ..setAttribute('for', forId);
    return createDiv(className: 'nb-setting-field')
      ..append(labelEl)
      ..append(control);
  }

  web.HTMLDivElement _settingRow(
    String label,
    web.HTMLElement control, {
    String? forId,
    String? labelId,
  }) {
    final labelEl = createElement('label', text: label);
    if (forId != null) labelEl.setAttribute('for', forId);
    if (labelId != null) labelEl.id = labelId;
    return createDiv(className: 'nb-setting-row')
      ..append(labelEl)
      ..append(control);
  }

  web.HTMLElement _toggleRow(
    String label,
    bool checked,
    void Function(bool value) onChanged,
  ) {
    final row = createElement('label', className: 'nb-setting-toggle');
    final box = createInput(type: 'checkbox', className: 'toggle-input')
      ..checked = checked;
    box.onchange = ((web.Event _) => onChanged(box.checked)).toJS;
    final switchWrap = createSpan(className: 'toggle-switch')
      ..append(box)
      ..append(createSpan(className: 'toggle-track'));

    row
      ..append(createSpan(text: label))
      ..append(switchWrap);
    return row;
  }
}
