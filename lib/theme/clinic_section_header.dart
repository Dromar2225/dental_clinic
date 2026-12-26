import 'clinic_ui.dart';

/// Shared, low-contrast heading for clinic workspaces.
class ClinicSectionHeader extends StatelessWidget {
  const ClinicSectionHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: ClinicPreferences.headerColors,
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: ClinicPreferences.dark
            ? const Color(0xFF30423C)
            : const Color(0xFFD9E8E0),
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: ClinicPreferences.tint,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(icon, color: ClinicPreferences.accent, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: ClinicPreferences.foreground,
                  fontSize: 19,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  color: ClinicPreferences.muted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
