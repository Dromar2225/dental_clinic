import 'package:dental_clinic/theme/clinic_ui.dart';

import 'booking_policy.dart';

Future<DateTime?> showAppointmentCalendar(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  required Map<DateTime, int> counts,
  required int dailyLimit,
}) => showDialog<DateTime>(
  context: context,
  builder: (_) => _AppointmentCalendar(
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    counts: counts,
    dailyLimit: dailyLimit,
  ),
);

class _AppointmentCalendar extends StatefulWidget {
  const _AppointmentCalendar({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.counts,
    required this.dailyLimit,
  });
  final DateTime initialDate, firstDate, lastDate;
  final Map<DateTime, int> counts;
  final int dailyLimit;

  @override
  State<_AppointmentCalendar> createState() => _AppointmentCalendarState();
}

class _AppointmentCalendarState extends State<_AppointmentCalendar> {
  late DateTime selected;
  late DateTime month;

  @override
  void initState() {
    super.initState();
    final initial = bookingDay(widget.initialDate);
    selected = initial.isBefore(bookingDay(widget.firstDate))
        ? bookingDay(widget.firstDate)
        : initial.isAfter(bookingDay(widget.lastDate))
        ? bookingDay(widget.lastDate)
        : initial;
    month = DateTime(selected.year, selected.month);
  }

  void moveMonth(int offset) {
    final next = DateTime(month.year, month.month + offset);
    setState(() => month = next);
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final firstWeekday = local.firstDayOfWeekIndex;
    final offset = (month.weekday % 7 - firstWeekday + 7) % 7;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final weeks = ((offset + days + 6) ~/ 7);
    final previous = DateTime(month.year, month.month - 1);
    final next = DateTime(month.year, month.month + 1);
    final firstMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    final lastMonth = DateTime(widget.lastDate.year, widget.lastDate.month);
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('تقويم الحجوزات'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'الشهر السابق',
                    onPressed: previous.isBefore(firstMonth)
                        ? null
                        : () => moveMonth(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      local.formatMonthYear(month),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'الشهر التالي',
                    onPressed: next.isAfter(lastMonth)
                        ? null
                        : () => moveMonth(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Text(
                        local.narrowWeekdays[(firstWeekday + i) % 7],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (var week = 0; week < weeks; week++)
                Row(
                  children: [
                    for (var column = 0; column < 7; column++)
                      Expanded(
                        child: _day(
                          week * 7 + column - offset + 1,
                          days,
                          scheme,
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 10),
              Text(
                widget.dailyLimit == 0
                    ? 'الرقم الصغير يوضح عدد الحجوزات في اليوم.'
                    : 'الرقم الصغير يوضح عدد الحجوزات. الحد اليومي: ${widget.dailyLimit}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed:
              selected.year == month.year && selected.month == month.month
              ? () => Navigator.pop(context, selected)
              : null,
          child: const Text('اختيار التاريخ'),
        ),
      ],
    );
  }

  Widget _day(int day, int days, ColorScheme scheme) {
    if (day < 1 || day > days) return const SizedBox(height: 51);
    final date = DateTime(month.year, month.month, day);
    final count = widget.counts[date] ?? 0;
    final isSelected = date == selected;
    final enabled =
        !date.isBefore(bookingDay(widget.firstDate)) &&
        !date.isAfter(bookingDay(widget.lastDate));
    final full = widget.dailyLimit > 0 && count >= widget.dailyLimit;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        label: '${day} · ${count} حجز',
        selected: isSelected,
        child: InkWell(
          onTap: enabled ? () => setState(() => selected = date) : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 47,
            decoration: BoxDecoration(
              color: isSelected ? scheme.primaryContainer : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: date == bookingDay(DateTime.now())
                    ? scheme.primary
                    : Colors.transparent,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: enabled
                        ? (isSelected
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface)
                        : scheme.outline,
                  ),
                ),
                if (count > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: full
                          ? scheme.errorContainer
                          : scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.2,
                        color: full
                            ? scheme.onErrorContainer
                            : scheme.onSecondaryContainer,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
