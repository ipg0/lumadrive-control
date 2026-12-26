import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/layout_editor_controller.dart';
import 'package:lumadrive_control/controllers/setup_controller.dart';
import 'package:lumadrive_control/demo/demo_backend.dart';
import 'package:lumadrive_control/demo/demo_runtime.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/main_demo.dart';
import 'package:lumadrive_control/repositories/setup_progress_store.dart';
import 'package:lumadrive_control/widgets/pages/layout_editor_page.dart';
import 'package:lumadrive_control/widgets/pages/matrix_editor_page.dart';
import 'package:lumadrive_control/widgets/pages/setup_page.dart';

void main() {
  testWidgets(
    'setup sends layout before rules and resumes a draft after leaving and disconnecting',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const DemoApplication(initialEmpty: true));
      Future<void> settleIo() async {
        for (var i = 0; i < 16; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 45)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> tapVisible(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await settleIo();
      }

      await settleIo();
      await tapVisible(find.text('Start setup'));
      expect(find.text('1 of 3 · Find your lights'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SetupPage)),
      );
      final backend = container.read(demoBackendProvider);
      final setup = container.read(
        setupControllerProvider(demoDevice.remoteId),
      );
      await tapVisible(find.text('Flash').first);
      expect(setup.progress.identified.length, 1);
      await tester.scrollUntilVisible(
        find.text('Continue to placement'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tapVisible(find.text('Continue to placement'));
      final layout = tester
          .widget<LayoutEditorPage>(find.byType(LayoutEditorPage))
          .controller!;
      final output = layout.snapshot!.outputs.first;
      layout.place(output);
      layout.assignPosition(outputKey(output), CarPosition.DASH_LEFT);
      await settleIo();
      expect(backend.config.layout, isEmpty);
      await tapVisible(find.text('Send layout and continue'));
      expect(backend.config.layout.length, 1);
      expect(
        find.text('3 of 3 · Choose animations and send rules'),
        findsOneWidget,
      );
      await tapVisible(find.byKey(const ValueKey('add-entry')));
      await tapVisible(find.byKey(const ValueKey('create-entry-animation')));
      await tapVisible(find.byKey(const ValueKey('save-animation')));
      await tapVisible(find.byKey(const ValueKey('save-entry')));
      expect(backend.config.entries, isEmpty);
      await tapVisible(find.text('Finish later'));
      expect(find.text('Resume setup'), findsOneWidget);
      expect(setup.progress.step, SetupStep.scenarios);
      await tapVisible(find.text('Resume setup'));
      final matrix = tester
          .widget<MatrixEditorPage>(find.byType(MatrixEditorPage))
          .controller!;
      expect(matrix.config.entries.length, 1);
      expect(matrix.dirty, isTrue);
      backend.setConnected(false);
      await settleIo();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('apply-matrix')))
            .onPressed,
        isNull,
      );
      await tapVisible(find.text('Reconnect').first);
      expect(matrix.connected, isTrue);
      expect(matrix.dirty, isTrue);
      await tapVisible(find.text('Send rules and finish'));
      expect(setup.progress.complete, isTrue);
      expect(backend.config.entries.length, 1);
      expect(find.text('Your lighting configuration is saved'), findsOneWidget);
      await tapVisible(find.text('Go to Dashboard'));
      expect(find.text('Resume setup'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settleIo();
      await tester.pumpAndSettle();
    },
  );
}
