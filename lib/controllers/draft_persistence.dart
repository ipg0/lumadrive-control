import 'dart:async';

enum DraftSaveState { idle, pending, saving, saved, failed }

/// Serializes snapshots and reports success only for the latest edit.
/// A failed write never prevents a later retry from entering the queue.
class DraftPersistence {
  DraftPersistence({required this.onChanged});
  final void Function() onChanged;
  DraftSaveState state = DraftSaveState.idle;
  Future<void> _writes = Future.value();
  Future<void> Function()? _save;
  String? _signature;
  Timer? _timer;
  int _version = 0;
  int? _flushing;
  bool _disposed = false;

  void _changed() {
    if (!_disposed) onChanged();
  }

  void schedule(Future<void> Function() save, {required String signature}) {
    if (_disposed || signature == _signature) return;
    _signature = signature;
    _save = save;
    _version++;
    state = DraftSaveState.pending;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 200), () => unawaited(flush()));
    _changed();
  }

  Future<void> flush() {
    _timer?.cancel();
    final save = _save, version = _version;
    if (save == null || state == DraftSaveState.saved || _flushing == version) {
      return _writes;
    }
    _flushing = version;
    state = DraftSaveState.saving;
    _changed();
    _writes = _writes.then((_) async {
      try {
        await save();
        if (version == _version) state = DraftSaveState.saved;
      } catch (_) {
        if (version == _version) state = DraftSaveState.failed;
      } finally {
        if (_flushing == version) _flushing = null;
        _changed();
      }
    });
    return _writes;
  }

  Future<void> clear(Future<void> Function() clear) async {
    _timer?.cancel();
    final version = ++_version;
    _save = null;
    _signature = null;
    final clearing = _writes.then((_) => clear());
    // Future saves must wait until the old file has actually been removed.
    _writes = clearing.catchError((Object _) {});
    await clearing;
    if (version == _version) state = DraftSaveState.idle;
    _changed();
  }

  void dispose() {
    _timer?.cancel();
    _disposed = true;
  }
}
