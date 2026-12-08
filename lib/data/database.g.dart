// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $SavedDevicesTable extends SavedDevices
    with TableInfo<$SavedDevicesTable, SavedDevice> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedDevicesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _remoteIdMeta = const VerificationMeta(
    'remoteId',
  );
  @override
  late final GeneratedColumn<String> remoteId = GeneratedColumn<String>(
    'remote_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _advNameMeta = const VerificationMeta(
    'advName',
  );
  @override
  late final GeneratedColumn<String> advName = GeneratedColumn<String>(
    'adv_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastConnectedMeta = const VerificationMeta(
    'lastConnected',
  );
  @override
  late final GeneratedColumn<DateTime> lastConnected =
      GeneratedColumn<DateTime>(
        'last_connected',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [remoteId, advName, lastConnected];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_devices';
  @override
  VerificationContext validateIntegrity(
    Insertable<SavedDevice> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('remote_id')) {
      context.handle(
        _remoteIdMeta,
        remoteId.isAcceptableOrUnknown(data['remote_id']!, _remoteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_remoteIdMeta);
    }
    if (data.containsKey('adv_name')) {
      context.handle(
        _advNameMeta,
        advName.isAcceptableOrUnknown(data['adv_name']!, _advNameMeta),
      );
    } else if (isInserting) {
      context.missing(_advNameMeta);
    }
    if (data.containsKey('last_connected')) {
      context.handle(
        _lastConnectedMeta,
        lastConnected.isAcceptableOrUnknown(
          data['last_connected']!,
          _lastConnectedMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastConnectedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {remoteId};
  @override
  SavedDevice map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedDevice(
      remoteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_id'],
      )!,
      advName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}adv_name'],
      )!,
      lastConnected: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_connected'],
      )!,
    );
  }

  @override
  $SavedDevicesTable createAlias(String alias) {
    return $SavedDevicesTable(attachedDatabase, alias);
  }
}

class SavedDevice extends DataClass implements Insertable<SavedDevice> {
  final String remoteId;
  final String advName;
  final DateTime lastConnected;
  const SavedDevice({
    required this.remoteId,
    required this.advName,
    required this.lastConnected,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['remote_id'] = Variable<String>(remoteId);
    map['adv_name'] = Variable<String>(advName);
    map['last_connected'] = Variable<DateTime>(lastConnected);
    return map;
  }

  SavedDevicesCompanion toCompanion(bool nullToAbsent) {
    return SavedDevicesCompanion(
      remoteId: Value(remoteId),
      advName: Value(advName),
      lastConnected: Value(lastConnected),
    );
  }

  factory SavedDevice.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedDevice(
      remoteId: serializer.fromJson<String>(json['remoteId']),
      advName: serializer.fromJson<String>(json['advName']),
      lastConnected: serializer.fromJson<DateTime>(json['lastConnected']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'remoteId': serializer.toJson<String>(remoteId),
      'advName': serializer.toJson<String>(advName),
      'lastConnected': serializer.toJson<DateTime>(lastConnected),
    };
  }

  SavedDevice copyWith({
    String? remoteId,
    String? advName,
    DateTime? lastConnected,
  }) => SavedDevice(
    remoteId: remoteId ?? this.remoteId,
    advName: advName ?? this.advName,
    lastConnected: lastConnected ?? this.lastConnected,
  );
  SavedDevice copyWithCompanion(SavedDevicesCompanion data) {
    return SavedDevice(
      remoteId: data.remoteId.present ? data.remoteId.value : this.remoteId,
      advName: data.advName.present ? data.advName.value : this.advName,
      lastConnected: data.lastConnected.present
          ? data.lastConnected.value
          : this.lastConnected,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedDevice(')
          ..write('remoteId: $remoteId, ')
          ..write('advName: $advName, ')
          ..write('lastConnected: $lastConnected')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(remoteId, advName, lastConnected);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedDevice &&
          other.remoteId == this.remoteId &&
          other.advName == this.advName &&
          other.lastConnected == this.lastConnected);
}

class SavedDevicesCompanion extends UpdateCompanion<SavedDevice> {
  final Value<String> remoteId;
  final Value<String> advName;
  final Value<DateTime> lastConnected;
  final Value<int> rowid;
  const SavedDevicesCompanion({
    this.remoteId = const Value.absent(),
    this.advName = const Value.absent(),
    this.lastConnected = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SavedDevicesCompanion.insert({
    required String remoteId,
    required String advName,
    required DateTime lastConnected,
    this.rowid = const Value.absent(),
  }) : remoteId = Value(remoteId),
       advName = Value(advName),
       lastConnected = Value(lastConnected);
  static Insertable<SavedDevice> custom({
    Expression<String>? remoteId,
    Expression<String>? advName,
    Expression<DateTime>? lastConnected,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (remoteId != null) 'remote_id': remoteId,
      if (advName != null) 'adv_name': advName,
      if (lastConnected != null) 'last_connected': lastConnected,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SavedDevicesCompanion copyWith({
    Value<String>? remoteId,
    Value<String>? advName,
    Value<DateTime>? lastConnected,
    Value<int>? rowid,
  }) {
    return SavedDevicesCompanion(
      remoteId: remoteId ?? this.remoteId,
      advName: advName ?? this.advName,
      lastConnected: lastConnected ?? this.lastConnected,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (remoteId.present) {
      map['remote_id'] = Variable<String>(remoteId.value);
    }
    if (advName.present) {
      map['adv_name'] = Variable<String>(advName.value);
    }
    if (lastConnected.present) {
      map['last_connected'] = Variable<DateTime>(lastConnected.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedDevicesCompanion(')
          ..write('remoteId: $remoteId, ')
          ..write('advName: $advName, ')
          ..write('lastConnected: $lastConnected, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $NodeNamesTable extends NodeNames
    with TableInfo<$NodeNamesTable, NodeName> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NodeNamesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _controllerIdMeta = const VerificationMeta(
    'controllerId',
  );
  @override
  late final GeneratedColumn<String> controllerId = GeneratedColumn<String>(
    'controller_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nodeMacMeta = const VerificationMeta(
    'nodeMac',
  );
  @override
  late final GeneratedColumn<String> nodeMac = GeneratedColumn<String>(
    'node_mac',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [controllerId, nodeMac, name];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'node_names';
  @override
  VerificationContext validateIntegrity(
    Insertable<NodeName> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('controller_id')) {
      context.handle(
        _controllerIdMeta,
        controllerId.isAcceptableOrUnknown(
          data['controller_id']!,
          _controllerIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_controllerIdMeta);
    }
    if (data.containsKey('node_mac')) {
      context.handle(
        _nodeMacMeta,
        nodeMac.isAcceptableOrUnknown(data['node_mac']!, _nodeMacMeta),
      );
    } else if (isInserting) {
      context.missing(_nodeMacMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {controllerId, nodeMac};
  @override
  NodeName map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NodeName(
      controllerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}controller_id'],
      )!,
      nodeMac: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}node_mac'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
    );
  }

  @override
  $NodeNamesTable createAlias(String alias) {
    return $NodeNamesTable(attachedDatabase, alias);
  }
}

class NodeName extends DataClass implements Insertable<NodeName> {
  final String controllerId;
  final String nodeMac;
  final String name;
  const NodeName({
    required this.controllerId,
    required this.nodeMac,
    required this.name,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['controller_id'] = Variable<String>(controllerId);
    map['node_mac'] = Variable<String>(nodeMac);
    map['name'] = Variable<String>(name);
    return map;
  }

  NodeNamesCompanion toCompanion(bool nullToAbsent) {
    return NodeNamesCompanion(
      controllerId: Value(controllerId),
      nodeMac: Value(nodeMac),
      name: Value(name),
    );
  }

  factory NodeName.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NodeName(
      controllerId: serializer.fromJson<String>(json['controllerId']),
      nodeMac: serializer.fromJson<String>(json['nodeMac']),
      name: serializer.fromJson<String>(json['name']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'controllerId': serializer.toJson<String>(controllerId),
      'nodeMac': serializer.toJson<String>(nodeMac),
      'name': serializer.toJson<String>(name),
    };
  }

  NodeName copyWith({String? controllerId, String? nodeMac, String? name}) =>
      NodeName(
        controllerId: controllerId ?? this.controllerId,
        nodeMac: nodeMac ?? this.nodeMac,
        name: name ?? this.name,
      );
  NodeName copyWithCompanion(NodeNamesCompanion data) {
    return NodeName(
      controllerId: data.controllerId.present
          ? data.controllerId.value
          : this.controllerId,
      nodeMac: data.nodeMac.present ? data.nodeMac.value : this.nodeMac,
      name: data.name.present ? data.name.value : this.name,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NodeName(')
          ..write('controllerId: $controllerId, ')
          ..write('nodeMac: $nodeMac, ')
          ..write('name: $name')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(controllerId, nodeMac, name);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NodeName &&
          other.controllerId == this.controllerId &&
          other.nodeMac == this.nodeMac &&
          other.name == this.name);
}

class NodeNamesCompanion extends UpdateCompanion<NodeName> {
  final Value<String> controllerId;
  final Value<String> nodeMac;
  final Value<String> name;
  final Value<int> rowid;
  const NodeNamesCompanion({
    this.controllerId = const Value.absent(),
    this.nodeMac = const Value.absent(),
    this.name = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NodeNamesCompanion.insert({
    required String controllerId,
    required String nodeMac,
    required String name,
    this.rowid = const Value.absent(),
  }) : controllerId = Value(controllerId),
       nodeMac = Value(nodeMac),
       name = Value(name);
  static Insertable<NodeName> custom({
    Expression<String>? controllerId,
    Expression<String>? nodeMac,
    Expression<String>? name,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (controllerId != null) 'controller_id': controllerId,
      if (nodeMac != null) 'node_mac': nodeMac,
      if (name != null) 'name': name,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NodeNamesCompanion copyWith({
    Value<String>? controllerId,
    Value<String>? nodeMac,
    Value<String>? name,
    Value<int>? rowid,
  }) {
    return NodeNamesCompanion(
      controllerId: controllerId ?? this.controllerId,
      nodeMac: nodeMac ?? this.nodeMac,
      name: name ?? this.name,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (controllerId.present) {
      map['controller_id'] = Variable<String>(controllerId.value);
    }
    if (nodeMac.present) {
      map['node_mac'] = Variable<String>(nodeMac.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NodeNamesCompanion(')
          ..write('controllerId: $controllerId, ')
          ..write('nodeMac: $nodeMac, ')
          ..write('name: $name, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DiagnosticRecordsTable extends DiagnosticRecords
    with TableInfo<$DiagnosticRecordsTable, DiagnosticRecord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DiagnosticRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _controllerIdMeta = const VerificationMeta(
    'controllerId',
  );
  @override
  late final GeneratedColumn<String> controllerId = GeneratedColumn<String>(
    'controller_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nodeMacMeta = const VerificationMeta(
    'nodeMac',
  );
  @override
  late final GeneratedColumn<String> nodeMac = GeneratedColumn<String>(
    'node_mac',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordIdMeta = const VerificationMeta(
    'recordId',
  );
  @override
  late final GeneratedColumn<String> recordId = GeneratedColumn<String>(
    'record_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _receivedAtMeta = const VerificationMeta(
    'receivedAt',
  );
  @override
  late final GeneratedColumn<DateTime> receivedAt = GeneratedColumn<DateTime>(
    'received_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    controllerId,
    nodeMac,
    recordId,
    receivedAt,
    payload,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'diagnostic_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<DiagnosticRecord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('controller_id')) {
      context.handle(
        _controllerIdMeta,
        controllerId.isAcceptableOrUnknown(
          data['controller_id']!,
          _controllerIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_controllerIdMeta);
    }
    if (data.containsKey('node_mac')) {
      context.handle(
        _nodeMacMeta,
        nodeMac.isAcceptableOrUnknown(data['node_mac']!, _nodeMacMeta),
      );
    } else if (isInserting) {
      context.missing(_nodeMacMeta);
    }
    if (data.containsKey('record_id')) {
      context.handle(
        _recordIdMeta,
        recordId.isAcceptableOrUnknown(data['record_id']!, _recordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_recordIdMeta);
    }
    if (data.containsKey('received_at')) {
      context.handle(
        _receivedAtMeta,
        receivedAt.isAcceptableOrUnknown(data['received_at']!, _receivedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_receivedAtMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {controllerId, nodeMac, recordId};
  @override
  DiagnosticRecord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DiagnosticRecord(
      controllerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}controller_id'],
      )!,
      nodeMac: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}node_mac'],
      )!,
      recordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_id'],
      )!,
      receivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}received_at'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
    );
  }

  @override
  $DiagnosticRecordsTable createAlias(String alias) {
    return $DiagnosticRecordsTable(attachedDatabase, alias);
  }
}

class DiagnosticRecord extends DataClass
    implements Insertable<DiagnosticRecord> {
  final String controllerId;
  final String nodeMac;
  final String recordId;
  final DateTime receivedAt;
  final String payload;
  const DiagnosticRecord({
    required this.controllerId,
    required this.nodeMac,
    required this.recordId,
    required this.receivedAt,
    required this.payload,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['controller_id'] = Variable<String>(controllerId);
    map['node_mac'] = Variable<String>(nodeMac);
    map['record_id'] = Variable<String>(recordId);
    map['received_at'] = Variable<DateTime>(receivedAt);
    map['payload'] = Variable<String>(payload);
    return map;
  }

  DiagnosticRecordsCompanion toCompanion(bool nullToAbsent) {
    return DiagnosticRecordsCompanion(
      controllerId: Value(controllerId),
      nodeMac: Value(nodeMac),
      recordId: Value(recordId),
      receivedAt: Value(receivedAt),
      payload: Value(payload),
    );
  }

  factory DiagnosticRecord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DiagnosticRecord(
      controllerId: serializer.fromJson<String>(json['controllerId']),
      nodeMac: serializer.fromJson<String>(json['nodeMac']),
      recordId: serializer.fromJson<String>(json['recordId']),
      receivedAt: serializer.fromJson<DateTime>(json['receivedAt']),
      payload: serializer.fromJson<String>(json['payload']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'controllerId': serializer.toJson<String>(controllerId),
      'nodeMac': serializer.toJson<String>(nodeMac),
      'recordId': serializer.toJson<String>(recordId),
      'receivedAt': serializer.toJson<DateTime>(receivedAt),
      'payload': serializer.toJson<String>(payload),
    };
  }

  DiagnosticRecord copyWith({
    String? controllerId,
    String? nodeMac,
    String? recordId,
    DateTime? receivedAt,
    String? payload,
  }) => DiagnosticRecord(
    controllerId: controllerId ?? this.controllerId,
    nodeMac: nodeMac ?? this.nodeMac,
    recordId: recordId ?? this.recordId,
    receivedAt: receivedAt ?? this.receivedAt,
    payload: payload ?? this.payload,
  );
  DiagnosticRecord copyWithCompanion(DiagnosticRecordsCompanion data) {
    return DiagnosticRecord(
      controllerId: data.controllerId.present
          ? data.controllerId.value
          : this.controllerId,
      nodeMac: data.nodeMac.present ? data.nodeMac.value : this.nodeMac,
      recordId: data.recordId.present ? data.recordId.value : this.recordId,
      receivedAt: data.receivedAt.present
          ? data.receivedAt.value
          : this.receivedAt,
      payload: data.payload.present ? data.payload.value : this.payload,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DiagnosticRecord(')
          ..write('controllerId: $controllerId, ')
          ..write('nodeMac: $nodeMac, ')
          ..write('recordId: $recordId, ')
          ..write('receivedAt: $receivedAt, ')
          ..write('payload: $payload')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(controllerId, nodeMac, recordId, receivedAt, payload);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DiagnosticRecord &&
          other.controllerId == this.controllerId &&
          other.nodeMac == this.nodeMac &&
          other.recordId == this.recordId &&
          other.receivedAt == this.receivedAt &&
          other.payload == this.payload);
}

class DiagnosticRecordsCompanion extends UpdateCompanion<DiagnosticRecord> {
  final Value<String> controllerId;
  final Value<String> nodeMac;
  final Value<String> recordId;
  final Value<DateTime> receivedAt;
  final Value<String> payload;
  final Value<int> rowid;
  const DiagnosticRecordsCompanion({
    this.controllerId = const Value.absent(),
    this.nodeMac = const Value.absent(),
    this.recordId = const Value.absent(),
    this.receivedAt = const Value.absent(),
    this.payload = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DiagnosticRecordsCompanion.insert({
    required String controllerId,
    required String nodeMac,
    required String recordId,
    required DateTime receivedAt,
    required String payload,
    this.rowid = const Value.absent(),
  }) : controllerId = Value(controllerId),
       nodeMac = Value(nodeMac),
       recordId = Value(recordId),
       receivedAt = Value(receivedAt),
       payload = Value(payload);
  static Insertable<DiagnosticRecord> custom({
    Expression<String>? controllerId,
    Expression<String>? nodeMac,
    Expression<String>? recordId,
    Expression<DateTime>? receivedAt,
    Expression<String>? payload,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (controllerId != null) 'controller_id': controllerId,
      if (nodeMac != null) 'node_mac': nodeMac,
      if (recordId != null) 'record_id': recordId,
      if (receivedAt != null) 'received_at': receivedAt,
      if (payload != null) 'payload': payload,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DiagnosticRecordsCompanion copyWith({
    Value<String>? controllerId,
    Value<String>? nodeMac,
    Value<String>? recordId,
    Value<DateTime>? receivedAt,
    Value<String>? payload,
    Value<int>? rowid,
  }) {
    return DiagnosticRecordsCompanion(
      controllerId: controllerId ?? this.controllerId,
      nodeMac: nodeMac ?? this.nodeMac,
      recordId: recordId ?? this.recordId,
      receivedAt: receivedAt ?? this.receivedAt,
      payload: payload ?? this.payload,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (controllerId.present) {
      map['controller_id'] = Variable<String>(controllerId.value);
    }
    if (nodeMac.present) {
      map['node_mac'] = Variable<String>(nodeMac.value);
    }
    if (recordId.present) {
      map['record_id'] = Variable<String>(recordId.value);
    }
    if (receivedAt.present) {
      map['received_at'] = Variable<DateTime>(receivedAt.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DiagnosticRecordsCompanion(')
          ..write('controllerId: $controllerId, ')
          ..write('nodeMac: $nodeMac, ')
          ..write('recordId: $recordId, ')
          ..write('receivedAt: $receivedAt, ')
          ..write('payload: $payload, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SavedDevicesTable savedDevices = $SavedDevicesTable(this);
  late final $NodeNamesTable nodeNames = $NodeNamesTable(this);
  late final $DiagnosticRecordsTable diagnosticRecords =
      $DiagnosticRecordsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    savedDevices,
    nodeNames,
    diagnosticRecords,
  ];
}

typedef $$SavedDevicesTableCreateCompanionBuilder =
    SavedDevicesCompanion Function({
      required String remoteId,
      required String advName,
      required DateTime lastConnected,
      Value<int> rowid,
    });
typedef $$SavedDevicesTableUpdateCompanionBuilder =
    SavedDevicesCompanion Function({
      Value<String> remoteId,
      Value<String> advName,
      Value<DateTime> lastConnected,
      Value<int> rowid,
    });

class $$SavedDevicesTableFilterComposer
    extends Composer<_$AppDatabase, $SavedDevicesTable> {
  $$SavedDevicesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get remoteId => $composableBuilder(
    column: $table.remoteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get advName => $composableBuilder(
    column: $table.advName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastConnected => $composableBuilder(
    column: $table.lastConnected,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SavedDevicesTableOrderingComposer
    extends Composer<_$AppDatabase, $SavedDevicesTable> {
  $$SavedDevicesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get remoteId => $composableBuilder(
    column: $table.remoteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get advName => $composableBuilder(
    column: $table.advName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastConnected => $composableBuilder(
    column: $table.lastConnected,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SavedDevicesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SavedDevicesTable> {
  $$SavedDevicesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get remoteId =>
      $composableBuilder(column: $table.remoteId, builder: (column) => column);

  GeneratedColumn<String> get advName =>
      $composableBuilder(column: $table.advName, builder: (column) => column);

  GeneratedColumn<DateTime> get lastConnected => $composableBuilder(
    column: $table.lastConnected,
    builder: (column) => column,
  );
}

class $$SavedDevicesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SavedDevicesTable,
          SavedDevice,
          $$SavedDevicesTableFilterComposer,
          $$SavedDevicesTableOrderingComposer,
          $$SavedDevicesTableAnnotationComposer,
          $$SavedDevicesTableCreateCompanionBuilder,
          $$SavedDevicesTableUpdateCompanionBuilder,
          (
            SavedDevice,
            BaseReferences<_$AppDatabase, $SavedDevicesTable, SavedDevice>,
          ),
          SavedDevice,
          PrefetchHooks Function()
        > {
  $$SavedDevicesTableTableManager(_$AppDatabase db, $SavedDevicesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SavedDevicesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SavedDevicesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SavedDevicesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> remoteId = const Value.absent(),
                Value<String> advName = const Value.absent(),
                Value<DateTime> lastConnected = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SavedDevicesCompanion(
                remoteId: remoteId,
                advName: advName,
                lastConnected: lastConnected,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String remoteId,
                required String advName,
                required DateTime lastConnected,
                Value<int> rowid = const Value.absent(),
              }) => SavedDevicesCompanion.insert(
                remoteId: remoteId,
                advName: advName,
                lastConnected: lastConnected,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SavedDevicesTable, SavedDevice>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SavedDevicesTable,
                    SavedDevice
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SavedDevicesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SavedDevicesTable,
      SavedDevice,
      $$SavedDevicesTableFilterComposer,
      $$SavedDevicesTableOrderingComposer,
      $$SavedDevicesTableAnnotationComposer,
      $$SavedDevicesTableCreateCompanionBuilder,
      $$SavedDevicesTableUpdateCompanionBuilder,
      (
        SavedDevice,
        BaseReferences<_$AppDatabase, $SavedDevicesTable, SavedDevice>,
      ),
      SavedDevice,
      PrefetchHooks Function()
    >;
typedef $$NodeNamesTableCreateCompanionBuilder = NodeNamesCompanion Function({
  required String controllerId,
  required String nodeMac,
  required String name,
  Value<int> rowid,
});
typedef $$NodeNamesTableUpdateCompanionBuilder = NodeNamesCompanion Function({
  Value<String> controllerId,
  Value<String> nodeMac,
  Value<String> name,
  Value<int> rowid,
});

class $$NodeNamesTableFilterComposer
    extends Composer<_$AppDatabase, $NodeNamesTable> {
  $$NodeNamesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get controllerId => $composableBuilder(
    column: $table.controllerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nodeMac => $composableBuilder(
    column: $table.nodeMac,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NodeNamesTableOrderingComposer
    extends Composer<_$AppDatabase, $NodeNamesTable> {
  $$NodeNamesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get controllerId => $composableBuilder(
    column: $table.controllerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nodeMac => $composableBuilder(
    column: $table.nodeMac,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NodeNamesTableAnnotationComposer
    extends Composer<_$AppDatabase, $NodeNamesTable> {
  $$NodeNamesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get controllerId => $composableBuilder(
    column: $table.controllerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nodeMac =>
      $composableBuilder(column: $table.nodeMac, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);
}

class $$NodeNamesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $NodeNamesTable,
          NodeName,
          $$NodeNamesTableFilterComposer,
          $$NodeNamesTableOrderingComposer,
          $$NodeNamesTableAnnotationComposer,
          $$NodeNamesTableCreateCompanionBuilder,
          $$NodeNamesTableUpdateCompanionBuilder,
          (NodeName, BaseReferences<_$AppDatabase, $NodeNamesTable, NodeName>),
          NodeName,
          PrefetchHooks Function()
        > {
  $$NodeNamesTableTableManager(_$AppDatabase db, $NodeNamesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NodeNamesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NodeNamesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NodeNamesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> controllerId = const Value.absent(),
                Value<String> nodeMac = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NodeNamesCompanion(
                controllerId: controllerId,
                nodeMac: nodeMac,
                name: name,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String controllerId,
                required String nodeMac,
                required String name,
                Value<int> rowid = const Value.absent(),
              }) => NodeNamesCompanion.insert(
                controllerId: controllerId,
                nodeMac: nodeMac,
                name: name,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NodeNamesTable, NodeName>(table),
                  BaseReferences<_$AppDatabase, $NodeNamesTable, NodeName>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NodeNamesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $NodeNamesTable,
      NodeName,
      $$NodeNamesTableFilterComposer,
      $$NodeNamesTableOrderingComposer,
      $$NodeNamesTableAnnotationComposer,
      $$NodeNamesTableCreateCompanionBuilder,
      $$NodeNamesTableUpdateCompanionBuilder,
      (NodeName, BaseReferences<_$AppDatabase, $NodeNamesTable, NodeName>),
      NodeName,
      PrefetchHooks Function()
    >;
typedef $$DiagnosticRecordsTableCreateCompanionBuilder =
    DiagnosticRecordsCompanion Function({
      required String controllerId,
      required String nodeMac,
      required String recordId,
      required DateTime receivedAt,
      required String payload,
      Value<int> rowid,
    });
typedef $$DiagnosticRecordsTableUpdateCompanionBuilder =
    DiagnosticRecordsCompanion Function({
      Value<String> controllerId,
      Value<String> nodeMac,
      Value<String> recordId,
      Value<DateTime> receivedAt,
      Value<String> payload,
      Value<int> rowid,
    });

class $$DiagnosticRecordsTableFilterComposer
    extends Composer<_$AppDatabase, $DiagnosticRecordsTable> {
  $$DiagnosticRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get controllerId => $composableBuilder(
    column: $table.controllerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nodeMac => $composableBuilder(
    column: $table.nodeMac,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get receivedAt => $composableBuilder(
    column: $table.receivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DiagnosticRecordsTableOrderingComposer
    extends Composer<_$AppDatabase, $DiagnosticRecordsTable> {
  $$DiagnosticRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get controllerId => $composableBuilder(
    column: $table.controllerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nodeMac => $composableBuilder(
    column: $table.nodeMac,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get receivedAt => $composableBuilder(
    column: $table.receivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DiagnosticRecordsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DiagnosticRecordsTable> {
  $$DiagnosticRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get controllerId => $composableBuilder(
    column: $table.controllerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nodeMac =>
      $composableBuilder(column: $table.nodeMac, builder: (column) => column);

  GeneratedColumn<String> get recordId =>
      $composableBuilder(column: $table.recordId, builder: (column) => column);

  GeneratedColumn<DateTime> get receivedAt => $composableBuilder(
    column: $table.receivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);
}

class $$DiagnosticRecordsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DiagnosticRecordsTable,
          DiagnosticRecord,
          $$DiagnosticRecordsTableFilterComposer,
          $$DiagnosticRecordsTableOrderingComposer,
          $$DiagnosticRecordsTableAnnotationComposer,
          $$DiagnosticRecordsTableCreateCompanionBuilder,
          $$DiagnosticRecordsTableUpdateCompanionBuilder,
          (
            DiagnosticRecord,
            BaseReferences<
              _$AppDatabase,
              $DiagnosticRecordsTable,
              DiagnosticRecord
            >,
          ),
          DiagnosticRecord,
          PrefetchHooks Function()
        > {
  $$DiagnosticRecordsTableTableManager(
    _$AppDatabase db,
    $DiagnosticRecordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DiagnosticRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DiagnosticRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DiagnosticRecordsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> controllerId = const Value.absent(),
                Value<String> nodeMac = const Value.absent(),
                Value<String> recordId = const Value.absent(),
                Value<DateTime> receivedAt = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DiagnosticRecordsCompanion(
                controllerId: controllerId,
                nodeMac: nodeMac,
                recordId: recordId,
                receivedAt: receivedAt,
                payload: payload,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String controllerId,
                required String nodeMac,
                required String recordId,
                required DateTime receivedAt,
                required String payload,
                Value<int> rowid = const Value.absent(),
              }) => DiagnosticRecordsCompanion.insert(
                controllerId: controllerId,
                nodeMac: nodeMac,
                recordId: recordId,
                receivedAt: receivedAt,
                payload: payload,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DiagnosticRecordsTable, DiagnosticRecord>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $DiagnosticRecordsTable,
                    DiagnosticRecord
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DiagnosticRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DiagnosticRecordsTable,
      DiagnosticRecord,
      $$DiagnosticRecordsTableFilterComposer,
      $$DiagnosticRecordsTableOrderingComposer,
      $$DiagnosticRecordsTableAnnotationComposer,
      $$DiagnosticRecordsTableCreateCompanionBuilder,
      $$DiagnosticRecordsTableUpdateCompanionBuilder,
      (
        DiagnosticRecord,
        BaseReferences<
          _$AppDatabase,
          $DiagnosticRecordsTable,
          DiagnosticRecord
        >,
      ),
      DiagnosticRecord,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SavedDevicesTableTableManager get savedDevices =>
      $$SavedDevicesTableTableManager(_db, _db.savedDevices);
  $$NodeNamesTableTableManager get nodeNames =>
      $$NodeNamesTableTableManager(_db, _db.nodeNames);
  $$DiagnosticRecordsTableTableManager get diagnosticRecords =>
      $$DiagnosticRecordsTableTableManager(_db, _db.diagnosticRecords);
}
