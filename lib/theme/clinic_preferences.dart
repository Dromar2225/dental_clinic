import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ClinicPreferences {
  static const _storage = FlutterSecureStorage();
  static final language = ValueNotifier<Locale>(const Locale('ar'));
  static final appearance = ValueNotifier<ThemeMode>(ThemeMode.light);

  static bool get english => language.value.languageCode == 'en';
  static bool get dark => appearance.value == ThemeMode.dark;
  static TextDirection get direction =>
      english ? TextDirection.ltr : TextDirection.rtl;
  static Color get background =>
      dark ? const Color(0xFF101B19) : const Color(0xFFF7F8F5);
  static Color get surface =>
      dark ? const Color(0xFF192824) : const Color(0xFFFFFFFF);
  static Color get tint =>
      dark ? const Color(0xFF28463C) : const Color(0xFFEAF5F1);
  static Color get foreground =>
      dark ? const Color(0xFFE2EEE9) : const Color(0xFF123B3A);
  static Color get muted =>
      dark ? const Color(0xFFB2C7C1) : const Color(0x8A000000);
  static Color get accent =>
      dark ? const Color(0xFF8DD7C0) : const Color(0xFF247B73);
  static List<Color> get headerColors => dark
      ? const [Color(0xFF254D42), Color(0xFF18352D)]
      : const [Color(0xFFE1F1E9), Color(0xFFF1F5E9)];

  static Future<void> load() async {
    try {
      final lang = await _storage.read(key: 'ghosn_language');
      final mode = await _storage.read(key: 'ghosn_appearance');
      language.value = Locale(lang == 'en' ? 'en' : 'ar');
      appearance.value = mode == 'dark' ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {}
  }

  static Future<void> setLanguage(Locale value) async {
    await _storage.write(key: 'ghosn_language', value: value.languageCode);
    language.value = value;
  }

  static Future<void> setAppearance(ThemeMode value) async {
    await _storage.write(
      key: 'ghosn_appearance',
      value: value == ThemeMode.dark ? 'dark' : 'light',
    );
    appearance.value = value;
  }
}
