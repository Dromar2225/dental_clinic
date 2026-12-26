import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/storage/clinic_database.dart';
import 'firebase_options.dart';
import 'theme/clinic_palette.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  } else if (Platform.isIOS) {
    // iOS needs GoogleService-Info.plist from the same Firebase project.
    try {
      await Firebase.initializeApp();
    } on FirebaseException {
      // Keep local clinic workflows available until iOS is registered.
    }
  }
  runApp(const ClinicBootstrap());
}

class ClinicBootstrap extends StatefulWidget {
  const ClinicBootstrap({super.key});

  @override
  State<ClinicBootstrap> createState() => _ClinicBootstrapState();
}

class _ClinicBootstrapState extends State<ClinicBootstrap> {
  late Future<ClinicDatabase> _database;

  @override
  void initState() {
    super.initState();
    _database = _openDatabase();
  }

  Future<ClinicDatabase> _openDatabase() =>
      ClinicDatabase.openEncrypted().timeout(const Duration(seconds: 20));

  void _retry() => setState(() => _database = _openDatabase());

  @override
  Widget build(BuildContext context) => FutureBuilder<ClinicDatabase>(
    future: _database,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return ProviderScope(
          overrides: [clinicDatabaseProvider.overrideWithValue(snapshot.data!)],
          child: const DentalClinicApp(),
        );
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: teal),
          scaffoldBackgroundColor: cream,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: snapshot.hasError
                      ? _StartupError(error: snapshot.error!, onRetry: _retry)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/ghosn_wordmark.png',
                              width: 240,
                              height: 160,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'عيادة غصن',
                              style: TextStyle(
                                color: navy,
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 14),
                            const CircularProgressIndicator(color: teal),
                            const SizedBox(height: 12),
                            const Text('جارٍ تجهيز بيانات العيادة الآمنة'),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(
        Icons.warning_amber_rounded,
        color: Color(0xFFB86136),
        size: 52,
      ),
      const SizedBox(height: 14),
      const Text(
        'تعذر تشغيل التطبيق',
        style: TextStyle(
          color: navy,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'لم يكتمل إعداد التخزين الآمن. أعد المحاولة، وإذا استمرت المشكلة أرسل صورة هذه الشاشة للدعم.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.black54),
      ),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: SelectableText(
          error.toString(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: Colors.black87),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('إعادة المحاولة'),
      ),
    ],
  );
}
