import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets/control_editor.dart';
import '../widgets/control_widget.dart';
import 'settings_page.dart';

/// The OSC control surface: a grid of controls with edit/play modes
/// and page navigation at the bottom.
class SurfacePage extends StatefulWidget {
  const SurfacePage({super.key});

  @override
  State<SurfacePage> createState() => _SurfacePageState();
}

class _SurfacePageState extends State<SurfacePage> {
  bool _exitDialogOpen = false;
  bool _tutorialOpen = false;
  bool _webEditorBusy = false;

  Future<void> _openWebEditor(AppState state) async {
    if (_webEditorBusy) return;
    setState(() => _webEditorBusy = true);
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _WebEditorDialog(state: state),
      );
    } finally {
      if (mounted) setState(() => _webEditorBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AppState>().showWelcomeTutorial) {
        _showTutorial();
      }
    });
  }

  Future<void> _confirmExit() async {
    if (_exitDialogOpen) return;
    _exitDialogOpen = true;
    try {
      final exit = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Exit OSC Magician?'),
          content: const Text('Do you want to exit the app?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      );
      if (exit == true) await SystemNavigator.pop();
    } finally {
      _exitDialogOpen = false;
    }
  }

  Future<void> _showTutorial() async {
    if (_tutorialOpen) return;
    _tutorialOpen = true;
    final state = context.read<AppState>();
    OscControl? tutorialControl;
    var step = 0;
    try {
      while (step < 4) {
        if (!mounted) return;
        final action = await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: Text('Getting started (${step + 1}/4)'),
            content: SingleChildScrollView(
              child: Text(switch (step) {
                0 =>
                  'Connect to your OSC software: enter its IP address and '
                      'port in Settings. Set the listen port for feedback, '
                      'then tap Apply.',
                1 =>
                  'Build a surface by switching to edit mode with the '
                      'pencil. Each page has its own layout.',
                2 =>
                  'Add a slider, button, knob, meter, label or shape. '
                      'You can drag controls to move them and drag their '
                      'bottom-right handles to resize them.',
                _ =>
                  'Tap a control in edit mode to set its OSC address and '
                      'other properties. Switch to play mode to use it. '
                      'Find this guide again under Help in the menu.',
              }),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, 'skip'),
                child: const Text('Skip'),
              ),
              if (step > 0)
                TextButton(
                  onPressed: () => Navigator.pop(context, 'back'),
                  child: const Text('Back'),
                ),
              if (step == 0 || step == 2 || step == 3)
                TextButton(
                  onPressed: () => Navigator.pop(context, 'next'),
                  child: Text(step == 3 ? 'Done' : 'Next'),
                ),
              if (step == 3 && tutorialControl != null)
                TextButton(
                  onPressed: () => Navigator.pop(context, 'edit'),
                  child: const Text('Edit control'),
                ),
              FilledButton(
                onPressed: () => Navigator.pop(context, 'action'),
                child: Text(switch (step) {
                  0 => 'Open settings',
                  1 => 'Enter edit mode',
                  2 => 'Add control',
                  _ => 'Play surface',
                }),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (action == null || action == 'skip') break;
        if (action == 'back') {
          step--;
        } else if (action == 'next') {
          step++;
        } else if (action == 'edit' && tutorialControl != null) {
          await _editControl(context, state, tutorialControl);
          if (!state.currentPage.controls.contains(tutorialControl)) {
            tutorialControl = null;
          }
        } else if (step == 0) {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
          step++;
        } else if (step == 1) {
          if (!state.editMode) state.toggleEditMode();
          step++;
        } else if (step == 2) {
          final controls = state.currentPage.controls;
          final count = controls.length;
          await _addControl(context, state);
          if (controls.length > count) {
            tutorialControl = controls.last;
            step++;
          }
        } else {
          if (state.editMode) state.toggleEditMode();
          step++;
        }
      }
      if (mounted && state.showWelcomeTutorial) {
        try {
          await state.dismissWelcomeTutorial();
        } catch (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Could not save tutorial preference: $error'),
              ),
            );
          }
        }
      }
    } finally {
      _tutorialOpen = false;
    }
  }

  Future<void> _addControl(BuildContext context, AppState state) async {
    final type = await showModalBottomSheet<ControlType>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Add control',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              for (final t in ControlType.values)
                ListTile(
                  leading: Icon(_iconFor(t)),
                  title: Text(t.label),
                  onTap: () => Navigator.pop(context, t),
                ),
            ],
          ),
        ),
      ),
    );
    if (type != null) state.addControl(type);
  }

  static IconData _iconFor(ControlType t) => switch (t) {
    ControlType.hSlider => Icons.swap_horiz,
    ControlType.vSlider => Icons.swap_vert,
    ControlType.pushButton => Icons.radio_button_checked,
    ControlType.holdButton => Icons.touch_app,
    ControlType.toggleButton => Icons.power_settings_new,
    ControlType.knob => Icons.tune,
    ControlType.hMeter => Icons.linear_scale,
    ControlType.vMeter => Icons.equalizer,
    ControlType.text => Icons.text_fields,
    ControlType.shape => Icons.crop_square,
  };

  Future<void> _editControl(
    BuildContext context,
    AppState state,
    OscControl control,
  ) async {
    final page = state.currentPage;
    state.setControlEditorOpen(true);
    String? result;
    try {
      result = await showControlEditor(
        context,
        control,
        gridCols: page.gridCols,
        gridRows: page.gridRows,
      );
    } finally {
      state.setControlEditorOpen(false);
    }
    if (result == 'delete') {
      state.removeControl(control);
    } else if (result == 'ok') {
      state.updateControl(control);
    }
  }

  Future<void> _editControlAt(
    BuildContext context,
    AppState state,
    double gridX,
    double gridY,
  ) async {
    final controls = state.currentPage.controls
        .where(
          (c) =>
              gridX >= c.gridX &&
              gridX < c.gridX + c.gridW &&
              gridY >= c.gridY &&
              gridY < c.gridY + c.gridH,
        )
        .toList();
    if (controls.length == 1) {
      await _editControl(context, state, controls.single);
    } else if (controls.isNotEmpty) {
      final selected = await showModalBottomSheet<OscControl>(
        context: context,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Select control to edit',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                for (final (index, control) in controls.indexed)
                  ListTile(
                    leading: Icon(_iconFor(control.type)),
                    title: Text(
                      control.name.isEmpty ? control.type.label : control.name,
                    ),
                    subtitle: Text(
                      '#${index + 1} - ${control.type.label} - '
                      'Col ${control.gridX}, Row ${control.gridY}',
                    ),
                    onTap: () => Navigator.pop(context, control),
                  ),
              ],
            ),
          ),
        ),
      );
      if (selected != null && context.mounted) {
        await _editControl(context, state, selected);
      }
    }
  }

  Future<void> _export(BuildContext context, AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Export screens',
        fileName: 'osc-magician-screens.json',
        mimeType: 'application/json',
        bytes: Uint8List.fromList(utf8.encode(state.exportJson())),
      );
      if (uri != null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Screens exported')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _import(BuildContext context, AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Import screens',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final error = state.importJson(utf8.decode(bytes));
      messenger.showSnackBar(
        SnackBar(content: Text(error ?? 'Screens imported')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }

  Future<void> _pageMenu(
    BuildContext context,
    AppState state,
    int index,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Rename page'),
                onTap: () => Navigator.pop(context, 'rename'),
              ),
              if (state.pages.length > 1)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('Delete page'),
                  onTap: () => Navigator.pop(context, 'delete'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'delete') {
      state.removePage(index);
    } else if (action == 'rename') {
      final controller = TextEditingController(text: state.pages[index].name);
      final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Rename page'),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (name != null && name.isNotEmpty) state.renamePage(index, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final page = state.currentPage;
    final fullscreen = state.hideBars && !state.editMode;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: _buildSurface(context, state, page, fullscreen),
    );
  }

  Widget _buildSurface(
    BuildContext context,
    AppState state,
    OscPage page,
    bool fullscreen,
  ) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: fullscreen
          ? null
          : AppBar(
              title: Text(page.name),
              actions: [
                if (state.editMode)
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add control',
                    onPressed: () => _addControl(context, state),
                  ),
                if (state.editMode)
                  IconButton(
                    icon: Icon(
                      page.orientation == PageOrientation.landscape
                          ? Icons.screen_rotation
                          : Icons.screen_rotation_alt,
                    ),
                    tooltip: page.orientation == PageOrientation.landscape
                        ? 'Switch page to portrait'
                        : 'Switch page to landscape',
                    onPressed: () => state.setPageOrientation(
                      state.currentPageIndex,
                      page.orientation == PageOrientation.landscape
                          ? PageOrientation.portrait
                          : PageOrientation.landscape,
                    ),
                  ),
                if (state.editMode &&
                    page.orientation == PageOrientation.landscape)
                  IconButton(
                    icon: Icon(
                      state.settings.editInPortrait
                          ? Icons.stay_current_landscape
                          : Icons.stay_current_portrait,
                    ),
                    tooltip: state.settings.editInPortrait
                        ? 'Edit in landscape'
                        : 'Edit in portrait',
                    onPressed: state.toggleEditInPortrait,
                  ),
                if (!state.editMode)
                  IconButton(
                    icon: const Icon(Icons.fullscreen),
                    tooltip: 'Hide bars',
                    onPressed: state.toggleHideBars,
                  ),
                IconButton(
                  icon: const Icon(Icons.language),
                  tooltip: 'Web editor',
                  onPressed: _webEditorBusy
                      ? null
                      : () => _openWebEditor(state),
                ),
                IconButton(
                  icon: Icon(state.editMode ? Icons.play_arrow : Icons.edit),
                  tooltip: state.editMode ? 'Play' : 'Edit',
                  onPressed: state.toggleEditMode,
                ),
                PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'export') _export(context, state);
                    if (action == 'import') _import(context, state);
                    if (action == 'help') _showTutorial();
                    if (action == 'settings') {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsPage(),
                        ),
                      );
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'export',
                      child: ListTile(
                        leading: Icon(Icons.upload_file),
                        title: Text('Export screens'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'import',
                      child: ListTile(
                        leading: Icon(Icons.download),
                        title: Text('Import screens'),
                      ),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'help',
                      child: ListTile(
                        leading: Icon(Icons.help_outline),
                        title: Text('Help & tutorial'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'settings',
                      child: ListTile(
                        leading: Icon(Icons.settings),
                        title: Text('Settings'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, outer) {
            final screen = MediaQuery.sizeOf(context);
            final landscapeWidth = outer.maxWidth < outer.maxHeight
                ? screen.height - (screen.width - outer.maxWidth)
                : outer.maxWidth;
            final landscapeHeight = outer.maxWidth < outer.maxHeight
                ? screen.width - (screen.height - outer.maxHeight)
                : outer.maxHeight;
            if (landscapeWidth.isFinite &&
                landscapeHeight.isFinite &&
                landscapeWidth > 0 &&
                landscapeHeight > 0) {
              state.webEditorLandscapeAspectRatio =
                  landscapeWidth / landscapeHeight;
            }
            final grid = LayoutBuilder(
              builder: (context, constraints) {
                final cellW = constraints.maxWidth / page.gridCols;
                final cellH = constraints.maxHeight / page.gridRows;
                return Stack(
                  children: [
                    if (state.editMode)
                      Positioned.fill(
                        child: CustomPaint(painter: _GridPainter(cellW, cellH)),
                      ),
                    // Shapes first so they sit behind the controls they group.
                    for (final control in [
                      ...page.controls.where(
                        (c) => c.type == ControlType.shape,
                      ),
                      ...page.controls.where(
                        (c) => c.type != ControlType.shape,
                      ),
                    ])
                      Positioned(
                        left: control.gridX * cellW,
                        top: control.gridY * cellH,
                        width: control.gridW * cellW,
                        height: control.gridH * cellH,
                        child: state.editMode
                            ? _EditableControl(
                                control: control,
                                cellW: cellW,
                                cellH: cellH,
                                onTap: () =>
                                    _editControl(context, state, control),
                                onLongPress: (position) => _editControlAt(
                                  context,
                                  state,
                                  control.gridX + position.dx / cellW,
                                  control.gridY + position.dy / cellH,
                                ),
                                onMoved: (x, y) =>
                                    state.moveControl(control, x, y),
                                onResized: (w, h) =>
                                    state.resizeControl(control, w, h),
                              )
                            : ControlWidget(
                                control: control,
                                enabled: true,
                                onChanged: (v) =>
                                    state.controlChanged(control, v),
                              ),
                      ),
                    if (page.controls.isEmpty)
                      Center(
                        child: Text(
                          state.editMode
                              ? 'Tap + to add a control'
                              : 'No controls yet.\nTap the pencil to edit.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                      ),
                    // Compact overlay to switch pages / exit fullscreen.
                    if (fullscreen)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (state.pages.length > 1)
                                for (var i = 0; i < state.pages.length; i++)
                                  GestureDetector(
                                    onTap: () => state.selectPage(i),
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: CircleAvatar(
                                        radius: 10,
                                        backgroundColor:
                                            i == state.currentPageIndex
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                            : Colors.white24,
                                        child: Text(
                                          '${i + 1}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: i == state.currentPageIndex
                                                ? Colors.black87
                                                : Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.fullscreen_exit,
                                  size: 20,
                                ),
                                tooltip: 'Show bars',
                                onPressed: state.toggleHideBars,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
            // Editing a landscape page on a portrait screen: show the page at
            // the shape it gets in landscape Play mode with bars visible. The
            // bars take the same space in both orientations, so measure them
            // here in portrait and subtract them from the landscape size.
            final landscapeInPortrait =
                page.orientation == PageOrientation.landscape &&
                outer.maxWidth < outer.maxHeight;
            if (!landscapeInPortrait) return grid;
            final playW = screen.height - (screen.width - outer.maxWidth);
            final playH = screen.width - (screen.height - outer.maxHeight);
            if (playH <= 0) return grid;
            return Center(
              child: AspectRatio(
                aspectRatio: playW / playH,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white24),
                  ),
                  child: grid,
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: fullscreen
          ? null
          : SafeArea(
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < state.pages.length; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: ChoiceChip(
                                  label: Text(state.pages[i].name),
                                  selected: i == state.currentPageIndex,
                                  onSelected: (_) => state.selectPage(i),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (state.editMode) ...[
                      IconButton(
                        icon: const Icon(Icons.more_vert),
                        tooltip: 'Page options',
                        onPressed: () =>
                            _pageMenu(context, state, state.currentPageIndex),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_box_outlined),
                        tooltip: 'Add page',
                        onPressed: state.addPage,
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

class _WebEditorDialog extends StatefulWidget {
  const _WebEditorDialog({required this.state});

  final AppState state;

  @override
  State<_WebEditorDialog> createState() => _WebEditorDialogState();
}

class _WebEditorDialogState extends State<_WebEditorDialog> {
  bool _starting = true;
  bool _stopping = false;
  bool _confirming = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      await widget.state.startWebEditor();
      if (!mounted) await widget.state.stopWebEditor();
    } catch (error, stack) {
      if (mounted) {
        setState(() => _error = 'Web editor failed: $error');
      } else {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            context: ErrorDescription('while starting the web editor'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _close() async {
    if (_starting || _stopping || _confirming) return;
    if (widget.state.webEditor == null) {
      Navigator.of(context).pop();
      return;
    }
    _confirming = true;
    final close = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop web editor?'),
        content: const Text(
          'The browser will be disconnected. Save any browser changes before stopping.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (close != true || !mounted) return;
    setState(() {
      _stopping = true;
      _error = null;
    });
    try {
      await widget.state.stopWebEditor();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not stop web editor: $error');
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  @override
  void dispose() {
    if (!_starting && widget.state.webEditor != null) {
      widget.state.stopWebEditor().catchError((Object error, StackTrace stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            context: ErrorDescription('while stopping the web editor'),
          ),
        );
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = widget.state.webEditor;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AlertDialog(
        title: const Text('Web editor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_starting)
                const Text('Starting web editor...')
              else if (_stopping)
                const Text('Stopping web editor...')
              else if (editor != null) ...[
                if (widget.state.localIps.isEmpty)
                  const Text('No local IP address found. Check your network.')
                else
                  for (final ip in widget.state.localIps)
                    SelectableText('http://$ip:${editor.port}'),
                const SizedBox(height: 8),
                SelectableText('Access code: ${editor.accessCode}'),
                const SizedBox(height: 12),
                const Text(
                  'Device controls are unavailable while the web editor is open. '
                  'Save browser changes before closing.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'HTTP is not encrypted. Use a trusted network and keep the code private.',
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: 8),
                Text(error),
              ],
            ],
          ),
        ),
        actions: [
          if (!_starting && editor == null)
            TextButton(onPressed: _start, child: const Text('Retry')),
          IconButton(
            tooltip: 'Close web editor',
            onPressed: _starting || _stopping ? null : _close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// Wraps a control in edit mode: drag to move on the grid, tap to edit.
class _EditableControl extends StatefulWidget {
  const _EditableControl({
    required this.control,
    required this.cellW,
    required this.cellH,
    required this.onTap,
    required this.onLongPress,
    required this.onMoved,
    required this.onResized,
  });

  final OscControl control;
  final double cellW;
  final double cellH;
  final VoidCallback onTap;
  final void Function(Offset position) onLongPress;
  final void Function(int gridX, int gridY) onMoved;
  final void Function(int gridW, int gridH) onResized;

  @override
  State<_EditableControl> createState() => _EditableControlState();
}

class _EditableControlState extends State<_EditableControl> {
  double _dx = 0, _dy = 0;
  int _startX = 0, _startY = 0;
  Offset _resizeStart = Offset.zero;
  int _startW = 0, _startH = 0;

  void _resize(Offset position) {
    final delta = position - _resizeStart;
    widget.onResized(
      _startW + (delta.dx / widget.cellW).round(),
      _startH + (delta.dy / widget.cellH).round(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPressStart: (details) => widget.onLongPress(details.localPosition),
      onPanStart: (_) {
        _startX = widget.control.gridX;
        _startY = widget.control.gridY;
        _dx = 0;
        _dy = 0;
      },
      onPanUpdate: (d) {
        _dx += d.delta.dx;
        _dy += d.delta.dy;
        final newX = _startX + (_dx / widget.cellW).round();
        final newY = _startY + (_dy / widget.cellH).round();
        if (newX != widget.control.gridX || newY != widget.control.gridY) {
          widget.onMoved(newX, newY);
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ControlWidget(
                control: widget.control,
                enabled: false,
                onChanged: (_) {},
              ),
            ),
          ),
          const Positioned(
            left: 2,
            bottom: 2,
            child: Icon(Icons.open_with, size: 14, color: Colors.white38),
          ),
          // Dedicated edit button with a generous hit area.
          Positioned(
            right: -6,
            top: -6,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(color: Colors.black54, blurRadius: 4),
                    ],
                  ),
                  child: const Icon(
                    Icons.edit,
                    size: 15,
                    color: Colors.black87,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Tooltip(
              message: 'Resize control',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                onPanDown: (details) {
                  _resizeStart = details.globalPosition;
                  _startW = widget.control.gridW;
                  _startH = widget.control.gridH;
                },
                onPanStart: (details) => _resize(details.globalPosition),
                onPanUpdate: (details) => _resize(details.globalPosition),
                child: SizedBox(
                  width: (widget.cellW * widget.control.gridW / 2).clamp(
                    0.0,
                    32.0,
                  ),
                  height: (widget.cellH * widget.control.gridH / 2).clamp(
                    0.0,
                    32.0,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Icon(
                        Icons.open_in_full,
                        size: 18,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.cellW, this.cellH);

  final double cellW;
  final double cellH;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 1;
    if (cellW > 0) {
      for (var x = 0.0; x <= size.width + 0.5; x += cellW) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    }
    if (cellH > 0) {
      for (var y = 0.0; y <= size.height + 0.5; y += cellH) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.cellW != cellW || old.cellH != cellH;
}
