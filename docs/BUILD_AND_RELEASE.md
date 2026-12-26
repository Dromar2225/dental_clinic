# البناء والتثبيت

من جذر المشروع شغّل `flutter pub get` ثم `flutter build apk --release`. ملف Android الناتج يوجد عادة في `build/app/outputs/flutter-apk/app-release.apk`. يتطلب التطبيق Android 8 أو أحدث.

إعداد Release الحالي يستخدم توقيع التطوير. يلزم إعداد توقيع إصدار خاص قبل النشر العام. بناء iOS يحتاج macOS وXcode وتوقيع Apple. لم يُتحقق من بناء Windows أو iOS في هذه الجولة.
