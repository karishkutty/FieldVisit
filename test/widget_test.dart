import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shop_visit_log/main.dart';
import 'package:shop_visit_log/sync_service.dart';
import 'package:shop_visit_log/visits_view_model.dart';
import 'fixtures.dart';

void main() {
  testWidgets('existing cards survive refresh and status changes on a phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryVisitStore();
    for (var i = 0; i < 5; i++) {
      await store.insert(sample(id: 'row-$i'));
    }
    var connected = false;
    final vm = VisitsViewModel(
        SyncService(
            store: store, online: () async => connected, upload: (_) async {}),
        const Stream.empty());
    await tester.pumpWidget(ShopVisitApp(createModel: () => vm));
    await tester.pumpAndSettle();
    expect(find.text('Waiting to sync'), findsNWidgets(5));
    connected = true;
    await tester.tap(find.byTooltip('Retry sync'));
    await tester.pumpAndSettle();
    expect(find.text('Synced'), findsNWidgets(5));
    expect(find.byKey(const ValueKey('row-0')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'empty list, validation, failed insert, then double tap saves once offline without photo',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryVisitStore();
    final vm = VisitsViewModel(
        SyncService(
            store: store,
            online: () async => false,
            upload: (_) async => fail('offline')),
        const Stream.empty());
    await tester.pumpWidget(ShopVisitApp(createModel: () => vm));
    await tester.pumpAndSettle();
    expect(find.text('No visits yet'), findsOneWidget);
    await tester.tap(find.text('Log a visit'));
    await tester.pumpAndSettle();
    final shop = find.byType(TextFormField).first;
    final save = find.text('Save visit');
    await tester.enterText(shop, '   ');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter the shop name'), findsOneWidget);
    store.reject = true;
    await tester.enterText(shop, '  Corner Shop  ');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.text('  Corner Shop  '), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    store.reject = false;
    final gate = Completer<void>();
    store.insertGate = gate.future;
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.tap(save);
    expect(store.inserts, 1);
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(store.rows.length, 1);
    expect(store.rows.values.single.photoPath, isEmpty);
    expect(find.text('Corner Shop'), findsOneWidget);
    expect(find.text('Waiting to sync'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
