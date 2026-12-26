import 'package:dental_clinic/core/storage/clinic_database.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'upgrading a v8 patient preserves existing data and adds clinical fields',
    () async {
      final db = ClinicDatabase(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute('''CREATE TABLE patients (
        id TEXT PRIMARY KEY, branch_id TEXT NOT NULL DEFAULT 'main',
        full_name TEXT NOT NULL, normalized_name TEXT NOT NULL, phone TEXT NOT NULL,
        date_of_birth TEXT, sex TEXT, address TEXT, emergency_contact TEXT,
        registration_source TEXT, administrative_notes TEXT, created_at INTEGER NOT NULL
      )''');
            raw.execute(
              "INSERT INTO patients (id, full_name, normalized_name, phone, created_at) VALUES ('p1', 'Test', 'test', '123', 1)",
            );
            raw.execute('PRAGMA user_version = 8');
          },
        ),
      );
      addTearDown(db.close);
      final original = await db.select(db.patients).getSingle();
      expect(original.fullName, 'Test');
      expect(original.allergies, isNull);
      await (db.update(db.patients)..where((p) => p.id.equals('p1'))).write(
        const PatientsCompanion(
          allergies: Value('Recorded allergy'),
          medicalConditions: Value('Recorded history'),
        ),
      );
      final updated = await db.select(db.patients).getSingle();
      expect(updated.phone, '123');
      expect(updated.allergies, 'Recorded allergy');
    },
  );
}
