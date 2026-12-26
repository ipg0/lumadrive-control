import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:http/http.dart' as http;
import 'package:lumadrive_control/data/database.dart';
import 'package:lumadrive_control/demo/demo_backend.dart';
import 'package:lumadrive_control/demo/demo_repository.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/repositories/firmware_release_repository.dart';
import 'package:lumadrive_control/repositories/layout_repository.dart';
import 'package:lumadrive_control/repositories/matrix_editor_repository.dart';
import 'package:lumadrive_control/repositories/setup_progress_store.dart';

final demoBackendProvider = Provider<DemoBackend>((ref) {
  final backend = DemoBackend();
  ref.onDispose(backend.dispose);
  return backend;
});

/// No production database, file draft store, Bluetooth API or HTTP request is
/// constructed by these overrides. Restarting the process restores the seed.
List<Override> demoOverrides({bool empty = false}) => [
  demoBackendProvider.overrideWith((ref) {
    final backend = DemoBackend(empty: empty);
    ref.onDispose(backend.dispose);
    return backend;
  }),
  bleRepositoryProvider.overrideWith((ref) {
    final repository = DemoBleRepository(ref.watch(demoBackendProvider));
    ref.onDispose(repository.dispose);
    return repository;
  }),
  databaseProvider.overrideWith((ref) {
    final database = AppDatabase(NativeDatabase.memory());
    ref.onDispose(() => unawaited(database.close()));
    return database;
  }),
  matrixDraftStoreProvider.overrideWith((ref, id) => MemoryMatrixDraftStore()),
  layoutDraftStoreProvider.overrideWith((ref, id) => MemoryLayoutDraftStore()),
  setupProgressStoreProvider.overrideWith(
    (ref, id) => MemorySetupProgressStore(),
  ),
  firmwareReleaseRepositoryProvider.overrideWith((ref) {
    final client = http.Client();
    ref.onDispose(client.close);
    return DemoFirmwareReleaseRepository(
      ref.watch(demoBackendProvider),
      client,
    );
  }),
];

class MemoryMatrixDraftStore implements MatrixDraftStore {
  MatrixDraft? _value;
  @override
  Future<MatrixDraft?> read() async => _value == null
      ? null
      : MatrixDraft(
          _value!.document.deepCopy()..freeze(),
          _value!.config.deepCopy(),
        );
  @override
  Future<void> save(MatrixDraft draft) async {
    _value = MatrixDraft(
      draft.document.deepCopy()..freeze(),
      draft.config.deepCopy(),
    );
  }

  @override
  Future<void> clear() async => _value = null;
}

class MemoryLayoutDraftStore implements LayoutDraftStore {
  SavedLayoutDraft? _value;
  SavedLayoutDraft _copy(SavedLayoutDraft draft) => SavedLayoutDraft(
    draft.snapshot.deepCopy()..freeze(),
    draft.layout.map((row) => row.deepCopy()).toList(),
    draft.centerIndex,
  );
  @override
  Future<SavedLayoutDraft?> read() async =>
      _value == null ? null : _copy(_value!);
  @override
  Future<void> save(SavedLayoutDraft draft) async => _value = _copy(draft);
  @override
  Future<void> clear() async => _value = null;
}
