import 'package:flutter/material.dart';
import 'package:lumadrive_control/controllers/draft_persistence.dart';

/// Shared, persistent feedback for both configuration editors.
class EditorStatusBar extends StatelessWidget {
  const EditorStatusBar({
    super.key,
    required this.saveState,
    required this.dirty,
    required this.connected,
    required this.sending,
    required this.canSend,
    required this.onSend,
    required this.onRetrySave,
    required this.sendKey,
    this.progress,
    this.syncMessage,
    this.conflict = false,
    this.persisted = true,
    this.sendLabel = 'Send to controller',
  });
  final DraftSaveState saveState;
  final bool dirty, connected, sending, canSend, conflict, persisted;
  final VoidCallback onSend, onRetrySave;
  final Key sendKey;
  final double? progress;
  final String? syncMessage;
  final String sendLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final failed = saveState == DraftSaveState.failed;
    final saving =
        saveState == DraftSaveState.pending ||
        saveState == DraftSaveState.saving;
    final title = failed
        ? 'Could not save on this phone'
        : saving
        ? 'Saving on this phone…'
        : dirty
        ? 'Changes saved on this phone'
        : persisted
        ? 'Saved on controller'
        : 'Active on controller · not saved to flash';
    final detail = sending
        ? 'Sending configuration…'
        : conflict
        ? 'Controller changed. Your draft is kept.'
        : !connected
        ? 'Offline · reconnect to send'
        : dirty
        ? 'Send to update your lights'
        : syncMessage;
    final status = Semantics(
      liveRegion: failed || sending,
      child: Row(
        children: [
          Icon(
            failed || conflict
                ? Icons.error_outline
                : !connected
                ? Icons.cloud_off_outlined
                : sending || saving
                ? Icons.sync
                : dirty || !persisted
                ? Icons.save_outlined
                : Icons.check_circle_outline,
            size: 20,
            color: failed ? colors.error : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: failed ? colors.error : colors.onSurface,
                  ),
                ),
                if (detail != null)
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final action = failed
        ? OutlinedButton(
            onPressed: onRetrySave,
            child: const Text('Retry saving'),
          )
        : FilledButton(
            key: sendKey,
            onPressed: canSend && !sending ? onSend : null,
            child: Text(sending ? 'Sending…' : sendLabel),
          );
    return Material(
      color: colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.outlineVariant),
            bottom: BorderSide(color: colors.outlineVariant),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sending) ...[
                  LinearProgressIndicator(
                    value: progress == 1 ? null : progress,
                  ),
                  const SizedBox(height: 12),
                ],
                LayoutBuilder(
                  builder: (context, box) => !dirty && !sending && !failed
                      ? Align(alignment: Alignment.centerLeft, child: status)
                      : box.maxWidth < 560 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.3
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [status, const SizedBox(height: 8), action],
                        )
                      : Row(
                          children: [
                            Expanded(child: status),
                            const SizedBox(width: 16),
                            action,
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> confirmLoadController(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace this draft?'),
        content: const Text(
          'Load the configuration from the controller and replace this local draft. Keep your draft if you still need these changes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep draft'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Load from controller'),
          ),
        ],
      ),
    ) ??
    false;
