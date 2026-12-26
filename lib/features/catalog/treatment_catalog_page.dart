import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/storage/clinic_database.dart';
import '../../theme/clinic_palette.dart';
import 'treatment_catalog_defaults.dart';

class TreatmentCatalogPage extends ConsumerStatefulWidget {
  const TreatmentCatalogPage({required this.onChanged, super.key});

  final VoidCallback onChanged;

  @override
  ConsumerState<TreatmentCatalogPage> createState() =>
      _TreatmentCatalogPageState();
}

class _TreatmentCatalogPageState extends ConsumerState<TreatmentCatalogPage> {
  static const _uuid = Uuid();
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);
  List<TreatmentCatalog> _items = [];
  bool _loading = true;
  String _query = '';
  String _status = 'الكل';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var items = await (_db.select(
      _db.treatmentCatalogs,
    )..orderBy([(item) => OrderingTerm.asc(item.name)])).get();
    if (items.isEmpty) {
      final now = DateTime.now();
      await _db.batch((batch) {
        batch.insertAll(
          _db.treatmentCatalogs,
          starterTreatments
              .map(
                (entry) => TreatmentCatalogsCompanion.insert(
                  id: _uuid.v4(),
                  name: entry.$1,
                  category: Value(entry.$2),
                  price: 0,
                  createdAt: now,
                ),
              )
              .toList(),
        );
      });
      items = await (_db.select(
        _db.treatmentCatalogs,
      )..orderBy([(item) => OrderingTerm.asc(item.name)])).get();
    }
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = _items
        .where(
          (item) =>
              (query.isEmpty ||
                  item.name.toLowerCase().contains(query) ||
                  item.category.toLowerCase().contains(query)) &&
              (_status == 'الكل' ||
                  (_status == 'مفعّلة' ? item.isActive : !item.isActive)),
        )
        .toList();
    return Directionality(
      textDirection: ClinicPreferences.direction,
      child: Scaffold(
        backgroundColor: ClinicPreferences.background,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(),
          backgroundColor: navy,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('إضافة معالجة'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: teal))
            : _items.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(22),
                children: [
                  const SizedBox(height: 40),
                  Icon(
                    Icons.price_change_outlined,
                    size: 50,
                    color: ClinicPreferences.accent,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'أضف معالجات العيادة وأسعارها',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: ClinicPreferences.foreground,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'بعد إعداد القائمة، سيختار الطبيب المعالجة في الزيارة ويتعبأ السعر تلقائياً.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: ClinicPreferences.muted),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      onChanged: (value) => setState(() => _query = value),
                      decoration: _decoration(
                        'ابحث باسم المعالجة أو تصنيفها',
                        Icons.search,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final filter in ['الكل', 'مفعّلة', 'مؤرشفة'])
                        ChoiceChip(
                          label: Text(filter),
                          selected: _status == filter,
                          onSelected: (_) => setState(() => _status = filter),
                        ),
                    ],
                  ),
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(
                        child: Text('لا توجد معالجات مطابقة للبحث أو الفلتر.'),
                      ),
                    )
                  else
                    ...visible.map(
                      (item) => Card(
                        color: ClinicPreferences.surface,
                        elevation: 0,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: item.isActive
                                ? mint
                                : const Color(0xFFF0F0F0),
                            child: Icon(
                              item.isActive
                                  ? Icons.healing_outlined
                                  : Icons.pause_circle_outline,
                              color: ClinicPreferences.accent,
                            ),
                          ),
                          title: Text(
                            item.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${item.category} · ${item.isActive ? 'مفعّلة' : 'مؤرشفة'}',
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) {
                              if (action == 'edit') _edit(item);
                              if (action == 'delete') _delete(item);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('تعديل'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('حذف'),
                              ),
                            ],
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  item.price > 0
                                      ? _money(item.price)
                                      : 'عرّف السعر',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: ClinicPreferences.accent,
                                  ),
                                ),
                                const Icon(Icons.more_horiz, size: 18),
                              ],
                            ),
                          ),
                          onTap: () => _edit(item),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _delete(TreatmentCatalog item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المعالجة؟'),
        content: Text(
          'سيتم حذف «${item.name}» من قائمة الأسعار. السجلات العلاجية السابقة تبقى محفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await (_db.delete(
      _db.treatmentCatalogs,
    )..where((row) => row.id.equals(item.id))).go();
    await _load();
    widget.onChanged();
  }

  Future<void> _edit([TreatmentCatalog? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final category = TextEditingController(text: existing?.category ?? 'عام');
    final price = TextEditingController(text: existing?.price.toString() ?? '');
    var active = existing?.isActive ?? true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: AlertDialog(
            title: Text(existing == null ? 'إضافة معالجة' : 'تعديل المعالجة'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: _decoration(
                      'اسم المعالجة',
                      Icons.healing_outlined,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: category,
                    decoration: _decoration(
                      'التصنيف (اختياري)',
                      Icons.category_outlined,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    decoration: _decoration(
                      'السعر بالدينار',
                      Icons.payments_outlined,
                    ),
                  ),
                  if (existing != null)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('المعالجة متاحة في الزيارات'),
                      value: active,
                      onChanged: (value) => refresh(() => active = value),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty ||
                      (int.tryParse(price.text.trim()) ?? 0) <= 0) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('أدخل اسم المعالجة وسعراً أكبر من صفر.'),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final cleanCategory = category.text.trim().isEmpty
        ? 'عام'
        : category.text.trim();
    if (existing == null) {
      await _db
          .into(_db.treatmentCatalogs)
          .insert(
            TreatmentCatalogsCompanion.insert(
              id: _uuid.v4(),
              name: name.text.trim(),
              category: Value(cleanCategory),
              price: int.parse(price.text.trim()),
              createdAt: DateTime.now(),
            ),
          );
    } else {
      await (_db.update(
        _db.treatmentCatalogs,
      )..where((row) => row.id.equals(existing.id))).write(
        TreatmentCatalogsCompanion(
          name: Value(name.text.trim()),
          category: Value(cleanCategory),
          price: Value(int.parse(price.text.trim())),
          isActive: Value(active),
        ),
      );
    }
    await _load();
    widget.onChanged();
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: ClinicPreferences.accent),
    filled: true,
    fillColor: ClinicPreferences.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  String _money(int amount) =>
      '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} د.ع';
}
