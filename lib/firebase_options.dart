// يُولَّد هذا الملف بأمر `flutterfire configure`.
// إنه ملف تجميلي: إن لم يضبطه المطور، يبقى التطبيق يعمل بإشعارات محلية
// لأن `AppConfig.firebaseEnabled` يكون `false` افتراضيًا.
library;

import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'لا يوجد google-services.json / google_app_id. أعد توليد الملف عبر flutterfire configure.',
    );
  }
}
