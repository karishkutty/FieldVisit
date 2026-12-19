import 'dart:async';

import 'visit.dart';
import 'visit_store.dart';

typedef VisitUploader = Future<void> Function(Visit visit);

class SyncService {
  SyncService(
      {required this.store,
      required this.upload,
      required this.online,
      this.timeout = const Duration(seconds: 10)});

  final VisitStore store;
  final VisitUploader upload;
  final Future<bool> Function() online;
  final Duration timeout;
  final _inFlight = <String, Future<void>>{};
  Future<void>? _active;
  bool _rescan = false;

  Future<void> syncPending({void Function()? onChange}) {
    _rescan = true;
    return _active ??= _drain(onChange).whenComplete(() => _active = null);
  }

  Future<void> _drain(void Function()? onChange) async {
    final attempted = <String>{};
    do {
      _rescan = false;
      if (!await online()) continue;
      for (final visit in await store.needingSync()) {
        if (attempted.contains(visit.id)) continue;
        if (!await online()) break;
        attempted.add(visit.id);
        try {
          // A timeout does not cancel the original Future. Join it on retry.
          final request = _inFlight[visit.id] ??=
              Future.sync(() => upload(visit)).whenComplete(() {
            _inFlight.remove(visit.id);
          });
          await request.timeout(timeout);
        } catch (_) {
          await store.setSyncState(visit.id, 'failed',
              error: 'Upload failed or timed out');
          onChange?.call();
          continue;
        }
        if (!await online()) break;
        await store.setSyncState(visit.id, 'synced');
        onChange?.call();
      }
    } while (_rescan);
  }
}

class FakeVisitEndpoint {
  FakeVisitEndpoint(
      {this.mode =
          const String.fromEnvironment('MOCK_SYNC', defaultValue: 'success')});
  final String mode;
  final _failed = <String>{};

  Future<void> call(Visit visit) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (mode == 'fail' || (mode == 'fail-once' && _failed.add(visit.id))) {
      throw Exception('Simulated server failure');
    }
  }
}
