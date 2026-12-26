import 'package:dental_clinic/core/storage/clinic_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> addPatient(ClinicDatabase db, String id) => db
      .into(db.patients)
      .insert(
        PatientsCompanion.insert(
          id: id,
          fullName: id,
          normalizedName: id,
          phone: '12345678',
          createdAt: DateTime(2026),
        ),
      )
      .then((_) {});

  test('restore replaces records from a validated source', () async {
    final live = ClinicDatabase(NativeDatabase.memory());
    final source = ClinicDatabase(NativeDatabase.memory());
    addTearDown(live.close);
    addTearDown(source.close);
    await addPatient(live, 'old');
    await addPatient(source, 'restored');
    await live.replaceRecordsFrom(source);
    expect((await live.select(live.patients).get()).map((p) => p.id), [
      'restored',
    ]);
  });

  test('failed restore rolls back existing records', () async {
    final live = ClinicDatabase(NativeDatabase.memory());
    final source = ClinicDatabase(NativeDatabase.memory());
    addTearDown(live.close);
    addTearDown(source.close);
    await addPatient(live, 'keep');
    await addPatient(source, 'other');
    await source.customStatement('DROP TABLE appointments');
    await expectLater(live.replaceRecordsFrom(source), throwsA(anything));
    expect((await live.select(live.patients).get()).map((p) => p.id), ['keep']);
  });
}
