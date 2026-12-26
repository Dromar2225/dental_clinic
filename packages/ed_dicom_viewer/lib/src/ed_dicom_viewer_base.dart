import 'ed_dicom_viewer_platform_interface.dart';
import 'dart:typed_data';

class DicomFrame {
  const DicomFrame(this.width, this.height, this.rgba);
  final int width;
  final int height;
  final Uint8List rgba;
}

class EdDicomViewer {
  Future<DicomFrame> getViewDicom(String filePath) async {
    final frame = await EdDicomViewerPlatform.instance.getViewDicom(filePath);
    return DicomFrame(frame['width'] as int, frame['height'] as int,
        frame['rgba'] as Uint8List);
  }
}
