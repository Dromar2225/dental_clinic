import 'package:dental_clinic/features/cases/specialty_cases_page.dart';
import 'package:dental_clinic/models/clinic_models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('orthodontics saves default arch and selected price', (
    tester,
  ) async {
    SpecialtyCase? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: SpecialtyCasesPage(
          cases: [],
          patients: const ['مريض تجريبي'],
          clinician: 'طبيب',
          loadSpecialtyOptions: () async => const [
            SpecialtyPriceOption(
              id: 'ortho',
              name: 'تقويم اعتيادي',
              category: 'تقويم اعتيادي',
              price: 500000,
            ),
          ],
          onCreated: (record) async {
            saved = record;
          },
        ),
      ),
    );
    await tester.tap(find.text('حالة جديدة'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(DropdownButtonFormField<String>),
    );
    await tester.ensureVisible(fields.at(4));
    await tester.tap(fields.at(4));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('500000').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حفظ الحالة'));
    await tester.tap(find.text('حفظ الحالة'));
    await tester.pumpAndSettle();
    expect(saved!.site, 'علوي');
    expect(saved!.total, 500000);
  });

  testWidgets('prosthetics separates patient and laboratory prices', (
    tester,
  ) async {
    SpecialtyCase? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: SpecialtyCasesPage(
          cases: [],
          patients: const ['مريض تجريبي'],
          clinician: 'طبيب',
          onChooseTeeth: (_) async => ['16', '26'],
          loadLabOptions: () async => const [
            LabServiceOption(
              labId: 'lab',
              labName: 'مختبر',
              serviceId: 'service',
              serviceName: 'تركيبة',
              price: 40000,
            ),
          ],
          onCreated: (record) async {
            saved = record;
          },
        ),
      ),
    );
    await tester.tap(find.text('حالة جديدة'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(DropdownButtonFormField<String>),
    );
    await tester.tap(fields.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تركيبات الأسنان').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('اختيار الأسنان من المخطط'));
    await tester.tap(find.text('اختيار الأسنان من المخطط'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.at(2));
    await tester.tap(fields.at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('مختبر · تركيبة').last);
    await tester.pumpAndSettle();
    final amountField = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.labelText == 'سعر المريض للسن الواحد بالدينار',
    );
    await tester.ensureVisible(amountField);
    await tester.enterText(amountField, '120000');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حفظ الحالة'));
    await tester.tap(find.text('حفظ الحالة'));
    await tester.pumpAndSettle();
    expect(saved!.total, 240000);
    expect(saved!.details['تكلفة المختبر'], '80000');
  });
  testWidgets('implant saves without a laboratory selection', (tester) async {
    SpecialtyCase? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: SpecialtyCasesPage(
          cases: [],
          patients: const ['مريض تجريبي'],
          clinician: 'طبيب',
          onChooseTeeth: (_) async => ['16', '26'],
          loadSpecialtyOptions: () async => const [
            SpecialtyPriceOption(
              id: 'implant',
              name: 'زرعة 4 × 10',
              category: 'زرعات',
              price: 100000,
            ),
          ],
          onCreated: (record) async {
            saved = record;
          },
        ),
      ),
    );
    await tester.tap(find.text('حالة جديدة'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(DropdownButtonFormField<String>),
    );
    await tester.tap(fields.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('زراعة الأسنان').last);
    await tester.pumpAndSettle();
    final teeth = find.text('اختيار الأسنان من المخطط');
    await tester.ensureVisible(teeth);
    await tester.tap(teeth);
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.at(2));
    await tester.tap(fields.at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('زرعة 4 × 10').last);
    await tester.pumpAndSettle();
    final save = find.text('حفظ الحالة');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved, isNotNull);
    expect(saved!.total, 200000);
    expect(saved!.details['الأسنان'], '16, 26');
    expect(saved!.details.containsKey('تكلفة المختبر'), isFalse);
    expect(tester.takeException(), isNull);
  });
}
