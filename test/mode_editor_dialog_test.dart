import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/matrix_editor_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/widgets/matrix/mode_editor_dialog.dart';

import 'matrix_editor_fakes.dart';

void main() {
  late MatrixEditorController editor;
  late FakeMatrixEditorRepository repository;
  setUp(() async {
    final config = editorFixture()
      ..modes.addAll([
        MatrixMode(id: 1, name: 'Day'),
        MatrixMode(id: 2, name: 'Night'),
      ]);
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

  Future<void> open(
    WidgetTester tester, {
    ValueChanged<MatrixEntry>? onRule,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => ModeEditorDialog(
                  controller: editor,
                  mode: editor.config.modes.first,
                  onOpenRule: onRule ?? (_) {},
                ),
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  testWidgets('rename validates duplicates and Done only changes the draft', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byKey(const ValueKey('mode-name')), 'night');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('A mode with this name already exists.'), findsOneWidget);
    expect(editor.config.modes.first.name, 'Day');
    await tester.enterText(find.byKey(const ValueKey('mode-name')), 'Evening');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(ModeEditorDialog), findsNothing);
    expect(editor.config.modes.first.name, 'Evening');
    expect(editor.dirty, isTrue);
    expect(repository.applied, isNull);
    expect(
      MatrixConfig.fromBuffer(repository.document.config).modes.first.name,
      'Day',
    );
  });

  testWidgets('referenced mode opens its rule and disables deletion', (
    tester,
  ) async {
    editor.config.conditions.add(
      MatrixCondition(id: 2, kind: MatrixCondition_Kind.MODE, modeId: 1),
    );
    editor.config.entries.single.conditionId = 2;
    MatrixEntry? opened;
    await open(tester, onRule: (entry) => opened = entry);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Ambient'));
    await tester.pumpAndSettle();
    expect(opened?.id, 1);
    expect(find.byType(ModeEditorDialog), findsNothing);
    expect(repository.applied, isNull);
  });
}
