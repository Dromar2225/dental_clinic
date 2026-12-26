import 'package:dental_teeth_selector/dental_teeth_selector.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/storage/clinic_database.dart';
import 'primary_teeth_chart.dart';
import '../../theme/clinic_palette.dart';

class OdontogramPage extends ConsumerStatefulWidget {
  const OdontogramPage({
    required this.patientId,
    required this.patientName,
    this.onStartTreatment,
    super.key,
  });

  final String patientId;
  final String patientName;
  final ValueChanged<List<String>>? onStartTreatment;

  @override
  ConsumerState<OdontogramPage> createState() => _OdontogramPageState();
}

class _OdontogramPageState extends ConsumerState<OdontogramPage> {
  static const _uuid = Uuid();
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);

  List<OdontogramEntry> _entries = [];
  Set<String> _missing = {};
  Set<String> _selectedTeeth = {};
  String _condition = 'سليم';
  Set<String> _surfaces = {};
  bool _markMissing = false;
  bool _primaryDentition = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows =
        await (_db.select(_db.odontogramEntries)
              ..where((row) => row.patientId.equals(widget.patientId))
              ..orderBy([(row) => OrderingTerm.desc(row.recordedAt)]))
            .get();
    if (!mounted) return;
    final latest = <String, OdontogramEntry>{};
    for (final row in rows) {
      latest.putIfAbsent(row.toothNumber, () => row);
    }
    setState(() {
      _entries = rows;
      _missing = latest.entries
          .where((entry) => entry.value.condition == 'مفقود')
          .map((entry) => entry.key)
          .toSet();
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      backgroundColor: ClinicPreferences.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'مخطط الأسنان',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              widget.patientName,
              style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
            ),
          ],
        ),
        actions: [
          if (widget.onStartTreatment != null)
            IconButton(
              tooltip: _selectedTeeth.isEmpty
                  ? 'حدد سناً أو أكثر لبدء المعالجة'
                  : 'بدء معالجة الأسنان المحددة',
              onPressed: _selectedTeeth.isEmpty
                  ? null
                  : () {
                      final teeth = _selectedTeeth.toList()..sort();
                      Navigator.pop(context);
                      widget.onStartTreatment!(teeth);
                    },
              icon: const Icon(Icons.medical_information_outlined),
            ),
          IconButton(
            tooltip: 'حفظ الحالة المحددة',
            onPressed: _selectedTeeth.isEmpty || _markMissing || _saving
                ? null
                : _save,
            icon: const Icon(Icons.save_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: teal))
          : LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: constraints.maxWidth.clamp(0.0, 540.0),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    children: [
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('الأسنان الدائمة'),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('الأسنان اللبنية'),
                          ),
                        ],
                        selected: {_primaryDentition},
                        onSelectionChanged: (value) => setState(() {
                          _primaryDentition = value.first;
                          _selectedTeeth.clear();
                          _surfaces.clear();
                        }),
                      ),
                      const SizedBox(height: 12),
                      _chartCard(),
                      const SizedBox(height: 12),
                      _missingModeCard(),
                      if (_selectedTeeth.isNotEmpty && !_markMissing) ...[
                        const SizedBox(height: 12),
                        _conditionCard(),
                        const SizedBox(height: 10),
                        _surfaceCard(),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(_saving ? 'جارٍ الحفظ' : 'حفظ حالة السن'),
                        ),
                      ],
                      const SizedBox(height: 22),
                      _historySection(),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF5E8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'يعرض التطبيق مخططًا منفصلًا للأسنان الدائمة واللبنية بترقيم FDI. سجّل الحالة كما فحصها الطبيب؛ لا يستنتج التطبيق تشخيصًا تلقائيًا.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF76572F),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    ),
  );

  Widget _chartCard() => Container(
    padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFE6ECE8)),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Icon(
              Icons.touch_app_outlined,
              color: ClinicPreferences.accent,
              size: 20,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                _markMissing
                    ? 'اضغط السن لتسجيله أو إلغاء تسجيله كمفقود'
                    : 'اضغط على السن لعرض خيارات حالته',
                style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            if (_primaryDentition) {
              return PrimaryTeethChart(
                selectedTooth: null,
                selectedTeeth: _selectedTeeth,
                missingTeeth: _missing,
                selectingMissing: _markMissing,
                onToothSelected: (tooth) => _selectTeeth({tooth}),
                onTeethSelected: _selectTeeth,
                onMissingChanged: _applyMissing,
              );
            }
            final chartWidth = constraints.maxWidth;
            final chartHeight = (chartWidth * 1.47).clamp(390.0, 800.0);
            return DentalTeethSelector(
              key: ValueKey('missing-mode-$_markMissing-$_primaryDentition'),
              numberingSystem: TeethNumberingSystem.european,
              showFallenTeeth: true,
              fallenTeeth: _missing.where(_isPermanentFdi).toList(),
              selectingFallenTeeth: _markMissing,
              onFallenChanged: (ids) =>
                  _applyMissing({..._missing.where(_isPrimaryFdi), ...ids}),
              initiallySelected: _markMissing || _selectedTeeth.isEmpty
                  ? const []
                  : _selectedTeeth.where(_isPermanentFdi).toList(),
              selectedColor: const Color(0xFFB8DED2),
              fallenColor: const Color(0xFFE9A8A0),
              toothColor: navy,
              numberColor: ink,
              rightLabel: 'يمين المريض',
              leftLabel: 'يسار المريض',
              labelColor: Colors.black54,
              width: chartWidth,
              height: chartHeight,
              multiSelect: true,
              onSelected: (teeth) {
                if (teeth.isEmpty) {
                  setState(() => _selectedTeeth.clear());
                  return;
                }
                _selectTeeth(teeth.toSet());
              },
            );
          },
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: -6,
          alignment: WrapAlignment.center,
          children: [
            _legend('محدد', const Color(0xFFB8DED2)),
            _legend('مفقود', const Color(0xFFE9A8A0)),
          ],
        ),
      ],
    ),
  );

  void _selectTeeth(Set<String> teeth) {
    if (teeth.isEmpty) {
      setState(() => _selectedTeeth = {});
      return;
    }
    final tooth = teeth.first;
    final current = _entries
        .where((entry) => entry.toothNumber == tooth)
        .firstOrNull;
    setState(() {
      _selectedTeeth = teeth;
      _condition = current?.condition == 'مفقود'
          ? 'سليم'
          : current?.condition ?? 'سليم';
      _surfaces = (current?.surfaces ?? '')
          .split(',')
          .where((value) => value.isNotEmpty)
          .toSet();
    });
  }

  Future<void> _applyMissing(Set<String> updated) async {
    final newlyMissing = updated.difference(_missing);
    final restored = _missing.difference(updated);
    setState(() {
      _missing = updated;
      if (newlyMissing.any(_selectedTeeth.contains)) {
        _selectedTeeth.removeAll(newlyMissing);
        _surfaces.clear();
      }
    });
    await _writeEntries([
      ...newlyMissing.map(
        (tooth) => _OdontogramDraft(tooth, 'مفقود', const {}, ''),
      ),
      ...restored.map(
        (tooth) => _OdontogramDraft(
          tooth,
          'سليم',
          const {},
          'إلغاء تسجيل السن كمفقود',
        ),
      ),
    ]);
  }

  Widget _legend(String label, Color color) => Chip(
    avatar: CircleAvatar(backgroundColor: color, radius: 6),
    label: Text(label, style: const TextStyle(fontSize: 10)),
    visualDensity: VisualDensity.compact,
    backgroundColor: ClinicPreferences.background,
    side: BorderSide.none,
  );

  Widget _missingModeCard() => SwitchListTile.adaptive(
    value: _markMissing,
    onChanged: (value) => setState(() => _markMissing = value),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    tileColor: Colors.white,
    secondary: const Icon(
      Icons.remove_circle_outline,
      color: Color(0xFFB86150),
    ),
    title: const Text(
      'وضع تحديد الأسنان المفقودة',
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    ),
    subtitle: const Text(
      'التغييرات تُحفظ مباشرة في سجل المريض',
      style: TextStyle(fontSize: 10),
    ),
  );

  Widget _conditionCard() => _panel(
    title: _selectedTeeth.length == 1
        ? 'حالة السن ${_selectedTeeth.first}'
        : 'الحالة المشتركة لـ ${_selectedTeeth.length} أسنان',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_selectedTeeth.length > 1) ...[
          Text(
            'سيتم تطبيق الحالة على كل الأسنان المحددة.',
            style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
          ),
          const SizedBox(height: 7),
        ],
        Wrap(
          spacing: 7,
          runSpacing: 0,
          children: const ['سليم', 'مراقبة', 'تسوس', 'مرمم', 'مخطط للمعالجة']
              .map(
                (value) => ChoiceChip(
                  label: Text(value),
                  selected: _condition == value,
                  onSelected: (_) => setState(() => _condition = value),
                  selectedColor: ClinicPreferences.tint,
                ),
              )
              .toList(),
        ),
      ],
    ),
  );

  Widget _surfaceCard() {
    final selectedTeeth = _selectedTeeth.toList()..sort();
    final position = int.tryParse(selectedTeeth.first.substring(1)) ?? 0;
    final options = position >= 4
        ? const [
            ('M', 'أنسي'),
            ('D', 'بعيد'),
            ('B', 'دهليزي'),
            ('L', 'لساني'),
            ('O', 'إطباقي'),
          ]
        : const [
            ('M', 'أنسي'),
            ('D', 'بعيد'),
            ('F', 'شفوي'),
            ('L', 'لساني'),
            ('I', 'قاطع'),
          ];
    final commonSurfaces = selectedTeeth
        .map((tooth) {
          final toothPosition = int.tryParse(tooth.substring(1)) ?? 0;
          return toothPosition >= 4
              ? {'M', 'D', 'B', 'L', 'O'}
              : {'M', 'D', 'F', 'L', 'I'};
        })
        .reduce((a, b) => a.intersection(b));
    return _panel(
      title: _selectedTeeth.length > 1
          ? 'الأسطح المشتركة للأسنان المحددة (اختياري)'
          : 'الأسطح المصابة أو المعالجة (اختياري)',
      child: Wrap(
        spacing: 6,
        runSpacing: -5,
        children: options
            .where((item) => commonSurfaces.contains(item.$1))
            .map(
              (item) => FilterChip(
                label: Text('${item.$1} · ${item.$2}'),
                selected: _surfaces.contains(item.$1),
                selectedColor: ClinicPreferences.tint,
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _surfaces.add(item.$1);
                  } else {
                    _surfaces.remove(item.$1);
                  }
                }),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _historySection() {
    if (_entries.isEmpty) {
      return _panel(
        title: 'سجل المخطط',
        child: Text(
          'لم تُسجل حالات أسنان لهذا المريض بعد.',
          style: TextStyle(fontSize: 12, color: ClinicPreferences.muted),
        ),
      );
    }
    final latest = <String, OdontogramEntry>{};
    for (final entry in _entries) {
      latest.putIfAbsent(entry.toothNumber, () => entry);
    }
    return _panel(
      title: 'آخر حالات الأسنان',
      child: Column(
        children: latest.values
            .take(10)
            .map(
              (entry) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: _conditionColor(
                    entry.condition,
                  ).withValues(alpha: .15),
                  child: Text(
                    entry.toothNumber,
                    style: TextStyle(
                      fontSize: 10,
                      color: ClinicPreferences.foreground,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  entry.condition,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    if (entry.surfaces?.isNotEmpty ?? false)
                      'السطوح: ${entry.surfaces}',
                    _date(entry.recordedAt),
                    if (entry.note?.isNotEmpty ?? false) entry.note!,
                  ].join(' • '),
                  style: const TextStyle(fontSize: 10),
                ),
                trailing: Icon(
                  Icons.circle,
                  size: 11,
                  color: _conditionColor(entry.condition),
                ),
                onTap: () => setState(() {
                  _selectedTeeth = {entry.toothNumber};
                  _primaryDentition = _isPrimaryFdi(entry.toothNumber);
                  _condition = entry.condition == 'مفقود'
                      ? 'سليم'
                      : entry.condition;
                  _surfaces = (entry.surfaces ?? '')
                      .split(',')
                      .where((s) => s.isNotEmpty)
                      .toSet();
                }),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _panel({required String title, required Widget child}) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFE6ECE8)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: ClinicPreferences.foreground,
          ),
        ),
        const SizedBox(height: 9),
        child,
      ],
    ),
  );

  Future<void> _save() async {
    if (_selectedTeeth.isEmpty) return;
    setState(() => _saving = true);
    await _writeEntries(
      _selectedTeeth
          .map((tooth) => _OdontogramDraft(tooth, _condition, _surfaces, ''))
          .toList(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم حفظ حالة ${_selectedTeeth.length} سن في سجل المريض'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _writeEntries(List<_OdontogramDraft> drafts) async {
    if (drafts.isEmpty) return;
    final now = DateTime.now();
    await _db.batch((batch) {
      batch.insertAll(
        _db.odontogramEntries,
        drafts
            .map(
              (draft) => OdontogramEntriesCompanion.insert(
                id: _uuid.v4(),
                patientId: widget.patientId,
                toothNumber: draft.tooth,
                condition: draft.condition,
                surfaces: Value(
                  draft.surfaces.isEmpty
                      ? null
                      : (draft.surfaces.toList()..sort()).join(','),
                ),
                note: Value(draft.note.isEmpty ? null : draft.note),
                recordedBy: 'طبيب العيادة',
                recordedAt: now,
              ),
            )
            .toList(),
      );
    });
    await _load();
  }

  Color _conditionColor(String condition) => switch (condition) {
    'تسوس' => const Color(0xFFB84B43),
    'مراقبة' => const Color(0xFFC58A32),
    'مرمم' => const Color(0xFF458B79),
    'مفقود' => const Color(0xFFB86150),
    'مخطط للمعالجة' => const Color(0xFF6977A8),
    _ => teal,
  };

  bool _isPrimaryFdi(String tooth) {
    if (tooth.length != 2) return false;
    final quadrant = int.tryParse(tooth.substring(0, 1));
    return quadrant != null && quadrant >= 5 && quadrant <= 8;
  }

  bool _isPermanentFdi(String tooth) {
    if (tooth.length != 2) return false;
    final quadrant = int.tryParse(tooth.substring(0, 1));
    return quadrant != null && quadrant >= 1 && quadrant <= 4;
  }

  String _date(DateTime date) =>
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
}

class _OdontogramDraft {
  const _OdontogramDraft(this.tooth, this.condition, this.surfaces, this.note);

  final String tooth;
  final String condition;
  final Set<String> surfaces;
  final String note;
}
