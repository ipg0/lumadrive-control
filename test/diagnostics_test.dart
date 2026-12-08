import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/diagnostics_controller.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/data/database.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/repositories/diagnostics_client.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/widgets/diagnostics_panel.dart';

import 'connection_fakes.dart';

class FragmentTransport implements DiagnosticsTransport {
  final List<int> body;
  List<int>? previousBody, _responseBody;
  DiagnosticRequest? query;
  bool corrupt = false, pending = false;
  final List<List<int>> writes = [];
  FragmentTransport(this.body);
  @override
  Future<void> write(List<int> bytes) async {
    writes.add(bytes);
    query = DiagnosticRequest.fromBuffer(bytes);
    if (query!.operation != DiagnosticRequest_Operation.CHUNK) {
      _responseBody =
          query!.operation == DiagnosticRequest_Operation.PREVIOUS_SUMMARY
          ? previousBody ?? body
          : body;
    }
    expect(bytes.length, lessThanOrEqualTo(20));
  }

  @override
  Future<List<int>> read() async {
    final q = query!;
    final body = _responseBody ?? this.body;
    if (pending) {
      return DiagnosticResponse(
        requestId: q.requestId,
        status: DiagnosticResponse_Status.PENDING,
      ).writeToBuffer();
    }
    final offset = q.operation == DiagnosticRequest_Operation.CHUNK
        ? q.cursor
        : 0;
    final end = (offset + 31).clamp(0, body.length);
    return DiagnosticResponse(
      requestId: q.requestId,
      status: DiagnosticResponse_Status.OK,
      data: body.sublist(offset, end),
      offset: corrupt ? offset + 1 : offset,
      total: body.length,
      complete: end == body.length,
      cached: true,
      cacheAgeMs: Int64(86400000),
    ).writeToBuffer();
  }
}

class PanelController extends DiagnosticsController {
  @override
  Map<String, NodeDiagnostics> build() => {
    '02:00:00:00:00:01': NodeDiagnostics(
      snapshot: DiagnosticSnapshot(
        bootId: Int64(42),
        uptimeMs: Int64(86400000000),
        firmwareVersion: '0.2.3',
        powerState: 2,
        metrics: [DiagnosticMetric(id: 1, value: Int64(25000))],
      ),
      receivedAt: DateTime.utc(2020),
      cached: true,
      error: 'Offline; cached snapshot',
    ),
  };
  @override
  Future<void> loadDetails(String mac) async {}
}

class ArchiveMeshController extends MeshController {
  @override
  Future<MeshState> build() async => MeshState(
    interopState: MeshInteropState(),
    masterDevice: firstController,
  );
  @override
  Future<MatrixStatus> getMatrixStatus() async =>
      MatrixStatus(masterMac: [2, 0, 0, 0, 0, 1]);
}

class ArchiveRepository extends Fake implements BleRepository {
  final DiagnosticsClient client;
  ArchiveRepository(this.client);
  @override
  DiagnosticsClient diagnosticsClient(BleService service) => client;
}

void main() {
  test('diagnostic freshness uses monotonic receipt time instead of phone wall clock', () {
    final data = NodeDiagnostics(
      snapshot: DiagnosticSnapshot(schemaVersion: 1),
      receivedAt: DateTime.utc(2100),
      receivedTickMs: NodeDiagnostics.monotonicNowMs,
      sourceAgeMs: 1200,
    );
    expect(data.ageMs, inInclusiveRange(1200, 2200));
    expect(data.stale, isFalse);
    final details = NodeDiagnostics(
      snapshot: DiagnosticSnapshot(bootId: Int64(9), uptimeMs: Int64(200000)),
      fullSnapshot: DiagnosticSnapshot(
        bootId: Int64(9),
        uptimeMs: Int64(100000),
      ),
      receivedAt: DateTime.utc(2100),
      fullReceivedAt: DateTime.utc(2100),
      receivedTickMs: NodeDiagnostics.monotonicNowMs,
      fullReceivedTickMs: NodeDiagnostics.monotonicNowMs,
    );
    expect(details.detailsAgeMs, greaterThanOrEqualTo(100000));
  });
  test(
    'fault boot archives previous context once without fetching full journals',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final transport = FragmentTransport(
        DiagnosticSnapshot(
          schemaVersion: 1,
          bootId: Int64(9),
          master: false,
          resetReason: 3,
          previous: DiagnosticPrevious(
            bootId: Int64(8),
            applicationReason: 4,
            uptimeMs: Int64(90000),
          ),
        ).writeToBuffer(),
      );
      transport.previousBody = DiagnosticSnapshot(
        schemaVersion: 1,
        bootId: Int64(8),
        uptimeMs: Int64(88000),
      ).writeToBuffer();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          bleControllerProvider.overrideWith(TestConnectionController.new),
          meshControllerProvider.overrideWith(ArchiveMeshController.new),
          bleRepositoryProvider.overrideWithValue(
            ArchiveRepository(DiagnosticsClient(transport)),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });
      final controller = container.read(diagnosticsControllerProvider.notifier);
      (container.read(
        bleControllerProvider.notifier,
      ) as TestConnectionController).emit(
        BleConnected(
          firstController,
          lumadriveService: TestBleService('diagnostics'),
        ),
      );
      const mac = '02:00:00:00:00:01';
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (container.read(diagnosticsControllerProvider)[mac]?.fullSnapshot ==
              null &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(
        container
            .read(diagnosticsControllerProvider)[mac]
            ?.fullSnapshot
            ?.previous
            .bootId,
        Int64(8),
      );
      await controller.refresh(mac);
      final operations = transport.writes
          .map((bytes) => DiagnosticRequest.fromBuffer(bytes).operation)
          .toList();
      expect(
        operations.where((op) => op == DiagnosticRequest_Operation.FULL),
        hasLength(1),
      );
      expect(operations, isNot(contains(DiagnosticRequest_Operation.EVENTS)));
      expect(operations, isNot(contains(DiagnosticRequest_Operation.HISTORY)));
      expect(
        operations,
        contains(DiagnosticRequest_Operation.PREVIOUS_SUMMARY),
      );
      expect(
        (await db.readDiagnosticHistory(
          firstController.remoteId,
          mac,
        )).any((r) => r.recordId == 'reset:8'),
        isTrue,
      );
      expect(
        (await db.readDiagnosticHistory(firstController.remoteId, mac)).any(
          (r) =>
              r.recordId == 'boot:8' &&
              r.payload.contains('master_previous_summary'),
        ),
        isTrue,
      );
      (container.read(
        bleControllerProvider.notifier,
      ) as TestConnectionController).emit(const BleIdle());
      expect(container.read(diagnosticsControllerProvider)[mac]?.stale, isTrue);
      expect(
        container.read(diagnosticsControllerProvider)[mac]?.snapshot,
        isNotNull,
      );
    },
  );
  test(
    'disposing before deferred bootstrap does not touch closed providers',
    () async {
      final container = ProviderContainer(
        overrides: [
          bleControllerProvider.overrideWith(TestConnectionController.new),
        ],
      );
      container.read(diagnosticsControllerProvider);
      container.dispose();
      await Future<void>.delayed(Duration.zero);
    },
  );
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in {
      'Roboto': 'DIAGNOSTICS_TEST_FONT',
      'MaterialIcons': 'DIAGNOSTICS_TEST_ICONS',
    }.entries) {
      final path = Platform.environment[font.value];
      if (path == null) continue;
      final loader = FontLoader(font.key)
        ..addFont(File(path).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
  });
  test(
    'JSON keeps full snapshot freshness independent from fresh summaries',
    () {
      final old = DateTime.now().toUtc().subtract(const Duration(days: 1));
      final data = NodeDiagnostics(
        snapshot: DiagnosticSnapshot(
          schemaVersion: 1,
          bootId: Int64(9),
          uptimeMs: Int64(90000),
        ),
        receivedAt: DateTime.now().toUtc(),
        fullSnapshot: DiagnosticSnapshot(
          schemaVersion: 1,
          bootId: Int64(9),
          uptimeMs: Int64(1),
          tasks: [DiagnosticTask(id: 0, mode: 3)],
        ),
        fullReceivedAt: old,
      );
      final json = data.toJson();
      expect(data.ageMs, lessThan(1000));
      expect(data.detailsAgeMs, greaterThanOrEqualTo(86400000));
      expect(json['full_age_ms'], greaterThanOrEqualTo(86400000));
      expect(json['missing_fields'] as List, isNot(contains('tasks')));
      expect(jsonEncode(json), contains('90000'));
      final peer = DiagnosticPeer(
        heartbeatReceived: Int64(7),
        heartbeatAgeMs: Int64(1),
        playbackState: 3,
      );
      final decoded = DiagnosticPeers.fromBuffer(
        DiagnosticPeers(peers: [peer], complete: true).writeToBuffer(),
      ).peers.single;
      expect(decoded.heartbeatAgeMs, Int64(1));
      expect(decoded.playbackState, 3);
      expect(
        decoded.hasBootId(),
        isFalse,
      ); // Working radio does not assert playback/identity.
    },
  );
  test(
    'MTU 23 fragments preserve 1000-day timestamps and cached freshness',
    () async {
      final snapshot = DiagnosticSnapshot(
        bootId: Int64.MAX_VALUE,
        uptimeMs: Int64(86400000000),
        firmwareVersion: 'test',
        metrics: List.generate(
          40,
          (i) => DiagnosticMetric(id: i + 1, value: Int64(i)),
        ),
      );
      final transport = FragmentTransport(snapshot.writeToBuffer());
      final result = await DiagnosticsClient(transport)
          .request([2, 0, 0, 0, 0, 1], DiagnosticRequest_Operation.FULL);
      expect(
        DiagnosticSnapshot.fromBuffer(result.bytes).uptimeMs,
        snapshot.uptimeMs,
      );
      expect(result.cached, isTrue);
      expect(result.cacheAgeMs, 86400000);
      expect(transport.writes.length, greaterThan(1));
    },
  );
  test('rejects malformed offset and bounded pending timeout', () async {
    final transport = FragmentTransport([1, 2, 3])..corrupt = true;
    await expectLater(
      DiagnosticsClient(transport)
          .request([2, 0, 0, 0, 0, 1], DiagnosticRequest_Operation.FULL),
      throwsA(isA<DiagnosticsUnavailable>()),
    );
    transport.corrupt = false;
    transport.pending = true;
    await expectLater(
      DiagnosticsClient(
        transport,
        timeout: const Duration(milliseconds: 10),
      ).request([2, 0, 0, 0, 0, 1], DiagnosticRequest_Operation.FULL),
      throwsA(isA<TimeoutException>()),
    );
  });
  test('closed connection rejects requests', () async {
    final client = DiagnosticsClient(FragmentTransport([]))..close();
    await expectLater(
      client.request([2, 0, 0, 0, 0, 1], DiagnosticRequest_Operation.FULL),
      throwsA(isA<DiagnosticsUnavailable>()),
    );
  });
  test(
    'local history deduplicates, bounds per node and clearing is local',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      for (var i = 0; i < 105; ++i) {
        await db.saveDiagnosticRecord(
          'controller',
          'node',
          'boot:$i',
          jsonEncode({'boot_id': '$i'}),
        );
      }
      await db.saveDiagnosticRecord('controller', 'node', 'boot:104', '{}');
      await db.saveDiagnosticRecord('controller', 'other', 'boot:1', '{}');
      final history = await db.readDiagnosticHistory('controller', 'node');
      expect(history, hasLength(100));
      expect(history.first.recordId, 'boot:104');
      expect(history.first.payload, isNot('{}'));
      await db.clearDiagnosticHistory('controller', 'node');
      expect(await db.readDiagnosticHistory('controller', 'node'), isEmpty);
      expect(
        await db.readDiagnosticHistory('controller', 'other'),
        hasLength(1),
      );
    },
  );
  testWidgets(
    'existing node details retain stale values and unknown fields on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            diagnosticsControllerProvider.overrideWith(PanelController.new),
          ],
          child: const MaterialApp(
            home: RepaintBoundary(
              key: ValueKey('diagnostics-capture'),
              child: Scaffold(
                body: DiagnosticsPanel(
                  mac: '02:00:00:00:00:01',
                  controllerId: 'controller',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline; cached snapshot'), findsOneWidget);
      expect(find.textContaining('1000d'), findsOneWidget);
      expect(find.textContaining('Stale'), findsOneWidget);
      expect(
        find.text('Export node JSON'),
        findsNothing,
      ); // icon tooltip, no duplicate primary button.
      expect(tester.takeException(), isNull);
      final path = Platform.environment['DIAGNOSTICS_SCREENSHOT'];
      if (path != null) {
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('diagnostics-capture')),
          );
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(path).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
