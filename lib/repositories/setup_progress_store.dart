import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

enum SetupStep { identify, layout, scenarios, complete }

class SetupProgress {
  const SetupProgress({
    this.step = SetupStep.identify,
    this.started = false,
    this.identified = const {},
  });
  final SetupStep step;
  final bool started;
  final Set<String> identified;
  bool get complete => step == SetupStep.complete;
  Map<String, Object> toJson() => {
    'version': 1,
    'step': step.name,
    'started': started,
    'identified': identified.toList()..sort(),
  };
  static SetupProgress fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 ||
        json['started'] is! bool ||
        json['identified'] is! List) {
      throw const FormatException('Unsupported setup progress');
    }
    final step = SetupStep.values
        .where((value) => value.name == json['step'])
        .firstOrNull;
    final ids = json['identified'] as List;
    if (step == null || ids.any((id) => id is! String)) {
      throw const FormatException('Invalid setup progress');
    }
    return SetupProgress(
      step: step,
      started: json['started'] as bool,
      identified: Set.unmodifiable(ids.cast<String>()),
    );
  }
}

abstract interface class SetupProgressStore {
  Future<SetupProgress?> read();
  Future<void> save(SetupProgress progress);
}

class FileSetupProgressStore implements SetupProgressStore {
  FileSetupProgressStore(this.controllerId);
  final String controllerId;
  Future<File> _file() async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/setup_progress');
    await directory.create(recursive: true);
    return File(
      '${directory.path}/${base64Url.encode(utf8.encode(controllerId))}.json',
    );
  }

  @override
  Future<SetupProgress?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return SetupProgress.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> save(SetupProgress progress) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(progress.toJson()), flush: true);
    await temporary.rename(file.path);
  }
}

class MemorySetupProgressStore implements SetupProgressStore {
  SetupProgress? _value;
  @override
  Future<SetupProgress?> read() async => _value;
  @override
  Future<void> save(SetupProgress progress) async {
    _value = SetupProgress.fromJson(progress.toJson());
  }
}

final setupProgressStoreProvider = Provider.family<SetupProgressStore, String>(
  (ref, owner) => FileSetupProgressStore(owner),
);
