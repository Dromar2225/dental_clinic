import 'dart:io';

import 'package:flutter/services.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';

import '../../core/platform/mobile_clinic_bridge.dart';
import '../../core/cloud/firebase_connection.dart';
import '../../core/storage/clinic_database.dart';

class ClinicSyncStatusPage extends StatefulWidget {
  const ClinicSyncStatusPage({
    required this.database,
    required this.onRestored,
    super.key,
  });
  final ClinicDatabase database;
  final Future<void> Function() onRestored;

  @override
  State<ClinicSyncStatusPage> createState() => _ClinicSyncStatusPageState();
}

class _ClinicSyncStatusPageState extends State<ClinicSyncStatusPage> {
  bool _busy = false;
  String? _lastBackup;
  CloudConnectionResult? _connection;
  bool _checking = false;

  Future<void> _checkConnection() async {
    setState(() => _checking = true);
    final result = await checkFirebaseConnection();
    if (!mounted) return;
    setState(() {
      _connection = result;
      _checking = false;
    });
  }

  String get _connectionLabel => switch (_connection?.state) {
    CloudConnectionState.reachable =>
      'تم الوصول إلى Firestore. مزامنة السجلات غير مفعلة بعد.',
    CloudConnectionState.accessUnavailable =>
      'لم يسمح المشروع بقراءة فحص الاتصال. لم تُرسل بيانات مرضى.',
    CloudConnectionState.offline =>
      'تعذر الوصول إلى الخدمة. تحقق من اتصال الإنترنت وأعد المحاولة.',
    CloudConnectionState.notConfigured =>
      'لم تتم تهيئة Firebase على هذا الجهاز.',
    CloudConnectionState.failed => 'تعذر إكمال فحص الاتصال.',
    null =>
      'تهيئة Firebase المحلية موجودة. يمكنك فحص الوصول إلى الخدمة دون إرسال بيانات المرضى.',
  };

  Future<String?> _createBackup() async {
    setState(() => _busy = true);
    try {
      final path = await widget.database.createEncryptedBackup(
        includeAttachments: true,
      );
      if (mounted) setState(() => _lastBackup = path);
      return path;
    } catch (_) {
      _message(
        'تعذر إنشاء النسخة الاحتياطية. تحقق من مساحة التخزين ثم أعد المحاولة.',
      );
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBackup() async {
    final path = await _createBackup();
    if (path == null || !mounted) return;
    try {
      await MobileClinicBridge.exportBackup(path);
      if (mounted)
        _message('اختر Google Drive من نافذة الحفظ لرفع النسخة المشفرة.');
    } on PlatformException catch (error) {
      _message('تعذر فتح نافذة الحفظ: ${error.message ?? ''}');
    } on MissingPluginException {
      _message('تصدير النسخ متاح في نسخة Android.');
    }
  }

  Future<void> _restoreBackup() async {
    setState(() => _busy = true);
    String? imported;
    try {
      imported = await MobileClinicBridge.pickBackupForRestore();
      if (imported == null || !mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('استرجاع النسخة الاحتياطية؟'),
          content: const Text(
            'سيتم استبدال سجلات العيادة الحالية بسجلات النسخة المختارة. تُنشأ نسخة محلية من البيانات الحالية قبل الاسترجاع. النسخ القديمة قد لا تتضمن الصور.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد الاسترجاع'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await widget.database.restoreBackup(File(imported));
      await widget.onRestored();
      if (mounted) _message('تم استرجاع سجلات النسخة الاحتياطية.');
    } on MissingPluginException {
      if (mounted) _message('استرجاع الملفات متاح في نسخة Android.');
    } catch (_) {
      if (mounted)
        _message(
          'تعذر استرجاع النسخة. تأكد أنها نسخة من هذا الجهاز وبإصدار قاعدة متوافق. لم تُستبدل السجلات عند فشل العملية.',
        );
    } finally {
      if (imported != null &&
          imported.replaceAll('\\', '/').contains('/clinic_restore/')) {
        try {
          await File(imported).delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: ClinicPreferences.tint,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                color: ClinicPreferences.accent,
                size: 25,
              ),
              SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'البيانات المحلية مشفرة',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: ClinicPreferences.foreground,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'تُنشأ نسخة محلية مشفرة دورياً. يمكنك حفظ نسخة على Google Drive يدوياً من زر التصدير.',
                      style: TextStyle(
                        fontSize: 12,
                        color: ClinicPreferences.foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _statusRow(
          Icons.backup_outlined,
          'نسخ محلي مشفر',
          'نسخة عند تشغيل التطبيق ثم كل 30 دقيقة مع الاحتفاظ بآخر 7 نسخ.',
        ),
        _statusRow(
          Icons.cloud_sync_outlined,
          'مزامنة الأجهزة',
          'مزامنة السجلات بين الأجهزة لم تُفعّل بعد.',
        ),
        _statusRow(
          Icons.cloud_outlined,
          'فحص اتصال Firebase',
          _connectionLabel,
        ),
        if (_connection?.projectId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('المشروع: ${_connection!.projectId}'),
          ),
        OutlinedButton.icon(
          onPressed: _checking ? null : _checkConnection,
          icon: _checking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_sync_outlined),
          label: Text(_checking ? 'جارٍ فحص الاتصال' : 'فحص اتصال Firebase'),
        ),
        _statusRow(
          Icons.cloud_upload_outlined,
          'Google Drive',
          'يمكن تصدير نسخة مشفرة إلى Google Drive عبر نافذة حفظ Android.',
        ),
        _statusRow(
          Icons.image_outlined,
          'صور المرضى',
          'المرفقات ما زالت محفوظة محلياً؛ يلزم Firebase Storage لمشاركتها بين الأجهزة.',
        ),
        if (_lastBackup != null)
          Card(
            color: ClinicPreferences.surface,
            child: ListTile(
              leading: Icon(
                Icons.verified_outlined,
                color: ClinicPreferences.accent,
              ),
              title: const Text('آخر نسخة أُنشئت'),
              subtitle: Text(_lastBackup!.split(RegExp(r'[/\\]')).last),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _createBackup,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.backup),
          label: Text(
            _busy ? 'جارٍ إنشاء نسخة مشفرة' : 'إنشاء نسخة احتياطية الآن',
          ),
        ),
        const SizedBox(height: 9),
        OutlinedButton.icon(
          onPressed: _busy ? null : _exportBackup,
          icon: const Icon(Icons.upload_file_outlined),
          label: const Text('حفظ نسخة في Google Drive أو الملفات'),
        ),
        const SizedBox(height: 9),
        OutlinedButton.icon(
          onPressed: _busy ? null : _restoreBackup,
          icon: const Icon(Icons.restore_outlined),
          label: const Text('استرجاع نسخة احتياطية'),
        ),
        const SizedBox(height: 12),
        Text(
          'تهيئة التطبيق وحدها لا تنقل السجلات. تبقى بيانات المرضى محلية حتى اكتمال مسار المزامنة واختباره.',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: ClinicPreferences.muted,
          ),
        ),
      ],
    ),
  );

  Widget _statusRow(IconData icon, String title, String detail) => Card(
    color: ClinicPreferences.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: ClinicPreferences.background,
        child: Icon(icon, color: ClinicPreferences.accent, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
      subtitle: Text(detail, style: const TextStyle(fontSize: 11)),
    ),
  );

  void _message(String value) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
  );
}
