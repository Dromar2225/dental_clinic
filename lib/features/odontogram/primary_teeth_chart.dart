import 'package:dental_clinic/theme/clinic_ui.dart';

import '../../theme/clinic_palette.dart';

/// Interactive FDI chart for the 20 primary teeth (deciduous dentition).
class PrimaryTeethChart extends StatelessWidget {
  const PrimaryTeethChart({
    required this.selectedTooth,
    required this.missingTeeth,
    required this.selectingMissing,
    required this.onToothSelected,
    required this.onMissingChanged,
    this.selectedTeeth = const {},
    this.onTeethSelected,
    super.key,
  });

  final String? selectedTooth;
  final Set<String> missingTeeth;
  final bool selectingMissing;
  final ValueChanged<String> onToothSelected;
  final ValueChanged<Set<String>> onMissingChanged;
  final Set<String> selectedTeeth;
  final ValueChanged<Set<String>>? onTeethSelected;

  static const upper = [
    '55',
    '54',
    '53',
    '52',
    '51',
    '61',
    '62',
    '63',
    '64',
    '65',
  ];
  static const lower = [
    '85',
    '84',
    '83',
    '82',
    '81',
    '71',
    '72',
    '73',
    '74',
    '75',
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final toothWidth = ((constraints.maxWidth - 10) / 10).clamp(22.0, 38.0);
      return Column(
        children: [
          Text(
            'الفك العلوي',
            style: TextStyle(color: ClinicPreferences.muted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          _arch(upper, upper: true, toothWidth: toothWidth),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, indent: 20, endIndent: 20),
          ),
          _arch(lower, upper: false, toothWidth: toothWidth),
          const SizedBox(height: 8),
          Text(
            'الفك السفلي',
            style: TextStyle(color: ClinicPreferences.muted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'يمين المريض',
                style: TextStyle(fontSize: 10, color: Colors.black45),
              ),
              SizedBox(width: 36),
              Text(
                'يسار المريض',
                style: TextStyle(fontSize: 10, color: Colors.black45),
              ),
            ],
          ),
        ],
      );
    },
  );

  Widget _arch(
    List<String> teeth, {
    required bool upper,
    required double toothWidth,
  }) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < teeth.length; i++) ...[
        if (i == 5) const SizedBox(width: 10),
        _tooth(teeth[i], upper: upper, width: toothWidth),
      ],
    ],
  );

  Widget _tooth(String id, {required bool upper, required double width}) {
    final missing = missingTeeth.contains(id);
    final selected =
        (selectedTooth == id || selectedTeeth.contains(id)) &&
        !selectingMissing;
    final color = missing
        ? const Color(0xFFE9A8A0)
        : selected
        ? const Color(0xFFB8DED2)
        : const Color(0xFFF4F7F5);
    return Semantics(
      button: true,
      label: 'السن $id${missing ? ' مفقود' : ''}',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (selectingMissing) {
            final updated = {...missingTeeth};
            if (!updated.add(id)) updated.remove(id);
            onMissingChanged(updated);
          } else if (onTeethSelected != null) {
            final updated = {...selectedTeeth};
            if (!updated.add(id)) updated.remove(id);
            onTeethSelected!(updated);
          } else {
            onToothSelected(id);
          }
        },
        child: SizedBox(
          width: width,
          height: 58,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: width * .82,
                height: 39,
                child: CustomPaint(
                  painter: _ToothPainter(
                    color: color,
                    outline: selected ? teal : const Color(0xFF9BAEAA),
                    lower: !upper,
                  ),
                ),
              ),
              Text(
                id,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: missing ? const Color(0xFF9D4B42) : ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToothPainter extends CustomPainter {
  const _ToothPainter({
    required this.color,
    required this.outline,
    required this.lower,
  });

  final Color color;
  final Color outline;
  final bool lower;

  @override
  void paint(Canvas canvas, Size size) {
    if (lower) {
      canvas.translate(size.width, size.height);
      canvas.rotate(3.141592653589793);
    }
    final sx = size.width / 40;
    final sy = size.height / 56;
    canvas.scale(sx, sy);
    final path = Path()
      ..moveTo(8, 4)
      ..cubicTo(11, 2, 15, 4, 18, 13)
      ..cubicTo(19, 16, 21, 16, 22, 13)
      ..cubicTo(25, 4, 29, 2, 32, 4)
      ..cubicTo(39, 9, 37, 20, 35, 29)
      ..cubicTo(33, 43, 30, 52, 26, 51)
      ..cubicTo(23, 50, 23, 39, 20, 37)
      ..cubicTo(17, 39, 17, 50, 14, 51)
      ..cubicTo(10, 52, 7, 43, 5, 29)
      ..cubicTo(3, 20, 1, 9, 8, 4)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7,
    );
  }

  @override
  bool shouldRepaint(_ToothPainter oldDelegate) =>
      color != oldDelegate.color ||
      outline != oldDelegate.outline ||
      lower != oldDelegate.lower;
}
