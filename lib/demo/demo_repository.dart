import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:lumadrive_control/demo/demo_backend.dart';
import 'package:lumadrive_control/demo/demo_transports.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/diagnostics_client.dart';
import 'package:lumadrive_control/repositories/firmware_release_repository.dart';
import 'package:lumadrive_control/repositories/matrix_client.dart';
import 'package:lumadrive_control/repositories/ota_client.dart';

class DemoBleService implements BleService {
  const DemoBleService(this.uuid);
  @override
  final String uuid;
}

/// Overrides every hardware entry point, including cleanup and permissions.
class DemoBleRepository extends BleRepository {
  DemoBleRepository(this.backend);
  final DemoBackend backend;
  final _results = StreamController<List<BleScanResult>>.broadcast();
  final _scanStates = StreamController<bool>.broadcast();
  Timer? _scanTimer;
  bool _scanning = false;
  bool _closed = false;

  @override
  Stream<BleAdapterState> get adapterState async* {
    yield BleAdapterState.on;
  }

  @override
  Stream<List<BleScanResult>> get onScanResults => _results.stream;
  @override
  Stream<bool> get scanning async* {
    yield _scanning;
    yield* _scanStates.stream;
  }

  @override
  Future<bool> requestPermissions() async => true;
  @override
  Future<void> turnOnBluetooth() async {}
  @override
  Future<BleAdapterState> waitForAdapterOn({
    Duration timeout = const Duration(seconds: 10),
  }) async => BleAdapterState.on;

  @override
  Future<void> startScan() async {
    if (_closed) return;
    _scanTimer?.cancel();
    _scanning = true;
    _scanStates.add(true);
    _scanTimer = Timer(const Duration(milliseconds: 400), () {
      _results.add([const BleScanResult(demoDevice)]);
      _scanTimer = Timer(const Duration(seconds: 2), () => stopScan());
    });
  }

  @override
  Future<void> stopScan() async {
    _scanTimer?.cancel();
    _scanning = false;
    if (!_closed) _scanStates.add(false);
  }

  @override
  Stream<BleConnectionState> connectionState(BleDevice device) async* {
    yield backend.connected
        ? BleConnectionState.connected
        : BleConnectionState.disconnected;
    yield* backend.connections.stream;
  }

  @override
  BleDevice deviceFromId(String remoteId, {String? advName}) =>
      BleDevice(remoteId: remoteId, advName: advName ?? demoDevice.advName);
  @override
  Future<void> connect(BleDevice device, {required Duration timeout}) async {
    if (device.remoteId != demoDevice.remoteId) {
      throw StateError('Unknown demo controller');
    }
    await Future<void>.delayed(backend.latency);
    if (_closed) throw StateError('Demo disposed');
    backend.setConnected(true);
  }

  @override
  Future<void> disconnect(BleDevice device) async {
    if (!_closed) backend.setConnected(false);
  }

  @override
  Future<List<BleService>> discoverServices(BleDevice device) async {
    await backend.wait();
    return [DemoBleService(lumadriveServiceUuid)];
  }

  @override
  Future<MeshInteropState> getDeviceMeshStatus(BleService service) async {
    await backend.wait();
    return backend.mesh..freeze();
  }

  @override
  Stream<MeshInteropState> subscribeToMeshStatus(BleService service) =>
      backend.meshChanges.stream;
  @override
  MatrixClient matrixClient(BleService service) {
    final transport = DemoMatrixTransport(backend);
    return MatrixClient(
      transport,
      readLayoutResponse: transport.readLayoutResponse,
    );
  }

  @override
  DiagnosticsClient diagnosticsClient(BleService service) =>
      DiagnosticsClient(DemoDiagnosticsTransport(backend));
  @override
  OtaClient otaClient(BleService service) =>
      OtaClient(DemoOtaTransport(backend));

  void dispose() {
    _closed = true;
    _scanTimer?.cancel();
    unawaited(_results.close());
    unawaited(_scanStates.close());
  }
}

class DemoFirmwareReleaseRepository extends FirmwareReleaseRepository {
  DemoFirmwareReleaseRepository(this.backend, http.Client client)
    : super(client);
  final DemoBackend backend;
  final _image = Uint8List.fromList(
    List.generate(2048, (index) => index % 256),
  );
  @override
  Future<FirmwareRelease> latest() async {
    await Future<void>.delayed(backend.latency);
    return FirmwareRelease(
      version: '0.2.0-demo',
      assetName: 'lumadrive-0.2.0-demo-esp32dev.bin',
      url: Uri.parse('https://demo.invalid/firmware.bin'),
      size: _image.length,
    );
  }

  @override
  Future<Uint8List> download(
    FirmwareRelease release, {
    void Function(double)? onProgress,
  }) async {
    for (var i = 1; i <= 4; i++) {
      await Future<void>.delayed(backend.latency);
      onProgress?.call(i / 4);
    }
    return Uint8List.fromList(_image);
  }
}
