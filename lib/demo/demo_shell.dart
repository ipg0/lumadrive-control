import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/demo/demo_backend.dart';
import 'package:lumadrive_control/demo/demo_runtime.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/utils/stringify_mac.dart';

class DemoShell extends ConsumerStatefulWidget {
  const DemoShell({super.key, required this.child, required this.onReset});
  final Widget child;
  final ValueChanged<bool> onReset;
  @override
  ConsumerState<DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends ConsumerState<DemoShell> {
  bool _expanded = false;
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final database = ref.read(databaseRepositoryProvider);
    for (final (mac, name) in [
      (demoMasterMac, 'Dashboard controller'),
      (demoNodeMacs.first, 'Left door'),
      (demoNodeMacs.last, 'Right door'),
    ]) {
      await database.setNodeName(
        demoDevice.remoteId,
        macBytesToString(mac),
        name,
      );
      if (!mounted) return;
    }
    await ref.read(bleControllerProvider.notifier).connectDevice(demoDevice);
  }

  Future<void> _reset(bool empty) async {
    if (_resetting) return;
    setState(() => _resetting = true);
    await ref.read(bleControllerProvider.notifier).reset();
    if (!mounted) return;
    // Let scope disposal cancel database watchers before closing the database.
    // Waiting for close here would wait for listeners owned by this live UI.
    widget.onReset(empty);
  }

  @override
  Widget build(BuildContext context) {
    final backend = ref.watch(demoBackendProvider);
    final connection = ref.watch(bleControllerProvider);
    return AbsorbPointer(
      absorbing: _resetting,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: SafeArea(
              bottom: false,
              child: ListenableBuilder(
                listenable: backend,
                builder: (context, _) => Column(
                  children: [
                    SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          const SizedBox(width: 12),
                          const Text(
                            'DEMO',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              backend.lastAction,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Demo developer controls',
                            onPressed: () =>
                                setState(() => _expanded = !_expanded),
                            icon: Icon(
                              _expanded ? Icons.expand_less : Icons.tune,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_expanded)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * .4,
                        ),
                        child: SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Virtual hardware · changes live in memory only',
                                ),
                                SwitchListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Slow connection'),
                                  value: backend.slow,
                                  onChanged: (value) {
                                    backend.slow = value;
                                    backend.record(
                                      value
                                          ? 'Slow connection enabled'
                                          : 'Normal connection',
                                    );
                                  },
                                ),
                                SwitchListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Right door node offline'),
                                  value: backend.nodeOffline,
                                  onChanged: backend.setOffline,
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    TextButton(
                                      onPressed: () {
                                        if (connection is BleConnected ||
                                            connection is BleConnecting) {
                                          backend.setConnected(false);
                                        } else {
                                          unawaited(
                                            ref
                                                .read(
                                                  bleControllerProvider
                                                      .notifier,
                                                )
                                                .connectDevice(demoDevice),
                                          );
                                        }
                                      },
                                      child: Text(
                                        connection is BleConnected ||
                                                connection is BleConnecting
                                            ? 'Drop connection'
                                            : 'Reconnect',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: backend.externalChange,
                                      child: const Text(
                                        'External config change',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        backend.failNextOperation =
                                            !backend.failNextOperation;
                                        backend.record(
                                          backend.failNextOperation
                                              ? 'Next device operation will fail'
                                              : 'Operation failure cleared',
                                        );
                                      },
                                      child: Text(
                                        backend.failNextOperation
                                            ? 'Cancel failure'
                                            : 'Fail next operation',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        backend.failNextOta =
                                            !backend.failNextOta;
                                        backend.record(
                                          backend.failNextOta
                                              ? 'Next OTA will fail'
                                              : 'OTA failure cleared',
                                        );
                                      },
                                      child: Text(
                                        backend.failNextOta
                                            ? 'Cancel OTA failure'
                                            : 'Fail next OTA',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => _reset(true),
                                      child: const Text('Empty configuration'),
                                    ),
                                    TextButton(
                                      onPressed: backend.loadBusyConfiguration,
                                      child: const Text('Load busy setup'),
                                    ),
                                    TextButton(
                                      onPressed: () => _reset(false),
                                      child: const Text('Reset demo'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            // The developer bar above has already consumed the status-bar inset.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}
