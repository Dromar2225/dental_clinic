import 'package:dental_clinic/core/storage/clinic_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'payments are limited by the whole invoice after multiple procedures',
    () async {
      final db = ClinicDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final now = DateTime(2026);
      await db
          .into(db.patients)
          .insert(
            PatientsCompanion.insert(
              id: 'p',
              fullName: 'Patient',
              normalizedName: 'patient',
              phone: '',
              createdAt: now,
            ),
          );
      await db
          .into(db.invoices)
          .insert(
            InvoicesCompanion.insert(
              id: 'i',
              patientId: 'p',
              grossAmount: 120000,
              netAmount: 120000,
              createdAt: now,
            ),
          );
      await db
          .into(db.payments)
          .insert(
            PaymentsCompanion.insert(
              id: 'pay',
              invoiceId: 'i',
              amount: 80000,
              method: 'نقدي',
              paidAt: now,
              createdAt: now,
            ),
          );
      expect(await db.invoiceBalance('i'), 40000);
      await expectLater(
        db.transaction(() => db.requireInvoiceBalance('i', 50000)),
        throwsStateError,
      );
      await db.transaction(() => db.requireInvoiceBalance('i', 40000));
      expect(await db.invoiceBalance('i'), 40000);
    },
  );
}
