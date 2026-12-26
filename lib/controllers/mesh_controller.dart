import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/matrix_client.dart';

class MeshState {
  final MeshInteropState interopState;
  final BleDevice masterDevice;
  final DateTime stateUpdatedAt = DateTime.now();

  MeshState({required this.interopState, required this.masterDevice});
}

class MeshController extends AsyncNotifier<MeshState> {
  MatrixClient? _matrixClient;
  BleConnected? _clientConnection;
  Future<void> _operations = Future.value();
  void _checkClient(MatrixClient client) {
    if (!identical(_connectedClient, client)) {
      throw StateError('Connection changed');
    }
  }

  Future<T> _request<T>(Future<T> Function(MatrixClient) action) async {
    final client = _connectedClient;
    final previous = _operations, done = Completer<void>();
    _operations = done.future;
    try {
      await previous;
      _checkClient(client);
      final result = await action(client);
      _checkClient(client);
      return result;
    } finally {
      done.complete();
    }
  }

  Stream<MatrixUploadProgress> _transfer(
    Stream<MatrixUploadProgress> Function(MatrixClient) action,
  ) async* {
    final client = _connectedClient;
    final previous = _operations, done = Completer<void>();
    _operations = done.future;
    try {
      await previous;
      _checkClient(client);
      await for (final value in action(client)) {
        _checkClient(client);
        yield value;
      }
    } finally {
      done.complete();
    }
  }

  MatrixClient get _connectedClient {
    final connection = ref.read(bleControllerProvider);
    final client = _matrixClient;
    if (client == null || !identical(connection, _clientConnection)) {
      throw StateError('No connected controller');
    }
    return client;
  }

  Future<LayoutReadResult> readLayout() {
    return _request((client) => client.readLayout());
  }

  Future<MatrixDocument> readMatrix() =>
      _request((client) => client.readMatrix());
  Future<MatrixDocument> readCurrentMatrix() =>
      _request((client) => client.readCurrentMatrix());
  Stream<MatrixUploadProgress> updateMatrix(MatrixUpdate update) =>
      _transfer((client) => client.updateMatrix(update));
  Future<void> previewAnimation(int id) =>
      _request((client) => client.previewAnimation(id));

  Future<void> identifyOutput(
    int snapshotId,
    int outputIndex, {
    int pixelCount = 0,
    bool reversed = false,
    bool wholeNode = false,
  }) {
    return _request(
      (client) => client.identifyOutput(
        snapshotId,
        outputIndex,
        pixelCount: pixelCount,
        reversed: reversed,
        wholeNode: wholeNode,
      ),
    );
  }

  Stream<MatrixUploadProgress> uploadLayout(LayoutUpdate update) {
    return _transfer((client) => client.uploadLayout(update));
  }

  Stream<MatrixUploadProgress> uploadMatrixConfig(MatrixConfig config) {
    return _transfer((client) => client.upload(config));
  }

  Future<MatrixStatus> getMatrixStatus() {
    return _request((client) => client.getStatus());
  }

  Stream<MatrixStatus> watchMatrixStatus() {
    final client = _connectedClient;
    return client.watchStatus();
  }

  int _generation = 0;

  @override
  Future<MeshState> build() async {
    final connection = ref.watch(bleControllerProvider);
    final generation = ++_generation;
    _matrixClient = null;
    _clientConnection = null;
    _operations = Future.value();
    StreamSubscription<MeshInteropState>? subscription;
    ref.onDispose(() {
      if (generation == _generation) {
        ++_generation;
        _matrixClient = null;
        _clientConnection = null;
      }
      unawaited(subscription?.cancel());
    });
    if (connection is! BleConnected) {
      throw StateError(
        connection is BleError ? connection.message : 'No connected controller',
      );
    }
    final repository = ref.read(bleRepositoryProvider);
    final client = repository.matrixClient(connection.lumadriveService);
    final initial = await repository.getDeviceMeshStatus(
      connection.lumadriveService,
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('Connection changed');
    }
    _matrixClient = client;
    _clientConnection = connection;
    subscription = repository
        .subscribeToMeshStatus(connection.lumadriveService)
        .listen(
          (status) {
            if (!ref.mounted || generation != _generation) return;
            state = AsyncData(
              MeshState(interopState: status, masterDevice: connection.device),
            );
          },
          onError: (Object error, StackTrace stack) {
            if (!ref.mounted || generation != _generation) return;
            state = AsyncError(error, stack);
          },
          onDone: () {
            if (!ref.mounted || generation != _generation) return;
            state = AsyncError(
              StateError('Mesh status stream closed'),
              StackTrace.current,
            );
          },
        );
    return MeshState(interopState: initial, masterDevice: connection.device);
  }

  bool getNodeOnlineStatus(MeshInteropNode node) {
    if (state.value == null) {
      debugPrint('Mesh state is null, cannot determine node online status');
      return false;
    }

    final lastSyncedAt = node.lastSyncedAt.toInt();

    if (lastSyncedAt == 0) {
      return false;
    }

    final nodeLastSyncedAt = state.value!.stateUpdatedAt.subtract(
      Duration(microseconds: lastSyncedAt),
    );
    final referenceTime = DateTime.now();

    return referenceTime.difference(nodeLastSyncedAt) <
        const Duration(seconds: 5);
  }

  DateTime? getNodeLastSyncedAt(MeshInteropNode node) {
    if (state.value == null) {
      debugPrint('Mesh state is null, cannot determine node last synced at');
      return null;
    }

    final lastSyncedAt = node.lastSyncedAt.toInt();

    if (lastSyncedAt == 0) {
      return null;
    }

    return state.value!.stateUpdatedAt.subtract(
      Duration(microseconds: lastSyncedAt),
    );
  }
}

Duration? _noRetry(int _, Object _) => null;

final meshControllerProvider = AsyncNotifierProvider<MeshController, MeshState>(
  () {
    return MeshController();
  },
  retry: _noRetry,
);
