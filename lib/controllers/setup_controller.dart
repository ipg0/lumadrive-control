import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lumadrive_control/repositories/setup_progress_store.dart';

class SetupController extends ChangeNotifier {
  SetupController(this.store);
  final SetupProgressStore store;
  SetupProgress progress = const SetupProgress();
  bool loading = true, saving = false;
  String? error;
  bool _disposed = false;
  Future<void>? _ready;
  Future<void> get ready => _ready ??= _load();
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _load() async {
    try {
      progress = await store.read() ?? const SetupProgress();
    } catch (_) {
      error = 'Could not restore setup progress. Your lighting drafts are kept separately.';
    } finally {
      loading = false;
      _changed();
    }
  }

  Future<bool> moveTo(SetupStep step, {Set<String>? identified}) async {
    await ready;
    if (_disposed || saving) return false;
    saving = true;
    error = null;
    _changed();
    final next = SetupProgress(
      step: step,
      started: true,
      identified: Set.unmodifiable(identified ?? progress.identified),
    );
    try {
      await store.save(next);
      if (_disposed) return false;
      progress = next;
      return true;
    } catch (_) {
      error = 'Could not save setup progress. Try again before leaving.';
      return false;
    } finally {
      saving = false;
      _changed();
    }
  }

  Future<bool> markIdentified(String key) async {
    await ready;
    return moveTo(progress.step, identified: {...progress.identified, key});
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final setupControllerProvider = Provider.family<SetupController, String>((
  ref,
  owner,
) {
  final controller = SetupController(
    ref.watch(setupProgressStoreProvider(owner)),
  );
  ref.onDispose(controller.dispose);
  unawaited(controller.ready);
  return controller;
});
