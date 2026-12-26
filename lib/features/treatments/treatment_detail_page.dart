import 'package:dental_clinic/theme/clinic_ui.dart';

import '../../models/clinic_models.dart';
import '../../theme/clinic_palette.dart';

class TreatmentDetailPage extends StatefulWidget {
  const TreatmentDetailPage({
    required this.treatment,
    required this.clinicName,
    required this.onPayment,
    required this.onFollowUp,
    this.nextFollowUp,
    super.key,
  });

  final TreatmentRecord treatment;
  final String clinicName;
  final Future<void> Function() onPayment;
  final Future<DateTime?> Function() onFollowUp;
  final DateTime? nextFollowUp;

  @override
  State<TreatmentDetailPage> createState() => _TreatmentDetailPageState();
}

class _TreatmentDetailPageState extends State<TreatmentDetailPage> {
  bool _working = false;
  late DateTime? _nextFollowUp = widget.nextFollowUp;
  TreatmentRecord get item => widget.treatment;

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
              'ملف المعالجة',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              widget.clinicName,
              style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
        children: [
          _patientCard(),
          const SizedBox(height: 12),
          _section('تفاصيل المعالجة', Icons.medical_information_outlined, [
            _line('الإجراء', item.procedure),
            _line('الطبيب المعالج', item.doctor),
            _line(
              'تاريخ الزيارة',
              item.visitedAt == null ? 'غير محدد' : _date(item.visitedAt!),
            ),
            _line(
              'الدواء أو الملاحظات',
              item.dose.isEmpty || item.dose == 'لا يوجد دواء'
                  ? 'لا توجد'
                  : item.dose,
            ),
          ]),
          const SizedBox(height: 12),
          _section('حساب الزيارة', Icons.account_balance_wallet_outlined, [
            _line('الإجمالي', _money(item.total)),
            _line('الخصم', _money(item.discount)),
            _line('صافي الفاتورة', _money(item.total - item.discount)),
            _line('المسدّد', _money(item.paid)),
            const Divider(height: 18),
            _line('الرصيد المتبقي', _money(item.balance), emphasized: true),
            _line('طريقة التسديد', item.paymentMethod),
          ]),
          const SizedBox(height: 12),
          _section('موعد المتابعة', Icons.event_repeat_outlined, [
            _line(
              'الموعد القادم',
              _nextFollowUp == null
                  ? 'لا يوجد موعد قادم'
                  : _date(_nextFollowUp!),
            ),
            const SizedBox(height: 5),
            Text(
              'يُحفظ الموعد في جدول العيادة ويرتبط بالمريض والطبيب المعالج.',
              style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
            ),
          ]),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _working ? null : _runFollowUp,
                icon: const Icon(Icons.event_available_outlined),
                label: const Text('موعد متابعة'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: teal,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: FilledButton.icon(
                onPressed: _working || item.balance <= 0 ? null : _runPayment,
                icon: _working
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.payments_outlined),
                label: const Text('إضافة دفعة'),
                style: FilledButton.styleFrom(
                  backgroundColor: navy,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _patientCard() => Container(
    padding: const EdgeInsets.all(17),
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
        CircleAvatar(
          radius: 24,
          backgroundColor: ClinicPreferences.tint,
          child: Icon(
            Icons.person_outline,
            color: ClinicPreferences.foreground,
            size: 26,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.patient,
                style: TextStyle(
                  color: ClinicPreferences.foreground,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              Text(
                item.tooth.isEmpty
                    ? item.procedure
                    : '${item.procedure} · سن ${item.tooth}',
                style: TextStyle(color: ClinicPreferences.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _section(String title, IconData icon, List<Widget> children) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ClinicPreferences.surface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0xFFE6ECE8)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: ClinicPreferences.accent, size: 19),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    color: ClinicPreferences.foreground,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _line(String label, String value, {bool emphasized = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: emphasized ? navy : Colors.black54,
                  fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.left,
                style: TextStyle(
                  fontSize: 12,
                  color: emphasized ? teal : ink,
                  fontWeight: emphasized ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );

  Future<void> _runPayment() async {
    setState(() => _working = true);
    await widget.onPayment();
    if (mounted) setState(() => _working = false);
  }

  Future<void> _runFollowUp() async {
    setState(() => _working = true);
    final date = await widget.onFollowUp();
    if (mounted) {
      setState(() {
        _working = false;
        if (date != null) _nextFollowUp = date;
      });
    }
  }

  String _money(int value) =>
      '${value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} د.ع';
  String _date(DateTime date) =>
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
}
