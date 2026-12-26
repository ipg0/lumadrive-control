import 'package:fixnum/fixnum.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/demo/demo_backend.dart';
import 'package:lumadrive_control/demo/demo_runtime.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/main_demo.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/repositories/firmware_release_repository.dart';
import 'package:lumadrive_control/repositories/layout_repository.dart';
import 'package:lumadrive_control/repositories/matrix_editor_repository.dart';
import 'package:lumadrive_control/repositories/matrix_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late DemoBackend backend;
  late BleRepository repository;
  late BleService service;

  Future<void> connect() async {
    await container
        .read(bleControllerProvider.notifier)
        .connectDevice(demoDevice);
    expect(container.read(bleControllerProvider), isA<BleConnected>());
    service = (container.read(
      bleControllerProvider,
    ) as BleConnected).lumadriveService;
    await container.read(meshControllerProvider.future);
  }

  setUp(() {
    container = ProviderContainer(overrides: demoOverrides());
    backend = container.read(demoBackendProvider);
    repository = container.read(bleRepositoryProvider);
  });
  tearDown(() => container.dispose());

  test('real connection controller scans, connects, loses link and reconnects without plugins', () async {
    final controller = container.read(bleControllerProvider.notifier);
    await controller.startScan();
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final scan = container.read(bleControllerProvider) as BleScanning;
    expect(scan.foundDevices, contains(demoDevice));
    await connect();
    backend.setConnected(false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(bleControllerProvider), isA<BleError>());
    await connect();
    await controller.disconnect();
    expect(container.read(bleControllerProvider), isA<BleIdle>());
  });

  test(
    'layout and matrix writes share state and preserve each other',
    () async {
      await connect();
      final mesh = container.read(meshControllerProvider.notifier);
      final before = await mesh.readLayout();
      final changedLayout = before.snapshot.layout
          .map((row) => row.deepCopy())
          .toList();
      changedLayout.first.name = 'Edited dashboard';
      changedLayout.first.to = 90;
      await mesh
          .uploadLayout(
            LayoutUpdate(
              expectedRevision: before.snapshot.revision,
              masterSession: before.snapshot.masterSession,
              layout: changedLayout,
              centerIndex: 42,
            ),
          )
          .drain<void>();
      final document = await mesh.readMatrix();
      final config = MatrixConfig.fromBuffer(document.config);
      expect(config.layout.first.name, 'Edited dashboard');
      expect(config.centerIndex, 42);
      config.modes.add(MatrixMode(id: 3, name: 'Test mode'));
      await mesh
          .updateMatrix(
            MatrixUpdate(
              expectedRevision: document.revision,
              masterSession: document.masterSession,
              effects: config.effects,
              sources: config.sources,
              conditions: config.conditions,
              entries: config.entries,
              modes: config.modes,
              activeModeId: 3,
            ),
          )
          .drain<void>();
      final current = MatrixConfig.fromBuffer(
        (await mesh.readCurrentMatrix()).config,
      );
      expect(current.activeModeId, 3);
      expect(current.layout.first.name, 'Edited dashboard');
      expect(current.centerIndex, 42);
      final freshLayout = await mesh.readLayout();
      expect(freshLayout.snapshot.revision, document.revision + Int64.ONE);
      expect(freshLayout.snapshot.outputs.first.pixelCount, 90);
      await mesh.identifyOutput(freshLayout.snapshotId, 0);
      expect(backend.identifiedOutput, 0);
      await mesh.previewAnimation(1);
      expect(backend.previewEffectId, 1);
    },
  );

  test(
    'retained tabs serialize concurrent requests on one device channel',
    () async {
      await connect();
      final mesh = container.read(meshControllerProvider.notifier);
      final results = await Future.wait<Object>([
        mesh.readLayout(),
        mesh.readMatrix(),
        mesh.readCurrentMatrix(),
      ]);
      expect(results[0], isA<LayoutReadResult>());
      expect(results[1], isA<MatrixDocument>());
      expect(results[2], isA<MatrixDocument>());
      backend.loadBusyConfiguration();
      final busy = MatrixConfig.fromBuffer((await mesh.readMatrix()).config);
      expect(busy.entries.length, 24);
      expect(busy.modes.length, 24);
      expect(busy.effects.length, 24);
    },
  );

  test(
    'external revisions reject stale edits without losing device state',
    () async {
      await connect();
      final client = repository.matrixClient(service);
      final before = await client.readMatrix();
      backend.externalChange();
      await expectLater(
        client
            .updateMatrix(
              MatrixUpdate(
                expectedRevision: before.revision,
                masterSession: before.masterSession,
              ),
            )
            .drain<void>(),
        throwsA(isA<MatrixUploadException>()),
      );
      expect(backend.config.effects, hasLength(3));
      expect((await client.readMatrix()).revision, before.revision + Int64.ONE);
    },
  );

  test(
    'offline state reaches mesh, inventory, deployment and diagnostics',
    () async {
      await connect();
      backend.setOffline(true);
      await Future<void>.delayed(Duration.zero);
      final mesh = container.read(meshControllerProvider.notifier);
      final node = container
          .read(meshControllerProvider)
          .requireValue
          .interopState
          .nodes
          .last;
      expect(mesh.getNodeOnlineStatus(node), isFalse);
      expect((await mesh.readLayout()).snapshot.outputs.last.online, isFalse);
      expect(
        (await mesh.getMatrixStatus()).nodes.last.state,
        MatrixNodeStatus_State.UNAVAILABLE,
      );
      final diagnostics = repository.diagnosticsClient(service)!;
      addTearDown(diagnostics.close);
      final summary = await diagnostics.request(
        demoMasterMac,
        DiagnosticRequest_Operation.FULL,
      );
      expect(
        DiagnosticSnapshot.fromBuffer(summary.bytes).firmwareVersion,
        '0.1.0-demo',
      );
      final events = await diagnostics.request(
        demoMasterMac,
        DiagnosticRequest_Operation.EVENTS,
      );
      expect(DiagnosticEvents.fromBuffer(events.bytes).events, isNotEmpty);
      await expectLater(
        diagnostics.request(
          demoNodeMacs.last,
          DiagnosticRequest_Operation.SUMMARY,
        ),
        throwsException,
      );
    },
  );

  test(
    'firmware release and full fleet OTA work offline and simulate failures',
    () async {
      await connect();
      final releases = container.read(firmwareReleaseRepositoryProvider);
      final image = await releases.download(await releases.latest());
      final ota = repository.otaClient(service);
      backend.failNextOta = true;
      await expectLater(
        ota.uploadAll(image, demoNodeMacs).drain<void>(),
        throwsException,
      );
      final progress = await ota.uploadAll(image, demoNodeMacs).toList();
      expect(progress.last.completed, isTrue);
      expect(progress.last.overall, 1);
      expect(backend.firmwareVersion, '0.2.0-demo');
      expect(backend.nodeVersions.values, everyElement('0.2.0-demo'));
      final document = await repository.matrixClient(service).readMatrix();
      expect(
        document.nodes.map((node) => node.firmwareVersion),
        everyElement('0.2.0-demo'),
      );
    },
  );

  test('device failures and disconnects leave unapplied data intact', () async {
    await connect();
    final client = repository.matrixClient(service);
    backend.failNextOperation = true;
    await expectLater(client.readMatrix(), throwsStateError);
    expect((await client.readMatrix()).revision, Int64.ONE);
    final read = client.readMatrix();
    backend.setConnected(false);
    await expectLater(read, throwsStateError);
    expect(backend.revision, Int64.ONE);
  });

  test(
    'demo stores copy drafts and new scopes start with independent data',
    () async {
      final store = container.read(
        matrixDraftStoreProvider(demoDevice.remoteId),
      );
      final draft = MatrixDraft(backend.document, backend.config.deepCopy());
      await store.save(draft);
      draft.config.effects.clear();
      final copy = (await store.read())!;
      expect(copy.config.effects, hasLength(3));
      copy.config.effects.clear();
      expect((await store.read())!.config.effects, hasLength(3));
      final layoutStore = container.read(
        layoutDraftStoreProvider(demoDevice.remoteId),
      );
      await layoutStore.save(
        SavedLayoutDraft(
          backend.layout,
          backend.config.layout.map((row) => row.deepCopy()).toList(),
        ),
      );
      expect((await layoutStore.read())!.layout, hasLength(3));
      final db = container.read(databaseRepositoryProvider);
      await db.setNodeName(demoDevice.remoteId, 'test', 'Demo only');
      await container.read(databaseProvider).close();
      final fresh = ProviderContainer(overrides: demoOverrides(empty: true));
      addTearDown(fresh.dispose);
      expect(fresh.read(demoBackendProvider).config.effects, isEmpty);
      expect(
        await fresh.read(matrixDraftStoreProvider(demoDevice.remoteId)).read(),
        isNull,
      );
      expect(
        await fresh
            .read(databaseRepositoryProvider)
            .watchNodeNames(demoDevice.remoteId)
            .first,
        isEmpty,
      );
    },
  );

  testWidgets(
    'demo boots ordinary UI at phone width and resets editor sessions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const DemoApplication());
      Future<void> settleIo() async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 70)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settleIo();
      expect(find.text('DEMO'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.text('Scenarios').last);
      await settleIo();
      await tester.scrollUntilVisible(
        find.text('Ambient lighting'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Ambient lighting'), findsOneWidget);
      await tester.tap(find.byTooltip('Demo developer controls'));
      await tester.pump();
      await tester.ensureVisible(find.text('Empty configuration'));
      await tester.tap(find.text('Empty configuration'));
      await settleIo();
      expect(
        find.byType(NavigationBar),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .join(' | '),
      );
      await tester.tap(find.text('Scenarios').last);
      await settleIo();
      await tester.scrollUntilVisible(
        find.text('No rules yet'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('No rules yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settleIo();
      await tester.pumpAndSettle();
    },
  );
}
