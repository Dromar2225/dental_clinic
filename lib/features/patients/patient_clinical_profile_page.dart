import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';

import '../../core/storage/clinic_database.dart';

/// Patient-reported information, entered and reviewed by clinic staff.
class PatientClinicalProfilePage extends ConsumerStatefulWidget {
  const PatientClinicalProfilePage({required this.patientId, super.key});
  final String patientId;

  @override
  ConsumerState<PatientClinicalProfilePage> createState() =>
      _PatientClinicalProfilePageState();
}

class _PatientClinicalProfilePageState
    extends ConsumerState<PatientClinicalProfilePage> {
  ClinicDatabase get db => ref.read(clinicDatabaseProvider);
  final _address = TextEditingController(), _sex = TextEditingController();
  final _conditions = TextEditingController(),
      _allergies = TextEditingController();
  final _medications = TextEditingController(),
      _surgeries = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _birth;
  String? _name, _error;
  bool _saving = false;
  List<TextEditingController> get _controllers => [
    _address,
    _sex,
    _conditions,
    _allergies,
    _medications,
    _surgeries,
    _notes,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final patient = await (db.select(
        db.patients,
      )..where((r) => r.id.equals(widget.patientId))).getSingleOrNull();
      if (!mounted) return;
      if (patient == null) {
        setState(() => _error = 'لم يُعثر على ملف المريض.');
        return;
      }
      setState(() {
        _name = patient.fullName;
        _birth = DateTime.tryParse(patient.dateOfBirth ?? '');
        _address.text = patient.address ?? '';
        _sex.text = patient.sex ?? '';
        _conditions.text = patient.medicalConditions ?? '';
        _allergies.text = patient.allergies ?? '';
        _medications.text = patient.currentMedications ?? '';
        _surgeries.text = patient.previousSurgeries ?? '';
        _notes.text = patient.clinicalNotes ?? '';
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل الملف.');
    }
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final first = DateTime(1900);
    final initial =
        _birth != null && !_birth!.isBefore(first) && !_birth!.isAfter(now)
        ? _birth!
        : DateTime(now.year - 30);
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: now,
    );
    if (date != null && mounted) setState(() => _birth = date);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    String? value(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    try {
      final changed =
          await (db.update(
            db.patients,
          )..where((r) => r.id.equals(widget.patientId))).write(
            PatientsCompanion(
              dateOfBirth: Value(
                _birth == null
                    ? null
                    : '${_birth!.year.toString().padLeft(4, '0')}-${_birth!.month.toString().padLeft(2, '0')}-${_birth!.day.toString().padLeft(2, '0')}',
              ),
              address: Value(value(_address)),
              sex: Value(value(_sex)),
              medicalConditions: Value(value(_conditions)),
              allergies: Value(value(_allergies)),
              currentMedications: Value(value(_medications)),
              previousSurgeries: Value(value(_surgeries)),
              clinicalNotes: Value(value(_notes)),
            ),
          );
      if (changed == 0) throw StateError('Patient missing');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم حفظ الملف السريري.')));
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حفظ الملف. أعد المحاولة.')),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      maxLines: lines,
      decoration: InputDecoration(
        labelText: label,
        alignLabelWithHint: lines > 1,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          _name == null ? 'الملف السريري' : 'الملف السريري · $_name',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : _name == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'البيانات الشخصية',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickBirth,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    _birth == null
                        ? 'تاريخ الميلاد'
                        : '${_birth!.year}/${_birth!.month}/${_birth!.day}',
                  ),
                ),
                if (_birth != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _birth = null),
                      child: const Text('مسح التاريخ'),
                    ),
                  ),
                const SizedBox(height: 10),
                _field(_sex, 'الجنس'),
                _field(_address, 'العنوان'),
                const Text(
                  'التاريخ الطبي',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 12),
                _field(_allergies, 'الحساسيات المسجلة', lines: 2),
                _field(_conditions, 'الأمراض والحالات المزمنة', lines: 2),
                _field(_medications, 'الأدوية الحالية', lines: 2),
                _field(_surgeries, 'العمليات السابقة', lines: 2),
                _field(_notes, 'ملاحظات سريرية', lines: 3),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('حفظ الملف'),
                ),
              ],
            ),
    ),
  );
}
