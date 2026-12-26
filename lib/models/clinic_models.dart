import 'package:material_ui/material_ui.dart';

class Visit {
  Visit(
    this.name,
    this.time,
    this.reason,
    this.doctor, {
    this.status = 'بانتظار الوصول',
  });

  final String name;
  final String time;
  final String reason;
  final String doctor;
  String status;

  Color get statusColor =>
      status == 'وصل' ? const Color(0xFF247B73) : const Color(0xFFF0A84A);
}

class TreatmentRecord {
  TreatmentRecord({
    required this.patient,
    this.patientId,
    required this.procedure,
    required this.tooth,
    this.surfaces = '',
    required this.doctor,
    required this.dose,
    required this.total,
    required this.discount,
    required this.paid,
    required this.paymentMethod,
    this.installments = 1,
    this.visitedAt,
  });

  final String patient;
  final String? patientId;
  final String procedure;
  final String tooth;
  final String surfaces;
  final String doctor;
  final String dose;
  final int total;
  final int discount;
  int paid;
  final String paymentMethod;
  final int installments;
  final DateTime? visitedAt;

  int get balance => (total - discount - paid).clamp(0, total);
}

class CaseEvent {
  CaseEvent(this.date, this.title, this.details);

  final String date;
  final String title;
  final String details;
}

class SpecialtyCase {
  SpecialtyCase({
    required this.patient,
    this.patientId,
    required this.kind,
    required this.site,
    required this.doctor,
    required this.phase,
    required this.nextVisit,
    required this.total,
    this.discount = 0,
    this.paid = 0,
    required List<CaseEvent> events,
    this.details = const {},
  }) : events = events;

  final String patient;
  final String? patientId;
  final String kind;
  final String site;
  final String doctor;
  String phase;
  String nextVisit;
  final int total;
  final int discount;
  int paid;
  final List<CaseEvent> events;
  final Map<String, String> details;

  int get remaining => (total - discount - paid).clamp(0, total);
}

const orthodonticStages = [
  'التقييم والتخطيط',
  'تجهيز الحالة',
  'تركيب الجهاز',
  'المتابعة الدورية',
  'إنهاء العلاج',
  'مرحلة التثبيت',
  'مكتملة',
];

const implantStages = [
  'التقييم والتخطيط',
  'تجهيز الحالة',
  'إجراء الزراعة',
  'المتابعة بعد الزراعة',
  'التركيبة النهائية',
  'المتابعة الدورية',
  'مكتملة',
];

class CaseFollowUpTemplate {
  const CaseFollowUpTemplate({required this.title, required this.checklist});

  final String title;
  final String checklist;
}

const orthodonticFollowUpTemplates = [
  CaseFollowUpTemplate(
    title: 'المراجعة الدورية للتقويم',
    checklist:
        'فحص الجهاز والحاصرات؛ مراجعة النظافة الفموية؛ توثيق ملاحظات المريض؛ تحديد الخطوة التالية.',
  ),
  CaseFollowUpTemplate(
    title: 'مراجعة ثبات الجهاز',
    checklist:
        'توثيق الأجزاء المرتخية أو المفقودة؛ تسجيل الشكوى؛ توثيق الإجراء المنفذ وتعليمات المريض.',
  ),
  CaseFollowUpTemplate(
    title: 'مراجعة مرحلة التثبيت',
    checklist:
        'توثيق جهاز التثبيت؛ فحص ملاءمته؛ تسجيل الالتزام والملاحظات؛ تحديد المتابعة القادمة.',
  ),
];

const implantFollowUpTemplates = [
  CaseFollowUpTemplate(
    title: 'مراجعة ما بعد الإجراء',
    checklist:
        'توثيق موضع الزراعة؛ مراجعة الأعراض التي يذكرها المريض؛ تسجيل الفحص والإجراءات والتعليمات.',
  ),
  CaseFollowUpTemplate(
    title: 'متابعة مرحلة الالتئام',
    checklist:
        'توثيق حالة موضع الزراعة حسب الفحص؛ تسجيل الصور أو الملاحظات؛ تحديد الخطوة التالية.',
  ),
  CaseFollowUpTemplate(
    title: 'مراجعة التركيبة النهائية',
    checklist:
        'توثيق ملاءمة التركيبة والإطباق؛ تسجيل ملاحظات المريض؛ تدوين تعليمات العناية وموعد المراجعة.',
  ),
];
