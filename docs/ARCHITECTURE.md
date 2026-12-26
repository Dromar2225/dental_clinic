# البنية

يبدأ التطبيق من `lib/main.dart` ويفتح قاعدة Drift قبل عرض `DentalClinicApp`. يحقن Riverpod اتصال القاعدة عبر `clinicDatabaseProvider`. توجد الشاشات في `lib/features`، والألوان في `lib/theme`، وجسر Android في `lib/core/platform` و`MainActivity.kt`.

تقرأ شاشة الأشعة ملفات DICOM في isolate عبر `dicom_series.dart` ثم تخزن مراجع الملفات في `PatientAttachments`. يفك العارض شريحة واحدة عند الطلب. يحتفظ النظام المحلي بالملفات الأصلية خارج قاعدة البيانات.
