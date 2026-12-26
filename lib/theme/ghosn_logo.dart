import 'package:material_ui/material_ui.dart';

import 'clinic_palette.dart';

class GhosnLogo extends StatelessWidget {
  const GhosnLogo({super.key, this.size = 42, this.showName = false});

  final double size;
  final bool showName;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(size * .27),
        child: Image.asset(
          'assets/ghosn_icon.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Container(
            width: size,
            height: size,
            color: mint,
            alignment: Alignment.center,
            child: Icon(
              Icons.health_and_safety_rounded,
              color: teal,
              size: size * .65,
            ),
          ),
        ),
      ),
      if (showName) ...[
        const SizedBox(width: 9),
        const Text(
          'عيادة غصن',
          style: TextStyle(color: navy, fontWeight: FontWeight.w800),
        ),
      ],
    ],
  );
}
