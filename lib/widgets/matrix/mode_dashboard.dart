import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';

class ModeDashboard extends ConsumerStatefulWidget {
  const ModeDashboard({super.key, this.allowCreate = true, this.onLoaded});
  final bool allowCreate;
  final ValueChanged<MatrixDocument>? onLoaded;

  @override
  ConsumerState<ModeDashboard> createState() => ModeDashboardState();
}

class ModeDashboardState extends ConsumerState<ModeDashboard> {
  MatrixDocument? _document;
  MatrixConfig? _config;
  bool _busy = false;
  String? _error;
  bool _loading = false;
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) Future.microtask(_load);
    _visible = visible;
  }

  Future<void> refresh() => _load();

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    if (!mounted || _loading) return;
    _loading = true;
    try {
      await ref.read(meshControllerProvider.future);
      if (!mounted) return;
      final document = await ref
          .read(meshControllerProvider.notifier)
          .readCurrentMatrix();
      if (!mounted) return;
      setState(() {
        _document = document;
        _config = MatrixConfig.fromBuffer(document.config);
        _error = null;
      });
      widget.onLoaded?.call(document);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      _loading = false;
    }
  }

  Future<void> _save({int? selected, String? name}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final controller = ref.read(meshControllerProvider.notifier);
      final document = await controller.readMatrix();
      final config = MatrixConfig.fromBuffer(document.config);
      if (name != null) {
        if (config.modes.length >= 32) {
          throw StateError('Up to 32 modes are supported.');
        }
        var id = 1;
        while (config.modes.any((mode) => mode.id == id)) {
          id++;
        }
        config.modes.add(MatrixMode(id: id, name: name));
        selected = id;
      }
      config.activeModeId = selected ?? 0;
      final update = matrixPatch(config)
        ..expectedRevision = document.revision
        ..masterSession = document.masterSession;
      await for (final _ in controller.updateMatrix(update)) {}
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    var entered = '';
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New mode'),
        content: TextField(
          onChanged: (value) => entered = value,
          autofocus: true,
          maxLength: 32,
          decoration: const InputDecoration(labelText: 'Mode name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, entered.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    if (utf8.encode(name).length > 128) {
      setState(() => _error = 'Mode name is too long.');
      return;
    }
    await _save(name: name);
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Mode', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (_error != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          if (_config != null &&
              !widget.allowCreate &&
              _config!.modes.length > 6)
            DropdownButtonFormField<int>(
              initialValue: _config!.activeModeId,
              key: ValueKey('active-mode-${_config!.activeModeId}'),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Active mode'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Default')),
                for (final mode in _config!.modes)
                  DropdownMenuItem(
                    value: mode.id,
                    child: Text(mode.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (id) {
                      if (id != null) _save(selected: id);
                    },
            )
          else if (_config != null)
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final colors = Theme.of(context).colorScheme;
                Widget tile({
                  required Key key,
                  required Widget child,
                  required bool selected,
                  required VoidCallback? onPressed,
                  bool compact = false,
                }) {
                  return ConstrainedBox(
                    key: key,
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                    child: IntrinsicWidth(
                      child: SizedBox(
                        height: 76,
                        child: Semantics(
                          selected: selected,
                          child: OutlinedButton(
                            onPressed: onPressed,
                            style: OutlinedButton.styleFrom(
                              minimumSize: Size(compact ? 44 : 64, 76),
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 6 : 12,
                                vertical: 6,
                              ),
                              foregroundColor: selected
                                  ? colors.onSecondaryContainer
                                  : colors.onSurface,
                              backgroundColor: selected
                                  ? colors.secondaryContainer
                                  : colors.surfaceContainerHigh,
                              side: BorderSide(
                                color: selected
                                    ? colors.secondary
                                    : colors.outlineVariant,
                                width: selected ? 2 : 1,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  );
                }

                Widget mode(int id, String name) => tile(
                  key: ValueKey('mode-button-$id'),
                  selected: _config!.activeModeId == id,
                  onPressed: _busy
                      ? null
                      : () {
                          if (id != _config!.activeModeId) _save(selected: id);
                        },
                  child: Tooltip(
                    message: name,
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                );
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    mode(0, 'Default'),
                    for (final item in _config!.modes) mode(item.id, item.name),
                    if (widget.allowCreate)
                      Tooltip(
                        message: 'Create mode',
                        child: tile(
                          key: const ValueKey('add-mode'),
                          selected: false,
                          compact: true,
                          onPressed: _busy || _config!.modes.length >= 32
                              ? null
                              : _add,
                          child: const Icon(
                            Icons.add,
                            size: 32,
                            semanticLabel: 'Create mode',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          if (!widget.allowCreate) ...[
            const SizedBox(height: 12),
            Text(
              'Edit modes in Scenarios.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_busy || (_document == null && _error == null))
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    ),
  );
}
