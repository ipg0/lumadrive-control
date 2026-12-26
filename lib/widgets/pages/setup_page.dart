import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/controllers/draft_persistence.dart';
import 'package:lumadrive_control/controllers/layout_editor_controller.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/controllers/setup_controller.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/repositories/layout_repository.dart';
import 'package:lumadrive_control/repositories/matrix_editor_repository.dart';
import 'package:lumadrive_control/repositories/setup_progress_store.dart';
import 'package:lumadrive_control/widgets/pages/layout_editor_page.dart';
import 'package:lumadrive_control/widgets/pages/matrix_editor_page.dart';

/// A guide around the normal editors: no second configuration model or upload path.
class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({super.key, required this.controllerId});
  final String controllerId;
  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  late final SetupController _setup;
  late final LayoutEditorController _layout;
  MatrixEditorController? _matrix;
  bool _loading = true;
  bool _resumeBlocked = false;
  String? _error;
  bool _available() {
    if (!mounted) return false;
    final connection = ref.read(bleControllerProvider);
    return connection is BleConnected &&
        connection.device.remoteId == widget.controllerId;
  }

  @override
  void initState() {
    super.initState();
    _setup = ref.read(setupControllerProvider(widget.controllerId));
    _layout = LayoutEditorController(
      store: ref.read(layoutDraftStoreProvider(widget.controllerId)),
      repository: ConnectedLayoutRepository(
        isAvailable: _available,
        readLayout: () =>
            ref.read(meshControllerProvider.notifier).readLayout(),
        getStatus: () =>
            ref.read(meshControllerProvider.notifier).getMatrixStatus(),
        uploadLayout: (value) =>
            ref.read(meshControllerProvider.notifier).uploadLayout(value),
        identifyOutput: (token, index, length, reversed) => ref
            .read(meshControllerProvider.notifier)
            .identifyOutput(
              token,
              index,
              pixelCount: length,
              reversed: reversed,
            ),
      ),
    );
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    var restored = true;
    await _setup.ready;
    if (!mounted) return;
    await _layout.initialize();
    if (!mounted) return;
    if (!_setup.progress.started) await _setup.moveTo(SetupStep.identify);
    if (!mounted) return;
    if (_setup.progress.step == SetupStep.scenarios ||
        _setup.progress.complete) {
      // Scenarios can only use the controller's already-sent physical layout.
      if (_layout.dirty || (_layout.snapshot?.layout.isEmpty ?? true)) {
        restored = await _setup.moveTo(SetupStep.layout);
      } else {
        await _loadMatrix();
        if (mounted &&
            _setup.progress.complete &&
            (_matrix!.document == null ||
                _matrix!.config.entries.isEmpty ||
                _matrix!.dirty ||
                _matrix!.document?.persisted != true)) {
          restored = await _setup.moveTo(SetupStep.scenarios);
        }
      }
    }
    if (!mounted) return;
    _layout.setActive(
      _setup.progress.step != SetupStep.scenarios && !_setup.progress.complete,
    );
    if (_setup.progress.complete) _matrix?.setActive(false);
    setState(() {
      _resumeBlocked = !restored;
      _loading = false;
    });
  }

  Future<void> _loadMatrix() async {
    _matrix ??= MatrixEditorController(
      store: ref.read(matrixDraftStoreProvider(widget.controllerId)),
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
    await _matrix!.initialize();
    if (mounted) _matrix!.setActive(true);
  }

  Future<void> _move(SetupStep step) async {
    if (_loading || _setup.saving) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final moved = await _setup.moveTo(step);
    if (!mounted) return;
    if (moved) {
      _layout.setActive(step == SetupStep.identify || step == SetupStep.layout);
      if (step == SetupStep.scenarios) {
        await _loadMatrix();
      } else {
        _matrix?.setActive(false);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _finishLater() async {
    await _layout.flush();
    await _matrix?.flush();
    if (!mounted) return;
    if (_layout.draftPersistence.state == DraftSaveState.failed ||
        _matrix?.draftPersistence.state == DraftSaveState.failed) {
      setState(
        () => _error = 'Could not save your draft. Retry before leaving.',
      );
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        Uri(
          path: '/device',
          queryParameters: {'controller': widget.controllerId},
        ).toString(),
      );
    }
  }

  @override
  void dispose() {
    _layout.dispose();
    _matrix?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bleControllerProvider, (_, connection) {
      final available =
          connection is BleConnected &&
          connection.device.remoteId == widget.controllerId;
      _layout.connectionChanged(available);
      _matrix?.connectionChanged(available);
    });
    _layout.nodeNames =
        ref.watch(nodeNamesProvider(widget.controllerId)).value ?? const {};
    return ListenableBuilder(
      listenable: Listenable.merge([_setup, _layout, ?_matrix]),
      builder: (context, _) {
        final step = _setup.progress.step;
        final busy =
            _loading ||
            _setup.saving ||
            _layout.applying ||
            (_matrix?.applying ?? false);
        final formOpen = _matrix?.editing ?? false;
        return PopScope(
          canPop: !busy,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            appBar: AppBar(
              title: const Text('Lighting setup'),
              automaticallyImplyLeading: false,
              actions: [
                TextButton(
                  onPressed: busy || formOpen ? null : _finishLater,
                  child: Text(
                    step == SetupStep.complete ? 'Close' : 'Finish later',
                  ),
                ),
              ],
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _resumeBlocked
                            ? 'Review saved setup'
                            : switch (step) {
                                SetupStep.identify =>
                                  '1 of 3 · Find your lights',
                                SetupStep.layout =>
                                  '2 of 3 · Place and send the layout',
                                SetupStep.scenarios =>
                                  '3 of 3 · Choose animations and send rules',
                                SetupStep.complete => 'Setup complete',
                              },
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: step.index / 3),
                      if (_setup.error != null || _error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _error ?? _setup.error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      if (!_available())
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Offline · drafts stay on this phone',
                              ),
                            ),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => ref
                                        .read(bleControllerProvider.notifier)
                                        .connectDevice(
                                          ref
                                                  .read(bleControllerProvider)
                                                  .device ??
                                              BleDevice(
                                                remoteId: widget.controllerId,
                                                advName: 'Controller',
                                              ),
                                        ),
                              child: const Text('Reconnect'),
                            ),
                          ],
                        ),
                      if (step != SetupStep.identify &&
                          step != SetupStep.complete)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: busy || formOpen
                                ? null
                                : () => _move(SetupStep.values[step.index - 1]),
                            child: const Text('Previous step'),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _resumeBlocked
                      ? Center(
                          child: FilledButton(
                            onPressed: () {
                              setState(() => _loading = true);
                              unawaited(_initialize());
                            },
                            child: const Text('Retry restoring setup'),
                          ),
                        )
                      : switch (step) {
                          SetupStep.identify => _identify(),
                          SetupStep.layout => LayoutEditorPage(
                            controller: _layout,
                            controllerId: widget.controllerId,
                            embedded: true,
                            onSent: () => _move(SetupStep.scenarios),
                          ),
                          SetupStep.scenarios => MatrixEditorPage(
                            controller: _matrix,
                            controllerId: widget.controllerId,
                            embedded: true,
                            onSent: () => _move(SetupStep.complete),
                          ),
                          SetupStep.complete => _complete(),
                        },
                ),
                if (!_loading &&
                    step == SetupStep.layout &&
                    !_layout.dirty &&
                    _layout.layout.isNotEmpty)
                  _continueButton(
                    'Keep current layout',
                    busy ? null : () => _move(SetupStep.scenarios),
                  ),
                if (!_loading &&
                    step == SetupStep.scenarios &&
                    !formOpen &&
                    _matrix?.dirty == false &&
                    (_matrix?.config.entries.isNotEmpty ?? false))
                  _continueButton(
                    'Keep current rules and finish',
                    busy ||
                            _matrix?.connected != true ||
                            _matrix?.document?.persisted != true
                        ? null
                        : () => _move(SetupStep.complete),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _continueButton(String label, VoidCallback? onPressed) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(onPressed: onPressed, child: Text(label)),
      ),
    ),
  );
  Widget _identify() {
    final outputs =
        _layout.snapshot?.outputs.where((output) => output.known).toList() ??
        [];
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Text(
                'Flash each output to find it in the car. These checks are optional; no configuration is replaced.',
              ),
              const SizedBox(height: 12),
              if (_layout.error != null) Text(_layout.error!),
              if (outputs.isEmpty)
                const Text(
                  'Waiting for output details. Connect the controller and refresh.',
                ),
              for (final output in outputs)
                Card(
                  child: ListTile(
                    title: Text(_layout.outputTitle(output)),
                    subtitle: Text(
                      '${output.pixelCount} ${output.pixelCount == 1 ? 'LED' : 'LEDs'} · ${output.online ? 'Online' : 'Offline'}',
                    ),
                    leading: Icon(
                      _setup.progress.identified.contains(outputKey(output))
                          ? Icons.check_circle_outline
                          : Icons.lightbulb_outline,
                    ),
                    trailing: TextButton(
                      onPressed:
                          _layout.busy ||
                              _setup.saving ||
                              !output.online ||
                              !output.ready
                          ? null
                          : () async {
                              await _layout.identify(outputKey(output));
                              if (mounted &&
                                  _layout.error == null &&
                                  _layout.connected) {
                                await _setup.markIdentified(outputKey(output));
                              }
                            },
                      child: const Text('Flash'),
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: _layout.busy ? null : _layout.refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh outputs'),
              ),
            ],
          ),
        ),
        _continueButton(
          _setup.progress.identified.isEmpty
              ? 'Skip checks and place lights'
              : 'Continue to placement',
          outputs.isEmpty || _setup.saving || _layout.busy
              ? null
              : () => _move(SetupStep.layout),
        ),
      ],
    );
  }

  Widget _complete() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      const Icon(Icons.check_circle_outline, size: 48),
      const SizedBox(height: 16),
      Text(
        'Your lighting configuration is saved',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      const Text(
        'Switch modes on Dashboard. Some nodes may still be syncing; check Devices for their status.',
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => context.go(
          Uri(
            path: '/device',
            queryParameters: {'controller': widget.controllerId},
          ).toString(),
        ),
        child: const Text('Go to Dashboard'),
      ),
      TextButton(
        onPressed: () => _move(SetupStep.identify),
        child: const Text('Review setup'),
      ),
    ],
  );
}
