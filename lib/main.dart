import 'dart:async';
import 'dart:io';

import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'visits_view_model.dart';
import 'visit.dart';
import 'visit_store.dart';

void main() => runApp(const ShopVisitApp());

class ShopVisitApp extends StatelessWidget {
  const ShopVisitApp({super.key, this.createModel});
  final VisitsViewModel Function()? createModel;
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FieldVisit',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
            colorSchemeSeed: const Color(0xFF176B5B),
            useMaterial3: true,
            scaffoldBackgroundColor: const Color(0xFFF6F7F5)),
        home: ChangeNotifierProvider(
            create: (_) => (createModel ?? VisitsViewModel.device)()..start(),
            child: const VisitHomePage()),
      );
}

class VisitHomePage extends StatefulWidget {
  const VisitHomePage({super.key});
  @override
  State<VisitHomePage> createState() => _VisitHomePageState();
}

class _VisitHomePageState extends State<VisitHomePage> {
  final _scroll = ScrollController();
  late final AppLifecycleListener _listener;
  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
        onResume: () => context.read<VisitsViewModel>().resume());
  }

  @override
  void dispose() {
    _listener.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _openForm() async {
    final model = context.read<VisitsViewModel>();
    final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => VisitFormPage(store: model.store)));
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visit saved on this phone.')));
    await model.refresh();
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    if (mounted) unawaited(model.syncNow());
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<VisitsViewModel>();
    final pending = model.visits.where((v) => v.syncStatus != 'synced').length;
    return Scaffold(
      appBar: AppBar(
          title: const Text('FieldVisit',
              style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
                tooltip: 'Retry sync',
                onPressed: model.syncing ? null : model.syncNow,
                icon: model.syncing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync))
          ]),
      body: RefreshIndicator(
          onRefresh: model.syncNow,
          child: SingleChildScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(DateFormat('EEEE, d MMMM').format(DateTime.now()),
                        style: TextStyle(
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    const Text("Today's visits",
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7)),
                    const SizedBox(height: 16),
                    if (model.error != null)
                      TextButton(
                          onPressed: model.syncNow, child: Text(model.error!)),
                    if (!model.loading)
                      Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                              color: const Color(0xFFE4F0EB),
                              borderRadius: BorderRadius.circular(18)),
                          child: Row(children: [
                            const Icon(Icons.offline_pin_outlined,
                                color: Color(0xFF176B5B), size: 28),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  const Text('Saved on this phone',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  Text(
                                      pending == 0
                                          ? 'All today’s visits are synced.'
                                          : '$pending visit${pending == 1 ? '' : 's'} waiting to sync',
                                      style: TextStyle(
                                          color: Colors.grey.shade700,
                                          fontSize: 12))
                                ])),
                            Text('${model.visits.length}',
                                style: const TextStyle(
                                    fontSize: 25,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF176B5B)))
                          ])),
                    const SizedBox(height: 22),
                    if (model.loading)
                      const Center(
                          child: Padding(
                              padding: EdgeInsets.all(40),
                              child: CircularProgressIndicator()))
                    else if (model.visits.isEmpty)
                      _emptyState()
                    else
                      ...model.visits.map((v) => _visitCard(v, model)),
                  ]))),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _openForm,
          icon: const Icon(Icons.add),
          label: const Text('Log a visit')),
    );
  }

  Widget _emptyState() => Container(
      padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 24),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Icon(Icons.storefront_outlined, size: 46, color: Colors.grey.shade400),
        const SizedBox(height: 12),
        const Text('No visits yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text('Your shop visits will show up here, even when you’re offline.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600))
      ]));

  Widget _visitCard(Visit visit, VisitsViewModel model) {
    final synced = visit.syncStatus == 'synced';
    final failed = visit.syncStatus == 'failed';
    return Container(
        key: ValueKey(visit.id),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE9ECE9))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (visit.photoPath.isNotEmpty) ...[
            ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(visit.photoPath),
                    width: 76,
                    height: 82,
                    cacheWidth: 240,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                        width: 76,
                        height: 82,
                        color: Colors.grey.shade100,
                        child: const Icon(Icons.storefront)))),
            const SizedBox(width: 12),
          ],
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(visit.shopName,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 3),
                Text(visit.outcome,
                    style: const TextStyle(
                        color: Color(0xFF176B5B),
                        fontWeight: FontWeight.w600,
                        fontSize: 12)),
                if (visit.note.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(visit.note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.grey.shade700, fontSize: 12))),
                const SizedBox(height: 8),
                Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Icon(
                          synced
                              ? Icons.cloud_done
                              : failed
                                  ? Icons.sync_problem
                                  : Icons.cloud_upload_outlined,
                          size: 16,
                          color: synced
                              ? Colors.green
                              : failed
                                  ? Colors.deepOrange
                                  : Colors.blueGrey),
                      const SizedBox(width: 4),
                      Text(
                          synced
                              ? 'Synced'
                              : failed
                                  ? 'Sync failed'
                                  : 'Waiting to sync',
                          style: TextStyle(
                              fontSize: 12,
                              color: synced
                                  ? Colors.green
                                  : failed
                                      ? Colors.deepOrange
                                      : Colors.blueGrey,
                              fontWeight: FontWeight.w600)),
                      if (!synced)
                        TextButton(
                            onPressed: model.syncing ? null : model.syncNow,
                            child: const Text('Retry'))
                    ])
              ])),
          Text(DateFormat('h:mm a').format(visit.createdAt),
              style: TextStyle(color: Colors.grey.shade500, fontSize: 10)),
        ]));
  }
}

class VisitFormPage extends StatefulWidget {
  const VisitFormPage({required this.store, super.key});
  final VisitStore store;
  @override
  State<VisitFormPage> createState() => _VisitFormPageState();
}

class _VisitFormPageState extends State<VisitFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _shop = TextEditingController();
  final _note = TextEditingController();
  final _picker = ImagePicker();
  String _outcome = 'Order placed';
  XFile? _photo;
  bool _saving = false;
  bool _capturing = false;

  @override
  void dispose() {
    _shop.dispose();
    _note.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _takePhoto() async {
    if (_capturing || _saving) return;
    setState(() => _capturing = true);
    try {
      final photo = await _picker.pickImage(
          source: ImageSource.camera, imageQuality: 78, maxWidth: 1600);
      if (photo != null && mounted) setState(() => _photo = photo);
    } on PlatformException catch (e) {
      _message(e.code.contains('denied')
          ? 'Camera access denied. Allow it in Settings or save without a photo.'
          : 'Camera unavailable. You can save without a photo.');
    } catch (_) {
      _message('Could not open the camera. You can save without a photo.');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<String> _copyPhoto(XFile photo, String id) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = await Directory(p.join(dir.path, 'visit_photos'))
        .create(recursive: true);
    return (await File(photo.path).copy(p.join(folder.path, '$id.jpg'))).path;
  }

  Future<void> _save() async {
    if (_saving || _capturing || !_formKey.currentState!.validate()) return;
    final store = widget.store;
    final shop = _shop.text.trim(),
        note = _note.text.trim(),
        outcome = _outcome,
        photo = _photo;
    setState(() => _saving = true);
    String path = '';
    try {
      final id = const Uuid().v4();
      if (photo != null) {
        try {
          path = await _copyPhoto(photo, id);
        } catch (_) {
          _message(
              'Photo could not be saved. Remove it or retake it and try again.');
          return;
        }
      }
      await store.insert(Visit(
          id: id,
          shopName: shop,
          outcome: outcome,
          note: note,
          photoPath: path,
          createdAt: DateTime.now(),
          syncStatus: 'pending'));
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _message(
          'Could not save this visit. Check device storage and try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !_saving,
      child: Scaffold(
          appBar: AppBar(
              title: const Text('Log a visit',
                  style: TextStyle(fontWeight: FontWeight.w800))),
          body: SafeArea(
              top: false,
              child: AbsorbPointer(
                  absorbing: _saving,
                  child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            const Text('SHOP DETAILS',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: Colors.blueGrey)),
                            const SizedBox(height: 10),
                            TextFormField(
                                controller: _shop,
                                textCapitalization: TextCapitalization.words,
                                decoration: _decoration(
                                    'Shop name', Icons.storefront_outlined),
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Enter the shop name'
                                    : null),
                            const SizedBox(height: 18),
                            const Text('VISIT OUTCOME',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: Colors.blueGrey)),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                                isExpanded: true,
                                validator: (v) => v == null || v.trim().isEmpty
                                    ? 'Choose an outcome'
                                    : null,
                                initialValue: _outcome,
                                decoration: _decoration(
                                    'Outcome', Icons.fact_check_outlined),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'Order placed',
                                      child: Text('Order placed')),
                                  DropdownMenuItem(
                                      value: 'Follow-up needed',
                                      child: Text('Follow-up needed')),
                                  DropdownMenuItem(
                                      value: 'No order',
                                      child: Text('No order')),
                                  DropdownMenuItem(
                                      value: 'Shop closed',
                                      child: Text('Shop closed')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _outcome = v);
                                }),
                            const SizedBox(height: 18),
                            const Text('NOTE',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: Colors.blueGrey)),
                            const SizedBox(height: 10),
                            TextFormField(
                                controller: _note,
                                maxLines: 3,
                                decoration: _decoration(
                                    'Anything worth remembering? (optional)',
                                    Icons.notes_outlined)),
                            const SizedBox(height: 20),
                            const Text('SHOP-FRONT PHOTO',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: Colors.blueGrey)),
                            const SizedBox(height: 10),
                            InkWell(
                                onTap: _takePhoto,
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                    height: 170,
                                    decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                            color: const Color(0xFFD8E1DC))),
                                    child: _photo == null
                                        ? Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                                Icon(Icons.add_a_photo_outlined,
                                                    size: 34,
                                                    color:
                                                        Colors.teal.shade700),
                                                const SizedBox(height: 8),
                                                const Text(
                                                    'Take shop-front photo',
                                                    style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700)),
                                                Text(
                                                    'Optional · saved on this phone',
                                                    style: TextStyle(
                                                        color: Colors
                                                            .grey.shade600,
                                                        fontSize: 12))
                                              ])
                                        : ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            child: Image.file(
                                                File(_photo!.path),
                                                errorBuilder: (_, __, ___) =>
                                                    const Center(
                                                        child: Text(
                                                            'Photo unavailable. Tap to retake.')),
                                                fit: BoxFit.cover,
                                                width: double.infinity)))),
                            if (_photo != null)
                              TextButton(
                                  onPressed: () =>
                                      setState(() => _photo = null),
                                  child: const Text('Remove photo')),
                            const SizedBox(height: 20),
                            Container(
                                padding: const EdgeInsets.all(13),
                                decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2EF),
                                    borderRadius: BorderRadius.circular(12)),
                                child: const Row(children: [
                                  Icon(Icons.offline_pin_outlined,
                                      color: Color(0xFF176B5B)),
                                  SizedBox(width: 9),
                                  Expanded(
                                      child: Text(
                                          'Your visit is saved on this phone first. Sync is simulated when connected.',
                                          style: TextStyle(fontSize: 12)))
                                ])),
                            const SizedBox(height: 20),
                            FilledButton.icon(
                                onPressed: _saving || _capturing ? null : _save,
                                icon: const Icon(Icons.save_outlined),
                                label: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 14),
                                    child: Text(
                                        _saving ? 'Saving…' : 'Save visit'))),
                          ]))))));

  InputDecoration _decoration(String hint, IconData icon) => InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE3E9E5))));
}
