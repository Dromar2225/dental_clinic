import 'package:flutter/services.dart';

class PickedClinicImage {
  const PickedClinicImage({
    required this.path,
    required this.name,
    required this.mimeType,
  });

  final String path;
  final String name;
  final String mimeType;
}

class PickedDicomSeries {
  const PickedDicomSeries({required this.id, required this.files});

  final String id;
  final List<PickedClinicImage> files;
}

class MobileClinicBridge {
  static const _channel = MethodChannel('com.clinic.dental_clinic/clinic');

  static Future<PickedClinicImage?> pickClinicalImage() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pickClinicalImage',
    );
    if (result == null) return null;
    final path = result['path'] as String?;
    if (path == null || path.isEmpty) return null;
    return PickedClinicImage(
      path: path,
      name: result['name'] as String? ?? 'clinical-image',
      mimeType: result['mimeType'] as String? ?? 'image/jpeg',
    );
  }

  static Future<PickedDicomSeries?> pickDicomSeries({
    bool individualFiles = false,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      individualFiles ? 'pickDicomFiles' : 'pickCbctSeries',
    );
    if (result == null) return null;
    final id = result['seriesId'] as String?;
    final rawFiles = result['files'] as List<Object?>?;
    if (id == null || rawFiles == null || rawFiles.isEmpty) return null;
    final files = rawFiles
        .whereType<Map<Object?, Object?>>()
        .map(
          (entry) => PickedClinicImage(
            path: entry['path'] as String? ?? '',
            name: entry['name'] as String? ?? 'slice.dcm',
            mimeType: 'application/dicom',
          ),
        )
        .where((file) => file.path.isNotEmpty)
        .toList(growable: false);
    if (files.isEmpty) return null;
    return PickedDicomSeries(id: id, files: files);
  }

  static Future<void> printPrescription(Map<String, String> details) =>
      _channel.invokeMethod<void>('printPrescription', details);

  static Future<void> exportBackup(String path) =>
      _channel.invokeMethod<void>('exportEncryptedBackup', {'path': path});

  static Future<String?> pickBackupForRestore() =>
      _channel.invokeMethod<String>('pickBackupForRestore');

  static Future<void> openWhatsAppMessage({
    required String phone,
    required String message,
  }) => _channel.invokeMethod<void>('openWhatsAppMessage', {
    'phone': phone,
    'message': message,
  });
}
