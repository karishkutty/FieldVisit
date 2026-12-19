import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'sync_service.dart';
import 'visit.dart';
import 'visit_store.dart';

class VisitsViewModel extends ChangeNotifier {
  VisitsViewModel(this.sync, this.changes);

  factory VisitsViewModel.device() {
    final network = Connectivity();
    bool connected(List<ConnectivityResult> results) =>
        results.any((r) => r != ConnectivityResult.none);
    return VisitsViewModel(
        SyncService(
            store: VisitStore(),
            upload: FakeVisitEndpoint().call,
            online: () async => connected(await network.checkConnectivity())),
        network.onConnectivityChanged.map(connected).distinct());
  }

  final SyncService sync;
  final Stream<bool> changes;
  VisitStore get store => sync.store;
  StreamSubscription<bool>? _subscription;
  List<Visit> visits = [];
  bool loading = true;
  bool syncing = false;
  String? error;
  bool _disposed = false;
  int _revision = 0;
  Timer? _midnight;
  Future<void>? _work;

  void start() {
    _subscription = changes.listen((available) {
      if (available) unawaited(syncNow());
    },
        onError: (Object _) =>
            _showError('Cannot monitor connectivity. Use Retry.'));
    resume();
  }

  void resume() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(
        DateTime(now.year, now.month, now.day + 1).difference(now), resume);
    unawaited(refresh());
    unawaited(syncNow());
  }

  void _showError(String message) {
    if (_disposed) return;
    error = message;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final revision = ++_revision;
    try {
      final rows = await store.today();
      if (_disposed || revision != _revision) return;
      visits = rows;
      loading = false;
      notifyListeners();
    } catch (_) {
      if (_disposed || revision != _revision) return;
      loading = false;
      _showError('Could not load visits. Tap Retry to reload.');
    }
  }

  Future<void> syncNow() async {
    if (_disposed) return;
    error = null;
    syncing = true;
    notifyListeners();
    final work = _work = sync.syncPending(onChange: () => unawaited(refresh()));
    try {
      await work;
    } catch (_) {
      _showError(
          'Could not sync. Your saved visits are still on this phone. Retry later.');
    } finally {
      await refresh();
      if (!_disposed && identical(work, _work)) {
        syncing = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _midnight?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_close());
    super.dispose();
  }

  Future<void> _close() async {
    try {
      await _work;
    } catch (_) {
      // syncNow already handles the error.
    }
    await store.close();
  }
}
