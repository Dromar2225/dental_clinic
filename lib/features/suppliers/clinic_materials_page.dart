import 'package:drift/drift.dart' hide Column;
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform/mobile_clinic_bridge.dart';
import '../../core/storage/clinic_database.dart';

/// Procurement, supplier balances and stock receipts in one clinic workflow.
class ClinicMaterialsPage extends ConsumerStatefulWidget {
  const ClinicMaterialsPage({super.key, this.onChanged});
  final VoidCallback? onChanged;

  @override
  ConsumerState<ClinicMaterialsPage> createState() =>
      _ClinicMaterialsPageState();
}

class _ClinicMaterialsPageState extends ConsumerState<ClinicMaterialsPage> {
  static const _uuid = Uuid();
  ClinicDatabase get db => ref.read(clinicDatabaseProvider);
  List<ClinicVendor> vendors = [];
  List<InventoryItem> items = [];
  List<MaterialPurchase> purchases = [];
  List<MaterialOrder> orders = [];
  Map<String, int> purchaseTotals = {};
  Map<String, int> paidTotals = {};
  Map<String, String> vendorNames = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v =
        await (db.select(db.clinicVendors)
              ..where((r) => r.kind.equals('supplier'))
              ..orderBy([(r) => OrderingTerm.asc(r.name)]))
            .get();
    final i = await (db.select(
      db.inventoryItems,
    )..orderBy([(r) => OrderingTerm.asc(r.name)])).get();
    final p = await (db.select(
      db.materialPurchases,
    )..orderBy([(r) => OrderingTerm.desc(r.purchasedAt)])).get();
    final o = await (db.select(
      db.materialOrders,
    )..orderBy([(r) => OrderingTerm.desc(r.createdAt)])).get();
    final lines = await db.select(db.materialPurchaseLines).get();
    final payments = await db.select(db.vendorPayments).get();
    if (!mounted) return;
    setState(() {
      vendors = v;
      items = i;
      purchases = p;
      orders = o;
      vendorNames = {for (final row in v) row.id: row.name};
      purchaseTotals = {};
      for (final line in lines) {
        purchaseTotals.update(
          line.purchaseId,
          (x) => x + line.lineTotal,
          ifAbsent: () => line.lineTotal,
        );
      }
      paidTotals = {};
      for (final row in payments.where((x) => x.purchaseId != null)) {
        paidTotals.update(
          row.purchaseId!,
          (x) => x + row.amount,
          ifAbsent: () => row.amount,
        );
      }
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xfff5f7f5),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    decoration: BoxDecoration(
                      color: ClinicPreferences.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const TabBar(
                      isScrollable: true,
                      tabs: [
                        Tab(text: 'فواتير وديون'),
                        Tab(text: 'الطلبيات'),
                        Tab(text: 'المواد والموردون'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [_purchasesTab(), _ordersTab(), _itemsTab()],
                    ),
                  ),
                ],
              ),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            onPressed: () {
              final tab = DefaultTabController.of(ctx).index;
              if (tab == 0)
                _newPurchase();
              else if (tab == 1)
                _newOrder();
              else
                _newItemOrVendor();
            },
            icon: const Icon(Icons.add),
            label: Text(
              DefaultTabController.of(ctx).index == 0
                  ? 'فاتورة شراء'
                  : DefaultTabController.of(ctx).index == 1
                  ? 'طلبية مواد'
                  : 'إضافة',
            ),
          ),
        ),
      ),
    ),
  );

  Widget _purchasesTab() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
    children: [
      _summary(
        'الرصيد المستحق للموردين',
        purchases.fold<int>(
          0,
          (s, p) =>
              s +
              ((purchaseTotals[p.id] ?? 0) - (paidTotals[p.id] ?? 0)).clamp(
                0,
                1 << 30,
              ),
        ),
      ),
      const SizedBox(height: 8),
      if (purchases.isEmpty)
        _empty('لا توجد فواتير شراء بعد')
      else
        ...purchases.map((p) {
          final total = purchaseTotals[p.id] ?? 0;
          final paid = paidTotals[p.id] ?? 0;
          final balance = (total - paid).clamp(0, 1 << 30);
          return Card(
            elevation: 0,
            color: ClinicPreferences.surface,
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: balance > 0
                    ? const Color(0xffffeee6)
                    : const Color(0xffe2f3ee),
                child: Icon(
                  balance > 0 ? Icons.receipt_long : Icons.check_circle_outline,
                  color: balance > 0 ? Colors.deepOrange : Colors.teal,
                ),
              ),
              title: Text(
                vendorNames[p.vendorId] ?? 'مورد غير محدد',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${p.invoiceNumber?.isNotEmpty == true ? 'فاتورة ${p.invoiceNumber} · ' : ''}${_date(p.purchasedAt)}\nالإجمالي ${_money(total)} · المدفوع ${_money(paid)} · المتبقي ${_money(balance)}',
              ),
              isThreeLine: true,
              trailing: balance > 0
                  ? IconButton(
                      tooltip: 'تسجيل دفعة',
                      onPressed: () => _payPurchase(p, balance),
                      icon: const Icon(Icons.payments_outlined),
                    )
                  : const Icon(Icons.chevron_left),
              onTap: () => _purchaseDetails(p),
            ),
          );
        }),
    ],
  );

  Widget _ordersTab() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
    children: [
      _summary(
        'الطلبيات المفتوحة',
        orders.where((o) => o.status != 'مستلمة' && o.status != 'ملغاة').length,
        suffix: 'طلبية',
      ),
      const SizedBox(height: 8),
      if (orders.isEmpty)
        _empty('أنشئ طلبية مواد وحدد المورد والكمية')
      else
        ...orders.map(
          (o) => Card(
            elevation: 0,
            color: ClinicPreferences.surface,
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.local_shipping_outlined),
              ),
              title: Text(
                vendorNames[o.vendorId] ?? 'مورد غير محدد',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('${o.status} · ${_date(o.orderedAt)}'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => _orderDetails(o),
            ),
          ),
        ),
    ],
  );

  Widget _itemsTab() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
    children: [
      _summary('المواد المسجلة', items.length, suffix: 'مادة'),
      const SizedBox(height: 8),
      _actionCard(
        'إضافة مورد',
        'تعريف شركة توريد مرة واحدة',
        Icons.storefront_outlined,
        () => _newVendor(),
      ),
      if (items.isEmpty)
        _empty('لم تسجل مواد بعد')
      else
        ...items.map(
          (i) => Card(
            elevation: 0,
            color: ClinicPreferences.surface,
            child: ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(
                i.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'المتوفر: ${i.currentQuantity} ${i.unit}${i.sku?.isNotEmpty == true ? ' · باركود ${i.sku}' : ''}',
              ),
            ),
          ),
        ),
    ],
  );

  Widget _summary(String title, int value, {String suffix = 'د.ع'}) =>
      Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: const Color(0xff123c3b),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white70,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title, style: const TextStyle(color: Colors.white)),
            ),
            Text(
              '$value $suffix',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ],
        ),
      );
  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.all(28),
    child: Center(
      child: Text(text, style: TextStyle(color: ClinicPreferences.muted)),
    ),
  );
  Widget _actionCard(
    String title,
    String sub,
    IconData icon,
    VoidCallback action,
  ) => Card(
    elevation: 0,
    color: ClinicPreferences.surface,
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(sub),
      trailing: const Icon(Icons.add),
      onTap: action,
    ),
  );

  Future<void> _newVendor() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة مورد مواد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [_field(name, 'اسم الشركة *'), _field(phone, 'رقم الهاتف')],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await db
        .into(db.clinicVendors)
        .insert(
          ClinicVendorsCompanion.insert(
            id: _uuid.v4(),
            name: name.text.trim(),
            kind: 'supplier',
            phone: Value(phone.text.trim().isEmpty ? null : phone.text.trim()),
            createdAt: DateTime.now(),
          ),
        );
    await _load();
  }

  Future<void> _newItemOrVendor() async => showModalBottomSheet<void>(
    context: context,
    builder: (c) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.inventory_2),
            title: const Text('تعريف مادة جديدة'),
            onTap: () {
              Navigator.pop(c);
              _newItem();
            },
          ),
          ListTile(
            leading: const Icon(Icons.storefront),
            title: const Text('إضافة مورد'),
            onTap: () {
              Navigator.pop(c);
              _newVendor();
            },
          ),
        ],
      ),
    ),
  );
  Future<void> _newItem() async {
    final name = TextEditingController();
    final code = TextEditingController();
    final unit = TextEditingController(text: 'قطعة');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('مادة مخزنية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(name, 'اسم المادة *'),
            _field(code, 'الباركود (اختياري)'),
            _field(unit, 'الوحدة'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await db
        .into(db.inventoryItems)
        .insert(
          InventoryItemsCompanion.insert(
            id: _uuid.v4(),
            name: name.text.trim(),
            sku: Value(code.text.trim().isEmpty ? null : code.text.trim()),
            unit: unit.text.trim().isEmpty ? 'قطعة' : unit.text.trim(),
            createdAt: DateTime.now(),
          ),
        );
    await _load();
  }

  Future<void> _newPurchase() async {
    final invoice = TextEditingController(),
        notes = TextEditingController(),
        ocr = TextEditingController();
    final lines = <_DraftLine>[];
    String? vendorId = vendors.firstOrNull?.id;
    String? imagePath;
    DateTime date = DateTime.now();
    Future<void> addLine(StateSetter refresh) async {
      final line = await _editLine();
      if (line != null) refresh(() => lines.add(line));
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('تسجيل فاتورة شراء'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: vendorId,
                    decoration: const InputDecoration(labelText: 'المورد'),
                    items: [
                      ...vendors.map(
                        (v) =>
                            DropdownMenuItem(value: v.id, child: Text(v.name)),
                      ),
                    ],
                    onChanged: (v) => refresh(() => vendorId = v),
                  ),
                  if (vendors.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'أضف المورد من تبويب المواد والموردين قبل تسجيل فاتورته.',
                      ),
                    ),
                  _field(invoice, 'رقم الفاتورة'),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('تاريخ الشراء'),
                    subtitle: Text(_date(date)),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: () async {
                      final x = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime(2010),
                        lastDate: DateTime(2100),
                      );
                      if (x != null) refresh(() => date = x);
                    },
                  ),
                  const Divider(),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'مواد الفاتورة',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        tooltip: 'إضافة بند',
                        onPressed: () => addLine(refresh),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                      IconButton(
                        tooltip: 'إرفاق صورة الفاتورة',
                        onPressed: () async {
                          final r = await _attachInvoice();
                          if (r != null) {
                            imagePath = r;
                            refresh(() {});
                          }
                        },
                        icon: const Icon(Icons.attach_file),
                      ),
                    ],
                  ),
                  if (imagePath != null)
                    const Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'تم إرفاق صورة الفاتورة · أدخل البنود والأسعار يدوياً',
                      ),
                    ),
                  TextField(
                    controller: ocr,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'تفريغ نص الفاتورة أو ملاحظات',
                    ),
                  ),
                  ...lines.asMap().entries.map(
                    (e) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.value.name),
                      subtitle: Text(
                        '${e.value.quantity} ${e.value.unit} × ${e.value.unitCost} = ${e.value.quantity * e.value.unitCost}',
                      ),
                      trailing: IconButton(
                        onPressed: () => refresh(() => lines.removeAt(e.key)),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  ),
                  if (lines.isEmpty)
                    const Text(
                      'أضف البنود يدوياً. يمكن إدخال الباركود لتعريف المادة ومطابقتها بالمخزون.',
                    ),
                  _field(notes, 'ملاحظات'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: lines.isEmpty || vendorId == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('حفظ الفاتورة'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final id = _uuid.v4();
    final now = DateTime.now();
    await db.transaction(() async {
      await db
          .into(db.materialPurchases)
          .insert(
            MaterialPurchasesCompanion.insert(
              id: id,
              vendorId: Value(vendorId),
              invoiceNumber: Value(
                invoice.text.trim().isEmpty ? null : invoice.text.trim(),
              ),
              purchasedAt: date,
              imagePath: Value(imagePath),
              ocrText: Value(ocr.text.trim().isEmpty ? null : ocr.text.trim()),
              notes: Value(
                notes.text.trim().isEmpty ? null : notes.text.trim(),
              ),
              createdAt: now,
            ),
          );
      for (final l in lines) {
        final item = await _findOrCreateItem(l);
        await db
            .into(db.materialPurchaseLines)
            .insert(
              MaterialPurchaseLinesCompanion.insert(
                id: _uuid.v4(),
                purchaseId: id,
                itemId: Value(item.id),
                itemName: l.name,
                barcode: Value(l.barcode),
                quantity: l.quantity,
                unit: l.unit,
                unitCost: l.unitCost,
                lineTotal: l.quantity * l.unitCost,
              ),
            );
        await (db.update(
          db.inventoryItems,
        )..where((x) => x.id.equals(item.id))).write(
          InventoryItemsCompanion(
            currentQuantity: Value(item.currentQuantity + l.quantity),
          ),
        );
        await db
            .into(db.inventoryMovements)
            .insert(
              InventoryMovementsCompanion.insert(
                id: _uuid.v4(),
                itemId: item.id,
                kind: 'in',
                quantity: l.quantity,
                unitCost: Value(l.unitCost),
                reference: Value('فاتورة $id'),
                occurredAt: now,
                createdAt: now,
              ),
            );
      }
    });
    await _load();
    widget.onChanged?.call();
  }

  Future<InventoryItem> _findOrCreateItem(_DraftLine line) async {
    InventoryItem? found;
    if (line.barcode != null)
      found = await (db.select(
        db.inventoryItems,
      )..where((r) => r.sku.equals(line.barcode!))).getSingleOrNull();
    found ??= await (db.select(
      db.inventoryItems,
    )..where((r) => r.name.equals(line.name))).getSingleOrNull();
    if (found != null) return found;
    final id = _uuid.v4();
    await db
        .into(db.inventoryItems)
        .insert(
          InventoryItemsCompanion.insert(
            id: id,
            name: line.name,
            sku: Value(line.barcode),
            unit: line.unit,
            createdAt: DateTime.now(),
          ),
        );
    return (await (db.select(
      db.inventoryItems,
    )..where((r) => r.id.equals(id))).getSingle());
  }

  Future<_DraftLine?> _editLine() async {
    final name = TextEditingController(),
        barcode = TextEditingController(),
        qty = TextEditingController(text: '1'),
        unit = TextEditingController(text: 'قطعة'),
        cost = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('بند الفاتورة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(name, 'اسم المادة *'),
            _field(barcode, 'الباركود (إدخال يدوي)'),
            Row(
              children: [
                Expanded(child: _field(qty, 'الكمية')),
                Expanded(child: _field(unit, 'الوحدة')),
                Expanded(
                  child: _field(
                    cost,
                    'سعر الوحدة',
                    keyboard: TextInputType.number,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    final q = int.tryParse(qty.text) ?? 0, c = int.tryParse(cost.text) ?? -1;
    if (result != true || name.text.trim().isEmpty || q < 1 || c < 0)
      return null;
    return _DraftLine(
      name.text.trim(),
      barcode.text.trim().isEmpty ? null : barcode.text.trim(),
      q,
      unit.text.trim().isEmpty ? 'قطعة' : unit.text.trim(),
      c,
    );
  }

  Future<void> _newOrder() async {
    final notes = TextEditingController();
    final lines = <_DraftLine>[];
    String? vendorId = vendors.firstOrNull?.id;
    DateTime? due;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('طلبية مواد جديدة'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: vendorId,
                    decoration: const InputDecoration(
                      labelText: 'الشركة الموردة',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('بدون تحديد'),
                      ),
                      ...vendors.map(
                        (v) =>
                            DropdownMenuItem(value: v.id, child: Text(v.name)),
                      ),
                    ],
                    onChanged: (v) => refresh(() => vendorId = v),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('التاريخ المتوقع'),
                    subtitle: Text(due == null ? 'غير محدد' : _date(due!)),
                    trailing: const Icon(Icons.event),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.now(),
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 1),
                        ),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) refresh(() => due = d);
                    },
                  ),
                  Row(
                    children: [
                      const Expanded(child: Text('المواد المطلوبة')),
                      IconButton(
                        onPressed: () async {
                          final l = await _editLine();
                          if (l != null) refresh(() => lines.add(l));
                        },
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  ...lines.map(
                    (l) => ListTile(
                      dense: true,
                      title: Text(l.name),
                      subtitle: Text('${l.quantity} ${l.unit}'),
                    ),
                  ),
                  _field(notes, 'ملاحظات'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: lines.isEmpty || vendorId == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('إنشاء الطلبية'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final id = _uuid.v4(), now = DateTime.now();
    await db.transaction(() async {
      await db
          .into(db.materialOrders)
          .insert(
            MaterialOrdersCompanion.insert(
              id: id,
              vendorId: Value(vendorId),
              status: const Value('مرسلة'),
              orderedAt: now,
              expectedAt: Value(due),
              notes: Value(
                notes.text.trim().isEmpty ? null : notes.text.trim(),
              ),
              createdAt: now,
            ),
          );
      for (final l in lines) {
        InventoryItem? item;
        if (l.barcode != null)
          item = await (db.select(
            db.inventoryItems,
          )..where((r) => r.sku.equals(l.barcode!))).getSingleOrNull();
        item ??= await (db.select(
          db.inventoryItems,
        )..where((r) => r.name.equals(l.name))).getSingleOrNull();
        await db
            .into(db.materialOrderLines)
            .insert(
              MaterialOrderLinesCompanion.insert(
                id: _uuid.v4(),
                orderId: id,
                itemId: Value(item?.id),
                itemName: l.name,
                barcode: Value(l.barcode),
                quantity: l.quantity,
                unit: l.unit,
              ),
            );
      }
    });
    await _load();
  }

  Future<void> _orderDetails(MaterialOrder order) async {
    final lines = await (db.select(
      db.materialOrderLines,
    )..where((x) => x.orderId.equals(order.id))).get();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'طلبية ${vendorNames[order.vendorId] ?? 'مواد'}',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              Text('الحالة: ${order.status}'),
              ...lines.map(
                (l) => ListTile(
                  title: Text(l.itemName),
                  subtitle: Text('${l.quantity} ${l.unit}'),
                ),
              ),
              if (order.status != 'مستلمة' && order.status != 'ملغاة')
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () async {
                        await (db.update(
                          db.materialOrders,
                        )..where((x) => x.id.equals(order.id))).write(
                          const MaterialOrdersCompanion(status: Value('ملغاة')),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                      child: const Text('إلغاء الطلبية'),
                    ),
                    FilledButton(
                      onPressed: () => _receiveOrder(order, lines, ctx),
                      child: const Text('استلام وإنشاء دين شراء'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _receiveOrder(
    MaterialOrder order,
    List<MaterialOrderLine> lines,
    BuildContext sheetContext,
  ) async {
    final costInputs = [
      for (var i = 0; i < lines.length; i++) TextEditingController(),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استلام الطلبية'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'أدخل سعر الوحدة لكل مادة. سيتم تحديث المخزون وإنشاء رصيد مستحق للمورد.',
              ),
              for (var i = 0; i < lines.length; i++)
                _field(
                  costInputs[i],
                  '${lines[i].itemName} · سعر الوحدة',
                  keyboard: TextInputType.number,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد الاستلام'),
          ),
        ],
      ),
    );
    final costs = costInputs.map((c) => int.tryParse(c.text) ?? -1).toList();
    if (ok != true || costs.any((x) => x < 0)) return;
    if (order.vendorId == null) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لا يمكن إنشاء دين دون مورد. أنشئ الطلبية مع تحديد الشركة.',
            ),
          ),
        );
      return;
    }
    final now = DateTime.now(), purchaseId = _uuid.v4();
    try {
      await db.transaction(() async {
        final current = await (db.select(
          db.materialOrders,
        )..where((o) => o.id.equals(order.id))).getSingle();
        if (current.status == 'مستلمة' || current.status == 'ملغاة') {
          throw StateError('الطلبية مستلمة أو ملغاة بالفعل.');
        }
        await db
            .into(db.materialPurchases)
            .insert(
              MaterialPurchasesCompanion.insert(
                id: purchaseId,
                vendorId: Value(order.vendorId),
                invoiceNumber: Value('طلبية ${order.id.substring(0, 6)}'),
                purchasedAt: now,
                createdAt: now,
              ),
            );
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i];
          var item = l.itemId == null
              ? null
              : await (db.select(
                  db.inventoryItems,
                )..where((x) => x.id.equals(l.itemId!))).getSingleOrNull();
          final resolvedItem =
              item ??
              await _findOrCreateItem(
                _DraftLine(l.itemName, l.barcode, l.quantity, l.unit, costs[i]),
              );
          final total = costs[i] * l.quantity;
          await db
              .into(db.materialPurchaseLines)
              .insert(
                MaterialPurchaseLinesCompanion.insert(
                  id: _uuid.v4(),
                  purchaseId: purchaseId,
                  itemId: Value(resolvedItem.id),
                  itemName: l.itemName,
                  barcode: Value(l.barcode),
                  quantity: l.quantity,
                  unit: l.unit,
                  unitCost: costs[i],
                  lineTotal: total,
                ),
              );
          await (db.update(
            db.inventoryItems,
          )..where((x) => x.id.equals(resolvedItem.id))).write(
            InventoryItemsCompanion(
              currentQuantity: Value(resolvedItem.currentQuantity + l.quantity),
            ),
          );
          await db
              .into(db.inventoryMovements)
              .insert(
                InventoryMovementsCompanion.insert(
                  id: _uuid.v4(),
                  itemId: resolvedItem.id,
                  kind: 'in',
                  quantity: l.quantity,
                  unitCost: Value(costs[i]),
                  reference: Value('طلبية ${order.id}'),
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }
        await (db.update(db.materialOrders)
              ..where((x) => x.id.equals(order.id)))
            .write(const MaterialOrdersCompanion(status: Value('مستلمة')));
      });
    } on StateError catch (error) {
      if (mounted) _message(error.message.toString());
      return;
    } catch (_) {
      if (mounted) _message('تعذر استلام الطلبية. لم تُسجل العملية.');
      return;
    }
    if (sheetContext.mounted) Navigator.pop(sheetContext);
    await _load();
    widget.onChanged?.call();
  }

  Future<void> _purchaseDetails(MaterialPurchase p) async {
    final lines = await (db.select(
      db.materialPurchaseLines,
    )..where((x) => x.purchaseId.equals(p.id))).get();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تفاصيل فاتورة ${p.invoiceNumber ?? ''}',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              ...lines.map(
                (l) => ListTile(
                  title: Text(l.itemName),
                  subtitle: Text(
                    '${l.quantity} ${l.unit} × ${_money(l.unitCost)}',
                  ),
                ),
              ),
              if (p.imagePath != null)
                Text(
                  'صورة الفاتورة مرفقة: ${p.imagePath!.split(RegExp(r'[/\\]')).last}',
                ),
              if (p.ocrText?.isNotEmpty == true)
                Text(p.ocrText!, maxLines: 4, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _payPurchase(MaterialPurchase p, int balance) async {
    final availableCash = await db.availableCashBalance();
    final maxCashPayment = availableCash < 0 ? 0 : availableCash;
    final amount = TextEditingController(
      text: '${balance < maxCashPayment ? balance : maxCashPayment}',
    );
    String method = 'نقدي';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('تسجيل دفعة للمورد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('المتبقي ${_money(balance)}'),
              Text('الرصيد النقدي المتاح ${_money(maxCashPayment)}'),
              _field(amount, 'مبلغ الدفعة', keyboard: TextInputType.number),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                items: ['نقدي', 'تحويل', 'بطاقة']
                    .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                    .toList(),
                onChanged: (x) => refresh(() => method = x ?? 'نقدي'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final value = int.tryParse(amount.text.trim()) ?? 0;
                if (value < 1 || value > balance || value > maxCashPayment) {
                  _message(
                    value > maxCashPayment
                        ? 'المبلغ يتجاوز الرصيد النقدي المتاح ${_money(maxCashPayment)}.'
                        : 'أدخل مبلغاً صحيحاً لا يتجاوز المتبقي للحساب.',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ الدفعة'),
            ),
          ],
        ),
      ),
    );
    final value = int.tryParse(amount.text) ?? 0;
    if (ok != true || value < 1 || value > balance) return;
    final now = DateTime.now(), vendorId = p.vendorId;
    if (vendorId == null) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('حدد المورد في بيانات الفاتورة قبل تسجيل الدفعة.'),
          ),
        );
      return;
    }
    try {
      await db.transaction(() async {
        await db.requireAvailableCash(value);
        await db.requireVendorBalance(value, purchaseId: p.id);
        await db
            .into(db.vendorPayments)
            .insert(
              VendorPaymentsCompanion.insert(
                id: _uuid.v4(),
                vendorId: vendorId,
                purchaseId: Value(p.id),
                amount: value,
                method: method,
                paidAt: now,
                createdAt: now,
              ),
            );
        await db
            .into(db.cashTransactions)
            .insert(
              CashTransactionsCompanion.insert(
                id: _uuid.v4(),
                kind: 'expense',
                category: 'مشتريات مواد',
                description: 'سداد فاتورة ${p.invoiceNumber ?? ''}',
                amount: value,
                method: method,
                occurredAt: now,
                createdAt: now,
              ),
            );
      });
    } on StateError catch (error) {
      _message(error.message.toString());
      return;
    }
    await _load();
    widget.onChanged?.call();
  }

  Future<String?> _attachInvoice() async {
    try {
      final image = await MobileClinicBridge.pickClinicalImage();
      if (image == null) return null;
      return image.path;
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذر إرفاق الصورة: $e')));
      return null;
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: TextField(
      controller: c,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    ),
  );
  void _message(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );

  String _date(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  String _money(int amount) => '$amount د.ع';
}

class _DraftLine {
  const _DraftLine(
    this.name,
    this.barcode,
    this.quantity,
    this.unit,
    this.unitCost,
  );
  final String name;
  final String? barcode;
  final int quantity;
  final String unit;
  final int unitCost;
}
