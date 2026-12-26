import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ed_dicom_viewer_platform_interface.dart';

class EdMethodChannelDicomViewer extends EdDicomViewerPlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('ed_dicom_viewer');

  @override
  Future<Map<String, dynamic>> getViewDicom(String filePath) async {
    try {
      return (await methodChannel.invokeMapMethod<String, dynamic>(
        'getViewDicom',
        {'filePath': filePath},
      ))!;
    } on PlatformException catch (e) {
      throw "Failed to view DICOM: '${e.message}'.";
    }
  }
}
