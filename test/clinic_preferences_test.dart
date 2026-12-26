import 'package:dental_clinic/theme/clinic_preferences.dart';
import 'package:dental_clinic/theme/clinic_translations.dart';
import 'package:dental_clinic/theme/clinic_ui.dart' as ui;
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    ClinicPreferences.language.value = const ui.Locale('ar');
    ClinicPreferences.appearance.value = ui.ThemeMode.light;
  });

  test('language changes direction and preserves unknown record values', () {
    ClinicPreferences.language.value = const ui.Locale('en');
    expect(ClinicPreferences.direction, ui.TextDirection.ltr);
    expect(clinicTranslate('الحالات التخصصية'), 'Specialty cases');
    expect(clinicTranslate('Patient 123'), 'Patient 123');
    ClinicPreferences.language.value = const ui.Locale('ar');
    expect(ClinicPreferences.direction, ui.TextDirection.rtl);
  });

  test('dark appearance changes dashboard surfaces', () {
    final light = ClinicPreferences.surface;
    ClinicPreferences.appearance.value = ui.ThemeMode.dark;
    expect(ClinicPreferences.surface, isNot(light));
    expect(ClinicPreferences.background, isNot(ClinicPreferences.surface));
  });

  testWidgets('interface text and input labels translate', (tester) async {
    ClinicPreferences.language.value = const ui.Locale('en');
    await tester.pumpWidget(
      ui.MaterialApp(
        home: ui.Scaffold(
          body: ui.Column(
            children: [
              const ui.Text('الرئيسية'),
              const ui.TextField(
                decoration: ui.InputDecoration(labelText: 'اسم المريض'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Patient name'), findsOneWidget);
  });
}
