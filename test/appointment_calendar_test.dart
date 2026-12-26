import 'package:dental_clinic/features/appointments/appointment_calendar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('calendar displays booking counts and selects a day', (
    tester,
  ) async {
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showAppointmentCalendar(
                  context,
                  initialDate: DateTime(2026, 12, 1),
                  firstDate: DateTime(2026, 1, 1),
                  lastDate: DateTime(2027, 12, 31),
                  counts: {DateTime(2026, 12, 8): 3},
                  dailyLimit: 3,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsWidgets);
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختيار التاريخ'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2026, 12, 8));
  });
}
