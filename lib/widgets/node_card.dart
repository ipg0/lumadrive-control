import 'package:flutter/material.dart';

/// Keep the address at full width so buttons cannot squeeze it out.
class NodeCard extends StatelessWidget {
  final String title, subtitle;
  final bool online;
  final VoidCallback? onPressed;
  final List<Widget> actions;

  const NodeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.online,
    required this.onPressed,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        alignment: Alignment.centerLeft,
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Semantics(
              label: online ? 'Online' : 'Offline',
              child: Icon(
                Icons.circle,
                color: online ? Colors.greenAccent : Colors.redAccent,
                size: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(260);
                final heading = Text(
                  title,
                  maxLines: stacked ? null : 2,
                  overflow: stacked ? null : TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                );
                final address = Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodyMedium,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: stacked
                      ? [
                          heading,
                          const SizedBox(height: 4),
                          address,
                          Wrap(alignment: WrapAlignment.end, children: actions),
                        ]
                      : [
                          Row(
                            children: [
                              Expanded(child: heading),
                              ...actions,
                            ],
                          ),
                          address,
                        ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
