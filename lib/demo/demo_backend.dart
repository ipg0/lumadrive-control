import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';

const demoDevice = BleDevice(
  remoteId: '02:00:00:00:00:01',
  advName: 'Lumadrive Demo',
);
const demoMasterMac = [2, 0, 0, 0, 0, 1];
const demoNodeMacs = [
  [2, 0, 0, 0, 0, 2],
  [2, 0, 0, 0, 0, 3],
];

/// Shared device state. All demo transports read and mutate this same model.
class DemoBackend extends ChangeNotifier {
  DemoBackend({bool empty = false}) {
    reset(empty: empty);
    _heartbeat = Timer.periodic(const Duration(seconds: 2), (_) {
      meshChanges.add(mesh);
    });
  }

  final meshChanges = StreamController<MeshInteropState>.broadcast();
  final invalidations = StreamController<List<int>>.broadcast();
  final connections = StreamController<BleConnectionState>.broadcast();
  late final Timer _heartbeat;
  late MatrixConfig config;
  Int64 revision = Int64.ONE;
  final session = Int64(20261225);
  bool connected = false;
  bool nodeOffline = false;
  bool slow = false;
  bool failNextOperation = false;
  bool failNextOta = false;
  int? previewEffectId;
  int? identifiedOutput;
  String firmwareVersion = '0.1.0-demo';
  final Map<String, String> nodeVersions = {};
  final Map<String, int> _stripLengths = {};
  String lastAction = 'Ready';
  int _epoch = 0;

  Duration get latency => Duration(milliseconds: slow ? 700 : 35);
  bool isOnline(List<int> mac) =>
      !nodeOffline || !listEquals(mac, demoNodeMacs.last);

  Future<void> wait({bool consumeFailure = true}) async {
    final epoch = _epoch;
    await Future<void>.delayed(latency);
    if (!connected || epoch != _epoch) {
      throw StateError('Demo controller disconnected');
    }
    if (consumeFailure && failNextOperation) {
      failNextOperation = false;
      notifyListeners();
      throw StateError('Simulated device operation failure');
    }
  }

  void setConnected(bool value) {
    connected = value;
    _epoch++;
    connections.add(
      value ? BleConnectionState.connected : BleConnectionState.disconnected,
    );
    notifyListeners();
  }

  void record(String value) {
    lastAction = value;
    notifyListeners();
  }

  void setOffline(bool value) {
    nodeOffline = value;
    meshChanges.add(mesh);
    changed();
  }

  void changed() {
    invalidations.add([1]);
    notifyListeners();
  }

  void externalChange() {
    config.activeModeId = config.activeModeId == 1 ? 2 : 1;
    revision += Int64.ONE;
    record('Configuration changed outside the app');
    changed();
  }

  void loadBusyConfiguration() {
    config = MatrixConfig(
      schemaVersion: 0,
      layout: config.layout,
      centerIndex: config.hasCenterIndex() ? config.centerIndex : null,
      activeModeId: 1,
      modes: [
        for (var id = 1; id <= 24; id++)
          MatrixMode(id: id, name: 'Rear passenger lighting mode $id'),
      ],
      effects: [
        for (var id = 1; id <= 24; id++)
          MatrixEffect(
            id: id,
            name: 'Ambient lighting palette $id',
            kind: MatrixEffect_Kind.STATIC_COLOR,
            red: id * 10,
            green: 255 - id * 8,
            blue: id * 6,
            alpha: 255,
          ),
      ],
      sources: [MatrixSource(id: 1, kind: MatrixSource_Kind.DEFAULT_STATE)],
      conditions: [MatrixCondition(id: 1, kind: MatrixCondition_Kind.ALWAYS)],
      entries: [
        for (var id = 1; id <= 24; id++)
          MatrixEntry(
            id: id,
            name: 'Passenger lighting layer $id',
            effectId: id,
            sourceId: 1,
            conditionId: 1,
            priority: (id % 3) * 10,
          ),
      ],
    ).deepCopy();
    committed('Busy setup loaded · refresh the view');
  }

  void reset({bool empty = false}) {
    _epoch++;
    revision = Int64.ONE;
    nodeOffline = slow = failNextOperation = failNextOta = false;
    previewEffectId = identifiedOutput = null;
    firmwareVersion = '0.1.0-demo';
    nodeVersions.clear();
    for (final mac in demoNodeMacs) {
      nodeVersions[mac.join(':')] = firmwareVersion;
    }
    _stripLengths.clear();
    final positions = [
      CarPosition.DASH_LEFT,
      CarPosition.FRONT_LEFT_DOOR,
      CarPosition.FRONT_RIGHT_DOOR,
    ];
    config = MatrixConfig(
      schemaVersion: 0,
      layout: empty
          ? []
          : [
              for (var i = 0; i < 3; i++)
                MatrixLayout(
                  nodeMac: i == 0 ? demoMasterMac : demoNodeMacs[i - 1],
                  driver: MatrixDriver.DRIVER_1,
                  from: i * 60,
                  to: (i + 1) * 60,
                  name: ['Dashboard', 'Left door', 'Right door'][i],
                  carPosition: positions[i],
                ),
            ],
      modes: empty
          ? []
          : [
              MatrixMode(id: 1, name: 'Evening'),
              MatrixMode(id: 2, name: 'Welcome'),
            ],
      activeModeId: empty ? 0 : 1,
      effects: empty
          ? []
          : [
              MatrixEffect(
                id: 1,
                name: 'Ocean',
                kind: MatrixEffect_Kind.STATIC_COLOR,
                red: 15,
                green: 160,
                blue: 220,
                alpha: 255,
              ),
              MatrixEffect(
                id: 2,
                name: 'Welcome glow',
                kind: MatrixEffect_Kind.BREATHE,
                red: 255,
                green: 150,
                blue: 70,
                alpha: 255,
                periodMs: 2000,
                durationMs: 6000,
              ),
              MatrixEffect(
                id: 3,
                name: 'Rainbow',
                kind: MatrixEffect_Kind.RAINBOW,
                alpha: 255,
                periodMs: 4000,
                wavelengthPixels: 120,
              ),
            ],
      sources: empty
          ? []
          : [
              MatrixSource(id: 1, kind: MatrixSource_Kind.DEFAULT_STATE),
              MatrixSource(
                id: 2,
                kind: MatrixSource_Kind.GPIO_EDGE,
                nodeMac: demoNodeMacs.first,
                gpio: 18,
                rising: true,
              ),
            ],
      conditions: empty
          ? []
          : [MatrixCondition(id: 1, kind: MatrixCondition_Kind.ALWAYS)],
      entries: empty
          ? []
          : [
              MatrixEntry(
                id: 1,
                name: 'Ambient lighting',
                sourceId: 1,
                effectId: 1,
                conditionId: 1,
                priority: 10,
              ),
              MatrixEntry(
                id: 2,
                name: 'Door opened',
                sourceId: 2,
                effectId: 2,
                conditionId: 1,
                priority: 20,
              ),
            ],
    );
    lastAction = empty ? 'Empty configuration loaded' : 'Demo reset';
    meshChanges.add(mesh);
    changed();
  }

  MeshInteropState get mesh => MeshInteropState(
    nodes: [
      for (final mac in demoNodeMacs)
        MeshInteropNode(
          mac: mac,
          lastSyncedAt: isOnline(mac) ? Int64(100000) : Int64.ZERO,
        ),
    ],
  );

  List<MatrixInputNode> get inputNodes => [
    for (final mac in [demoMasterMac, ...demoNodeMacs])
      MatrixInputNode(
        nodeMac: mac,
        known: true,
        online: isOnline(mac),
        gpios: [18, 19],
        gpioLabels: [
          MatrixGpioLabel(gpio: 18, displayNumber: 1),
          MatrixGpioLabel(gpio: 19, displayNumber: 2),
        ],
        firmwareVersion: nodeVersions[mac.join(':')] ?? firmwareVersion,
      ),
  ];

  MatrixDocument get document => MatrixDocument(
    config: config.writeToBuffer(),
    revision: revision,
    activeRevision: revision,
    masterSession: session,
    masterMac: demoMasterMac,
    persisted: true,
    nodes: inputNodes,
    masterFirmwareVersion: firmwareVersion,
  );

  LayoutSnapshot get layout => LayoutSnapshot(
    masterSession: session,
    revision: revision,
    masterMac: demoMasterMac,
    layout: config.layout.map((row) => row.deepCopy()),
    outputs: [
      for (final mac in [demoMasterMac, ...demoNodeMacs]) ...[
        LayoutOutput(
          nodeMac: mac,
          driver: MatrixDriver.DRIVER_1,
          driverKind: MatrixDriverKind.LED_STRIP,
          pixelCount: _stripLengths[mac.join(':')] ?? 60,
          maxPixelCount: 2048,
          online: isOnline(mac),
          ready: isOnline(mac),
          known: true,
        ),
        for (var index = 0; index < 2; index++)
          LayoutOutput(
            nodeMac: mac,
            driver: MatrixDriver.DRIVER_2,
            driverKind: MatrixDriverKind.RGB_LED_MODULE,
            pixelCount: 1,
            sourceIndex: index,
            online: isOnline(mac),
            ready: isOnline(mac),
            known: true,
          ),
      ],
    ],
    centerIndex: config.hasCenterIndex() ? config.centerIndex : null,
  );

  MatrixStatus status({
    int transferId = 0,
    MatrixStatus_Stage stage = MatrixStatus_Stage.ACTIVE,
    int received = 0,
    String? error,
  }) => MatrixStatus(
    transferId: transferId,
    stage: stage,
    receivedBytes: received,
    revision: revision,
    masterSession: session,
    masterMac: demoMasterMac,
    error: error,
    nodes: [
      for (final mac in [demoMasterMac, ...demoNodeMacs])
        MatrixNodeStatus(
          nodeMac: mac,
          state: isOnline(mac)
              ? MatrixNodeStatus_State.READY
              : MatrixNodeStatus_State.UNAVAILABLE,
        ),
    ],
  );

  void checkRevision(Int64 expected, Int64 expectedSession) {
    if (revision != expected || session != expectedSession) {
      throw StateError(
        'Configuration changed on controller; reload before applying',
      );
    }
  }

  void applyLayout(LayoutUpdate update) {
    checkRevision(update.expectedRevision, update.masterSession);
    config.layout
      ..clear()
      ..addAll(update.layout.map((row) => row.deepCopy()));
    if (update.hasCenterIndex()) {
      config.centerIndex = update.centerIndex;
    } else {
      config.clearCenterIndex();
    }
    committed('Layout saved');
  }

  void applyMatrix(MatrixUpdate update) {
    checkRevision(update.expectedRevision, update.masterSession);
    config = MatrixConfig(
      schemaVersion: 0,
      effects: update.effects,
      sources: update.sources,
      conditions: update.conditions,
      entries: update.entries,
      modes: update.modes,
      activeModeId: update.activeModeId,
      signals: update.signals,
      layout: config.layout,
      centerIndex: config.hasCenterIndex() ? config.centerIndex : null,
    ).deepCopy();
    committed('Matrix saved');
  }

  void committed(String action) {
    for (final row in config.layout) {
      if (row.driver == MatrixDriver.DRIVER_1) {
        _stripLengths[row.nodeMac.join(':')] = (row.to - row.from).abs();
      }
    }
    config.factoryDefault = false;
    revision += Int64.ONE;
    record(action);
    changed();
  }

  @override
  void dispose() {
    connected = false;
    _epoch++;
    _heartbeat.cancel();
    unawaited(meshChanges.close());
    unawaited(invalidations.close());
    unawaited(connections.close());
    super.dispose();
  }
}
