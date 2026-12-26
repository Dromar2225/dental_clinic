import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

/// Spatial metadata only. Pixel decoding remains the responsibility of the viewer.
class DicomSlice {
  const DicomSlice({
    required this.path,
    required this.study,
    required this.series,
    required this.instance,
    required this.rows,
    required this.columns,
    required this.position,
    required this.orientation,
    required this.spacing,
    required this.transferSyntax,
  });
  final String path, study, series, instance, transferSyntax;
  final int rows, columns;
  final List<double> position, orientation, spacing;

  double? get location {
    if (position.length != 3 || orientation.length != 6) return null;
    if (!position.every((v) => v.isFinite) ||
        !orientation.every((v) => v.isFinite))
      return null;
    final a = orientation;
    final normal = [
      a[1] * a[5] - a[2] * a[4],
      a[2] * a[3] - a[0] * a[5],
      a[0] * a[4] - a[1] * a[3],
    ];
    final length = math.sqrt(normal.fold<double>(0, (s, v) => s + v * v));
    if (length < .99 || length > 1.01) return null;
    return (normal[0] * position[0] +
            normal[1] * position[1] +
            normal[2] * position[2]) /
        length;
  }
}

class DicomImportResult {
  const DicomImportResult(this.series, this.rejected);
  final List<List<DicomSlice>> series;
  final int rejected;
}

/// Regular, patient-axis-aligned axial stacks supported by the MPR viewer.
class DicomVolumeGeometry {
  const DicomVolumeGeometry(
    this.width,
    this.height,
    this.depth,
    this.spacingX,
    this.spacingY,
    this.spacingZ,
  );
  final int width, height, depth;
  final double spacingX, spacingY, spacingZ;

  static DicomVolumeGeometry? fromSlices(List<DicomSlice> slices) {
    if (slices.length < 3 || !hasConsistentDicomGeometry(slices)) return null;
    final first = slices.first;
    if (first.columns < 2 || first.rows < 2) return null;
    const axial = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0];
    for (final slice in slices) {
      for (var i = 0; i < 6; i++) {
        if ((slice.orientation[i] - axial[i]).abs() > .001) return null;
      }
      if ((slice.position[0] - first.position[0]).abs() > .1 ||
          (slice.position[1] - first.position[1]).abs() > .1)
        return null;
    }
    final dz = slices[1].position[2] - first.position[2];
    if (!dz.isFinite || dz <= .0001) return null;
    for (var i = 1; i < slices.length; i++) {
      final step = slices[i].position[2] - slices[i - 1].position[2];
      if (!step.isFinite || (step - dz).abs() > (dz * .01).clamp(.01, .05))
        return null;
    }
    return DicomVolumeGeometry(
      first.columns,
      first.rows,
      slices.length,
      first.spacing[1],
      first.spacing[0],
      dz,
    );
  }
}

/// Fallback for legacy imports without usable spatial metadata.
/// This orders names naturally and does not establish anatomical position.
int compareDicomFileNames(String a, String b) {
  final parts = RegExp(r'\d+|\D+');
  final left = parts
      .allMatches(a.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();
  final right = parts
      .allMatches(b.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();
  for (var i = 0; i < math.min(left.length, right.length); i++) {
    final x = BigInt.tryParse(left[i]);
    final y = BigInt.tryParse(right[i]);
    final comparison = x != null && y != null
        ? x.compareTo(y)
        : left[i].compareTo(right[i]);
    if (comparison != 0) return comparison;
  }
  return left.length.compareTo(right.length);
}

/// Read headers off the UI isolate and group by study and series identifiers.
Future<DicomImportResult> inspectDicomFiles(List<String> paths) =>
    Isolate.run(() {
      final groups = <String, List<DicomSlice>>{};
      final seen = <String>{};
      var rejected = 0;
      for (final path in paths) {
        try {
          final slice = readDicomHeader(path);
          if (!seen.add(slice.instance)) {
            rejected++;
            continue;
          }
          groups
              .putIfAbsent('${slice.study}/${slice.series}', () => [])
              .add(slice);
        } on FormatException {
          rejected++;
        } on FileSystemException {
          rejected++;
        }
      }
      return DicomImportResult(
        groups.values.map(orderDicomSlices).toList(),
        rejected,
      );
    });

/// Only order by position when the geometry is consistent across the series.
bool hasConsistentDicomGeometry(List<DicomSlice> result) {
  if (result.isEmpty) return false;
  final first = result.first;
  bool close(List<double> a, List<double> b) =>
      a.length == b.length &&
      List.generate(
        a.length,
        (i) => (a[i] - b[i]).abs() < .0001,
      ).every((v) => v);
  final spatial = result.every(
    (s) =>
        s.location != null &&
        s.spacing.length == 2 &&
        s.spacing.every((v) => v.isFinite && v > 0) &&
        s.rows == first.rows &&
        s.columns == first.columns &&
        close(s.orientation, first.orientation) &&
        close(s.spacing, first.spacing),
  );
  if (!spatial) return false;
  final locations = result.map((s) => s.location!).toList()..sort();
  for (var i = 1; i < locations.length; i++) {
    if ((locations[i] - locations[i - 1]).abs() < .0001) return false;
  }
  return true;
}

List<DicomSlice> orderDicomSlices(List<DicomSlice> input) {
  final result = [...input];
  if (hasConsistentDicomGeometry(result))
    result.sort((a, b) => a.location!.compareTo(b.location!));
  return result;
}

/// Select an aligned volume ahead of short localizers, without mixing series.
int preferredDicomSeries(List<List<DicomSlice>> series) {
  var best = -1;
  var bestRegular = false;
  for (var i = 0; i < series.length; i++) {
    if (series[i].isEmpty) continue;
    final regular = DicomVolumeGeometry.fromSlices(series[i]) != null;
    if (best < 0 ||
        (regular && !bestRegular) ||
        (regular == bestRegular && series[i].length > series[best].length)) {
      best = i;
      bestRegular = regular;
    }
  }
  return best;
}

/// Reads common uncompressed DICOM headers and headers of encapsulated images.
/// Unsupported encodings or missing identifiers are rejected explicitly.
DicomSlice readDicomHeader(String path) {
  final file = File(path).openSync();
  try {
    final size = file.lengthSync();
    if (size < 8) throw const FormatException('DICOM header too short');
    Uint8List bytes(int n) {
      final data = file.readSync(n);
      if (data.length != n) throw const FormatException('Truncated DICOM');
      return data;
    }

    final prefix = size >= 132 ? bytes(132) : Uint8List(0);
    file.setPositionSync(
      prefix.length == 132 &&
              String.fromCharCodes(prefix.sublist(128)) == 'DICM'
          ? 132
          : 0,
    );
    var explicit = true;
    var endian = Endian.little;
    var syntax = '';
    var dataset = false;
    final values = <int, String>{};
    const wanted = {
      0x00020010,
      0x0020000D,
      0x0020000E,
      0x00080018,
      0x00200032,
      0x00200037,
      0x00280010,
      0x00280011,
      0x00280030,
    };
    const longVr = {
      'OB',
      'OD',
      'OF',
      'OL',
      'OV',
      'OW',
      'SQ',
      'UC',
      'UR',
      'UT',
      'UN',
      'SV',
      'UV',
    };
    // Skip nested sequences without loading their contents into memory.
    void skipUndefined(int delimiter) {
      while (file.positionSync() + 8 <= size) {
        final head = ByteData.sublistView(bytes(8));
        final group = head.getUint16(0, endian);
        final element = head.getUint16(2, endian);
        int length;
        if (group == 0xfffe) {
          length = head.getUint32(4, endian);
          if (element == delimiter) return;
          if (element != 0xe000)
            throw const FormatException('Unexpected sequence delimiter');
          if (length == 0xffffffff) {
            skipUndefined(0xe00d);
            continue;
          }
        } else if (explicit) {
          final vr = String.fromCharCodes(head.buffer.asUint8List(4, 2));
          length = longVr.contains(vr)
              ? ByteData.sublistView(bytes(4)).getUint32(0, endian)
              : head.getUint16(6, endian);
          if (length == 0xffffffff) {
            skipUndefined(0xe0dd);
            continue;
          }
        } else {
          length = head.getUint32(4, endian);
          if (length == 0xffffffff) {
            skipUndefined(0xe0dd);
            continue;
          }
        }
        if (file.positionSync() + length > size)
          throw const FormatException('Truncated sequence');
        file.setPositionSync(file.positionSync() + length);
      }
      throw const FormatException('Unterminated sequence');
    }

    while (file.positionSync() + 8 <= size &&
        file.positionSync() < 64 * 1024 * 1024) {
      final start = file.positionSync();
      final head = ByteData.sublistView(bytes(8));
      var group = head.getUint16(0, endian);
      if (!dataset && group != 2) {
        dataset = true;
        if (syntax == '1.2.840.10008.1.2') explicit = false;
        if (syntax == '1.2.840.10008.1.2.2') endian = Endian.big;
        if (syntax == '1.2.840.10008.1.2.1.99')
          throw const FormatException('Deflated dataset unsupported');
        if (syntax.isEmpty) {
          final vr = String.fromCharCodes(head.buffer.asUint8List(4, 2));
          explicit = RegExp(r'^[A-Z]{2}$').hasMatch(vr);
        }
        file.setPositionSync(start);
        continue;
      }
      final element = head.getUint16(2, endian);
      final tag = (group << 16) | element;
      if (tag == 0x7FE00010) break;
      int length;
      String vr = '';
      if (explicit || group == 2) {
        vr = String.fromCharCodes(head.buffer.asUint8List(4, 2));
        if (!RegExp(r'^[A-Z]{2}$').hasMatch(vr))
          throw const FormatException('Invalid value representation');
        length = longVr.contains(vr)
            ? ByteData.sublistView(bytes(4)).getUint32(0, endian)
            : head.getUint16(6, endian);
      } else {
        length = head.getUint32(4, endian);
      }
      if (length == 0xFFFFFFFF) {
        skipUndefined(0xe0dd);
        continue;
      }
      if (file.positionSync() + length > size)
        throw const FormatException('Invalid element length');
      if (wanted.contains(tag) && length <= 4096) {
        final data = bytes(length);
        if ((tag == 0x00280010 || tag == 0x00280011) && data.length >= 2) {
          values[tag] = ByteData.sublistView(
            data,
          ).getUint16(0, endian).toString();
        } else {
          values[tag] = String.fromCharCodes(
            data,
          ).replaceAll('\u0000', '').trim();
        }
        if (tag == 0x00020010) syntax = values[tag]!;
      } else {
        file.setPositionSync(file.positionSync() + length);
      }
    }
    List<double> decimals(int tag) => (values[tag] ?? '')
        .split(r'\')
        .map(double.tryParse)
        .whereType<double>()
        .toList();
    final study = values[0x0020000D] ?? '',
        series = values[0x0020000E] ?? '',
        instance = values[0x00080018] ?? '';
    final rows = int.tryParse(values[0x00280010] ?? '') ?? 0,
        columns = int.tryParse(values[0x00280011] ?? '') ?? 0;
    if (study.isEmpty ||
        series.isEmpty ||
        instance.isEmpty ||
        rows <= 0 ||
        columns <= 0) {
      throw const FormatException('Missing image identifiers or dimensions');
    }
    return DicomSlice(
      path: path,
      study: study,
      series: series,
      instance: instance,
      rows: rows,
      columns: columns,
      position: decimals(0x00200032),
      orientation: decimals(0x00200037),
      spacing: decimals(0x00280030),
      transferSyntax: syntax,
    );
  } finally {
    file.closeSync();
  }
}
