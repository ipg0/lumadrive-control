import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumadrive_control/controllers/draft_persistence.dart';

void main() {
  test('an older completed write cannot mark a newer edit as saved', () async {
    final queue = DraftPersistence(onChanged: () {});
    addTearDown(queue.dispose);
    final first = Completer<void>(), second = Completer<void>();
    queue.schedule(() => first.future, signature: 'first');
    final one = queue.flush();
    await Future<void>.delayed(Duration.zero);
    queue.schedule(() => second.future, signature: 'second');
    final two = queue.flush();
    first.complete();
    await one;
    expect(queue.state, isNot(DraftSaveState.saved));
    second.complete();
    await two;
    expect(queue.state, DraftSaveState.saved);
  });

  test(
    'failed storage retries the same snapshot and later edits remain writable',
    () async {
      final queue = DraftPersistence(onChanged: () {});
      addTearDown(queue.dispose);
      var failed = true, writes = 0;
      queue.schedule(() async {
        writes++;
        if (failed) throw StateError('Disk full');
      }, signature: 'draft');
      await queue.flush();
      expect(queue.state, DraftSaveState.failed);
      failed = false;
      await queue.flush();
      expect(queue.state, DraftSaveState.saved);
      expect(writes, 2);
      queue.schedule(() async {
        writes++;
      }, signature: 'next');
      await queue.flush();
      expect(writes, 3);
    },
  );

  test('clearing storage is serialized before newer draft writes', () async {
    final queue = DraftPersistence(onChanged: () {});
    addTearDown(queue.dispose);
    final clearGate = Completer<void>();
    final events = <String>[];
    final clearing = queue.clear(() async {
      await clearGate.future;
      events.add('clear');
    });
    queue.schedule(() async {
      events.add('new draft');
    }, signature: 'new');
    final saving = queue.flush();
    clearGate.complete();
    await clearing;
    await saving;
    expect(events, ['clear', 'new draft']);
    expect(queue.state, DraftSaveState.saved);
  });
}
