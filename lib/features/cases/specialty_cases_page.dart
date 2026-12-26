import 'package:dental_clinic/theme/clinic_ui.dart';

import '../../models/clinic_models.dart';
import '../../theme/clinic_palette.dart';
import '../../theme/clinic_section_header.dart';

class SpecialtyCasesPage extends StatefulWidget {
  const SpecialtyCasesPage({
    required this.cases,
    required this.patients,
    required this.clinician,
    this.patientChoices,
    this.initialPatient,
    this.onSchedule,
    this.onCreated,
    this.onChanged,
    this.onPayment,
    this.onManageLab,
    this.onChooseTeeth,
    this.loadLabOptions,
    this.loadSpecialtyOptions,
    super.key,
  });

  final List<SpecialtyCase> cases;
  final List<String> patients;
  final Map<String, String>? patientChoices;
  final String clinician;
  final String? initialPatient;
  final void Function(
    String patient,
    String date,
    String reason,
    String doctor,
  )?
  onSchedule;
  final Future<void> Function(SpecialtyCase caseRecord)? onCreated;
  final Future<void> Function(SpecialtyCase caseRecord, CaseEvent event)?
  onChanged;
  final Future<void> Function(
    SpecialtyCase caseRecord,
    int amount,
    String method,
  )?
  onPayment;
  final void Function(SpecialtyCase caseRecord)? onManageLab;
  final Future<List<String>?> Function(List<String> initial)? onChooseTeeth;
  final Future<List<LabServiceOption>> Function()? loadLabOptions;
  final Future<List<SpecialtyPriceOption>> Function()? loadSpecialtyOptions;

  @override
  State<SpecialtyCasesPage> createState() => _SpecialtyCasesPageState();
}

class LabServiceOption {
  const LabServiceOption({
    required this.labId,
    required this.labName,
    required this.serviceId,
    required this.serviceName,
    required this.price,
  });
  final String labId, labName, serviceId, serviceName;
  final int price;
}

class SpecialtyPriceOption {
  const SpecialtyPriceOption({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
  });
  final String id, name, category;
  final int price;
}

class _SpecialtyCasesPageState extends State<SpecialtyCasesPage> {
  Map<String, String> get _patientChoices =>
      widget.patientChoices ?? {for (final name in widget.patients) name: name};
  String filter = 'الكل';
  String _query = '';

  List<SpecialtyCase> get visibleCases => widget.cases
      .where((c) => filter == 'الكل' || c.kind == filter)
      .where(
        (c) =>
            widget.initialPatient == null ||
            (c.patientId ?? c.patient) == widget.initialPatient,
      )
      .where(
        (c) =>
            _query.trim().isEmpty ||
            c.patient.toLowerCase().contains(_query.trim().toLowerCase()) ||
            c.site.toLowerCase().contains(_query.trim().toLowerCase()) ||
            c.doctor.toLowerCase().contains(_query.trim().toLowerCase()) ||
            c.phase.toLowerCase().contains(_query.trim().toLowerCase()),
      )
      .toList();

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      backgroundColor: ClinicPreferences.background,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
        children: [
          ClinicSectionHeader(
            title: 'الحالات التخصصية والعلاجات المخبرية',
            subtitle: '${visibleCases.length} حالة مسجلة',
            icon: Icons.medical_information_outlined,
          ),
          const SizedBox(height: 13),
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: _decoration(
              'ابحث بالمريض أو موضع الحالة أو المرحلة',
              Icons.search,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            children: [
              _filterChip('الكل'),
              _filterChip('تقويم الأسنان'),
              _filterChip('زراعة الأسنان'),
              _filterChip('تركيبات الأسنان'),
            ],
          ),
          const SizedBox(height: 12),
          if (visibleCases.isEmpty)
            _emptyState()
          else
            ...visibleCases.map(_caseCard),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newCase,
        backgroundColor: navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('حالة جديدة'),
      ),
    ),
  );

  Widget _filterChip(String label) => FilterChip(
    label: Text(label),
    selected: filter == label,
    onSelected: (_) => setState(() => filter = label),
    selectedColor: ClinicPreferences.tint,
    checkmarkColor: teal,
  );

  Widget _caseCard(SpecialtyCase item) {
    final stages = _stages(item.kind);
    final i = stages.indexOf(item.phase);
    final progress = stages.length < 2 || i < 0 ? 0.0 : i / (stages.length - 1);
    final color = item.kind == 'تقويم الأسنان' ? teal : const Color(0xFFD49A3E);
    return InkWell(
      onTap: () => _details(item),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: ClinicPreferences.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    item.kind == 'تقويم الأسنان'
                        ? Icons.sentiment_satisfied_alt_outlined
                        : Icons.health_and_safety_outlined,
                    color: color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.patient,
                        style: TextStyle(
                          color: ClinicPreferences.foreground,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${item.kind} · ${item.site}',
                        style: TextStyle(
                          color: ClinicPreferences.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: Colors.black45),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'المرحلة',
                  style: TextStyle(
                    fontSize: 11,
                    color: ClinicPreferences.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  item.phase,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                color: color,
                backgroundColor: ClinicPreferences.background,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.event_outlined,
                  size: 15,
                  color: ClinicPreferences.accent,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'المتابعة: ${item.nextVisit}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                Text(
                  'المتبقي ${_money(item.remaining)}',
                  style: TextStyle(
                    color: ClinicPreferences.foreground,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        Icon(
          Icons.folder_open_outlined,
          color: ClinicPreferences.accent,
          size: 34,
        ),
        SizedBox(height: 8),
        Text(
          'لا توجد حالات بعد',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: ClinicPreferences.foreground,
          ),
        ),
        Text(
          'أضف حالة لتسجيل مراحلها ومواعيدها ودفعاتها.',
          textAlign: TextAlign.center,
          style: TextStyle(color: ClinicPreferences.muted, fontSize: 12),
        ),
      ],
    ),
  );

  Future<void> _newCase() async {
    if (widget.patients.isEmpty) {
      _message('أضف ملف المريض أولًا ثم افتح الحالة.');
      return;
    }
    var kind = filter == 'الكل' ? 'تقويم الأسنان' : filter;
    var patient = _patientChoices.containsKey(widget.initialPatient)
        ? widget.initialPatient!
        : _patientChoices.keys.first;
    var phase = _stages(kind).first;
    final site = TextEditingController(
      text: kind == 'تقويم الأسنان' ? 'علوي' : '',
    );
    final total = TextEditingController();
    final discount = TextEditingController(text: '0');
    final paid = TextEditingController(text: '0');
    final nextVisit = TextEditingController();
    final teeth = <String>[];
    final labOptions =
        await widget.loadLabOptions?.call() ?? const <LabServiceOption>[];
    final specialtyOptions =
        await widget.loadSpecialtyOptions?.call() ??
        const <SpecialtyPriceOption>[];
    String arch = 'علوي';
    String orthodonticType = 'تقويم اعتيادي';
    String? implantChoice;
    String? selectedSpecialtyItem;
    String? labChoice;
    String? labServiceChoice;
    String? saveError;
    var saving = false;
    if (!mounted) return;
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => PopScope(
          canPop: !saving,
          child: Directionality(
            textDirection: ClinicPreferences.direction,
            child: AlertDialog(
              backgroundColor: ClinicPreferences.background,
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'فتح حالة تخصصية',
                    style: TextStyle(
                      color: ClinicPreferences.foreground,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (saveError != null)
                    Text(
                      saveError!,
                      style: const TextStyle(color: Colors.red, fontSize: 14),
                    ),
                ],
              ),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: patient,
                        decoration: _decoration('المريض', Icons.person_outline),
                        items: _patientChoices.entries
                            .map(
                              (p) => DropdownMenuItem(
                                value: p.key,
                                child: Text(
                                  widget.patientChoices == null
                                      ? p.value
                                      : '${p.value} · ${p.key.substring(0, p.key.length < 8 ? p.key.length : 8)}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => refresh(
                          () => patient = v ?? _patientChoices.keys.first,
                        ),
                      ),
                      const SizedBox(height: 9),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: kind,
                        decoration: _decoration(
                          'نوع الحالة',
                          Icons.medical_information_outlined,
                        ),
                        items:
                            const [
                                  'تقويم الأسنان',
                                  'زراعة الأسنان',
                                  'تركيبات الأسنان',
                                ]
                                .map(
                                  (x) => DropdownMenuItem(
                                    value: x,
                                    child: Text(x),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => refresh(() {
                          kind = v ?? 'تقويم الأسنان';
                          phase = _stages(kind).first;
                          teeth.clear();
                          site.text = kind == 'تقويم الأسنان' ? arch : '';
                          total.clear();
                          implantChoice = null;
                          labChoice = null;
                          labServiceChoice = null;
                          selectedSpecialtyItem = null;
                          saveError = null;
                        }),
                      ),
                      if (kind == 'تقويم الأسنان') ...[
                        const SizedBox(height: 9),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: arch,
                          decoration: _decoration(
                            'الفك المعالج',
                            Icons.swap_vert,
                          ),
                          items: const ['علوي', 'سفلي', 'الفكان']
                              .map(
                                (x) =>
                                    DropdownMenuItem(value: x, child: Text(x)),
                              )
                              .toList(),
                          onChanged: (v) => refresh(() {
                            arch = v ?? 'علوي';
                            site.text = arch;
                          }),
                        ),
                        const SizedBox(height: 9),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: orthodonticType,
                          decoration: _decoration(
                            'نوع التقويم',
                            Icons.medical_services_outlined,
                          ),
                          items:
                              const [
                                    'تقويم اعتيادي',
                                    'تقويم شفاف',
                                    'تقويم ديمون',
                                  ]
                                  .map(
                                    (x) => DropdownMenuItem(
                                      value: x,
                                      child: Text(x),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => refresh(() {
                            orthodonticType = v ?? 'تقويم اعتيادي';
                            selectedSpecialtyItem = null;
                          }),
                        ),
                        const SizedBox(height: 9),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey('ortho-$orthodonticType'),
                          initialValue: selectedSpecialtyItem,
                          decoration: _decoration(
                            'السعر المعرفة مسبقاً',
                            Icons.price_change_outlined,
                          ),
                          items: specialtyOptions
                              .where(
                                (x) => x.category.trim() == orthodonticType,
                              )
                              .map(
                                (x) => DropdownMenuItem(
                                  value: x.id,
                                  child: Text('${x.name} · ${x.price} د.ع'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => refresh(() {
                            selectedSpecialtyItem = v;
                            final option = specialtyOptions
                                .where(
                                  (x) =>
                                      x.id == v &&
                                      x.category.trim() == orthodonticType,
                                )
                                .firstOrNull;
                            if (option != null) total.text = '${option.price}';
                          }),
                        ),
                        if (!specialtyOptions.any(
                          (x) => x.category.trim() == orthodonticType,
                        ))
                          const Text(
                            'أضف سعراً في قائمة الأسعار بتصنيف يطابق نوع التقويم.',
                          ),
                        const SizedBox(height: 7),
                        const Text(
                          'تُسجل تكلفة النوع المختار في حقل التكلفة أدناه لتفادي اعتماد سعر افتراضي غير مناسب.',
                        ),
                      ],
                      if (kind == 'زراعة الأسنان' ||
                          kind == 'تركيبات الأسنان') ...[
                        const SizedBox(height: 9),
                        OutlinedButton.icon(
                          onPressed: widget.onChooseTeeth == null
                              ? null
                              : () async {
                                  final selection = await widget.onChooseTeeth!(
                                    teeth,
                                  );
                                  if (selection != null &&
                                      dialogContext.mounted)
                                    refresh(() {
                                      teeth
                                        ..clear()
                                        ..addAll(selection);
                                      site.text = selection.join(', ');
                                    });
                                },
                          icon: const Icon(Icons.grid_view),
                          label: Text(
                            teeth.isEmpty
                                ? 'اختيار الأسنان من المخطط'
                                : 'الأسنان: ${teeth.join('، ')}',
                          ),
                        ),
                      ],
                      if (kind == 'زراعة الأسنان') ...[
                        const SizedBox(height: 9),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: const ValueKey('implant-choice'),
                          initialValue: implantChoice,
                          decoration: _decoration(
                            'نوع الزرعة ومقاسها',
                            Icons.category_outlined,
                          ),
                          items: specialtyOptions
                              .where(
                                (x) => x.category.toLowerCase().contains('زرع'),
                              )
                              .map(
                                (x) => DropdownMenuItem(
                                  value: x.id,
                                  child: Text('${x.name} · ${x.price} د.ع'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => refresh(() {
                            implantChoice = v;
                            final option = specialtyOptions
                                .where((x) => x.id == v)
                                .firstOrNull;
                            if (option != null) total.text = '${option.price}';
                          }),
                        ),
                        if (!specialtyOptions.any(
                          (x) => x.category.toLowerCase().contains('زرع'),
                        ))
                          const Text(
                            'عرّف نوع الزرعة ومقاسها في قائمة الأسعار بتصنيف «زرعات».',
                          ),
                      ],
                      if (kind == 'تركيبات الأسنان') ...[
                        const SizedBox(height: 9),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: labServiceChoice,
                          decoration: _decoration(
                            'المختبر ونوعية التركيبة',
                            Icons.biotech_outlined,
                          ),
                          items: labOptions
                              .map(
                                (x) => DropdownMenuItem(
                                  value: x.serviceId,
                                  child: Text(
                                    '${x.labName} · ${x.serviceName} · ${x.price}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => refresh(() {
                            labServiceChoice = v;
                            final option = labOptions
                                .where((x) => x.serviceId == v)
                                .firstOrNull;
                            labChoice = option?.labId;
                          }),
                        ),
                        if (labServiceChoice != null)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'سعر المختبر للسن: ${labOptions.firstWhere((x) => x.serviceId == labServiceChoice).price} د.ع · الإجمالي لعدد الأسنان: ${labOptions.firstWhere((x) => x.serviceId == labServiceChoice).price * (teeth.isEmpty ? 1 : teeth.length)} د.ع. أدخل سعر المريض للسن الواحد أدناه.',
                              style: TextStyle(
                                color: ClinicPreferences.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (labOptions.isEmpty)
                          const Text(
                            'عرّف المختبر وأسعاره من صفحة حسابات المختبر أولاً.',
                          ),
                      ],
                      const SizedBox(height: 9),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ClinicPreferences.tint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'الطبيب المناوب: ${widget.clinician}',
                          style: TextStyle(
                            color: ClinicPreferences.foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 9),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        key: ValueKey('$kind-$phase'),
                        initialValue: phase,
                        decoration: _decoration(
                          'المرحلة الحالية',
                          Icons.timeline,
                        ),
                        items: _stages(kind)
                            .map(
                              (x) => DropdownMenuItem(value: x, child: Text(x)),
                            )
                            .toList(),
                        onChanged: (v) =>
                            refresh(() => phase = v ?? _stages(kind).first),
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: nextVisit,
                        readOnly: true,
                        onTap: () =>
                            _chooseFollowUpDate(dialogContext, nextVisit),
                        decoration:
                            _decoration(
                              'موعد المتابعة القادمة',
                              Icons.event_outlined,
                            ).copyWith(
                              suffixIcon: const Icon(
                                Icons.calendar_month_outlined,
                              ),
                            ),
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: total,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => refresh(() {}),
                        decoration: _decoration(
                          kind == 'تركيبات الأسنان'
                              ? 'سعر المريض للسن الواحد بالدينار'
                              : kind == 'زراعة الأسنان'
                              ? 'سعر الزرعة الواحدة بالدينار'
                              : 'التكلفة بالدينار',
                          Icons.payments_outlined,
                        ),
                      ),
                      if (kind != 'تقويم الأسنان')
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              'إجمالي المريض: ${(int.tryParse(total.text.trim()) ?? 0) * teeth.length} د.ع (${teeth.length} سن × ${int.tryParse(total.text.trim()) ?? 0} د.ع)',
                              style: TextStyle(
                                color: ClinicPreferences.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: discount,
                        keyboardType: TextInputType.number,
                        decoration: _decoration(
                          'الخصم بالدينار',
                          Icons.discount_outlined,
                        ),
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: paid,
                        keyboardType: TextInputType.number,
                        decoration: _decoration(
                          'الدفعة الأولى',
                          Icons.price_check_outlined,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogContext),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final enteredAmount =
                              int.tryParse(total.text.trim()) ?? 0;
                          final toothCount = kind != 'تقويم الأسنان'
                              ? teeth.length
                              : 1;
                          final amount = enteredAmount * toothCount;
                          if (kind == 'تقويم الأسنان') site.text = arch;
                          if (site.text.trim().isEmpty ||
                              amount <= 0 ||
                              (kind != 'تقويم الأسنان' && teeth.isEmpty) ||
                              (kind == 'زراعة الأسنان' &&
                                  implantChoice == null) ||
                              (kind == 'تركيبات الأسنان' &&
                                  labServiceChoice == null)) {
                            refresh(
                              () => saveError =
                                  'حدد الأسنان ونوع الزرعة أو خدمة المختبر حسب الحالة، وأدخل سعراً صالحاً.',
                            );
                            return;
                          }
                          final reduction = int.tryParse(discount.text.trim());
                          final firstPayment = int.tryParse(paid.text.trim());
                          if (reduction == null ||
                              reduction < 0 ||
                              reduction > amount ||
                              firstPayment == null ||
                              firstPayment < 0 ||
                              firstPayment > amount - reduction) {
                            refresh(
                              () => saveError =
                                  'تحقق من الخصم والدفعة الأولى. يجب ألا تتجاوز الدفعة الرصيد بعد الخصم.',
                            );
                            return;
                          }
                          final entry = SpecialtyCase(
                            patient: _patientChoices[patient]!,
                            patientId: widget.patientChoices == null
                                ? null
                                : patient,
                            kind: kind,
                            site: site.text.trim(),
                            doctor: widget.clinician,
                            phase: phase,
                            nextVisit: nextVisit.text.trim().isEmpty
                                ? 'لم يحدد بعد'
                                : nextVisit.text.trim(),
                            total: amount,
                            discount: reduction,
                            paid: firstPayment,
                            details: {
                              if (kind == 'تقويم الأسنان') 'الفك': arch,
                              if (kind == 'تقويم الأسنان')
                                'نوع التقويم': orthodonticType,
                              if (kind == 'زراعة الأسنان' &&
                                  implantChoice != null)
                                'نوع الزرعة': specialtyOptions
                                    .firstWhere((x) => x.id == implantChoice)
                                    .name,
                              if (teeth.isNotEmpty) 'الأسنان': teeth.join(', '),
                              if (kind == 'تركيبات الأسنان')
                                '_lab_id': labChoice ?? '',
                              if (kind == 'تركيبات الأسنان')
                                '_lab_service_id': labServiceChoice ?? '',
                              if (kind == 'تركيبات الأسنان' &&
                                  labChoice != null)
                                'المختبر': labOptions
                                    .firstWhere((x) => x.labId == labChoice)
                                    .labName,
                              if (kind == 'تركيبات الأسنان' &&
                                  labServiceChoice != null)
                                'نوع التركيبة': labOptions
                                    .firstWhere(
                                      (x) => x.serviceId == labServiceChoice,
                                    )
                                    .serviceName,
                              if (kind == 'تركيبات الأسنان' &&
                                  labServiceChoice != null)
                                'سعر المختبر للسن':
                                    '${labOptions.firstWhere((x) => x.serviceId == labServiceChoice).price}',
                              'عدد الأسنان': '$toothCount',
                              if (kind == 'تركيبات الأسنان' &&
                                  labServiceChoice != null)
                                'تكلفة المختبر':
                                    '${labOptions.firstWhere((x) => x.serviceId == labServiceChoice).price * toothCount}',
                            },
                            events: [
                              CaseEvent(
                                'اليوم',
                                'فتح ملف الحالة',
                                'تم إنشاء ملف $kind · ${site.text.trim()}',
                              ),
                            ],
                          );
                          refresh(() {
                            saving = true;
                            saveError = null;
                          });
                          try {
                            await widget.onCreated?.call(entry);
                          } catch (_) {
                            if (dialogContext.mounted) {
                              refresh(() {
                                saving = false;
                                saveError =
                                    'تعذر حفظ الحالة. لم تُعتمد العملية، حاول مرة أخرى.';
                              });
                            }
                            return;
                          }
                          if (!mounted) return;
                          setState(() => widget.cases.insert(0, entry));
                          if (nextVisit.text.trim().isNotEmpty) {
                            widget.onSchedule?.call(
                              entry.patientId ?? entry.patient,
                              nextVisit.text.trim(),
                              '$kind · متابعة',
                              entry.doctor,
                            );
                          }
                          if (dialogContext.mounted)
                            Navigator.pop(dialogContext);
                        },
                  style: FilledButton.styleFrom(backgroundColor: navy),
                  child: const Text('حفظ الحالة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    site.dispose();
    total.dispose();
    discount.dispose();
    paid.dispose();
    nextVisit.dispose();
  }

  void _details(SpecialtyCase item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => Directionality(
        textDirection: ClinicPreferences.direction,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .78,
          maxChildSize: .94,
          builder: (context, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Text(
                item.patient,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.foreground,
                ),
              ),
              Text(
                '${item.kind} · ${item.site} · ${item.doctor}',
                style: TextStyle(fontSize: 12, color: ClinicPreferences.muted),
              ),
              if (item.details.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ClinicPreferences.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final entry in item.details.entries.where(
                        (e) => e.value.isNotEmpty && !e.key.startsWith('_'),
                      ))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '${entry.key}: ${entry.value}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 13),
              _financialSummary(item),
              const SizedBox(height: 13),
              Text(
                'المرحلة: ${item.phase}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ClinicPreferences.accent,
                ),
              ),
              Text('موعد المتابعة القادم: ${item.nextVisit}'),
              const SizedBox(height: 12),
              const Text(
                'سجل الزيارات والتحديثات',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 7),
              ...item.events.reversed.map(_eventCard),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  _update(item);
                },
                icon: const Icon(Icons.event_note_outlined),
                label: const Text('تسجيل زيارة أو تحديث مرحلة'),
                style: FilledButton.styleFrom(backgroundColor: navy),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  _payment(item);
                },
                icon: const Icon(Icons.payments_outlined),
                label: const Text('تسجيل دفعة للحالة'),
                style: OutlinedButton.styleFrom(foregroundColor: teal),
              ),
              if (widget.onManageLab != null &&
                  item.kind == 'تركيبات الأسنان') ...[
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    widget.onManageLab!(item);
                  },
                  icon: const Icon(Icons.biotech_outlined),
                  label: const Text('حساب المختبر وتغيير المختبر'),
                  style: OutlinedButton.styleFrom(foregroundColor: teal),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _financialSummary(SpecialtyCase item) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        _moneyLine('التكلفة', item.total),
        _moneyLine('الخصم', item.discount),
        _moneyLine('المدفوع', item.paid),
        const Divider(),
        _moneyLine('الرصيد المتبقي', item.remaining, bold: true),
      ],
    ),
  );

  Widget _moneyLine(String label, int amount, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        Text(
          _money(amount),
          style: TextStyle(
            color: bold ? teal : ink,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    ),
  );

  Widget _eventCard(CaseEvent event) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: ClinicPreferences.surface,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.circle, size: 9, color: ClinicPreferences.accent),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      event.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(
                    event.date,
                    style: TextStyle(
                      fontSize: 10,
                      color: ClinicPreferences.muted,
                    ),
                  ),
                ],
              ),
              Text(
                event.details,
                style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  void _update(SpecialtyCase item) {
    var saving = false;
    var phase = item.phase;
    final templates = _followUpTemplates(item.kind);
    var template = templates.first;
    final nextVisit = TextEditingController(
      text: item.nextVisit == 'لم يحدد بعد' ? '' : item.nextVisit,
    );
    final note = TextEditingController(text: templates.first.checklist);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: AlertDialog(
            backgroundColor: ClinicPreferences.background,
            title: Text(
              'تسجيل تحديث الحالة',
              style: TextStyle(
                color: ClinicPreferences.foreground,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: template.title,
                  decoration: _decoration(
                    'قالب المتابعة',
                    Icons.checklist_outlined,
                  ),
                  items: templates
                      .map(
                        (item) => DropdownMenuItem(
                          value: item.title,
                          child: Text(item.title),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => refresh(() {
                    template = templates.firstWhere(
                      (item) => item.title == value,
                    );
                    note.text = template.checklist;
                  }),
                ),
                const SizedBox(height: 9),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: phase,
                  decoration: _decoration('المرحلة', Icons.timeline),
                  items: _stages(item.kind)
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) =>
                      refresh(() => phase = v ?? _stages(item.kind).first),
                ),
                const SizedBox(height: 9),
                TextField(
                  controller: nextVisit,
                  readOnly: true,
                  onTap: () => _chooseFollowUpDate(dialogContext, nextVisit),
                  decoration:
                      _decoration(
                        'موعد المتابعة القادم',
                        Icons.event_outlined,
                      ).copyWith(
                        suffixIcon: const Icon(Icons.calendar_month_outlined),
                      ),
                ),
                const SizedBox(height: 9),
                TextField(
                  controller: note,
                  maxLines: 3,
                  decoration: _decoration(
                    'بنود القالب وملاحظات الطبيب',
                    Icons.notes_outlined,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final date = nextVisit.text.trim().isEmpty
                            ? 'لم يحدد بعد'
                            : nextVisit.text.trim();
                        final event = CaseEvent(
                          'اليوم',
                          '${template.title} · $phase',
                          note.text.trim().isEmpty
                              ? 'تم تحديث المرحلة والموعد'
                              : note.text.trim(),
                        );
                        final oldPhase = item.phase;
                        final oldDate = item.nextVisit;
                        refresh(() => saving = true);
                        item.phase = phase;
                        item.nextVisit = date;
                        item.events.add(event);
                        try {
                          await widget.onChanged?.call(item, event);
                        } catch (_) {
                          item.phase = oldPhase;
                          item.nextVisit = oldDate;
                          item.events.remove(event);
                          if (dialogContext.mounted) {
                            refresh(() => saving = false);
                            _message('تعذر حفظ تحديث الحالة. حاول مرة أخرى.');
                          }
                          return;
                        }
                        if (!mounted || !dialogContext.mounted) return;
                        setState(() {});
                        if (date != 'لم يحدد بعد' && date != oldDate)
                          widget.onSchedule?.call(
                            item.patientId ?? item.patient,
                            date,
                            '${item.kind} · ${template.title}',
                            item.doctor,
                          );
                        Navigator.pop(dialogContext);
                      },
                style: FilledButton.styleFrom(backgroundColor: navy),
                child: const Text('حفظ التحديث'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _payment(SpecialtyCase item) {
    var saving = false;
    final amount = TextEditingController();
    final note = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => Directionality(
          textDirection: ClinicPreferences.direction,
          child: AlertDialog(
            backgroundColor: ClinicPreferences.background,
            title: Text(
              'تسجيل دفعة',
              style: TextStyle(
                color: ClinicPreferences.foreground,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'الرصيد ${_money(item.remaining)}',
                  style: TextStyle(
                    color: ClinicPreferences.accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 9),
                TextField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  decoration: _decoration(
                    'مبلغ الدفعة',
                    Icons.payments_outlined,
                  ),
                ),
                const SizedBox(height: 9),
                TextField(
                  controller: note,
                  decoration: _decoration(
                    'طريقة الدفع / ملاحظة',
                    Icons.notes_outlined,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final value = int.tryParse(amount.text.trim()) ?? 0;
                        if (value <= 0 || value > item.remaining) {
                          _message('تحقق من مبلغ الدفعة والرصيد المتبقي.');
                          return;
                        }
                        final method = note.text.trim().isEmpty
                            ? 'نقدي'
                            : note.text.trim();
                        final event = CaseEvent(
                          'اليوم',
                          'دفعة ${_money(value)}',
                          note.text.trim().isEmpty
                              ? 'تم تسجيل الدفعة'
                              : note.text.trim(),
                        );
                        refresh(() => saving = true);
                        item.events.add(event);
                        try {
                          await widget.onPayment?.call(item, value, method);
                        } catch (_) {
                          item.events.remove(event);
                          if (dialogContext.mounted) {
                            refresh(() => saving = false);
                            _message(
                              'تعذر حفظ الدفعة. تحقق من الرصيد وحاول مجدداً.',
                            );
                          }
                          return;
                        }
                        if (!mounted || !dialogContext.mounted) return;
                        setState(() => item.paid += value);
                        Navigator.pop(dialogContext);
                      },
                style: FilledButton.styleFrom(backgroundColor: navy),
                child: const Text('حفظ الدفعة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<String> _stages(String kind) => switch (kind) {
    'تقويم الأسنان' => orthodonticStages,
    'تركيبات الأسنان' => const [
      'التقييم والتخطيط',
      'أخذ المقاس',
      'إرسال للمختبر',
      'التجربة',
      'التسليم',
      'المتابعة',
      'مكتملة',
    ],
    _ => implantStages,
  };

  List<CaseFollowUpTemplate> _followUpTemplates(String kind) =>
      kind == 'تقويم الأسنان'
      ? orthodonticFollowUpTemplates
      : kind == 'تركيبات الأسنان'
      ? const [
          CaseFollowUpTemplate(
            title: 'متابعة التركيبة',
            checklist: 'تقييم الإطباق وثبات التركيبة وراحة المريض',
          ),
          CaseFollowUpTemplate(
            title: 'مراجعة بعد التسليم',
            checklist: 'فحص اللثة والإطباق وتوثيق أي تعديل',
          ),
        ]
      : implantFollowUpTemplates;

  Future<void> _chooseFollowUpDate(
    BuildContext context,
    TextEditingController controller,
  ) async {
    final today = DateTime.now();
    final existing = DateTime.tryParse(controller.text.trim());
    final picked = await showDatePicker(
      context: context,
      locale: ClinicPreferences.language.value,
      initialDate: existing ?? today.add(const Duration(days: 14)),
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 5),
      helpText: 'اختر موعد المتابعة',
    );
    if (picked == null) return;
    controller.text =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: ClinicPreferences.accent),
    filled: true,
    fillColor: ClinicPreferences.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  String _money(int amount) =>
      '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} د.ع';

  void _message(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: navy,
    ),
  );
}
