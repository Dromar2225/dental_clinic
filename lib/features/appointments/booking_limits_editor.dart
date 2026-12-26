import 'package:dental_clinic/theme/clinic_ui.dart';

import 'booking_policy.dart';
import 'booking_settings.dart';

class BookingLimitsEditor extends StatefulWidget {
  const BookingLimitsEditor({super.key});

  @override
  State<BookingLimitsEditor> createState() => _BookingLimitsEditorState();
}

class _BookingLimitsEditorState extends State<BookingLimitsEditor> {
  late final daily = TextEditingController(
    text: '${BookingSettings.limits.value.daily}',
  );
  late final upcoming = TextEditingController(
    text: '${BookingSettings.limits.value.upcoming}',
  );
  bool saving = false;
  String? error;

  @override
  void dispose() {
    daily.dispose();
    upcoming.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final d = int.tryParse(daily.text.trim());
    final u = int.tryParse(upcoming.text.trim());
    if (d == null || u == null || d < 0 || u < 0 || d > 9999 || u > 9999) {
      setState(() => error = 'أدخل أعداداً صحيحة بين 0 و9999.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await BookingSettings.save(BookingLimits(daily: d, upcoming: u));
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم حفظ حدود الحجوزات.')));
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر حفظ الإعدادات. أعد المحاولة.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('حدود الحجوزات', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(
        'الصفر يعني عدم وجود حد. تشمل الحجوزات القادمة المواعيد النشطة فقط.',
        style: TextStyle(color: ClinicPreferences.muted, fontSize: 13),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: daily,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'الحد الأقصى للحجوزات يومياً',
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: upcoming,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'الحد الأقصى لإجمالي الحجوزات القادمة',
        ),
      ),
      if (error != null)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!)),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: saving ? null : save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('حفظ حدود الحجوزات'),
      ),
    ],
  );
}
