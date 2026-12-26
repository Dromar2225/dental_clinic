import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' as fl;

import 'features/home/clinic_home.dart';
import 'features/appointments/booking_settings.dart';
import 'theme/clinic_palette.dart';
import 'theme/clinic_preferences.dart';

class DentalClinicApp extends StatefulWidget {
  const DentalClinicApp({super.key});

  @override
  State<DentalClinicApp> createState() => _DentalClinicAppState();
}

class _DentalClinicAppState extends State<DentalClinicApp> {
  late final Listenable settings = Listenable.merge([
    ClinicThemeSettings.seed,
    ClinicPreferences.language,
    ClinicPreferences.appearance,
  ]);

  @override
  void initState() {
    super.initState();
    ClinicThemeSettings.load();
    ClinicPreferences.load();
    BookingSettings.load();
  }

  ThemeData _theme(Color accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? const Color(0xFF101B19) : cream;
    final surface = dark ? const Color(0xFF192824) : const Color(0xFFF7F9F7);
    final border = dark ? const Color(0xFF30423C) : const Color(0xFFE2EAE6);
    final foreground = dark ? const Color(0xFFE2EEE9) : ink;
    final typography = ThemeData(brightness: brightness).textTheme.apply(
      bodyColor: foreground,
      displayColor: foreground,
      fontFamily: 'sans-serif',
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: brightness,
        surface: background,
      ),
      fontFamily: 'sans-serif',
      fontFamilyFallback: const ['Noto Sans Arabic', 'Arial'],
      textTheme: typography.copyWith(
        titleLarge: TextStyle(
          fontSize: 22,
          height: 1.4,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          height: 1.4,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: foreground),
        bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: foreground),
        bodySmall: TextStyle(fontSize: 12, height: 1.45, color: foreground),
      ),
      cardTheme: CardThemeData(color: surface),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: TextStyle(
          color: dark ? const Color(0xFFB2C7C1) : const Color(0xFF5F706B),
          fontSize: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      title: 'Ghosn Clinic',
      debugShowCheckedModeBanner: false,
      locale: ClinicPreferences.language.value,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        fl.GlobalWidgetsLocalizations.delegate,
      ],
      theme: _theme(ClinicThemeSettings.seed.value, Brightness.light),
      darkTheme: _theme(ClinicThemeSettings.seed.value, Brightness.dark),
      themeMode: ClinicPreferences.appearance.value,
      home: const ClinicHome(),
    ),
  );
}
