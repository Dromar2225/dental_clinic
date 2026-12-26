import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/storage/clinic_database.dart';
import '../../theme/clinic_palette.dart';

class ClinicStaffPage extends ConsumerStatefulWidget {
  const ClinicStaffPage({required this.onChanged, super.key});

  final VoidCallback onChanged;

  @override
  ConsumerState<ClinicStaffPage> createState() => _ClinicStaffPageState();
}

class _ClinicStaffPageState extends ConsumerState<ClinicStaffPage> {
  static const _uuid = Uuid();
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);
  List<ClinicStaffData> _staff = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await (_db.select(
      _db.clinicStaff,
    )..orderBy([(row) => OrderingTerm.asc(row.name)])).get();
    if (!mounted) return;
    setState(() {
      _staff = rows;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      backgroundColor: ClinicPreferences.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة طبيب'),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: teal))
          : _staff.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 35),
                Icon(
                  Icons.medical_services_outlined,
                  size: 50,
                  color: ClinicPreferences.accent,
                ),
                const SizedBox(height: 12),
                Text(
                  'أضف أسماء أطباء العيادة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: ClinicPreferences.foreground,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'يمكن تفعيل أكثر من طبيب مناوب في الوقت نفسه من هذه القائمة أو من رمز الأطباء أعلى التطبيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: ClinicPreferences.muted),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
              children: [
                _infoCard(),
                const SizedBox(height: 12),
                ..._staff.map(_staffTile),
              ],
            ),
    ),
  );

  Widget _infoCard() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: ClinicPreferences.tint,
      borderRadius: BorderRadius.circular(17),
    ),
    child: Row(
      children: [
        Icon(Icons.info_outline, color: ClinicPreferences.accent),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'يمكن أن يكون أكثر من طبيب مناوب في الوقت نفسه. الطبيب المحدد أخيراً يُستخدم افتراضياً في السجلات الجديدة.',
            style: TextStyle(fontSize: 12, color: ClinicPreferences.foreground),
          ),
        ),
      ],
    ),
  );

  Widget _staffTile(ClinicStaffData item) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: item.isActive ? mint : cream,
        child: Icon(
          item.isActive
              ? Icons.medical_services_outlined
              : Icons.person_off_outlined,
          color: item.isActive ? teal : Colors.black38,
        ),
      ),
      title: Text(
        item.name,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        '${item.specialty?.isNotEmpty == true ? '${item.specialty} · ' : ''}${item.isActive ? 'نشط' : 'مؤرشف'}${item.isOnDuty ? ' · المناوب حالياً' : ''}',
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (action) =>
            action == 'edit' ? _edit(item) : _toggleActive(item),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'edit', child: Text('تعديل')),
          PopupMenuItem(
            value: 'toggle',
            child: Text(item.isActive ? 'أرشفة' : 'إعادة تفعيل'),
          ),
        ],
      ),
      onTap: item.isActive ? () => _setOnDuty(item) : null,
    ),
  );

  Future<void> _edit([ClinicStaffData? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final specialty = TextEditingController(text: existing?.specialty ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: ClinicPreferences.direction,
        child: AlertDialog(
          title: Text(existing == null ? 'إضافة طبيب' : 'تعديل بيانات الطبيب'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  textInputAction: TextInputAction.next,
                  decoration: _decoration('اسم الطبيب *', Icons.person_outline),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: specialty,
                  decoration: _decoration(
                    'التخصص (اختياري)',
                    Icons.medical_information_outlined,
                  ),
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
                if (name.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('أدخل اسم الطبيب.')),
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
    );
    if (saved != true) return;
    final now = DateTime.now();
    if (existing == null) {
      await _db
          .into(_db.clinicStaff)
          .insert(
            ClinicStaffCompanion.insert(
              id: _uuid.v4(),
              name: name.text.trim(),
              specialty: Value(
                specialty.text.trim().isEmpty ? null : specialty.text.trim(),
              ),
              createdAt: now,
            ),
          );
    } else {
      await (_db.update(
        _db.clinicStaff,
      )..where((row) => row.id.equals(existing.id))).write(
        ClinicStaffCompanion(
          name: Value(name.text.trim()),
          specialty: Value(
            specialty.text.trim().isEmpty ? null : specialty.text.trim(),
          ),
        ),
      );
    }
    await _load();
    widget.onChanged();
  }

  Future<void> _setOnDuty(ClinicStaffData selected) async {
    await (_db.update(_db.clinicStaff)
          ..where((row) => row.id.equals(selected.id)))
        .write(ClinicStaffCompanion(isOnDuty: Value(!selected.isOnDuty)));
    await _load();
    widget.onChanged();
  }

  Future<void> _toggleActive(ClinicStaffData item) async {
    if (item.isActive &&
        _staff.where((person) => person.isActive).length == 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يجب إبقاء طبيب نشط واحد على الأقل.')),
      );
      return;
    }
    await (_db.update(
      _db.clinicStaff,
    )..where((row) => row.id.equals(item.id))).write(
      ClinicStaffCompanion(
        isActive: Value(!item.isActive),
        isOnDuty: Value(item.isActive ? false : item.isOnDuty),
      ),
    );
    await _load();
    widget.onChanged();
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    filled: true,
    fillColor: const Color(0xFFF3F7F5),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide.none,
    ),
  );
}
