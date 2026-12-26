import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/matrix_client.dart';
import 'package:lumadrive_control/widgets/matrix/mode_dashboard.dart';

import 'connection_fakes.dart';
import 'matrix_editor_fakes.dart';

final modeRepository = FakeMatrixEditorRepository();

class ModeTestController extends MeshController {
  @override
  Future<MeshState> build() async => MeshState(
    interopState: MeshInteropState(),
    masterDevice: firstController,
  );
  @override
  Future<MatrixDocument> readCurrentMatrix() => modeRepository.current();
  @override
  Future<MatrixDocument> readMatrix() => modeRepository.read();
  @override
  Stream<MatrixUploadProgress> updateMatrix(MatrixUpdate update) =>
      modeRepository.apply(update);
}

void main() {
  testWidgets(
    'switching shows one spaced progress bar and a Scenarios caption',
    (tester) async {
      final config = editorFixture()
        ..modes.add(MatrixMode(id: 1, name: 'Evening'));
      modeRepository.document = editorDocument(config);
      final gate = Completer<MatrixDocument>();
      addTearDown(() => modeRepository.onRead = null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            meshControllerProvider.overrideWith(ModeTestController.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ModeDashboard(allowCreate: false)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit modes in Scenarios.'), findsOneWidget);
      modeRepository.onRead = () => gate.future;
      await tester.tap(find.byKey(const ValueKey('mode-button-1')));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      final progress = tester.getRect(find.byType(LinearProgressIndicator));
      final buttons = tester.getRect(
        find.byKey(const ValueKey('mode-button-1')),
      );
      final caption = tester.getRect(find.text('Edit modes in Scenarios.'));
      expect(caption.top - buttons.bottom, greaterThanOrEqualTo(12));
      expect(progress.top - caption.bottom, greaterThanOrEqualTo(12));
      modeRepository.onRead = null;
      gate.complete(modeRepository.document);
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('create and switch modes using the saved configuration', (
    tester,
  ) async {
    modeRepository.document = editorDocument();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          meshControllerProvider.overrideWith(ModeTestController.new),
        ],
        child: const MaterialApp(home: Scaffold(body: ModeDashboard())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Default'), findsOneWidget);
    await tester.tap(find.byTooltip('Create mode'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Night');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(modeRepository.applied!.modes.single.name, 'Night');
    expect(modeRepository.applied!.activeModeId, 1);
    expect(find.text('Night'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mode-button-0')));
    await tester.pumpAndSettle();
    expect(modeRepository.applied!.activeModeId, 0);
    expect(modeRepository.applied!.modes.single.name, 'Night');
    expect(find.text('Default'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('launchpad wraps responsively and keeps add last', (
    tester,
  ) async {
    final config = editorFixture()
      ..modes.addAll(
        List.generate(
          5,
          (i) => MatrixMode(
            id: i + 1,
            name: i == 1 ? 'Testmode' : 'Mode ${i + 1}',
          ),
        ),
      )
      ..activeModeId = 2;
    modeRepository.document = editorDocument(config);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(372, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          meshControllerProvider.overrideWith(ModeTestController.new),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Padding(padding: EdgeInsets.all(18), child: ModeDashboard()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Set<double> checkLayout() {
      final card = tester.getRect(find.byType(Card));
      Rect? previous;
      final rows = <double>{};
      for (final key in [
        for (var id = 0; id <= 5; id++) 'mode-button-$id',
        'add-mode',
      ]) {
        final bounds = tester.getRect(find.byKey(ValueKey(key)));
        expect(card.contains(bounds.topLeft), isTrue);
        expect(card.contains(bounds.bottomRight), isTrue);
        expect(bounds.width, greaterThanOrEqualTo(44));
        expect(bounds.height, greaterThanOrEqualTo(44));
        if (previous != null) {
          expect(bounds.overlaps(previous), isFalse);
          if (bounds.top == previous.top) {
            expect(bounds.left, greaterThanOrEqualTo(previous.right + 8));
          } else {
            expect(bounds.top, greaterThanOrEqualTo(previous.bottom + 8));
          }
        }
        rows.add(bounds.top);
        previous = bounds;
      }
      // Short mode names must not leave the final letter on a separate line.
      final label = tester.renderObject<RenderParagraph>(find.text('Testmode'));
      expect(
        label.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 8),
        ),
        hasLength(1),
      );
      return rows;
    }

    final initialRows = checkLayout();
    expect(initialRows.length, greaterThan(1));
    final selected = tester.widget<Semantics>(
      find
          .descendant(
            of: find.byKey(const ValueKey('mode-button-2')),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(selected.properties.selected, isTrue);
    tester.view.physicalSize = const Size(300, 900);
    await tester.pumpAndSettle();
    expect(checkLayout().length, greaterThanOrEqualTo(initialRows.length));
    tester.view.physicalSize = const Size(600, 900);
    await tester.pumpAndSettle();
    expect(checkLayout().length, lessThanOrEqualTo(initialRows.length));
    expect(tester.takeException(), isNull);
  });
}
