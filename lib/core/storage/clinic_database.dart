import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;

part 'clinic_database.g.dart';

/// Device-local encrypted source of truth. Sync is deliberately not enabled
/// until the clinic approves its server, hosting region, and data policy.
class Patients extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get fullName => text()();
  TextColumn get normalizedName => text()();
  TextColumn get phone => text()();
  TextColumn get dateOfBirth => text().nullable()();
  TextColumn get sex => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get emergencyContact => text().nullable()();
  TextColumn get registrationSource => text().nullable()();
  TextColumn get administrativeNotes => text().nullable()();
  TextColumn get medicalConditions => text().nullable()();
  TextColumn get allergies => text().nullable()();
  TextColumn get currentMedications => text().nullable()();
  TextColumn get previousSurgeries => text().nullable()();
  TextColumn get clinicalNotes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Appointments extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get clinician => text()();
  TextColumn get chair => text().nullable()();
  TextColumn get category => text().nullable()();
  TextColumn get reason => text()();
  DateTimeColumn get startsAt => dateTime()();
  DateTimeColumn get endsAt => dateTime()();
  TextColumn get status => text().withDefault(const Constant('scheduled'))();
  TextColumn get originalAppointmentId => text().nullable()();
  TextColumn get overrideReason => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Visits extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get appointmentId =>
      text().nullable().references(Appointments, #id)();
  TextColumn get clinician => text()();
  TextColumn get assistant => text().nullable()();
  TextColumn get chair => text().nullable()();
  TextColumn get chiefComplaint => text().nullable()();
  TextColumn get diagnosis => text().nullable()();
  TextColumn get medicalUpdate => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('draft'))();
  DateTimeColumn get visitedAt => dateTime()();
  DateTimeColumn get signedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Procedures extends Table {
  TextColumn get id => text()();
  TextColumn get visitId => text().references(Visits, #id)();
  TextColumn get code => text().nullable()();
  TextColumn get name => text()();
  TextColumn get tooth => text().nullable()();
  TextColumn get surfaces => text().nullable()();
  TextColumn get material => text().nullable()();
  IntColumn get grossAmount => integer().withDefault(const Constant(0))();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get clinicianShare => integer().withDefault(const Constant(0))();
  IntColumn get clinicShare => integer().withDefault(const Constant(0))();
  IntColumn get laboratoryShare => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TreatmentCatalogs extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get category => text().withDefault(const Constant('عام'))();
  IntColumn get price => integer()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Invoices extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get visitId => text().nullable().references(Visits, #id)();
  IntColumn get grossAmount => integer()();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get netAmount => integer()();
  TextColumn get status => text().withDefault(const Constant('open'))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Payments extends Table {
  TextColumn get id => text()();
  TextColumn get invoiceId => text().references(Invoices, #id)();
  IntColumn get amount => integer()();
  TextColumn get method => text()();
  TextColumn get reference => text().nullable()();
  TextColumn get kind => text().withDefault(const Constant('payment'))();
  TextColumn get originalPaymentId => text().nullable()();
  DateTimeColumn get paidAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CashTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get kind => text()();
  TextColumn get category => text()();
  TextColumn get description => text()();
  IntColumn get amount => integer()();
  TextColumn get method => text()();
  TextColumn get status => text().withDefault(const Constant('posted'))();
  DateTimeColumn get occurredAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SpecialtyCases extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get kind => text()();
  TextColumn get site => text()();
  TextColumn get clinician => text()();
  TextColumn get phase => text()();
  TextColumn get clinicalData => text().withDefault(const Constant('{}'))();
  TextColumn get invoiceId => text().nullable()();
  IntColumn get totalAmount => integer().withDefault(const Constant(0))();
  IntColumn get discountAmount => integer().withDefault(const Constant(0))();
  DateTimeColumn get openedAt => dateTime()();
  DateTimeColumn get nextVisitAt => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CaseEvents extends Table {
  TextColumn get id => text()();
  TextColumn get caseId => text().references(SpecialtyCases, #id)();
  TextColumn get title => text()();
  TextColumn get details => text()();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get author => text()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class InventoryItems extends Table {
  TextColumn get id => text()();
  TextColumn get branchId => text().withDefault(const Constant('main'))();
  TextColumn get sku => text().nullable()();
  TextColumn get name => text()();
  TextColumn get unit => text()();
  IntColumn get minimumQuantity => integer().withDefault(const Constant(0))();
  IntColumn get currentQuantity => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class InventoryMovements extends Table {
  TextColumn get id => text()();
  TextColumn get itemId => text().references(InventoryItems, #id)();
  TextColumn get batchNumber => text().nullable()();
  TextColumn get kind => text()();
  IntColumn get quantity => integer()();
  IntColumn get unitCost => integer().withDefault(const Constant(0))();
  DateTimeColumn get expiresAt => dateTime().nullable()();
  TextColumn get reference => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ClinicVendors extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()(); // supplier | laboratory
  TextColumn get contactName => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class MaterialPurchases extends Table {
  TextColumn get id => text()();
  TextColumn get vendorId => text().nullable().references(ClinicVendors, #id)();
  TextColumn get invoiceNumber => text().nullable()();
  DateTimeColumn get purchasedAt => dateTime()();
  DateTimeColumn get dueAt => dateTime().nullable()();
  TextColumn get imagePath => text().nullable()();
  TextColumn get ocrText => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class MaterialPurchaseLines extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseId => text().references(MaterialPurchases, #id)();
  TextColumn get itemId => text().nullable().references(InventoryItems, #id)();
  TextColumn get itemName => text()();
  TextColumn get barcode => text().nullable()();
  IntColumn get quantity => integer()();
  TextColumn get unit => text()();
  IntColumn get unitCost => integer()();
  IntColumn get lineTotal => integer()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class MaterialOrders extends Table {
  TextColumn get id => text()();
  TextColumn get vendorId => text().nullable().references(ClinicVendors, #id)();
  TextColumn get status => text().withDefault(const Constant('مسودة'))();
  DateTimeColumn get orderedAt => dateTime()();
  DateTimeColumn get expectedAt => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class MaterialOrderLines extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(MaterialOrders, #id)();
  TextColumn get itemId => text().nullable().references(InventoryItems, #id)();
  TextColumn get itemName => text()();
  TextColumn get barcode => text().nullable()();
  IntColumn get quantity => integer()();
  TextColumn get unit => text()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class LaboratoryServices extends Table {
  TextColumn get id => text()();
  TextColumn get laboratoryId => text().references(ClinicVendors, #id)();
  TextColumn get name => text()();
  IntColumn get price => integer()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CaseLabJobs extends Table {
  TextColumn get id => text()();
  TextColumn get caseId => text().references(SpecialtyCases, #id)();
  TextColumn get laboratoryId => text().references(ClinicVendors, #id)();
  TextColumn get serviceId =>
      text().nullable().references(LaboratoryServices, #id)();
  TextColumn get description => text()();
  IntColumn get cost => integer()();
  TextColumn get status => text().withDefault(const Constant('جديد'))();
  DateTimeColumn get orderedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class VendorPayments extends Table {
  TextColumn get id => text()();
  TextColumn get vendorId => text().references(ClinicVendors, #id)();
  TextColumn get purchaseId =>
      text().nullable().references(MaterialPurchases, #id)();
  TextColumn get labJobId => text().nullable().references(CaseLabJobs, #id)();
  IntColumn get amount => integer()();
  TextColumn get method => text()();
  DateTimeColumn get paidAt => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AuditEntries extends Table {
  TextColumn get id => text()();
  TextColumn get actorId => text()();
  TextColumn get action => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get deviceId => text().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class OdontogramEntries extends Table {
  TextColumn get id => text()();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get visitId => text().nullable().references(Visits, #id)();
  TextColumn get toothNumber => text()();
  TextColumn get condition => text()();
  TextColumn get surfaces => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get recordedBy => text()();
  DateTimeColumn get recordedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ClinicStaff extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get specialty => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isOnDuty => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Medications extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get strength => text().nullable()();
  TextColumn get form => text().nullable()();
  TextColumn get instructions => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Prescriptions extends Table {
  TextColumn get id => text()();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get visitId => text().nullable().references(Visits, #id)();
  TextColumn get clinician => text()();
  TextColumn get medicationName => text()();
  TextColumn get strength => text().nullable()();
  TextColumn get dose => text()();
  TextColumn get frequency => text()();
  TextColumn get duration => text()();
  TextColumn get quantity => text().nullable()();
  TextColumn get instructions => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PatientAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get patientId => text().references(Patients, #id)();
  TextColumn get visitId => text().nullable().references(Visits, #id)();
  TextColumn get filePath => text()();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text().withDefault(const Constant('image/jpeg'))();
  TextColumn get category =>
      text().withDefault(const Constant('صورة سريرية'))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ClinicProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get clinicName => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get defaultClinicianId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Patients,
    Appointments,
    Visits,
    Procedures,
    TreatmentCatalogs,
    Invoices,
    Payments,
    CashTransactions,
    SpecialtyCases,
    CaseEvents,
    InventoryItems,
    InventoryMovements,
    ClinicVendors,
    MaterialPurchases,
    MaterialPurchaseLines,
    MaterialOrders,
    MaterialOrderLines,
    LaboratoryServices,
    CaseLabJobs,
    VendorPayments,
    AuditEntries,
    OdontogramEntries,
    ClinicStaff,
    Medications,
    Prescriptions,
    PatientAttachments,
    ClinicProfiles,
  ],
)
class ClinicDatabase extends _$ClinicDatabase {
  ClinicDatabase(super.e);

  static const _keyName = 'clinic_local_db_key_v1';
  static const _secureStorage = FlutterSecureStorage();

  static const currentSchemaVersion = 9;

  static Future<ClinicDatabase> openEncrypted({File? restoreFile}) async {
    final key = await _loadOrCreateKey();
    final escaped = key.replaceAll("'", "''");
    final restoring = restoreFile != null;
    void setup(CommonDatabase db) {
      db.execute("PRAGMA key = '$escaped';");
      if (db.select('PRAGMA cipher;').isEmpty) {
        throw StateError('Encrypted SQLite provider is unavailable.');
      }
      db.execute('PRAGMA foreign_keys = ON;');
      if (restoring) {
        final version = db.select('PRAGMA user_version').first.values.first;
        final check = db.select('PRAGMA quick_check').first.values.first;
        if (version != currentSchemaVersion || check != 'ok') {
          throw StateError('النسخة غير صالحة أو من إصدار قاعدة مختلف.');
        }
      }
    }

    if (restoreFile != null) {
      return ClinicDatabase(
        NativeDatabase.createInBackground(restoreFile, setup: setup),
      );
    }
    return ClinicDatabase(
      driftDatabase(
        name: 'clinic_local',
        native: DriftNativeOptions(setup: setup),
      ),
    );
  }

  /// Restores records as one transaction after validating a temporary copy.
  /// The current database is backed up first and remains intact on failure.
  Future<void> restoreBackup(File file) async {
    if (!await file.exists() || await file.length() < 1024) {
      throw StateError('ملف النسخة الاحتياطية غير صالح.');
    }
    final source = await openEncrypted(restoreFile: file);
    try {
      await source.customSelect('SELECT name FROM sqlite_master LIMIT 1').get();
      final tables = allTables.map((t) => t.actualTableName).toList();
      for (final table in tables) {
        await source.customSelect('SELECT * FROM "$table" LIMIT 0').get();
      }
      await createEncryptedBackup(includeAttachments: true);
      final paths = await source.restoreAttachmentFiles();
      await replaceRecordsFrom(source, pathOverrides: paths);
    } finally {
      await source.close();
    }
  }

  /// Copies a validated database into this one atomically.
  /// Callers must create a safety backup before using this with live records.
  Future<void> replaceRecordsFrom(
    ClinicDatabase source, {
    Map<String, String> pathOverrides = const {},
  }) async {
    final tables = allTables.map((t) => t.actualTableName).toList();
    await transaction(() async {
      await customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in tables.reversed) {
        await customStatement('DELETE FROM "$table"');
      }
      for (final table in tables) {
        final rows = await source.customSelect('SELECT * FROM "$table"').get();
        for (final row in rows) {
          final columns = row.data.keys.toList();
          final names = columns
              .map((c) => '"${c.replaceAll('"', '""')}"')
              .join(', ');
          final placeholders = List.filled(columns.length, '?').join(', ');
          await customStatement(
            'INSERT INTO "$table" ($names) VALUES ($placeholders)',
            columns.map((c) {
              final value = row.data[c];
              if ((c == 'file_path' || c == 'image_path') && value is String) {
                return pathOverrides[value] ?? value;
              }
              return value;
            }).toList(),
          );
        }
      }
      if ((await customSelect('PRAGMA foreign_key_check').get()).isNotEmpty) {
        throw StateError('توجد سجلات مرتبطة غير صالحة في النسخة.');
      }
    });
  }

  /// Restores bundled attachment copies to a new directory, preserving series grouping.
  Future<Map<String, String>> restoreAttachmentFiles({
    Directory? destination,
  }) async {
    final table = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'clinic_backup_files'",
    ).get();
    if (table.isEmpty) return {};
    final root =
        destination ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}/clinic_restored/${DateTime.now().microsecondsSinceEpoch}',
        );
    await root.create(recursive: true);
    final rows = await customSelect(
      'SELECT original_path FROM clinic_backup_files',
    ).get();
    final groups = <String, int>{};
    final result = <String, String>{};
    for (final row in rows) {
      final original = row.data['original_path'] as String;
      final parts = original.replaceAll('\\', '/').split('/');
      final name = parts.removeLast();
      if (name.isEmpty || name == '.' || name == '..') {
        throw StateError('اسم مرفق غير صالح.');
      }
      final group = groups.putIfAbsent(parts.join('/'), () => groups.length);
      final folder = Directory('${root.path}/$group');
      await folder.create(recursive: true);
      final file = File('${folder.path}/$name');
      final contents = await customSelect(
        'SELECT contents FROM clinic_backup_files WHERE original_path = ?',
        variables: [Variable<String>(original)],
      ).getSingle();
      await file.writeAsBytes(
        contents.data['contents'] as List<int>,
        flush: true,
      );
      result[original] = file.path;
    }
    return result;
  }

  static Future<String> _loadOrCreateKey() async {
    final existing = await _secureStorage.read(key: _keyName);
    if (existing != null && existing.isNotEmpty) return existing;
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final key = base64UrlEncode(bytes);
    await _secureStorage.write(key: _keyName, value: key);
    return key;
  }

  /// Creates an encrypted SQLCipher copy of the live database in app-private storage.
  Future<String> createEncryptedBackup({
    int keepLatest = 7,
    bool includeAttachments = false,
  }) async {
    final rows = await customSelect('PRAGMA database_list').get();
    final mainRows = rows.where((row) => row.data['name'] == 'main').toList();
    final main = mainRows.isEmpty ? null : mainRows.first;
    final sourcePath = main?.data['file']?.toString();
    if (sourcePath == null || sourcePath.isEmpty) {
      throw StateError('تعذر تحديد مسار قاعدة بيانات العيادة.');
    }
    final checkpoint = await customSelect(
      'PRAGMA wal_checkpoint(TRUNCATE)',
    ).get();
    if (checkpoint.isNotEmpty && checkpoint.first.data.values.first != 0) {
      throw StateError('قاعدة البيانات مشغولة؛ أعد المحاولة بعد لحظات.');
    }
    final root = await getApplicationDocumentsDirectory();
    final folder = Directory(
      '${root.path}${Platform.pathSeparator}GhosnBackups',
    );
    await folder.create(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final output = File(
      '${folder.path}${Platform.pathSeparator}ghosn-$stamp.db',
    );
    final key = await _loadOrCreateKey();
    try {
      await File(sourcePath).copy(output.path);
      final escapedPath = output.path.replaceAll("'", "''");
      final escapedKey = key.replaceAll("'", "''");
      await customStatement(
        "ATTACH DATABASE '$escapedPath' AS ghosn_verify KEY '$escapedKey'",
      );
      await customSelect(
        'SELECT name FROM ghosn_verify.sqlite_master LIMIT 1',
      ).get();
      if (includeAttachments) {
        await customStatement(
          'CREATE TABLE ghosn_verify.clinic_backup_files (original_path TEXT PRIMARY KEY, contents BLOB NOT NULL)',
        );
        final paths = <String>{
          for (final row in await select(patientAttachments).get())
            row.filePath,
          for (final row in await select(materialPurchases).get())
            if (row.imagePath != null && row.imagePath!.isNotEmpty)
              row.imagePath!,
        };
        for (final path in paths) {
          final file = File(path);
          if (!await file.exists()) {
            throw StateError('أحد المرفقات غير موجود. لم تكتمل النسخة.');
          }
          await customStatement(
            'INSERT INTO ghosn_verify.clinic_backup_files (original_path, contents) VALUES (?, ?)',
            [path, await file.readAsBytes()],
          );
        }
      }
      await customStatement('DETACH DATABASE ghosn_verify');
    } catch (_) {
      try {
        await customStatement('DETACH DATABASE ghosn_verify');
      } catch (_) {}
      if (await output.exists()) await output.delete();
      rethrow;
    }
    if (!await output.exists() || await output.length() < 1024) {
      if (await output.exists()) await output.delete();
      throw StateError('لم تُنشأ نسخة احتياطية صالحة.');
    }
    final backups = await folder
        .list()
        .where((entry) => entry is File && entry.path.endsWith('.db'))
        .cast<File>()
        .toList();
    backups.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    for (final stale in backups.skip(keepLatest)) {
      await stale.delete();
    }
    return output.path;
  }

  Future<int> invoiceBalance(String invoiceId) async {
    final invoice = await (select(
      invoices,
    )..where((row) => row.id.equals(invoiceId))).getSingle();
    final rows = await (select(
      payments,
    )..where((row) => row.invoiceId.equals(invoiceId))).get();
    final paid = rows
        .where((row) => row.kind == 'payment')
        .fold<int>(0, (sum, row) => sum + row.amount);
    return max(0, invoice.netAmount - paid);
  }

  /// Call inside the transaction that inserts the payment.
  Future<void> requireInvoiceBalance(String invoiceId, int amount) async {
    final remaining = await invoiceBalance(invoiceId);
    if (amount <= 0 || amount > remaining) {
      throw StateError('مبلغ الدفعة يتجاوز الرصيد المتبقي أو غير صالح.');
    }
  }

  /// Call inside the transaction that records a supplier or laboratory payment.
  Future<void> requireVendorBalance(
    int amount, {
    String? purchaseId,
    String? labJobId,
  }) async {
    if ((purchaseId == null) == (labJobId == null)) {
      throw StateError('حدد حساباً واحداً للتسديد.');
    }
    int total;
    if (labJobId != null) {
      final job = await (select(
        caseLabJobs,
      )..where((j) => j.id.equals(labJobId))).getSingle();
      total = job.cost;
    } else {
      final lines = await (select(
        materialPurchaseLines,
      )..where((l) => l.purchaseId.equals(purchaseId!))).get();
      total = lines.fold<int>(0, (sum, l) => sum + l.lineTotal);
    }
    final rows =
        await (select(vendorPayments)..where(
              (p) => labJobId != null
                  ? p.labJobId.equals(labJobId)
                  : p.purchaseId.equals(purchaseId!),
            ))
            .get();
    final remaining = total - rows.fold<int>(0, (sum, p) => sum + p.amount);
    if (amount <= 0 || amount > remaining) {
      throw StateError('مبلغ التسديد يتجاوز الرصيد المتبقي أو غير صالح.');
    }
  }

  Future<int> availableCashBalance() async {
    final entries = await (select(
      cashTransactions,
    )..where((row) => row.status.equals('posted'))).get();
    var balance = 0;
    for (final entry in entries) {
      final deferred =
          entry.method.contains('آجل') || entry.method.contains('أجل');
      if (entry.kind == 'receipt' && !deferred) balance += entry.amount;
      if (entry.kind == 'expense' && !deferred) balance -= entry.amount;
    }
    return balance;
  }

  Future<void> requireAvailableCash(int amount) async {
    if (amount <= 0) throw StateError('أدخل مبلغاً صحيحاً.');
    final available = await availableCashBalance();
    if (amount > available) {
      throw StateError(
        'الرصيد النقدي المتاح ${available < 0 ? 0 : available} د.ع، والمبلغ المطلوب $amount د.ع.',
      );
    }
  }

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 1) await m.createAll();
      if (from < 2) {
        await m.addColumn(specialtyCases, specialtyCases.invoiceId);
        await m.addColumn(specialtyCases, specialtyCases.totalAmount);
        await m.addColumn(specialtyCases, specialtyCases.discountAmount);
      }
      if (from < 3) await m.createTable(odontogramEntries);
      if (from < 4) await m.createTable(treatmentCatalogs);
      if (from < 5) {
        await m.createTable(clinicStaff);
        await m.createTable(medications);
        await m.createTable(prescriptions);
        await m.createTable(patientAttachments);
      }
      if (from < 6) await m.createTable(clinicProfiles);
      if (from < 7)
        await m.addColumn(clinicProfiles, clinicProfiles.defaultClinicianId);
      if (from < 8) {
        await m.createTable(clinicVendors);
        await m.createTable(materialPurchases);
        await m.createTable(materialPurchaseLines);
        await m.createTable(materialOrders);
        await m.createTable(materialOrderLines);
        await m.createTable(laboratoryServices);
        await m.createTable(caseLabJobs);
        await m.createTable(vendorPayments);
      }
      if (from < 9) {
        await m.addColumn(patients, patients.medicalConditions);
        await m.addColumn(patients, patients.allergies);
        await m.addColumn(patients, patients.currentMedications);
        await m.addColumn(patients, patients.previousSurgeries);
        await m.addColumn(patients, patients.clinicalNotes);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}

final clinicDatabaseProvider = Provider<ClinicDatabase>(
  (ref) => throw UnimplementedError(
    'ClinicDatabase must be initialized at startup.',
  ),
);
