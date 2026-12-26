import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';

import 'matrix_editor_fakes.dart';

void main() {
  late MatrixEditorController editor;
  setUp(() async {
    editor = MatrixEditorController(
      repository: FakeMatrixEditorRepository(),
      store: MemoryMatrixStore(),
      pollInterval: Duration.zero,
    );
    await editor.initialize();
  });
  tearDown(() => editor.dispose());

  test('cancel rolls back nested animation and signal edits but keeps older drafts', () async {
    editor.config.entries.single.name = 'Earlier local change';
    editor.beginForm();
    editor.saveSignal(
      SignalGenerator(
        id: 1,
        name: 'Temporary',
        kind: SignalGenerator_Kind.SINE,
        periodMs: 1000,
        amplitude: 1,
      ),
    );
    editor.saveEffect(editor.effect(1)!.deepCopy()..name = 'Cancelled edit');
    await editor.flush();
    expect((await editor.store.read())!.config.signals, isEmpty);
    expect(
      (await editor.store.read())!.config.effects.single.name,
      'Base lighting',
    );
    editor.endForm(discard: true);
    expect(editor.effect(1)!.name, 'Base lighting');
    expect(editor.config.signals, isEmpty);
    expect(editor.config.entries.single.name, 'Earlier local change');
    await editor.flush();
    expect((await editor.store.read())!.config.signals, isEmpty);
  });

  test(
    'cancel after save and test does not roll back a permanent device change',
    () async {
      editor.beginForm();
      editor.saveSignal(
        SignalGenerator(
          id: 1,
          name: 'Unused local signal',
          kind: SignalGenerator_Kind.SINE,
          periodMs: 1000,
          amplitude: 1,
        ),
      );
      await editor.previewEffect(
        editor.effect(1)!.deepCopy()..name = 'Saved and tested',
      );
      editor.endForm(discard: true);
      expect(editor.effect(1)!.name, 'Saved and tested');
      expect(editor.config.signals, isEmpty);
      expect(editor.dirty, isFalse);
    },
  );
}
