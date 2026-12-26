import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:dental_clinic/features/imaging/dicom_series.dart';

DicomSlice slice(double z, {List<double> spacing = const [0.4, 0.4]}) =>
    DicomSlice(
      path: '$z',
      study: 'study',
      series: 'series',
      instance: '$z',
      rows: 512,
      columns: 512,
      position: [0, 0, z],
      orientation: const [1, 0, 0, 0, 1, 0],
      spacing: spacing,
      transferSyntax: '1.2.840.10008.1.2.1',
    );

void main() {
  test('prefers a regular volume over a longer unaligned localizer', () {
    expect(
      preferredDicomSeries([
        [slice(1), slice(1), slice(2), slice(3)],
        [slice(1), slice(2), slice(3)],
      ]),
      1,
    );
    expect(preferredDicomSeries([]), -1);
    expect(
      preferredDicomSeries([
        [slice(1)],
        [slice(1), slice(2)],
      ]),
      1,
    );
  });
  test('MPR accepts only regular aligned volumes', () {
    final geometry = DicomVolumeGeometry.fromSlices([
      slice(1),
      slice(1.4),
      slice(1.8),
    ]);
    expect(geometry, isNotNull);
    expect(geometry!.spacingZ, closeTo(.4, .0001));
    expect(
      DicomVolumeGeometry.fromSlices([slice(1), slice(1.4), slice(2.2)]),
      isNull,
    );
    expect(
      DicomVolumeGeometry.fromSlices([slice(1), slice(1), slice(2)]),
      isNull,
    );
  });
  test('orders by patient position and detects inconsistent geometry', () {
    expect(
      orderDicomSlices([slice(5), slice(1), slice(3)]).map((s) => s.path),
      ['1.0', '3.0', '5.0'],
    );
    expect(hasConsistentDicomGeometry([slice(1), slice(1)]), isFalse);
    expect(
      hasConsistentDicomGeometry([
        slice(1),
        slice(2, spacing: [1, 1]),
      ]),
      isFalse,
    );
  });

  test('reads explicit little endian image identifiers and geometry', () async {
    final dir = await Directory.systemTemp.createTemp('dicom_test');
    try {
      final data = BytesBuilder()
        ..add(List.filled(128, 0))
        ..add('DICM'.codeUnits);
      void element(int group, int tag, String vr, List<int> value) {
        final header = ByteData(8)
          ..setUint16(0, group, Endian.little)
          ..setUint16(2, tag, Endian.little);
        header.buffer.asUint8List().setRange(4, 6, vr.codeUnits);
        header.setUint16(6, value.length, Endian.little);
        data
          ..add(header.buffer.asUint8List())
          ..add(value);
      }

      List<int> txt(String s) => [...s.codeUnits, if (s.length.isOdd) 0];
      List<int> us(int n) => [n & 255, n >> 8];
      element(2, 0x10, 'UI', txt('1.2.840.10008.1.2.1'));
      element(8, 0x18, 'UI', txt('1.2.3'));
      element(0x20, 0x0d, 'UI', txt('1.2'));
      element(0x20, 0x0e, 'UI', txt('1.2.1'));
      element(0x20, 0x32, 'DS', txt(r'0\0\2'));
      element(0x20, 0x37, 'DS', txt(r'1\0\0\0\1\0'));
      element(0x28, 0x10, 'US', us(512));
      element(0x28, 0x11, 'US', us(512));
      element(0x28, 0x30, 'DS', txt(r'0.4\0.4'));
      final file = File('${dir.path}/sample.dcm')
        ..writeAsBytesSync(data.takeBytes());
      final parsed = readDicomHeader(file.path);
      expect(parsed.location, closeTo(2, .001));
      expect(parsed.spacing, [.4, .4]);
      final result = await inspectDicomFiles([file.path, file.path]);
      expect(result.series.single.length, 1);
      expect(result.rejected, 1);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
