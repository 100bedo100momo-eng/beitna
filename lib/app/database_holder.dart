/// فتح قاعدة البيانات قبل `runApp`.
///
/// إذا سمحنا بفتحها في مزوّد (Provider) لحدثنا أول شاشة، لأحاديث محلية
/// (مثل «أضف مصروفًا») أن تُنفَّذ على قاعدة مختلفة عن قاعدة المزامنة.
/// لذلك الملف يُفتح مرة واحدة في `main` ويُحفظ هنا.
library;

import '../data/local/app_database.dart';

class DatabaseHolder {
  DatabaseHolder._();

  static AppDatabase? _database;

  static AppDatabase get db {
    final database = _database;
    if (database == null) {
      throw StateError('القاعدة لم تُفتح بعد. استدعِ DatabaseHolder.open() قبل تشغيل الواجهة.');
    }
    return database;
  }

  static Future<void> open({String? filePath}) async {
    if (_database != null) return;
    _database = await AppDatabase.open(filePath: filePath);
  }

  static void resetForTests() {
    _database = null;
  }
}
