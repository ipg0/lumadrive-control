import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/controllers/diagnostics_controller.dart';
import 'package:lumadrive_control/data/database.dart';
import 'package:lumadrive_control/repositories/database_repository.dart';
import 'package:lumadrive_control/utils/stringify_mac.dart';

const diagnosticMetricLabels = <int, String>{
  1: 'Heap free · bytes',
  2: 'Heap minimum · bytes',
  3: 'Largest internal block · bytes',
  4: 'Minimum observed largest internal block · bytes',
  5: 'Allocation failures',
  6: 'Last failed allocation · bytes',
  7: 'Last allocation capabilities',
  8: 'RX packets',
  9: 'TX API calls',
  10: 'TX API failures',
  11: 'TX delivery failures',
  12: 'RX queue drops',
  13: 'RX queue high water',
  14: 'Heartbeat received',
  15: 'Heartbeat replies enqueued',
  16: 'Rejected clock samples',
  17: 'Last RX age · ms',
  18: 'Last sync age · ms',
  19: 'Last heartbeat age · ms',
  20: 'Last sync rejection code',
  21: 'Master session',
  22: 'Session changes',
  23: 'Wi-Fi channel',
  24: 'Radio state',
  25: 'Reconnects',
  26: 'Radio reinitializations',
  27: 'Matrix completed iterations',
  28: 'Matrix maximum iteration · µs',
  29: 'Matrix stage',
  30: 'Mesh RX completed packets',
  31: 'Definitions rejected',
  32: 'Snapshots rejected',
  33: 'Priority queue high water',
  34: 'Command queue high water',
  35: 'GPIO queue high water',
  36: 'Transfer stage',
  37: 'Transfer error',
  38: 'Command sequence',
  39: 'GPIO sequence',
  40: 'Wake count',
  41: 'Standby count',
  42: 'Active time · ms',
  43: 'Standby total · ms',
  44: 'Continuous standby · ms',
  45: 'Wakeup causes bitmask',
  46: 'Persistent storage (0 ready / 1 absent / 2 error / 3 rate limit)',
  47: 'Incident write attempts · RTC chain',
  48: 'Recovery attempts',
  49: 'Safe outputs mode',
  50: 'Last received RSSI · dBm',
  51: 'Heap sample age at snapshot · ms',
  52: 'Diagnostic queue drops',
  53: 'Supervisor status',
};
const diagnosticEventLabels = [
  'Unknown',
  'Boot',
  'Standby enter',
  'Standby exit',
  'Master lost',
  'Master found',
  'Session changed',
  'Clock sample rejected',
  'RMT timeout',
  'RMT recovery failed',
  'Allocation failed',
  'Definitions rejected',
  'Snapshot rejected',
  'Queue overflow',
  'Task stalled',
  'Radio reinit',
  'OTA started',
  'OTA completed',
  'OTA failed',
  'Restart requested',
  'Recovery succeeded',
  'Recovery failed',
  'Diagnostics dropped',
  'RMT transmit failed',
];
const diagnosticResetLabels = [
  'Unknown',
  'Manual',
  'Maintenance',
  'OTA completed',
  'Matrix stalled',
  'Mesh RX stalled',
  'RMT recovery failed',
  'Radio recovery failed',
  'Critical heap',
  'Configuration changed',
];
const diagnosticPowerLabels = ['Unknown', 'Active', 'Standby', 'Transitioning'];
String diagnosticLabel(List<String> labels, int id) =>
    id >= 0 && id < labels.length ? labels[id] : 'Unknown ($id)';
String diagnosticUptime(int ms) {
  final duration = Duration(milliseconds: ms);
  return '${duration.inDays}d ${duration.inHours % 24}h ${duration.inMinutes % 60}m';
}

String diagnosticAge(int ms) {
  final duration = Duration(milliseconds: ms);
  if (duration.inDays > 0) return '${duration.inDays}d';
  if (duration.inHours > 0) {
    return '${duration.inHours}h ${duration.inMinutes % 60}m';
  }
  return '${duration.inSeconds}s';
}

String diagnosticMonitor(int? flags) {
  if (flags == null) return 'Monitor unknown';
  if ((flags & 1) != 0) return 'Safe outputs';
  if ((flags & 2) != 0) return 'Recovery active';
  if ((flags & 4) != 0) return 'Low heap';
  if ((flags & 8) != 0) return 'Radio error';
  if ((flags & 0x80000000) != 0) return 'Monitor initializing';
  return 'Monitor active';
}

Future<void> exportDiagnostics(
  BuildContext context,
  WidgetRef ref, {
  String? mac,
}) async {
  try {
    final json = await ref
        .read(diagnosticsControllerProvider.notifier)
        .exportJson(mac: mac);
    await FilePicker.platform.saveFile(
      dialogTitle: 'Export Lumadrive diagnostics',
      fileName:
          'lumadrive-diagnostics-${mac?.replaceAll(':', '') ?? 'all'}.json',
      bytes: Uint8List.fromList(utf8.encode(json)),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }
}

class DiagnosticsPanel extends ConsumerStatefulWidget {
  final String mac, controllerId;
  const DiagnosticsPanel({
    super.key,
    required this.mac,
    required this.controllerId,
  });
  @override
  ConsumerState<DiagnosticsPanel> createState() => _DiagnosticsPanelState();
}

class _DiagnosticsPanelState extends ConsumerState<DiagnosticsPanel> {
  bool loading = false;
  String? actionError;
  List<DiagnosticRecord> history = [];
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(refresh);
  }

  Future<void> refresh() async {
    if (loading) return;
    setState(() {
      loading = true;
      actionError = null;
    });
    try {
      await ref
          .read(diagnosticsControllerProvider.notifier)
          .loadDetails(widget.mac);
      final rows = await ref
          .read(databaseProvider)
          .readDiagnosticHistory(widget.controllerId, widget.mac);
      if (mounted) setState(() => history = rows);
    } catch (e) {
      if (mounted) setState(() => actionError = '$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> clear(bool remote) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          remote ? 'Clear incidents on node?' : 'Clear local history?',
        ),
        content: Text(
          remote
              ? 'Delete only diagnostic incidents in diag_nvs on ${widget.mac}. Configuration is preserved.'
              : 'Delete this node’s history stored by this app. The node’s storage is preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      if (remote) {
        await ref
            .read(diagnosticsControllerProvider.notifier)
            .clearRemoteHistory(widget.mac);
      } else {
        await ref
            .read(databaseProvider)
            .clearDiagnosticHistory(widget.controllerId, widget.mac);
      }
      await refresh();
    } catch (e) {
      if (mounted) setState(() => actionError = '$e');
    }
  }

  Widget field(String name, Object? value) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 480;
      final label = Text(
        name,
        style: compact ? Theme.of(context).textTheme.bodySmall : null,
      );
      final text = SelectableText(
        value == null || value.toString().isEmpty
            ? 'No data'
            : value.toString(),
        textAlign: compact ? TextAlign.start : TextAlign.end,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [label, const SizedBox(height: 4), text],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: label),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: text),
                ],
              ),
      );
    },
  );
  Widget section(String title, List<Widget> children) => ExpansionTile(
    title: Text(title),
    initiallyExpanded: title == 'Current boot',
    childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
    children: children,
  );
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(diagnosticsControllerProvider)[widget.mac];
    final s = data?.fullSnapshot ?? data?.snapshot;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 850),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Diagnostics',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  SelectableText(widget.mac),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: loading ? null : refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Refresh'),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            exportDiagnostics(context, ref, mac: widget.mac),
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('Export JSON'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (loading) const LinearProgressIndicator(),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    if (data?.error != null || actionError != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(actionError ?? data!.error!),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: field(
                        'Snapshot freshness',
                        data?.receivedAt == null
                            ? 'No data'
                            : '${data!.stale || data.detailsAgeMs > 90000 ? 'Stale' : 'Available'} · ${diagnosticAge(data.detailsAgeMs)} old${data.cached ? ' · master cache' : ''}',
                      ),
                    ),
                    section('Current boot', [
                      field('boot_id', s?.bootId.toStringUnsigned()),
                      field('Firmware', s?.firmwareVersion),
                      field('Build', s?.buildId),
                      field(
                        'Monitor',
                        data?.snapshot == null
                            ? 'No data'
                            : data!.stale
                            ? 'Stale'
                            : diagnosticMonitor(
                                data.snapshot?.metrics
                                    .where((m) => m.id == 53)
                                    .firstOrNull
                                    ?.value
                                    .toInt(),
                              ),
                      ),
                      field(
                        'Uptime',
                        s == null ? null : diagnosticUptime(s.uptimeMs.toInt()),
                      ),
                      field('ESP reset reason', s?.resetReason),
                      field(
                        'Power',
                        s == null
                            ? null
                            : diagnosticLabel(
                                diagnosticPowerLabels,
                                s.powerState,
                              ),
                      ),
                      field(
                        'Playback',
                        ref
                            .read(diagnosticsControllerProvider.notifier)
                            .playbackLabel(widget.mac),
                      ),
                      field('Dropped events', s?.droppedEvents),
                    ]),
                    section('Memory, radio and playback', [
                      if (s == null || s.metrics.isEmpty)
                        field('Metrics', 'Not supported / no data'),
                      ...?s?.metrics.map(
                        (m) => field(
                          diagnosticMetricLabels[m.id] ?? 'Metric ${m.id}',
                          m.id == 50
                              ? m.value.toString()
                              : m.value.toStringUnsigned(),
                        ),
                      ),
                      ...?s?.aggregates.map(
                        (a) => field(
                          diagnosticLabel(diagnosticEventLabels, a.id),
                          '${a.count} times · ${a.firstMs}–${a.lastMs}ms · ${a.arg0}, ${a.arg1}',
                        ),
                      ),
                      if (s != null)
                        ...diagnosticMetricLabels.entries
                            .where((e) => !s.metrics.any((m) => m.id == e.key))
                            .map(
                              (e) => field(e.value, 'Not supported / no data'),
                            ),
                    ]),
                    section('Tasks and RMT', [
                      if (s?.tasks.isEmpty != false)
                        field('Tasks', 'Not supported / no data'),
                      ...?s?.tasks.map(
                        (t) => field(
                          ['Matrix', 'Mesh RX', 'RMT'].elementAtOrNull(t.id) ??
                              'Task ${t.id}',
                          'mode ${t.mode} · ${t.progressAgeMs}ms since progress\n${t.completed} completed · stack ${t.hasStackBytes() ? '${t.stackBytes}B' : 'No data'}',
                        ),
                      ),
                      if (s?.drivers.isEmpty != false)
                        field('RMT drivers', 'Not supported / no data'),
                      ...?s?.drivers.map(
                        (d) => field(
                          'RMT ${d.id}',
                          '${d.completed}/${d.started} completed\ntimeouts ${d.timeouts} · errors ${d.hasErrors() ? d.errors : 'No data'}\nrecoveries ${d.recovered} · failed ${d.failed}\nin flight ${d.inFlight} · error ${d.error}',
                        ),
                      ),
                    ]),
                    section(
                      'Previous reset · best effort RTC',
                      s?.hasPrevious() == true
                          ? [
                              field(
                                'Previous boot',
                                s!.previous.bootId.toStringUnsigned(),
                              ),
                              field(
                                'Previous uptime',
                                diagnosticUptime(s.previous.uptimeMs.toInt()),
                              ),
                              field(
                                'Application reason',
                                diagnosticLabel(
                                  diagnosticResetLabels,
                                  s.previous.applicationReason,
                                ),
                              ),
                              field(
                                'RTC chain boot count',
                                s.previous.rtcBootCount,
                              ),
                              field('Restart streak', s.previous.restartStreak),
                              field(
                                'Previous power',
                                s.previous.powerState.name.replaceFirst(
                                  'POWER_',
                                  '',
                                ),
                              ),
                              field(
                                'Previous matrix',
                                s.previous.matrixState.name.replaceFirst(
                                  'MATRIX_',
                                  '',
                                ),
                              ),
                              field(
                                'Previous radio',
                                s.previous.radioState.name.replaceFirst(
                                  'RADIO_',
                                  '',
                                ),
                              ),
                              field(
                                'Previous heap free',
                                (s.previous.heapValidMask & 1) == 0
                                    ? null
                                    : s.previous.heapFree,
                              ),
                              field(
                                'Previous largest block',
                                (s.previous.heapValidMask & 4) == 0
                                    ? null
                                    : s.previous.heapLargest,
                              ),
                              field(
                                'Checkpoint interval',
                                '${s.previous.checkpointIntervalMs}ms; not exact crash time',
                              ),
                              ...s.previous.events.map(
                                (e) => field(
                                  diagnosticLabel(diagnosticEventLabels, e.id),
                                  '${e.uptimeMs}ms · ${e.arg0}, ${e.arg1}',
                                ),
                              ),
                            ]
                          : [
                              field(
                                'Previous reset',
                                'No valid retained context',
                              ),
                            ],
                    ),
                    section('Events · current boot', [
                      if (data?.events.isEmpty != false)
                        field('Events', 'No data'),
                      ...?data?.events.map(
                        (e) => field(
                          '#${e.sequence} ${diagnosticLabel(diagnosticEventLabels, e.id)}',
                          '${e.uptimeMs}ms · ${e.arg0}, ${e.arg1}',
                        ),
                      ),
                    ]),
                    if (s?.master == true)
                      section('Master peer metrics', [
                        ...?ref
                            .read(diagnosticsControllerProvider.notifier)
                            .peerDetails[widget.mac]
                            ?.map(
                              (p) => field(
                                macBytesToString(p.nodeMac),
                                'Heartbeat: ${p.hasHeartbeatReceived() ? p.heartbeatReceived : 'No data'} · age ${p.hasHeartbeatAgeMs() ? '${p.heartbeatAgeMs}ms' : 'No data'}\n'
                                'Playback: ${p.hasPlaybackState() ? p.playbackState : 'Unknown'} · ACK ${p.hasAckCount() ? p.ackCount : 'No data'}\n'
                                'Transfer ${p.hasTransferState() ? p.transferState : 'Unknown'} · error ${p.hasTransferError() ? p.transferError : 'Unknown'}\n'
                                'Recoveries ${p.hasRecoveryCount() ? p.recoveryCount : 'Unknown'} · boot ${p.hasBootId() ? p.bootId : 'Unknown'}',
                              ),
                            ),
                      ]),
                    section('Persistent incidents · node', [
                      if (data?.incidents.isEmpty != false)
                        field(
                          'Incidents',
                          'None returned; check persistent storage status',
                        ),
                      ...?data?.incidents.map(
                        (i) => field(
                          'Boot ${i.bootId}',
                          diagnosticLabel(
                            diagnosticResetLabels,
                            i.previous.applicationReason,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: loading ? null : () => clear(true),
                        child: const Text('Clear incidents on node…'),
                      ),
                    ]),
                    section('Local history · this app', [
                      if (history.isEmpty)
                        field('History', 'No observations stored'),
                      ...history.map(
                        (h) => ListTile(
                          dense: true,
                          title: Text(h.recordId),
                          subtitle: Text(h.receivedAt.toIso8601String()),
                          onTap: () =>
                              Clipboard.setData(ClipboardData(text: h.payload)),
                        ),
                      ),
                      TextButton(
                        onPressed: loading ? null : () => clear(false),
                        child: const Text('Clear local history…'),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
