import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/widgets/controller_header.dart';
import 'package:lumadrive_control/widgets/matrix/mode_dashboard.dart';
import 'package:lumadrive_control/widgets/layout/lighting_overview.dart';
import 'package:lumadrive_control/widgets/setup_invitation.dart';

class LightPage extends ConsumerStatefulWidget {
  const LightPage({super.key});
  @override
  ConsumerState<LightPage> createState() => _LightPageState();
}

class _LightPageState extends ConsumerState<LightPage> {
  MatrixDocument? _document;
  final _modeKey = GlobalKey<ModeDashboardState>();
  Future<void> _load() async => _modeKey.currentState?.refresh();
  void _open(String path) {
    final owner =
        ref.read(bleControllerProvider).device?.remoteId ??
        GoRouterState.of(context).uri.queryParameters['controller'];
    context.go(
      Uri(
        path: path,
        queryParameters: owner == null ? null : {'controller': owner},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bleControllerProvider, (_, next) {
      if (next is BleConnected) unawaited(_load());
    });
    final config = _document == null
        ? null
        : MatrixConfig.fromBuffer(_document!.config);
    final owner =
        ref.watch(bleControllerProvider).device?.remoteId ??
        GoRouterState.of(context).uri.queryParameters['controller'];
    return Scaffold(
      appBar: AppBar(
        title: const ControllerTitle('Dashboard'),
        actions: const [ControllerMenu()],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            ModeDashboard(
              key: _modeKey,
              allowCreate: false,
              onLoaded: (document) {
                if (mounted) setState(() => _document = document);
              },
            ),
            const SizedBox(height: 16),
            if (config != null) ...[
              Text(
                'Your lighting setup',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '${config.layout.length} placed outputs · ${config.entries.length} rules',
              ),
              const SizedBox(height: 16),
              if (owner != null)
                SetupInvitation(
                  owner: owner,
                  needsSetup: config.layout.isEmpty || config.entries.isEmpty,
                ),
              if (config.layout.isNotEmpty)
                LightingOverview(
                  layout: config.layout,
                  onOpen: () => _open('/device/layout'),
                ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _open('/device/matrix'),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Edit lighting rules'),
            ),
          ],
        ),
      ),
    );
  }
}
