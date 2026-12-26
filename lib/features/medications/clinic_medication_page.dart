import 'package:drift/drift.dart' hide Column;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform/mobile_clinic_bridge.dart';
import '../../core/storage/clinic_database.dart';
import '../../theme/clinic_palette.dart';

class ClinicPatientOption {
  const ClinicPatientOption(this.id, this.name);
  final String id;
  final String name;
}

class ClinicMedicationPage extends ConsumerStatefulWidget {
  const ClinicMedicationPage({
    required this.patients,
    required this.clinician,
    required this.clinicName,
    required this.onChanged,
    this.initialPatientId,
    super.key,
  });

  final List<ClinicPatientOption> patients;
  final String clinician;
  final String clinicName;
  final String? initialPatientId;
  final VoidCallback onChanged;

  @override
  ConsumerState<ClinicMedicationPage> createState() =>
      _ClinicMedicationPageState();
}

class _ClinicMedicationPageState extends ConsumerState<ClinicMedicationPage> {
  static const _uuid = Uuid();
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);
  List<Medication> _medications = [];
  List<Prescription> _prescriptions = [];
  bool _loading = true;
  String _query = '';
  bool _autoStartedPrescription = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final meds = await (_db.select(
      _db.medications,
    )..orderBy([(row) => OrderingTerm.asc(row.name)])).get();
    final prescriptions = await (_db.select(
      _db.prescriptions,
    )..orderBy([(row) => OrderingTerm.desc(row.createdAt)])).get();
    if (!mounted) return;
    setState(() {
      _medications = meds;
      _prescriptions = prescriptions;
      _loading = false;
    });
    if (!_autoStartedPrescription &&
        widget.initialPatientId != null &&
        meds.any((medication) => medication.isActive)) {
      _autoStartedPrescription = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _writePrescription();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final medications = _medications
        .where(
          (item) =>
              query.isEmpty ||
              item.name.toLowerCase().contains(query) ||
              (item.strength ?? '').toLowerCase().contains(query) ||
              (item.form ?? '').toLowerCase().contains(query),
        )
        .toList();
    final prescriptions = _prescriptions.where((item) {
      final patientName =
          widget.patients
              .where((p) => p.id == item.patientId)
              .firstOrNull
              ?.name ??
          '';
      return query.isEmpty ||
          item.medicationName.toLowerCase().contains(query) ||
          patientName.toLowerCase().contains(query);
    }).toList();
    return Directionality(
      textDirection: ClinicPreferences.direction,
      child: Scaffold(
        backgroundColor: ClinicPreferences.background,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _editMedication,
          icon: const Icon(Icons.add),
          label: const Text('إضافة دواء للقائمة'),
          backgroundColor: navy,
          foregroundColor: Colors.white,
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: teal))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                children: [
                  _topCard(),
                  const SizedBox(height: 18),
                  TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      labelText: 'ابحث بالدواء أو المريض',
                      prefixIcon: Icon(Icons.search),
                      filled: true,
                      fillColor: ClinicPreferences.surface,
                      border: OutlineInputBorder(borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _sectionTitle('قائمة الأدوية', '${medications.length} دواء'),
                  if (medications.isEmpty)
                    _empty(
                      'لا توجد أدوية مطابقة. أضف الأدوية المعتمدة أو غيّر البحث.',
                    )
                  else
                    ...medications.map(_medicationTile),
                  const SizedBox(height: 18),
                  _sectionTitle(
                    'الوصفات الأخيرة',
                    '${prescriptions.length} وصفة',
                  ),
                  if (prescriptions.isEmpty)
                    _empty(
                      'ستظهر هنا الوصفات المحفوظة مع إمكانية إعادة طباعتها.',
                    )
                  else
                    ...prescriptions.take(30).map(_prescriptionTile),
                ],
              ),
      ),
    );
  }

  Widget _topCard() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: ClinicPreferences.headerColors,
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      ),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'الأدوية والوصفات',
          style: TextStyle(
            color: ClinicPreferences.foreground,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'الطبيب المناوب: ${widget.clinician}',
          style: TextStyle(color: ClinicPreferences.muted, fontSize: 12),
        ),
        const SizedBox(height: 13),
        FilledButton.icon(
          onPressed:
              widget.patients.isEmpty ||
                  _medications.where((m) => m.isActive).isEmpty
              ? null
              : _writePrescription,
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text('كتابة وصفة جديدة'),
          style: FilledButton.styleFrom(
            backgroundColor: ClinicPreferences.tint,
            foregroundColor: ClinicPreferences.accent,
          ),
        ),
        if (widget.patients.isEmpty ||
            _medications.where((m) => m.isActive).isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'يلزم وجود ملف مريض ودواء نشط لكتابة وصفة.',
              style: TextStyle(color: ClinicPreferences.muted, fontSize: 11),
            ),
          ),
      ],
    ),
  );

  Widget _sectionTitle(String title, String count) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: ClinicPreferences.foreground,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
        Text(
          count,
          style: TextStyle(color: ClinicPreferences.muted, fontSize: 11),
        ),
      ],
    ),
  );

  Widget _empty(String text) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      text,
      style: TextStyle(color: ClinicPreferences.muted, fontSize: 12),
    ),
  );

  Widget _medicationTile(Medication item) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 7),
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: item.isActive ? mint : cream,
        child: Icon(
          Icons.medication_outlined,
          color: item.isActive ? teal : Colors.black38,
        ),
      ),
      title: Text(
        item.name,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          item.strength,
          item.form,
          if (!item.isActive) 'مؤرشف',
        ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
      ),
      onTap: () => _editMedication(item),
      trailing: PopupMenuButton<String>(
        onSelected: (action) {
          if (action == 'toggle') _toggleMedication(item);
          if (action == 'delete') _deleteMedication(item);
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'toggle',
            child: Text(item.isActive ? 'أرشفة' : 'إعادة تفعيل'),
          ),
          const PopupMenuItem(value: 'delete', child: Text('حذف')),
        ],
      ),
    ),
  );

  Widget _prescriptionTile(Prescription item) {
    final patient = widget.patients
        .where((p) => p.id == item.patientId)
        .firstOrNull;
    return Card(
      color: ClinicPreferences.surface,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: ClinicPreferences.tint,
          child: Icon(
            Icons.receipt_long_outlined,
            color: ClinicPreferences.accent,
          ),
        ),
        title: Text(
          item.medicationName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${patient?.name ?? 'مريض'} · ${item.dose} · ${_date(item.createdAt)}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (action) {
            if (action == 'print')
              _printPrescription(item, patient?.name ?? 'مريض');
            if (action == 'delete') _deletePrescription(item);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'print', child: Text('طباعة الوصفة')),
            PopupMenuItem(value: 'delete', child: Text('حذف الوصفة')),
          ],
          icon: Icon(Icons.more_vert, color: ClinicPreferences.accent),
        ),
        onTap: () => _printPrescription(item, patient?.name ?? 'مريض'),
      ),
    );
  }

  Future<void> _editMedication([Medication? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final strength = TextEditingController(text: existing?.strength ?? '');
    final form = TextEditingController(text: existing?.form ?? '');
    final instructions = TextEditingController(
      text: existing?.instructions ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: ClinicPreferences.direction,
        child: AlertDialog(
          title: Text(existing == null ? 'إضافة دواء' : 'تعديل الدواء'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _textField(
                    name,
                    'الاسم التجاري أو العلمي *',
                    Icons.medication_outlined,
                  ),
                  const SizedBox(height: 9),
                  _textField(
                    strength,
                    'التركيز (اختياري)',
                    Icons.science_outlined,
                  ),
                  const SizedBox(height: 9),
                  _textField(
                    form,
                    'الشكل الدوائي (اختياري)',
                    Icons.category_outlined,
                  ),
                  const SizedBox(height: 9),
                  _textField(
                    instructions,
                    'تعليمات افتراضية (اختياري)',
                    Icons.notes_outlined,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('أدخل اسم الدواء.')),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ الدواء'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final duplicate = _medications.any(
      (item) =>
          item.id != existing?.id &&
          item.name.trim().toLowerCase() == name.text.trim().toLowerCase() &&
          (item.strength ?? '').trim().toLowerCase() ==
              strength.text.trim().toLowerCase(),
    );
    if (duplicate) {
      _message(
        'هذا الدواء والتركيز معرفان مسبقاً؛ اختر الدواء من القائمة عند كتابة الوصفة.',
      );
      return;
    }
    final strengthValue = Value(
      strength.text.trim().isEmpty ? null : strength.text.trim(),
    );
    final formValue = Value(form.text.trim().isEmpty ? null : form.text.trim());
    final notesValue = Value(
      instructions.text.trim().isEmpty ? null : instructions.text.trim(),
    );
    if (existing == null) {
      await _db
          .into(_db.medications)
          .insert(
            MedicationsCompanion.insert(
              id: _uuid.v4(),
              name: name.text.trim(),
              strength: strengthValue,
              form: formValue,
              instructions: notesValue,
              createdAt: DateTime.now(),
            ),
          );
    } else {
      await (_db.update(
        _db.medications,
      )..where((row) => row.id.equals(existing.id))).write(
        MedicationsCompanion(
          name: Value(name.text.trim()),
          strength: strengthValue,
          form: formValue,
          instructions: notesValue,
        ),
      );
    }
    await _load();
  }

  Future<void> _toggleMedication(Medication item) async {
    await (_db.update(_db.medications)..where((row) => row.id.equals(item.id)))
        .write(MedicationsCompanion(isActive: Value(!item.isActive)));
    await _load();
  }

  Future<bool> _confirmDelete(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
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
      ) ??
      false;

  Future<void> _deleteMedication(Medication item) async {
    if (!await _confirmDelete(
      'حذف الدواء؟',
      'سيحذف «${item.name}» من قائمة الأدوية. الوصفات السابقة تبقى محفوظة.',
    ))
      return;
    await (_db.delete(
      _db.medications,
    )..where((r) => r.id.equals(item.id))).go();
    await _load();
  }

  Future<void> _deletePrescription(Prescription item) async {
    if (!await _confirmDelete(
      'حذف الوصفة؟',
      'سيتم حذف هذه الوصفة من سجل المريض.',
    ))
      return;
    await (_db.delete(
      _db.prescriptions,
    )..where((r) => r.id.equals(item.id))).go();
    await _load();
  }

  Future<void> _writePrescription() async {
    final activeMeds = _medications.where((med) => med.isActive).toList();
    if (activeMeds.isEmpty || widget.patients.isEmpty) return;
    var patientId =
        widget.initialPatientId != null &&
            widget.patients.any((p) => p.id == widget.initialPatientId)
        ? widget.initialPatientId!
        : widget.patients.first.id;
    var medicationId = activeMeds.first.id;
    final dose = TextEditingController();
    final frequency = TextEditingController();
    final duration = TextEditingController();
    final quantity = TextEditingController();
    final instructions = TextEditingController(
      text: activeMeds.first.instructions ?? '',
    );
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: AlertDialog(
            title: const Text('وصفة دوائية جديدة'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 390,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: patientId,
                      decoration: _decoration('المريض', Icons.person_outline),
                      items: widget.patients
                          .map(
                            (p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(p.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          refresh(() => patientId = value ?? patientId),
                    ),
                    const SizedBox(height: 9),
                    DropdownButtonFormField<String>(
                      initialValue: medicationId,
                      decoration: _decoration(
                        'الدواء والتركيز',
                        Icons.medication_outlined,
                      ),
                      items: activeMeds
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.id,
                              child: Text(
                                '${m.name}${m.strength?.isNotEmpty == true ? ' · ${m.strength}' : ''}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        refresh(() {
                          medicationId = value;
                          final med = activeMeds.firstWhere(
                            (m) => m.id == value,
                          );
                          instructions.text = med.instructions ?? '';
                        });
                      },
                    ),
                    const SizedBox(height: 9),
                    _textField(dose, 'الجرعة *', Icons.science_outlined),
                    const SizedBox(height: 9),
                    _textField(
                      frequency,
                      'عدد مرات الاستخدام *',
                      Icons.schedule_outlined,
                    ),
                    const SizedBox(height: 9),
                    _textField(duration, 'المدة *', Icons.timelapse_outlined),
                    const SizedBox(height: 9),
                    _textField(
                      quantity,
                      'الكمية المصروفة (اختياري)',
                      Icons.inventory_2_outlined,
                    ),
                    const SizedBox(height: 9),
                    _textField(
                      instructions,
                      'تعليمات للمريض (اختياري)',
                      Icons.notes_outlined,
                      maxLines: 2,
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (dose.text.trim().isEmpty ||
                      frequency.text.trim().isEmpty ||
                      duration.text.trim().isEmpty) {
                    refresh(
                      () => error = 'أكمل الجرعة والتكرار والمدة قبل الحفظ.',
                    );
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('حفظ وطباعة'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true) return;
    final med = activeMeds.firstWhere((m) => m.id == medicationId);
    final rowId = _uuid.v4();
    final now = DateTime.now();
    await _db
        .into(_db.prescriptions)
        .insert(
          PrescriptionsCompanion.insert(
            id: rowId,
            patientId: patientId,
            clinician: widget.clinician,
            medicationName: med.name,
            strength: Value(med.strength),
            dose: dose.text.trim(),
            frequency: frequency.text.trim(),
            duration: duration.text.trim(),
            quantity: Value(
              quantity.text.trim().isEmpty ? null : quantity.text.trim(),
            ),
            instructions: Value(
              instructions.text.trim().isEmpty
                  ? null
                  : instructions.text.trim(),
            ),
            createdAt: now,
          ),
        );
    await _load();
    widget.onChanged();
    final patient = widget.patients.firstWhere((p) => p.id == patientId);
    final savedPrescription = _prescriptions.firstWhere((p) => p.id == rowId);
    await _printPrescription(savedPrescription, patient.name);
  }

  Future<void> _printPrescription(Prescription item, String patient) async {
    try {
      await MobileClinicBridge.printPrescription({
        'clinic': widget.clinicName,
        'patient': patient,
        'clinician': item.clinician,
        'date': _date(item.createdAt),
        'medication': item.medicationName,
        'strength': item.strength ?? '',
        'dose': item.dose,
        'frequency': item.frequency,
        'duration': item.duration,
        'quantity': item.quantity ?? 'غير محدد',
        'instructions': item.instructions ?? 'لا توجد',
      });
    } on PlatformException catch (error) {
      _message(
        'تعذرت الطباعة: ${error.message ?? 'تحقق من خدمة الطباعة في الجهاز.'}',
      );
    } on MissingPluginException {
      _message('الطباعة متاحة في نسخة Android من التطبيق.');
    }
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
  }) => TextField(
    controller: controller,
    maxLines: maxLines,
    decoration: _decoration(label, icon),
  );

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: ClinicPreferences.accent),
    filled: true,
    fillColor: const Color(0xFFF5F8F6),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide.none,
    ),
  );

  String _date(DateTime date) =>
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
  );
}
