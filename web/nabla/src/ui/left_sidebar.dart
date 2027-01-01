import 'dart:js_interop';

import 'package:data/symbolic.dart';
import 'package:web/web.dart' as web;

import '../../../shared/analytics.dart';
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

  /// Currently selected left sidebar tab.
  LeftSidebarTab get activeTab => _activeTab;

  /// Switches the left sidebar to [tab] and re-renders its active pane.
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

  /// Re-renders the currently active left sidebar pane.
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

    final header = buildSidebarTabsBar(
      tabs: const [
        (tab: LeftSidebarTab.files, label: 'Files', iconSvg: NablaIcons.files),
        (
          tab: LeftSidebarTab.structure,
          label: 'Structure',
          iconSvg: NablaIcons.list,
        ),
        (
          tab: LeftSidebarTab.settings,
          label: 'Settings',
          iconSvg: NablaIcons.sliders,
        ),
      ],
      activeTab: _activeTab,
      buttons: _tabButtons,
      onSelect: (tab) {
        trackAction(ActionType.button, 'left_tab_${tab.name}', group: 'view');
        setTab(tab);
      },
      tabId: _tabId,
      panelId: _panelId,
    );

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
        final lower = file.name.toLowerCase();
        final kind = lower.endsWith('.csv')
            ? 'csv'
            : lower.endsWith('.tsv')
            ? 'tsv'
            : lower.endsWith('.json')
            ? 'json'
            : 'markdown';
        trackAction(ActionType.action, 'import_$kind', group: 'file');
        onImportFile(file.name, text);
        onTerminalAction();
      }).toJS;
      reader.readAsText(file);
    }).toJS;

    _filesPane = createSidebarTabPanel(
      id: _panelId(LeftSidebarTab.files),
      labelledBy: _tabId(LeftSidebarTab.files),
    );
    _structurePane = createSidebarTabPanel(
      id: _panelId(LeftSidebarTab.structure),
      labelledBy: _tabId(LeftSidebarTab.structure),
    );
    _settingsPane = createSidebarTabPanel(
      id: _panelId(LeftSidebarTab.settings),
      labelledBy: _tabId(LeftSidebarTab.settings),
    );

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

  void _renderFiles() {
    _filesPane.replaceChildren(<JSAny>[].toJS);

    final actionBar = createDiv(className: 'nb-files-actions');

    actionBar
      ..append(
        _miniActionBtn(
          'New notebook (Alt+Shift+N)',
          NablaIcons.plus,
          'New',
          () {
            trackAction(ActionType.button, 'new_notebook', group: 'file');
            onNewFile();
            onTerminalAction();
          },
          primary: true,
        ),
      )
      ..append(
        _miniActionBtn(
          'Import .md, .json, or .csv',
          NablaIcons.upload,
          'Import',
          () {
            _importInput.value = '';
            _importInput.click();
          },
        ),
      )
      ..append(
        _miniActionBtn(
          'Export Markdown (.md)',
          NablaIcons.download,
          'Export',
          () {
            trackAction(ActionType.button, 'export_markdown', group: 'file');
            onExportMarkdown();
            onTerminalAction();
          },
        ),
      )
      ..append(
        _miniActionBtn('Copy shareable URL', NablaIcons.link, 'Share', () {
          trackAction(ActionType.button, 'copy_share_url', group: 'file');
          onCopyShareUrl();
          onTerminalAction();
        }),
      );

    _filesPane.append(actionBar);

    final files = NablaPersistence.listFiles();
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
          var committed = false;
          void commit() {
            if (committed) return;
            committed = true;
            final next = input.value.trim();
            _renamingFileId = null;
            if (next.isNotEmpty && next != file.name) {
              trackAction(ActionType.action, 'rename_notebook', group: 'file');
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
                ..innerHTML = NablaIcons.pencil.toJS;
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
                ..innerHTML = NablaIcons.trash.toJS;
          deleteBtn.onclick = ((web.MouseEvent e) {
            e.stopPropagation();
            trackAction(ActionType.button, 'delete_notebook', group: 'file');
            onDeleteFile(file.id);
          }).toJS;

          rowBtns
            ..append(renameBtn)
            ..append(deleteBtn);

          row
            ..append(info)
            ..append(rowBtns)
            ..onclick = ((web.MouseEvent _) {
              trackAction(ActionType.button, 'open_notebook', group: 'file');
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
            NablaIcons.math,
            'Math cell',
            () {
              trackAction(ActionType.button, 'new_math_cell', group: 'cell');
              onInsertMathCell();
              onTerminalAction();
            },
            primary: true,
          ),
        )
        ..append(
          _miniActionBtn(
            'Add Text cell (Alt+Shift+T)',
            NablaIcons.text,
            'Text cell',
            () {
              trackAction(ActionType.button, 'new_text_cell', group: 'cell');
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
              _appendStructureRow(
                list,
                row,
                cell.uid,
                allowDelete: i == 0 && !isPresentation,
              );
            }
          } else {
            final row = createDiv(
              className:
                  'sidebar-item nb-structure-cell$depthClass'
                  '${isFocused ? ' active' : ''}',
            );
            final tag = createSpan(
              className: stale
                  ? 'nb-structure-badge nb-badge-stale'
                  : 'nb-structure-badge',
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
            _appendStructureRow(
              list,
              row,
              cell.uid,
              allowDelete: !isPresentation,
            );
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
            className: 'nb-structure-badge',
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
              flags.append(_flagIcon('Code hidden', NablaIcons.codeOff));
            }
            if (hideOutput) {
              flags.append(_flagIcon('Output hidden', NablaIcons.eyeOff));
            }
            if (pinned) {
              flags.append(_flagIcon('Pinned to top', NablaIcons.pin));
            }
            row.append(flags);
          }
          _appendStructureRow(
            list,
            row,
            cell.uid,
            allowDelete: !isPresentation,
          );
      }
    }

    _structurePane.append(list);
  }

  void _appendStructureRow(
    web.HTMLElement list,
    web.HTMLElement row,
    String uid, {
    required bool allowDelete,
  }) {
    if (allowDelete) {
      row.append(_structureDeleteActions(uid));
    }
    row.onclick = ((web.MouseEvent _) {
      trackAction(
        ActionType.button,
        'select_structure_cell',
        group: 'navigation',
      );
      onSelectCell(uid);
      onTerminalAction();
    }).toJS;
    list.append(row);
  }

  web.HTMLSpanElement _flagIcon(String title, String iconSvg) =>
      createSpan(className: 'nb-structure-flag')
        ..title = title
        ..innerHTML = iconSvg.toJS;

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
          ..innerHTML = NablaIcons.trash.toJS;
    delBtn.onclick = ((web.MouseEvent e) {
      e.stopPropagation();
      trackAction(ActionType.button, 'delete_cell', group: 'cell');
      onDeleteCell(uid);
    }).toJS;
    wrap.append(delBtn);
    return wrap;
  }

  void _renderSettings() {
    _settingsPane.replaceChildren(<JSAny>[].toJS);
    final settings = client.environment.settings;
    final frontmatter = client.document.frontmatter;

    final titleId = 'nb-meta-title-$_instanceId';
    final descId = 'nb-meta-description-$_instanceId';
    final authorId = 'nb-meta-author-$_instanceId';

    final titleInput = createInput(type: 'text', className: 'nb-setting-input')
      ..id = titleId
      ..placeholder = 'Untitled notebook'
      ..value = frontmatter.title ?? '';
    titleInput.onchange = ((web.Event _) {
      trackAction(
        ActionType.action,
        'update_metadata_title',
        group: 'settings',
      );
      onUpdateMetadata?.call(title: titleInput.value);
    }).toJS;
    titleInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        titleInput.blur();
      }
    }).toJS;

    final descInput =
        (web.document.createElement('textarea') as web.HTMLTextAreaElement)
          ..id = descId
          ..className = 'nb-setting-textarea'
          ..rows = 3
          ..placeholder = 'Short summary'
          ..value = frontmatter.description ?? '';
    descInput.onchange = ((web.Event _) {
      trackAction(
        ActionType.action,
        'update_metadata_description',
        group: 'settings',
      );
      onUpdateMetadata?.call(description: descInput.value);
    }).toJS;

    final authorInput = createInput(type: 'text', className: 'nb-setting-input')
      ..id = authorId
      ..placeholder = 'Author name'
      ..value = frontmatter.author ?? '';
    authorInput.onchange = ((web.Event _) {
      trackAction(
        ActionType.action,
        'update_metadata_author',
        group: 'settings',
      );
      onUpdateMetadata?.call(author: authorInput.value);
    }).toJS;
    authorInput.onkeydown = ((web.KeyboardEvent e) {
      if (e.key == 'Enter') {
        e.preventDefault();
        authorInput.blur();
      }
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
          (v) {
            trackAction(
              ActionType.button,
              v ? 'enable_presentation_mode' : 'disable_presentation_mode',
              group: 'view',
            );
            onTogglePresentationMode?.call(v);
          },
        ),
      )
      ..append(
        _toggleRow('Wide layout', frontmatter.width == NotebookWidth.wide, (v) {
          trackAction(
            ActionType.button,
            v ? 'enable_wide_layout' : 'disable_wide_layout',
            group: 'view',
          );
          onToggleWideLayout?.call(v);
        }),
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
        trackAction(
          ActionType.select,
          'domain_${chosen.name}',
          group: 'settings',
        );
        client.updateSettings(
          client.environment.settings.copyWith(domain: chosen),
        );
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
      trackAction(ActionType.action, 'set_digits', group: 'settings');
      client.updateSettings(client.environment.settings.copyWith(digits: d));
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
        trackAction(
          ActionType.select,
          'complex_${chosen.name}',
          group: 'settings',
        );
        client.updateSettings(
          client.environment.settings.copyWith(complexDisplay: chosen),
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
      trackAction(ActionType.action, 'set_timeout', group: 'settings');
      client.updateSettings(
        client.environment.settings.copyWith(timeoutMs: secs * 1000),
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
        _toggleRow('Auto-simplify expressions', settings.autoSimplify, (v) {
          trackAction(
            ActionType.button,
            v ? 'enable_auto_simplify' : 'disable_auto_simplify',
            group: 'settings',
          );
          client.updateSettings(
            client.environment.settings.copyWith(autoSimplify: v),
          );
        }),
      );

    final environment = client.environment;
    final hasSessionState =
        environment.variables.isNotEmpty ||
        environment.functions.isNotEmpty ||
        environment.settings.variableAssumptions.isNotEmpty ||
        environment.settings.assumedRelations.isNotEmpty;

    final actions = createDiv(className: 'nb-settings-actions');

    final recomputeBtn =
        createButton(
            className: 'nb-tool-btn primary nb-full-btn',
            text: 'Recompute all cells',
          )
          ..onclick = ((web.MouseEvent _) {
            trackAction(ActionType.button, 'recompute_all', group: 'execution');
            client.recomputeAll();
            onTerminalAction();
          }).toJS;

    final clearBtn =
        createButton(
            className: 'nb-tool-btn nb-full-btn',
            text: 'Clear session variables',
          )
          ..disabled = !hasSessionState
          ..onclick = ((web.MouseEvent _) {
            trackAction(ActionType.button, 'clear_session', group: 'session');
            client.clearSession();
            onTerminalAction();
          }).toJS;

    actions
      ..append(recomputeBtn)
      ..append(clearBtn);

    final sessionSection = createDiv(className: 'nb-settings-section')
      ..append(createDiv(className: 'nb-pane-heading', text: 'Session'))
      ..append(actions);

    if (hasSessionState) {
      final stateList = createDiv(className: 'nb-session-list');
      for (final entry in environment.variables.entries) {
        final raw = entry.value.toCanonicalText();
        final summary = raw.length > 96 ? '${raw.substring(0, 93)}...' : raw;
        stateList.append(
          createDiv(
            className: 'nb-session-item',
            text: '${entry.key} := $summary',
          ),
        );
      }
      for (final fn in environment.functions.values) {
        stateList.append(
          createDiv(className: 'nb-session-item', text: fn.source),
        );
      }
      for (final entry in environment.settings.variableAssumptions.entries) {
        stateList.append(
          createDiv(
            className: 'nb-session-item',
            text: 'assume(${entry.key}, ${entry.value.name})',
          ),
        );
      }
      for (final rel in environment.settings.assumedRelations) {
        stateList.append(
          createDiv(className: 'nb-session-item', text: 'assume($rel)'),
        );
      }
      sessionSection.append(stateList);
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
          ..innerHTML = NablaIcons.chevronDown.toJS,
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
            ..innerHTML = NablaIcons.check.toJS,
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
    final toggle = buildToggleSwitch(checked: checked);
    toggle.input.onchange = ((web.Event _) => onChanged(
      toggle.input.checked,
    )).toJS;

    row
      ..append(createSpan(text: label))
      ..append(toggle.root);
    return row;
  }
}
