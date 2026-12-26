import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';

import '../../core/storage/clinic_database.dart';
import '../../theme/clinic_palette.dart';
import '../../theme/ghosn_logo.dart';
import '../appointments/booking_limits_editor.dart';

class ClinicProfilePage extends ConsumerStatefulWidget {
  const ClinicProfilePage({required this.onChanged, super.key});

  final VoidCallback onChanged;

  @override
  ConsumerState<ClinicProfilePage> createState() => _ClinicProfilePageState();
}

class _ClinicProfilePageState extends ConsumerState<ClinicProfilePage> {
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final profile = await (_db.select(
      _db.clinicProfiles,
    )..where((row) => row.id.equals('main'))).getSingleOrNull();
    if (!mounted) return;
    _name.text = profile?.clinicName ?? 'عيادة غصن';
    _phone.text = profile?.phone ?? '';
    _address.text = profile?.address ?? '';
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: _loading
        ? const Center(child: CircularProgressIndicator(color: teal))
        : ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: ClinicPreferences.headerColors,
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const GhosnLogo(size: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'معاينة اسم العيادة',
                            style: TextStyle(
                              color: ClinicPreferences.muted,
                              fontSize: 11,
                            ),
                          ),
                          Text(
                            _name.text.isEmpty ? 'اسم العيادة' : _name.text,
                            style: TextStyle(
                              color: ClinicPreferences.foreground,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _field(
                _name,
                'اسم العيادة *',
                Icons.business_outlined,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              _field(
                _phone,
                'رقم هاتف العيادة',
                Icons.phone_outlined,
                keyboard: TextInputType.phone,
              ),
              const SizedBox(height: 10),
              _field(
                _address,
                'العنوان (اختياري)',
                Icons.location_on_outlined,
                maxLines: 2,
              ),
              const SizedBox(height: 18),
              const BookingLimitsEditor(),
              const SizedBox(height: 18),
              Text('المظهر', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ValueListenableBuilder<ThemeMode>(
                valueListenable: ClinicPreferences.appearance,
                builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('فاتح'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('داكن'),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (values) async {
                    try {
                      await ClinicPreferences.setAppearance(values.first);
                    } catch (_) {
                      if (context.mounted)
                        _message('تعذر حفظ الاختيار. أعد المحاولة.');
                    }
                  },
                ),
              ),
              const SizedBox(height: 16),
              Text('اللغة', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ValueListenableBuilder<Locale>(
                valueListenable: ClinicPreferences.language,
                builder: (context, locale, _) => SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'ar', label: Text('العربية')),
                    ButtonSegment(value: 'en', label: Text('الإنجليزية')),
                  ],
                  selected: {locale.languageCode},
                  onSelectionChanged: (values) async {
                    try {
                      await ClinicPreferences.setLanguage(Locale(values.first));
                    } catch (_) {
                      if (context.mounted)
                        _message('تعذر حفظ الاختيار. أعد المحاولة.');
                    }
                  },
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'لون التطبيق',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.foreground,
                ),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<Color>(
                valueListenable: ClinicThemeSettings.seed,
                builder: (context, selected, _) => Wrap(
                  spacing: 10,
                  children: [
                    for (final color in ClinicThemeSettings.choices)
                      InkWell(
                        onTap: () => ClinicThemeSettings.set(color),
                        borderRadius: BorderRadius.circular(24),
                        child: CircleAvatar(
                          backgroundColor: color,
                          child: selected.toARGB32() == color.toARGB32()
                              ? const Icon(Icons.check, color: Colors.white)
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'يُحفظ الاختيار على هذا الجهاز.',
                style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
              ),
              const SizedBox(height: 16),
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
                label: Text(_saving ? 'جارٍ الحفظ' : 'حفظ بيانات العيادة'),
                style: FilledButton.styleFrom(
                  backgroundColor: navy,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
  );

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      _message('أدخل اسم العيادة أولاً.');
      return;
    }
    setState(() => _saving = true);
    final old = await (_db.select(
      _db.clinicProfiles,
    )..where((row) => row.id.equals('main'))).getSingleOrNull();
    final values = ClinicProfilesCompanion(
      clinicName: Value(_name.text.trim()),
      phone: Value(_phone.text.trim().isEmpty ? null : _phone.text.trim()),
      address: Value(
        _address.text.trim().isEmpty ? null : _address.text.trim(),
      ),
      updatedAt: Value(DateTime.now()),
    );
    if (old == null) {
      await _db
          .into(_db.clinicProfiles)
          .insert(
            ClinicProfilesCompanion.insert(
              id: 'main',
              clinicName: _name.text.trim(),
              phone: Value(
                _phone.text.trim().isEmpty ? null : _phone.text.trim(),
              ),
              address: Value(
                _address.text.trim().isEmpty ? null : _address.text.trim(),
              ),
              updatedAt: DateTime.now(),
            ),
          );
    } else {
      await (_db.update(
        _db.clinicProfiles,
      )..where((row) => row.id.equals('main'))).write(values);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onChanged();
    _message('تم حفظ بيانات العيادة.');
  }

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) => TextField(
    controller: controller,
    keyboardType: keyboard,
    maxLines: maxLines,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: ClinicPreferences.accent),
      filled: true,
      fillColor: ClinicPreferences.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
  );

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
  );
}
