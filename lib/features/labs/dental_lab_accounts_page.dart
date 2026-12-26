import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/storage/clinic_database.dart';

class DentalLabAccountsPage extends ConsumerStatefulWidget {
  const DentalLabAccountsPage({super.key, this.initialCaseId, this.onChanged});
  final String? initialCaseId;
  final VoidCallback? onChanged;
  @override
  ConsumerState<DentalLabAccountsPage> createState() =>
      _DentalLabAccountsPageState();
}

class _DentalLabAccountsPageState extends ConsumerState<DentalLabAccountsPage> {
  static const _uuid = Uuid();
  ClinicDatabase get db => ref.read(clinicDatabaseProvider);
  List<ClinicVendor> labs = [];
  List<LaboratoryService> services = [];
  List<SpecialtyCase> cases = [];
  List<CaseLabJob> jobs = [];
  List<VendorPayment> payments = [];
  Map<String, String> patientNames = {};
  Map<String, String> labNames = {};
  bool loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l =
        await (db.select(db.clinicVendors)
              ..where((x) => x.kind.equals('laboratory'))
              ..orderBy([(x) => OrderingTerm.asc(x.name)]))
            .get();
    final s = await (db.select(
      db.laboratoryServices,
    )..where((x) => x.isActive.equals(true))).get();
    final c = await db.select(db.specialtyCases).get();
    final p = await db.select(db.patients).get();
    final j = await (db.select(
      db.caseLabJobs,
    )..orderBy([(x) => OrderingTerm.desc(x.orderedAt)])).get();
    final pay = await db.select(db.vendorPayments).get();
    if (!mounted) return;
    setState(() {
      labs = l;
      services = s;
      cases = c;
      jobs = j;
      payments = pay;
      patientNames = {for (final x in p) x.id: x.fullName};
      labNames = {for (final x in l) x.id: x.name};
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: DefaultTabController(
      length: 2,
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
                      tabs: [
                        Tab(text: 'حسابات الحالات'),
                        Tab(text: 'المختبرات والأسعار'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(children: [_jobsTab(), _labsTab()]),
                  ),
                ],
              ),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            onPressed: () => DefaultTabController.of(ctx).index == 0
                ? _newLabJob()
                : _newLab(),
            icon: const Icon(Icons.add),
            label: Text(
              DefaultTabController.of(ctx).index == 0
                  ? 'إسناد حالة'
                  : 'إضافة مختبر',
            ),
          ),
        ),
      ),
    ),
  );
  Widget _jobsTab() {
    int owed = 0;
    for (final j in jobs) {
      owed += (j.cost - _paidForJob(j.id)).clamp(0, 1 << 30);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      children: [
        _summary('إجمالي المستحق للمختبرات', owed),
        const SizedBox(height: 8),
        if (jobs.isEmpty)
          _empty('لا توجد أعمال مختبر مسجلة')
        else
          ...jobs.map((j) {
            final rest = (j.cost - _paidForJob(j.id)).clamp(0, 1 << 30);
            final c = cases.where((x) => x.id == j.caseId).firstOrNull;
            return Card(
              elevation: 0,
              color: ClinicPreferences.surface,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: rest > 0
                      ? const Color(0xffffeee6)
                      : const Color(0xffe2f3ee),
                  child: Icon(
                    rest > 0 ? Icons.biotech_outlined : Icons.check,
                    color: rest > 0 ? Colors.deepOrange : Colors.teal,
                  ),
                ),
                title: Text(
                  patientNames[c?.patientId] ?? 'حالة',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${labNames[j.laboratoryId] ?? 'مختبر'} · ${j.description}\nالكلفة ${_money(j.cost)} · المتبقي ${_money(rest)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: rest > 0
                    ? IconButton(
                        tooltip: 'تسديد',
                        onPressed: () => _pay(j, rest),
                        icon: const Icon(Icons.payments_outlined),
                      )
                    : const Icon(Icons.chevron_left),
                onTap: () => _jobDetails(j),
              ),
            );
          }),
      ],
    );
  }

  Widget _labsTab() => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
    children: [
      _summary('المختبرات المعرفة', labs.length, suffix: 'مختبر'),
      const SizedBox(height: 8),
      if (labs.isEmpty)
        _empty('أضف مختبراً لتعريف قائمة أسعاره')
      else
        ...labs.map((l) {
          final ls = services.where((s) => s.laboratoryId == l.id).toList();
          final owed = jobs
              .where((j) => j.laboratoryId == l.id)
              .fold<int>(
                0,
                (x, j) => x + (j.cost - _paidForJob(j.id)).clamp(0, 1 << 30),
              );
          return Card(
            elevation: 0,
            color: ClinicPreferences.surface,
            child: ExpansionTile(
              leading: const CircleAvatar(child: Icon(Icons.biotech_outlined)),
              title: Text(
                l.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('مستحق ${_money(owed)} · ${ls.length} خدمة'),
              children: [
                if (l.phone?.isNotEmpty == true)
                  ListTile(title: Text('هاتف: ${l.phone}')),
                ...ls.map(
                  (s) => ListTile(
                    dense: true,
                    title: Text(s.name),
                    trailing: Text(_money(s.price)),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _addService(l),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة سعر'),
                  ),
                ),
              ],
            ),
          );
        }),
    ],
  );
  int _paidForJob(String id) => payments
      .where((p) => p.labJobId == id)
      .fold<int>(0, (s, p) => s + p.amount);
  Widget _summary(String t, int v, {String suffix = 'د.ع'}) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: const Color(0xff123c3b),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        const Icon(Icons.account_balance_outlined, color: Colors.white70),
        const SizedBox(width: 10),
        Expanded(
          child: Text(t, style: const TextStyle(color: Colors.white)),
        ),
        Text(
          '$v $suffix',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
  Widget _empty(String t) => Padding(
    padding: const EdgeInsets.all(26),
    child: Center(
      child: Text(t, style: TextStyle(color: ClinicPreferences.muted)),
    ),
  );
  Future<void> _newLab() async {
    final n = TextEditingController(), phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة مختبر'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [_field(n, 'اسم المختبر *'), _field(phone, 'الهاتف')],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || n.text.trim().isEmpty) return;
    await db
        .into(db.clinicVendors)
        .insert(
          ClinicVendorsCompanion.insert(
            id: _uuid.v4(),
            name: n.text.trim(),
            kind: 'laboratory',
            phone: Value(phone.text.trim().isEmpty ? null : phone.text.trim()),
            createdAt: DateTime.now(),
          ),
        );
    await _load();
  }

  Future<void> _addService(ClinicVendor lab) async {
    final n = TextEditingController(), price = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('قائمة أسعار ${lab.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(n, 'اسم الخدمة (تلبيسة، جسر...)'),
            _field(price, 'السعر', keyboard: TextInputType.number),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    final value = int.tryParse(price.text) ?? -1;
    if (ok != true || n.text.trim().isEmpty || value < 0) return;
    await db
        .into(db.laboratoryServices)
        .insert(
          LaboratoryServicesCompanion.insert(
            id: _uuid.v4(),
            laboratoryId: lab.id,
            name: n.text.trim(),
            price: value,
            createdAt: DateTime.now(),
          ),
        );
    await _load();
  }

  Future<void> _newLabJob() async {
    if (labs.isEmpty) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('أضف مختبراً أولاً.')));
      return;
    }
    if (cases.isEmpty) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('سجل حالة تركيبة أو حالة علاجية أولاً.'),
          ),
        );
      return;
    }
    String? caseId = widget.initialCaseId,
        laboratoryId = labs.first.id,
        serviceId;
    final desc = TextEditingController(), cost = TextEditingController();
    int unitsForCase() {
      final selected = cases.where((c) => c.id == caseId).firstOrNull;
      try {
        final data =
            jsonDecode(selected?.clinicalData ?? '{}') as Map<String, dynamic>;
        return (int.tryParse('${data['عدد الأسنان']}') ?? 1).clamp(1, 32);
      } catch (_) {
        return 1;
      }
    }

    final now = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('إسناد عمل للمختبر'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: caseId,
                  decoration: const InputDecoration(
                    labelText: 'الحالة / المريض',
                  ),
                  items: cases
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            '${patientNames[c.patientId] ?? 'مريض'} · ${c.kind}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => refresh(() {
                    caseId = v;
                    if (serviceId != null) {
                      final service = services.firstWhere(
                        (s) => s.id == serviceId,
                      );
                      cost.text = '${service.price * unitsForCase()}';
                    }
                  }),
                ),
                DropdownButtonFormField<String>(
                  initialValue: laboratoryId,
                  decoration: const InputDecoration(labelText: 'المختبر'),
                  items: labs
                      .map(
                        (l) =>
                            DropdownMenuItem(value: l.id, child: Text(l.name)),
                      )
                      .toList(),
                  onChanged: (v) => refresh(() {
                    laboratoryId = v;
                    serviceId = null;
                    cost.clear();
                  }),
                ),
                if (services
                    .where((s) => s.laboratoryId == laboratoryId)
                    .isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: serviceId,
                    decoration: const InputDecoration(
                      labelText: 'سعر جاهز (اختياري)',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('تحديد الكلفة يدوياً'),
                      ),
                      ...services
                          .where((s) => s.laboratoryId == laboratoryId)
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text('${s.name} · ${s.price}'),
                            ),
                          ),
                    ],
                    onChanged: (v) => refresh(() {
                      serviceId = v;
                      if (v != null) {
                        desc.text = services.firstWhere((s) => s.id == v).name;
                        cost.text =
                            '${services.firstWhere((s) => s.id == v).price * unitsForCase()}';
                      }
                    }),
                  ),
                _field(desc, 'نوع العمل / الأسنان'),
                _field(
                  cost,
                  'الكلفة على العيادة',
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
              child: const Text('حفظ العمل'),
            ),
          ],
        ),
      ),
    );
    final value = int.tryParse(cost.text) ?? -1;
    if (ok != true ||
        caseId == null ||
        laboratoryId == null ||
        desc.text.trim().isEmpty ||
        value < 0)
      return;
    await db
        .into(db.caseLabJobs)
        .insert(
          CaseLabJobsCompanion.insert(
            id: _uuid.v4(),
            caseId: caseId!,
            laboratoryId: laboratoryId!,
            serviceId: Value(serviceId),
            description: desc.text.trim(),
            cost: value,
            status: const Value('جديد'),
            orderedAt: now,
            createdAt: now,
          ),
        );
    await _load();
  }

  Future<void> _pay(CaseLabJob job, int balance) async {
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
          title: const Text('دفعة للمختبر'),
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
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => refresh(() => method = v ?? 'نقدي'),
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
              child: const Text('تسجيل الدفعة'),
            ),
          ],
        ),
      ),
    );
    final v = int.tryParse(amount.text) ?? 0;
    if (ok != true || v < 1 || v > balance) return;
    final now = DateTime.now();
    try {
      await db.transaction(() async {
        await db.requireAvailableCash(v);
        await db.requireVendorBalance(v, labJobId: job.id);
        await db
            .into(db.vendorPayments)
            .insert(
              VendorPaymentsCompanion.insert(
                id: _uuid.v4(),
                vendorId: job.laboratoryId,
                labJobId: Value(job.id),
                amount: v,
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
                category: 'حساب مختبر',
                description: 'سداد ${job.description}',
                amount: v,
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

  Future<void> _jobDetails(CaseLabJob job) async {
    final history = payments.where((p) => p.labJobId == job.id).toList();
    final c = cases.where((x) => x.id == job.caseId).firstOrNull;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('حساب المختبر', style: Theme.of(ctx).textTheme.titleLarge),
              Text('المريض: ${patientNames[c?.patientId] ?? '—'}'),
              Text('المختبر: ${labNames[job.laboratoryId] ?? '—'}'),
              Text('العمل: ${job.description}'),
              Text(
                'الكلفة: ${_money(job.cost)} · المسدد: ${_money(_paidForJob(job.id))}',
              ),
              const Divider(),
              ...history.map(
                (p) => ListTile(
                  dense: true,
                  title: Text('دفعة ${_money(p.amount)}'),
                  subtitle: Text('${p.method} · ${p.paidAt.toLocal()}'),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _transferJob(job);
                    },
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('إسناد/نقل لمختبر آخر'),
                  ),
                  if (job.status != 'مكتمل')
                    FilledButton(
                      onPressed: () async {
                        await (db.update(
                          db.caseLabJobs,
                        )..where((x) => x.id.equals(job.id))).write(
                          const CaseLabJobsCompanion(status: Value('مكتمل')),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                      child: const Text('تحديد كمكتمل'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _transferJob(CaseLabJob job) async {
    if (job.status == 'مكتمل' || _paidForJob(job.id) > 0) {
      _message('لا يمكن نقل عمل مكتمل أو مسدد. سوّ الحساب السابق أولاً.');
      return;
    }
    final alternatives = labs.where((l) => l.id != job.laboratoryId).toList();
    if (alternatives.isEmpty) {
      _message('أضف مختبراً آخر أولاً.');
      return;
    }
    String labId = alternatives.first.id;
    String? serviceId;
    var count = 1;
    final c = cases.where((c) => c.id == job.caseId).firstOrNull;
    try {
      final data = jsonDecode(c?.clinicalData ?? '{}') as Map<String, dynamic>;
      count = (int.tryParse('${data['عدد الأسنان']}') ?? 1).clamp(1, 32);
    } catch (_) {}
    final cost = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('نقل العمل إلى مختبر آخر'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: labId,
                  decoration: const InputDecoration(
                    labelText: 'المختبر الجديد',
                  ),
                  items: alternatives
                      .map(
                        (l) =>
                            DropdownMenuItem(value: l.id, child: Text(l.name)),
                      )
                      .toList(),
                  onChanged: (v) => refresh(() {
                    labId = v!;
                    serviceId = null;
                    cost.clear();
                  }),
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey(labId),
                  initialValue: serviceId,
                  decoration: const InputDecoration(labelText: 'خدمة المختبر'),
                  items: services
                      .where((s) => s.laboratoryId == labId)
                      .map(
                        (s) =>
                            DropdownMenuItem(value: s.id, child: Text(s.name)),
                      )
                      .toList(),
                  onChanged: (v) => refresh(() {
                    serviceId = v;
                    if (v != null)
                      cost.text =
                          '${services.firstWhere((s) => s.id == v).price * count}';
                  }),
                ),
                _field(
                  cost,
                  'إجمالي تكلفة المختبر',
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
              child: const Text('تأكيد النقل'),
            ),
          ],
        ),
      ),
    );
    final amount = int.tryParse(cost.text);
    cost.dispose();
    if (ok != true) return;
    if (amount == null || amount < 0 || serviceId == null) {
      _message('اختر الخدمة وأدخل تكلفة صحيحة.');
      return;
    }
    try {
      await db.transaction(() async {
        final paid = await (db.select(
          db.vendorPayments,
        )..where((p) => p.labJobId.equals(job.id))).get();
        final current = await (db.select(
          db.caseLabJobs,
        )..where((j) => j.id.equals(job.id))).getSingle();
        if (paid.isNotEmpty || current.status == 'مكتمل') {
          throw StateError('تغير حساب العمل. راجع الدفعات أولاً.');
        }
        await (db.update(
          db.caseLabJobs,
        )..where((j) => j.id.equals(job.id))).write(
          CaseLabJobsCompanion(
            laboratoryId: Value(labId),
            serviceId: Value(serviceId),
            cost: Value(amount),
          ),
        );
        await db
            .into(db.caseEvents)
            .insert(
              CaseEventsCompanion.insert(
                id: _uuid.v4(),
                caseId: job.caseId,
                title: 'نقل عمل المختبر',
                details:
                    '${labNames[job.laboratoryId]} ← ${labNames[labId]} · $amount',
                occurredAt: DateTime.now(),
                author: 'العيادة',
                createdAt: DateTime.now(),
              ),
            );
      });
      await _load();
      widget.onChanged?.call();
    } catch (_) {
      if (mounted)
        _message('تعذر نقل العمل. تحقق من حساب المختبر وحاول مجدداً.');
    }
  }

  Widget _field(TextEditingController c, String l, {TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          decoration: InputDecoration(
            labelText: l,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );

  void _message(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );

  String _money(int v) => '$v د.ع';
}
