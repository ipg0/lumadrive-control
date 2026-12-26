import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lumadrive_control/controllers/setup_controller.dart';
import 'package:lumadrive_control/repositories/setup_progress_store.dart';

class SetupInvitation extends ConsumerWidget {
  const SetupInvitation({
    super.key,
    required this.owner,
    required this.needsSetup,
  });
  final String owner;
  final bool needsSetup;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(setupControllerProvider(owner));
    void open() => context.push(
      Uri(
        path: '/device/setup',
        queryParameters: {'controller': owner},
      ).toString(),
    );
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final progress = controller.progress;
        final resume = progress.started && !progress.complete;
        if (!needsSetup && !resume) {
          return Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: open,
              icon: const Icon(Icons.checklist),
              label: const Text('Setup guide'),
            ),
          );
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  resume ? 'Continue lighting setup' : 'Set up your lighting',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  resume
                      ? switch (progress.step) {
                          SetupStep.identify =>
                            'Find your lights by flashing each output.',
                          SetupStep.layout =>
                            'Place your lights, then send the layout.',
                          SetupStep.scenarios =>
                            'Choose animations, then send your lighting rules.',
                          SetupStep.complete => 'Your setup is complete.',
                        }
                      : 'Find each output, place it on the car, then choose your animations. You can finish later.',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: open,
                  child: Text(resume ? 'Resume setup' : 'Start setup'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
