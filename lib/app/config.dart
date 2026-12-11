/// إعدادات وقت البناء: لا يُرمى أي سر داخل المستودع.
library;

class AppConfig {
  const AppConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const bool firebaseEnabled = bool.fromEnvironment(
    'USE_FIREBASE',
    defaultValue: false,
  );

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// الرابط العلني للتحديثات (GitHub Releases).
  static const String updatesUrl = String.fromEnvironment(
    'APK_UPDATES_URL',
    defaultValue: 'https://github.com/100bedo100momo-eng/beitna/releases',
  );
}
