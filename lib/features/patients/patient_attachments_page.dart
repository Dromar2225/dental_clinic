import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' hide Column;
import 'package:ed_dicom_viewer/ed_dicom_viewer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform/mobile_clinic_bridge.dart';
import '../../core/storage/clinic_database.dart';
import '../../theme/clinic_palette.dart';
import '../imaging/dicom_series.dart';
import '../imaging/cbct_mpr_page.dart';

class PatientAttachmentsPage extends ConsumerStatefulWidget {
  const PatientAttachmentsPage({
    required this.patientId,
    required this.patientName,
    super.key,
  });

  final String patientId;
  final String patientName;

  @override
  ConsumerState<PatientAttachmentsPage> createState() =>
      _PatientAttachmentsPageState();
}

class _PatientAttachmentsPageState
    extends ConsumerState<PatientAttachmentsPage> {
  static const _uuid = Uuid();
  ClinicDatabase get _db => ref.read(clinicDatabaseProvider);
  List<PatientAttachment> _items = [];
  bool _loading = true;
  bool _adding = false;
  bool _opening = false;
  final _inspectionCache = <String, DicomImportResult>{};
  int _section = 0;
  static const _categories = ['OPG', 'CBCT', 'Periapical'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _inspectionCache.clear();
    final rows =
        await (_db.select(_db.patientAttachments)
              ..where((row) => row.patientId.equals(widget.patientId))
              ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]))
            .get();
    if (!mounted) return;
    setState(() {
      _items = rows;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      backgroundColor: ClinicPreferences.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'صور ومرفقات المريض',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              widget.patientName,
              style: TextStyle(fontSize: 11, color: ClinicPreferences.muted),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _adding
            ? null
            : (_section == 1
                  ? _addCbct
                  : () => _addImage(_categories[_section])),
        icon: _adding
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(
                _section == 1
                    ? Icons.view_in_ar_outlined
                    : Icons.add_a_photo_outlined,
              ),
        label: Text(
          _adding
              ? 'جارٍ الإضافة'
              : _section == 1
              ? 'استيراد CBCT'
              : 'إضافة أشعة',
        ),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: teal))
          : Column(
              children: [
                if (_opening) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(
                        value: 0,
                        label: Text('OPG'),
                        icon: Icon(Icons.panorama_outlined),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('CBCT'),
                        icon: Icon(Icons.view_in_ar_outlined),
                      ),
                      ButtonSegment(
                        value: 2,
                        label: Text('ذروية'),
                        icon: Icon(Icons.image_outlined),
                      ),
                    ],
                    selected: {_section},
                    onSelectionChanged: (value) =>
                        setState(() => _section = value.first),
                  ),
                ),
                if (_section == 1)
                  Padding(
                    padding: EdgeInsets.fromLTRB(18, 8, 18, 4),
                    child: Text(
                      'اختر مجلداً يحتوي شرائح DICOM (.dcm). تظهر كل دراسة كعارض شرائح متتابعة.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: ClinicPreferences.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                Expanded(
                  child: _sectionItems.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _section == 1
                                      ? Icons.view_in_ar_outlined
                                      : Icons.image_search_outlined,
                                  color: ClinicPreferences.accent,
                                  size: 50,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _section == 1
                                      ? 'لا توجد دراسات CBCT'
                                      : 'لا توجد أشعة ${_categories[_section]}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: ClinicPreferences.foreground,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _section == 1
                                      ? 'اضغط «استيراد مجلد CBCT» واختر مجلد الدراسة المستخرجة.'
                                      : 'أضف صورة الأشعة من جهازك.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: ClinicPreferences.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _section == 1
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
                          children: _seriesCards(),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 240,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: .8,
                              ),
                          itemCount: _sectionItems.length,
                          itemBuilder: (context, index) =>
                              _imageCard(_sectionItems[index]),
                        ),
                ),
              ],
            ),
    ),
  );

  Widget _imageCard(PatientAttachment item) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFE6ECE8)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _showImage(item),
            onLongPress: () => _deleteItems([item], 'الصورة'),
            child: File(item.filePath).existsSync()
                ? Image.file(
                    File(item.filePath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _missingImage(),
                  )
                : _missingImage(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
          child: Row(
            children: [
              Icon(
                Icons.image_outlined,
                size: 17,
                color: ClinicPreferences.accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.category,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                _date(item.createdAt),
                style: TextStyle(fontSize: 9, color: ClinicPreferences.muted),
              ),
              IconButton(
                tooltip: 'حذف الصورة',
                visualDensity: VisualDensity.compact,
                onPressed: () => _deleteItems([item], 'الصورة'),
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _missingImage() => ColoredBox(
    color: ClinicPreferences.tint,
    child: Center(
      child: Icon(
        Icons.broken_image_outlined,
        color: ClinicPreferences.accent,
        size: 42,
      ),
    ),
  );

  List<PatientAttachment> get _sectionItems =>
      _items.where((item) => item.category == _categories[_section]).toList();

  List<Widget> _seriesCards() {
    final groups = <String, List<PatientAttachment>>{};
    for (final item in _sectionItems) {
      final key = item.notes?.isNotEmpty == true ? item.notes! : item.id;
      groups.putIfAbsent(key, () => []).add(item);
    }
    return groups.values.map((files) {
      return Card(
        color: ClinicPreferences.surface,
        elevation: 0,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: ClinicPreferences.tint,
            child: Icon(
              Icons.view_in_ar_outlined,
              color: ClinicPreferences.accent,
            ),
          ),
          title: Text(
            'دراسة CBCT · ${files.length} شريحة',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(_date(files.first.createdAt)),
          trailing: PopupMenuButton<String>(
            tooltip: 'خيارات الدراسة',
            onSelected: (value) {
              if (value == 'delete') _deleteItems(files, 'دراسة CBCT');
              if (value == 'open') _openCbct(files);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'open', child: Text('فتح الدراسة')),
              PopupMenuItem(value: 'delete', child: Text('حذف الدراسة')),
            ],
          ),
          onTap: _opening ? null : () => _openCbct(files),
        ),
      );
    }).toList();
  }

  Future<void> _deleteItems(List<PatientAttachment> items, String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف $label؟'),
        content: const Text(
          'سيُحذف المرفق من ملف المريض على هذا الجهاز. لا يمكن التراجع عن الحذف.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await (_db.delete(_db.patientAttachments)..where(
            (r) =>
                r.patientId.equals(widget.patientId) &
                r.id.isIn(items.map((i) => i.id)),
          ))
          .go();
      await _removeOwnedCopies(items.map((i) => i.filePath));
      await _load();
      if (mounted) _message('تم حذف $label.');
    } catch (_) {
      if (mounted) _message('تعذر حذف المرفق. أعد المحاولة.');
    }
  }

  // Only remove copies created in the app's own attachment directories.
  Future<void> _removeOwnedCopies(Iterable<String> paths) async {
    final owned = RegExp(
      r'/files/(clinic_cbct/[0-9a-fA-F-]{36}/slice-\d+\.dcm|clinic_images/[0-9a-fA-F-]{36}\.(jpg|png|webp))$',
    );
    for (final path in paths) {
      if (!owned.hasMatch(path.replaceAll('\\', '/'))) continue;
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } on FileSystemException {
        /* Database entry was already removed. */
      }
    }
  }

  Future<void> _addImage(String category) async {
    setState(() => _adding = true);
    try {
      final image = await MobileClinicBridge.pickClinicalImage();
      if (image == null || !mounted) return;
      final now = DateTime.now();
      await _db
          .into(_db.patientAttachments)
          .insert(
            PatientAttachmentsCompanion.insert(
              id: _uuid.v4(),
              patientId: widget.patientId,
              filePath: image.path,
              fileName: image.name,
              mimeType: Value(image.mimeType),
              category: Value(category),
              createdAt: now,
            ),
          );
      await _load();
    } on PlatformException catch (error) {
      if (mounted)
        _message('تعذر إرفاق الصورة: ${error.message ?? 'حدث خطأ.'}');
    } on MissingPluginException {
      if (mounted) _message('إرفاق الصور متاح في نسخة Android من التطبيق.');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _addCbct() async {
    final individual = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('اختيار مجلد الدراسة'),
              onTap: () => Navigator.pop(context, false),
            ),
            ListTile(
              leading: const Icon(Icons.file_open_outlined),
              title: const Text('اختيار ملفات DICOM'),
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (individual == null || !mounted) return;
    setState(() => _adding = true);
    try {
      final series = await MobileClinicBridge.pickDicomSeries(
        individualFiles: individual,
      );
      if (series == null || !mounted) return;
      final inspection = await inspectDicomFiles(
        series.files.map((f) => f.path).toList(),
      );
      if (!mounted) return;
      if (inspection.series.isEmpty) {
        await _removeOwnedCopies(series.files.map((f) => f.path));
        _message('لم نجد صور DICOM مدعومة في المجلد. تحقق من ملفات الدراسة.');
        return;
      }
      final existingGroups = <String, PatientAttachment>{};
      for (final item in _sectionItems) {
        existingGroups.putIfAbsent(
          item.notes?.isNotEmpty == true ? item.notes! : item.id,
          () => item,
        );
      }
      final existing = await inspectDicomFiles(
        existingGroups.values.map((f) => f.filePath).toList(),
      );
      final existingStudies = {
        for (final group in existing.series) group.first.study,
      };
      final studies = <String, List<DicomSlice>>{};
      for (final slices in inspection.series) {
        final study = slices.first.study;
        if (!existingStudies.contains(study))
          studies.putIfAbsent(study, () => []).addAll(slices);
      }
      if (!mounted) return;
      final retained = {
        for (final slices in studies.values)
          for (final slice in slices) slice.path,
      };
      await _removeOwnedCopies(
        series.files
            .where((f) => !retained.contains(f.path))
            .map((f) => f.path),
      );
      if (studies.isEmpty) {
        if (mounted) _message('هذه الدراسة موجودة مسبقاً في ملف المريض.');
        return;
      }
      final now = DateTime.now();
      final names = {for (final file in series.files) file.path: file.name};
      await _db.batch((batch) {
        for (final entry in studies.entries) {
          final slices = entry.value;
          final groupId = 'study:${entry.key}';
          batch.insertAll(
            _db.patientAttachments,
            slices.map(
              (slice) => PatientAttachmentsCompanion.insert(
                id: _uuid.v4(),
                patientId: widget.patientId,
                filePath: slice.path,
                fileName: names[slice.path] ?? 'DICOM',
                mimeType: const Value('application/dicom'),
                category: const Value('CBCT'),
                notes: Value(groupId),
                createdAt: now,
              ),
            ),
          );
        }
      });
      await _load();
      if (mounted)
        _message(
          'تمت إضافة ${studies.length} دراسة. الدراسات الموجودة مسبقاً: ${inspection.series.map((s) => s.first.study).toSet().intersection(existingStudies).length}.',
        );
    } on PlatformException catch (error) {
      if (mounted)
        _message('تعذر استيراد دراسة CBCT: ${error.message ?? 'حدث خطأ.'}');
    } on MissingPluginException {
      if (mounted) _message('استيراد CBCT غير متاح على هذا الجهاز.');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _openCbct(List<PatientAttachment> files) async {
    if (_opening || files.isEmpty) return;
    setState(() => _opening = true);
    try {
      final cacheKey = '${files.first.id}:${files.length}';
      final inspection = _inspectionCache[cacheKey] ??= await inspectDicomFiles(
        files.map((f) => f.filePath).toList(),
      );
      if (!mounted) return;
      final byPath = {for (final file in files) file.filePath: file};
      List<PatientAttachment> ordered(int index) =>
          inspection.series[index].map((slice) => byPath[slice.path]!).toList();
      // Prefer a regular volume, then the series with the most slices.
      // Localizer images are usually much shorter than the reconstructed volume.
      final selected = preferredDicomSeries(inspection.series);
      Widget volumePage(BuildContext viewerContext, int index) {
        final orderedFiles = index < 0
            ? (List<PatientAttachment>.of(files)
                ..sort((a, b) => compareDicomFileNames(a.fileName, b.fileName)))
            : ordered(index);
        final spatial =
            index >= 0 && hasConsistentDicomGeometry(inspection.series[index]);
        final geometry = index < 0
            ? null
            : DicomVolumeGeometry.fromSlices(inspection.series[index]);
        if (geometry == null)
          return _CbctViewerPage(files: orderedFiles, spatial: spatial);
        return CbctMprPage(
          paths: orderedFiles.map((f) => f.filePath).toList(),
          geometry: geometry,
          seriesCount: inspection.series.length,
          seriesIndex: index,
          onSeriesChanged: (next) {
            if (next == index) return;
            Navigator.of(viewerContext).pushReplacement(
              MaterialPageRoute<void>(builder: (ctx) => volumePage(ctx, next)),
            );
          },
          onOriginal: () => Navigator.of(viewerContext).push(
            MaterialPageRoute<void>(
              builder: (_) => _CbctViewerPage(
                files: orderedFiles,
                spatial: spatial,
                geometry: geometry,
                fromVolume: true,
              ),
            ),
          ),
        );
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (ctx) => volumePage(ctx, selected)),
      );
    } catch (_) {
      if (mounted) _message('تعذر فتح الدراسة. تحقق من توفر ملفات الأشعة.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _showImage(PatientAttachment item) {
    if (!File(item.filePath).existsSync()) {
      _message('ملف الصورة غير موجود على هذا الجهاز.');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.file(File(item.filePath), fit: BoxFit.contain),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: IconButton.filledTonal(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _date(DateTime date) =>
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
  );
}

class _CbctViewerPage extends StatefulWidget {
  const _CbctViewerPage({
    required this.files,
    required this.spatial,
    this.geometry,
    this.fromVolume = false,
  });
  final List<PatientAttachment> files;
  final bool spatial;
  final DicomVolumeGeometry? geometry;
  final bool fromVolume;

  @override
  State<_CbctViewerPage> createState() => _CbctViewerPageState();
}

class _CbctViewerPageState extends State<_CbctViewerPage> {
  final _viewer = EdDicomViewer();
  static const _previewChannel = MethodChannel('ed_dicom_viewer');
  final _session = const Uuid().v4();
  int _index = 0;
  final _frames = <int, ui.Image>{};
  final _previews = <int>{};
  final _failed = <int>{};
  Timer? _playback;
  int? _lastShown;
  bool _busy = false;
  bool _dragging = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _previewChannel
        .invokeMethod<void>('startPreviews', {
          'id': _session,
          'paths': widget.files.map((f) => f.filePath).toList(),
        })
        .catchError((_) {});
    _pump();
  }

  @override
  void dispose() {
    _playback?.cancel();
    _previewChannel
        .invokeMethod<void>('stopPreviews', {'id': _session})
        .catchError((_) {});
    for (final frame in _frames.values) {
      frame.dispose();
    }
    _frames.clear();
    super.dispose();
  }

  Future<ui.Image?> _preview(int index) async {
    try {
      final bytes = await _previewChannel.invokeMethod<Uint8List>(
        'readPreview',
        {'id': _session, 'index': index},
      );
      if (bytes == null) return null;
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  Future<ui.Image> _decode(int index) async {
    final frame = await _viewer.getViewDicom(widget.files[index].filePath);
    if (frame.rgba.length != frame.width * frame.height * 4) {
      throw const FormatException('Invalid frame size');
    }
    final result = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      frame.rgba,
      frame.width,
      frame.height,
      ui.PixelFormat.rgba8888,
      result.complete,
    );
    return result.future;
  }

  // Coalesce requests to the latest position without waiting for the drag to end.
  Future<void> _pump() async {
    if (_busy || !mounted) return;
    _busy = true;
    try {
      while (mounted) {
        final scrubbing = _dragging || _playing;
        final candidates = <int>[
          _index,
          if (!scrubbing) ...[_index + 1, _index - 1, _index + 2, _index - 2],
        ];
        final next = candidates
            .where(
              (i) =>
                  i >= 0 &&
                  i < widget.files.length &&
                  !_failed.contains(i) &&
                  (!_frames.containsKey(i) ||
                      (!scrubbing && i == _index && _previews.contains(i))),
            )
            .firstOrNull;
        if (next == null) break;
        try {
          final preview = scrubbing ? await _preview(next) : null;
          final frame = preview ?? await _decode(next);
          if (!mounted) {
            frame.dispose();
            return;
          }
          _frames.remove(next)?.dispose();
          _frames[next] = frame;
          if (preview != null) {
            _previews.add(next);
          } else {
            _previews.remove(next);
          }
          if (next == _index || scrubbing) _lastShown = next;
          _trimFrames();
        } catch (_) {
          if (!mounted) return;
          _failed.add(next);
        }
        if (mounted && (next == _index || scrubbing)) setState(() {});
      }
    } finally {
      _busy = false;
    }
  }

  void _trimFrames() {
    int bytes() =>
        _frames.values.fold(0, (sum, f) => sum + f.width * f.height * 4);
    while (_frames.length > 32 ||
        (bytes() > 48 * 1024 * 1024 && _frames.length > 1)) {
      final removable =
          _frames.keys.where((i) => i != _index && i != _lastShown).toList()
            ..sort((a, b) => (b - _index).abs().compareTo((a - _index).abs()));
      if (removable.isEmpty) break;
      final old = _frames.remove(removable.first)!;
      _previews.remove(removable.first);
      old.dispose();
    }
  }

  void _move(int value) {
    final next = value.clamp(0, widget.files.length - 1);
    if (next == _index) return;
    setState(() {
      _index = next;
      if (_frames.containsKey(next)) _lastShown = next;
    });
    _pump();
  }

  void _togglePlayback() {
    if (_playing) {
      _playback?.cancel();
      setState(() => _playing = false);
      _pump();
      return;
    }
    if (_index == widget.files.length - 1) _move(0);
    setState(() => _playing = true);
    _playback = Timer.periodic(const Duration(milliseconds: 67), (_) {
      if (!mounted || !_frames.containsKey(_index)) return;
      if (_index >= widget.files.length - 1) {
        _togglePlayback();
        return;
      }
      _move(_index + 1);
    });
    _pump();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      backgroundColor: const Color(0xFF101414),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101414),
        foregroundColor: Colors.white,
        title: Text('CBCT · شريحة ${_index + 1} من ${widget.files.length}'),
        actions: [
          if (widget.geometry != null && !widget.fromVolume)
            IconButton(
              tooltip: 'المقاطع المتعددة',
              icon: const Icon(Icons.view_in_ar_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CbctMprPage(
                    paths: widget.files.map((f) => f.filePath).toList(),
                    geometry: widget.geometry!,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child:
                  !_frames.containsKey(_index) &&
                      !_frames.containsKey(_lastShown) &&
                      !_failed.contains(_index)
                  ? const CircularProgressIndicator(color: Colors.tealAccent)
                  : _failed.contains(_index)
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'تعذر فك هذه الشريحة.',
                            style: TextStyle(color: Colors.white),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() => _failed.remove(_index));
                              _pump();
                            },
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        InteractiveViewer(
                          minScale: .5,
                          maxScale: 8,
                          child: RawImage(
                            image: _frames[_index] ?? _frames[_lastShown],
                            fit: BoxFit.contain,
                          ),
                        ),
                        if (!_frames.containsKey(_index))
                          Positioned(
                            top: 8,
                            child: Text(
                              'جارٍ تحديث الشريحة · المعروض ${(_lastShown ?? 0) + 1}',
                              style: const TextStyle(
                                color: Colors.amber,
                                backgroundColor: Colors.black87,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                children: [
                  if (!widget.spatial)
                    const Text(
                      'ترتيب الشرائح المكاني غير مؤكد لغياب أو اختلاف بيانات الموقع.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.amber),
                    ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: _playing ? 'إيقاف التشغيل' : 'تشغيل المقاطع',
                        onPressed: widget.files.length > 1
                            ? _togglePlayback
                            : null,
                        color: Colors.tealAccent,
                        icon: Icon(
                          _playing ? Icons.pause_circle : Icons.play_circle,
                        ),
                      ),
                      IconButton(
                        onPressed: _index > 0 ? () => _move(_index - 1) : null,
                        color: Colors.white,
                        icon: const Icon(Icons.chevron_right),
                      ),
                      Expanded(
                        child: Slider(
                          value: _index.toDouble(),
                          min: 0,
                          max: (widget.files.length - 1).toDouble(),
                          onChangeStart: (_) {
                            if (_playing) _togglePlayback();
                            _dragging = true;
                          },
                          onChangeEnd: (_) {
                            _dragging = false;
                            _pump();
                          },
                          onChanged: (value) => _move(value.round()),
                        ),
                      ),
                      IconButton(
                        onPressed: _index < widget.files.length - 1
                            ? () => _move(_index + 1)
                            : null,
                        color: Colors.white,
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ],
                  ),
                  Text(
                    widget.files[_index].fileName,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.geometry != null && !widget.fromVolume)
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CbctMprPage(
                            paths: widget.files.map((f) => f.filePath).toList(),
                            geometry: widget.geometry!,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.dashboard_outlined),
                      label: const Text('فتح المقاطع المتعددة'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
