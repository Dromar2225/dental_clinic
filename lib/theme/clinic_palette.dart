import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const navy = Color(0xFF123B3A);
const teal = Color(0xFF247B73);
const mint = Color(0xFFEAF5F1);
const cream = Color(0xFFF7F8F5);
const ink = Color(0xFF1E302E);

class ClinicThemeSettings {
  static final ValueNotifier<Color> seed = ValueNotifier<Color>(teal);
  static const _storage = FlutterSecureStorage();
  static const _key = 'ghosn_theme_seed';

  static const choices = <Color>[
    Color(0xFF247B73),
    Color(0xFF2C6E9B),
    Color(0xFF7654A5),
    Color(0xFFB66D2C),
    Color(0xFF387A55),
  ];

  static Future<void> load() async {
    try {
      final value = await _storage.read(key: _key);
      if (value == null) return;
      final parsed = int.tryParse(value);
      if (parsed != null) seed.value = Color(parsed);
    } catch (_) {}
  }

  static Future<void> set(Color color) async {
    seed.value = color;
    await _storage.write(key: _key, value: color.toARGB32().toString());
  }
}

const medicationDoses = [
  'يُدخل الطبيب اسم الدواء والجرعة',
  'حسب الوصفة الطبية',
  'لا يوجد دواء',
];
