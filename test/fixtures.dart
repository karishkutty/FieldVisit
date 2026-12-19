import 'package:shop_visit_log/visit.dart';
import 'package:shop_visit_log/visit_store.dart';

class MemoryVisitStore extends VisitStore {
  final Map<String, Visit> rows = {};
  bool reject = false;
  Future<void>? insertGate;
  int inserts = 0;
  @override
  Future<List<Visit>> today() async => rows.values.toList();
  @override
  Future<void> insert(Visit visit) async {
    if (reject) throw StateError('full');
    inserts++;
    await insertGate;
    rows[visit.id] = visit;
  }

  @override
  Future<List<Visit>> needingSync() async =>
      rows.values.where((v) => v.syncStatus != 'synced').toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  @override
  Future<void> setSyncState(String id, String status, {String? error}) async {
    rows[id] = rows[id]!.copyWith(syncStatus: status, syncError: error);
  }
}

Visit sample({String id = 'visit-1'}) => Visit(
    id: id,
    shopName: 'Corner Mart',
    outcome: 'Order placed',
    note: 'Asked for next week delivery',
    photoPath: '/photo.jpg',
    createdAt: DateTime(2026, 12, 18, 10),
    syncStatus: 'pending');
