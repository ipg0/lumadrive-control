import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';

import 'matrix_editor_fakes.dart';

void main() {
  late MatrixEditorController editor;
  late FakeMatrixEditorRepository repository;
  setUp(() async {
    final config = editorFixture()
      ..modes.addAll([
        MatrixMode(id: 1, name: 'Day'),
        MatrixMode(id: 2, name: 'Night'),
      ])
      ..activeModeId = 1;
    repository = FakeMatrixEditorRepository()
      ..document = editorDocument(config);
    editor = MatrixEditorController(
      repository: repository,
      store: MemoryMatrixStore(),
      pollInterval: Duration.zero,
    );
    await editor.initialize();
  });
  tearDown(() => editor.dispose());
  test('local additions and renames survive background refresh and a disjoint active mode switch', () async {
    expect(editor.addMode('Welcome'), isTrue);
    expect(editor.renameMode(1, 'Evening'), isTrue);
    await editor.refresh();
    expect(editor.config.modes.map((mode) => mode.name), [
      'Evening',
      'Night',
      'Welcome',
    ]);
    final remote = MatrixConfig.fromBuffer(repository.document.config)
      ..activeModeId = 2;
    repository.document
      ..config = remote.writeToBuffer()
      ..revision += Int64.ONE;
    await editor.refresh();
    expect(editor.conflict, isFalse);
    expect(editor.config.activeModeId, 2);
    expect(editor.config.modes.first.name, 'Evening');
    expect(editor.config.modes.last.name, 'Welcome');
  });
  test(
    'incompatible remote rename keeps the local mode and revision fence',
    () async {
      editor.renameMode(1, 'My local name');
      final revision = editor.document!.revision;
      final remote = MatrixConfig.fromBuffer(repository.document.config);
      remote.modes.first.name = 'Another phone';
      repository.document
        ..config = remote.writeToBuffer()
        ..revision += Int64.ONE;
      await editor.refresh();
      expect(editor.conflict, isTrue);
      expect(editor.config.modes.first.name, 'My local name');
      expect(editor.document!.revision, revision);
    },
  );
  test('mode dependencies include nested and inverted conditions', () {
    editor.config.conditions.addAll([
      MatrixCondition(id: 2, kind: MatrixCondition_Kind.MODE, modeId: 1),
      MatrixCondition(
        id: 3,
        kind: MatrixCondition_Kind.MODE,
        modeId: 2,
        inverted: true,
      ),
      MatrixCondition(
        id: 4,
        kind: MatrixCondition_Kind.AND,
        leftId: 2,
        rightId: 3,
      ),
    ]);
    editor.config.entries.single.conditionId = 4;
    expect(editor.rulesForMode(1).single.id, 1);
    expect(editor.rulesForMode(2).single.id, 1);
    expect(editor.removeMode(2), isFalse);
    expect(editor.config.modes, hasLength(2));
    expect(editor.renameMode(2, 'day'), isFalse);
    expect(editor.renameMode(2, 'Welcome'), isTrue);
    expect(editor.config.entries.single.conditionId, 4);
    expect(editor.validationError, isNull);
  });
  test('removing an unused active mode cleans only orphan conditions', () {
    editor.config.conditions.addAll([
      MatrixCondition(id: 2, kind: MatrixCondition_Kind.MODE, modeId: 1),
      MatrixCondition(
        id: 3,
        kind: MatrixCondition_Kind.OR,
        leftId: 2,
        rightId: 1,
      ),
    ]);
    expect(editor.removeMode(1), isTrue);
    expect(editor.config.activeModeId, 0);
    expect(editor.config.conditions.map((condition) => condition.id), [1]);
    expect(editor.validationError, isNull);
    expect(MatrixConfig.fromBuffer(repository.document.config).activeModeId, 1);
  });
}
