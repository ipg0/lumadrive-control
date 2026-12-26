import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/setup_controller.dart';
import 'package:lumadrive_control/repositories/setup_progress_store.dart';

class FailingSetupStore extends MemorySetupProgressStore {
  bool fail = true;
  @override
  Future<void> save(SetupProgress progress) async {
    if (fail) throw StateError('Storage unavailable');
    await super.save(progress);
  }
}

void main() {
  test(
    'setup resumes saved steps and identified outputs after a new session',
    () async {
      final store = MemorySetupProgressStore();
      final controller = SetupController(store);
      await controller.ready;
      await controller.markIdentified('left/1');
      await controller.moveTo(SetupStep.layout);
      controller.dispose();
      final resumed = SetupController(store);
      addTearDown(resumed.dispose);
      // markIdentified must wait for restoration before choosing a step.
      await resumed.markIdentified('right/1');
      expect(resumed.progress.step, SetupStep.layout);
      expect(resumed.progress.identified, {'left/1', 'right/1'});
      await resumed.moveTo(SetupStep.complete);
      expect((await store.read())!.complete, isTrue);
    },
  );
  test('failed progress writes do not advance and can be retried', () async {
    final store = FailingSetupStore();
    final controller = SetupController(store);
    addTearDown(controller.dispose);
    expect(await controller.moveTo(SetupStep.scenarios), isFalse);
    expect(controller.progress.step, SetupStep.identify);
    expect(controller.error, isNotNull);
    store.fail = false;
    expect(await controller.moveTo(SetupStep.scenarios), isTrue);
    expect(controller.error, isNull);
    expect(controller.progress.step, SetupStep.scenarios);
  });
  test('setup is isolated by controller identity', () async {
    final container = ProviderContainer(
      overrides: [
        setupProgressStoreProvider.overrideWith(
          (ref, id) => MemorySetupProgressStore(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(setupControllerProvider('first'))
        .moveTo(SetupStep.layout);
    final second = container.read(setupControllerProvider('second'));
    await second.ready;
    expect(second.progress.started, isFalse);
    expect(second.progress.step, SetupStep.identify);
  });
  test(
    'stored progress rejects unknown steps and malformed output identities',
    () {
      expect(
        () => SetupProgress.fromJson({
          'version': 1,
          'step': 'unknown',
          'started': true,
          'identified': [],
        }),
        throwsFormatException,
      );
      expect(
        () => SetupProgress.fromJson({
          'version': 1,
          'step': 'layout',
          'started': true,
          'identified': [4],
        }),
        throwsFormatException,
      );
      final value = SetupProgress.fromJson(
        const SetupProgress(
          step: SetupStep.layout,
          started: true,
          identified: {'output'},
        ).toJson(),
      );
      expect(value.step, SetupStep.layout);
    },
  );
}
