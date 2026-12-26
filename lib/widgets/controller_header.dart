import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';

class ControllerTitle extends ConsumerWidget {
  const ControllerTitle(this.section, {super.key});
  final String section;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(bleControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(section, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (MediaQuery.textScalerOf(context).scale(1) <= 1.3)
          Text(
            '${connection.deviceName ?? 'Controller'} · ${connection is BleConnected ? 'Connected' : 'Offline'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
      ],
    );
  }
}

class ControllerMenu extends ConsumerWidget {
  const ControllerMenu({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<String>(
    tooltip: 'Controller options',
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'switch', child: Text('Switch controller')),
      PopupMenuItem(value: 'disconnect', child: Text('Disconnect')),
    ],
    onSelected: (_) async {
      await ref.read(bleControllerProvider.notifier).disconnect();
      if (context.mounted) context.go('/');
    },
  );
}
