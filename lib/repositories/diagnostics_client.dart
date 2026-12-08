import 'dart:async';
import 'dart:math';

import 'package:lumadrive_control/generated/mesh.pb.dart';

abstract interface class DiagnosticsTransport {
  Future<void> write(List<int> bytes);
  Future<List<int>> read();
}

class DiagnosticsUnavailable implements Exception {
  final String message;
  const DiagnosticsUnavailable(this.message);
  @override
  String toString() => message;
}

class DiagnosticsPayload {
  final List<int> bytes;
  final bool cached;
  final int cacheAgeMs;
  const DiagnosticsPayload(this.bytes, this.cached, this.cacheAgeMs);
}

/// One bounded transaction per connection. No telemetry subscription or extra BLE notifications.
class DiagnosticsClient {
  final DiagnosticsTransport transport;
  final Duration timeout;
  int _requestId = Random.secure().nextInt(16383);
  bool _busy = false, _closed = false;
  DiagnosticsClient(
    this.transport, {
    this.timeout = const Duration(seconds: 10),
  });
  void close() => _closed = true;

  Future<DiagnosticsPayload> request(
    List<int> mac,
    DiagnosticRequest_Operation operation, {
    int cursor = 0,
  }) async {
    if (_closed) throw const DiagnosticsUnavailable('Disconnected');
    if (_busy) throw const DiagnosticsUnavailable('Diagnostics busy');
    if (mac.length != 6) throw ArgumentError('Expected mesh MAC (6 bytes)');
    _busy = true;
    try {
      final id = _requestId = _requestId % 16383 + 1;
      final timer = Stopwatch()..start();
      final bytes = <int>[];
      var op = operation;
      int? total;
      var cached = false, age = 0;
      while (timer.elapsed < timeout && !_closed) {
        final query = DiagnosticRequest(
          requestId: id,
          nodeMac: mac,
          operation: op,
          cursor: op == DiagnosticRequest_Operation.CHUNK
              ? bytes.length
              : cursor,
        ).writeToBuffer();
        if (query.length > 20) {
          throw StateError('Diagnostic request exceeds MTU 23');
        }
        Duration remaining() => timeout - timer.elapsed;
        await transport.write(query).timeout(remaining());
        DiagnosticResponse? reply;
        while (timer.elapsed < timeout && !_closed) {
          final raw = await transport.read().timeout(remaining());
          if (_closed) throw const DiagnosticsUnavailable('Disconnected');
          if (raw.isNotEmpty) {
            final value = DiagnosticResponse.fromBuffer(raw);
            if (value.requestId == id &&
                value.status != DiagnosticResponse_Status.PENDING) {
              reply = value;
              break;
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 80));
        }
        if (reply == null) break;
        if (reply.status != DiagnosticResponse_Status.OK) {
          throw DiagnosticsUnavailable(
            'Diagnostics: ${reply.status.name.toLowerCase()}',
          );
        }
        total ??= reply.total;
        if (reply.offset != bytes.length ||
            reply.total != total ||
            total > 3072 ||
            bytes.length + reply.data.length > total ||
            (!reply.complete && reply.data.isEmpty)) {
          throw const DiagnosticsUnavailable('Invalid diagnostic fragment');
        }
        cached = reply.cached;
        age = reply.cacheAgeMs.toInt();
        if (age < 0) {
          throw const DiagnosticsUnavailable('Invalid diagnostic cache age');
        }
        bytes.addAll(reply.data);
        if (reply.complete) {
          if (bytes.length != total) {
            throw const DiagnosticsUnavailable(
              'Incomplete diagnostic response',
            );
          }
          return DiagnosticsPayload(bytes, cached, age);
        }
        op = DiagnosticRequest_Operation.CHUNK;
      }
      throw TimeoutException(
        _closed ? 'Disconnected' : 'Diagnostic request timed out',
        timeout,
      );
    } finally {
      _busy = false;
    }
  }
}
