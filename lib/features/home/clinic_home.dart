import 'dart:async';
import 'dart:convert';

import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:dental_teeth_selector/dental_teeth_selector.dart';
import 'package:uuid/uuid.dart';

import '../../features/cases/specialty_cases_page.dart';
import '../../features/catalog/treatment_catalog_page.dart';
import '../../features/catalog/treatment_catalog_defaults.dart';
import '../../features/medications/clinic_medication_page.dart';
import '../../features/suppliers/clinic_materials_page.dart';
import '../../features/labs/dental_lab_accounts_page.dart';
import '../../features/patients/patient_attachments_page.dart';
import '../../features/patients/patient_clinical_profile_page.dart';
import '../../features/settings/clinic_staff_page.dart';
import '../../features/settings/clinic_profile_page.dart';
import '../../features/settings/clinic_sync_status_page.dart';
import '../../features/treatments/treatment_detail_page.dart';
import '../../core/platform/mobile_clinic_bridge.dart';
import '../../features/odontogram/primary_teeth_chart.dart';
import '../../features/odontogram/odontogram_page.dart';
import '../../core/storage/clinic_database.dart' hide CaseEvent, SpecialtyCase;
import '../../models/clinic_models.dart';
import '../../theme/clinic_palette.dart';
import '../../theme/ghosn_logo.dart';
import '../../theme/clinic_section_header.dart';
import '../appointments/appointment_calendar.dart';
import '../appointments/booking_policy.dart';
import '../appointments/booking_settings.dart';
import 'workspace_navigation.dart';

/// Main, empty-by-default workspace. Data created here is shared between the
/// Main clinic workspace backed by the encrypted local database.
class ClinicHome extends ConsumerStatefulWidget {
  const ClinicHome({super.key});

  @override
  ConsumerState<ClinicHome> createState() => _ClinicHomeState();
}

class _ClinicHomeState extends ConsumerState<ClinicHome> {
  static const _uuid = Uuid();
  static const _secureStorage = FlutterSecureStorage();
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);
  bool _loading = true;
  int _selected = 0;
  int _moreView = 0;
  final List<_Patient> _patients = [];
  final List<_Appointment> _appointments = [];
  final List<TreatmentRecord> _treatments = [];
  final Map<TreatmentRecord, String> _invoiceForTreatment = {};
  final List<SpecialtyCase> _cases = [];
  final Map<SpecialtyCase, String> _idForCase = {};
  final Map<SpecialtyCase, String> _invoiceForCase = {};
  final List<_CashEntry> _cash = [];
  List<ClinicStaffData> _clinicians = [];
  final Set<String> _onDutyClinicians = {};
  String _activeClinician = 'طبيب العيادة';
  String _clinicName = 'عيادة غصن';
  String? _specialtyPatientName;
  String? _prescriptionPatientId;
  String? _labCaseId;
  int _prescriptionLaunchToken = 0;
  bool _guideChecked = false;
  Timer? _backupTimer;
  Timer? _backupDebounce;
  String _patientQuery = '';
  String _appointmentQuery = '';
  String _appointmentStatusFilter = 'الكل';
  DateTime? _appointmentDayFilter;
  String _visitQuery = '';
  String _visitBalanceFilter = 'الكل';
  String _cashQuery = '';
  String _cashKindFilter = 'الكل';

  @override
  void initState() {
    super.initState();
    _loadLocalData();
    _backupTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _createAutomaticBackup(),
    );
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    _backupDebounce?.cancel();
    super.dispose();
  }

  void _scheduleAutomaticBackup() {
    _backupDebounce?.cancel();
    _backupDebounce = Timer(const Duration(seconds: 4), _createAutomaticBackup);
  }

  Future<void> _createAutomaticBackup() async {
    try {
      await _db.createEncryptedBackup();
    } catch (_) {
      // Keep the clinic operational when backup storage is temporarily unavailable.
    }
  }

  Future<void> _loadLocalData() async {
    try {
      await _ensureStarterTreatments();
      await _ensureStarterClinician();
      await _ensureClinicProfile();
      final clinicProfile = await (_db.select(
        _db.clinicProfiles,
      )..where((row) => row.id.equals('main'))).getSingleOrNull();
      final clinicianRows =
          await (_db.select(_db.clinicStaff)
                ..where((row) => row.isActive.equals(true))
                ..orderBy([(row) => OrderingTerm.asc(row.name)]))
              .get();
      final patientRows = await _db.select(_db.patients).get();
      final appointmentRows = await _db.select(_db.appointments).get();
      final cashRows = await _db.select(_db.cashTransactions).get();
      final visitRows = await _db.select(_db.visits).get();
      final procedureRows = await _db.select(_db.procedures).get();
      final invoiceRows = await _db.select(_db.invoices).get();
      final paymentRows = await _db.select(_db.payments).get();
      final caseRows = await _db.select(_db.specialtyCases).get();
      final caseEventRows = await _db.select(_db.caseEvents).get();
      if (!mounted) return;
      final patientNames = {for (final p in patientRows) p.id: p.fullName};
      final configuredDefault = clinicianRows
          .where(
            (row) =>
                row.id == clinicProfile?.defaultClinicianId && row.isOnDuty,
          )
          .firstOrNull;
      setState(() {
        _clinicName = clinicProfile?.clinicName ?? 'عيادة غصن';
        _clinicians = clinicianRows;
        _onDutyClinicians
          ..clear()
          ..addAll(
            clinicianRows.where((row) => row.isOnDuty).map((row) => row.name),
          );
        _activeClinician =
            configuredDefault?.name ??
            clinicianRows.where((row) => row.isOnDuty).firstOrNull?.name ??
            clinicianRows.firstOrNull?.name ??
            'طبيب العيادة';
        _patients
          ..clear()
          ..addAll(
            patientRows.map(
              (p) => _Patient(id: p.id, name: p.fullName, phone: p.phone),
            ),
          );
        _appointments
          ..clear()
          ..addAll(
            appointmentRows
                .where((a) => patientNames.containsKey(a.patientId))
                .map(
                  (a) => _Appointment(
                    id: a.id,
                    patientId: a.patientId,
                    patient: patientNames[a.patientId]!,
                    doctor: a.clinician,
                    reason: a.reason,
                    date: a.startsAt,
                    status: _appointmentStatus(a.status),
                  ),
                ),
          );
        _cash
          ..clear()
          ..addAll(
            cashRows.map(
              (e) => _CashEntry(
                id: e.id,
                title: e.description,
                amount: e.amount,
                income: e.kind == 'receipt',
                method: e.method,
                date: e.occurredAt,
              ),
            ),
          );
        final paidByInvoice = <String, int>{};
        for (final p in paymentRows.where((p) => p.kind == 'payment')) {
          paidByInvoice.update(
            p.invoiceId,
            (n) => n + p.amount,
            ifAbsent: () => p.amount,
          );
        }
        final invoicesByVisit = {
          for (final i in invoiceRows)
            if (i.visitId != null) i.visitId!: i,
        };
        _invoiceForTreatment.clear();
        _treatments
          ..clear()
          ..addAll(
            visitRows.map((visit) {
              final procedures = procedureRows
                  .where((p) => p.visitId == visit.id)
                  .toList();
              if (procedures.isEmpty ||
                  !patientNames.containsKey(visit.patientId))
                return null;
              final invoice = invoicesByVisit[visit.id];
              final record = TreatmentRecord(
                patient: patientNames[visit.patientId]!,
                patientId: visit.patientId,
                procedure: procedures.map((p) => p.name).join('، '),
                tooth: procedures
                    .map((p) => p.tooth ?? '')
                    .where((t) => t.isNotEmpty)
                    .join('؛ '),
                surfaces: procedures
                    .map((p) => p.surfaces ?? '')
                    .where((s) => s.isNotEmpty)
                    .join('؛ '),
                doctor: visit.clinician,
                dose: procedures
                    .map((p) => p.material ?? '')
                    .where((s) => s.isNotEmpty)
                    .toSet()
                    .join('؛ '),
                total:
                    invoice?.grossAmount ??
                    procedures.fold<int>(0, (n, p) => n + p.grossAmount),
                discount:
                    invoice?.discount ??
                    procedures.fold<int>(0, (n, p) => n + p.discount),
                paid: invoice == null ? 0 : paidByInvoice[invoice.id] ?? 0,
                paymentMethod:
                    paymentRows
                        .where(
                          (p) => invoice != null && p.invoiceId == invoice.id,
                        )
                        .firstOrNull
                        ?.method ??
                    'نقدي',
                visitedAt: visit.visitedAt,
              );
              if (invoice != null) _invoiceForTreatment[record] = invoice.id;
              return record;
            }).whereType<TreatmentRecord>(),
          );
        _cases
          ..clear()
          ..addAll(
            caseRows.where((c) => patientNames.containsKey(c.patientId)).map((
              c,
            ) {
              final events = caseEventRows
                  .where((e) => e.caseId == c.id)
                  .map(
                    (e) => CaseEvent(_date(e.occurredAt), e.title, e.details),
                  )
                  .toList();
              final invoice = invoiceRows
                  .where((i) => i.id == c.invoiceId)
                  .firstOrNull;
              final record = SpecialtyCase(
                patient: patientNames[c.patientId]!,
                patientId: c.patientId,
                kind: c.kind,
                site: c.site,
                doctor: c.clinician,
                phase: c.phase,
                nextVisit: c.nextVisitAt == null
                    ? 'غير محدد'
                    : _date(c.nextVisitAt!),
                total: c.totalAmount,
                discount: c.discountAmount,
                paid: invoice == null ? 0 : paidByInvoice[invoice.id] ?? 0,
                events: events,
                details: _decodeCaseDetails(c.clinicalData),
              );
              _idForCase[record] = c.id;
              if (c.invoiceId != null) _invoiceForCase[record] = c.invoiceId!;
              return record;
            }),
          );
        _loading = false;
      });
      if (!_guideChecked) {
        _guideChecked = true;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _showFirstRunGuide(),
        );
      }
      _scheduleAutomaticBackup();
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast('تعذر فتح بيانات العيادة. تحقق من مفتاح التخزين المحلي.');
    }
  }

  Future<void> _ensureStarterTreatments() async {
    final existing = await _db.select(_db.treatmentCatalogs).get();
    if (existing.isNotEmpty) return;
    final now = DateTime.now();
    await _db.batch((batch) {
      batch.insertAll(
        _db.treatmentCatalogs,
        starterTreatments
            .map(
              (entry) => TreatmentCatalogsCompanion.insert(
                id: _uuid.v4(),
                name: entry.$1,
                category: Value(entry.$2),
                price: 0,
                createdAt: now,
              ),
            )
            .toList(),
      );
    });
  }

  Future<void> _showFirstRunGuide() async {
    if (!mounted) return;
    try {
      if (await _secureStorage.read(key: 'ghosn_guide_completed_v1') == 'yes')
        return;
    } catch (_) {}
    const steps = [
      (
        'الرئيسية',
        'ابدأ من لوحة اليوم لمراجعة المواعيد والمقبوضات والديون المفتوحة.',
        Icons.space_dashboard_rounded,
      ),
      (
        'المرضى والزيارات',
        'افتح ملف المريض لتسجيل الزيارات والعلاجات والوصفات ومراجعة تفاصيله.',
        Icons.people_alt_rounded,
      ),
      (
        'الحالات التخصصية',
        'تابع التقويم والزراعة والتركيبات ومواعيدها وحساباتها من قسم تقويم.',
        Icons.medical_services_rounded,
      ),
      (
        'إعداد العيادة',
        'عرّف الأطباء والأسعار والأدوية والمختبرات، واختر لون التطبيق من بيانات العيادة.',
        Icons.tune_rounded,
      ),
    ];
    var step = 0;
    final completed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) {
          final item = steps[step];
          return AlertDialog(
            backgroundColor: ClinicPreferences.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Row(
              children: [
                const GhosnLogo(size: 40),
                const SizedBox(width: 10),
                const Expanded(child: Text('دليل عيادة غصن')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: ClinicPreferences.tint,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(
                    item.$3,
                    color: ClinicPreferences.accent,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  item.$1,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: ClinicPreferences.foreground,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  item.$2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.45),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Container(
                        width: i == step ? 22 : 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i == step ? teal : const Color(0xFFD2DDD8),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('تخطي'),
              ),
              FilledButton(
                onPressed: () {
                  if (step == steps.length - 1) {
                    Navigator.pop(dialogContext, true);
                  } else {
                    refresh(() => step++);
                  }
                },
                child: Text(
                  step == steps.length - 1 ? 'ابدأ الاستخدام' : 'التالي',
                ),
              ),
            ],
          );
        },
      ),
    );
    if (completed != null) {
      try {
        await _secureStorage.write(
          key: 'ghosn_guide_completed_v1',
          value: 'yes',
        );
      } catch (_) {}
    }
  }

  Future<void> _appointmentAction(
    _Appointment appointment,
    String action,
  ) async {
    switch (action) {
      case 'reminder':
        await _sendAppointmentMessage(appointment, 'reminder');
        return;
      case 'confirm':
        if (!await _setAppointmentStatus(appointment, 'مؤكد')) return;
        await _sendAppointmentMessage(appointment, 'confirm');
        return;
      case 'reschedule':
        await _editAppointment(appointment, notifyReschedule: true);
        return;
      case 'edit':
        await _editAppointment(appointment);
        return;
      case 'delete':
        await _deleteAppointment(appointment);
        return;
      default:
        await _setAppointmentStatus(appointment, switch (action) {
          'arrived' => 'وصل',
          'completed' => 'مكتمل',
          'cancelled' => 'ملغي',
          _ => action,
        });
    }
  }

  Future<void> _sendAppointmentMessage(
    _Appointment appointment,
    String kind,
  ) async {
    final patient = _patients
        .where((p) => p.id == appointment.patientId)
        .firstOrNull;
    final phone = patient?.phone.trim() ?? '';
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) {
      _toast(
        'أضف رقم هاتف صحيحاً بصيغة دولية في ملف المريض لاستخدام WhatsApp.',
      );
      return;
    }
    final message = switch (kind) {
      'confirm' =>
        'مرحباً ${appointment.patient}، نؤكد موعدكم في ${_clinicName} بتاريخ ${_date(appointment.date)} مع ${appointment.doctor}. نتطلع لاستقبالكم.',
      'reschedule' =>
        'مرحباً ${appointment.patient}، نود إبلاغكم بتغيير موعدكم في ${_clinicName} إلى ${_date(appointment.date)} مع ${appointment.doctor}. يرجى الرد لتأكيد الموعد الجديد أو طلب وقت آخر.',
      _ =>
        'مرحباً ${appointment.patient}، هذا تذكير بموعدكم في ${_clinicName} بتاريخ ${_date(appointment.date)} مع ${appointment.doctor}. يرجى الرد بتأكيد الحضور أو طلب تغيير الموعد.',
    };
    try {
      await MobileClinicBridge.openWhatsAppMessage(
        phone: digits,
        message: message,
      );
      if (mounted)
        _toast('فُتحت رسالة WhatsApp جاهزة. راجعها واضغط إرسال داخل التطبيق.');
    } on PlatformException catch (error) {
      if (mounted)
        _toast('تعذر فتح WhatsApp: ${error.message ?? 'تحقق من رقم الهاتف.'}');
    } on MissingPluginException {
      if (mounted) _toast('إرسال الرسائل متاح في نسخة Android من التطبيق.');
    }
  }

  Future<void> _editAppointment(
    _Appointment appointment, {
    bool notifyReschedule = false,
  }) async {
    final reason = TextEditingController(text: appointment.reason);
    var date = appointment.date;
    var clinician = appointment.doctor;
    var error = '';
    final doctors = <String>{
      clinician,
      ..._clinicians.map((d) => d.name),
    }.toList();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: AlertDialog(
            title: Text(
              notifyReschedule ? 'تغيير موعد المريض' : 'تعديل الموعد',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: ClinicPreferences.tint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${appointment.patient} · ${_clinicName}',
                      style: TextStyle(
                        color: ClinicPreferences.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reason,
                    decoration: _decoration(
                      'سبب الموعد *',
                      Icons.notes_outlined,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: clinician,
                    decoration: _decoration(
                      'الطبيب',
                      Icons.medical_services_outlined,
                    ),
                    items: doctors
                        .map(
                          (name) =>
                              DropdownMenuItem(value: name, child: Text(name)),
                        )
                        .toList(),
                    onChanged: (value) =>
                        refresh(() => clinician = value ?? clinician),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final datePart = await _pickBookingDate(
                        ctx,
                        initialDate: date,
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 30),
                        ),
                        lastDate: DateTime.now().add(
                          const Duration(days: 3650),
                        ),
                      );
                      if (datePart == null || !ctx.mounted) return;
                      final timePart = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(date),
                        helpText: 'اختر وقت الموعد',
                      );
                      if (timePart != null)
                        refresh(
                          () => date = DateTime(
                            datePart.year,
                            datePart.month,
                            datePart.day,
                            timePart.hour,
                            timePart.minute,
                          ),
                        );
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(_date(date)),
                  ),
                  if (error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: _validationBanner(error),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (reason.text.trim().isEmpty) {
                    refresh(() => error = 'أدخل سبب الموعد.');
                    return;
                  }
                  final limitError = _bookingError(
                    date,
                    excludeId: appointment.id,
                    status: appointment.status,
                  );
                  if (limitError != null) {
                    refresh(() => error = limitError);
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('حفظ الموعد'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final overlap = _appointments.any(
      (item) =>
          item.id != appointment.id &&
          item.doctor == clinician &&
          item.status != 'ملغي' &&
          item.date.isBefore(date.add(const Duration(minutes: 30))) &&
          date.isBefore(item.date.add(const Duration(minutes: 30))),
    );
    if (overlap) {
      _toast('يوجد موعد آخر لهذا الطبيب في الوقت المحدد.');
      return;
    }
    await (_db.update(
      _db.appointments,
    )..where((row) => row.id.equals(appointment.id))).write(
      AppointmentsCompanion(
        clinician: Value(clinician),
        reason: Value(reason.text.trim()),
        startsAt: Value(date),
        endsAt: Value(date.add(const Duration(minutes: 30))),
      ),
    );
    setState(() {
      appointment.doctor = clinician;
      appointment.reason = reason.text.trim();
      appointment.date = date;
    });
    if (notifyReschedule)
      await _sendAppointmentMessage(appointment, 'reschedule');
    else
      _toast('تم تحديث بيانات الموعد.');
  }

  Future<void> _deleteAppointment(_Appointment appointment) async {
    final linkedVisit =
        await (_db.select(_db.visits)
              ..where((visit) => visit.appointmentId.equals(appointment.id)))
            .getSingleOrNull();
    if (linkedVisit != null) {
      _toast(
        'هذا الموعد مرتبط بزيارة علاجية؛ غيّر حالته إلى ملغي للحفاظ على السجل الطبي.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: ClinicPreferences.direction,
        child: AlertDialog(
          title: const Text('حذف الموعد؟'),
          content: Text(
            'سيُحذف موعد ${appointment.patient} بتاريخ ${_date(appointment.date)} نهائياً.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إبقاء الموعد'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    await (_db.delete(
      _db.appointments,
    )..where((row) => row.id.equals(appointment.id))).go();
    if (mounted)
      setState(
        () => _appointments.removeWhere((row) => row.id == appointment.id),
      );
  }

  Future<void> _rescheduleAppointment(_Appointment appointment) =>
      _editAppointment(appointment, notifyReschedule: true);

  Future<void> _ensureStarterClinician() async {
    final existing = await _db.select(_db.clinicStaff).get();
    if (existing.isNotEmpty) return;
    await _db
        .into(_db.clinicStaff)
        .insert(
          ClinicStaffCompanion.insert(
            id: _uuid.v4(),
            name: 'طبيب العيادة',
            isOnDuty: const Value(true),
            createdAt: DateTime.now(),
          ),
        );
  }

  Future<void> _ensureClinicProfile() async {
    final profile = await (_db.select(
      _db.clinicProfiles,
    )..where((row) => row.id.equals('main'))).getSingleOrNull();
    if (profile != null) return;
    await _db
        .into(_db.clinicProfiles)
        .insert(
          ClinicProfilesCompanion.insert(
            id: 'main',
            clinicName: 'عيادتي',
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<void> _manageClinicianRoster() async {
    final selected = Set<String>.from(_onDutyClinicians);
    var primary = _activeClinician;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * .78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الأطباء المناوبون',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: ClinicPreferences.foreground,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'يمكن تفعيل عدة أطباء. الطبيب الافتراضي: $primary',
                        style: TextStyle(color: ClinicPreferences.muted),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _clinicians.isEmpty
                      ? const Center(
                          child: Text(
                            'أضف الأطباء أولاً من قسم أطباء العيادة.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _clinicians.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final doctor = _clinicians[index];
                            final isOnDuty = selected.contains(doctor.name);
                            return Card(
                              margin: EdgeInsets.zero,
                              color: ClinicPreferences.surface,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: CheckboxListTile(
                                      value: isOnDuty,
                                      activeColor: teal,
                                      title: Text(
                                        doctor.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${doctor.specialty?.isNotEmpty == true ? '${doctor.specialty} · ' : ''}${isOnDuty ? 'مناوب' : 'غير مناوب'}${primary == doctor.name ? ' · افتراضي' : ''}',
                                      ),
                                      onChanged: (value) => refresh(() {
                                        if (value == true) {
                                          selected.add(doctor.name);
                                          primary = doctor.name;
                                        } else {
                                          selected.remove(doctor.name);
                                          if (primary == doctor.name)
                                            primary =
                                                selected.firstOrNull ?? '';
                                        }
                                      }),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'جعله الطبيب الافتراضي',
                                    onPressed: isOnDuty
                                        ? () => refresh(
                                            () => primary = doctor.name,
                                          )
                                        : null,
                                    icon: Icon(
                                      primary == doctor.name
                                          ? Icons.star
                                          : Icons.star_border,
                                      color: primary == doctor.name
                                          ? const Color(0xFFC47B35)
                                          : Colors.black38,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: selected.isEmpty || primary.isEmpty
                          ? null
                          : () async {
                              await _db.transaction(() async {
                                for (final doctor in _clinicians) {
                                  await (_db.update(_db.clinicStaff)..where(
                                        (row) => row.id.equals(doctor.id),
                                      ))
                                      .write(
                                        ClinicStaffCompanion(
                                          isOnDuty: Value(
                                            selected.contains(doctor.name),
                                          ),
                                        ),
                                      );
                                }
                                final primaryId = _clinicians
                                    .where((doctor) => doctor.name == primary)
                                    .firstOrNull
                                    ?.id;
                                if (primaryId != null) {
                                  await (_db.update(_db.clinicProfiles)
                                        ..where((row) => row.id.equals('main')))
                                      .write(
                                        ClinicProfilesCompanion(
                                          defaultClinicianId: Value(primaryId),
                                          updatedAt: Value(DateTime.now()),
                                        ),
                                      );
                                }
                              });
                              if (!mounted) return;
                              setState(() {
                                _onDutyClinicians
                                  ..clear()
                                  ..addAll(selected);
                                _activeClinician = primary;
                              });
                              if (sheetContext.mounted)
                                Navigator.pop(sheetContext);
                            },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('حفظ جدول المناوبة'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _sections = [
    _Section('الرئيسية', Icons.space_dashboard_outlined),
    _Section('المرضى', Icons.people_alt_outlined),
    _Section('المواعيد', Icons.calendar_month_outlined),
    _Section('العلاج', Icons.medical_services_outlined),
    _Section('المزيد', Icons.grid_view_rounded),
  ];

  Future<void> _handleWorkspaceBack() async {
    final target = workspaceBackTarget(section: _selected, moreView: _moreView);
    if (target == WorkspaceBackTarget.moreMenu) {
      setState(() => _moreView = 0);
      return;
    }
    if (target == WorkspaceBackTarget.dashboard) {
      setState(() {
        _selected = 0;
        _moreView = 0;
        _specialtyPatientName = null;
      });
      return;
    }
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الخروج من التطبيق؟'),
        content: const Text('يمكنك البقاء في الصفحة الرئيسية أو تأكيد الخروج.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('البقاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('الخروج'),
          ),
        ],
      ),
    );
    if (exit == true && mounted) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final page = switch (_selected) {
      0 => _dashboard(),
      1 => _patientsPage(),
      2 => _appointmentsPage(),
      3 => _visitsPage(),
      4 => _specialtyPage(),
      _ => _morePage(),
    };
    return Directionality(
      textDirection: ClinicPreferences.direction,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _handleWorkspaceBack();
        },
        child: Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            leading: _selected != 0
                ? IconButton(
                    tooltip: 'رجوع',
                    onPressed: _handleWorkspaceBack,
                    icon: const Icon(Icons.arrow_forward),
                  )
                : null,
            title: Row(
              children: [
                const GhosnLogo(size: 38),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _clinicName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _selected == 4
                          ? 'الحالات التخصصية'
                          : _selected == 5
                          ? switch (_moreView) {
                              1 => 'الحسابات',
                              3 => 'قائمة الأسعار',
                              4 => 'أطباء العيادة',
                              5 => 'الأدوية والوصفات',
                              6 => 'المزامنة والنسخ الاحتياطي',
                              7 => 'بيانات العيادة',
                              8 => 'مشتريات ومخزون العيادة',
                              9 => 'حسابات مختبرات الأسنان',
                              _ => 'المزيد',
                            }
                          : _sections[_selected].title,
                      style: TextStyle(
                        fontSize: 11,
                        color: ClinicPreferences.dark
                            ? const Color(0xFFB2C7C1)
                            : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip:
                    'الأطباء المناوبون: ${_onDutyClinicians.length} · الافتراضي: $_activeClinician',
                onPressed: _manageClinicianRoster,
                icon: Badge(
                  label: Text('${_onDutyClinicians.length}'),
                  isLabelVisible: _onDutyClinicians.isNotEmpty,
                  child: CircleAvatar(
                    radius: 17,
                    backgroundColor: ClinicPreferences.tint,
                    child: Icon(
                      Icons.medical_services_outlined,
                      size: 19,
                      color: ClinicPreferences.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: teal))
                : AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 130),
                    reverseDuration: Duration.zero,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOut,
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    layoutBuilder: (current, previous) =>
                        current ?? const SizedBox.expand(),
                    child: KeyedSubtree(
                      key: ValueKey('$_selected-$_moreView'),
                      child: page,
                    ),
                  ),
          ),
          bottomNavigationBar: _workspaceNavigation(),
        ),
      ),
    );
  }

  Widget _workspaceNavigation() {
    final dark = ClinicPreferences.dark;
    final destinations = [
      (Icons.space_dashboard_outlined, Icons.space_dashboard, 'الرئيسية'),
      (Icons.people_alt_outlined, Icons.people_alt, 'المرضى'),
      (Icons.calendar_month_outlined, Icons.calendar_month, 'المواعيد'),
      (Icons.medical_services_outlined, Icons.medical_services, 'العلاج'),
      (
        Icons.health_and_safety_outlined,
        Icons.health_and_safety,
        'الحالات التخصصية',
      ),
      (Icons.grid_view_outlined, Icons.grid_view_rounded, 'المزيد'),
    ];
    return Material(
      color: dark ? _dashSurface : Colors.white,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 76,
          child: Row(
            children: [
              for (var i = 0; i < destinations.length; i++)
                Expanded(
                  child: Semantics(
                    selected: _selected == i,
                    label: destinations[i].$3,
                    child: Tooltip(
                      message: destinations[i].$3,
                      child: InkWell(
                        onTap: () => setState(() {
                          if (i == _selected && i == 5) _moreView = 0;
                          _selected = i;
                          if (i != 5) _moreView = 0;
                          if (i == 4) _specialtyPatientName = null;
                        }),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 42,
                              height: 30,
                              decoration: BoxDecoration(
                                color: _selected == i
                                    ? (dark ? const Color(0xFF34564D) : mint)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(
                                _selected == i
                                    ? destinations[i].$2
                                    : destinations[i].$1,
                                size: 21,
                                color: dark
                                    ? _dashAccent
                                    : (_selected == i ? teal : ink),
                              ),
                            ),
                            if (_selected == i)
                              Flexible(
                                child: Text(
                                  destinations[i].$3,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: dark ? Colors.white : teal,
                                    fontSize: 10,
                                    height: 1.05,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Color get _dashSurface =>
      ClinicPreferences.dark ? const Color(0xFF192824) : Colors.white;
  Color get _dashBorder => ClinicPreferences.dark
      ? const Color(0xFF30423C)
      : const Color(0xFFE0EAE4);
  Color get _dashMuted => ClinicPreferences.dark
      ? const Color(0xFFB2C7C1)
      : const Color(0xFF586D65);
  Color get _dashAccent =>
      ClinicPreferences.dark ? const Color(0xFFBCE9D8) : teal;
  Color get _dashGold => ClinicPreferences.dark
      ? const Color(0xFFE5BB72)
      : const Color(0xFF965D1C);
  Color get _dashText => ClinicPreferences.dark ? Colors.white : ink;

  Widget _dashboard() {
    final now = DateTime.now();
    final today = _appointments.where((a) => _sameDay(a.date, now)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final receipts = _cash
        .where(
          (e) =>
              e.income &&
              !e.method.contains('آجل') &&
              !e.method.contains('أجل') &&
              _sameDay(e.date, now),
        )
        .fold<int>(0, (s, e) => s + e.amount);
    final expenses = _cash
        .where(
          (e) =>
              !e.income &&
              !e.method.contains('آجل') &&
              !e.method.contains('أجل') &&
              _sameDay(e.date, now),
        )
        .fold<int>(0, (s, e) => s + e.amount);
    final balance = _cash.fold<int>(0, (s, e) {
      if (e.method.contains('آجل') || e.method.contains('أجل')) return s;
      return s + (e.income ? e.amount : -e.amount);
    });
    final debt =
        _treatments.fold<int>(0, (s, t) => s + t.balance) +
        _cases.fold<int>(0, (s, c) => s + c.remaining);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1050),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: ClinicPreferences.dark
                      ? const [Color(0xFF254D42), Color(0xFF18352D)]
                      : const [Color(0xFFE1F1E9), Color(0xFFF1F5E9)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                border: Border.all(color: _dashBorder),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _dateOnly(now),
                    style: TextStyle(color: _dashAccent, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    now.hour < 12 ? 'صباح الخير' : 'أهلاً بك',
                    style: TextStyle(
                      color: _dashText,
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'نظرة على يوم العيادة',
                    style: TextStyle(color: _dashMuted, fontSize: 14),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      _dashPill(
                        Icons.event_available_outlined,
                        '${today.length} مواعيد اليوم',
                      ),
                      _dashPill(
                        Icons.people_outline,
                        '${_patients.length} مريض',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _dashHeading('حركة اليوم'),
            _dashGrid([
              _dashMetric(
                'مقبوضات اليوم',
                _money(receipts),
                Icons.south_west_rounded,
                _dashAccent,
              ),
              _dashMetric(
                'مصروفات اليوم',
                _money(expenses),
                Icons.north_east_rounded,
                _dashGold,
              ),
              _dashMetric(
                'الرصيد النقدي المسجل',
                _money(balance),
                Icons.account_balance_wallet_outlined,
                balance < 0 ? const Color(0xFFFFA69B) : _dashAccent,
              ),
              _dashMetric(
                'ذمم المرضى',
                _money(debt),
                Icons.pending_actions_outlined,
                _dashGold,
                onTap: () => setState(() {
                  _selected = 3;
                  _visitBalanceFilter = 'عليها رصيد';
                }),
              ),
            ]),
            _dashHeading('إجراءات سريعة'),
            _dashGrid([
              _dashAction(
                'تسجيل مريض',
                Icons.person_add_alt_1,
                () => _openPatientForm(),
              ),
              _dashAction(
                'حجز موعد',
                Icons.event_available_outlined,
                () => _openAppointmentForm(),
              ),
              _dashAction(
                'بدء زيارة',
                Icons.medical_information_outlined,
                () => _openVisitForm(),
              ),
              _dashAction(
                'حركة مالية',
                Icons.receipt_long_outlined,
                () => _openCashForm(),
              ),
            ]),
            _dashHeading(
              'مواعيد اليوم',
              action: 'عرض الكل',
              onTap: () => setState(() => _selected = 2),
            ),
            if (today.isEmpty)
              _dashPanel(
                child: Text(
                  'لا توجد مواعيد اليوم',
                  style: TextStyle(color: _dashMuted),
                ),
              )
            else
              for (final a in today)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _dashPanel(
                    onTap: () => _showAppointmentDetails(a),
                    child: Row(
                      children: [
                        _dashPill(Icons.schedule, _time(a.date)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a.patient,
                                style: TextStyle(
                                  color: _dashText,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${a.reason} · ${a.doctor} · ${a.status}',
                                style: TextStyle(
                                  color: _dashMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_left, color: _dashMuted),
                      ],
                    ),
                  ),
                ),
            _dashHeading('متابعة الحالات'),
            _dashPanel(
              onTap: () => setState(() {
                _selected = 4;
                _specialtyPatientName = null;
              }),
              child: Row(
                children: [
                  Icon(Icons.health_and_safety_outlined, color: _dashAccent),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'الحالات التخصصية والمختبرات',
                      style: TextStyle(
                        color: _dashText,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_left, color: _dashMuted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashHeading(String title, {String? action, VoidCallback? onTap}) =>
      Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: _dashText,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (action != null)
              TextButton(
                onPressed: onTap,
                style: TextButton.styleFrom(foregroundColor: _dashAccent),
                child: Text(action),
              ),
          ],
        ),
      );

  Widget _dashGrid(List<Widget> children) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 800
          ? 4
          : constraints.maxWidth >= 320
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );

  Widget _dashPanel({required Widget child, VoidCallback? onTap}) => Material(
    color: _dashSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: _dashBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(15), child: child),
    ),
  );

  Widget _dashPill(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: _dashAccent, size: 18),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(color: _dashAccent, fontSize: 13)),
    ],
  );

  Widget _dashMetric(
    String title,
    String value,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
  }) => _dashPanel(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 21),
        const SizedBox(height: 9),
        Text(title, style: TextStyle(color: _dashMuted, fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  Widget _dashAction(String title, IconData icon, VoidCallback onTap) =>
      _dashPanel(
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: _dashAccent, size: 22),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: _dashText, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );

  Widget _patientsPage() {
    final query = _patientQuery.trim().toLowerCase();
    final visible = _patients
        .where(
          (patient) =>
              query.isEmpty ||
              patient.name.toLowerCase().contains(query) ||
              patient.phone.contains(query),
        )
        .toList();
    final summaries = <String, _PatientSummary>{
      for (final patient in _patients) patient.id: _PatientSummary(),
    };
    for (final treatment in _treatments) {
      final summary = summaries[treatment.patientId];
      if (summary == null) continue;
      summary.visitCount++;
      summary.balance += treatment.balance;
      final visitedAt = treatment.visitedAt;
      if (visitedAt != null &&
          (summary.lastVisit == null ||
              visitedAt.isAfter(summary.lastVisit!))) {
        summary.lastVisit = visitedAt;
      }
    }
    for (final specialtyCase in _cases) {
      final summary = summaries[specialtyCase.patientId];
      if (summary != null) summary.balance += specialtyCase.remaining;
    }
    final now = DateTime.now();
    for (final appointment in _appointments) {
      final summary = summaries[appointment.patientId];
      if (summary == null ||
          appointment.date.isBefore(now) ||
          appointment.status == 'ملغي' ||
          appointment.status == 'مكتمل') {
        continue;
      }
      if (summary.nextAppointment == null ||
          appointment.date.isBefore(summary.nextAppointment!)) {
        summary.nextAppointment = appointment.date;
      }
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            Expanded(
              child: _sectionHeading(
                'ملفات المرضى',
                '${visible.length} من ${_patients.length}',
              ),
            ),
            FilledButton.icon(
              onPressed: _openPatientForm,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('مريض جديد'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _searchField(
          'ابحث باسم المريض أو رقم الهاتف',
          (value) => setState(() => _patientQuery = value),
        ),
        const SizedBox(height: 10),
        if (_patients.isEmpty)
          _emptyCard(
            Icons.person_search_outlined,
            'لا توجد ملفات مرضى بعد',
            'أضف مريضًا لربط المواعيد والزيارات والحسابات بملفه',
          )
        else if (visible.isEmpty)
          _emptyCard(
            Icons.search_off_outlined,
            'لا توجد نتائج',
            'جرّب اسماً أو رقم هاتف مختلفاً',
          )
        else
          ...visible.map(
            (patient) => _patientCard(
              patient,
              summaries[patient.id] ?? _PatientSummary(),
            ),
          ),
      ],
    );
  }

  Widget _appointmentsPage() {
    final query = _appointmentQuery.trim().toLowerCase();
    final visible = _appointments.where((appointment) {
      final matchesQuery =
          query.isEmpty ||
          appointment.patient.toLowerCase().contains(query) ||
          appointment.doctor.toLowerCase().contains(query) ||
          appointment.reason.toLowerCase().contains(query);
      final matchesStatus =
          _appointmentStatusFilter == 'الكل' ||
          appointment.status == _appointmentStatusFilter;
      final matchesDay =
          _appointmentDayFilter == null ||
          _sameDay(appointment.date, _appointmentDayFilter!);
      return matchesQuery && matchesStatus && matchesDay;
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            Expanded(
              child: _sectionHeading(
                'جدول المواعيد',
                '${_appointments.length} موعد',
              ),
            ),
            FilledButton.icon(
              onPressed: _openAppointmentForm,
              icon: const Icon(Icons.add),
              label: const Text('حجز'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _searchField(
          'ابحث بالمريض أو الطبيب أو سبب الموعد',
          (value) => setState(() => _appointmentQuery = value),
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<String>(
                initialValue: _appointmentStatusFilter,
                decoration: _decoration('حالة الموعد', Icons.filter_list),
                items:
                    const [
                          'الكل',
                          'محجوز',
                          'مؤكد',
                          'وصل',
                          'قيد العلاج',
                          'مكتمل',
                          'ملغي',
                          'لم يحضر',
                        ]
                        .map(
                          (status) => DropdownMenuItem(
                            value: status,
                            child: Text(status),
                          ),
                        )
                        .toList(),
                onChanged: (value) =>
                    setState(() => _appointmentStatusFilter = value ?? 'الكل'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _chooseAppointmentFilterDay,
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(
                _appointmentDayFilter == null
                    ? 'كل التواريخ'
                    : _dateOnly(_appointmentDayFilter!),
              ),
            ),
            if (_appointmentDayFilter != null)
              IconButton(
                tooltip: 'مسح فلتر التاريخ',
                onPressed: () => setState(() => _appointmentDayFilter = null),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_appointments.isEmpty)
          _emptyCard(
            Icons.calendar_month_outlined,
            'جدولك فارغ حاليًا',
            'سجّل الموعد مع المريض والطبيب والوقت',
          )
        else if (visible.isEmpty)
          _emptyCard(
            Icons.filter_alt_off_outlined,
            'لا توجد مواعيد مطابقة',
            'غيّر البحث أو أزل بعض الفلاتر',
          )
        else
          ...visible.map(_appointmentCard),
      ],
    );
  }

  Widget _visitsPage() {
    final query = _visitQuery.trim().toLowerCase();
    final visible = _treatments.where((treatment) {
      final matchesQuery =
          query.isEmpty ||
          treatment.patient.toLowerCase().contains(query) ||
          treatment.procedure.toLowerCase().contains(query) ||
          treatment.tooth.contains(query) ||
          treatment.doctor.toLowerCase().contains(query);
      final matchesBalance =
          _visitBalanceFilter == 'الكل' ||
          (_visitBalanceFilter == 'عليها رصيد'
              ? treatment.balance > 0
              : treatment.balance == 0);
      return matchesQuery && matchesBalance;
    }).toList();
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        ClinicSectionHeader(
          title: 'سجل الزيارات والمعالجات',
          subtitle: '${visible.length} من ${_treatments.length} سجل معالجة',
          icon: Icons.medical_information_outlined,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: _openVisitForm,
            icon: const Icon(Icons.add),
            label: const Text('إضافة زيارة جديدة'),
          ),
        ),
        const SizedBox(height: 14),
        _searchField(
          'ابحث بالمريض أو العلاج أو رقم السن أو الطبيب',
          (value) => setState(() => _visitQuery = value),
        ),
        const SizedBox(height: 9),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 7,
            children: [
              for (final filter in ['الكل', 'عليها رصيد', 'مسددة'])
                ChoiceChip(
                  label: Text(filter),
                  selected: _visitBalanceFilter == filter,
                  onSelected: (_) =>
                      setState(() => _visitBalanceFilter = filter),
                  selectedColor: ClinicPreferences.tint,
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_treatments.isEmpty)
          _emptyCard(
            Icons.medical_services_outlined,
            'لا توجد زيارات مسجلة',
            'سجّل الإجراء والسن والطبيب والمبلغ والدفعة',
          )
        else if (visible.isEmpty)
          _emptyCard(
            Icons.filter_alt_off_outlined,
            'لا توجد زيارات مطابقة',
            'غيّر البحث أو الفلتر المالي',
          )
        else
          ...visible.map(_treatmentCard),
      ],
    );
  }

  Widget _financePage() {
    final due =
        _treatments.fold<int>(0, (s, t) => s + t.balance) +
        _cases.fold<int>(0, (s, c) => s + c.remaining);
    final query = _cashQuery.trim().toLowerCase();
    final visibleCash = _cash.where((entry) {
      final matchesQuery =
          query.isEmpty ||
          entry.title.toLowerCase().contains(query) ||
          entry.method.toLowerCase().contains(query);
      final matchesKind =
          _cashKindFilter == 'الكل' ||
          (_cashKindFilter == 'وارد' ? entry.income : !entry.income);
      return matchesQuery && matchesKind;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            Expanded(
              child: _sectionHeading('الحركة المالية', 'مبالغ مسجلة يدويًا'),
            ),
            IconButton(
              onPressed: _openCashForm,
              icon: Icon(
                Icons.add_circle,
                color: ClinicPreferences.accent,
                size: 30,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                'الذمم المفتوحة',
                _money(due),
                Icons.pending_actions,
                const Color(0xFFC47B35),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                'الحركات',
                '${_cash.length}',
                Icons.receipt_long,
                teal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _searchField(
          'ابحث بوصف الحركة أو وسيلة الدفع',
          (value) => setState(() => _cashQuery = value),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          children: [
            for (final filter in ['الكل', 'وارد', 'صادر'])
              ChoiceChip(
                label: Text(filter),
                selected: _cashKindFilter == filter,
                onSelected: (_) => setState(() => _cashKindFilter = filter),
                selectedColor: ClinicPreferences.tint,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_cash.isEmpty)
          _emptyCard(
            Icons.account_balance_wallet_outlined,
            'لا توجد حركات مالية بعد',
            'أضف قبضًا أو مصروفًا مع تحديد وسيلة الدفع',
          )
        else if (visibleCash.isEmpty)
          _emptyCard(
            Icons.filter_alt_off_outlined,
            'لا توجد حركات مطابقة',
            'غيّر البحث أو نوع الحركة',
          )
        else
          ...visibleCash.map(_cashCard),
      ],
    );
  }

  Widget _specialtyPage() => SpecialtyCasesPage(
    cases: _cases,
    patients: _patients.map((p) => p.name).toList(),
    patientChoices: {for (final p in _patients) p.id: p.name},
    initialPatient: _specialtyPatientName,
    clinician: _activeClinician,
    onSchedule: _scheduleFromCase,
    onCreated: _persistCase,
    onChanged: _persistCaseChange,
    onPayment: _persistCasePayment,
    onManageLab: (record) {
      setState(() {
        _labCaseId = _idForCase[record];
        _selected = 5;
        _moreView = 9;
      });
    },
    onChooseTeeth: (initial) => _chooseTeeth(initial: initial),
    loadLabOptions: _loadLabServiceOptions,
    loadSpecialtyOptions: _loadSpecialtyPriceOptions,
  );

  Future<List<SpecialtyPriceOption>> _loadSpecialtyPriceOptions() async {
    final rows = await (_db.select(
      _db.treatmentCatalogs,
    )..where((row) => row.isActive.equals(true))).get();
    return rows
        .map(
          (row) => SpecialtyPriceOption(
            id: row.id,
            name: row.name,
            category: row.category,
            price: row.price,
          ),
        )
        .toList();
  }

  Future<List<LabServiceOption>> _loadLabServiceOptions() async {
    final laboratories =
        await (_db.select(_db.clinicVendors)..where(
              (row) =>
                  row.kind.equals('laboratory') & row.isActive.equals(true),
            ))
            .get();
    final services = await (_db.select(
      _db.laboratoryServices,
    )..where((row) => row.isActive.equals(true))).get();
    return [
      for (final service in services)
        if (laboratories
                .where((lab) => lab.id == service.laboratoryId)
                .firstOrNull
            case final lab?)
          LabServiceOption(
            labId: lab.id,
            labName: lab.name,
            serviceId: service.id,
            serviceName: service.name,
            price: service.price,
          ),
    ];
  }

  Widget _morePage() {
    if (_moreView == 1) return _financePage();
    if (_moreView == 4) return ClinicStaffPage(onChanged: _loadLocalData);
    if (_moreView == 5) {
      return ClinicMedicationPage(
        key: ValueKey('$_prescriptionPatientId-$_prescriptionLaunchToken'),
        patients: _patients
            .map((patient) => ClinicPatientOption(patient.id, patient.name))
            .toList(),
        clinician: _activeClinician,
        clinicName: _clinicName,
        initialPatientId: _prescriptionPatientId,
        onChanged: _loadLocalData,
      );
    }
    if (_moreView == 6)
      return ClinicSyncStatusPage(database: _db, onRestored: _loadLocalData);
    if (_moreView == 7) return ClinicProfilePage(onChanged: _loadLocalData);
    if (_moreView == 8) return ClinicMaterialsPage(onChanged: _loadLocalData);
    if (_moreView == 9)
      return DentalLabAccountsPage(
        initialCaseId: _labCaseId,
        onChanged: _loadLocalData,
      );
    if (_moreView == 3) {
      return TreatmentCatalogPage(onChanged: _loadLocalData);
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        _sectionHeading('أدوات العيادة', 'اختر القسم'),
        const SizedBox(height: 12),
        _moreOption(
          'الحسابات والتحصيل',
          'الفواتير والدفعات والديون والمصروفات',
          Icons.account_balance_wallet_outlined,
          () => setState(() => _moreView = 1),
        ),
        _moreOption(
          'قائمة أسعار المعالجات',
          'أضف الأسعار مرة واحدة لتعبئتها تلقائياً عند تسجيل الزيارة',
          Icons.price_change_outlined,
          () => setState(() => _moreView = 3),
        ),
        _moreOption(
          'أطباء العيادة',
          'اختر الطبيب المناوب مرة واحدة ليُسجل تلقائياً في كل العمليات',
          Icons.medical_services_outlined,
          () => setState(() => _moreView = 4),
        ),
        _moreOption(
          'الأدوية والوصفات',
          'إدارة قائمة الأدوية وكتابة وصفة قابلة للطباعة',
          Icons.medication_outlined,
          () => setState(() => _moreView = 5),
        ),
        _moreOption(
          'المزامنة والنسخ الاحتياطي',
          'حالة الربط السحابي وملفات الإعداد المطلوبة',
          Icons.cloud_sync_outlined,
          () => setState(() => _moreView = 6),
        ),
        _moreOption(
          'بيانات العيادة',
          'اسم العيادة ورقم الهاتف والعنوان',
          Icons.business_outlined,
          () => setState(() => _moreView = 7),
        ),
        _moreOption(
          'المشتريات وديون المواد',
          'إدارة الموردين والطلبيات وفواتير الشراء والمخزون والدفعات',
          Icons.inventory_2_outlined,
          () => setState(() => _moreView = 8),
        ),
        _moreOption(
          'حسابات مختبرات الأسنان',
          'قوائم أسعار المختبرات وربط أعمال التركيبات بحساباتها وتسديداتها',
          Icons.biotech_outlined,
          () => setState(() {
            _labCaseId = null;
            _moreView = 9;
          }),
        ),
      ],
    );
  }

  Widget _moreOption(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: const BorderSide(color: Color(0xFFE6ECE8)),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: ClinicPreferences.tint,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: ClinicPreferences.accent),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
      trailing: Icon(Icons.chevron_left, color: ClinicPreferences.accent),
      onTap: onTap,
    ),
  );

  Widget _metricCard(String title, String value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: ClinicPreferences.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE9EFEC)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ClinicPreferences.muted,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: ClinicPreferences.foreground,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _sectionHeading(
    String title,
    String trailing, {
    VoidCallback? onTap,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: ClinicPreferences.foreground,
          ),
        ),
      ),
      if (onTap != null)
        TextButton(onPressed: onTap, child: Text(trailing))
      else
        Flexible(
          child: Text(
            trailing,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: ClinicPreferences.muted,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
    ],
  );

  Widget _emptyCard(IconData icon, String title, String subtitle) => Container(
    margin: const EdgeInsets.only(bottom: 9),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE8EEEB)),
    ),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: ClinicPreferences.tint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: ClinicPreferences.accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.foreground,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(color: ClinicPreferences.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _patientCard(_Patient p, _PatientSummary summary) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 9),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: const BorderSide(color: Color(0xFFE8EEEB)),
    ),
    child: ListTile(
      onTap: () => _patientActions(p),
      leading: CircleAvatar(
        backgroundColor: ClinicPreferences.tint,
        foregroundColor: teal,
        child: Text(p.name.characters.first),
      ),
      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${p.phone}  •  ${summary.visitCount} زيارة'),
          const SizedBox(height: 7),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _patientInfoBadge(
                Icons.account_balance_wallet_outlined,
                'الرصيد ${_money(summary.balance)}',
              ),
              if (summary.nextAppointment case final next?)
                _patientInfoBadge(
                  Icons.event_outlined,
                  'القادم ${_dateOnly(next)}',
                ),
              if (summary.lastVisit case final last?)
                _patientInfoBadge(
                  Icons.history,
                  'آخر زيارة ${_dateOnly(last)}',
                ),
            ],
          ),
        ],
      ),
      trailing: IconButton(
        icon: const Icon(Icons.more_horiz),
        onPressed: () => _patientActions(p),
      ),
    ),
  );

  Widget _appointmentCard(_Appointment a) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 9),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: const BorderSide(color: Color(0xFFE8EEEB)),
    ),
    child: ListTile(
      onTap: () => _showAppointmentDetails(a),
      leading: Container(
        width: 47,
        height: 47,
        decoration: BoxDecoration(
          color: ClinicPreferences.tint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Text(
            _time(a.date),
            style: TextStyle(
              color: ClinicPreferences.accent,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ),
      ),
      title: Text(
        a.patient,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text('${a.reason} • ${a.doctor}\n${_date(a.date)}'),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        onSelected: (v) => _appointmentAction(a, v),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'reminder', child: Text('إرسال تذكير واتساب')),
          PopupMenuItem(
            value: 'confirm',
            child: Text('تأكيد الموعد وإبلاغ المريض'),
          ),
          PopupMenuItem(
            value: 'reschedule',
            child: Text('تأجيل / تغيير الموعد'),
          ),
          PopupMenuItem(value: 'edit', child: Text('تعديل الموعد')),
          PopupMenuItem(value: 'arrived', child: Text('تسجيل الوصول')),
          PopupMenuItem(value: 'completed', child: Text('إكمال الموعد')),
          PopupMenuItem(value: 'cancelled', child: Text('إلغاء الموعد')),
          PopupMenuItem(value: 'delete', child: Text('حذف الموعد')),
        ],
        child: Chip(
          label: Text(a.status, style: const TextStyle(fontSize: 10)),
          backgroundColor: a.status == 'وصل' ? mint : const Color(0xFFF2F4F2),
        ),
      ),
    ),
  );

  void _showAppointmentDetails(_Appointment appointment) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appointment.patient,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: ClinicPreferences.foreground,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(appointment.reason),
                  Text('الطبيب: ${appointment.doctor}'),
                  Text('الموعد: ${_date(appointment.date)}'),
                  Text('الحالة: ${appointment.status}'),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _sendAppointmentMessage(appointment, 'reminder');
                        },
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: const Text('تذكير واتساب'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          if (!await _setAppointmentStatus(appointment, 'مؤكد'))
                            return;
                          if (mounted)
                            _sendAppointmentMessage(appointment, 'confirm');
                        },
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('تأكيد وإبلاغ'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _rescheduleAppointment(appointment);
                        },
                        icon: const Icon(Icons.event_repeat_outlined),
                        label: const Text('تغيير الموعد'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _editAppointment(appointment);
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('تعديل'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _setAppointmentStatus(appointment, 'وصل');
                        },
                        icon: const Icon(Icons.how_to_reg_outlined),
                        label: const Text('تسجيل الوصول'),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          if (mounted) {
                            _openVisitForm(
                              patient: appointment.patient,
                              patientId: appointment.patientId,
                              appointmentId: appointment.id,
                              assignedClinician: appointment.doctor,
                            );
                          }
                        },
                        icon: const Icon(Icons.medical_information_outlined),
                        label: const Text('بدء الزيارة'),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _deleteAppointment(appointment);
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        label: const Text(
                          'حذف الموعد',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _treatmentCard(TreatmentRecord t) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 9),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: const BorderSide(color: Color(0xFFE8EEEB)),
    ),
    child: ListTile(
      onTap: () => _openTreatmentDetails(t),
      leading: CircleAvatar(
        backgroundColor: ClinicPreferences.tint,
        child: Icon(
          Icons.medical_information_outlined,
          color: ClinicPreferences.accent,
        ),
      ),
      title: Text(
        '${t.procedure} • ${t.tooth.isEmpty ? 'بدون سن محدد' : t.tooth}',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        '${t.patient} • ${t.doctor}\nالمتبقي ${_money(t.balance)}',
      ),
      isThreeLine: true,
      trailing: IconButton(
        tooltip: 'إضافة دفعة',
        icon: Icon(Icons.payments_outlined, color: ClinicPreferences.accent),
        onPressed: () => _addPayment(t),
      ),
    ),
  );

  void _openTreatmentDetails(TreatmentRecord treatment) {
    final upcoming =
        _appointments
            .where(
              (appointment) =>
                  appointment.patientId == treatment.patientId &&
                  appointment.doctor == treatment.doctor &&
                  appointment.status != 'ملغي' &&
                  appointment.date.isAfter(DateTime.now()),
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => TreatmentDetailPage(
          treatment: treatment,
          clinicName: _clinicName,
          nextFollowUp: upcoming.firstOrNull?.date,
          onPayment: () => _addPayment(treatment),
          onFollowUp: () => _openAppointmentForm(
            patient: treatment.patient,
            patientId: treatment.patientId,
            initialReason: '${treatment.procedure} · متابعة',
            assignedClinician: treatment.doctor,
          ),
        ),
      ),
    );
  }

  Widget _cashCard(_CashEntry e) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: e.income ? mint : const Color(0xFFFFF3E8),
        child: Icon(
          e.income ? Icons.south_west : Icons.north_east,
          color: e.income ? teal : const Color(0xFFC47B35),
        ),
      ),
      title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text('${e.method} • ${_date(e.date)}'),
      trailing: Text(
        '${e.income ? '+' : '−'} ${_money(e.amount)}',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: e.income ? teal : const Color(0xFFC47B35),
        ),
      ),
    ),
  );

  Widget _patientInfoBadge(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xFFF4F7F5),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: ClinicPreferences.accent),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(fontSize: 10, color: ClinicPreferences.foreground),
        ),
      ],
    ),
  );
  void _patientActions(_Patient p) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.assignment_outlined),
            title: const Text('الملف السريري والتاريخ الطبي'),
            onTap: () {
              Navigator.pop(context);
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PatientClinicalProfilePage(patientId: p.id),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('كشف الحساب الموحد للمريض'),
            subtitle: const Text('العلاجات والحالات التخصصية والرصيد المتبقي'),
            onTap: () {
              Navigator.pop(context);
              _openPatientStatement(p);
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('تعديل ملف المريض'),
            onTap: () {
              Navigator.pop(context);
              _openPatientForm(p);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('حذف ملف المريض'),
            onTap: () {
              Navigator.pop(context);
              _deletePatient(p);
            },
          ),
          ListTile(
            leading: const Icon(Icons.medical_services),
            title: const Text('تسجيل زيارة'),
            onTap: () {
              Navigator.pop(context);
              _openVisitForm(patientId: p.id);
            },
          ),
          ListTile(
            leading: const Icon(Icons.calendar_month),
            title: const Text('حجز موعد'),
            onTap: () {
              Navigator.pop(context);
              _openAppointmentForm(patientId: p.id);
            },
          ),
          ListTile(
            leading: const Icon(Icons.mediation_outlined),
            title: const Text('مخطط الأسنان FDI'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => OdontogramPage(
                    patientId: p.id,
                    patientName: p.name,
                    onStartTreatment: (teeth) =>
                        _openVisitForm(patientId: p.id, initialTeeth: teeth),
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('الصور والأشعة والمرفقات'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => PatientAttachmentsPage(
                    patientId: p.id,
                    patientName: p.name,
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('كتابة وصفة دوائية'),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selected = 5;
                _moreView = 5;
                _prescriptionPatientId = p.id;
                _prescriptionLaunchToken++;
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.health_and_safety),
            title: const Text('حالة تقويم أو زراعة'),
            onTap: () {
              Navigator.pop(context);
              setState(() {
                _selected = 4;
                _specialtyPatientName = p.id;
              });
            },
          ),
        ],
      ),
    ),
  );

  void _openPatientStatement(_Patient patient) {
    final treatments =
        _treatments.where((item) => item.patientId == patient.id).toList()
          ..sort(
            (a, b) => (b.visitedAt ?? DateTime(1970)).compareTo(
              a.visitedAt ?? DateTime(1970),
            ),
          );
    final cases = _cases.where((item) => item.patientId == patient.id).toList();
    final total =
        treatments.fold<int>(
          0,
          (sum, item) => sum + item.total - item.discount,
        ) +
        cases.fold<int>(0, (sum, item) => sum + item.total - item.discount);
    final paid =
        treatments.fold<int>(0, (sum, item) => sum + item.paid) +
        cases.fold<int>(0, (sum, item) => sum + item.paid);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ClinicPreferences.background,
      builder: (sheetContext) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .82,
          maxChildSize: .96,
          builder: (context, scrollController) => ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                'كشف حساب ${patient.name}',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.foreground,
                ),
              ),
              const SizedBox(height: 12),
              Card(
                color: ClinicPreferences.tint,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'إجمالي الاستحقاق: ${_money(total)}',
                        style: const TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'إجمالي المدفوع: ${_money(paid)}',
                        style: TextStyle(color: ClinicPreferences.foreground),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'الرصيد المتبقي: ${_money((total - paid).clamp(0, 1 << 30))}',
                        style: TextStyle(
                          color: ClinicPreferences.foreground,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'العلاجات والزيارات',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.foreground,
                ),
              ),
              if (treatments.isEmpty)
                const ListTile(title: Text('لا توجد زيارات مسجلة')),
              for (final item in treatments)
                Card(
                  child: ListTile(
                    title: Text(item.procedure),
                    subtitle: Text(
                      '${item.visitedAt == null ? 'التاريخ غير محدد' : _date(item.visitedAt!)} · السن ${item.tooth.isEmpty ? 'غير محدد' : item.tooth}\n${item.doctor} · المتبقي ${_money(item.balance)}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _openTreatmentDetails(item);
                    },
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'الحالات التخصصية',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.foreground,
                ),
              ),
              if (cases.isEmpty)
                const ListTile(title: Text('لا توجد حالات تخصصية مسجلة')),
              for (final item in cases)
                Card(
                  child: ListTile(
                    title: Text(item.kind),
                    subtitle: Text(
                      '${item.site.isEmpty ? 'بدون موقع محدد' : item.site}\n${item.phase} · المتبقي ${_money(item.remaining)}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        _selected = 4;
                        _specialtyPatientName = patient.id;
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPatientForm([_Patient? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final saved = await _formDialog(
      existing == null ? 'ملف مريض جديد' : 'تعديل ملف المريض',
      [
        _field(name, 'الاسم الكامل *', Icons.person_outline),
        _field(
          phone,
          'رقم الهاتف (مع رمز الدولة للتواصل عبر WhatsApp)',
          Icons.phone_outlined,
          keyboard: TextInputType.phone,
        ),
      ],
      () => name.text.trim().isNotEmpty && phone.text.trim().isNotEmpty,
    );
    final duplicate = _patients.any(
      (p) =>
          p.id != existing?.id &&
              p.name.trim().toLowerCase() == name.text.trim().toLowerCase() ||
          p.id != existing?.id &&
              p.phone.replaceAll(RegExp(r'\D'), '') ==
                  phone.text.replaceAll(RegExp(r'\D'), ''),
    );
    if (saved == true && mounted && duplicate) {
      _toast(
        'يوجد ملف مريض بالاسم أو رقم الهاتف نفسه. راجع الملف قبل الإضافة.',
      );
      return;
    }
    if (saved == true && mounted) {
      if (existing != null) {
        await (_db.update(
          _db.patients,
        )..where((row) => row.id.equals(existing.id))).write(
          PatientsCompanion(
            fullName: Value(name.text.trim()),
            normalizedName: Value(name.text.trim().toLowerCase()),
            phone: Value(phone.text.trim()),
          ),
        );
        await _loadLocalData();
        _toast('تم تحديث ملف المريض؛ حُدّثت الأسماء المرتبطة بسجلاته.');
        return;
      }
      final id = _uuid.v4();
      final fullName = name.text.trim();
      await _db
          .into(_db.patients)
          .insert(
            PatientsCompanion.insert(
              id: id,
              fullName: fullName,
              normalizedName: fullName.toLowerCase(),
              phone: phone.text.trim(),
              createdAt: DateTime.now(),
            ),
          );
      if (mounted)
        setState(
          () => _patients.add(
            _Patient(id: id, name: fullName, phone: phone.text.trim()),
          ),
        );
    }
  }

  Future<void> _deletePatient(_Patient patient) async {
    final appointment =
        await (_db.select(_db.appointments)
              ..where((row) => row.patientId.equals(patient.id))
              ..limit(1))
            .getSingleOrNull();
    final visit =
        await (_db.select(_db.visits)
              ..where((row) => row.patientId.equals(patient.id))
              ..limit(1))
            .getSingleOrNull();
    final specialtyCase =
        await (_db.select(_db.specialtyCases)
              ..where((row) => row.patientId.equals(patient.id))
              ..limit(1))
            .getSingleOrNull();
    final photo =
        await (_db.select(_db.patientAttachments)
              ..where((row) => row.patientId.equals(patient.id))
              ..limit(1))
            .getSingleOrNull();
    final prescription =
        await (_db.select(_db.prescriptions)
              ..where((row) => row.patientId.equals(patient.id))
              ..limit(1))
            .getSingleOrNull();
    if (appointment != null ||
        visit != null ||
        specialtyCase != null ||
        photo != null ||
        prescription != null) {
      _toast(
        'لا يمكن حذف ملف مرتبط بمواعيد أو زيارات أو وصفات أو صور؛ احتفظ بالسجل الطبي وعدّل بيانات المريض بدلاً من ذلك.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: ClinicPreferences.direction,
        child: AlertDialog(
          title: const Text('حذف ملف المريض؟'),
          content: Text('سيُحذف ملف ${patient.name} نهائياً.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حذف الملف'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    await (_db.delete(
      _db.patients,
    )..where((row) => row.id.equals(patient.id))).go();
    if (mounted)
      setState(() => _patients.removeWhere((row) => row.id == patient.id));
  }

  Future<DateTime?> _openAppointmentForm({
    String? patient,
    String? patientId,
    String? initialReason,
    String? assignedClinician,
  }) async {
    var appointmentClinician = assignedClinician ?? _activeClinician;
    String selectedPatient =
        patientId ??
        _uniquePatientId(patient) ??
        (_patients.isEmpty ? '__new__' : _patients.first.id);
    var addNewPatient = selectedPatient == '__new__';
    String? validationMessage;
    var appointmentStep = 0;
    final newPatientName = TextEditingController();
    final newPatientPhone = TextEditingController();
    final reason = TextEditingController(text: initialReason ?? '');
    DateTime date = DateTime.now().add(const Duration(hours: 1));
    final doctorChoices = <String>{
      appointmentClinician,
      ..._clinicians.map((item) => item.name),
    }.toList();
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => Scaffold(
            backgroundColor: ClinicPreferences.background,
            appBar: AppBar(
              title: const Text('حجز موعد'),
              leading: IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.pop(ctx, false),
                icon: const Icon(Icons.close),
              ),
            ),
            body: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            for (var index = 0; index < 2; index++) ...[
                              Expanded(
                                child: Column(
                                  children: [
                                    Container(
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: index <= appointmentStep
                                            ? teal
                                            : const Color(0xFFE2EAE6),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      index == 0
                                          ? 'المريض والطبيب'
                                          : 'السبب والوقت',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: index == appointmentStep
                                            ? navy
                                            : Colors.black54,
                                        fontWeight: index == appointmentStep
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (index == 0) const SizedBox(width: 8),
                            ],
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (appointmentStep == 0) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'بيانات الموعد',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: selectedPatient,
                            decoration: _decoration('المريض', Icons.person),
                            items: [
                              ..._patients.map(
                                (p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(_patientLabel(p)),
                                ),
                              ),
                              const DropdownMenuItem(
                                value: '__new__',
                                child: Text('مريض جديد · إنشاء ملف سريع'),
                              ),
                            ],
                            onChanged: (v) => refresh(() {
                              selectedPatient = v ?? '__new__';
                              addNewPatient = selectedPatient == '__new__';
                              validationMessage = null;
                            }),
                          ),
                          if (addNewPatient) ...[
                            const SizedBox(height: 10),
                            _field(
                              newPatientName,
                              'اسم المريض *',
                              Icons.person_add_alt_1,
                              onChanged: (_) =>
                                  refresh(() => validationMessage = null),
                            ),
                            const SizedBox(height: 10),
                            _field(
                              newPatientPhone,
                              'رقم الهاتف (اختياري)',
                              Icons.phone_outlined,
                              keyboard: TextInputType.phone,
                            ),
                          ],
                          const SizedBox(height: 9),
                          DropdownButtonFormField<String>(
                            initialValue: appointmentClinician,
                            decoration: _decoration(
                              'الطبيب المعالج *',
                              Icons.person_search_outlined,
                            ),
                            items: doctorChoices
                                .map(
                                  (name) => DropdownMenuItem(
                                    value: name,
                                    child: Text(name),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) => refresh(() {
                              appointmentClinician =
                                  value ?? appointmentClinician;
                              validationMessage = null;
                            }),
                          ),
                          if (appointmentStep == 0 &&
                              validationMessage != null) ...[
                            const SizedBox(height: 8),
                            _validationBanner(validationMessage!),
                          ],
                        ],
                        if (appointmentStep == 1) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'سبب الموعد والوقت',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _field(
                            reason,
                            'سبب الموعد *',
                            Icons.notes,
                            onChanged: (_) =>
                                refresh(() => validationMessage = null),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final d = await _pickBookingDate(
                                ctx,
                                initialDate: date,
                                firstDate: DateTime.now().subtract(
                                  const Duration(days: 365),
                                ),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 3650),
                                ),
                              );
                              if (d == null || !ctx.mounted) return;
                              final t = await showTimePicker(
                                context: ctx,
                                initialTime: TimeOfDay.fromDateTime(date),
                              );
                              if (t != null)
                                refresh(() {
                                  date = DateTime(
                                    d.year,
                                    d.month,
                                    d.day,
                                    t.hour,
                                    t.minute,
                                  );
                                  validationMessage = null;
                                });
                            },
                            icon: const Icon(Icons.schedule),
                            label: Text(_date(date)),
                          ),
                          if (validationMessage != null) ...[
                            const SizedBox(height: 8),
                            _validationBanner(validationMessage!),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء'),
                      ),
                      if (appointmentStep > 0)
                        TextButton(
                          onPressed: () => refresh(() {
                            appointmentStep = 0;
                            validationMessage = null;
                          }),
                          child: const Text('السابق'),
                        ),
                      FilledButton(
                        onPressed: () {
                          final missing = <String>[];
                          if (addNewPatient &&
                              newPatientName.text.trim().isEmpty) {
                            missing.add('اسم المريض');
                          }
                          if (!addNewPatient &&
                              !_patients.any((p) => p.id == selectedPatient)) {
                            missing.add('المريض');
                          }
                          if (appointmentStep == 1 &&
                              reason.text.trim().isEmpty)
                            missing.add('سبب الموعد');
                          if (appointmentStep == 1 &&
                              date.isBefore(DateTime.now()))
                            missing.add('وقت الموعد');
                          if (missing.isNotEmpty) {
                            refresh(
                              () => validationMessage =
                                  'أكمل الحقول المطلوبة: ${missing.join('، ')}',
                            );
                            return;
                          }
                          if (appointmentStep == 0) {
                            refresh(() {
                              appointmentStep = 1;
                              validationMessage = null;
                            });
                            return;
                          }
                          final limitError = _bookingError(date);
                          if (limitError != null) {
                            refresh(() => validationMessage = limitError);
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: Text(
                          appointmentStep == 1 ? 'حفظ الموعد' : 'متابعة',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (result == true && mounted) {
      final overlap = _appointments.any(
        (a) =>
            a.doctor == appointmentClinician &&
            a.status != 'ملغي' &&
            a.date.isBefore(date.add(const Duration(minutes: 30))) &&
            date.isBefore(a.date.add(const Duration(minutes: 30))),
      );
      if (overlap) {
        _toast('يوجد موعد متداخل لهذا الطبيب. اختر وقتًا آخر.');
        return null;
      }
      final enteredName = newPatientName.text.trim();
      final enteredPhone = newPatientPhone.text.trim();
      final matchedPatient = addNewPatient
          ? _patients
                .where(
                  (p) =>
                      enteredPhone.isNotEmpty &&
                      p.phone == enteredPhone &&
                      p.name.toLowerCase() == enteredName.toLowerCase(),
                )
                .firstOrNull
          : _patients.where((p) => p.id == selectedPatient).firstOrNull;
      final patientRow = matchedPatient == null
          ? _Patient(id: _uuid.v4(), name: enteredName, phone: enteredPhone)
          : matchedPatient;
      final isNewPatient = matchedPatient == null;
      final patientName = isNewPatient ? enteredName : patientRow.name;
      final id = _uuid.v4();
      await _db.transaction(() async {
        if (isNewPatient) {
          await _db
              .into(_db.patients)
              .insert(
                PatientsCompanion.insert(
                  id: patientRow.id,
                  fullName: patientName,
                  normalizedName: patientName.toLowerCase(),
                  phone: enteredPhone,
                  createdAt: DateTime.now(),
                ),
              );
        }
        await _db
            .into(_db.appointments)
            .insert(
              AppointmentsCompanion.insert(
                id: id,
                patientId: patientRow.id,
                clinician: appointmentClinician,
                reason: reason.text.trim(),
                startsAt: date,
                endsAt: date.add(const Duration(minutes: 30)),
                createdAt: DateTime.now(),
              ),
            );
      });
      if (mounted)
        setState(() {
          if (isNewPatient) _patients.add(patientRow);
          _appointments.add(
            _Appointment(
              id: id,
              patientId: patientRow.id,
              patient: patientName,
              doctor: appointmentClinician,
              reason: reason.text.trim(),
              date: date,
            ),
          );
        });
      _toast(
        isNewPatient ? 'تم إنشاء ملف المريض وحجز الموعد' : 'تم حجز الموعد',
      );
      return date;
    }
    return null;
  }

  Future<void> _openVisitForm({
    String? patient,
    String? patientId,
    String? appointmentId,
    String? assignedClinician,
    List<String> initialTeeth = const [],
  }) async {
    if (_patients.isEmpty) {
      _toast('أضف ملف المريض أولًا');
      return;
    }
    final catalogRows =
        await (_db.select(_db.treatmentCatalogs)
              ..where((row) => row.isActive.equals(true))
              ..orderBy([(row) => OrderingTerm.asc(row.name)]))
            .get();
    final medicationRows =
        await (_db.select(_db.medications)
              ..where((row) => row.isActive.equals(true))
              ..orderBy([(row) => OrderingTerm.asc(row.name)]))
            .get();
    final clinicalPatients = await _db.select(_db.patients).get();
    final allergiesByName = {
      for (final p in clinicalPatients)
        if (p.allergies?.trim().isNotEmpty == true) p.id: p.allergies!.trim(),
    };
    if (!mounted) return;
    var visitClinician = assignedClinician ?? _activeClinician;
    String selectedPatient =
        patientId ?? _uniquePatientId(patient) ?? _patients.first.id;
    String selectedCatalogId = '__custom__';
    var selectedCatalogPriceMissing = false;
    String? selectedMedicationId;
    final procedure = TextEditingController();
    final unitPrice = TextEditingController();
    final selectedTeeth = <String>{...initialTeeth};
    final visitProcedures = <_VisitProcedure>[];
    int procedureToothCount() =>
        selectedTeeth.isEmpty ? 1 : selectedTeeth.length;
    int currentProcedureAmount() =>
        (int.tryParse(unitPrice.text.trim()) ?? 0) * procedureToothCount();
    int visitGrossAmount() =>
        visitProcedures.fold<int>(0, (sum, item) => sum + item.amount) +
        currentProcedureAmount();
    final dose = TextEditingController(text: medicationDoses.last);
    final prescriptionFrequency = TextEditingController(
      text: 'حسب توجيه الطبيب',
    );
    final prescriptionDuration = TextEditingController(
      text: 'حسب توجيه الطبيب',
    );
    final prescriptionQuantity = TextEditingController();
    final prescriptionInstructions = TextEditingController();
    final prescriptionDrafts = <Map<String, String>>[];
    Map<String, String>? currentPrescription() {
      if (selectedMedicationId == null) return null;
      final med = medicationRows.firstWhere(
        (m) => m.id == selectedMedicationId,
      );
      String orGuidance(String text) =>
          text.trim().isEmpty ? 'حسب توجيه الطبيب' : text.trim();
      return {
        'medication': med.name,
        'strength': med.strength ?? '',
        'dose': orGuidance(dose.text),
        'frequency': orGuidance(prescriptionFrequency.text),
        'duration': orGuidance(prescriptionDuration.text),
        'quantity': prescriptionQuantity.text.trim(),
        'instructions': prescriptionInstructions.text.trim(),
      };
    }

    var printPrescriptionAfterSave = true;
    final discount = TextEditingController(text: '0');
    final paid = TextEditingController(text: '0');
    String? validationMessage;
    String method = 'نقدي';
    var visitStep = 0;
    final doctorChoices = <String>{
      visitClinician,
      ..._clinicians.map((item) => item.name),
    }.toList();
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => Scaffold(
            backgroundColor: ClinicPreferences.background,
            appBar: AppBar(
              title: const Text('تسجيل زيارة'),
              leading: IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.pop(ctx, false),
                icon: const Icon(Icons.close),
              ),
            ),
            body: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            for (var index = 0; index < 3; index++) ...[
                              Expanded(
                                child: Column(
                                  children: [
                                    Container(
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: index <= visitStep
                                            ? teal
                                            : const Color(0xFFE2EAE6),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      [
                                        'المريض والطبيب',
                                        'المعالجة والأسنان',
                                        'الحساب والدفع',
                                      ][index],
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: index == visitStep
                                            ? navy
                                            : Colors.black54,
                                        fontWeight: index == visitStep
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (index < 2) const SizedBox(width: 7),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (visitStep == 0) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'بيانات الزيارة',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: selectedPatient,
                            decoration: _decoration('المريض', Icons.person),
                            items: _patients
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p.id,
                                    child: Text(_patientLabel(p)),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => refresh(() {
                              selectedPatient = v!;
                              validationMessage = null;
                            }),
                          ),
                          if (allergiesByName[selectedPatient]
                              case final allergy?)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Material(
                                color: const Color(0xffffeee3),
                                borderRadius: BorderRadius.circular(12),
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.warning_amber_rounded,
                                    color: Color(0xffa34e18),
                                  ),
                                  title: const Text('حساسيات مسجلة في الملف'),
                                  subtitle: Text(allergy),
                                ),
                              ),
                            ),
                          const SizedBox(height: 9),
                          DropdownButtonFormField<String>(
                            initialValue: visitClinician,
                            decoration: _decoration(
                              'الطبيب المعالج *',
                              Icons.person_search_outlined,
                            ),
                            items: doctorChoices
                                .map(
                                  (name) => DropdownMenuItem(
                                    value: name,
                                    child: Text(name),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) => refresh(() {
                              visitClinician = value ?? visitClinician;
                              validationMessage = null;
                            }),
                          ),
                        ],
                        if (visitStep == 1) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'المعالجة والأسنان',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: selectedCatalogId,
                            decoration: _decoration(
                              'اختر من قائمة الأسعار',
                              Icons.price_change_outlined,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '__custom__',
                                child: Text('إدخال معالجة يدوياً'),
                              ),
                              ...catalogRows.map(
                                (row) => DropdownMenuItem(
                                  value: row.id,
                                  child: Text(
                                    row.price > 0
                                        ? '${row.name} · ${row.price} د.ع'
                                        : '${row.name} · يحتاج تحديد السعر',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (id) => refresh(() {
                              validationMessage = null;
                              selectedCatalogId = id ?? '__custom__';
                              final selected = catalogRows
                                  .where((row) => row.id == selectedCatalogId)
                                  .firstOrNull;
                              selectedCatalogPriceMissing =
                                  selected != null && selected.price <= 0;
                              if (selected != null) {
                                procedure.text = selected.name;
                                unitPrice.text = selected.price > 0
                                    ? selected.price.toString()
                                    : '';
                              } else if (selectedCatalogId == '__custom__') {
                                procedure.clear();
                                unitPrice.clear();
                              }
                            }),
                          ),
                          if (selectedCatalogPriceMissing)
                            Padding(
                              padding: EdgeInsets.only(top: 5),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  'أدخل سعر السن الواحد؛ يمكنك حفظه لاحقاً في قائمة الأسعار.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: ClinicPreferences.accent,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          _field(
                            procedure,
                            'اسم المعالجة *',
                            Icons.healing,
                            onChanged: (_) =>
                                refresh(() => validationMessage = null),
                          ),
                          const SizedBox(height: 9),
                          _toothPickerField(selectedTeeth, refresh),
                          const SizedBox(height: 9),
                          DropdownButtonFormField<String>(
                            key: ValueKey('visit-med-$selectedMedicationId'),
                            initialValue: selectedMedicationId,
                            decoration: _decoration(
                              'اختر دواءً معرفاً (اختياري)',
                              Icons.medication_outlined,
                            ),
                            items: [
                              const DropdownMenuItem<String>(
                                value: null,
                                child: Text('بدون دواء'),
                              ),
                              ...medicationRows.map(
                                (med) => DropdownMenuItem(
                                  value: med.id,
                                  child: Text(
                                    '${med.name}${med.strength?.isNotEmpty == true ? ' · ${med.strength}' : ''}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (value) =>
                                refresh(() => selectedMedicationId = value),
                          ),
                          const SizedBox(height: 9),
                          TextField(
                            controller: dose,
                            maxLines: 2,
                            decoration: _decoration(
                              'الجرعة أو ملاحظات العلاج (اختياري)',
                              Icons.medication_outlined,
                            ),
                          ),
                          if (selectedMedicationId != null) ...[
                            const SizedBox(height: 9),
                            TextField(
                              controller: prescriptionFrequency,
                              decoration: _decoration(
                                'عدد المرات / التكرار',
                                Icons.schedule,
                              ),
                            ),
                            const SizedBox(height: 9),
                            TextField(
                              controller: prescriptionDuration,
                              decoration: _decoration(
                                'مدة الاستخدام',
                                Icons.timelapse,
                              ),
                            ),
                            const SizedBox(height: 9),
                            TextField(
                              controller: prescriptionQuantity,
                              decoration: _decoration(
                                'الكمية (اختياري)',
                                Icons.inventory_2_outlined,
                              ),
                            ),
                            const SizedBox(height: 9),
                            TextField(
                              controller: prescriptionInstructions,
                              maxLines: 2,
                              decoration: _decoration(
                                'تعليمات للمريض (اختياري)',
                                Icons.notes,
                              ),
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: printPrescriptionAfterSave,
                              title: const Text('طباعة الوصفة بعد حفظ الزيارة'),
                              controlAffinity: ListTileControlAffinity.leading,
                              onChanged: (value) => refresh(
                                () =>
                                    printPrescriptionAfterSave = value ?? true,
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () {
                                final draft = currentPrescription();
                                if (draft == null) return;
                                refresh(() {
                                  prescriptionDrafts.add(draft);
                                  selectedMedicationId = null;
                                  dose.text = medicationDoses.last;
                                  prescriptionFrequency.text =
                                      'حسب توجيه الطبيب';
                                  prescriptionDuration.text =
                                      'حسب توجيه الطبيب';
                                  prescriptionQuantity.clear();
                                  prescriptionInstructions.clear();
                                });
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('إضافة دواء آخر للوصفة'),
                            ),
                          ],
                          for (final draft in prescriptionDrafts)
                            ListTile(
                              dense: true,
                              title: Text(
                                '${draft['medication']} · ${draft['strength']}',
                              ),
                              trailing: IconButton(
                                tooltip: 'إزالة الدواء',
                                icon: const Icon(Icons.close),
                                onPressed: () => refresh(
                                  () => prescriptionDrafts.remove(draft),
                                ),
                              ),
                            ),
                          const SizedBox(height: 9),
                          TextField(
                            controller: unitPrice,
                            keyboardType: TextInputType.number,
                            onChanged: (_) =>
                                refresh(() => validationMessage = null),
                            decoration: _decoration(
                              'سعر السن الواحد بالدينار *',
                              Icons.payments_outlined,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'الحساب: ${selectedTeeth.isEmpty ? 1 : selectedTeeth.length} سن × ${_money(int.tryParse(unitPrice.text) ?? 0)} = ${_money((int.tryParse(unitPrice.text) ?? 0) * (selectedTeeth.isEmpty ? 1 : selectedTeeth.length))}',
                              style: TextStyle(
                                color: ClinicPreferences.accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              final amount = currentProcedureAmount();
                              if (procedure.text.trim().isEmpty ||
                                  amount <= 0) {
                                refresh(
                                  () => validationMessage =
                                      'اختر معالجة وحدد سعرها قبل إضافتها.',
                                );
                                return;
                              }
                              refresh(() {
                                visitProcedures.add(
                                  _VisitProcedure(
                                    code: selectedCatalogId == '__custom__'
                                        ? null
                                        : selectedCatalogId,
                                    name: procedure.text.trim(),
                                    unitPrice: int.parse(unitPrice.text.trim()),
                                    teeth: (selectedTeeth.toList()..sort())
                                        .join(', '),
                                    amount: amount,
                                  ),
                                );
                                procedure.clear();
                                unitPrice.clear();
                                selectedCatalogId = '__custom__';
                                selectedCatalogPriceMissing = false;
                                validationMessage = null;
                              });
                            },
                            icon: const Icon(Icons.add),
                            label: const Text('إضافة علاج آخر للزيارة'),
                          ),
                          if (visitProcedures.isNotEmpty) ...[
                            for (var i = 0; i < visitProcedures.length; i++)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(visitProcedures[i].name),
                                subtitle: Text(
                                  '${visitProcedures[i].teeth.isEmpty ? 'بدون تحديد سن' : visitProcedures[i].teeth} · ${_money(visitProcedures[i].amount)}',
                                ),
                                trailing: IconButton(
                                  tooltip: 'حذف من الزيارة',
                                  onPressed: () => refresh(
                                    () => visitProcedures.removeAt(i),
                                  ),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              ),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'إجمالي العلاجات: ${_money(visitGrossAmount())}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                          ),
                        ],
                        if (visitStep == 2) ...[
                          const SizedBox(height: 9),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'الخصم والتسديد',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: discount,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) =>
                                      refresh(() => validationMessage = null),
                                  decoration: _decoration(
                                    'الخصم',
                                    Icons.discount_outlined,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: paid,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) =>
                                      refresh(() => validationMessage = null),
                                  decoration: _decoration(
                                    'المدفوع',
                                    Icons.price_check,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 9),
                          DropdownButtonFormField<String>(
                            initialValue: method,
                            decoration: _decoration(
                              'طريقة التسديد',
                              Icons.account_balance_wallet_outlined,
                            ),
                            items: const ['نقدي', 'آجل', 'أقساط']
                                .map(
                                  (x) => DropdownMenuItem(
                                    value: x,
                                    child: Text(x),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => refresh(() {
                              method = v!;
                              validationMessage = null;
                            }),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: ClinicPreferences.tint,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              'الإجمالي ${_money(visitGrossAmount())}  ·  الخصم ${_money(int.tryParse(discount.text) ?? 0)}  ·  المتبقي ${_money((visitGrossAmount() - (int.tryParse(discount.text) ?? 0) - (int.tryParse(paid.text) ?? 0)).clamp(0, 1 << 30))}',
                              style: TextStyle(
                                color: ClinicPreferences.foreground,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                        if (validationMessage != null) ...[
                          const SizedBox(height: 8),
                          _validationBanner(validationMessage!),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء'),
                      ),
                      if (visitStep > 0)
                        TextButton(
                          onPressed: () => refresh(() {
                            visitStep--;
                            validationMessage = null;
                          }),
                          child: const Text('السابق'),
                        ),
                      FilledButton(
                        onPressed: () {
                          if (visitStep < 2) {
                            if (visitStep == 0 &&
                                selectedPatient.trim().isEmpty) {
                              refresh(
                                () => validationMessage =
                                    'اختر المريض قبل الانتقال للخطوة التالية.',
                              );
                              return;
                            }
                            if (visitStep == 1) {
                              if (procedure.text.trim().isEmpty &&
                                  visitProcedures.isEmpty) {
                                refresh(
                                  () => validationMessage =
                                      'أدخل اسم المعالجة أو اخترها من القائمة.',
                                );
                                return;
                              }
                              if (procedure.text.trim().isNotEmpty &&
                                  (int.tryParse(unitPrice.text.trim()) ?? 0) <=
                                      0) {
                                refresh(
                                  () => validationMessage =
                                      'أدخل سعر المعالجة قبل متابعة الحساب.',
                                );
                                return;
                              }
                            }
                            refresh(() {
                              visitStep++;
                              validationMessage = null;
                            });
                            return;
                          }
                          final unit = int.tryParse(unitPrice.text.trim()) ?? 0;
                          final amount = visitGrossAmount();
                          final parsedDiscount = int.tryParse(
                            discount.text.trim(),
                          );
                          final parsedPayment = int.tryParse(paid.text.trim());
                          final disc = parsedDiscount ?? 0;
                          final payment = parsedPayment ?? 0;
                          final missing = <String>[];
                          if (procedure.text.trim().isEmpty &&
                              visitProcedures.isEmpty)
                            missing.add('المعالجة');
                          if (unit <= 0 && visitProcedures.isEmpty)
                            missing.add('سعر السن الواحد');
                          if (parsedDiscount == null) missing.add('صيغة الخصم');
                          if (disc < 0 || disc > amount) missing.add('الخصم');
                          if (parsedPayment == null)
                            missing.add('صيغة المبلغ المدفوع');
                          if (payment < 0 || payment > amount - disc)
                            missing.add('المدفوع');
                          if (missing.isNotEmpty) {
                            refresh(
                              () => validationMessage =
                                  'لا يمكن حفظ الزيارة. تحقق من: ${missing.join('، ')}',
                            );
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: Text(visitStep == 2 ? 'حفظ الزيارة' : 'متابعة'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (result != true || !mounted) return;
    final finalProcedures = [...visitProcedures];
    if (procedure.text.trim().isNotEmpty &&
        (int.tryParse(unitPrice.text.trim()) ?? 0) > 0) {
      finalProcedures.add(
        _VisitProcedure(
          code: selectedCatalogId == '__custom__' ? null : selectedCatalogId,
          name: procedure.text.trim(),
          unitPrice: int.parse(unitPrice.text.trim()),
          teeth: (selectedTeeth.toList()..sort()).join(', '),
          amount: currentProcedureAmount(),
        ),
      );
    }
    final totalAmount = finalProcedures.fold<int>(
      0,
      (sum, item) => sum + item.amount,
    );
    final prescriptions = [
      ...prescriptionDrafts,
      if (currentPrescription() case final draft?) draft,
    ];
    final now = DateTime.now();
    final record = TreatmentRecord(
      patient: _patients.firstWhere((p) => p.id == selectedPatient).name,
      patientId: selectedPatient,
      procedure: finalProcedures.map((item) => item.name).join('، '),
      tooth: finalProcedures
          .map((item) => item.teeth)
          .where((value) => value.isNotEmpty)
          .join('؛ '),
      surfaces: '',
      doctor: visitClinician,
      dose: _visitMedicationText(
        medicationRows,
        selectedMedicationId,
        dose.text,
      ),
      total: totalAmount,
      discount: int.tryParse(discount.text) ?? 0,
      paid: int.tryParse(paid.text) ?? 0,
      paymentMethod: method,
      visitedAt: now,
    );
    final patientRow = _patients.firstWhere((p) => p.id == selectedPatient);
    final visitId = _uuid.v4();
    final invoiceId = _uuid.v4();
    final netAmount = record.total - record.discount;
    try {
      await _db.transaction(() async {
        if (appointmentId != null) {
          final existing = await (_db.select(
            _db.visits,
          )..where((v) => v.appointmentId.equals(appointmentId))).get();
          if (existing.isNotEmpty) {
            throw StateError('توجد زيارة مسجلة لهذا الموعد بالفعل.');
          }
          await (_db.update(_db.appointments)
                ..where((a) => a.id.equals(appointmentId)))
              .write(const AppointmentsCompanion(status: Value('completed')));
        }
        await _db
            .into(_db.visits)
            .insert(
              VisitsCompanion.insert(
                id: visitId,
                patientId: patientRow.id,
                appointmentId: Value(appointmentId),
                clinician: record.doctor,
                visitedAt: now,
                createdAt: now,
              ),
            );
        for (var index = 0; index < finalProcedures.length; index++) {
          final item = finalProcedures[index];
          await _db
              .into(_db.procedures)
              .insert(
                ProceduresCompanion.insert(
                  id: _uuid.v4(),
                  visitId: visitId,
                  code: Value(item.code),
                  name: item.name,
                  tooth: Value(item.teeth.isEmpty ? null : item.teeth),
                  surfaces: const Value(''),
                  material: Value(record.dose.isEmpty ? null : record.dose),
                  grossAmount: Value(item.amount),
                  discount: Value(index == 0 ? record.discount : 0),
                  createdAt: now,
                ),
              );
        }
        await _db
            .into(_db.invoices)
            .insert(
              InvoicesCompanion.insert(
                id: invoiceId,
                patientId: patientRow.id,
                visitId: Value(visitId),
                grossAmount: record.total,
                discount: Value(record.discount),
                netAmount: netAmount,
                createdAt: now,
              ),
            );
        if (record.paid > 0) {
          await _db
              .into(_db.payments)
              .insert(
                PaymentsCompanion.insert(
                  id: _uuid.v4(),
                  invoiceId: invoiceId,
                  amount: record.paid,
                  method: method,
                  paidAt: now,
                  createdAt: now,
                ),
              );
          await _db
              .into(_db.cashTransactions)
              .insert(
                CashTransactionsCompanion.insert(
                  id: _uuid.v4(),
                  kind: 'receipt',
                  category: 'patient_payment',
                  description: 'دفعة ${record.procedure} — ${record.patient}',
                  amount: record.paid,
                  method: method,
                  occurredAt: now,
                  createdAt: now,
                ),
              );
        }
        for (final prescription in prescriptions) {
          await _db
              .into(_db.prescriptions)
              .insert(
                PrescriptionsCompanion.insert(
                  id: _uuid.v4(),
                  patientId: patientRow.id,
                  visitId: Value(visitId),
                  clinician: visitClinician,
                  medicationName: prescription['medication']!,
                  strength: Value(prescription['strength']),
                  dose: prescription['dose']!,
                  frequency: prescription['frequency']!,
                  duration: prescription['duration']!,
                  quantity: Value(
                    prescription['quantity']!.isEmpty
                        ? null
                        : prescription['quantity'],
                  ),
                  instructions: Value(
                    prescription['instructions']!.isEmpty
                        ? null
                        : prescription['instructions'],
                  ),
                  createdAt: now,
                ),
              );
        }
      });
    } on StateError catch (error) {
      if (mounted) _toast(error.message.toString());
      return;
    } catch (_) {
      if (mounted) _toast('تعذر حفظ الزيارة. حاول مرة أخرى.');
      return;
    }
    if (!mounted) return;
    if (prescriptions.isNotEmpty && printPrescriptionAfterSave) {
      try {
        await MobileClinicBridge.printPrescription({
          'clinic': _clinicName,
          'patient': record.patient,
          'clinician': visitClinician,
          'date': _date(now),
          ...prescriptions.first,
          'items': jsonEncode(prescriptions),
        });
      } on PlatformException catch (error) {
        _toast('حُفظت الزيارة والوصفة، وتعذرت الطباعة: ${error.message ?? ''}');
      } on MissingPluginException {
        _toast('حُفظت الزيارة والوصفة. الطباعة متاحة في نسخة Android.');
      }
    }
    setState(() {
      _treatments.add(record);
      _invoiceForTreatment[record] = invoiceId;
      if (record.paid > 0)
        _cash.add(
          _CashEntry(
            id: _uuid.v4(),
            title: 'دفعة ${record.procedure} — ${record.patient}',
            amount: record.paid,
            income: true,
            method: method,
            date: now,
          ),
        );
    });
    if (appointmentId != null) {
      final appointment = _appointments
          .where((item) => item.id == appointmentId)
          .firstOrNull;
      if (appointment != null && mounted)
        setState(() => appointment.status = 'مكتمل');
    }
  }

  Widget _toothPickerField(Set<String> teeth, StateSetter refresh) => Material(
    color: ClinicPreferences.surface,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final selected = await _chooseTeeth(initial: teeth.toList());
        if (selected == null) return;
        refresh(() {
          teeth
            ..clear()
            ..addAll(selected);
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2EAE6)),
        ),
        child: Row(
          children: [
            Icon(Icons.mediation_outlined, color: ClinicPreferences.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    teeth.isEmpty
                        ? 'اختر الأسنان من المخطط'
                        : '${teeth.length} أسنان محددة',
                    style: TextStyle(
                      fontSize: 11,
                      color: ClinicPreferences.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    teeth.isEmpty
                        ? 'مخطط دائم أو لبني بنظام FDI'
                        : 'FDI  ${(teeth.toList()..sort()).join('، ')}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: ClinicPreferences.foreground,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_left, color: ClinicPreferences.accent),
          ],
        ),
      ),
    ),
  );

  Future<List<String>?> _chooseTeeth({List<String> initial = const []}) =>
      Navigator.of(context).push<List<String>>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => _ToothPickerSheet(initialTeeth: initial),
        ),
      );

  Future<void> _addPayment(TreatmentRecord t) async {
    final amount = TextEditingController();
    final ok = await _formDialog(
      'إضافة دفعة إلى ${t.patient}',
      [
        _field(
          amount,
          'المبلغ (المتبقي ${t.balance})',
          Icons.payments_outlined,
          keyboard: TextInputType.number,
        ),
      ],
      () {
        final n = int.tryParse(amount.text) ?? 0;
        return n > 0 && n <= t.balance;
      },
    );
    if (ok != true || !mounted) return;
    final value = int.parse(amount.text);
    final invoiceId = _invoiceForTreatment[t];
    if (invoiceId == null) {
      _toast('لا يمكن ربط الدفعة بفاتورة هذه الزيارة.');
      return;
    }
    final now = DateTime.now();
    try {
      await _db.transaction(() async {
        await _db.requireInvoiceBalance(invoiceId, value);
        await _db
            .into(_db.payments)
            .insert(
              PaymentsCompanion.insert(
                id: _uuid.v4(),
                invoiceId: invoiceId,
                amount: value,
                method: t.paymentMethod,
                paidAt: now,
                createdAt: now,
              ),
            );
        await _db
            .into(_db.cashTransactions)
            .insert(
              CashTransactionsCompanion.insert(
                id: _uuid.v4(),
                kind: 'receipt',
                category: 'patient_payment',
                description: 'دفعة معالجة — ${t.patient}',
                amount: value,
                method: t.paymentMethod,
                occurredAt: now,
                createdAt: now,
              ),
            );
      });
    } on StateError catch (error) {
      _toast(error.message.toString());
      return;
    }
    if (!mounted) return;
    setState(() {
      t.paid += value;
      _cash.add(
        _CashEntry(
          id: _uuid.v4(),
          title: 'دفعة معالجة — ${t.patient}',
          amount: value,
          income: true,
          method: t.paymentMethod,
          date: now,
        ),
      );
    });
  }

  Future<void> _openCashForm() async {
    final title = TextEditingController();
    final amount = TextEditingController();
    final availableCash = await _db.availableCashBalance();
    bool income = true;
    String method = 'نقدي';
    DateTime occurredAt = DateTime.now();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('تسجيل حركة مالية'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(title, 'الوصف / الفئة', Icons.notes),
              const SizedBox(height: 10),
              _field(
                amount,
                'المبلغ بالدينار',
                Icons.payments,
                keyboard: TextInputType.number,
              ),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.calendar_month_outlined,
                  color: ClinicPreferences.accent,
                ),
                title: const Text('تاريخ الحركة'),
                subtitle: Text(_dateOnly(occurredAt)),
                onTap: () async {
                  final selected = await showDatePicker(
                    context: ctx,
                    locale: ClinicPreferences.language.value,
                    initialDate: occurredAt,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (selected != null) {
                    refresh(
                      () => occurredAt = DateTime(
                        selected.year,
                        selected.month,
                        selected.day,
                        occurredAt.hour,
                        occurredAt.minute,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<bool>(
                initialValue: income,
                decoration: _decoration('نوع الحركة', Icons.swap_vert),
                items: const [
                  DropdownMenuItem(value: true, child: Text('قبض / وارد')),
                  DropdownMenuItem(value: false, child: Text('مصروف / سحب')),
                ],
                onChanged: (v) => refresh(() => income = v!),
              ),
              if (!income) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'الرصيد المتاح للصرف: ${_money(availableCash < 0 ? 0 : availableCash)}',
                    style: TextStyle(
                      color: ClinicPreferences.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: _decoration('وسيلة الدفع', Icons.account_balance),
                items: const ['نقدي', 'مصرفي', 'إلكتروني', 'آجل']
                    .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                    .toList(),
                onChanged: (v) => refresh(() => method = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty ||
                    (int.tryParse(amount.text.trim()) ?? 0) <= 0) {
                  _toast('أدخل وصف الحركة ومبلغاً أكبر من صفر.');
                  return;
                }
                final entered = int.parse(amount.text.trim());
                if (!income && method != 'آجل' && entered > availableCash) {
                  _toast(
                    'المبلغ يتجاوز الرصيد المتاح للصرف (${_money(availableCash < 0 ? 0 : availableCash)}).',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('تسجيل'),
            ),
          ],
        ),
      ),
    );
    if (result == true && mounted) {
      final now = DateTime.now();
      final id = _uuid.v4();
      final value = int.parse(amount.text);
      try {
        await _db.transaction(() async {
          if (!income && method != 'آجل') {
            await _db.requireAvailableCash(value);
          }
          await _db
              .into(_db.cashTransactions)
              .insert(
                CashTransactionsCompanion.insert(
                  id: id,
                  kind: income ? 'receipt' : 'expense',
                  category: 'manual',
                  description: title.text.trim(),
                  amount: value,
                  method: method,
                  occurredAt: occurredAt,
                  createdAt: now,
                ),
              );
        });
      } on StateError catch (error) {
        _toast(error.message.toString());
        return;
      }
      if (mounted)
        setState(
          () => _cash.add(
            _CashEntry(
              id: id,
              title: title.text.trim(),
              amount: value,
              income: income,
              method: method,
              date: occurredAt,
            ),
          ),
        );
    }
  }

  Future<bool?> _formDialog(
    String title,
    List<Widget> fields,
    bool Function() valid,
  ) => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: fields),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () {
            if (!valid()) {
              _toast('أكمل الحقول المطلوبة وتحقق من المبلغ المدخل.');
              return;
            }
            Navigator.pop(ctx, true);
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    ValueChanged<String>? onChanged,
  }) => TextField(
    controller: controller,
    keyboardType: keyboard,
    onChanged: onChanged,
    decoration: _decoration(label, icon),
  );

  Widget _searchField(String hint, ValueChanged<String> onChanged) => TextField(
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: Icon(Icons.search, color: ClinicPreferences.accent),
      filled: true,
      fillColor: ClinicPreferences.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
  );

  Iterable<BookingEntry> get _bookingEntries =>
      _appointments.map((a) => BookingEntry(a.id, a.date, a.status));

  String? _bookingError(
    DateTime date, {
    String? excludeId,
    String status = 'محجوز',
  }) => bookingLimitError(
    date: date,
    entries: _bookingEntries,
    limits: BookingSettings.limits.value,
    now: DateTime.now(),
    excludeId: excludeId,
    status: status,
  );

  Future<DateTime?> _pickBookingDate(
    BuildContext ctx, {
    required DateTime initialDate,
    required DateTime firstDate,
    required DateTime lastDate,
  }) => showAppointmentCalendar(
    ctx,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    counts: bookingCounts(_bookingEntries),
    dailyLimit: BookingSettings.limits.value.daily,
  );

  Future<void> _chooseAppointmentFilterDay() async {
    final today = DateTime.now();
    final date = await _pickBookingDate(
      context,
      initialDate: _appointmentDayFilter ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 5),
    );
    if (date != null && mounted) setState(() => _appointmentDayFilter = date);
  }

  Widget _validationBanner(String message) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFFFECE7),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      message,
      style: const TextStyle(color: Color(0xFF9D4037), fontSize: 12),
    ),
  );

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: ClinicPreferences.accent),
    filled: true,
    fillColor: const Color(0xFFF7F9F7),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );
  String _visitMedicationText(
    List<Medication> medications,
    String? medicationId,
    String directions,
  ) {
    final medication = medications
        .where((m) => m.id == medicationId)
        .firstOrNull;
    final cleanDirections = directions.trim();
    if (medication == null) return cleanDirections;
    return cleanDirections.isEmpty
        ? medication.name
        : '${medication.name} · $cleanDirections';
  }

  String _money(int amount) =>
      '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} د.ع';
  String _time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  String _date(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')} • ${_time(d)}';
  String _dateOnly(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
  );

  String? _uniquePatientId(String? name) {
    if (name == null) return null;
    final matches = _patients.where((p) => p.name == name).toList();
    return matches.length == 1 ? matches.single.id : null;
  }

  String _patientLabel(_Patient p) =>
      '${p.name} · ${p.phone.isEmpty ? p.id.substring(0, p.id.length < 8 ? p.id.length : 8) : p.phone}';

  Future<void> _scheduleFromCase(
    String patient,
    String date,
    String reason,
    String doctor,
  ) async {
    final d = _parseClinicDate(date);
    if (d == null) {
      _toast('حُفظت الحالة ولم يُحجز الموعد. اختر تاريخ متابعة صالحاً.');
      return;
    }
    final patientRow =
        _patients.where((p) => p.id == patient).firstOrNull ??
        _patients.where((p) => p.id == _uniquePatientId(patient)).firstOrNull;
    if (patientRow == null) {
      _toast('تعذر تحديد ملف المريض لحجز المتابعة.');
      return;
    }
    if (_appointments.any(
      (a) =>
          a.patientId == patientRow.id &&
          a.date == d &&
          a.reason == reason &&
          a.status != 'ملغي',
    ))
      return;
    final limitError = _bookingError(d);
    if (limitError != null) {
      _toast('حُفظت الحالة. $limitError');
      return;
    }
    final overlap = _appointments.any(
      (a) =>
          a.doctor == doctor &&
          a.status != 'ملغي' &&
          a.date.isBefore(d.add(const Duration(minutes: 30))) &&
          d.isBefore(a.date.add(const Duration(minutes: 30))),
    );
    if (overlap) {
      _toast('موعد المتابعة يتداخل مع موعد آخر لهذا الطبيب.');
      return;
    }
    final id = _uuid.v4();
    try {
      await _db
          .into(_db.appointments)
          .insert(
            AppointmentsCompanion.insert(
              id: id,
              patientId: patientRow.id,
              clinician: doctor,
              reason: reason,
              startsAt: d,
              endsAt: d.add(const Duration(minutes: 30)),
              createdAt: DateTime.now(),
            ),
          );
      if (!mounted) return;
      setState(
        () => _appointments.add(
          _Appointment(
            id: id,
            patientId: patientRow.id,
            patient: patientRow.name,
            date: d,
            reason: reason,
            doctor: doctor,
          ),
        ),
      );
      _toast('تمت إضافة الموعد إلى جدول العيادة');
    } catch (_) {
      if (mounted)
        _toast('حُفظت الحالة وتعذر حجز المتابعة. أضف الموعد من جدول العيادة.');
    }
  }

  String _appointmentStatus(String status) => switch (status) {
    'confirmed' => 'مؤكد',
    'arrived' => 'وصل',
    'waiting' => 'بانتظار الطبيب',
    'in_treatment' => 'قيد العلاج',
    'completed' => 'مكتمل',
    'cancelled' => 'ملغي',
    'no_show' => 'لم يحضر',
    _ => 'محجوز',
  };

  Future<bool> _setAppointmentStatus(
    _Appointment appointment,
    String value,
  ) async {
    if (appointment.status == 'ملغي' || appointment.status == 'لم يحضر') {
      final error = _bookingError(
        appointment.date,
        excludeId: appointment.id,
        status: value,
      );
      if (error != null) {
        _toast(error);
        return false;
      }
    }
    final encoded = switch (value) {
      'مؤكد' => 'confirmed',
      'وصل' => 'arrived',
      'قيد العلاج' => 'in_treatment',
      'مكتمل' => 'completed',
      'ملغي' => 'cancelled',
      _ => 'scheduled',
    };
    await (_db.update(_db.appointments)
          ..where((a) => a.id.equals(appointment.id)))
        .write(AppointmentsCompanion(status: Value(encoded)));
    if (mounted) setState(() => appointment.status = value);
    return true;
  }

  Future<void> _persistCase(SpecialtyCase record) async {
    final id = record.patientId ?? _uniquePatientId(record.patient);
    final patient = _patients.where((p) => p.id == id).firstOrNull;
    if (patient == null) throw StateError('Patient not found');
    final now = DateTime.now();
    final caseId = _uuid.v4();
    final invoiceId = _uuid.v4();
    final next = _parseClinicDate(record.nextVisit);
    await _db.transaction(() async {
      await _db
          .into(_db.specialtyCases)
          .insert(
            SpecialtyCasesCompanion.insert(
              id: caseId,
              patientId: patient.id,
              kind: record.kind,
              site: record.site,
              clinician: record.doctor,
              phase: record.phase,
              clinicalData: Value(jsonEncode(record.details)),
              invoiceId: Value(invoiceId),
              totalAmount: Value(record.total),
              discountAmount: Value(record.discount),
              openedAt: now,
              nextVisitAt: Value(next),
              createdAt: now,
            ),
          );
      final labId = record.details['_lab_id'];
      final labServiceId = record.details['_lab_service_id'];
      final labCost = int.tryParse(record.details['تكلفة المختبر'] ?? '') ?? 0;
      if (record.kind == 'تركيبات الأسنان' &&
          labId != null &&
          labId.isNotEmpty &&
          labServiceId != null &&
          labServiceId.isNotEmpty) {
        await _db
            .into(_db.caseLabJobs)
            .insert(
              CaseLabJobsCompanion.insert(
                id: _uuid.v4(),
                caseId: caseId,
                laboratoryId: labId,
                serviceId: Value(labServiceId),
                description:
                    '${record.details['نوع التركيبة'] ?? 'تركيبة'} · ${record.details['الأسنان'] ?? record.site}',
                cost: labCost,
                status: const Value('جديد'),
                orderedAt: now,
                createdAt: now,
              ),
            );
      }
      await _db
          .into(_db.invoices)
          .insert(
            InvoicesCompanion.insert(
              id: invoiceId,
              patientId: patient.id,
              grossAmount: record.total,
              discount: Value(record.discount),
              netAmount: record.total - record.discount,
              createdAt: now,
            ),
          );
      final event = record.events.lastOrNull;
      if (event != null) {
        await _db
            .into(_db.caseEvents)
            .insert(
              CaseEventsCompanion.insert(
                id: _uuid.v4(),
                caseId: caseId,
                title: event.title,
                details: event.details,
                occurredAt: now,
                author: record.doctor,
                createdAt: now,
              ),
            );
      }
      if (record.paid > 0) {
        await _db
            .into(_db.payments)
            .insert(
              PaymentsCompanion.insert(
                id: _uuid.v4(),
                invoiceId: invoiceId,
                amount: record.paid,
                method: 'نقدي',
                paidAt: now,
                createdAt: now,
              ),
            );
        await _db
            .into(_db.cashTransactions)
            .insert(
              CashTransactionsCompanion.insert(
                id: _uuid.v4(),
                kind: 'receipt',
                category: 'patient_payment',
                description: 'دفعة أولى — ${record.kind} · ${record.patient}',
                amount: record.paid,
                method: 'نقدي',
                occurredAt: now,
                createdAt: now,
              ),
            );
      }
    });
    _idForCase[record] = caseId;
    _invoiceForCase[record] = invoiceId;
    if (record.paid > 0 && mounted) {
      setState(
        () => _cash.add(
          _CashEntry(
            id: _uuid.v4(),
            title: 'دفعة أولى — ${record.kind} · ${record.patient}',
            amount: record.paid,
            income: true,
            method: 'نقدي',
            date: now,
          ),
        ),
      );
    }
  }

  Future<void> _persistCaseChange(SpecialtyCase record, CaseEvent event) async {
    final id = _idForCase[record];
    if (id == null) return;
    final now = DateTime.now();
    await _db.transaction(() async {
      await (_db.update(
        _db.specialtyCases,
      )..where((c) => c.id.equals(id))).write(
        SpecialtyCasesCompanion(
          phase: Value(record.phase),
          nextVisitAt: Value(_parseClinicDate(record.nextVisit)),
        ),
      );
      await _db
          .into(_db.caseEvents)
          .insert(
            CaseEventsCompanion.insert(
              id: _uuid.v4(),
              caseId: id,
              title: event.title,
              details: event.details,
              occurredAt: now,
              author: record.doctor,
              createdAt: now,
            ),
          );
    });
  }

  Future<void> _persistCasePayment(
    SpecialtyCase record,
    int amount,
    String method,
  ) async {
    final caseId = _idForCase[record];
    final invoiceId = _invoiceForCase[record];
    if (caseId == null || invoiceId == null) {
      throw StateError('تعذر ربط الدفعة بالحالة.');
    }
    final now = DateTime.now();
    final event = record.events.lastOrNull;
    await _db.transaction(() async {
      await _db.requireInvoiceBalance(invoiceId, amount);
      await _db
          .into(_db.payments)
          .insert(
            PaymentsCompanion.insert(
              id: _uuid.v4(),
              invoiceId: invoiceId,
              amount: amount,
              method: method,
              paidAt: now,
              createdAt: now,
            ),
          );
      await _db
          .into(_db.cashTransactions)
          .insert(
            CashTransactionsCompanion.insert(
              id: _uuid.v4(),
              kind: 'receipt',
              category: 'patient_payment',
              description: 'دفعة حالة ${record.kind} — ${record.patient}',
              amount: amount,
              method: method,
              occurredAt: now,
              createdAt: now,
            ),
          );
      if (event != null) {
        await _db
            .into(_db.caseEvents)
            .insert(
              CaseEventsCompanion.insert(
                id: _uuid.v4(),
                caseId: caseId,
                title: event.title,
                details: event.details,
                occurredAt: now,
                author: record.doctor,
                createdAt: now,
              ),
            );
      }
    });
    if (mounted)
      setState(
        () => _cash.add(
          _CashEntry(
            id: _uuid.v4(),
            title: 'دفعة حالة ${record.kind} — ${record.patient}',
            amount: amount,
            income: true,
            method: method,
            date: now,
          ),
        ),
      );
  }

  DateTime? _parseClinicDate(String value) {
    final iso = DateTime.tryParse(value);
    if (iso != null) return iso;
    final match = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})').firstMatch(value);
    if (match == null) return null;
    return DateTime(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  }

  Map<String, String> _decodeCaseDetails(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry('$key', '$value'));
      }
    } catch (_) {}
    return const {};
  }
}

class _VisitProcedure {
  const _VisitProcedure({
    required this.code,
    required this.name,
    required this.unitPrice,
    required this.teeth,
    required this.amount,
  });
  final String? code;
  final String name;
  final int unitPrice;
  final String teeth;
  final int amount;
}

class _ToothPickerSheet extends StatefulWidget {
  const _ToothPickerSheet({this.initialTeeth = const []});

  final List<String> initialTeeth;

  @override
  State<_ToothPickerSheet> createState() => _ToothPickerSheetState();
}

class _ToothPickerSheetState extends State<_ToothPickerSheet> {
  late Set<String> _selectedTeeth = widget.initialTeeth
      .where(_validFdi)
      .toSet();
  late bool _primaryDentition =
      _selectedTeeth.isNotEmpty &&
      int.parse(_selectedTeeth.first.substring(0, 1)) >= 5;

  bool _validFdi(String? value) {
    if (value == null || value.length != 2) return false;
    final quadrant = int.tryParse(value[0]);
    final position = int.tryParse(value[1]);
    if (quadrant == null || position == null) return false;
    if (quadrant >= 1 && quadrant <= 4) return position >= 1 && position <= 8;
    if (quadrant >= 5 && quadrant <= 8) return position >= 1 && position <= 5;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;
    final chartWidth = (width - 40).clamp(250.0, 520.0);
    // Match the large, full-arch chart shown on the patient odontogram page.
    final chartHeight = (height * .68).clamp(480.0, 560.0);
    return Directionality(
      textDirection: ClinicPreferences.direction,
      child: Material(
        color: ClinicPreferences.background,
        child: Container(
          height: height,
          decoration: BoxDecoration(color: ClinicPreferences.background),
          child: SafeArea(
            top: true,
            child: Column(
              children: [
                const SizedBox(height: 9),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'اختر الأسنان',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: ClinicPreferences.foreground,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'يمكن تحديد أكثر من سن ثم اعتمادها معاً',
                              style: TextStyle(
                                fontSize: 11,
                                color: ClinicPreferences.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 5,
                  ),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('دائمة')),
                      ButtonSegment(value: true, label: Text('لبنية')),
                    ],
                    selected: {_primaryDentition},
                    onSelectionChanged: (value) => setState(() {
                      _primaryDentition = value.first;
                      _selectedTeeth.removeWhere(
                        (tooth) => !_validForDentition(tooth),
                      );
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 5),
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      _pickerLegend(const Color(0xFFB8DED2), 'سن محدد'),
                      _pickerLegend(const Color(0xFFF4F7F5), 'اضغط للاختيار'),
                      Text(
                        'الترقيم الدولي FDI',
                        style: TextStyle(
                          fontSize: 10,
                          color: ClinicPreferences.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(14, 7, 14, 7),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: ClinicPreferences.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE6ECE8)),
                      ),
                      child: _primaryDentition
                          ? PrimaryTeethChart(
                              selectedTooth: null,
                              selectedTeeth: _selectedTeeth,
                              missingTeeth: const {},
                              selectingMissing: false,
                              onToothSelected: (tooth) =>
                                  setState(() => _selectedTeeth = {tooth}),
                              onTeethSelected: (teeth) =>
                                  setState(() => _selectedTeeth = teeth),
                              onMissingChanged: (_) {},
                            )
                          : DentalTeethSelector(
                              key: ValueKey(
                                '${widget.initialTeeth}-${_primaryDentition}',
                              ),
                              numberingSystem: TeethNumberingSystem.european,
                              initiallySelected: _selectedTeeth
                                  .where(_validForDentition)
                                  .toList(),
                              selectedColor: const Color(0xFFB8DED2),
                              toothColor: navy,
                              numberColor: ink,
                              rightLabel: 'يمين المريض',
                              leftLabel: 'يسار المريض',
                              labelColor: Colors.black54,
                              width: chartWidth,
                              height: chartHeight,
                              multiSelect: true,
                              onSelected: (teeth) => setState(
                                () => _selectedTeeth = teeth.toSet(),
                              ),
                            ),
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _selectedTeeth.isNotEmpty
                        ? mint
                        : const Color(0xFFF4F7F5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedTeeth.isNotEmpty
                            ? Icons.check_circle
                            : Icons.touch_app_outlined,
                        color: ClinicPreferences.accent,
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _selectedTeeth.isEmpty
                              ? 'حدد سناً أو أكثر من المخطط'
                              : 'الأسنان المحددة (${_selectedTeeth.length}): ${(_selectedTeeth.toList()..sort()).join('، ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: ClinicPreferences.foreground,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _selectedTeeth.isEmpty
                          ? null
                          : () => Navigator.pop(
                              context,
                              _selectedTeeth.toList()..sort(),
                            ),
                      icon: const Icon(Icons.check),
                      label: Text(
                        _selectedTeeth.isEmpty
                            ? 'اعتماد الأسنان'
                            : 'اعتماد ${_selectedTeeth.length} سن',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _validForDentition(String value) {
    final quadrant = int.tryParse(value.substring(0, 1));
    return _primaryDentition
        ? quadrant != null && quadrant >= 5 && quadrant <= 8
        : quadrant != null && quadrant >= 1 && quadrant <= 4;
  }

  Widget _pickerLegend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 13,
        height: 13,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: navy.withValues(alpha: .25)),
        ),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: TextStyle(fontSize: 10, color: ClinicPreferences.muted),
      ),
    ],
  );
}

class _Patient {
  _Patient({required this.id, required this.name, required this.phone});
  final String id;
  final String name;
  final String phone;
}

class _PatientSummary {
  int visitCount = 0;
  int balance = 0;
  DateTime? nextAppointment;
  DateTime? lastVisit;
}

class _Appointment {
  _Appointment({
    required this.id,
    required this.patientId,
    required this.patient,
    required this.doctor,
    required this.reason,
    required this.date,
    this.status = 'محجوز',
  });
  final String id;
  final String patientId;
  final String patient;
  String doctor;
  String reason;
  DateTime date;
  String status = 'محجوز';
}

class _CashEntry {
  _CashEntry({
    required this.id,
    required this.title,
    required this.amount,
    required this.income,
    required this.method,
    required this.date,
  });
  final String id;
  final String title;
  final int amount;
  final bool income;
  final String method;
  final DateTime date;
}

class _Section {
  const _Section(this.title, this.icon);
  final String title;
  final IconData icon;
}
