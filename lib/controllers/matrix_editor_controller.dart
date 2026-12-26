import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:lumadrive_control/controllers/draft_persistence.dart';
import 'package:lumadrive_control/generated/mesh.pb.dart';
import 'package:lumadrive_control/repositories/matrix_editor_repository.dart';
import 'package:lumadrive_control/utils/gradient_palette.dart';

const neverConditionValue = -4294967296;
const simpleEffectKinds = [
  MatrixEffect_Kind.STATIC_COLOR,
  MatrixEffect_Kind.DIMMING,
  MatrixEffect_Kind.BLINK,
  MatrixEffect_Kind.BREATHE,
  MatrixEffect_Kind.FLOWING_GRADIENT,
  MatrixEffect_Kind.RAINBOW,
  MatrixEffect_Kind.FILL,
  MatrixEffect_Kind.KEYFRAMES,
];
String effectKindLabel(MatrixEffect_Kind kind) => switch (kind) {
  MatrixEffect_Kind.STATIC_COLOR => 'Static color',
  MatrixEffect_Kind.DIMMING => 'Dimming',
  MatrixEffect_Kind.BLINK => 'Blink',
  MatrixEffect_Kind.BREATHE => 'Breathe',
  MatrixEffect_Kind.FLOWING_GRADIENT => 'Flowing gradient',
  MatrixEffect_Kind.RAINBOW => 'Rainbow',
  MatrixEffect_Kind.FILL => 'Fill',
  MatrixEffect_Kind.KEYFRAMES => 'Keyframes',
  _ => 'Unsupported animation',
};
String animationTitle(MatrixEffect effect) => effect.name.isEmpty
    ? '${effectKindLabel(effect.kind)} ${effect.id}'
    : effect.name;
MatrixEffect newSimpleAnimation() => MatrixEffect(
  kind: MatrixEffect_Kind.STATIC_COLOR,
  red: 255,
  alpha: 255,
  periodMs: 1000,
);
String entryTitle(MatrixEntry entry) =>
    entry.name.isEmpty ? 'Entry ${entry.id}' : entry.name;
String gpioInputLabel(MatrixInputNode? node, int pin) {
  final label = node?.gpioLabels
      .where((label) => label.gpio == pin && label.displayNumber < 65535)
      .firstOrNull;
  return 'GPIO ${label?.displayNumber ?? pin}';
}

String uniqueSuggestedName(String base, Iterable<String> existing) {
  final used = existing.map((name) => name.trim().toLowerCase()).toSet();
  String candidate(int index) {
    final suffix = index == 1 ? '' : ' $index';
    return '${String.fromCharCodes(base.runes.take(32 - suffix.length)).trimRight()}$suffix';
  }

  var index = 1;
  while (used.contains(candidate(index).toLowerCase())) {
    index++;
  }
  return candidate(index);
}

MatrixUpdate matrixPatch(MatrixConfig config) => MatrixUpdate(
  effects: config.effects,
  sources: config.sources,
  conditions: config.conditions,
  entries: config.entries,
  modes: config.modes,
  activeModeId: config.activeModeId,
  signals: config.signals,
);
bool sameMatrix(MatrixConfig a, MatrixConfig b) =>
    listEquals(matrixPatch(a).writeToBuffer(), matrixPatch(b).writeToBuffer());
bool sameMatrixEntries(MatrixConfig a, MatrixConfig b) {
  MatrixUpdate entries(MatrixConfig config) => matrixPatch(config)
    ..modes.clear()
    ..activeModeId = 0;
  return listEquals(entries(a).writeToBuffer(), entries(b).writeToBuffer());
}

bool sameModeDefinitions(MatrixConfig a, MatrixConfig b) => listEquals(
  MatrixUpdate(modes: a.modes).writeToBuffer(),
  MatrixUpdate(modes: b.modes).writeToBuffer(),
);

class MatrixEditorController extends ChangeNotifier {
  String gpioLabel(List<int> mac, int pin) => gpioInputLabel(
    document?.nodes.where((node) => listEquals(node.nodeMac, mac)).firstOrNull,
    pin,
  );
  final MatrixEditorRepository repository;
  final MatrixDraftStore store;
  final Duration pollInterval;
  MatrixDocument? document;
  MatrixDocument? currentDocument;
  bool readingCurrent = false;
  MatrixConfig config = MatrixConfig(schemaVersion: 0);
  MatrixStatus? deployment;
  bool loading = true,
      connected = false,
      refreshing = false,
      applying = false,
      conflict = false,
      editing = false;
  String? error, notice;
  double? progress;
  bool _disposed = false;
  int _connectionGeneration = 0;
  Timer? _poll;
  bool _active = true;
  void setActive(bool active) {
    if (_active == active || _disposed) return;
    _active = active;
    _poll?.cancel();
    _poll = null;
    if (active && !loading) {
      unawaited(refresh());
      _startPolling();
    }
  }

  void _startPolling() {
    if (!_disposed && _active && pollInterval > Duration.zero) {
      _poll?.cancel();
      _poll = Timer.periodic(pollInterval, (_) => unawaited(refresh()));
    }
  }

  Completer<void>? _refreshDone;
  late final draftPersistence = DraftPersistence(onChanged: _changed);
  MatrixConfig? _formDraft, _formSaved;
  void beginForm() {
    _formDraft = config.deepCopy();
    _formSaved = saved;
    editing = true;
  }

  void endForm({bool discard = false}) {
    if (discard && _formDraft != null && _formSaved != null) {
      config = _restoredForm();
    }
    editing = false;
    _formDraft = _formSaved = null;
    _persist();
    _changed();
  }

  MatrixConfig _restoredForm() {
    final restored = _formDraft!.deepCopy(), current = saved;
    // Save and test is permanent. Cancel only rolls back local form changes.
    for (final effect in current.effects) {
      final before = _formSaved!.effects
          .where((e) => e.id == effect.id)
          .firstOrNull;
      if (before == effect) continue;
      final index = restored.effects.indexWhere((e) => e.id == effect.id);
      if (index < 0) {
        restored.effects.add(effect.deepCopy());
      } else {
        restored.effects[index] = effect.deepCopy();
      }
    }
    for (final signal in current.signals) {
      final before = _formSaved!.signals
          .where((s) => s.id == signal.id)
          .firstOrNull;
      if (before == signal) continue;
      final index = restored.signals.indexWhere((s) => s.id == signal.id);
      if (index < 0) {
        restored.signals.add(signal.deepCopy());
      } else {
        restored.signals[index] = signal.deepCopy();
      }
    }
    return restored;
  }

  MatrixEditorController({
    required this.repository,
    required this.store,
    this.pollInterval = const Duration(seconds: 3),
  });
  MatrixConfig get saved => document == null
      ? MatrixConfig(schemaVersion: 0)
      : MatrixConfig.fromBuffer(document!.config);
  bool get dirty => document != null && !sameMatrix(config, saved);
  bool get canApply =>
      connected &&
      dirty &&
      !readingCurrent &&
      !applying &&
      !editing &&
      !conflict &&
      validationError == null;
  int get canvasSize => config.layout.fold(
    0,
    (value, row) => math.max(value, math.max(row.from, row.to)),
  );
  MatrixEffect? effect(int id) =>
      config.effects.where((item) => item.id == id).firstOrNull;
  MatrixSource? source(int id) =>
      config.sources.where((item) => item.id == id).firstOrNull;
  String? get validationError => _validationError(config);
  String? _validationError(MatrixConfig config) {
    if (config.schemaVersion != 0) return 'Unsupported configuration format.';
    if ([
      config.effects.length,
      config.sources.length,
      config.conditions.length,
      config.entries.length,
      config.modes.length,
      config.signals.length,
    ].any((n) => n > 32)) {
      return 'Up to 32 entries and 32 definitions per type are supported.';
    }
    for (final ids in [
      config.effects.map((e) => e.id),
      config.sources.map((e) => e.id),
      config.conditions.map((e) => e.id),
      config.entries.map((e) => e.id),
      config.modes.map((e) => e.id),
      config.signals.map((e) => e.id),
    ]) {
      if (ids.any((id) => id <= 0 || id > 0xffffffff) ||
          ids.toSet().length != ids.length) {
        return 'Definition IDs must be unique and nonzero.';
      }
    }
    if (config.entries.isNotEmpty && config.layout.isEmpty) {
      return 'Configure the car layout before adding playback entries.';
    }
    for (final e in config.effects) {
      if (e.kind != MatrixEffect_Kind.STATIC_COLOR && e.hasModulation()) {
        final m = e.modulation;
        if (!m.minimum.isFinite ||
            !m.maximum.isFinite ||
            m.minimum >= m.maximum ||
            !config.signals.any((signal) => signal.id == m.signalId)) {
          return 'Invalid animation modulation or missing signal.';
        }
      }
      final extent = config.layout.fold<int>(
        0,
        (n, row) => math.max(n, math.max(row.from, row.to)),
      );
      if ((e.kind == MatrixEffect_Kind.KEYFRAMES &&
              (e.hasRegionStart() || e.hasRegionEnd())) ||
          (e.hasRegionStart() &&
              (e.regionStart >= 65536 ||
                  (extent > 0 && e.regionStart >= extent))) ||
          (e.hasRegionEnd() &&
              (e.regionEnd == 0 ||
                  e.regionEnd > 65536 ||
                  (extent > 0 && e.regionEnd > extent))) ||
          (e.hasRegionStart() &&
              e.hasRegionEnd() &&
              e.regionStart >= e.regionEnd)) {
        return 'Invalid animation region.';
      }
      if (utf8.encode(e.name).length > 128) {
        return 'Animation name is too long.';
      }
      if (!simpleEffectKinds.contains(e.kind) &&
          e.kind != MatrixEffect_Kind.KEYFRAMES) {
        return 'Unsupported animation type.';
      }
      if ([e.red, e.green, e.blue, e.alpha].any((v) => v < 0 || v > 255)) {
        return 'Colors must be between 0 and 255.';
      }
      if (e.kind == MatrixEffect_Kind.DIMMING &&
          (e.red != 0 || e.green != 0 || e.blue != 0)) {
        return 'Dimming color must be black.';
      }
      if ([
        e.durationMs,
        e.periodMs,
        e.wavelengthPixels,
      ].any((v) => v < 0 || v > 0xffffffff)) {
        return 'Animation timing and wavelength are out of range.';
      }
      if (e.hasSecondaryColor() &&
          [
            e.secondaryColor.red,
            e.secondaryColor.green,
            e.secondaryColor.blue,
            e.secondaryColor.alpha,
          ].any((v) => v < 0 || v > 255)) {
        return 'Colors must be between 0 and 255.';
      }
      if (e.gradientColors.length > maxGradientColors ||
          e.gradientColors.any(
            (color) => [
              color.red,
              color.green,
              color.blue,
              color.alpha,
            ].any((value) => value < 0 || value > 255),
          )) {
        return 'Gradients support up to $maxGradientColors RGBA colors, with channels between 0 and 255.';
      }
      if (e.gradientColors.isNotEmpty &&
          e.kind != MatrixEffect_Kind.FLOWING_GRADIENT &&
          e.kind != MatrixEffect_Kind.BREATHE) {
        return 'Palette colors require a gradient or breathe animation.';
      }
      if (e.kind == MatrixEffect_Kind.BREATHE && e.gradientColors.length == 1) {
        return 'A color cycle needs at least two colors.';
      }
      if (e.periodMs == 1) return 'Animation periods must be at least 2 ms.';
      if (e.kind == MatrixEffect_Kind.FILL && !e.loop && e.durationMs < 2) {
        return 'A one-shot fill needs a duration of at least 2 ms.';
      }
      if (e.kind == MatrixEffect_Kind.BLINK &&
          (e.dutyPercent < 0 || e.dutyPercent > 100)) {
        return 'Blink duty must be between 1 and 100%.';
      }
      if (e.kind == MatrixEffect_Kind.FLOWING_GRADIENT &&
          (e.gradientColors.length == 1 ||
              (e.gradientColors.isEmpty && !e.hasSecondaryColor()))) {
        return 'A gradient needs 2–$maxGradientColors colors.';
      }
    }
    for (final signal in config.signals) {
      if (signal.name.trim().isEmpty ||
          utf8.encode(signal.name).length > 32 ||
          !signal.amplitude.isFinite ||
          !signal.offset.isFinite ||
          !signal.phase.isFinite ||
          signal.kind == SignalGenerator_Kind.SIGNAL_UNSPECIFIED ||
          (signal.kind != SignalGenerator_Kind.SENSOR &&
              signal.periodMs < 20)) {
        return 'Invalid signal generator.';
      }
    }
    for (final entry in config.entries) {
      if (!config.effects.any((effect) => effect.id == entry.effectId) ||
          !config.sources.any((source) => source.id == entry.sourceId) ||
          !config.conditions.any((c) => c.id == entry.conditionId)) {
        return 'An entry has an invalid animation, trigger or condition.';
      }
      if (entry.priority < 0 || entry.priority > 255) {
        return 'Priorities must be between 0 and 255.';
      }
      if (utf8.encode(entry.name).length > 128) {
        return 'Entry name is too long.';
      }
      if (entry.opaqueBackground &&
          config.sources.any(
            (source) =>
                source.id == entry.sourceId &&
                source.kind == MatrixSource_Kind.DEFAULT_STATE,
          )) {
        return 'Default-state entries require a transparent background.';
      }
    }
    for (final s in config.sources) {
      if (s.kind == MatrixSource_Kind.DEFAULT_STATE ||
          s.kind == MatrixSource_Kind.ON_BOOT ||
          s.kind == MatrixSource_Kind.ON_MODE_SWITCHED) {
        continue;
      }
      if (s.kind != MatrixSource_Kind.GPIO_EDGE ||
          s.nodeMac.length != 6 ||
          s.nodeMac.every((v) => v == 0) ||
          (s.nodeMac.first & 1) != 0 ||
          s.gpio < 0 ||
          s.gpio > 39) {
        return 'Invalid GPIO trigger.';
      }
      final node = document?.nodes
          .where((n) => listEquals(n.nodeMac, s.nodeMac))
          .firstOrNull;
      if (node?.known == true && !node!.gpios.contains(s.gpio)) {
        return '${gpioLabel(s.nodeMac, s.gpio)} is not provisioned on its node.';
      }
    }
    if (config.activeModeId != 0 &&
        !config.modes.any((m) => m.id == config.activeModeId)) {
      return 'Invalid active mode.';
    }
    if (config.modes.any(
      (m) => m.name.trim().isEmpty || utf8.encode(m.name).length > 128,
    )) {
      return 'Mode names must be 1–128 bytes.';
    }
    final conditions = {for (final c in config.conditions) c.id: c};
    final visiting = <int>{}, visited = <int>{};
    bool validGpioCondition(MatrixCondition c) {
      if (c.nodeMac.length != 6 ||
          c.nodeMac.every((b) => b == 0) ||
          (c.nodeMac.first & 1) != 0 ||
          c.gpio > 39) {
        return false;
      }
      final node = document?.nodes
          .where((n) => listEquals(n.nodeMac, c.nodeMac))
          .firstOrNull;
      return node == null || !node.known || node.gpios.contains(c.gpio);
    }

    bool validCondition(int id) {
      final c = conditions[id];
      if (c == null || visiting.contains(id)) return false;
      if (visited.contains(id)) return true;
      visiting.add(id);
      final valid =
          c.kind == MatrixCondition_Kind.ALWAYS ||
          c.kind == MatrixCondition_Kind.NEVER ||
          (c.kind == MatrixCondition_Kind.GPIO_STATE &&
              validGpioCondition(c)) ||
          (c.kind == MatrixCondition_Kind.MODE &&
              config.modes.any((m) => m.id == c.modeId)) ||
          ((c.kind == MatrixCondition_Kind.AND ||
                  c.kind == MatrixCondition_Kind.OR) &&
              validCondition(c.leftId) &&
              validCondition(c.rightId));
      visiting.remove(id);
      if (valid) visited.add(id);
      return valid;
    }

    if (conditions.length != config.conditions.length ||
        conditions.keys.any((id) => !validCondition(id))) {
      return 'Invalid or cyclic condition.';
    }
    if (config.writeToBuffer().length > 16384 ||
        matrixPatch(config).writeToBuffer().length + 24 > 16384) {
      return 'Configuration exceeds 16 KiB.';
    }
    return null;
  }

  Future<void>? _initialization;
  Future<void> initialize() => _initialization ??= _initialize();
  Future<void> _initialize() async {
    try {
      final draft = await store.read();
      if (_disposed) return;
      if (draft != null) {
        document = draft.document;
        config = draft.config;
        loading = false;
        connectionChanged(false);
      }
    } catch (_) {
      notice = 'Could not read the local draft.';
    }
    await refresh();
    _startPolling();
  }

  void connectionChanged(bool available) {
    if (_disposed) return;
    connected = available;
    if (available && _active) {
      unawaited(refresh());
    } else if (!available) {
      _connectionGeneration++;
      if (document != null) {
        final offline = document!.deepCopy();
        for (final node in offline.nodes) {
          node.online = false;
        }
        document = offline..freeze();
      }
      _changed();
    }
  }

  Future<void> refresh({bool discardDraft = false}) async {
    if (_disposed || refreshing || applying || editing || readingCurrent) {
      return;
    }
    refreshing = true;
    final connectionGeneration = _connectionGeneration;
    final done = _refreshDone = Completer<void>();
    _changed();
    try {
      var fresh = await repository.read();
      if (_disposed || connectionGeneration != _connectionGeneration) return;
      final status = await repository.status();
      if (_disposed || connectionGeneration != _connectionGeneration) return;
      if (fresh.config.isEmpty ||
          MatrixConfig.fromBuffer(fresh.config).schemaVersion != 0) {
        throw StateError('Unsupported configuration format');
      }
      final previous = document,
          incoming = MatrixConfig.fromBuffer(fresh.config);
      if (previous != null) {
        final cached = fresh.deepCopy();
        for (var i = 0; i < cached.nodes.length; i++) {
          final node = cached.nodes[i];
          final old = previous.nodes
              .where((n) => listEquals(n.nodeMac, node.nodeMac) && n.known)
              .firstOrNull;
          if (!node.known && !node.online && old != null) {
            cached.nodes[i] = old.deepCopy()..online = false;
          }
        }
        fresh = cached..freeze();
      }
      if (previous == null ||
          discardDraft ||
          !dirty ||
          sameMatrix(config, incoming)) {
        document = fresh;
        config = incoming;
        conflict = false;
      } else if (listEquals(previous.masterMac, fresh.masterMac) &&
          sameMatrixEntries(saved, incoming) &&
          _canMergeModes(incoming)) {
        final keepModes = !sameModeDefinitions(config, saved);
        final keepActive = config.activeModeId != saved.activeModeId;
        document = fresh;
        config.layout
          ..clear()
          ..addAll(incoming.layout);
        if (incoming.hasCenterIndex()) {
          config.centerIndex = incoming.centerIndex;
        } else {
          config.clearCenterIndex();
        }
        if (!keepModes) {
          config.modes
            ..clear()
            ..addAll(incoming.modes.map((mode) => mode.deepCopy()));
        }
        if (!keepActive) config.activeModeId = incoming.activeModeId;
        conflict = false;
      } else {
        conflict = true;
        document = previous.deepCopy()
          ..nodes.clear()
          ..nodes.addAll(fresh.nodes)
          ..freeze();
      }
      deployment = status;
      if (currentDocument?.revision != fresh.activeRevision) {
        currentDocument = null;
      }
      connected = true;
      error = null;
      _persist();
    } catch (e) {
      if (!_disposed && connectionGeneration == _connectionGeneration) {
        error = _message(e);
      }
    } finally {
      refreshing = false;
      _refreshDone = null;
      done.complete();
      loading = false;
      _changed();
    }
  }

  bool _canMergeModes(MatrixConfig incoming) {
    final base = saved;
    final localModes = !sameModeDefinitions(config, base);
    final remoteModes = !sameModeDefinitions(incoming, base);
    if (localModes && remoteModes && !sameModeDefinitions(config, incoming)) {
      return false;
    }
    final localActive = config.activeModeId != base.activeModeId;
    if (localActive &&
        incoming.activeModeId != base.activeModeId &&
        config.activeModeId != incoming.activeModeId) {
      return false;
    }
    final modes = localModes ? config.modes : incoming.modes;
    final active = localActive ? config.activeModeId : incoming.activeModeId;
    return active == 0 || modes.any((mode) => mode.id == active);
  }

  Future<void> discardDraft() async {
    if (_disposed ||
        refreshing ||
        applying ||
        editing ||
        readingCurrent ||
        document == null) {
      return;
    }
    try {
      await draftPersistence.clear(store.clear);
      if (_disposed) return;
      config = saved;
      conflict = false;
      notice = 'Local matrix draft discarded.';
      _changed();
      if (connected) await refresh(discardDraft: true);
    } catch (_) {
      notice = 'Could not discard the local draft.';
      _changed();
    }
  }

  int _id(Iterable<int> used) {
    final ids = used.toSet();
    var id = 1;
    while (ids.contains(id)) {
      id++;
    }
    return id;
  }

  bool saveEffect(MatrixEffect value) {
    if (_disposed || applying) return false;
    final existing = effect(value.id);
    if (existing == null && config.effects.length >= 32) {
      error = 'The animation library is full.';
      _changed();
      return false;
    }
    final next = value.deepCopy();
    if (next.id == 0) next.id = nextEffectId;
    final index = config.effects.indexWhere((e) => e.id == next.id);
    if (index < 0) {
      config.effects.add(next);
    } else {
      config.effects[index] = next;
    }
    _edited();
    return true;
  }

  int get nextEffectId => _id([
    ...config.effects.map((effect) => effect.id),
    ...saved.effects.map((effect) => effect.id),
  ]);
  int get nextSignalId => _id([
    ...config.signals.map((s) => s.id),
    ...saved.signals.map((s) => s.id),
  ]);
  String? modeNameError(String name, {int? excluding}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Enter a mode name.';
    if (utf8.encode(trimmed).length > 128) return 'Use a shorter mode name.';
    if (config.modes.any(
      (mode) =>
          mode.id != excluding &&
          mode.name.trim().toLowerCase() == trimmed.toLowerCase(),
    )) {
      return 'A mode with this name already exists.';
    }
    return null;
  }

  bool addMode(String name) {
    if (_disposed || applying || editing) {
      return false;
    }
    final invalid = modeNameError(name);
    if (config.modes.length >= 32 || invalid != null) {
      error = invalid ?? 'Up to 32 modes are supported.';
      _changed();
      return false;
    }
    config.modes.add(
      MatrixMode(
        id: _id(config.modes.map((mode) => mode.id)),
        name: name.trim(),
      ),
    );
    _edited();
    return true;
  }

  List<MatrixEntry> rulesForMode(int modeId) {
    final conditions = {
      for (final condition in config.conditions) condition.id: condition,
    };
    bool uses(int id, Set<int> visited) {
      if (!visited.add(id)) return false;
      final condition = conditions[id];
      if (condition == null) return false;
      if (condition.kind == MatrixCondition_Kind.MODE) {
        return condition.modeId == modeId;
      }
      if (condition.kind == MatrixCondition_Kind.AND ||
          condition.kind == MatrixCondition_Kind.OR) {
        return uses(condition.leftId, visited) ||
            uses(condition.rightId, visited);
      }
      return false;
    }

    return config.entries
        .where((entry) => uses(entry.conditionId, {}))
        .toList();
  }

  bool renameMode(int id, String name) {
    if (_disposed || applying || editing) return false;
    final mode = config.modes.where((mode) => mode.id == id).firstOrNull;
    final invalid = modeNameError(name, excluding: id);
    if (mode == null || invalid != null) {
      error = invalid ?? 'This mode is no longer available.';
      _changed();
      return false;
    }
    mode.name = name.trim();
    _edited();
    return true;
  }

  bool removeMode(int id) {
    if (_disposed || applying || editing) return false;
    final used = rulesForMode(id);
    if (id == 0 ||
        !config.modes.any((mode) => mode.id == id) ||
        used.isNotEmpty) {
      error = used.isNotEmpty
          ? 'This mode is used by ${used.length} rules. Update them before deleting it.'
          : 'This mode cannot be deleted.';
      _changed();
      return false;
    }
    config.modes.removeWhere((mode) => mode.id == id);
    if (config.activeModeId == id) config.activeModeId = 0;
    // Drop unused definitions so orphan MODE leaves do not invalidate the document.
    final conditions = {
      for (final condition in config.conditions) condition.id: condition,
    };
    final reachable = <int>{};
    void visit(int id) {
      if (!reachable.add(id)) return;
      final condition = conditions[id];
      if (condition?.kind == MatrixCondition_Kind.AND ||
          condition?.kind == MatrixCondition_Kind.OR) {
        visit(condition!.leftId);
        visit(condition.rightId);
      }
    }

    for (final entry in config.entries) {
      visit(entry.conditionId);
    }
    config.conditions.removeWhere(
      (condition) => !reachable.contains(condition.id),
    );
    _edited();
    return true;
  }

  String? get syncNotice {
    final status = deployment, doc = document;
    if (!connected ||
        status == null ||
        doc == null ||
        status.revision != doc.revision ||
        status.masterSession != doc.masterSession) {
      return null;
    }
    if (doc.activationPending) return 'Waiting for activation';
    final relevant = <String>{
      ...saved.layout.map((row) => row.nodeMac.join(':')),
      ...saved.sources
          .where((source) => source.kind == MatrixSource_Kind.GPIO_EDGE)
          .map((source) => source.nodeMac.join(':')),
    };
    final pending = status.nodes
        .where(
          (node) =>
              relevant.contains(node.nodeMac.join(':')) &&
              node.state != MatrixNodeStatus_State.READY,
        )
        .length;
    return pending == 0
        ? 'All reported nodes are ready'
        : '$pending nodes still need to sync';
  }

  void saveSignal(SignalGenerator value) {
    final signal = value.deepCopy();
    if (signal.id == 0) signal.id = nextSignalId;
    final index = config.signals.indexWhere((s) => s.id == signal.id);
    if (index < 0) {
      config.signals.add(signal);
    } else {
      config.signals[index] = signal;
    }
    _edited();
  }

  Future<int?> previewEffect(MatrixEffect value) async {
    final id = value.id == 0 ? nextEffectId : value.id;
    final next = value.deepCopy()..id = id;
    if (!await applyEffect(next)) return null;
    value.id = id;
    try {
      await repository.preview(id);
      return id;
    } catch (exception) {
      error = _message(exception);
      _changed();
      return null;
    }
  }

  Future<bool> applyEffect(MatrixEffect value) async {
    if (_disposed || applying || readingCurrent) return false;
    applying = true;
    error = notice = null;
    progress = 0;
    _changed();
    try {
      await _refreshDone?.future;
      if (_disposed) return false;
      if (!connected || document == null) {
        throw StateError('Connect to the controller to apply this animation.');
      }
      if (conflict) {
        throw StateError(
          'Configuration changed on controller; reload before applying',
        );
      }
      final next = value.deepCopy();
      if (next.id == 0) next.id = nextEffectId;
      if (effect(next.id) == null && config.effects.length >= 32) {
        throw StateError('The animation library is full.');
      }
      final submitted = saved;
      if (next.hasModulation()) {
        final signal = config.signals
            .where((s) => s.id == next.modulation.signalId)
            .firstOrNull;
        if (signal == null) throw StateError('Choose a signal generator.');
        final signalIndex = submitted.signals.indexWhere(
          (s) => s.id == signal.id,
        );
        if (signalIndex < 0) {
          submitted.signals.add(signal.deepCopy());
        } else {
          submitted.signals[signalIndex] = signal.deepCopy();
        }
      }
      final index = submitted.effects.indexWhere(
        (effect) => effect.id == next.id,
      );
      if (index < 0) {
        submitted.effects.add(next);
      } else {
        submitted.effects[index] = next;
      }
      final invalid = _validationError(submitted);
      if (invalid != null) throw StateError(invalid);
      final draft = config.deepCopy();
      final update = matrixPatch(submitted)
        ..expectedRevision = document!.revision
        ..masterSession = document!.masterSession;
      await for (final value in repository.apply(update)) {
        if (_disposed) return false;
        deployment = value.status;
        progress = value.transferredBytes / math.max(1, value.totalBytes);
        _changed();
      }
      final fresh = await repository.read();
      if (_disposed) return false;
      final incoming = MatrixConfig.fromBuffer(fresh.config);
      final applied = incoming.effects
          .where((effect) => effect.id == next.id)
          .firstOrNull;
      if (applied == null) {
        throw StateError(
          'The controller did not return the applied animation.',
        );
      }
      // Keep unrelated table/library drafts local; only this animation was sent.
      final draftIndex = draft.effects.indexWhere(
        (effect) => effect.id == next.id,
      );
      if (draftIndex < 0) {
        draft.effects.add(applied.deepCopy());
      } else {
        draft.effects[draftIndex] = applied.deepCopy();
      }
      draft.layout
        ..clear()
        ..addAll(incoming.layout);
      draft.factoryDefault = incoming.factoryDefault;
      document = fresh;
      config = draft;
      currentDocument = null;
      conflict = false;
      notice = 'Animation applied to controller.';
      _persist();
      return true;
    } catch (exception) {
      error = _message(exception);
      if (error!.contains('changed on controller')) conflict = true;
      return false;
    } finally {
      applying = false;
      progress = null;
      _changed();
    }
  }

  void deleteEffect(int id) {
    if (applying || _disposed) return;
    if (config.entries.any((entry) => entry.effectId == id)) {
      error = 'This animation is used by the table. Change or remove its entries first.';
      _changed();
      return;
    }
    config.effects.removeWhere((e) => e.id == id);
    _edited();
  }

  void duplicateEffect(int id) {
    final original = effect(id);
    if (original == null) return;
    final title = String.fromCharCodes(animationTitle(original).runes.take(26));
    final copy = original.deepCopy()
      ..id = 0
      ..name = '$title copy';
    saveEffect(copy);
  }

  bool saveEntry(
    MatrixEntry value,
    MatrixSource trigger, {
    List<MatrixEffect> newEffects = const [],
    int modeId = 0,
    int secondModeId = 0,
    int conditionOperator = 0,
    List<int>? conditionValues,
    List<MatrixCondition>? conditionSelections,
  }) {
    if (_disposed || applying) return false;
    if (value.id == 0 && config.entries.length >= 32) {
      error = 'The table is full.';
      _changed();
      return false;
    }
    final next = value.deepCopy(), input = trigger.deepCopy();
    if (next.id == 0) next.id = _id(config.entries.map((e) => e.id));
    final original = config.entries
        .where((entry) => entry.id == next.id)
        .firstOrNull;
    final oldSource = original?.sourceId;
    final shared = config.entries.any(
      (entry) => entry.id != next.id && entry.sourceId == input.id,
    );
    if (input.id == 0 || shared) {
      input.id = _id(config.sources.map((s) => s.id));
    }
    final sourceIndex = config.sources.indexWhere((s) => s.id == input.id);
    if (sourceIndex < 0 && config.sources.length >= 32) {
      error = 'Too many trigger definitions.';
      _changed();
      return false;
    }
    final stagedConditions = config.conditions
        .map((c) => c.deepCopy())
        .toList();
    MatrixCondition fromValue(int id) => MatrixCondition(
      kind: id == neverConditionValue
          ? MatrixCondition_Kind.NEVER
          : id == 0
          ? MatrixCondition_Kind.ALWAYS
          : MatrixCondition_Kind.MODE,
      modeId: id == neverConditionValue ? 0 : id.abs(),
      inverted: id != neverConditionValue && id < 0,
    );
    final values =
        conditionSelections ??
        (conditionValues ?? [modeId, if (conditionOperator != 0) secondModeId])
            .map(fromValue)
            .toList();
    if (values.isEmpty || (conditionOperator != 0 && values.length < 2)) {
      error = 'A combined condition needs at least two conditions.';
      _changed();
      return false;
    }
    MatrixCondition? leaf(MatrixCondition value) => stagedConditions
        .where(
          (c) =>
              c.kind == value.kind &&
              (value.kind == MatrixCondition_Kind.MODE
                  ? c.modeId == value.modeId && c.inverted == value.inverted
                  : value.kind == MatrixCondition_Kind.GPIO_STATE
                  ? listEquals(c.nodeMac, value.nodeMac) &&
                        c.gpio == value.gpio &&
                        c.high == value.high
                  : true),
        )
        .firstOrNull;
    final groupKind = conditionOperator == 1
        ? MatrixCondition_Kind.AND
        : MatrixCondition_Kind.OR;
    MatrixCondition ensureLeaf(MatrixCondition value) {
      final existing = leaf(value);
      if (existing != null) return existing;
      final created = value.deepCopy()
        ..id = _id(stagedConditions.map((c) => c.id));
      stagedConditions.add(created);
      return created;
    }

    var condition = ensureLeaf(values.first);
    if (conditionOperator != 0) {
      for (final value in values.skip(1)) {
        final right = ensureLeaf(value);
        final leftId = condition.id;
        condition =
            stagedConditions
                .where(
                  (c) =>
                      c.kind == groupKind &&
                      c.leftId == leftId &&
                      c.rightId == right.id,
                )
                .firstOrNull ??
            MatrixCondition(
              id: _id(stagedConditions.map((c) => c.id)),
              kind: groupKind,
              leftId: leftId,
              rightId: right.id,
            );
        if (!stagedConditions.any((c) => c.id == condition.id)) {
          stagedConditions.add(condition);
        }
      }
    }
    if (stagedConditions.length > 32) {
      error = 'Too many condition definitions.';
      _changed();
      return false;
    }
    if (config.effects.length + newEffects.length > 32 ||
        newEffects.any(
          (effect) =>
              effect.id == 0 ||
              config.effects.any((existing) => existing.id == effect.id),
        ) ||
        newEffects.map((effect) => effect.id).toSet().length !=
            newEffects.length) {
      error = 'The animation library is full or the animation ID is already in use.';
      _changed();
      return false;
    }
    config.effects.addAll(newEffects.map((effect) => effect.deepCopy()));
    if (sourceIndex < 0) {
      config.sources.add(input);
    } else {
      config.sources[sourceIndex] = input;
    }
    config.conditions
      ..clear()
      ..addAll(stagedConditions);
    next
      ..sourceId = input.id
      ..conditionId = condition.id;
    final index = config.entries.indexWhere((e) => e.id == next.id);
    if (index < 0) {
      config.entries.add(next);
    } else {
      config.entries[index] = next;
    }
    if (oldSource != null &&
        !config.entries.any((e) => e.sourceId == oldSource)) {
      config.sources.removeWhere((s) => s.id == oldSource);
    }
    _edited();
    return true;
  }

  void removeEntry(int id) {
    if (applying || _disposed) return;
    final previous = config.entries
        .where((entry) => entry.id == id)
        .firstOrNull;
    config.entries.removeWhere((entry) => entry.id == id);
    if (previous != null &&
        !config.entries.any((e) => e.sourceId == previous.sourceId)) {
      config.sources.removeWhere((s) => s.id == previous.sourceId);
    }
    _edited();
  }

  /// Highest layer first, matching the firmware's priority/order composition.
  List<MatrixEntry> get layers => config.entries.toList()
    ..sort((a, b) {
      final priority = b.priority.compareTo(a.priority);
      return priority != 0
          ? priority
          : config.entries.indexOf(b).compareTo(config.entries.indexOf(a));
    });

  /// Move one visible layer by changing priorities, never by reordering records.
  void moveEntry(int id, int direction) {
    if (applying ||
        _disposed ||
        editing ||
        direction.abs() != 1 ||
        config.entries.length > 32 ||
        config.entries.any(
          (entry) => entry.priority < 0 || entry.priority > 255,
        )) {
      return;
    }
    final ordered = layers;
    final index = ordered.indexWhere((entry) => entry.id == id);
    final target = index + direction;
    if (index < 0 || target < 0 || target >= ordered.length) return;
    final priorities = ordered.map((entry) => entry.priority).toList();
    // Keep distinct values unchanged. Resolve legacy ties in their existing
    // visual order so only the requested move changes composition.
    for (var i = priorities.length - 2; i >= 0; i--) {
      priorities[i] = math.max(priorities[i], priorities[i + 1] + 1);
    }
    if (priorities.first > 255) {
      priorities[0] = 255;
      for (var i = 1; i < priorities.length; i++) {
        priorities[i] = math.min(priorities[i], priorities[i - 1] - 1);
      }
    }
    final entry = ordered.removeAt(index);
    ordered.insert(target, entry);
    for (var i = 0; i < ordered.length; i++) {
      ordered[i].priority = priorities[i];
    }
    _edited();
  }

  void undoRemoval(MatrixConfig before, MatrixConfig after) {
    if (_disposed || applying || editing || !sameMatrix(config, after)) {
      notice = 'Undo is no longer available after further edits.';
      _changed();
      return;
    }
    final restored = before.deepCopy()
      ..layout.clear()
      ..layout.addAll(config.layout.map((row) => row.deepCopy()));
    if (config.hasCenterIndex()) {
      restored.centerIndex = config.centerIndex;
    } else {
      restored.clearCenterIndex();
    }
    config = restored;
    _edited();
  }

  Future<void> apply() async {
    if (!canApply || document == null) return;
    applying = true;
    error = null;
    notice = null;
    progress = 0;
    _changed();
    try {
      await flush();
      if (draftPersistence.state == DraftSaveState.failed) {
        throw StateError(
          'Save the draft on this phone before sending. Retry saving below.',
        );
      }
      await _refreshDone?.future;
      if (_disposed) return;
      if (!connected ||
          conflict ||
          validationError != null ||
          document == null) {
        throw StateError(
          validationError ?? 'Refresh the controller before applying.',
        );
      }
      if (!dirty) {
        notice = 'Matrix is already current.';
        return;
      }
      final update = matrixPatch(config)
        ..expectedRevision = document!.revision
        ..masterSession = document!.masterSession;
      await for (final value in repository.apply(update)) {
        if (_disposed) return;
        deployment = value.status;
        progress = value.transferredBytes / math.max(1, value.totalBytes);
        _changed();
      }
      final fresh = await repository.read();
      if (_disposed) return;
      document = fresh;
      config = MatrixConfig.fromBuffer(fresh.config);
      conflict = false;
      notice = 'Matrix saved to controller.';
      _persist();
    } catch (e) {
      error = _message(e);
      if (error!.contains('changed on controller')) conflict = true;
    } finally {
      applying = false;
      progress = null;
      _changed();
    }
  }

  Future<void> readCurrent() async {
    if (_disposed || !connected || readingCurrent || applying || editing) {
      return;
    }
    readingCurrent = true;
    error = null;
    _changed();
    try {
      await _refreshDone?.future;
      if (_disposed) return;
      if (!connected) {
        throw StateError('Connect to the controller to read its state.');
      }
      final current = await repository.current();
      if (_disposed) return;
      currentDocument = current;
    } catch (e) {
      if (!_disposed) error = _message(e);
    } finally {
      readingCurrent = false;
      _changed();
    }
  }

  void _edited() {
    error = null;
    notice = null;
    _persist();
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  static String _message(Object error) => error.toString().replaceFirst(
    RegExp(r'^(Bad state: |MatrixUploadException: )'),
    '',
  );
  void _persist() {
    if (document == null) return;
    final draft = MatrixDraft(
      document!.deepCopy(),
      editing && _formDraft != null ? _restoredForm() : config.deepCopy(),
    );
    draftPersistence.schedule(
      () => store.save(draft),
      signature:
          '${base64Encode(draft.document.writeToBuffer())}:${base64Encode(draft.config.writeToBuffer())}',
    );
  }

  Future<void> flush() {
    _persist();
    return draftPersistence.flush();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _disposed = true;
    unawaited(flush());
    draftPersistence.dispose();
    super.dispose();
  }
}
