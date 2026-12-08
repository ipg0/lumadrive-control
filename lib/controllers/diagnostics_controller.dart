import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/controllers/ble_controller.dart';
import 'package:lumadrive_control/controllers/mesh_controller.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/ble_repository.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/repositories/diagnostics_client.dart';
import 'package:lumadrive_control/utils/stringify_mac.dart';

class NodeDiagnostics {
  static final _ageClock = Stopwatch()..start();
  static int get monotonicNowMs => _ageClock.elapsedMilliseconds;
  final DiagnosticSnapshot? snapshot;
  final DateTime? receivedAt;
  final int sourceAgeMs;
  final bool cached;
  final String? error;
  final List<DiagnosticEvent> events;
  final List<DiagnosticSnapshot> incidents;
  final DiagnosticSnapshot? fullSnapshot;
  final DateTime? fullReceivedAt;
  final int fullSourceAgeMs;
  final int? receivedTickMs, fullReceivedTickMs;
  const NodeDiagnostics({
    this.snapshot,
    this.receivedAt,
    this.sourceAgeMs = 0,
    this.cached = false,
    this.error,
    this.events = const [],
    this.incidents = const [],
    this.fullSnapshot,
    this.fullReceivedAt,
    this.fullSourceAgeMs = 0,
    this.receivedTickMs,
    this.fullReceivedTickMs,
  });
  static int elapsed(DateTime? wall, int? tick) {
    final monotonic = tick == null ? 0 : monotonicNowMs - tick;
    final wallElapsed = wall == null
        ? 0
        : DateTime.now().difference(wall).inMilliseconds;
    final delta = monotonic > wallElapsed ? monotonic : wallElapsed;
    return delta < 0 ? 0 : delta;
  }

  int get ageMs => sourceAgeMs + elapsed(receivedAt, receivedTickMs);
  int get detailsAgeMs {
    if (fullReceivedAt == null) return ageMs;
    final phoneAge =
        fullSourceAgeMs + elapsed(fullReceivedAt, fullReceivedTickMs);
    if (snapshot != null &&
        fullSnapshot != null &&
        snapshot!.bootId == fullSnapshot!.bootId) {
      final uptimeDelta = snapshot!.uptimeMs - fullSnapshot!.uptimeMs;
      if (!uptimeDelta.isNegative) {
        final deviceAge = uptimeDelta.toInt() + ageMs;
        if (deviceAge > phoneAge) return deviceAge;
      }
    }
    return phoneAge;
  }

  bool get stale => snapshot == null || error != null || ageMs > 90000;
  Map<String, Object?> toJson() => {
    'received_at': receivedAt?.toIso8601String(),
    'source_age_ms': ageMs,
    'cached': cached,
    'stale': stale,
    'error': error,
    'current': (fullSnapshot ?? snapshot)?.toProto3Json(),
    'summary': snapshot?.toProto3Json(),
    'decoded_metrics': (fullSnapshot ?? snapshot)?.metrics
        .map(
          (m) => {
            'id': m.id,
            'value': m.id == 50
                ? m.value.toString()
                : m.value.toStringUnsigned(),
            if (m.id == 50) 'unit': 'dBm',
          },
        )
        .toList(),
    'full_received_at': fullReceivedAt?.toIso8601String(),
    'full_age_ms': fullSnapshot == null ? null : detailsAgeMs,
    'previous': (fullSnapshot ?? snapshot)?.hasPrevious() == true
        ? (fullSnapshot ?? snapshot)!.previous.toProto3Json()
        : null,
    'events': events.map((e) => e.toProto3Json()).toList(),
    'incidents': incidents.map((e) => e.toProto3Json()).toList(),
    'missing_fields': [
      if (snapshot == null) 'snapshot',
      if ((fullSnapshot ?? snapshot)?.hasPrevious() != true)
        'previous_reset_context',
      if ((fullSnapshot ?? snapshot)?.tasks.isEmpty != false) 'tasks',
      if ((fullSnapshot ?? snapshot)?.drivers.isEmpty != false) 'rmt',
      if (events.isEmpty) 'events',
      if (incidents.isEmpty) 'persistent_incidents',
    ],
  };
}

final diagnosticsControllerProvider =
    NotifierProvider<DiagnosticsController, Map<String, NodeDiagnostics>>(
      DiagnosticsController.new,
    );

class DiagnosticsController extends Notifier<Map<String, NodeDiagnostics>> {
  DiagnosticsClient? _client;
  BleConnected? _connection;
  Timer? _timer;
  bool _refreshing = false;
  bool _detailsLoading = false;
  bool _disposed = false;
  int _generation = 0;
  String? _controllerId;
  MatrixStatus? playback;
  final peerDetails = <String, List<DiagnosticPeer>>{};
  final _archiveAttempts = <String, int>{};
  @override
  Map<String, NodeDiagnostics> build() {
    ref.listen(bleControllerProvider, (_, next) => _connect(next));
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
      _client?.close();
      ++_generation;
    });
    Future<void>.microtask(() {
      if (!_disposed) _connect(ref.read(bleControllerProvider));
    });
    return {};
  }

  void _connect(BleState connection) {
    if (_disposed) return;
    if (connection is BleConnected && identical(connection, _connection)) {
      return;
    }
    ++_generation;
    _timer?.cancel();
    _client?.close();
    _client = null;
    _connection = connection is BleConnected ? connection : null;
    if (connection is! BleConnected) {
      for (final mac in state.keys.toList()) {
        unawaited(refresh(mac));
      }
      return;
    }
    if (_controllerId != null && _controllerId != connection.device.remoteId) {
      state = {};
      peerDetails.clear();
      _archiveAttempts.clear();
    }
    _controllerId = connection.device.remoteId;
    try {
      _client = ref
          .read(bleRepositoryProvider)
          .diagnosticsClient(connection.lumadriveService);
    } catch (_) {
      _client = null;
    }
    _timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => refreshSummaries(),
    );
    unawaited(refreshSummaries());
  }

  static List<int> macBytes(String mac) =>
      mac.split(':').map((v) => int.parse(v, radix: 16)).toList();
  String playbackLabel(String mac) {
    final nodes = playback?.nodes.where(
      (n) => macBytesToString(n.nodeMac) == mac,
    );
    return nodes == null || nodes.isEmpty
        ? 'Playback unknown'
        : 'Playback ${nodes.first.state.name}';
  }

  Future<void> refreshSummaries() async {
    if (_disposed || _refreshing || _detailsLoading || _connection == null) {
      return;
    }
    _refreshing = true;
    final generation = _generation;
    try {
      final status = await ref
          .read(meshControllerProvider.notifier)
          .getMatrixStatus()
          .timeout(const Duration(seconds: 5));
      if (_disposed || generation != _generation) return;
      playback = status;
      final mesh = ref.read(meshControllerProvider).value;
      final macs = <String>{
        if (playback!.masterMac.length == 6)
          macBytesToString(playback!.masterMac),
        ...?mesh?.interopState.nodes.map((n) => macBytesToString(n.mac)),
      };
      for (final mac in macs) {
        if (generation != _generation || _detailsLoading) return;
        await refresh(mac);
      }
    } catch (_) {
      /* Keep the last snapshots during reconnects. */
    } finally {
      _refreshing = false;
    }
  }

  Future<void> refresh(String mac, {bool full = false}) async {
    final old = state[mac] ?? const NodeDiagnostics();
    final client = _client, connection = _connection, generation = _generation;
    if (client == null || connection == null) {
      state = {
        ...state,
        mac: NodeDiagnostics(
          snapshot: old.snapshot,
          receivedAt: old.receivedAt,
          sourceAgeMs: old.sourceAgeMs,
          cached: true,
          error: connection == null
              ? 'Disconnected'
              : 'Not supported by firmware',
          events: old.events,
          incidents: old.incidents,
          fullSnapshot: old.fullSnapshot,
          fullReceivedAt: old.fullReceivedAt,
          fullSourceAgeMs: old.fullSourceAgeMs,
          receivedTickMs: old.receivedTickMs,
          fullReceivedTickMs: old.fullReceivedTickMs,
        ),
      };
      return;
    }
    try {
      final data = await client.request(
        macBytes(mac),
        full
            ? DiagnosticRequest_Operation.FULL
            : DiagnosticRequest_Operation.SUMMARY,
      );
      if (generation != _generation) return;
      final snapshot = DiagnosticSnapshot.fromBuffer(data.bytes);
      if (snapshot.schemaVersion != 1) {
        throw const DiagnosticsUnavailable('Unsupported diagnostic schema');
      }
      final sameBoot = old.snapshot?.bootId == snapshot.bootId;
      state = {
        ...state,
        mac: NodeDiagnostics(
          snapshot: snapshot,
          receivedAt: DateTime.now().toUtc(),
          sourceAgeMs: data.cacheAgeMs,
          cached: data.cached,
          events: sameBoot ? old.events : const [],
          incidents: old.incidents,
          fullSnapshot: full
              ? snapshot
              : sameBoot
              ? old.fullSnapshot
              : null,
          fullReceivedAt: full
              ? DateTime.now().toUtc()
              : sameBoot
              ? old.fullReceivedAt
              : null,
          fullSourceAgeMs: full ? data.cacheAgeMs : old.fullSourceAgeMs,
          receivedTickMs: NodeDiagnostics.monotonicNowMs,
          fullReceivedTickMs: full
              ? NodeDiagnostics.monotonicNowMs
              : sameBoot
              ? old.fullReceivedTickMs
              : null,
        ),
      };
      try {
        if (old.snapshot?.bootId != snapshot.bootId) {
          await ref
              .read(databaseProvider)
              .saveDiagnosticRecord(
                connection.device.remoteId,
                mac,
                'boot:${snapshot.bootId.toStringUnsigned()}',
                jsonEncode({
                  'snapshot': snapshot.toProto3Json(),
                  'cached': data.cached,
                  'source_age_ms': data.cacheAgeMs,
                  'observed_at': DateTime.now().toUtc().toIso8601String(),
                }),
              );
          if (!snapshot.master && !_disposed && generation == _generation) {
            try {
              final retained = await client.request(
                macBytes(mac),
                DiagnosticRequest_Operation.PREVIOUS_SUMMARY,
              );
              if (_disposed || generation != _generation) return;
              final previous = DiagnosticSnapshot.fromBuffer(retained.bytes);
              if (previous.schemaVersion == 1 &&
                  previous.bootId != snapshot.bootId) {
                await ref
                    .read(databaseProvider)
                    .saveDiagnosticRecord(
                      connection.device.remoteId,
                      mac,
                      'boot:${previous.bootId.toStringUnsigned()}',
                      jsonEncode({
                        'snapshot': previous.toProto3Json(),
                        'cached': true,
                        'source': 'master_previous_summary',
                        'source_age_ms': retained.cacheAgeMs,
                        'observed_at': DateTime.now().toUtc().toIso8601String(),
                      }),
                    );
              }
            } catch (_) {
              // Older masters and a lost RAM cache have no previous summary.
            }
          }
        }
        if (full && snapshot.hasPrevious()) {
          await ref
              .read(databaseProvider)
              .saveDiagnosticRecord(
                connection.device.remoteId,
                mac,
                'reset:${snapshot.previous.bootId.toStringUnsigned()}',
                jsonEncode({'previous': snapshot.previous.toProto3Json()}),
              );
        }
      } catch (_) {
        /* Phone storage failure must not discard fresh telemetry. */
      }
      if (!full && !_disposed && generation == _generation) {
        if (!sameBoot) _archiveAttempts[mac] = 0;
        final reason = snapshot.hasPrevious()
            ? snapshot.previous.applicationReason
            : 0;
        final fault =
            (reason >= 4 && reason <= 8) ||
            (snapshot.resetReason >= 4 && snapshot.resetReason <= 7);
        if (snapshot.hasPrevious() &&
            fault &&
            state[mac]?.fullSnapshot?.bootId != snapshot.bootId &&
            (_archiveAttempts[mac] ?? 0) < 2) {
          _archiveAttempts[mac] = (_archiveAttempts[mac] ?? 0) + 1;
          await refresh(mac, full: true);
        }
      }
    } catch (error) {
      if (generation != _generation) return;
      state = {
        ...state,
        mac: NodeDiagnostics(
          snapshot: old.snapshot,
          receivedAt: old.receivedAt,
          sourceAgeMs: old.sourceAgeMs,
          cached: true,
          error: '$error',
          events: old.events,
          incidents: old.incidents,
          fullSnapshot: old.fullSnapshot,
          fullReceivedAt: old.fullReceivedAt,
          fullSourceAgeMs: old.fullSourceAgeMs,
          receivedTickMs: old.receivedTickMs,
          fullReceivedTickMs: old.fullReceivedTickMs,
        ),
      };
    }
  }

  Future<void> loadDetails(String mac) async {
    if (_detailsLoading) return;
    _detailsLoading = true;
    try {
      final wait = Stopwatch()..start();
      while (_refreshing && wait.elapsed < const Duration(seconds: 11)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await _loadDetails(mac);
    } finally {
      _detailsLoading = false;
    }
  }

  Future<void> _loadDetails(String mac) async {
    await refresh(mac, full: true);
    final client = _client, generation = _generation;
    if (client == null ||
        state[mac]?.snapshot == null ||
        state[mac]?.error != null) {
      return;
    }
    final events = <DiagnosticEvent>[];
    final incidents = <DiagnosticSnapshot>[];
    final errors = <String>[];
    final budget = Stopwatch()..start();
    var cursor = 0;
    try {
      for (var page = 0; page < 32; ++page) {
        if (budget.elapsed > const Duration(seconds: 20)) {
          throw TimeoutException('Partial journal: time budget reached');
        }
        final data = await client.request(
          macBytes(mac),
          DiagnosticRequest_Operation.EVENTS,
          cursor: cursor,
        );
        if (generation != _generation) return;
        final result = DiagnosticEvents.fromBuffer(data.bytes);
        if (result.bootId != state[mac]!.snapshot!.bootId) {
          throw const DiagnosticsUnavailable(
            'Boot changed while reading events',
          );
        }
        if (events.isNotEmpty &&
            result.events.isNotEmpty &&
            ((events.last.sequence + 1) & 0xffffffff) !=
                result.events.first.sequence) {
          throw const DiagnosticsUnavailable(
            'Partial journal: entries changed during pagination',
          );
        }
        events.addAll(result.events);
        if (result.complete || result.nextCursor == cursor) break;
        cursor = result.nextCursor;
      }
    } catch (e) {
      errors.add('Events: $e');
    }
    cursor = 0;
    try {
      for (var page = 0; page < 16; ++page) {
        if (budget.elapsed > const Duration(seconds: 20)) {
          throw TimeoutException('Partial history: time budget reached');
        }
        final data = await client.request(
          macBytes(mac),
          DiagnosticRequest_Operation.HISTORY,
          cursor: cursor,
        );
        if (generation != _generation) return;
        final result = DiagnosticHistory.fromBuffer(data.bytes);
        incidents.addAll(result.incidents);
        if (result.complete || result.nextCursor == cursor) break;
        cursor = result.nextCursor;
      }
    } catch (e) {
      errors.add('Persistent history: $e');
    }
    if (state[mac]?.snapshot?.master == true) {
      final peers = <DiagnosticPeer>[];
      cursor = 0;
      try {
        for (var page = 0; page < 16; ++page) {
          if (budget.elapsed > const Duration(seconds: 20)) {
            throw TimeoutException('Partial peer metrics');
          }
          final data = await client.request(
            macBytes(mac),
            DiagnosticRequest_Operation.PEERS,
            cursor: cursor,
          );
          if (generation != _generation) return;
          final result = DiagnosticPeers.fromBuffer(data.bytes);
          peers.addAll(result.peers);
          if (result.complete || result.nextCursor == cursor) break;
          cursor = result.nextCursor;
        }
      } catch (e) {
        errors.add('Peer metrics: $e');
      }
      peerDetails[mac] = peers;
    }
    if (generation != _generation) return;
    final old = state[mac]!;
    state = {
      ...state,
      mac: NodeDiagnostics(
        snapshot: old.snapshot,
        receivedAt: old.receivedAt,
        sourceAgeMs: old.sourceAgeMs,
        cached: old.cached,
        events: events,
        incidents: incidents,
        fullSnapshot: old.fullSnapshot,
        fullReceivedAt: old.fullReceivedAt,
        fullSourceAgeMs: old.fullSourceAgeMs,
        receivedTickMs: old.receivedTickMs,
        fullReceivedTickMs: old.fullReceivedTickMs,
        error: errors.isEmpty ? null : errors.join('\n'),
      ),
    };
    final connection = _connection;
    if (connection != null) {
      for (final incident in incidents) {
        final identity = incident.hasIncidentId()
            ? incident.incidentId.toStringUnsigned()
            : '${incident.bootId}:${incident.incidentSequence}';
        await ref
            .read(databaseProvider)
            .saveDiagnosticRecord(
              connection.device.remoteId,
              mac,
              'incident:$identity',
              jsonEncode(incident.toProto3Json()),
            );
      }
    }
  }

  Future<void> clearRemoteHistory(String mac) async {
    final client = _client;
    if (client == null) {
      throw const DiagnosticsUnavailable('Diagnostics not supported');
    }
    await client.request(
      macBytes(mac),
      DiagnosticRequest_Operation.CLEAR_HISTORY,
    );
    await loadDetails(mac);
  }

  Future<String> exportJson({String? mac}) async {
    final controller = _controllerId;
    final nodes = <String, Object?>{};
    final known = {
      ...state.keys,
      ...?ref
          .read(meshControllerProvider)
          .value
          ?.interopState
          .nodes
          .map((n) => macBytesToString(n.mac)),
      if (playback?.masterMac.length == 6)
        macBytesToString(playback!.masterMac),
      ?mac,
    };
    for (final key in known.where((key) => mac == null || key == mac)) {
      final data =
          state[key] ?? const NodeDiagnostics(error: 'No observations');
      final history = controller == null
          ? const []
          : await ref
                .read(databaseProvider)
                .readDiagnosticHistory(controller, key);
      nodes[key] = {
        ...data.toJson(),
        'master_peer_metrics': peerDetails[key]
            ?.map((p) => p.toProto3Json())
            .toList(),
        'node_mac': key,
        'local_history': history
            .map(
              (r) => {
                'received_at': r.receivedAt.toIso8601String(),
                'record_id': r.recordId,
                'payload': jsonDecode(r.payload),
              },
            )
            .toList(),
      };
    }
    return const JsonEncoder.withIndent('  ').convert({
      'schema_version': 1,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'controller_id': controller,
      'history_scope':
          'Observed while app connected; bounded to 100 records per node',
      'nodes': nodes,
    });
  }
}
