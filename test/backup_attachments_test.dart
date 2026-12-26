import 'dart:io';
import 'dart:typed_data';

import 'package:dental_clinic/core/storage/clinic_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'bundled attachment files are restored and record paths remapped',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'clinic-restore-test',
      );
      addTearDown(() => folder.delete(recursive: true));
      final source = ClinicDatabase(NativeDatabase.memory());
      final live = ClinicDatabase(NativeDatabase.memory());
      addTearDown(source.close);
      addTearDown(live.close);
      await source.customStatement(
        'CREATE TABLE clinic_backup_files (original_path TEXT PRIMARY KEY, contents BLOB NOT NULL)',
      );
      const original = '/old/series/slice-001.dcm';
      await source.customStatement(
        'INSERT INTO clinic_backup_files VALUES (?, ?)',
        [
          original,
          Uint8List.fromList([1, 2, 3]),
        ],
      );
      final now = DateTime(2026);
      await source
          .into(source.patients)
          .insert(
            PatientsCompanion.insert(
              id: 'p',
              fullName: 'Patient',
              normalizedName: 'patient',
              phone: '',
              createdAt: now,
            ),
          );
      await source
          .into(source.patientAttachments)
          .insert(
            PatientAttachmentsCompanion.insert(
              id: 'a',
              patientId: 'p',
              filePath: original,
              fileName: 'slice-001.dcm',
              createdAt: now,
            ),
          );
      final paths = await source.restoreAttachmentFiles(destination: folder);
      await live.replaceRecordsFrom(source, pathOverrides: paths);
      final attachment = await live.select(live.patientAttachments).getSingle();
      expect(attachment.filePath, isNot(original));
      expect(await File(attachment.filePath).readAsBytes(), [1, 2, 3]);
    },
  );
}
