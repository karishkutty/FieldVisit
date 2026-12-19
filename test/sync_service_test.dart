import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_visit_log/sync_service.dart';
import 'package:shop_visit_log/visits_view_model.dart';
import 'fixtures.dart';

void main() {
  test('failed upload is retained as failed and retry marks it synced',
      () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    var attempts = 0;
    final sync = SyncService(
        online: () async => true,
        store: store,
        upload: (_) async {
          attempts++;
          if (attempts == 1) throw Exception('No network');
        });

    await sync.syncPending();
    expect(store.rows['visit-1']!.syncStatus, 'failed');
    expect(store.rows['visit-1']!.syncError, isNotEmpty);

    await sync.syncPending();
    expect(attempts, 2);
    expect(store.rows['visit-1']!.syncStatus, 'synced');
    expect(store.rows['visit-1']!.syncError, isNull);
  });

  test('offline after first failure leaves later visits queued', () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    await store.insert(sample(id: 'visit-2'));
    var attempts = 0;
    final sync = SyncService(
        online: () async => attempts == 0,
        store: store,
        upload: (_) async {
          attempts++;
          throw StateError('offline');
        });
    await sync.syncPending();
    expect(attempts, 1);
    expect(store.rows['visit-1']!.syncStatus, 'failed');
    expect(store.rows['visit-2']!.syncStatus, 'pending');
  });

  test('failure preserves payload and does not block second ID', () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    await store.insert(sample(id: '2'));
    final service = SyncService(
        store: store,
        online: () async => true,
        upload: (v) async {
          if (v.id == 'visit-1') throw Exception();
        });
    await service.syncPending();
    expect(store.rows['visit-1']!.copyWith(syncStatus: 'pending').toMap(),
        sample().toMap());
    expect(store.rows['2']!.syncStatus, 'synced');
  });
  test('startup offline then reconnect drains previous days once', () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    var online = false;
    var calls = 0;
    final events = StreamController<bool>(sync: true);
    final vm = VisitsViewModel(
        SyncService(
            store: store,
            online: () async => online,
            upload: (_) async {
              calls++;
            }),
        events.stream)
      ..start();
    addTearDown(vm.dispose);
    await vm.syncNow();
    expect(calls, 0);
    expect(store.rows.values.single.syncStatus, 'pending');
    online = true;
    events.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    expect(store.rows.values.single.syncStatus, 'synced');
    await vm.syncNow();
    expect(calls, 1);
    await events.close();
  });
  test('overlap joins batch, waits for acknowledgement and rescans new IDs',
      () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    final gate = Completer<void>(), started = Completer<void>();
    final calls = <String>[];
    final service = SyncService(
        store: store,
        online: () async => true,
        upload: (v) async {
          calls.add(v.id);
          if (calls.length == 1) {
            started.complete();
            await gate.future;
          }
        });
    final first = service.syncPending();
    await started.future;
    expect(store.rows.values.single.syncStatus, 'pending');
    await store.insert(sample(id: '2'));
    final second = service.syncPending();
    expect(identical(first, second), isTrue);
    gate.complete();
    await second;
    expect(calls, ['visit-1', '2']);
  });
  test('timeout retains data and joins outstanding upload on retry', () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    final gate = Completer<void>();
    var calls = 0;
    final service = SyncService(
        store: store,
        online: () async => true,
        timeout: Duration.zero,
        upload: (_) {
          calls++;
          return gate.future;
        });
    await service.syncPending();
    expect(store.rows.values.single.syncStatus, 'failed');
    await service.syncPending();
    expect(calls, 1);
    gate.complete();
  });
  test('loss of transport before acknowledgement leaves pending', () async {
    final store = MemoryVisitStore();
    await store.insert(sample());
    var online = true;
    final service = SyncService(
        store: store,
        online: () async => online,
        upload: (_) async {
          online = false;
        });
    await service.syncPending();
    expect(store.rows.values.single.syncStatus, 'pending');
  });
  test('mock fails once per UUID', () async {
    final endpoint = FakeVisitEndpoint(mode: 'fail-once');
    await expectLater(endpoint.call(sample()), throwsException);
    await endpoint.call(sample());
  });
}
