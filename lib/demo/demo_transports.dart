import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:lumadrive_control/demo/demo_backend.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/diagnostics_client.dart';
import 'package:lumadrive_control/repositories/matrix_client.dart';
import 'package:lumadrive_control/repositories/ota_client.dart';

/// Device-side emulator; the production MatrixClient still handles framing,
/// pagination, CRCs, upload progress and invalidation subscriptions.
class DemoMatrixTransport implements MatrixTransport {
  DemoMatrixTransport(this.backend);
  final DemoBackend backend;
  final _received = <int>[];
  TransferBegin? _begin;
  int _kind = 0;
  MatrixStatus_Stage _stage = MatrixStatus_Stage.ACTIVE;
  String? _error;
  LayoutResponse _response = LayoutResponse();
  List<int> _readBytes = [];
  int _snapshotId = 0;
  LayoutRequest_Operation? _readOperation;

  @override
  int get mtu => 185;
  @override
  Stream<List<int>> get invalidations => backend.invalidations.stream;
  @override
  Future<List<int>> readStatus() async {
    await backend.wait(consumeFailure: false);
    return backend
        .status(
          transferId: _begin?.transferId ?? 0,
          stage: _stage,
          received: _received.length,
          error: _error,
        )
        .writeToBuffer();
  }

  Future<List<int>> readLayoutResponse() async {
    await backend.wait(consumeFailure: false);
    return _response.writeToBuffer();
  }

  @override
  Future<void> write(List<int> bytes) async {
    await backend.wait();
    final frame = MatrixUpload.fromBuffer(bytes);
    switch (frame.whichOperation()) {
      case MatrixUpload_Operation.layoutRequest:
        _read(frame.layoutRequest);
      case MatrixUpload_Operation.begin:
      case MatrixUpload_Operation.layoutBegin:
      case MatrixUpload_Operation.matrixBegin:
        _kind = frame.hasLayoutBegin()
            ? 1
            : frame.hasMatrixBegin()
            ? 2
            : 0;
        _begin = frame.hasLayoutBegin()
            ? frame.layoutBegin
            : frame.hasMatrixBegin()
            ? frame.matrixBegin
            : frame.begin;
        _received.clear();
        _error = null;
        _stage = MatrixStatus_Stage.RECEIVING;
      case MatrixUpload_Operation.chunk:
        if (_stage != MatrixStatus_Stage.RECEIVING ||
            frame.chunk.transferId != _begin?.transferId ||
            frame.chunk.offset != _received.length) {
          throw StateError('Invalid demo transfer chunk');
        }
        _received.addAll(frame.chunk.data);
      case MatrixUpload_Operation.commit:
        try {
          if (frame.commit != _begin?.transferId ||
              _received.length != _begin?.totalSize ||
              MatrixClient.crc32(_received) != _begin?.crc32) {
            throw StateError('Invalid demo transfer');
          }
          if (_kind == 1) {
            backend.applyLayout(LayoutUpdate.fromBuffer(_received));
          } else if (_kind == 2) {
            backend.applyMatrix(MatrixUpdate.fromBuffer(_received));
          } else {
            backend.config = MatrixConfig.fromBuffer(_received);
            backend.committed('Configuration saved');
          }
          _stage = MatrixStatus_Stage.ACTIVE;
        } catch (error) {
          _stage = MatrixStatus_Stage.FAILED;
          _error = error.toString();
        }
      case MatrixUpload_Operation.abort:
        _stage = MatrixStatus_Stage.IDLE;
      case MatrixUpload_Operation.notSet:
        throw StateError('Empty demo request');
    }
  }

  void _read(LayoutRequest request) {
    _response = LayoutResponse(requestId: request.requestId);
    if (request.operation == LayoutRequest_Operation.IDENTIFY) {
      final index = request.identifyOptions & 255;
      final outputs = backend.layout.outputs;
      if (request.snapshotId != _snapshotId ||
          index >= outputs.length ||
          !outputs[index].online) {
        _response.error = 'Output unavailable; refresh and try again';
        return;
      }
      backend.identifiedOutput = index;
      backend.record('Identify output ${index + 1} (simulated)');
      _response.complete = true;
      return;
    }
    if (request.operation == LayoutRequest_Operation.PREVIEW) {
      final id = request.identifyOptions;
      if (!backend.config.effects.any((effect) => effect.id == id)) {
        _response.error = 'Animation does not exist';
        return;
      }
      backend.previewEffectId = id;
      backend.record('Preview animation $id (simulated)');
      _response.complete = true;
      return;
    }
    if (request.offset == 0) {
      _readBytes = request.operation == LayoutRequest_Operation.READ
          ? backend.layout.writeToBuffer()
          : backend.document.writeToBuffer();
      _readOperation = request.operation;
      _snapshotId++;
    } else if (request.snapshotId != _snapshotId ||
        request.operation != _readOperation) {
      _response.error = 'Snapshot expired';
      return;
    }
    if (request.offset > _readBytes.length) {
      _response.error = 'Invalid offset';
      return;
    }
    final end = min(request.offset + 320, _readBytes.length);
    _response
      ..snapshotId = _snapshotId
      ..offset = request.offset
      ..totalSize = _readBytes.length
      ..data = _readBytes.sublist(request.offset, end)
      ..complete = end == _readBytes.length;
  }
}

class DemoDiagnosticsTransport implements DiagnosticsTransport {
  DemoDiagnosticsTransport(this.backend);
  final DemoBackend backend;
  DiagnosticResponse _response = DiagnosticResponse();
  List<int> _body = [];

  @override
  Future<void> write(List<int> bytes) async {
    await backend.wait();
    final request = DiagnosticRequest.fromBuffer(bytes);
    if (!backend.isOnline(request.nodeMac)) {
      _response = DiagnosticResponse(
        requestId: request.requestId,
        status: DiagnosticResponse_Status.OFFLINE,
      );
      return;
    }
    if (request.operation != DiagnosticRequest_Operation.CHUNK) {
      final snapshot = DiagnosticSnapshot(
        schemaVersion: 1,
        bootId: Int64(42),
        uptimeMs: Int64(3600000),
        firmwareVersion: listEquals(request.nodeMac, demoMasterMac)
            ? backend.firmwareVersion
            : backend.nodeVersions[request.nodeMac.join(':')] ??
                  backend.firmwareVersion,
        buildId: 'demo-simulator',
        resetReason: 1,
        powerState: 1,
        master: listEquals(request.nodeMac, demoMasterMac),
        metrics: [
          DiagnosticMetric(id: 1, value: Int64(180000)),
          DiagnosticMetric(id: 2, value: Int64(150000)),
        ],
        tasks: [
          DiagnosticTask(
            id: 0,
            mode: 1,
            completed: Int64(25000),
            progressAgeMs: Int64(5),
            deadlineRemainingMs: Int64(20),
            stackBytes: 2048,
          ),
        ],
        drivers: [
          DiagnosticDriver(
            id: 1,
            started: Int64(25000),
            completed: Int64(25000),
            lastAgeMs: Int64(5),
            errors: Int64.ZERO,
          ),
        ],
      );
      _body = switch (request.operation) {
        DiagnosticRequest_Operation.EVENTS => DiagnosticEvents(
          bootId: Int64(42),
          complete: true,
          events: [
            DiagnosticEvent(
              sequence: 1,
              uptimeMs: Int64(100),
              id: 1,
              subsystem: 1,
              severity: 1,
            ),
          ],
          nextCursor: 2,
        ).writeToBuffer(),
        DiagnosticRequest_Operation.HISTORY ||
        DiagnosticRequest_Operation.CLEAR_HISTORY => DiagnosticHistory(
          complete: true,
        ).writeToBuffer(),
        DiagnosticRequest_Operation.PEERS => DiagnosticPeers(
          complete: true,
          peers: [
            for (final mac in demoNodeMacs)
              DiagnosticPeer(
                nodeMac: mac,
                heartbeatReceived: Int64(120),
                heartbeatAgeMs: Int64(backend.isOnline(mac) ? 100 : 120000),
                ackCount: Int64(120),
                playbackState: 2,
              ),
          ],
        ).writeToBuffer(),
        _ => snapshot.writeToBuffer(),
      };
    }
    final offset = request.operation == DiagnosticRequest_Operation.CHUNK
        ? request.cursor
        : 0;
    final end = min(offset + 180, _body.length);
    _response = DiagnosticResponse(
      requestId: request.requestId,
      status: DiagnosticResponse_Status.OK,
      offset: offset,
      total: _body.length,
      data: _body.sublist(offset, end),
      complete: end == _body.length,
    );
  }

  @override
  Future<List<int>> read() async {
    await backend.wait(consumeFailure: false);
    return _response.writeToBuffer();
  }
}

/// Simulates the OTA handshake; bytes never reach a radio or flash partition.
class DemoOtaTransport implements OtaTransport {
  DemoOtaTransport(this.backend);
  final DemoBackend backend;
  int _id = 0, _offset = 0, _stage = 0, _size = 0, _crc = 0;
  final _image = BytesBuilder(copy: false);
  List<int>? _node;
  @override
  int get mtu => 185;

  @override
  Future<void> write(List<int> bytes) async {
    await backend.wait();
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final command = data.getUint8(0), id = data.getUint32(1, Endian.little);
    if (command == 1) {
      _id = id;
      _size = data.getUint32(5, Endian.little);
      _crc = data.getUint32(9, Endian.little);
      _offset = 0;
      _image.clear();
      _node = bytes.length == 19 ? bytes.sublist(13) : null;
      _stage = 1;
      if (backend.failNextOta || (_node != null && !backend.isOnline(_node!))) {
        backend.failNextOta = false;
        _stage = 3;
        backend.record('Simulated OTA failure');
      }
    } else if (id != _id) {
      throw StateError('Invalid OTA session');
    } else if (command == 2) {
      if (data.getUint32(5, Endian.little) != _offset) {
        throw StateError('Invalid OTA offset');
      }
      _image.add(bytes.sublist(9));
      _offset += bytes.length - 9;
    } else if (command == 3) {
      _stage = _offset == _size && MatrixClient.crc32(_image.toBytes()) == _crc
          ? 2
          : 3;
    } else if (command == 5) {
      _stage = 4;
    } else if (command == 6) {
      _stage = 5;
      if (_node == null) {
        backend.firmwareVersion = '0.2.0-demo';
      } else {
        backend.nodeVersions[_node!.join(':')] = '0.2.0-demo';
      }
      backend.record('Firmware updated (simulated)');
      backend.changed();
    } else if (command == 4) {
      _stage = 0;
      _image.clear();
    }
  }

  @override
  Future<List<int>> readStatus() async {
    await backend.wait(consumeFailure: false);
    final result = ByteData(16)
      ..setUint8(0, _stage)
      ..setUint8(1, _stage == 3 ? 1 : 0)
      ..setUint32(4, _id, Endian.little)
      ..setUint32(8, _offset, Endian.little);
    return result.buffer.asUint8List();
  }
}
