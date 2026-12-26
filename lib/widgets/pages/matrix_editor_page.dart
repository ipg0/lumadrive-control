import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/controllers/layout_editor_controller.dart'
    show nodeSuffix, automaticLayoutCenter;
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/matrix_editor_repository.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/repositories/layout_repository.dart';
import 'package:lumadrive_control/widgets/matrix/animation_editor.dart';
import 'package:lumadrive_control/widgets/matrix/matrix_entry_editor.dart';
import 'package:lumadrive_control/widgets/editor_status_bar.dart';
import 'package:lumadrive_control/widgets/controller_header.dart';
import 'package:lumadrive_control/widgets/matrix/mode_editor_dialog.dart';

enum MatrixEditorSection { table, animations }

class MatrixEditorPage extends ConsumerStatefulWidget {
  final String? controllerId;
  final MatrixEditorController? controller;
  final bool embedded;
  final Future<void> Function()? onSent;
  const MatrixEditorPage({
    super.key,
    this.controllerId,
    this.controller,
    this.embedded = false,
    this.onSent,
  });
  @override
  ConsumerState<MatrixEditorPage> createState() => _MatrixEditorPageState();
}

class _MatrixEditorPageState extends ConsumerState<MatrixEditorPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final MatrixEditorController _editor;
  AnimationController? _motionController;
  AnimationController get _reorderAnimation =>
      _motionController ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 320),
        value: 1,
      );
  final _rulesListKey = GlobalKey();
  final _ruleKeys = <int, GlobalKey>{};
  Map<int, double> _ruleOffsets = {};
  BleDevice? _owner;
  MatrixEditorSection _section = MatrixEditorSection.table;
  MatrixEffect? _animation;
  MatrixEntry? _entry;
  MatrixSource? _trigger;
  int? _effectFilter;
  String get _effectFilterLabel {
    final effect = _editor.effect(_effectFilter ?? -1);
    return effect == null
        ? 'Animation removed'
        : 'Using ${animationTitle(effect)}';
  }

  List<LayoutOutput> _layoutOutputs = const [];
  bool get _editing => _animation != null || _entry != null;
  bool _available() {
    if (!mounted) return false;
    final connection = ref.read(bleControllerProvider);
    return connection is BleConnected &&
        connection.device.remoteId == _owner?.remoteId;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller != null) {
      _editor = widget.controller!;
    } else {
      final device = ref.read(bleControllerProvider).device,
          id = widget.controllerId ?? device?.remoteId;
      if (id == null) {
        throw StateError('Matrix editor needs a controller identity');
      }
      _owner = BleDevice(
        remoteId: id,
        advName: device?.remoteId == id ? device!.advName : 'Controller',
      );
      _editor = MatrixEditorController(
        store: ref.read(matrixDraftStoreProvider(id)),
        repository: ConnectedMatrixEditorRepository(
          isAvailable: _available,
          readDocument: () =>
              ref.read(meshControllerProvider.notifier).readMatrix(),
          readActiveDocument: () =>
              ref.read(meshControllerProvider.notifier).readCurrentMatrix(),
          readStatus: () =>
              ref.read(meshControllerProvider.notifier).getMatrixStatus(),
          updateMatrix: (value) =>
              ref.read(meshControllerProvider.notifier).updateMatrix(value),
          previewAnimation: (id) =>
              ref.read(meshControllerProvider.notifier).previewAnimation(id),
        ),
      );
    }
    unawaited(_editor.initialize());
    final ownerId = widget.controllerId ?? _owner?.remoteId;
    if (ownerId != null) {
      unawaited(
        ref
            .read(layoutDraftStoreProvider(ownerId))
            .read()
            .then((draft) {
              if (mounted && draft != null) {
                setState(
                  () => _layoutOutputs = draft.snapshot.outputs.toList(),
                );
              }
            })
            .catchError((_) {}),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor.setActive(TickerMode.valuesOf(context).enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_editor.flush());
    }
  }

  @override
  void dispose() {
    _motionController?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    if (_editing) {
      _editor.endForm(discard: true);
      unawaited(_editor.flush());
    }
    if (widget.controller == null) _editor.dispose();
    super.dispose();
  }

  void _closeForm({bool saved = false}) {
    if (_editor.applying) return;
    setState(() {
      _animation = null;
      _entry = null;
      _trigger = null;
      _editor.endForm(discard: !saved);
    });
    unawaited(_editor.refresh());
  }

  void _openAnimation(MatrixEffect? effect) => setState(() {
    _editor.beginForm();
    _animation = effect?.deepCopy() ?? newSimpleAnimation();
  });
  void _openEntry(MatrixEntry? entry) => setState(() {
    _editor.beginForm();
    _entry =
        entry?.deepCopy() ??
        MatrixEntry(
          effectId:
              _editor.effect(_effectFilter ?? -1)?.id ??
              _editor.config.effects.firstOrNull?.id ??
              0,
          priority:
              (_editor.config.entries.fold<int>(
                        0,
                        (max, e) => e.priority > max ? e.priority : max,
                      ) +
                      10)
                  .clamp(0, 255),
        );
    _trigger = entry == null
        ? MatrixSource(kind: MatrixSource_Kind.DEFAULT_STATE)
        : _editor.source(entry.sourceId)?.deepCopy() ??
              MatrixSource(kind: MatrixSource_Kind.DEFAULT_STATE);
  });
  Widget _message(String text, {Widget? action, bool error = false}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: error ? colors.errorContainer : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: TextStyle(
                color: error ? colors.onErrorContainer : colors.onSurface,
              ),
            ),
            if (action != null)
              Align(alignment: Alignment.centerRight, child: action),
          ],
        ),
      ),
    );
  }

  Future<void> _editMode([MatrixMode? mode]) => showDialog<void>(
    context: context,
    builder: (_) => ModeEditorDialog(
      controller: _editor,
      mode: mode,
      onOpenRule: (entry) {
        if (mounted) _openEntry(entry);
      },
    ),
  );

  void _removeWithUndo(VoidCallback remove) {
    final before = _editor.config.deepCopy();
    remove();
    final after = _editor.config.deepCopy();
    if (sameMatrix(before, after)) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Removed from local draft'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _editor.undoRemoval(before, after),
          ),
        ),
      );
  }

  List<MatrixEntry> get _layers => _editor.layers;

  void _moveRule(MatrixEntry entry, int direction) {
    final listBox =
        _rulesListKey.currentContext?.findRenderObject() as RenderBox?;
    final boxes = <int, Rect>{};
    for (final item in _ruleKeys.entries) {
      final box = item.value.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        boxes[item.key] = box.localToGlobal(Offset.zero) & box.size;
      }
    }
    _editor.moveEntry(entry.id, direction);
    if (MediaQuery.disableAnimationsOf(context) || listBox == null) {
      _ruleOffsets = {};
      _reorderAnimation.value = 1;
      return;
    }
    // Measure the current painted positions, including any interrupted motion.
    // Cards keep their heights during a priority swap, so the new column layout
    // is known before its first frame and never flashes at the final position.
    var top = listBox.localToGlobal(Offset.zero).dy;
    final offsets = <int, double>{};
    for (final rule in _layers.where(
      (rule) => _effectFilter == null || rule.effectId == _effectFilter,
    )) {
      final previous = boxes[rule.id];
      if (previous == null) continue;
      offsets[rule.id] = previous.top - top;
      top += previous.height;
    }
    setState(() => _ruleOffsets = offsets);
    _reorderAnimation.forward(from: 0);
  }

  Widget _animatedRule(MatrixEntry entry) => AnimatedBuilder(
    key: ValueKey('rule-motion-${entry.id}'),
    animation: _reorderAnimation,
    child: SizedBox(
      key: _ruleKeys.putIfAbsent(entry.id, GlobalKey.new),
      child: _entryCard(entry),
    ),
    builder: (context, child) => Transform.translate(
      offset: Offset(
        0,
        (_ruleOffsets[entry.id] ?? 0) *
            (1 - Curves.easeInOutCubic.transform(_reorderAnimation.value)),
      ),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ownerId = widget.controllerId ?? _owner?.remoteId;
    final nodeNames = ownerId == null
        ? <String, String>{}
        : ref.watch(nodeNamesProvider(ownerId)).value ?? <String, String>{};
    if (widget.controller == null) {
      ref.listen(
        bleControllerProvider,
        (_, connection) => _editor.connectionChanged(
          connection is BleConnected &&
              connection.device.remoteId == _owner?.remoteId,
        ),
      );
    }
    return ListenableBuilder(
      listenable: _editor,
      builder: (context, _) => PopScope(
        canPop: !_editing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _editing) _closeForm();
        },
        child: Scaffold(
          appBar: widget.embedded && !_editing
              ? null
              : AppBar(
                  title: ControllerTitle(
                    _animation != null
                        ? 'Edit animation'
                        : _entry != null
                        ? 'Edit rule'
                        : 'Scenarios',
                  ),
                  leading: _editing
                      ? IconButton(
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back),
                          onPressed: _editor.applying ? null : _closeForm,
                        )
                      : null,
                  actions: _editing
                      ? null
                      : [
                          const ControllerMenu(),
                          IconButton(
                            tooltip: 'Copy local draft',
                            icon: const Icon(Icons.copy_outlined),
                            onPressed: _editor.document == null
                                ? null
                                : () async {
                                    await Clipboard.setData(
                                      ClipboardData(
                                        text: _editor.config.writeToJson(),
                                      ),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('Local draft copied'),
                                        ),
                                      );
                                    }
                                  },
                          ),
                          IconButton(
                            tooltip: 'Discard local matrix draft',
                            icon: const Icon(Icons.delete_outline),
                            onPressed:
                                !_editor.dirty ||
                                    _editor.applying ||
                                    _editor.refreshing ||
                                    _editor.readingCurrent
                                ? null
                                : () async {
                                    final discard = await showDialog<bool>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        title: const Text(
                                          'Discard matrix draft?',
                                        ),
                                        content: const Text(
                                          'Unsaved matrix and animation changes on this device will be discarded.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, false),
                                            child: const Text('Cancel'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, true),
                                            child: const Text('Discard'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (discard == true) {
                                      await _editor.discardDraft();
                                    }
                                  },
                          ),
                          IconButton(
                            tooltip: 'Refresh matrix',
                            icon: const Icon(Icons.refresh),
                            onPressed: _editor.applying
                                ? null
                                : () => _editor.refresh(),
                          ),
                        ],
                ),
          bottomNavigationBar: _editing || _editor.document == null
              ? null
              : EditorStatusBar(
                  saveState: _editor.draftPersistence.state,
                  dirty: _editor.dirty,
                  connected: _editor.connected,
                  sending: _editor.applying,
                  canSend: _editor.canApply,
                  onSend: () async {
                    await _editor.apply();
                    if (mounted &&
                        !_editor.dirty &&
                        _editor.error == null &&
                        _editor.document?.persisted == true) {
                      await widget.onSent?.call();
                    }
                  },
                  sendLabel: widget.onSent == null
                      ? 'Send to controller'
                      : 'Send rules and finish',
                  onRetrySave: _editor.flush,
                  sendKey: const ValueKey('apply-matrix'),
                  progress: _editor.progress,
                  conflict: _editor.conflict,
                  persisted: _editor.document!.persisted,
                  syncMessage: _editor.syncNotice,
                ),
          body: _editor.loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_editor.error != null)
                          _message(_editor.error!, error: true),
                        if (_editor.conflict)
                          _message(
                            'The matrix changed on the controller. Your local draft is kept.',
                            action: TextButton(
                              onPressed: _editing
                                  ? null
                                  : () async {
                                      if (await confirmLoadController(
                                        context,
                                      )) {
                                        await _editor.refresh(
                                          discardDraft: true,
                                        );
                                      }
                                    },
                              child: const Text('Load from controller'),
                            ),
                          ),
                        if (!_editor.connected)
                          _message(
                            _editor.document == null
                                ? 'Controller disconnected. Connect to load its matrix before editing.'
                                : 'Controller disconnected. Your matrix draft is kept on this phone.',
                            action: TextButton(
                              onPressed: () {
                                if (widget.controller != null || _available()) {
                                  _editor.refresh();
                                } else if (ref.read(bleControllerProvider)
                                        is! BleConnecting &&
                                    _owner != null) {
                                  ref
                                      .read(bleControllerProvider.notifier)
                                      .connectDevice(_owner!);
                                }
                              },
                              child: Text(
                                widget.controller != null || _available()
                                    ? 'Retry'
                                    : 'Reconnect',
                              ),
                            ),
                          ),
                        if (_editor.notice != null) _message(_editor.notice!),
                      ],
                    ),
                    if (_editing && _animation != null)
                      AnimationEditor(
                        key: ValueKey('animation-form-${_animation!.id}'),
                        initial: _animation!,
                        layout: _editor.config.layout,
                        nodeNames: nodeNames,
                        outputCatalog: _layoutOutputs,
                        signals: _editor.config.signals,
                        nextSignalId: () => _editor.nextSignalId,
                        onSignalSave: _editor.saveSignal,
                        existingNames: _editor.config.effects
                            .where((effect) => effect.id != _animation!.id)
                            .map(animationTitle),
                        canvasSize: _editor.canvasSize,
                        centerIndex: _editor.config.hasCenterIndex()
                            ? _editor.config.centerIndex
                            : automaticLayoutCenter(_editor.config.layout),
                        onCancel: _closeForm,
                        onPreview: _editor.previewEffect,
                        failureMessage: () => _editor.error,
                        onSaveDraft: (value) {
                          final saved = _editor.saveEffect(value);
                          if (saved) _closeForm(saved: true);
                          return saved;
                        },
                        onSave: (value) async {
                          final saved = _editor.saveEffect(value);
                          if (mounted && saved) _closeForm(saved: true);
                          return saved;
                        },
                      )
                    else if (_editing && _entry != null)
                      MatrixEntryEditor(
                        key: ValueKey('entry-form-${_entry!.id}'),
                        initial: _entry!,
                        trigger: _trigger!,
                        controller: _editor,
                        nodeNames: nodeNames,
                        outputCatalog: _layoutOutputs,
                        onCancel: _closeForm,
                        onSave:
                            (
                              value,
                              trigger,
                              effects,
                              conditions,
                              conditionOperator,
                            ) {
                              final saved = _editor.saveEntry(
                                value,
                                trigger,
                                newEffects: effects,
                                conditionSelections: conditions,
                                conditionOperator: conditionOperator,
                              );
                              if (saved) _closeForm(saved: true);
                              return saved;
                            },
                      )
                    else ...[
                      Text(
                        'Modes',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Manage mode names and the rules that use them.',
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final mode in _editor.config.modes)
                            ActionChip(
                              label: Text(mode.name),
                              onPressed: _editor.applying
                                  ? null
                                  : () => _editMode(mode),
                            ),
                          TextButton.icon(
                            onPressed:
                                _editor.applying ||
                                    _editor.document == null ||
                                    _editor.config.modes.length >= 32
                                ? null
                                : _editMode,
                            icon: const Icon(Icons.add),
                            label: const Text('Add mode'),
                          ),
                        ],
                      ),
                      const Divider(
                        key: ValueKey('modes-section-divider'),
                        height: 32,
                      ),
                      if (_editor.validationError != null)
                        _message(_editor.validationError!, error: true),
                      if (_editor.applying)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: Column(
                            children: [
                              LinearProgressIndicator(
                                value: _editor.progress == 1
                                    ? null
                                    : _editor.progress,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Saving matrix and synchronizing nodes…',
                              ),
                            ],
                          ),
                        ),
                      SegmentedButton<MatrixEditorSection>(
                        segments: [
                          ButtonSegment(
                            value: MatrixEditorSection.table,
                            icon: const Icon(Icons.table_rows_outlined),
                            label: Text(
                              'Rules (${_editor.config.entries.where((entry) => _effectFilter == null || entry.effectId == _effectFilter).length})',
                            ),
                          ),
                          ButtonSegment(
                            value: MatrixEditorSection.animations,
                            icon: const Icon(Icons.animation),
                            label: Text(
                              'Animations (${_editor.config.effects.length})',
                            ),
                          ),
                        ],
                        selected: {_section},
                        onSelectionChanged: _editor.applying
                            ? null
                            : (value) => setState(() {
                                _section = value.single;
                              }),
                      ),
                      const SizedBox(height: 18),
                      if (_section == MatrixEditorSection.table)
                        ..._table()
                      else
                        ..._animations(),
                      ..._deployment(),
                      if (_editor.document != null) ...[
                        const SizedBox(height: 12),
                        ExpansionTile(
                          title: const Text('Configuration details'),
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 16),
                          expandedCrossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          children: [_configurationState()],
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _table() => [
    if (_effectFilter != null)
      Align(
        alignment: Alignment.centerLeft,
        child: InputChip(
          label: Text(_effectFilterLabel),
          onDeleted: () => setState(() => _effectFilter = null),
        ),
      ),
    const Text('Higher priority plays on top. Arrows change rule priorities.'),
    const SizedBox(height: 12),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        key: const ValueKey('add-entry'),
        onPressed:
            _editor.document == null ||
                _editor.applying ||
                _editor.config.entries.length >= 32 ||
                _editor.config.layout.isEmpty
            ? null
            : () => _openEntry(null),
        icon: const Icon(Icons.add),
        label: const Text('Add rule'),
      ),
    ),
    const SizedBox(height: 12),
    if (_editor.config.layout.isEmpty)
      _message(
        'Place your lights before creating rules.',
        action: widget.controller != null
            ? null
            : TextButton(
                onPressed: () => context.go(
                  Uri(
                    path: '/device/layout',
                    queryParameters: {'controller': _owner!.remoteId},
                  ).toString(),
                ),
                child: const Text('Configure car layout'),
              ),
      ),
    if (_editor.config.effects.isEmpty)
      _message('Add a rule, then choose an animation or create one as you go.'),
    if (_editor.config.entries.isEmpty)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text('No rules yet')),
      ),
    Column(
      key: _rulesListKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _layers)
          if (_effectFilter == null || entry.effectId == _effectFilter)
            _animatedRule(entry),
      ],
    ),
  ];

  Widget _configurationState() {
    final document = _editor.document!;
    final current = _editor.currentDocument;
    final active = current == null
        ? null
        : MatrixConfig.fromBuffer(current.config);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'MCU configuration',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Text(
          '${_editor.saved.factoryDefault ? 'Factory rainbow' : 'Configuration'} · revision ${document.revision}',
        ),
        Text(
          'Active revision ${current?.revision ?? document.activeRevision}${(current?.activationPending ?? document.activationPending) ? ' · activation pending' : ''}',
        ),
        if (!document.persisted)
          const Text('This configuration is not saved in flash.'),
        if (active != null)
          Text(
            'Read from MCU: ${active.entries.length} entries · ${active.effects.length} animations · ${active.layout.length} outputs',
          ),
        TextButton.icon(
          key: const ValueKey('read-current-matrix'),
          onPressed:
              !_editor.connected || _editor.applying || _editor.readingCurrent
              ? null
              : _editor.readCurrent,
          icon: const Icon(Icons.download_outlined),
          label: Text(
            _editor.readingCurrent ? 'Reading…' : 'Read current state',
          ),
        ),
      ],
    );
  }

  Widget _entryCard(MatrixEntry entry) {
    final index = _layers.indexOf(entry);
    final trigger = _editor.source(entry.sourceId),
        effect = _editor.effect(entry.effectId);
    final label = trigger?.kind == MatrixSource_Kind.GPIO_EDGE
        ? '${_editor.gpioLabel(trigger!.nodeMac, trigger.gpio)} · ${trigger.rising ? 'rising' : 'falling'} · ${nodeSuffix(trigger.nodeMac)}'
        : trigger?.kind == MatrixSource_Kind.ON_BOOT
        ? 'On boot'
        : trigger?.kind == MatrixSource_Kind.ON_MODE_SWITCHED
        ? 'On mode switched'
        : 'Default state';
    return Card(
      child: Column(
        children: [
          ListTile(
            key: ValueKey('matrix-entry-${entry.id}'),
            title: Text(entryTitle(entry)),
            subtitle: Text(
              '$label\n${effect == null ? 'Missing animation' : animationTitle(effect)} · priority ${entry.priority}',
            ),
            isThreeLine: true,
            onTap: _editor.applying ? null : () => _openEntry(entry),
            trailing: const Icon(Icons.chevron_right),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  key: ValueKey('move-rule-up-${entry.id}'),
                  tooltip: 'Move rule up',
                  onPressed: _editor.applying || index == 0
                      ? null
                      : () => _moveRule(entry, -1),
                  icon: const Icon(Icons.arrow_upward, size: 20),
                ),
                IconButton(
                  key: ValueKey('move-rule-down-${entry.id}'),
                  tooltip: 'Move rule down',
                  onPressed: _editor.applying || index == _layers.length - 1
                      ? null
                      : () => _moveRule(entry, 1),
                  icon: const Icon(Icons.arrow_downward, size: 20),
                ),
                IconButton(
                  tooltip: 'Remove entry',
                  onPressed: _editor.applying
                      ? null
                      : () => _removeWithUndo(
                          () => _editor.removeEntry(entry.id),
                        ),
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _animations() => [
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        key: const ValueKey('add-animation'),
        onPressed:
            _editor.document == null ||
                _editor.applying ||
                _editor.config.effects.length >= 32
            ? null
            : () => _openAnimation(null),
        icon: const Icon(Icons.add),
        label: const Text('Add animation'),
      ),
    ),
    const SizedBox(height: 12),
    if (_editor.config.effects.isEmpty)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text('Create a color, blink, breathe or flowing gradient.'),
        ),
      ),
    for (final effect in _editor.config.effects)
      Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              key: ValueKey('matrix-animation-${effect.id}'),
              leading: CircleAvatar(
                backgroundColor: Color.fromARGB(
                  255,
                  effect.red,
                  effect.green,
                  effect.blue,
                ),
                child: Icon(
                  Icons.animation,
                  color: effect.red + effect.green + effect.blue > 400
                      ? Colors.black
                      : Colors.white,
                ),
              ),
              title: Text(animationTitle(effect)),
              subtitle: Text(
                '${effectKindLabel(effect.kind)} · ${effect.durationMs == 0 ? 'indefinite' : '${effect.durationMs} ms'}\nUsed by ${_editor.config.entries.where((entry) => entry.effectId == effect.id).length} rules',
              ),
              trailing: Icon(
                simpleEffectKinds.contains(effect.kind)
                    ? Icons.edit_outlined
                    : Icons.lock_outline,
              ),
              onTap:
                  _editor.applying || !simpleEffectKinds.contains(effect.kind)
                  ? null
                  : () => _openAnimation(effect),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  if (_editor.config.entries.any(
                    (entry) => entry.effectId == effect.id,
                  ))
                    TextButton(
                      onPressed: () => setState(() {
                        _effectFilter = effect.id;
                        _section = MatrixEditorSection.table;
                      }),
                      child: const Text('View rules'),
                    ),
                  TextButton.icon(
                    onPressed: _editor.applying
                        ? null
                        : () => _editor.duplicateEffect(effect.id),
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('Duplicate'),
                  ),
                  IconButton(
                    tooltip: 'Delete animation',
                    onPressed: _editor.applying
                        ? null
                        : () => _removeWithUndo(
                            () => _editor.deleteEffect(effect.id),
                          ),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
  ];
  List<Widget> _deployment() {
    final status = _editor.deployment, document = _editor.document;
    if (!_editor.connected ||
        status == null ||
        document == null ||
        status.revision != document.revision ||
        status.masterSession != document.masterSession) {
      return [];
    }
    final relevant = [
      ..._editor.config.layout.map((row) => row.nodeMac),
      ..._editor.config.sources
          .where((s) => s.kind == MatrixSource_Kind.GPIO_EDGE)
          .map((s) => s.nodeMac),
    ];
    return [
      const Divider(height: 32),
      Text('Deployment', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final node in status.nodes.where(
            (node) => relevant.any((mac) => listEquals(mac, node.nodeMac)),
          ))
            Chip(
              avatar: Icon(switch (node.state) {
                MatrixNodeStatus_State.READY => Icons.check_circle_outline,
                MatrixNodeStatus_State.PREPARING => Icons.sync,
                MatrixNodeStatus_State.DEGRADED => Icons.warning_amber_outlined,
                _ => Icons.cloud_off_outlined,
              }, size: 18),
              label: Text(
                '${nodeSuffix(node.nodeMac)} · ${switch (node.state) {
                  MatrixNodeStatus_State.READY => 'Ready',
                  MatrixNodeStatus_State.PREPARING => 'Syncing',
                  MatrixNodeStatus_State.DEGRADED => 'Degraded',
                  _ => 'Offline',
                }}',
              ),
            ),
        ],
      ),
    ];
  }
}
