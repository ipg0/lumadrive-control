import 'package:flutter/material.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';

class ModeEditorDialog extends StatefulWidget {
  const ModeEditorDialog({
    super.key,
    required this.controller,
    this.mode,
    required this.onOpenRule,
  });
  final MatrixEditorController controller;
  final MatrixMode? mode;
  final ValueChanged<MatrixEntry> onOpenRule;
  @override
  State<ModeEditorDialog> createState() => _ModeEditorDialogState();
}

class _ModeEditorDialogState extends State<ModeEditorDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.mode?.name ?? '');
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final active = widget.controller.config.activeModeId == widget.mode!.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete mode from draft?'),
        content: Text(
          active
              ? 'Sending this draft will remove the active mode and switch to Default. The controller stays unchanged until you send.'
              : 'The controller stays unchanged until you send your draft.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep mode'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete mode'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (widget.controller.removeMode(widget.mode!.id)) {
      Navigator.pop(context);
    } else {
      setState(() => _error = widget.controller.error);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final uses = widget.mode == null
          ? <MatrixEntry>[]
          : widget.controller.rulesForMode(widget.mode!.id);
      return AlertDialog(
        title: Text(widget.mode == null ? 'New mode' : 'Edit mode'),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const ValueKey('mode-name'),
                  controller: _name,
                  autofocus: true,
                  maxLength: 32,
                  decoration: const InputDecoration(labelText: 'Mode name'),
                  validator: (value) => widget.controller.modeNameError(
                    value ?? '',
                    excluding: widget.mode?.id,
                  ),
                ),
                const Text(
                  'Done saves to the local draft. Send your changes to update the controller.',
                ),
                if (uses.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Used by ${uses.length} rules. Update these rules before deleting the mode.',
                  ),
                  for (final entry in uses)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(entryTitle(entry)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(context);
                        widget.onOpenRule(entry);
                      },
                    ),
                ],
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          if (widget.mode != null)
            TextButton(
              onPressed: uses.isEmpty && !widget.controller.applying
                  ? _delete
                  : null,
              child: const Text('Delete'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: widget.controller.applying
                ? null
                : () {
                    if (!_form.currentState!.validate()) return;
                    final saved = widget.mode == null
                        ? widget.controller.addMode(_name.text)
                        : widget.controller.renameMode(
                            widget.mode!.id,
                            _name.text,
                          );
                    if (saved) {
                      Navigator.pop(context);
                    } else {
                      setState(() => _error = widget.controller.error);
                    }
                  },
            child: const Text('Done'),
          ),
        ],
      );
    },
  );
}
