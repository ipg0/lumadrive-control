import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

class SavedDevices extends Table {
  TextColumn get remoteId => text()();
  TextColumn get advName => text()();
  DateTimeColumn get lastConnected => dateTime()();

  @override
  Set<Column> get primaryKey => {remoteId};
}

class NodeNames extends Table {
  TextColumn get controllerId => text()();
  TextColumn get nodeMac => text()();
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {controllerId, nodeMac};
}

class DiagnosticRecords extends Table {
  TextColumn get controllerId => text()();
  TextColumn get nodeMac => text()();
  TextColumn get recordId => text()();
  DateTimeColumn get receivedAt => dateTime()();
  TextColumn get payload => text()();
  @override
  Set<Column> get primaryKey => {controllerId, nodeMac, recordId};
}

@DriftDatabase(tables: [SavedDevices, NodeNames, DiagnosticRecords])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(nodeNames);
      if (from < 3) await m.createTable(diagnosticRecords);
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'lumadrive_control',
      native: const DriftNativeOptions(),
    );
  }

  Future<void> saveDiagnosticRecord(
    String controller,
    String mac,
    String id,
    String json, {
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 1000) throw ArgumentError.value(limit, 'limit');
    await transaction(() async {
      await into(diagnosticRecords).insert(
        DiagnosticRecordsCompanion.insert(
          controllerId: controller,
          nodeMac: mac,
          recordId: id,
          receivedAt: DateTime.now().toUtc(),
          payload: json,
        ),
        mode: InsertMode.insertOrIgnore,
      );
      await customStatement(
        '''DELETE FROM diagnostic_records
        WHERE controller_id = ? AND node_mac = ? AND record_id NOT IN
          (SELECT record_id FROM diagnostic_records WHERE controller_id = ? AND node_mac = ?
           ORDER BY received_at DESC, rowid DESC LIMIT ?)''',
        [controller, mac, controller, mac, limit],
      );
    });
  }

  Future<List<DiagnosticRecord>> readDiagnosticHistory(
    String controller,
    String mac,
  ) =>
      (select(diagnosticRecords)
            ..where(
              (r) => r.controllerId.equals(controller) & r.nodeMac.equals(mac),
            )
            ..orderBy([
              (r) => OrderingTerm.desc(r.receivedAt),
              (r) => OrderingTerm.desc(r.rowId),
            ]))
          .get();

  Future<void> clearDiagnosticHistory(String controller, String mac) async {
    await (delete(diagnosticRecords)..where(
          (r) => r.controllerId.equals(controller) & r.nodeMac.equals(mac),
        ))
        .go();
  }

  Future<List<SavedDevice>> getAllSavedDevices() => select(savedDevices).get();

  Future<void> upsertDevice(SavedDevicesCompanion device) =>
      into(savedDevices).insertOnConflictUpdate(device);

  Future<void> deleteDevice(String remoteId) =>
      (delete(savedDevices)..where((d) => d.remoteId.equals(remoteId))).go();

  Stream<List<SavedDevice>> watchAllSavedDevices() =>
      select(savedDevices).watch();

  Stream<List<NodeName>> watchNodeNames(String controllerId) => (select(
    nodeNames,
  )..where((row) => row.controllerId.equals(controllerId))).watch();

  Future<void> setNodeName(String controllerId, String nodeMac, String name) {
    if (name.isEmpty) {
      return (delete(nodeNames)..where(
            (row) =>
                row.controllerId.equals(controllerId) &
                row.nodeMac.equals(nodeMac),
          ))
          .go()
          .then((_) {});
    }
    return into(nodeNames).insertOnConflictUpdate(
      NodeNamesCompanion.insert(
        controllerId: controllerId,
        nodeMac: nodeMac,
        name: name,
      ),
    );
  }
}
